--!strict
--[[
	Onboarding + retention analytics.

	V1 funnel "CoreOnboardingLoop" is UNCHANGED for historical continuity.
	It is DEPRECATED for activation analysis.

	V2 (multi-session onboarding):
	- ActivationLoop_v2      → cohort "new" only (genuine new-player conversion).
	- Partial players        → NEVER write funnel steps into ActivationLoop_v2.
	  They emit ActivationV2_PartialStep customs (value = step) so dashboards can
	  analyze partial progress without Roblox auto-completing skipped funnel steps
	  that would inflate new-player conversion if shared.
	- Veterans               → ActivationV2_SkippedVeteran; no fabricated history.

	Enrollment customs (once): ActivationV2_CohortNew | ActivationV2_CohortPartial.

	Crash window: milestones are marked in-memory and piggybacked on the next
	existing SaveProfileNow / RequestSaveSoon. Not exactly-once across failures.
]]

local AnalyticsService = game:GetService("AnalyticsService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage.Shared.Remotes)
local GameConfig = require(ReplicatedStorage.Shared.GameConfig)

local AnalyticsTracker = {}

local FUNNEL_V1 = "CoreOnboardingLoop"
-- New-player activation only (partial must not share this funnel).
local FUNNEL_V2_NEW = "ActivationLoop_v2"

local V2_STEP_NAMES: { [number]: string } = {
	[1] = "Profile_Ready",
	[2] = "First_Starter_Run_Started",
	[3] = "Starter_Lane_Cleared",
	[4] = "First_Ore_Mined",
	[5] = "Anvil_Dumbbells_Crafted",
	[6] = "Heavy_Push_Unlocked",
	[7] = "First_HeavyPushGate_Placed",
	[8] = "Upgraded_Course_Verified",
}

local sessionIdsByUserId: { [number]: string } = {}
local loggedStepsByUserId: { [number]: { [number]: boolean } } = {}
local sessionStartedAtByUserId: { [number]: number } = {}
local customOnceByUserId: { [number]: { [string]: boolean } } = {}

local emitFailCount = 0
local lastEmitFailWarnAt = 0
local clientMetricLastAt: { [number]: { [string]: number } } = {}

local function analyticsCfg(): any
	return if type(GameConfig.Analytics) == "table" then GameConfig.Analytics else nil
end

local function softLaunchDiagEnabled(): boolean
	local soft = if type(GameConfig.SoftLaunch) == "table" then GameConfig.SoftLaunch else nil
	if soft and soft.PlacementDiagnostics == false then
		return false
	end
	return soft == nil or soft.Enabled ~= false
end

local function noteEmitFailure(context: string)
	emitFailCount += 1
	local now = os.clock()
	if (now - lastEmitFailWarnAt) < 30 then
		return
	end
	lastEmitFailWarnAt = now
	warn(("[Analytics] emit failed (%s) · localFails=%d · gameplay unaffected"):format(context, emitFailCount))
end

local function safeFunnel(player: Player, funnelName: string, sessionId: string, step: number, stepName: string)
	local ok = pcall(function()
		AnalyticsService:LogFunnelStepEvent(player, funnelName, sessionId, step, stepName)
	end)
	if not ok then
		noteEmitFailure(funnelName .. ":" .. tostring(step))
	end
end

local function safeCustom(player: Player, eventName: string, value: number?)
	local ok = pcall(function()
		local num = tonumber(value)
		if num then
			AnalyticsService:LogCustomEvent(player, eventName, num)
		else
			AnalyticsService:LogCustomEvent(player, eventName)
		end
	end)
	if not ok then
		noteEmitFailure(eventName)
		-- Never recursively call AnalyticsService for AnalyticsEmitFailed
	end
end

function AnalyticsTracker.GetEmitFailCount(): number
	return emitFailCount
end

function AnalyticsTracker.EnsureMeta(profile: any): any
	if type(profile) ~= "table" then
		return nil
	end
	if type(profile.AnalyticsMeta) ~= "table" then
		profile.AnalyticsMeta = {}
	end
	local meta = profile.AnalyticsMeta
	if type(meta.V2) ~= "table" then
		meta.V2 = {}
	end
	local v2 = meta.V2
	if type(v2.Steps) ~= "table" then
		v2.Steps = {}
	end
	v2.ManualPlace = v2.ManualPlace == true
	v2.OwnClearWithManualPiece = v2.OwnClearWithManualPiece == true
	v2.GuestCourseAttempt = v2.GuestCourseAttempt == true
	v2.BuilderActivated = v2.BuilderActivated == true
	v2.FirstHeavyPushGatePlaced = v2.FirstHeavyPushGatePlaced == true
	v2.UpgradedCourseVerified = v2.UpgradedCourseVerified == true
	v2.FirstCourseVerified = v2.FirstCourseVerified == true
	v2.HadRealGuestActivity = v2.HadRealGuestActivity == true
	v2.CourseRevision = math.max(0, math.floor(tonumber(v2.CourseRevision) or 0))
	v2.LastVerifiedRevision = math.max(0, math.floor(tonumber(v2.LastVerifiedRevision) or 0))
	v2.PendingGuestEditCredit = v2.PendingGuestEditCredit == true
	if type(v2.Cohort) ~= "string" then
		v2.Cohort = nil
	end
	if type(v2.FunnelSessionId) ~= "string" or v2.FunnelSessionId == "" then
		v2.FunnelSessionId = nil
	end
	return meta
end

export type V2Cohort = "new" | "partial" | "veteran"

function AnalyticsTracker.ClassifyCohort(profile: any): V2Cohort
	if type(profile) ~= "table" then
		return "veteran"
	end
	local ftue = math.max(0, math.floor(tonumber(profile.FtueStep) or 0))
	local trophies = math.max(0, math.floor(tonumber(profile.Currency and profile.Currency.Trophies) or 0))
	local segments = if type(profile.ObbySegments) == "table" then #profile.ObbySegments else 0
	local abilities = if type(profile.UnlockedAbilities) == "table" then profile.UnlockedAbilities else {}
	local hasHeavy = abilities.HeavyPush == true
	local hasEquip = false
	if type(profile.OwnedEquipment) == "table" then
		for _, owned in pairs(profile.OwnedEquipment) do
			if owned == true then
				hasEquip = true
				break
			end
		end
	end
	if type(profile.GymEquipment) == "table" then
		for _, owned in pairs(profile.GymEquipment) do
			if owned == true or type(owned) == "string" then
				hasEquip = true
				break
			end
		end
	end

	-- Veterans: finished FTUE or clear mid/late progress — never fabricate V2 history
	if ftue >= 5 or hasHeavy then
		return "veteran"
	end
	if trophies >= 50 and ftue >= 2 then
		return "veteran"
	end
	if ftue == 0 and (trophies > 0 or segments > 8 or hasEquip) then
		return "veteran"
	end
	if ftue >= 1 and ftue <= 4 then
		return "partial"
	end
	-- Brand-new / pre-seed FTUE 0 with no meaningful progress
	return "new"
end

local function courseHasHeavyPushGate(profile: any): boolean
	if type(profile) ~= "table" or type(profile.ObbySegments) ~= "table" then
		return false
	end
	for _, seg in ipairs(profile.ObbySegments) do
		local pType = if type(seg) == "table" then tostring(seg.Type) else tostring(seg)
		if pType == "HeavyPushGate" then
			return true
		end
	end
	return false
end

local function ownsAnvil(profile: any): boolean
	if type(profile.OwnedEquipment) == "table" and profile.OwnedEquipment.AnvilDumbbells == true then
		return true
	end
	if type(profile.GymEquipment) == "table" then
		if profile.GymEquipment.AnvilDumbbells == true then
			return true
		end
		for _, owned in ipairs(profile.GymEquipment) do
			if owned == "AnvilDumbbells" then
				return true
			end
		end
	end
	return false
end

--- Reliable progress → highest contiguous V2 step already completed (for partial backfill).
function AnalyticsTracker.InferCompletedV2Step(profile: any): number
	if type(profile) ~= "table" then
		return 0
	end
	local meta = AnalyticsTracker.EnsureMeta(profile)
	local v2 = meta and meta.V2
	if v2 and v2.UpgradedCourseVerified == true then
		return 8
	end
	if v2 and v2.FirstHeavyPushGatePlaced == true then
		return 7
	end
	if courseHasHeavyPushGate(profile) then
		return 7
	end
	local abilities = if type(profile.UnlockedAbilities) == "table" then profile.UnlockedAbilities else {}
	if abilities.HeavyPush == true then
		return 6
	end
	local ftue = math.max(0, math.floor(tonumber(profile.FtueStep) or 0))
	if ownsAnvil(profile) or ftue >= 4 then
		return 5
	end
	if ftue >= 3 then
		return 4
	end
	if ftue >= 2 then
		return 3
	end
	-- FtueStep >= 1 means seed advanced guide; starter run may not have started yet
	if ftue >= 1 then
		return 1
	end
	return 0
end

function AnalyticsTracker.IsV2Enrolled(profile: any): boolean
	local meta = AnalyticsTracker.EnsureMeta(profile)
	if not meta then
		return false
	end
	local cohort = meta.V2.Cohort
	return cohort == "new" or cohort == "partial"
end

function AnalyticsTracker.BumpCourseRevision(profile: any): number
	local meta = AnalyticsTracker.EnsureMeta(profile)
	if not meta then
		return 0
	end
	meta.V2.CourseRevision = math.max(0, math.floor(tonumber(meta.V2.CourseRevision) or 0)) + 1
	return meta.V2.CourseRevision
end

function AnalyticsTracker.MarkRealGuestActivity(profile: any)
	local meta = AnalyticsTracker.EnsureMeta(profile)
	if not meta then
		return
	end
	meta.V2.HadRealGuestActivity = true
	meta.V2.PendingGuestEditCredit = true
end

function AnalyticsTracker.TryCourseEditedAfterGuest(player: Player, profile: any): boolean
	local meta = AnalyticsTracker.EnsureMeta(profile)
	if not meta or meta.V2.PendingGuestEditCredit ~= true then
		return false
	end
	meta.V2.PendingGuestEditCredit = false
	AnalyticsTracker.LogCustom(player, "CourseEditedAfterGuest", 1, "course_edit_after_guest_" .. tostring(meta.V2.CourseRevision))
	return true
end

function AnalyticsTracker.TryBuilderActivated(player: Player, profile: any)
	local meta = AnalyticsTracker.EnsureMeta(profile)
	if not meta or meta.V2.BuilderActivated == true then
		return
	end
	local v2 = meta.V2
	if v2.ManualPlace == true and v2.OwnClearWithManualPiece == true and v2.GuestCourseAttempt == true then
		v2.BuilderActivated = true
		AnalyticsTracker.LogCustom(player, "BuilderActivated", 1, "builder_activated_once")
	end
end

function AnalyticsTracker.MarkBuilderManualPlace(player: Player, profile: any)
	local meta = AnalyticsTracker.EnsureMeta(profile)
	if not meta then
		return
	end
	meta.V2.ManualPlace = true
	AnalyticsTracker.TryBuilderActivated(player, profile)
end

function AnalyticsTracker.MarkBuilderOwnClearWithManual(player: Player, profile: any)
	local meta = AnalyticsTracker.EnsureMeta(profile)
	if not meta then
		return
	end
	meta.V2.OwnClearWithManualPiece = true
	AnalyticsTracker.TryBuilderActivated(player, profile)
end

function AnalyticsTracker.MarkBuilderGuestAttempt(player: Player, profile: any)
	local meta = AnalyticsTracker.EnsureMeta(profile)
	if not meta then
		return
	end
	meta.V2.GuestCourseAttempt = true
	AnalyticsTracker.TryBuilderActivated(player, profile)
end

function AnalyticsTracker.StartPlayerSession(player: Player)
	sessionIdsByUserId[player.UserId] = HttpService:GenerateGUID(false)
	loggedStepsByUserId[player.UserId] = {}
	customOnceByUserId[player.UserId] = {}
	sessionStartedAtByUserId[player.UserId] = os.clock()
	-- V1 unchanged
	AnalyticsTracker.LogStep(player, 1, "Spawned_In_Plaza")
	AnalyticsTracker.LogCustom(player, "SessionStart")
end

function AnalyticsTracker.LogStep(player: Player, stepNumber: number, stepName: string)
	local step = math.floor(tonumber(stepNumber) or 0)
	if step < 1 or type(stepName) ~= "string" or stepName == "" then
		return
	end

	if not loggedStepsByUserId[player.UserId] then
		AnalyticsTracker.StartPlayerSession(player)
		if step == 1 then
			return
		end
	end

	local userSteps = loggedStepsByUserId[player.UserId]
	if not userSteps or userSteps[step] then
		return
	end
	userSteps[step] = true

	local sessionId = sessionIdsByUserId[player.UserId] or HttpService:GenerateGUID(false)
	sessionIdsByUserId[player.UserId] = sessionId
	safeFunnel(player, FUNNEL_V1, sessionId, step, stepName)
end

function AnalyticsTracker.LogCustom(player: Player, eventName: string, value: number?, onceKey: string?)
	if type(eventName) ~= "string" or eventName == "" then
		return
	end
	if onceKey then
		local bag = customOnceByUserId[player.UserId]
		if not bag then
			bag = {}
			customOnceByUserId[player.UserId] = bag
		end
		if bag[onceKey] then
			return
		end
		bag[onceKey] = true
	end
	safeCustom(player, eventName, value)
end

local function markStepLocal(v2: any, step: number)
	local stepKey = tostring(step)
	v2.Steps[stepKey] = true
end

local function hasStepLocal(v2: any, step: number): boolean
	local stepKey = tostring(step)
	return v2.Steps[stepKey] == true or v2.Steps[step] == true
end

--- New cohort → ActivationLoop_v2 funnel. Partial → custom only (no shared funnel).
local function emitV2Step(player: Player, profile: any, step: number)
	local meta = AnalyticsTracker.EnsureMeta(profile)
	if not meta or not AnalyticsTracker.IsV2Enrolled(profile) then
		return
	end
	local v2 = meta.V2
	if hasStepLocal(v2, step) then
		return
	end
	local name = V2_STEP_NAMES[step]
	if not name then
		return
	end
	markStepLocal(v2, step)

	if v2.Cohort == "new" then
		local sid = v2.FunnelSessionId
		if type(sid) ~= "string" or sid == "" then
			sid = HttpService:GenerateGUID(false)
			v2.FunnelSessionId = sid
		end
		safeFunnel(player, FUNNEL_V2_NEW, sid, step, name)
	elseif v2.Cohort == "partial" then
		-- Independent of new funnel; value = step for Explore breakdowns
		AnalyticsTracker.LogCustom(player, "ActivationV2_PartialStep", step, "v2_partial_step_" .. tostring(step))
	end
end

--- Enroll new/partial; never backfill reconstructed milestones into the new-player funnel.
function AnalyticsTracker.OnProfileReady(player: Player, profile: any)
	local meta = AnalyticsTracker.EnsureMeta(profile)
	if not meta then
		return
	end
	local v2 = meta.V2
	if type(v2.Cohort) ~= "string" then
		v2.Cohort = AnalyticsTracker.ClassifyCohort(profile)
	end

	if v2.Cohort == "veteran" then
		AnalyticsTracker.LogCustom(player, "ActivationV2_SkippedVeteran", 1, "v2_skip_veteran")
		return
	end

	if type(v2.FunnelSessionId) ~= "string" or v2.FunnelSessionId == "" then
		v2.FunnelSessionId = HttpService:GenerateGUID(false)
	end

	if v2.Cohort == "new" then
		AnalyticsTracker.LogCustom(player, "ActivationV2_CohortNew", 1, "v2_cohort_new")
		emitV2Step(player, profile, 1)
		return
	end

	-- Partial: seed local step marks from profile so we don't re-ask past beats,
	-- but do NOT emit funnel events (would auto-complete skips / pollute New).
	AnalyticsTracker.LogCustom(player, "ActivationV2_CohortPartial", 1, "v2_cohort_partial")
	local inferred = AnalyticsTracker.InferCompletedV2Step(profile)
	for s = 1, math.min(inferred, 7) do
		markStepLocal(v2, s)
	end
	if v2.UpgradedCourseVerified == true then
		markStepLocal(v2, 8)
	end
	-- Resume marker: highest already-complete step (analysis only)
	AnalyticsTracker.LogCustom(player, "ActivationV2_PartialResume", inferred, "v2_partial_resume")
end

function AnalyticsTracker.LogV2Step(player: Player, profile: any, stepNumber: number)
	local step = math.floor(tonumber(stepNumber) or 0)
	if step < 1 or step > 8 then
		return
	end
	emitV2Step(player, profile, step)
end

function AnalyticsTracker.LogPlacementDiag(player: Player, eventName: string, valueMs: number)
	if not softLaunchDiagEnabled() then
		return
	end
	local cfg = analyticsCfg()
	local rate = if cfg then tonumber(cfg.PlacementDiagSampleRate) else 1
	rate = math.clamp(rate or 1, 0, 1)
	if rate < 1 and math.random() > rate then
		return
	end
	local ms = math.max(0, math.floor(tonumber(valueMs) or 0))
	AnalyticsTracker.LogCustom(player, eventName, ms)
end

function AnalyticsTracker.LogSessionEnd(player: Player)
	local started = sessionStartedAtByUserId[player.UserId]
	if not started then
		return
	end
	local seconds = math.max(0, math.floor(os.clock() - started))
	AnalyticsTracker.LogCustom(player, "SessionEnd", seconds)
end

function AnalyticsTracker.ClearPlayerSession(player: Player)
	AnalyticsTracker.LogSessionEnd(player)
	sessionIdsByUserId[player.UserId] = nil
	loggedStepsByUserId[player.UserId] = nil
	sessionStartedAtByUserId[player.UserId] = nil
	customOnceByUserId[player.UserId] = nil
	clientMetricLastAt[player.UserId] = nil
end

Players.PlayerRemoving:Connect(function(player: Player)
	AnalyticsTracker.ClearPlayerSession(player)
end)

local function clientMetricAllowed(metricName: string): boolean
	return metricName == "DockZone"
		or metricName == "LaneBrowseOpen"
		or metricName == "LaneBrowserSelect"
		or metricName == "SpectateStarted"
		or metricName == "PlacementRoundTripMs"
		or metricName == "ChallengePromptOpen"
		or metricName == "ReturnSummaryShown"
		or metricName == "ReturnSummaryDismiss"
		or metricName == "RematchInitiate"
end

local clientMetric = Remotes.GetEvent("ClientMetric")
clientMetric.OnServerEvent:Connect(function(player: Player, metricName: any, value: any)
	if typeof(player) ~= "Instance" or not player:IsA("Player") then
		return
	end
	if type(metricName) ~= "string" or metricName == "" or not clientMetricAllowed(metricName) then
		return
	end

	local cfg = analyticsCfg()
	local minInterval = if cfg then tonumber(cfg.ClientMetricMinIntervalSeconds) else 0.35
	minInterval = math.clamp(minInterval or 0.35, 0.1, 5)
	local bag = clientMetricLastAt[player.UserId]
	if not bag then
		bag = {}
		clientMetricLastAt[player.UserId] = bag
	end
	local now = os.clock()
	if (now - (bag[metricName] or 0)) < minInterval then
		return
	end
	bag[metricName] = now

	if metricName == "DockZone" and type(value) == "string" then
		local zone = value
		if zone == "Quarry" or zone == "Gym" or zone == "Plaza" then
			AnalyticsTracker.LogCustom(player, "DockZone_" .. zone, nil, "dock_" .. zone)
		end
	elseif metricName == "LaneBrowseOpen" then
		AnalyticsTracker.LogCustom(player, "LaneBrowseOpen", nil, "browse_once")
	elseif metricName == "LaneBrowserSelect" then
		-- value must not carry userIds — always emit numeric 1
		AnalyticsTracker.LogCustom(player, "LaneBrowserSelect", 1)
	elseif metricName == "SpectateStarted" then
		AnalyticsTracker.LogCustom(player, "SpectateStarted", 1)
	elseif metricName == "ReturnSummaryShown" then
		AnalyticsTracker.LogCustom(player, "ReturnSummaryShown", 1)
	elseif metricName == "ReturnSummaryDismiss" then
		AnalyticsTracker.LogCustom(player, "ReturnSummaryDismiss", 1)
	elseif metricName == "RematchInitiate" then
		AnalyticsTracker.LogCustom(player, "RematchInitiate", 1)
	elseif metricName == "ChallengePromptOpen" then
		AnalyticsTracker.LogCustom(player, "ChallengePromptOpen", 1)
	elseif metricName == "PlacementRoundTripMs" then
		local ms = tonumber(value)
		if ms and ms == ms and ms >= 0 and ms < 120000 then
			AnalyticsTracker.LogPlacementDiag(player, "PlacementRoundTripMs", ms)
		end
	end
end)

return AnalyticsTracker
