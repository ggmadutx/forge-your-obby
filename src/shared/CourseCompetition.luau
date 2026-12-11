--!strict
--[[
	Sprint 03 — Course difficulty classification + architect insights.

	Methodology (explainable, bounded):
	1) Provisional class = GameConfig.EstimateLaneDifficulty(segments)
	   from obstacle count, RequiredAbility gates, Chaos/Mastery, rare mutations.
	2) Outcome blend only after MinAttemptsForOutcomeClass real guest terminals
	   (clears + wipes). Abandons do NOT count as difficulty evidence.
	3) NPC / offline simulated outcomes are never fed into these stats.
	4) On course revision bump, revision-scoped stats reset; lifetime totals remain.
	5) No economic multipliers from difficulty.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameConfig = require(ReplicatedStorage.Shared.GameConfig)

local CourseCompetition = {}

export type OutcomeStats = {
	GuestAttempts: number?,
	GuestClears: number?,
	GuestWipes: number?,
	GuestAbandons: number?,
}

export type CompetitiveMeta = {
	LifetimeAttempts: number,
	LifetimeClears: number,
	LifetimeWipes: number,
	LifetimeAbandons: number,
	Rev: number,
	RevAttempts: number,
	RevClears: number,
	RevWipes: number,
	RevAbandons: number,
	FastestGuestClear: number?,
	DifficultyClass: string,
	DifficultySource: string, -- "Composition" | "Outcome"
	Recent: { { Kind: string, Name: string, At: number, Detail: string? } },
}

function CourseCompetition.GetConfig(): any
	local cfg = if type(GameConfig.CourseCompetition) == "table" then GameConfig.CourseCompetition else nil
	return cfg or {}
end

function CourseCompetition.CreateDefaultMeta(): CompetitiveMeta
	return {
		LifetimeAttempts = 0,
		LifetimeClears = 0,
		LifetimeWipes = 0,
		LifetimeAbandons = 0,
		Rev = 0,
		RevAttempts = 0,
		RevClears = 0,
		RevWipes = 0,
		RevAbandons = 0,
		FastestGuestClear = nil,
		DifficultyClass = "Empty",
		DifficultySource = "Composition",
		Recent = {},
	}
end

function CourseCompetition.HydrateMeta(raw: any): CompetitiveMeta
	local meta = CourseCompetition.CreateDefaultMeta()
	if type(raw) ~= "table" then
		return meta
	end
	meta.LifetimeAttempts = math.max(0, math.floor(tonumber(raw.LifetimeAttempts) or 0))
	meta.LifetimeClears = math.max(0, math.floor(tonumber(raw.LifetimeClears) or 0))
	meta.LifetimeWipes = math.max(0, math.floor(tonumber(raw.LifetimeWipes) or 0))
	meta.LifetimeAbandons = math.max(0, math.floor(tonumber(raw.LifetimeAbandons) or 0))
	meta.Rev = math.max(0, math.floor(tonumber(raw.Rev) or 0))
	meta.RevAttempts = math.max(0, math.floor(tonumber(raw.RevAttempts) or 0))
	meta.RevClears = math.max(0, math.floor(tonumber(raw.RevClears) or 0))
	meta.RevWipes = math.max(0, math.floor(tonumber(raw.RevWipes) or 0))
	meta.RevAbandons = math.max(0, math.floor(tonumber(raw.RevAbandons) or 0))
	local fastest = tonumber(raw.FastestGuestClear)
	meta.FastestGuestClear = if fastest and fastest > 0 then fastest else nil
	if type(raw.DifficultyClass) == "string" and raw.DifficultyClass ~= "" then
		meta.DifficultyClass = raw.DifficultyClass
	end
	if type(raw.DifficultySource) == "string" and raw.DifficultySource ~= "" then
		meta.DifficultySource = raw.DifficultySource
	end
	if type(raw.Recent) == "table" then
		local cleaned = {}
		local cfg = CourseCompetition.GetConfig()
		local maxN = math.max(1, math.floor(tonumber(cfg.RecentActivityMax) or 8))
		for _, entry in ipairs(raw.Recent) do
			if type(entry) == "table" and type(entry.Kind) == "string" then
				table.insert(cleaned, {
					Kind = entry.Kind,
					Name = if type(entry.Name) == "string" then string.sub(entry.Name, 1, 24) else "Guest",
					At = math.max(0, math.floor(tonumber(entry.At) or 0)),
					Detail = if type(entry.Detail) == "string" then string.sub(entry.Detail, 1, 40) else nil,
				})
				if #cleaned >= maxN then
					break
				end
			end
		end
		meta.Recent = cleaned
	end
	return meta
