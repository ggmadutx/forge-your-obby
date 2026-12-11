--!strict
--[[
	Sprint 04 — Architect recognition + weekly objective evaluation.

	Recognition is earned from authoritative construction / traversal / real-guest
	evidence. Rank never decreases on course edits. No economy multipliers.

	Thresholds below are PROPOSED (not empirically validated cohorts).
	Tune via GameConfig.ArchitectRecognition.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameConfig = require(ReplicatedStorage.Shared.GameConfig)

local ArchitectRecognition = {}

export type RankId = "Apprentice" | "Forgemaster" | "CourseEngineer" | "ArenaArchitect" | "LegendaryArchitect"

export type Evidence = {
	FtueStep: number,
	HasManualPiece: boolean,
	CourseVerified: boolean,
	HasHeavyPushGate: boolean,
	UniquePieceTypes: number,
	CompLifeAttempts: number,
	CompLifeClears: number,
	CompLifeWipes: number,
	GuestCompletions: number,
	HasVerifiedBestTime: boolean,
	Rebirths: number,
}

export type WeeklyFlags = {
	PlaceVerify: boolean,
	GuestClearOther: boolean,
	EditAfterGuest: boolean,
	PersonalBest: boolean,
	VarietyCount: number,
	ShowcaseOrMastery: boolean,
}

local RANK_ORDER: { RankId } = {
	"Apprentice",
	"Forgemaster",
	"CourseEngineer",
	"ArenaArchitect",
	"LegendaryArchitect",
}

function ArchitectRecognition.GetConfig(): any
	return if type(GameConfig.ArchitectRecognition) == "table" then GameConfig.ArchitectRecognition else {}
end

function ArchitectRecognition.GetWeeklyConfig(): any
	return if type(GameConfig.WeeklyArchitectObjectives) == "table" then GameConfig.WeeklyArchitectObjectives else {}
end

function ArchitectRecognition.RankIndex(rank: string): number
	for i, id in ipairs(RANK_ORDER) do
		if id == rank then
			return i
		end
	end
	return 0
end

function ArchitectRecognition.RankLabel(rank: string): string
	local cfg = ArchitectRecognition.GetConfig()
	local labels = if type(cfg.Labels) == "table" then cfg.Labels else nil
	if labels and type(labels[rank]) == "string" then
		return labels[rank]
	end
	-- Directional names reconciled (no collision with VIPArchitect gamepass label)
	if rank == "Apprentice" then
		return "Apprentice"
	elseif rank == "Forgemaster" then
		return "Forgemaster"
	elseif rank == "CourseEngineer" then
		return "Course Engineer"
	elseif rank == "ArenaArchitect" then
		return "Arena Architect"
	elseif rank == "LegendaryArchitect" then
		return "Legendary Architect"
	end
	return "Architect"
end

function ArchitectRecognition.MaxRank(a: string, b: string): string
	if ArchitectRecognition.RankIndex(a) >= ArchitectRecognition.RankIndex(b) then
		return if ArchitectRecognition.RankIndex(a) > 0 then a else "Apprentice"
	end
	return b
end

function ArchitectRecognition.EvaluateRank(ev: Evidence): RankId
	local cfg = ArchitectRecognition.GetConfig()
	local t = if type(cfg.Thresholds) == "table" then cfg.Thresholds else {}

	local lifeClears = math.max(0, math.floor(ev.CompLifeClears))
	local lifeAttempts = math.max(0, math.floor(ev.CompLifeAttempts))
	local unique = math.max(0, math.floor(ev.UniquePieceTypes))
	-- GuestCompletions is a royalty/mastery counter — not used for Legendary (05A integrity)

	local legendaryClears = math.max(8, math.floor(tonumber(t.LegendaryLifeClears) or 12))
	local legendaryAttempts = math.max(15, math.floor(tonumber(t.LegendaryLifeAttempts) or 20))
	local arenaAttempts = math.max(3, math.floor(tonumber(t.ArenaLifeAttempts) or 5))
	local engineerClears = math.max(2, math.floor(tonumber(t.EngineerLifeClears) or 3))
	local engineerUnique = math.max(3, math.floor(tonumber(t.EngineerUniquePieces) or 4))

	--[[
		Legendary (integrity): requires verified manual architecture PLUS sustained
		real-guest clears. GuestCompletions alone is NOT sufficient — one cooperating
		friend farming clears must not mint Legendary. Recognition uses CompLifeClears.
		Attempts+PB path still requires a minimum clear floor (anti-wipe-farm).
	]]
	local legendaryClearFloor = math.max(2, math.floor(legendaryClears / 3))
	if ev.CourseVerified
		and ev.HasManualPiece
		and (
			lifeClears >= legendaryClears
			or (lifeAttempts >= legendaryAttempts and ev.HasVerifiedBestTime and lifeClears >= legendaryClearFloor)
		)
	then
		return "LegendaryArchitect"
	end

	-- Arena Architect: verified course + real guest participation + manual construction
	if ev.CourseVerified and ev.HasManualPiece and lifeAttempts >= arenaAttempts then
		return "ArenaArchitect"
	end

	-- Course Engineer: variety OR multiple real guest clears
	if unique >= engineerUnique or lifeClears >= engineerClears then
		return "CourseEngineer"
	end

	-- Forgemaster: Heavy Push construction path (solo-friendly)
	if ev.HasHeavyPushGate or (ev.CourseVerified and ev.HasManualPiece) then
		return "Forgemaster"
	end

	-- Apprentice: finished core FTUE or first meaningful build
	if ev.FtueStep >= 5 or ev.HasManualPiece or ev.CourseVerified then
		return "Apprentice"
	end

	return "Apprentice"
end

function ArchitectRecognition.CountUniquePieceTypes(segments: { any }): number
	if type(segments) ~= "table" then
		return 0
	end
	local seen: { [string]: boolean } = {}
	local n = 0
	for _, seg in ipairs(segments) do
		local pieceId = if type(seg) == "table" then tostring(seg.Type or "") else tostring(seg)
		local resolved = if type(GameConfig.ResolveObstacleId) == "function"
			then (GameConfig.ResolveObstacleId(pieceId) or pieceId)
			else pieceId
		if resolved ~= "" and not seen[resolved] then
			seen[resolved] = true
			n += 1
		end
	end
	return n
end

function ArchitectRecognition.SegmentsHaveManual(segments: { any }, starterCount: number): boolean
	local count = if type(segments) == "table" then #segments else 0
	local starter = math.max(1, math.floor(starterCount))
	return count > starter
end

function ArchitectRecognition.SegmentsHaveHeavyPushGate(segments: { any }): boolean
	if type(segments) ~= "table" then
		return false
	end
	for _, seg in ipairs(segments) do
		local pType = if type(seg) == "table" then tostring(seg.Type or "") else tostring(seg)
		local resolved = if type(GameConfig.ResolveObstacleId) == "function"
			then (GameConfig.ResolveObstacleId(pType) or pType)
			else pType
		if resolved == "HeavyPushGate" or pType == "HeavyPushGate" or pType == "Gate" then
			return true
		end
	end
	return false
end

function ArchitectRecognition.CreateDefaultRetentionMeta(): any
	return {
		ArchitectRank = "Apprentice",
		WeeklyWeekUtc = -1,
		Weekly = {
			PlaceVerify = false,
			GuestClearOther = false,
			EditAfterGuest = false,
			PersonalBest = false,
			VarietyTypes = {},
			ShowcaseOrMastery = false,
		},
		LastReturnSummaryAt = 0,
	}
end

function ArchitectRecognition.HydrateRetentionMeta(raw: any): any
	local meta = ArchitectRecognition.CreateDefaultRetentionMeta()
	if type(raw) ~= "table" then
		return meta
	end
	if type(raw.ArchitectRank) == "string" and ArchitectRecognition.RankIndex(raw.ArchitectRank) > 0 then
		meta.ArchitectRank = raw.ArchitectRank
	end
	meta.WeeklyWeekUtc = math.floor(tonumber(raw.WeeklyWeekUtc) or -1)
	meta.LastReturnSummaryAt = math.max(0, math.floor(tonumber(raw.LastReturnSummaryAt) or 0))
	if type(raw.Weekly) == "table" then
		meta.Weekly.PlaceVerify = raw.Weekly.PlaceVerify == true
		meta.Weekly.GuestClearOther = raw.Weekly.GuestClearOther == true
		meta.Weekly.EditAfterGuest = raw.Weekly.EditAfterGuest == true
		meta.Weekly.PersonalBest = raw.Weekly.PersonalBest == true
		meta.Weekly.ShowcaseOrMastery = raw.Weekly.ShowcaseOrMastery == true
		local types = {}
		if type(raw.Weekly.VarietyTypes) == "table" then
			local n = 0
			for k, v in pairs(raw.Weekly.VarietyTypes) do
				if type(k) == "string" and v == true and n < 12 then
					types[k] = true
					n += 1
				end
			end
		end
		meta.Weekly.VarietyTypes = types
	end
	return meta
end

function ArchitectRecognition.EnsureWeeklyWeek(meta: any, weekIndex: number)
	local week = math.floor(weekIndex)
	if meta.WeeklyWeekUtc == week then
		return false
	end
	meta.WeeklyWeekUtc = week
	meta.Weekly = {
		PlaceVerify = false,
		GuestClearOther = false,
		EditAfterGuest = false,
		PersonalBest = false,
		VarietyTypes = {},
		ShowcaseOrMastery = false,
	}
	return true
end

function ArchitectRecognition.WeeklyProgress(meta: any): (number, number, WeeklyFlags)
	local w = meta.Weekly
	local varietyN = 0
	if type(w.VarietyTypes) == "table" then
		for _, v in pairs(w.VarietyTypes) do
			if v == true then
				varietyN += 1
			end
		end
	end
	local needVariety = math.max(2, math.floor(tonumber(ArchitectRecognition.GetWeeklyConfig().VarietyPieceTypes) or 3))
	local flags: WeeklyFlags = {
		PlaceVerify = w.PlaceVerify == true,
		GuestClearOther = w.GuestClearOther == true,
		EditAfterGuest = w.EditAfterGuest == true,
		PersonalBest = w.PersonalBest == true,
		VarietyCount = varietyN,
		ShowcaseOrMastery = w.ShowcaseOrMastery == true,
	}
	local done = 0
	local total = 6
	if flags.PlaceVerify then
		done += 1
	end
	if flags.GuestClearOther then
		done += 1
	end
	if flags.EditAfterGuest then
		done += 1
	end
	if flags.PersonalBest then
		done += 1
	end
	if varietyN >= needVariety then
		done += 1
	end
	if flags.ShowcaseOrMastery then
		done += 1
	end
	return done, total, flags
end

function ArchitectRecognition.WeeklySummaryLine(meta: any): string
	local done, total, flags = ArchitectRecognition.WeeklyProgress(meta)
	local needVariety = math.max(2, math.floor(tonumber(ArchitectRecognition.GetWeeklyConfig().VarietyPieceTypes) or 3))
	return ("Week %d/%d · Verify:%s GuestClear:%s Edit:%s PB:%s Variety:%d/%d Showcase:%s"):format(
		done,
		total,
		if flags.PlaceVerify then "✓" else "·",
		if flags.GuestClearOther then "✓" else "·",
		if flags.EditAfterGuest then "✓" else "·",
		if flags.PersonalBest then "✓" else "·",
		flags.VarietyCount,
		needVariety,
		if flags.ShowcaseOrMastery then "✓" else "·"
	)
end

return ArchitectRecognition