end

function CourseCompetition.ResetRevisionStats(meta: CompetitiveMeta, newRev: number, segments: { any }?)
	meta.Rev = math.max(0, math.floor(newRev))
	meta.RevAttempts = 0
	meta.RevClears = 0
	meta.RevWipes = 0
	meta.RevAbandons = 0
	meta.FastestGuestClear = nil
	meta.Recent = {}
	local provisional = GameConfig.EstimateLaneDifficulty(segments or {})
	meta.DifficultyClass = provisional
	meta.DifficultySource = "Composition"
end

function CourseCompetition.Classify(segments: { any }, outcome: OutcomeStats?): (string, string)
	local provisional = GameConfig.EstimateLaneDifficulty(segments)
	local cfg = CourseCompetition.GetConfig()
	local minAttempts = math.max(3, math.floor(tonumber(cfg.MinAttemptsForOutcomeClass) or 5))
	local clears = math.max(0, math.floor(tonumber(outcome and outcome.GuestClears) or 0))
	local wipes = math.max(0, math.floor(tonumber(outcome and outcome.GuestWipes) or 0))
	-- Reliable terminals only — abandons excluded from difficulty evidence
	local evidence = clears + wipes
	if evidence < minAttempts then
		return provisional, "Composition"
	end
	local rate = clears / evidence
	local easyRate = tonumber(cfg.ClearRateEasy) or 0.55
	local hardRate = tonumber(cfg.ClearRateHard) or 0.25
	local outcomeClass = if rate >= easyRate then "Easy" elseif rate <= hardRate then "Hard" else "Medium"
	-- Blend: never jump more than one band from composition without strong evidence
	local order = { Empty = 0, Easy = 1, Medium = 2, Hard = 3, Showcase = 2 }
	local p = order[provisional] or 1
	local o = order[outcomeClass] or 2
	if math.abs(p - o) > 1 then
		o = p + (if o > p then 1 else -1)
	end
	local blended = if o <= 1 then "Easy" elseif o >= 3 then "Hard" else "Medium"
	if provisional == "Empty" then
		return "Empty", "Composition"
	end
	return blended, "Outcome"
end

function CourseCompetition.CompletionRate(clears: number, wipes: number): number?
	local c = math.max(0, math.floor(clears))
	local w = math.max(0, math.floor(wipes))
	local n = c + w
	if n <= 0 then
		return nil
	end
	return c / n
end

function CourseCompetition.BuildInsight(meta: CompetitiveMeta): string?
	local cfg = CourseCompetition.GetConfig()
	local minAttempts = math.max(3, math.floor(tonumber(cfg.MinAttemptsForOutcomeClass) or 5))
	local attempts = meta.RevAttempts
	local clears = meta.RevClears
	local wipes = meta.RevWipes
	local evidence = clears + wipes
	if attempts <= 0 then
		return "No real challengers on this revision yet — invite a friend."
	end
	if attempts == 1 and clears + wipes + meta.RevAbandons >= 1 then
		return "First real challenger recorded on this revision."
	end
	if evidence >= 1 and clears == 0 and wipes >= 1 then
		return "No guest has cleared this revision yet — your traps are working."
	end
	if evidence >= minAttempts then
		local rate = clears / evidence
		local easyRate = tonumber(cfg.ClearRateEasy) or 0.55
		local hardRate = tonumber(cfg.ClearRateHard) or 0.25
		if rate >= easyRate then
			return ("High guest clear rate (%.0f%% of %d finishes) — consider a tougher gate."):format(rate * 100, evidence)
		elseif rate <= hardRate then
			return ("Low guest clear rate (%.0f%% of %d finishes) — challenging course."):format(rate * 100, evidence)
		end
	end
	if meta.FastestGuestClear and meta.FastestGuestClear > 0 then
		return ("Fastest real guest clear: %.2fs"):format(meta.FastestGuestClear)
	end
	return nil
end

function CourseCompetition.PushRecent(meta: CompetitiveMeta, kind: string, name: string, detail: string?)
	local cfg = CourseCompetition.GetConfig()
	local maxN = math.max(1, math.floor(tonumber(cfg.RecentActivityMax) or 8))
	table.insert(meta.Recent, 1, {
		Kind = kind,
		Name = string.sub(name, 1, 24),
		At = os.time(),
		Detail = detail,
	})
	while #meta.Recent > maxN do
		table.remove(meta.Recent)
	end
end

return CourseCompetition
