--!strict
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")
local CollectionService = game:GetService("CollectionService")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local ArchitectRecognition = require(ReplicatedStorage.Shared.ArchitectRecognition)
local DataManager = require(ServerScriptService.Server.DataManager)
local ObstacleRuntime = require(script.Parent:WaitForChild("ObstacleRuntime"))
local FeaturedLanes = require(script.Parent:WaitForChild("FeaturedLanes"))
local AnalyticsTracker = require(script.Parent:WaitForChild("AnalyticsTracker"))
local DressKitBuilder = require(script.Parent:WaitForChild("DressKitBuilder"))
local WorldIdentityBuilder = require(script.Parent:WaitForChild("WorldIdentityBuilder"))
local PieceSpecs = require(ReplicatedStorage.Shared.PieceSpecs)
local LanePath = require(ReplicatedStorage.Shared.LanePath)
local PIECE_SPECS = PieceSpecs

-- Ensure procedural kits exist even if bootstrap order races
DressKitBuilder.EnsureAll()

local pieceKits = if type(GameConfig.Assets) == "table" and type(GameConfig.Assets.PieceKits) == "table"
	then GameConfig.Assets.PieceKits
	else {}

local function findPieceKitTemplate(templateName: string): Instance?
	local exact = ServerStorage:FindFirstChild(templateName, true)
	if exact and (exact:IsA("Model") or exact:IsA("BasePart")) then
		return exact
	end
	local wanted = string.lower(templateName)
	for _, d in ipairs(ServerStorage:GetDescendants()) do
		if (d:IsA("Model") or d:IsA("BasePart")) and string.lower(d.Name) == wanted then
			return d
		end
	end
	return nil
end

-- Visual-only dress; gameplay Part stays the collision / touch authority
local function dressSegmentWithKit(segmentPart: BasePart, pieceType: string)
	local kitName = pieceKits[pieceType]
	if type(kitName) ~= "string" or kitName == "" then
		return
	end
	local template = findPieceKitTemplate(kitName)
	if not template then
		return
	end
	local existing = segmentPart:FindFirstChild("PieceKitVisual")
	if existing then
		existing:Destroy()
	end
	local clone = template:Clone()
	clone.Name = "PieceKitVisual"
	local function flagDeco(part: BasePart)
		part.Anchored = true
		part.CanCollide = false
		part.CanTouch = false
		part.CanQuery = false
		part.Massless = true
	end
	if clone:IsA("BasePart") then
		flagDeco(clone)
	end
	for _, d in ipairs(clone:GetDescendants()) do
		if d:IsA("BasePart") then
			flagDeco(d)
		end
	end
	if clone:IsA("BasePart") then
		clone.CFrame = segmentPart.CFrame
		clone.Parent = segmentPart
	elseif clone:IsA("Model") then
		if not clone.PrimaryPart then
			local primary = clone:FindFirstChild("KitRoot") or clone:FindFirstChildWhichIsA("BasePart", true)
			if primary and primary:IsA("BasePart") then
				clone.PrimaryPart = primary
			end
		end
		clone.Parent = segmentPart
		pcall(function()
			-- Prefer PrimaryPart (KitRoot) footprint over full decorative bbox so spires don't underscale
			local fitSize = if clone.PrimaryPart then clone.PrimaryPart.Size else nil
			if not fitSize then
				local _, bbox = clone:GetBoundingBox()
				fitSize = bbox
			end
			if fitSize and fitSize.X > 0.2 and fitSize.Y > 0.2 and fitSize.Z > 0.2 then
				local sx = segmentPart.Size.X / fitSize.X
				local sy = segmentPart.Size.Y / fitSize.Y
				local sz = segmentPart.Size.Z / fitSize.Z
				local s = math.clamp(math.min(sx, sy, sz), 0.35, 3)
				if math.abs(s - 1) > 0.05 then
					clone:ScaleTo(s)
				end
			end
			clone:PivotTo(segmentPart.CFrame)
		end)
	else
		clone:Destroy()
	end
end

local FRIEND_COOP_TROPHY_MULT = 1.15
local function getFtueStarterTrophies(): number
	local moments = if type(GameConfig.FirstMoments) == "table" then GameConfig.FirstMoments else nil
	local n = if moments then tonumber(moments.StarterClearTrophies) else nil
	return math.max(1, math.floor(n or 10))
end

local function getStarterLaneStoneCount(): number
	local moments = if type(GameConfig.FirstMoments) == "table" then GameConfig.FirstMoments else nil
	local n = if moments then tonumber(moments.StarterLaneStoneCount) else nil
	return math.clamp(math.floor(n or 3), 1, 8)
end

local function shouldSpawnAtStartPad(profile: any): boolean
	local moments = if type(GameConfig.FirstMoments) == "table" then GameConfig.FirstMoments else nil
	if moments and moments.SpawnAtStartPadWhileFtue == false then
		return false
	end
	local step = math.max(0, math.floor(tonumber(profile.FtueStep) or 0))
	return step < 2
end

-- Phase 1: seed a short StoneBlock path so brand-new players can run before mining/gym.
-- Must NOT run before FtueStep is set — empty seeded segments + FtueStep 0 would look like "legacy" skip.
local function ensureStarterLaneSeed(player: Player, profile: any): boolean
	if type(profile.ObbySegments) ~= "table" then
		profile.ObbySegments = {}
	end
	local ftue = math.max(0, math.floor(tonumber(profile.FtueStep) or 0))
	if #profile.ObbySegments > 0 or ftue > 1 or profile.StarterLaneSeeded == true then
		return false
	end
	local count = getStarterLaneStoneCount()
	local seeded = {}
	for _ = 1, count do
		table.insert(seeded, { Type = "StoneBlock", Turn = "Forward", Mutation = "Standard" })
	end
	profile.ObbySegments = seeded
	profile.StarterLaneSeeded = true
	-- Guide beat becomes "run your starter path" (step 1); placing more stone still works later.
	if ftue < 1 then
		profile.FtueStep = 1
	end
	AnalyticsTracker.LogCustom(player, "StarterLaneSeeded", count, "starter_lane_seed")
	return true
end

local function teleportPlayerToOwnStartPad(player: Player)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return
	end
	local folder = obbyFoldersByUserId[player.UserId]
	local startPad = folder and folder:FindFirstChild("StartPad")
	if not (startPad and startPad:IsA("BasePart")) then
		return
	end
	local runSign = tonumber(GameConfig.ObbyLayout and GameConfig.ObbyLayout.LaneRunSign) or 1
	local lookTarget = startPad.Position + Vector3.new(0, 3, runSign * 24)
	root.CFrame = CFrame.lookAt(startPad.Position + Vector3.new(0, 4.5, 0), lookTarget)
end

-- Phase 2: loud owner pings when someone plays their lane (no new economy — toast only on wipe)
local function notifyLaneOwner(ownerUserId: number, kind: string, runnerName: string, extra: any?)
	if ownerUserId <= 0 then
		return
	end
	local owner = Players:GetPlayerByUserId(ownerUserId)
	if not owner then
		return
	end
	feedbackEvent:FireClient(owner, kind, runnerName, extra)
end

local lastSocialBoardRefresh = 0
local function refreshServerRivalryBoard()
	local now = os.clock()
	if (now - lastSocialBoardRefresh) < 2.5 then
		return
	end
	lastSocialBoardRefresh = now
	local zones = Workspace:FindFirstChild("WorldZones")
	local hub = zones and zones:FindFirstChild("HubPlaza")
	local board = hub and hub:FindFirstChild("ServerRivalryBoard", true)
	if not (board and board:IsA("BasePart")) then
		return
	end
	local gui = board:FindFirstChild("RivalryBillboard") :: BillboardGui?
	local body = gui and gui:FindFirstChild("Body", true) :: TextLabel?
	if not body then
		return
	end

	local bestPbName: string? = nil
	local bestPb = math.huge
	local wipeName: string? = nil
	local wipeBest = -1
	local clearName: string? = nil
	local clearBest = -1
	for _, plr in ipairs(Players:GetPlayers()) do
		local pb = tonumber(plr:GetAttribute("VerifiedBestTime")) or 0
		if pb > 0 and pb < bestPb then
			bestPb = pb
			bestPbName = plr.DisplayName
		end
		local fails = math.max(0, math.floor(tonumber(plr:GetAttribute("LaneFails")) or 0))
		if fails > wipeBest then
			wipeBest = fails
			wipeName = plr.DisplayName
		end
		local clears = math.max(0, math.floor(tonumber(plr:GetAttribute("LaneClears")) or 0))
		if clears > clearBest then
			clearBest = clears
			clearName = plr.DisplayName
		end
	end

	local pbLine = if bestPbName and bestPb < math.huge
		then ("Fastest Verified PB\n%s — %.2fs"):format(bestPbName, bestPb)
		else "Fastest Verified PB\n— set one on your lane —"
	local wipeLine = if wipeName and wipeBest > 0
		then ("Most Visitor Wipes Attracted\n%s — %d"):format(wipeName, wipeBest)
		else "Most Visitor Wipes Attracted\n— build mean, watch them bounce —"
	local clearLine = if clearName and clearBest > 0
		then ("Most Clears Hosted\n%s — %d"):format(clearName, clearBest)
		else "Most Clears Hosted\n— get a clear on your course —"
	body.Text = ("%s\n\n%s\n\n%s\n\nTouch any green Start Pad to race."):format(pbLine, wipeLine, clearLine)
end

local CLUTCH_PROGRESS_RATIO = 0.7
-- Phase 9 anti-exploit: speed sanity + segment coverage
local MIN_SECONDS_PER_SEGMENT = 0.42
local REQUIRED_COVERAGE_RATIO = 0.60

-- SocialAndSpectateService owns creation; wait rather than racing a second bindable
local clutchBroadcastBindable = ServerScriptService:WaitForChild("BroadcastClutchRunner", 30) :: BindableEvent

-- Shared server-side BindableEvent helpers
local rebirthBindable = ServerScriptService:FindFirstChild("PlayerRebirthedEvent") :: BindableEvent?
if not rebirthBindable then
	rebirthBindable = Instance.new("BindableEvent")
	rebirthBindable.Name = "PlayerRebirthedEvent"
	rebirthBindable.Parent = ServerScriptService
end

local laneRebuildBindable = ServerScriptService:FindFirstChild("RequestLaneRebuild") :: BindableEvent?
if not laneRebuildBindable then
	laneRebuildBindable = Instance.new("BindableEvent")
	laneRebuildBindable.Name = "RequestLaneRebuild"
	laneRebuildBindable.Parent = ServerScriptService
end

local runEngagedBindable = ServerScriptService:FindFirstChild("ObbyRunEngaged") :: BindableEvent?
if not runEngagedBindable then
	runEngagedBindable = Instance.new("BindableEvent")
	runEngagedBindable.Name = "ObbyRunEngaged"
	runEngagedBindable.Parent = ServerScriptService
end

local PIECE_SPACING_Z = if type(GameConfig.ObbyLayout) == "table"
	then (tonumber(GameConfig.ObbyLayout.PieceSpacingZ) or 16)
	else 16
local LANE_RUN_SIGN = GameConfig.GetLaneRunSign()
local PLOT_WIDTH = 16
local abilityCfg = if type(GameConfig.Abilities) == "table" then GameConfig.Abilities else nil
local pushCfg = if abilityCfg and type(abilityCfg.HeavyPush) == "table" then abilityCfg.HeavyPush else nil
local PUSH_REACH = if pushCfg then (tonumber(pushCfg.PushReach) or 14) else 14
local FINISH_PAD_RADIUS = 8.5
local DEFAULT_ABILITY_COOLDOWN = 1.2

local function getAbilityCooldown(abilityName: string, player: Player?): number
	local def = if abilityCfg then abilityCfg[abilityName] else nil
	local cd = DEFAULT_ABILITY_COOLDOWN
	if type(def) == "table" then
		local raw = tonumber(def.Cooldown)
		if raw == nil then
			cd = DEFAULT_ABILITY_COOLDOWN
		elseif raw <= 0 then
			return 0
		else
			cd = math.max(0.35, raw)
		end
	end
	if player then
		if abilityName == "HeavyPush" and GameConfig.HasRelic(player, "SummitHammer") then
			local effects = GameConfig.GetRelicEffects("SummitHammer")
			local mult = if effects then tonumber(effects.HeavyPushCooldownMult) else nil
			cd *= math.clamp(mult or 0.6, 0.35, 1)
		elseif abilityName == "AirDash" and GameConfig.HasRelic(player, "VoidMaul") then
			local effects = GameConfig.GetRelicEffects("VoidMaul")
			local mult = if effects then tonumber(effects.AirDashCooldownMult) else nil
			cd *= math.clamp(mult or 0.82, 0.35, 1)
		end
	end
	return math.max(0.35, cd)
end

local function getPushReachForPlayer(player: Player): number
	local reach = PUSH_REACH
	if GameConfig.HasRelic(player, "SummitHammer") then
		local effects = GameConfig.GetRelicEffects("SummitHammer")
		reach += math.max(0, tonumber(effects and effects.PushReachBonus) or 5)
	end
	return reach
end

local function courseHasHardPieces(segments: { any }): boolean
	for _, segment in ipairs(segments) do
		local pieceType = if type(segment) == "table" then segment.Type else nil
		if type(pieceType) == "string" then
			local def = GameConfig.ObbyPieces[pieceType]
			if type(def) == "table" then
				local category = tostring(def.Category or "")
				if def.Unbuyable == true or category == "Chaos" or category == "Mastery" then
					return true
				end
			end
		end
	end
	return false
end

local function grantPrestigeChargesToast(player: Player, amount: number, reason: string)
	if amount <= 0 then
		return
	end
	-- Clear finish may still hold the profile busy briefly; wait then grant once.
	local deadline = os.clock() + 8.0
	while player.Parent and DataManager.IsProfileBusy(player) and os.clock() < deadline do
		task.wait(0.05)
	end
	if not player.Parent then
		return
	end
	local ok, msg, grantedRelic = DataManager.AddPrestigeCharges(player, amount, reason)
	if ok and type(msg) == "string" then
		feedbackEvent:FireClient(player, "Info", 0, msg)
		if type(grantedRelic) == "string" and grantedRelic ~= "" then
			local relicDef = if type(GameConfig.PrestigeRelics) == "table" then GameConfig.PrestigeRelics[grantedRelic] else nil
			local label = if type(relicDef) == "table" and type(relicDef.Label) == "string" then relicDef.Label else grantedRelic
			feedbackEvent:FireClient(player, "Info", 0, ("Relic forged: %s"):format(label))
		end
	end
end

-- Guest clear → owner royalty/mastery: queue if owner profile is busy so credit is never dropped
type PendingGuestCredit = { GuestClears: number, RunnerNames: { string } }
local pendingGuestCreditsByOwner: { [number]: PendingGuestCredit } = {}

local function enqueueGuestOwnerCredit(ownerUserId: number, runnerName: string)
	if ownerUserId <= 0 then
		return
	end
	local bag = pendingGuestCreditsByOwner[ownerUserId]
	if not bag then
		bag = { GuestClears = 0, RunnerNames = {} }
		pendingGuestCreditsByOwner[ownerUserId] = bag
	end
	bag.GuestClears += 1
	table.insert(bag.RunnerNames, runnerName)
end

local function tryFlushGuestOwnerCredit(ownerUserId: number): boolean
	local bag = pendingGuestCreditsByOwner[ownerUserId]
	if not bag or bag.GuestClears <= 0 then
		pendingGuestCreditsByOwner[ownerUserId] = nil
		return true
	end
	local currentOwner = Players:GetPlayerByUserId(ownerUserId)
	if not currentOwner or not currentOwner.Parent then
		-- Owner left — drop queue (session credit cannot apply offline here)
		pendingGuestCreditsByOwner[ownerUserId] = nil
		return true
	end
	if DataManager.IsProfileBusy(currentOwner) then
		return false
	end
	local currentOwnerProfile = DataManager.GetProfile(currentOwner)
	if not currentOwnerProfile then
		return false
	end

	-- Take ownership of the bag BEFORE yielding in SaveProfileNow so concurrent
	-- enqueueGuestOwnerCredit calls create a fresh bag instead of being wiped.
	pendingGuestCreditsByOwner[ownerUserId] = nil
	DataManager.SetProfileBusy(currentOwner, true)
	local clearsToApply = bag.GuestClears
	local runnerNames = table.clone(bag.RunnerNames)
	local prevTrophies = currentOwnerProfile.Currency.Trophies or 0
	local prevGuestCompletions = tonumber(currentOwnerProfile.GuestCompletions) or 0
	local prevRoyaltyRemainder = currentOwnerProfile.VIPRoyaltyRemainder
	local prevMastery = table.clone(
		if type(currentOwnerProfile.UnlockedMasteryPieces) == "table" then currentOwnerProfile.UnlockedMasteryPieces else {}
	)

	local totalRoyalty = 0
	local newlyUnlocked: { string } = {}
	if type(currentOwnerProfile.UnlockedMasteryPieces) ~= "table" then
		currentOwnerProfile.UnlockedMasteryPieces = {}
	end
	for _ = 1, clearsToApply do
		local royalty = DataManager.CalculateCreatorRoyalty(currentOwner, currentOwnerProfile)
		totalRoyalty += royalty
		currentOwnerProfile.Currency.Trophies = (currentOwnerProfile.Currency.Trophies or 0) + royalty
		currentOwnerProfile.GuestCompletions = (tonumber(currentOwnerProfile.GuestCompletions) or 0) + 1
		for pieceId, needed in pairs(GameConfig.MasteryUnlocks.GuestCompletionPieces) do
			if
				currentOwnerProfile.GuestCompletions >= needed
				and currentOwnerProfile.UnlockedMasteryPieces[pieceId] ~= true
			then
				currentOwnerProfile.UnlockedMasteryPieces[pieceId] = true
				table.insert(newlyUnlocked, pieceId)
			end
		end
	end

	local ownerSaved = DataManager.SaveProfileNow(currentOwner)
	if not ownerSaved then
		currentOwnerProfile.Currency.Trophies = prevTrophies
		currentOwnerProfile.GuestCompletions = prevGuestCompletions
		currentOwnerProfile.VIPRoyaltyRemainder = prevRoyaltyRemainder
		currentOwnerProfile.UnlockedMasteryPieces = prevMastery
		DataManager.SetProfileBusy(currentOwner, false)
		DataManager.SyncAttributes(currentOwner)
		-- Re-queue failed batch in front of any credits that arrived during the save
		local arrived = pendingGuestCreditsByOwner[ownerUserId]
		if arrived then
			bag.GuestClears += arrived.GuestClears
			for _, name in ipairs(arrived.RunnerNames) do
				table.insert(bag.RunnerNames, name)
			end
		end
		pendingGuestCreditsByOwner[ownerUserId] = bag
		return false
	end

	DataManager.SetProfileBusy(currentOwner, false)
	DataManager.SyncAttributes(currentOwner)

	local toastName = runnerNames[#runnerNames] or "A visitor"
	if clearsToApply > 1 then
		toastName = ("%s +%d"):format(toastName, clearsToApply - 1)
	end
	feedbackEvent:FireClient(currentOwner, "CreatorRoyalty", totalRoyalty, toastName)
	for _, pieceId in ipairs(newlyUnlocked) do
		local label = if GameConfig.ObbyPieces[pieceId] then GameConfig.ObbyPieces[pieceId].Label else pieceId
		feedbackEvent:FireClient(currentOwner, "Info", 0, ("Mastery unlocked: %s"):format(tostring(label)))
	end
	local progress = if type(GameConfig.PrestigeProgress) == "table" then GameConfig.PrestigeProgress else nil
	local milestones = if progress and type(progress.GuestClearChargeMilestones) == "table"
		then progress.GuestClearChargeMilestones
		else nil
	if milestones then
		local guestTotal = math.max(0, math.floor(tonumber(currentOwnerProfile.GuestCompletions) or 0))
		-- Fire for each newly crossed milestone in this flush batch
		local startGuests = prevGuestCompletions + 1
		for g = startGuests, guestTotal do
			local chargeAmt = milestones[g]
			if chargeAmt == nil then
				chargeAmt = milestones[tostring(g)]
			end
			local grant = math.max(0, math.floor(tonumber(chargeAmt) or 0))
			if grant > 0 then
				grantPrestigeChargesToast(currentOwner, grant, ("%d guest clears"):format(g))
			end
		end
	end
	return true
end

local function getSegmentMutation(segment: any): string
	if type(segment) == "table" and type(segment.Mutation) == "string" then
		return segment.Mutation
	end
	return "Standard"
end

local function getCourseMutationMultiplierSum(segments: { any }): number
	local sum = 0
	for _, segment in ipairs(segments) do
		local mutationName = getSegmentMutation(segment)
		local mutationDef = GameConfig.Mutations[mutationName]
		sum += if mutationDef then mutationDef.Multiplier else 1
	end
	return sum
end

local function applyBlockTheme(part: BasePart, ownerPlayer: Player?, baseColor: Color3)
	local themeKey = if ownerPlayer and ownerPlayer:GetAttribute("Gamepass_VIPArchitect") == true
		then "VIPArchitect"
		else "Standard"
	local theme = GameConfig.GetBlockTheme(themeKey)
	-- Base palette + optional surface print; VIP marble/trim + mutation VFX applied in ObstacleRuntime
	if themeKey ~= "VIPArchitect" then
		part.Material = theme.Material or Enum.Material.SmoothPlastic
	end
	part.Color = baseColor
	part:SetAttribute("BlockTheme", themeKey)

	local printId = if type(theme.PrintTexture) == "string" then theme.PrintTexture else ""
	if printId ~= "" then
		local existing = part:FindFirstChild("ThemePrint")
		if existing then
			existing:Destroy()
		end
		local decal = Instance.new("Texture")
		decal.Name = "ThemePrint"
		decal.Texture = printId
		decal.Face = Enum.NormalId.Top
		decal.StudsPerTileU = 4
		decal.StudsPerTileV = 4
		decal.Parent = part
	end
end

type RunState = {
	Active: boolean,
	TargetOwnerId: number,
	ClearedIndex: number,
	StartedAt: number,
	PushedGates: { [number]: boolean },
	SegmentCount: number,
	MutationSum: number,
	HasGoldenRing: boolean,
	TouchedIndices: { [number]: boolean },
	CourseTitle: string,
	-- Sprint 01 guest lifecycle
	RunId: string,
	IsGuest: boolean,
	TerminalEmitted: boolean,
	CourseRevision: number,
	HasHeavyPushGate: boolean,
	HasManualPiece: boolean,
}

--[[
	Guest terminal outcomes (exactly one per RunId):
	- GuestRunCleared: finish pad validated clear
	- GuestRunWiped: runner CharacterAdded (death/reset) while Active
	- GuestRunAbandoned: disconnect, owner leave, course rebuild/clear replacing the run,
	  or StartPad replacing a prior active guest run
]]
local function emitGuestTerminal(runnerId: number, state: RunState?, outcome: string, value: number?)
	if not state or state.IsGuest ~= true or state.TerminalEmitted == true then
		return
	end
	state.TerminalEmitted = true
	state.Active = false
	local runner = Players:GetPlayerByUserId(runnerId)
	local v = if value ~= nil then value else math.max(0, math.floor(os.clock() - (state.StartedAt or os.clock())))
	if runner then
		if outcome == "cleared" then
			AnalyticsTracker.LogCustom(runner, "GuestRunCleared", v)
		elseif outcome == "wiped" then
			AnalyticsTracker.LogCustom(runner, "GuestRunWiped", v)
		elseif outcome == "abandoned" then
			AnalyticsTracker.LogCustom(runner, "GuestRunAbandoned", v)
		end
	end
	-- Sprint 03: revision-scoped real-guest stats (NPC excluded; one terminal per RunId)
	local owner = Players:GetPlayerByUserId(state.TargetOwnerId)
	if owner then
		local runnerName = if runner then runner.DisplayName else "Guest"
		if outcome == "cleared" then
			-- GuestRunCleared value is clearMs from tryCompleteRun
			local clearSec = math.max(0.01, v / 1000)
			DataManager.RecordGuestCompetitive(owner, "cleared", runnerName, clearSec)
		elseif outcome == "wiped" then
			DataManager.RecordGuestCompetitive(owner, "wiped", runnerName, nil)
		elseif outcome == "abandoned" then
			DataManager.RecordGuestCompetitive(owner, "abandoned", runnerName, nil)
		end
		DataManager.RequestSaveSoon(owner, 4)
	end
end

local function segmentsHaveHeavyPushGate(segments: { any }): boolean
	for _, seg in ipairs(segments) do
		local pType = if type(seg) == "table" then tostring(seg.Type) else tostring(seg)
		if pType == "HeavyPushGate" then
			return true
		end
	end
	return false
end

local function segmentsHaveManualPiece(segments: { any }, starterCount: number): boolean
	if #segments > starterCount then
		return true
	end
	for _, seg in ipairs(segments) do
		local pType = if type(seg) == "table" then tostring(seg.Type) else tostring(seg)
		if pType ~= "StoneBlock" then
			return true
		end
	end
	return false
end

local function snapshotCourseForRun(segments: { any }): (number, number, boolean)
	local mutationSum = getCourseMutationMultiplierSum(segments)
	local hasGoldenRing = false
	for _, segment in ipairs(segments) do
		local pieceType = if type(segment) == "table" then tostring(segment.Type) else tostring(segment)
		if pieceType == "GoldenTrophyRing" then
			hasGoldenRing = true
			break
		end
	end
	return #segments, mutationSum, hasGoldenRing
end

local obbyFoldersByUserId: { [number]: Folder } = {}
local finishPadsByUserId: { [number]: BasePart } = {}
local slotIndexByUserId: { [number]: number } = {}
local freeLaneIndices: { number } = {}
local nextLaneIndex = 0

local function allocateLaneIndex(ownerUserId: number): number
	local existing = slotIndexByUserId[ownerUserId]
	if existing ~= nil then
		return existing
	end
	local recycled = table.remove(freeLaneIndices)
	local laneIndex = if recycled ~= nil then recycled else nextLaneIndex
	if recycled == nil then
		nextLaneIndex += 1
	end
	slotIndexByUserId[ownerUserId] = laneIndex
	return laneIndex
end

local function releaseLaneIndex(ownerUserId: number)
	local laneIndex = slotIndexByUserId[ownerUserId]
	slotIndexByUserId[ownerUserId] = nil
	if laneIndex == nil then
		return
	end
	for _, freeIdx in ipairs(freeLaneIndices) do
		if freeIdx == laneIndex then
			return
		end
	end
	table.insert(freeLaneIndices, laneIndex)
end
local runStateByRunnerId: { [number]: RunState } = {}
local completingRunByUserId: { [number]: boolean } = {}
local lastAbilityByUserId: { [number]: { [string]: number } } = {}
local bounceDebounceByUserId: { [number]: number } = {}
local speedBoostTokenByUserId: { [number]: number } = {}

local placeFunc = Remotes.GetFunction("PlaceObbyPiece")
local clearFunc = Remotes.GetFunction("ClearObby")
local applyTemplateFunc = Remotes.GetFunction("ApplyLaneTemplate")
local abilityEvent = Remotes.GetEvent("AbilityUsed")
local feedbackEvent = Remotes.GetEvent("ObbyFeedback")
local serverAnnounce = Remotes.GetEvent("ServerAnnounce")

local function applyBounceImpulse(runner: Player, _character: Model, userId: number)
	local now = os.clock()
	if (now - (bounceDebounceByUserId[userId] or 0)) < 0.35 then
		return
	end
	bounceDebounceByUserId[userId] = now
	-- HRP is client-owned; apply impulse locally like HighJump/AirDash
	feedbackEvent:FireClient(runner, "BouncePad")
end

local function getBaseCardioWalkSpeed(player: Player): number
	local profile = DataManager.GetProfile(player)
	local cardio = if profile and profile.Stats
		then tonumber(profile.Stats.Cardio) or 5
		else (tonumber(player:GetAttribute("Stat_Cardio")) or tonumber(player:GetAttribute("Cardio")) or 5)
	-- Match GymService.applyMuscleScaling Cardio → WalkSpeed
	local speedBonus = math.clamp((cardio - 5) * 0.12, 0, 14)
	return 16 + speedBonus
end

local function applySpeedSurge(player: Player, character: Model, userId: number)
	local hum = character:FindFirstChildOfClass("Humanoid")
	if not hum then
		return
	end

	local baseSpeed = getBaseCardioWalkSpeed(player)
	local nextToken = (speedBoostTokenByUserId[userId] or 0) + 1
	speedBoostTokenByUserId[userId] = nextToken
	hum.WalkSpeed = math.max(28, baseSpeed * 1.45)

	task.delay(2.2, function()
		if speedBoostTokenByUserId[userId] == nextToken and hum.Parent and player.Parent then
			hum.WalkSpeed = getBaseCardioWalkSpeed(player)
		end
	end)
end

local obbyRoot = workspace:FindFirstChild("PlayerObbies") :: Folder?
if not obbyRoot then
	obbyRoot = Instance.new("Folder")
	obbyRoot.Name = "PlayerObbies"
	obbyRoot.Parent = workspace
end

local function getLaneOrigin(laneIndex: number): Vector3
	return GameConfig.GetLaneOrigin(laneIndex)
end

local function syncLaneTipAttributes(ownerPlayer: Player, tip: Vector3, facing: string)
	ownerPlayer:SetAttribute("LaneTipX", tip.X)
	ownerPlayer:SetAttribute("LaneTipY", tip.Y)
	ownerPlayer:SetAttribute("LaneTipZ", tip.Z)
	ownerPlayer:SetAttribute("LaneFacing", facing)
end

local function getToucherPlayer(hit: BasePart): Player?
	local character = hit:FindFirstAncestorOfClass("Model")
	if not character or not character:FindFirstChildOfClass("Humanoid") then
		return nil
	end
	return Players:GetPlayerFromCharacter(character)
end

local function isPushGateType(pieceType: any): boolean
	return pieceType == "HeavyPushGate" or pieceType == "BoulderPushGate"
end

local function resetFolderGates(folder: Folder?)
	if not folder then
		return
	end
	for _, child in ipairs(folder:GetChildren()) do
		if child:IsA("BasePart") and isPushGateType(child:GetAttribute("PieceType")) then
			child.CanCollide = true
			child.Transparency = 0
		end
	end
end

-- Server CanCollide is shared across runners on a lane. Reseal everything, then
-- re-open segments still marked pushed by any active run on that owner.
local function syncOwnerGateCollision(ownerUserId: number)
	local folder = obbyFoldersByUserId[ownerUserId]
	resetFolderGates(folder)
	if not folder then
		return
	end
	for _, state in pairs(runStateByRunnerId) do
		if state.Active and state.TargetOwnerId == ownerUserId then
			for segIdx, pushed in pairs(state.PushedGates) do
				if pushed == true then
					for _, child in ipairs(folder:GetChildren()) do
						if child:IsA("BasePart")
							and isPushGateType(child:GetAttribute("PieceType"))
							and child:GetAttribute("SegmentIndex") == segIdx
						then
							child.CanCollide = false
							child.Transparency = 0.85
						end
					end
				end
			end
		end
	end
end

local function clearRunsTargetingOwner(ownerUserId: number, abandonReason: string?)
	for runnerId, state in pairs(runStateByRunnerId) do
		if state.TargetOwnerId == ownerUserId then
			if state.IsGuest and state.Active and not state.TerminalEmitted then
				local seconds = math.max(0, math.floor(os.clock() - (state.StartedAt or os.clock())))
				emitGuestTerminal(runnerId, state, "abandoned", seconds)
			end
			runStateByRunnerId[runnerId] = nil
			local runner = Players:GetPlayerByUserId(runnerId)
			if runner then
				feedbackEvent:FireClient(runner, "ResetGates", ownerUserId)
			end
		end
	end
	syncOwnerGateCollision(ownerUserId)
end

local function resetVerifiedBestTime(profile: any)
	profile.VerifiedBestTime = nil
	profile.BountyClaimedBy = {}
end

local function refreshLaneHologram(ownerPlayer: Player)
	local ownerUserId = ownerPlayer.UserId
	local folder = obbyFoldersByUserId[ownerUserId]
	local startPad = folder and folder:FindFirstChild("StartPad")
	local ownerProf = DataManager.GetProfile(ownerPlayer)
	if not (startPad and startPad:IsA("BasePart") and ownerProf) then
		return
	end
	local segments = if type(ownerProf.ObbySegments) == "table" then ownerProf.ObbySegments else {}
	if #segments == 0 then
		local presets = FeaturedLanes.Presets
		local dailyIdx = GameConfig.GetDailyChallengePresetIndex(#presets)
		local daily = presets[dailyIdx]
		local dailyName = if daily and type(daily.Name) == "string" then daily.Name else "Daily Showcase"
		local dailyDiff = if daily and type(daily.Difficulty) == "string" then daily.Difficulty else "Easy"
		FeaturedLanes.EnsureHologram(
			startPad,
			("%s — %s"):format(GameConfig.DailyChallenge.NamePrefix or "Daily Challenge", dailyName),
			0,
			0,
			nil,
			{
				CourseVerified = false,
				OwnerUserId = ownerUserId,
				Difficulty = dailyDiff,
				Likes = math.max(0, math.floor(tonumber(ownerProf.ObbyLikes) or 0)),
			}
		)
		return
	end
	FeaturedLanes.EnsureHologram(
		startPad,
		ownerPlayer.Name .. "'s Lane",
		math.max(0, math.floor(tonumber(ownerProf.LaneFails) or 0)),
		math.max(0, math.floor(tonumber(ownerProf.LaneClears) or 0)),
		tonumber(ownerProf.VerifiedBestTime),
		{
			CourseVerified = ownerProf.CourseVerified == true,
			OwnerUserId = ownerUserId,
			Difficulty = GameConfig.EstimateLaneDifficulty(segments),
			Likes = math.max(0, math.floor(tonumber(ownerProf.ObbyLikes) or 0)),
		}
	)
end

local function markSegmentTouched(runner: Player, ownerUserId: number, segmentIndex: number)
	local state = runStateByRunnerId[runner.UserId]
	if not state or not state.Active or state.TargetOwnerId ~= ownerUserId then
		return
	end
	if segmentIndex < 1 or segmentIndex > state.SegmentCount then
		return
	end
	state.TouchedIndices[segmentIndex] = true

	-- Phase 8/9 clutch alert on final 2 segments of long courses
	if state.SegmentCount >= 5 and segmentIndex >= (state.SegmentCount - 1) and clutchBroadcastBindable then
		clutchBroadcastBindable:Fire(runner, state.CourseTitle)
	elseif state.SegmentCount >= 1 and (segmentIndex / state.SegmentCount) >= CLUTCH_PROGRESS_RATIO and clutchBroadcastBindable then
		clutchBroadcastBindable:Fire(runner, state.CourseTitle)
	end
end

local function advanceCheckpoint(runner: Player, ownerUserId: number, segmentIndex: number, totalSegments: number): boolean
	local state = runStateByRunnerId[runner.UserId]
	if not state or not state.Active or state.TargetOwnerId ~= ownerUserId then
		return false
	end

	markSegmentTouched(runner, ownerUserId, segmentIndex)

	if segmentIndex == state.ClearedIndex + 1 then
		state.ClearedIndex = segmentIndex
		feedbackEvent:FireClient(runner, "CheckpointCleared", segmentIndex, totalSegments)
		return true
	end

	return false
end

local function validateRunLegitimacy(runner: Player, segmentCount: number, elapsedSeconds: number): (boolean, string)
	local runState = runStateByRunnerId[runner.UserId]
	if not runState or not runState.Active then
		return false, "Run did not start from Start Pad."
	end

	local minAllowedTime = math.max(1.2, segmentCount * MIN_SECONDS_PER_SEGMENT)
	if elapsedSeconds < minAllowedTime then
		warn(("[AntiExploit] Rejected impossibly fast clear by %s (%.2fs < %.2fs)"):format(
			runner.Name,
			elapsedSeconds,
			minAllowedTime
		))
		return false, "Run completed too quickly."
	end

	local touchedCount = 0
	for _ in pairs(runState.TouchedIndices) do
		touchedCount += 1
	end

	local requiredSegments = math.max(1, math.floor(segmentCount * REQUIRED_COVERAGE_RATIO))
	if touchedCount < requiredSegments then
		warn(("[AntiExploit] Skipped segments by %s (%d/%d touched, need %d)"):format(
			runner.Name,
			touchedCount,
			segmentCount,
			requiredSegments
		))
		return false, "Skipped required course segments."
	end

	return true, "Valid"
end

local function tryCompleteRun(runner: Player)
	local runnerId = runner.UserId
	local state = runStateByRunnerId[runnerId]
	if not state or not state.Active then
		return
	end

	local ownerUserId = state.TargetOwnerId
	local ownerPlayer = Players:GetPlayerByUserId(ownerUserId)
	local ownerProfile = if ownerPlayer then DataManager.GetProfile(ownerPlayer) else nil
	local runnerProfile = DataManager.GetProfile(runner)
	if not runnerProfile then
		return
	end

	local isGuestRun = (runnerId ~= ownerUserId)
	local segmentCount = state.SegmentCount
	if segmentCount <= 0 then
		segmentCount = if ownerProfile and type(ownerProfile.ObbySegments) == "table" then #ownerProfile.ObbySegments else 0
	end

	if completingRunByUserId[runnerId] or DataManager.IsProfileBusy(runner) then
		return
	end

	-- Lock before any yield so Heartbeat/Touched cannot double-award
	completingRunByUserId[runnerId] = true

	-- If running a guest lane whose owner is mid-transaction (e.g., Rebirth), wait for owner lock to settle
	if isGuestRun and ownerPlayer then
		local ownerWaitDeadline = os.clock() + 5.0
		while ownerPlayer.Parent and DataManager.IsProfileBusy(ownerPlayer) and os.clock() < ownerWaitDeadline do
			task.wait(0.1)
		end
		if not ownerPlayer.Parent then
			completingRunByUserId[runnerId] = nil
			if isGuestRun then
				local seconds = math.max(0, math.floor(os.clock() - (state.StartedAt or os.clock())))
				emitGuestTerminal(runnerId, state, "abandoned", seconds)
			end
			runStateByRunnerId[runnerId] = nil
			return
		end
		if DataManager.IsProfileBusy(ownerPlayer) then
			completingRunByUserId[runnerId] = nil
			return
		end
		ownerProfile = DataManager.GetProfile(ownerPlayer)
	end

	if not ownerProfile then
		completingRunByUserId[runnerId] = nil
		if isGuestRun then
			local seconds = math.max(0, math.floor(os.clock() - (state.StartedAt or os.clock())))
			emitGuestTerminal(runnerId, state, "abandoned", seconds)
		end
		runStateByRunnerId[runnerId] = nil
		return
	end

	-- Prefer the snapshot from run start so Soft Rebirth/Clear mid-run cannot erase a finished guest course
	if segmentCount <= 0 then
		completingRunByUserId[runnerId] = nil
		if isGuestRun then
			local seconds = math.max(0, math.floor(os.clock() - (state.StartedAt or os.clock())))
			emitGuestTerminal(runnerId, state, "abandoned", seconds)
		end
		runStateByRunnerId[runnerId] = nil
		return
	end

	if state.ClearedIndex < segmentCount then
		completingRunByUserId[runnerId] = nil
		return
	end

	local elapsed = os.clock() - state.StartedAt
	local legit, legitReason = validateRunLegitimacy(runner, segmentCount, elapsed)
	if not legit then
		completingRunByUserId[runnerId] = nil
		-- Rejected clear ends the run without reward — count as abandon, not wipe/clear
		if isGuestRun then
			local seconds = math.max(0, math.floor(elapsed))
			emitGuestTerminal(runnerId, state, "abandoned", seconds)
		end
		runStateByRunnerId[runnerId] = nil
		feedbackEvent:FireClient(runner, "Info", 0, "Clear rejected: " .. legitReason)
		syncOwnerGateCollision(ownerUserId)
		feedbackEvent:FireClient(runner, "ResetGates", ownerUserId)
		return
	end

	local mutationSum = state.MutationSum
	local hasGoldenRing = state.HasGoldenRing
	if mutationSum <= 0 then
		mutationSum = getCourseMutationMultiplierSum(ownerProfile.ObbySegments)
	end

	local ringMult = if hasGoldenRing then 2.0 else 1.0
	local ringDef = GameConfig.ObbyPieces.GoldenTrophyRing
	if hasGoldenRing and ringDef and tonumber(ringDef.TrophyMultiplier) then
		ringMult = tonumber(ringDef.TrophyMultiplier) :: number
	end

	local rebirthMult = GameConfig.GetRebirthTrophyMultiplier(tonumber(runnerProfile.Rebirths) or 0)
	local friendCoopMult = if runner:GetAttribute("FriendCoOpActive") == true then FRIEND_COOP_TROPHY_MULT else 1
	local reward = math.max(1, math.floor(mutationSum * ringMult * rebirthMult * friendCoopMult + 0.5))
	if workspace:GetAttribute("ActiveArenaEvent") == "SolarFlare" then
		reward = math.max(1, math.floor(reward * 1.5 + 0.5))
	end
	local roundedTime = math.floor(elapsed * 100 + 0.5) / 100

	-- Lock owner before reading/claiming BestTime so concurrent finishes cannot all take +2
	local ownerLocked = false
	if ownerPlayer and isGuestRun then
		if DataManager.IsProfileBusy(ownerPlayer) then
			completingRunByUserId[runnerId] = nil
			return
		end
		DataManager.SetProfileBusy(ownerPlayer, true)
		ownerLocked = true
		ownerProfile = DataManager.GetProfile(ownerPlayer) or ownerProfile
	end

	-- WR only if the live lane still matches the course this run started on
	local liveSegments = if type(ownerProfile.ObbySegments) == "table" then ownerProfile.ObbySegments else {}
	local liveCount = #liveSegments
	local liveMutationSum = if liveCount > 0 then getCourseMutationMultiplierSum(liveSegments) else 0
	local courseUnchanged = liveCount > 0
		and liveCount == state.SegmentCount
		and liveMutationSum == state.MutationSum
	local isNewRecord = courseUnchanged
		and (ownerProfile.BestTime <= 0 or elapsed < ownerProfile.BestTime)

	local baseReward = reward
	local finalReward = baseReward + (if isNewRecord then 2 else 0)
	-- Active chaos Trophy Frenzy doubles completion payouts (dedicated ends-at survives LowGravity overlap)
	local frenzyEndsAt = tonumber(ReplicatedStorage:GetAttribute("ChaosTrophyFrenzyEndsAt")) or 0
	local trophyFrenzyActive = ReplicatedStorage:GetAttribute("ChaosEvent") == "TrophyFrenzy"
		or frenzyEndsAt > workspace:GetServerTimeNow()
	if trophyFrenzyActive then
		finalReward = math.max(1, math.floor(finalReward * 2 + 0.5))
		baseReward = math.max(1, math.floor(baseReward * 2 + 0.5))
	end

	DataManager.SetProfileBusy(runner, true)

	local prevRunnerTrophies = runnerProfile.Currency.Trophies
	local prevOwnerBestTime = ownerProfile.BestTime
	local prevOwnerBestRunner = ownerProfile.BestRunner
	local wasVerified = runnerProfile.CourseVerified == true
	local newlyVerified = false
	local verifyMinPieces = tonumber(GameConfig.CourseVerification.MinPieces) or 5
	local verifyBonus = math.max(0, math.floor(tonumber(GameConfig.CourseVerification.TrophyBonus) or 0))

	-- Own-course clear auto-verifies at the same MinPieces threshold as VerifyCourse
	-- (guest clears never mark the runner's course)
	local trophiesToGrant = baseReward
	if not isGuestRun and segmentCount >= verifyMinPieces and not wasVerified then
		runnerProfile.CourseVerified = true
		newlyVerified = true
		trophiesToGrant = baseReward + verifyBonus
	end

	-- Persist base trophies first (without WR bonus) so a failed owner-record write cannot orphan grants
	runnerProfile.Currency.Trophies = prevRunnerTrophies + trophiesToGrant
	local runnerSaved = DataManager.SaveProfileNow(runner)
	if not runnerSaved then
		runnerProfile.Currency.Trophies = prevRunnerTrophies
		runnerProfile.CourseVerified = wasVerified
		DataManager.SetProfileBusy(runner, false)
		if ownerLocked then
			DataManager.SetProfileBusy(ownerPlayer, false)
		end
		completingRunByUserId[runnerId] = nil
		DataManager.SyncAttributes(runner)
		return
	end

	local verifyExtra = if newlyVerified then verifyBonus else 0
	local recordBonusGranted = false
	local ownerRecordPersisted = false
	if isNewRecord then
		ownerProfile.BestTime = roundedTime
		ownerProfile.BestRunner = runner.Name
		runnerProfile.Currency.Trophies = prevRunnerTrophies + finalReward + verifyExtra

		if isGuestRun and ownerLocked then
			local ownerOk = DataManager.SaveProfileNow(ownerPlayer)
			local runnerOk = DataManager.SaveProfileNow(runner)
			if ownerOk and runnerOk then
				recordBonusGranted = true
				ownerRecordPersisted = true
			elseif ownerOk then
				-- Record is on disk; keep it claimed so +2 cannot be re-farmed. Drop only the runner bonus.
				runnerProfile.Currency.Trophies = prevRunnerTrophies + baseReward + verifyExtra
				DataManager.SaveProfileNow(runner)
				finalReward = baseReward
				ownerRecordPersisted = true
			else
				ownerProfile.BestTime = prevOwnerBestTime
				ownerProfile.BestRunner = prevOwnerBestRunner
				runnerProfile.Currency.Trophies = prevRunnerTrophies + baseReward + verifyExtra
				DataManager.SaveProfileNow(runner)
				finalReward = baseReward
			end
		else
			-- Own-course: BestTime and trophies share the runner profile
			if DataManager.SaveProfileNow(runner) then
				recordBonusGranted = true
				ownerRecordPersisted = true
			else
				ownerProfile.BestTime = prevOwnerBestTime
				ownerProfile.BestRunner = prevOwnerBestRunner
				runnerProfile.Currency.Trophies = prevRunnerTrophies + baseReward + verifyExtra
				DataManager.SaveProfileNow(runner)
				finalReward = baseReward
			end
		end
	end

	-- Own-lane PB must persist while runner is still busy (blocks place/clear/rebirth races)
	local verifiedPbToast: number? = nil
	if not isGuestRun then
		local prevVbt = tonumber(runnerProfile.VerifiedBestTime)
		if not prevVbt or prevVbt <= 0 or roundedTime < prevVbt then
			runnerProfile.VerifiedBestTime = roundedTime
			if DataManager.SaveProfileNow(runner) then
				verifiedPbToast = roundedTime
			else
				runnerProfile.VerifiedBestTime = prevVbt
			end
		end
	end

	DataManager.SetProfileBusy(runner, false)
	if ownerLocked then
		DataManager.SetProfileBusy(ownerPlayer, false)
	end
	completingRunByUserId[runnerId] = nil

	-- Guest terminal: cleared (at most one outcome per RunId)
	if isGuestRun then
		local clearMs = math.max(0, math.floor((os.clock() - (state.StartedAt or os.clock())) * 1000))
		emitGuestTerminal(runnerId, state, "cleared", clearMs)
		local ownerStillHere = Players:GetPlayerByUserId(ownerUserId)
		if ownerStillHere then
			local friendOk, isFriend = pcall(function()
				return runner:IsFriendsWith(ownerUserId)
			end)
			if friendOk and isFriend == true then
				AnalyticsTracker.LogCustom(runner, "FriendCourseCleared", clearMs)
			end
		end
	end

	-- Only consume the active run once the reward is durably saved
	runStateByRunnerId[runnerId] = nil

	-- Own-lane clear shakes off warm-up rust (stats never deleted — temp sluggishness only)
	if not isGuestRun then
		if DataManager.ClearRust(runner) then
			feedbackEvent:FireClient(runner, "RustCleared", "LaneClear")
		end
	end

	-- Phase 8 FTUE step 2: first own-lane clear grants starter trophies
	local firstClearBonus = 0
	local starterTrophies = getFtueStarterTrophies()
	local ftueStep = math.max(0, math.floor(tonumber(runnerProfile.FtueStep) or 0))
	if not isGuestRun and ftueStep == 1 and not DataManager.IsProfileBusy(runner) then
		DataManager.SetProfileBusy(runner, true)
		local prevFtue = runnerProfile.FtueStep
		local prevTrophies = runnerProfile.Currency.Trophies or 0
		runnerProfile.FtueStep = 2
		runnerProfile.Currency.Trophies = prevTrophies + starterTrophies
		if DataManager.SaveProfileNow(runner) then
			firstClearBonus = starterTrophies
			AnalyticsTracker.LogStep(runner, 3, "Completed_First_Lane")
			AnalyticsTracker.LogCustom(runner, "FirstLaneClear", starterTrophies)
			AnalyticsTracker.LogV2Step(runner, runnerProfile, 3)
		else
			runnerProfile.FtueStep = prevFtue
			runnerProfile.Currency.Trophies = prevTrophies
		end
		DataManager.SetProfileBusy(runner, false)
	elseif not isGuestRun then
		AnalyticsTracker.LogStep(runner, 3, "Completed_First_Lane")
	end

	-- Builder milestone: own clear of a course that includes a manually placed piece
	local analyticsDirty = false
	if not isGuestRun and state.HasManualPiece == true then
		AnalyticsTracker.MarkBuilderOwnClearWithManual(runner, runnerProfile)
		analyticsDirty = true
	end

	-- CourseVerified custom = verification of the run-start course revision only.
	-- If the course was edited mid-run (revision bumped without ending the run), skip.
	if not isGuestRun and newlyVerified then
		local rev = math.max(0, math.floor(tonumber(state.CourseRevision) or 0))
		local meta = AnalyticsTracker.EnsureMeta(runnerProfile)
		local currentRev = if meta then math.max(0, math.floor(tonumber(meta.V2.CourseRevision) or 0)) else rev
		if meta and rev == currentRev then
			meta.V2.LastVerifiedRevision = rev
			if meta.V2.FirstCourseVerified ~= true then
				meta.V2.FirstCourseVerified = true
				AnalyticsTracker.LogCustom(runner, "FirstCourseVerified", rev, "first_course_verified")
			end
			AnalyticsTracker.LogCustom(runner, "CourseVerified", rev, "course_verified_rev_" .. tostring(rev))
			analyticsDirty = true
		end
	end

	-- V2 step 8: own-lane clear of HeavyPushGate course; snapshot must match current revision
	-- and the live segments must still contain HeavyPushGate (no mid-run edit mismatch).
	if not isGuestRun and state.HasHeavyPushGate == true then
		local meta = AnalyticsTracker.EnsureMeta(runnerProfile)
		local currentRev = if meta then math.max(0, math.floor(tonumber(meta.V2.CourseRevision) or 0)) else -1
		local runRev = math.max(0, math.floor(tonumber(state.CourseRevision) or 0))
		local gateStillPresent = segmentsHaveHeavyPushGate(runnerProfile.ObbySegments)
		local revisionMatches = (runRev == currentRev)
		if meta and gateStillPresent and revisionMatches then
			if meta.V2.UpgradedCourseVerified ~= true then
				meta.V2.UpgradedCourseVerified = true
				AnalyticsTracker.LogV2Step(runner, runnerProfile, 8)
				AnalyticsTracker.LogCustom(runner, "UpgradedCourseVerified", runRev, "upgraded_course_verified")
				analyticsDirty = true
			else
				AnalyticsTracker.LogV2Step(runner, runnerProfile, 8)
			end
		end
	end

	DataManager.RecordLaneOutcome(ownerUserId, true)
	DataManager.SyncAttributes(runner)
	if analyticsDirty then
		DataManager.RequestSaveSoon(runner, 2.5)
	end
	if ownerRecordPersisted and ownerPlayer then
		DataManager.SyncAttributes(ownerPlayer)
	end
	if verifiedPbToast then
		feedbackEvent:FireClient(
			runner,
			"Info",
			0,
			("Verified PB: %.2fs"):format(verifiedPbToast)
		)
	end

	-- Refresh owner hologram stats after a clear
	if ownerPlayer then
		refreshLaneHologram(ownerPlayer)
	end

	-- Prestige drip: combine verified + hard into one grant so a busy profile can't drop the 2nd.
	do
		local progress = if type(GameConfig.PrestigeProgress) == "table" then GameConfig.PrestigeProgress else nil
		local verifyCharges = if newlyVerified
			then (if progress then math.max(0, math.floor(tonumber(progress.ChargesOnVerifiedClear) or 2)) else 2)
			else 0
		local hardCharges = if progress then math.max(0, math.floor(tonumber(progress.ChargesOnHardLaneClear) or 1)) else 1
		local hardEligible = hardCharges > 0 and courseHasHardPieces(liveSegments)
		local totalCharges = verifyCharges + (if hardEligible then hardCharges else 0)
		local reasonParts: { string } = {}
		if verifyCharges > 0 then
			table.insert(reasonParts, "Course Verified")
		end
		if hardEligible then
			table.insert(reasonParts, "Hard lane clear")
		end
		if newlyVerified then
			feedbackEvent:FireClient(
				runner,
				"Info",
				0,
				("Course Verified! +%d Trophies — guests can trust this lane."):format(verifyBonus)
			)
		end
		if totalCharges > 0 then
			local reason = if #reasonParts > 0 then table.concat(reasonParts, " + ") else "Lane clear"
			task.defer(function()
				grantPrestigeChargesToast(runner, totalCharges, reason)
			end)
		end
	end

	if isGuestRun then
		runEngagedBindable:Fire(runner.UserId, ownerUserId)
		enqueueGuestOwnerCredit(ownerUserId, runner.Name)
		task.spawn(function()
			-- Retry while owner stays busy; queue survives until flush or owner leave
			local deadline = os.clock() + 120.0
			while os.clock() < deadline do
				if tryFlushGuestOwnerCredit(ownerUserId) then
					return
				end
				task.wait(0.35)
			end
			-- Keep queued for later Heartbeat flushes
		end)

		-- Phase 10C: beat builder VerifiedBestTime → trophy bounty (anti-farm gated)
		task.spawn(function()
			local bountyCfg = if type(GameConfig.VerifiedBounty) == "table" then GameConfig.VerifiedBounty else nil
			local challengerPay = math.max(0, math.floor(tonumber(bountyCfg and bountyCfg.ChallengerTrophies) or 5))
			local creatorPay = math.max(0, math.floor(tonumber(bountyCfg and bountyCfg.CreatorTrophies) or 3))
			local claimCd = math.max(30, math.floor(tonumber(bountyCfg and bountyCfg.ClaimCooldownSeconds) or 300))
			if challengerPay <= 0 and creatorPay <= 0 then
				return
			end

			local deadline = os.clock() + 30.0
			while os.clock() < deadline do
				local currentOwner = Players:GetPlayerByUserId(ownerUserId)
				if not currentOwner or not currentOwner.Parent then
					return
				end
				if not DataManager.IsProfileBusy(runner) and not DataManager.IsProfileBusy(currentOwner) then
					local ownerProf = DataManager.GetProfile(currentOwner)
					local runnerProf = DataManager.GetProfile(runner)
					if not ownerProf or not runnerProf then
						return
					end

					local verifiedPb = tonumber(ownerProf.VerifiedBestTime)
					if not verifiedPb or verifiedPb <= 0 or roundedTime >= verifiedPb then
						return
					end

					if type(ownerProf.BountyClaimedBy) ~= "table" then
						ownerProf.BountyClaimedBy = {}
					end
					if type(runnerProf.LastBountyClaimAt) ~= "table" then
						runnerProf.LastBountyClaimAt = {}
					end

					local runnerKey = tostring(runner.UserId)
					local ownerKey = tostring(ownerUserId)
					if ownerProf.BountyClaimedBy[runnerKey] == true then
						return
					end
					local lastClaim = tonumber(runnerProf.LastBountyClaimAt[ownerKey]) or 0
					if (os.time() - lastClaim) < claimCd then
						return
					end

					DataManager.SetProfileBusy(runner, true)
					DataManager.SetProfileBusy(currentOwner, true)

					local prevRunnerT = runnerProf.Currency.Trophies or 0
					local prevOwnerT = ownerProf.Currency.Trophies or 0
					local prevBountyLedger = ownerProf.BountyTrophies or 0
					local prevClaimed = table.clone(ownerProf.BountyClaimedBy)
					local prevLastClaims = table.clone(runnerProf.LastBountyClaimAt)

					runnerProf.Currency.Trophies = prevRunnerT + challengerPay
					ownerProf.Currency.Trophies = prevOwnerT + creatorPay
					ownerProf.BountyTrophies = prevBountyLedger + creatorPay
					ownerProf.BountyClaimedBy[runnerKey] = true
					runnerProf.LastBountyClaimAt[ownerKey] = os.time()

					-- Persist owner claim FIRST so anti-farm sticks even if challenger save fails
					local ownerOk = DataManager.SaveProfileNow(currentOwner)
					if not ownerOk then
						runnerProf.Currency.Trophies = prevRunnerT
						ownerProf.Currency.Trophies = prevOwnerT
						ownerProf.BountyTrophies = prevBountyLedger
						ownerProf.BountyClaimedBy = prevClaimed
						runnerProf.LastBountyClaimAt = prevLastClaims
						DataManager.SetProfileBusy(runner, false)
						DataManager.SetProfileBusy(currentOwner, false)
						DataManager.SyncAttributes(runner)
						DataManager.SyncAttributes(currentOwner)
						return
					end

					local runnerOk = DataManager.SaveProfileNow(runner)
					if not runnerOk then
						-- Claim is durable on owner — keep BountyClaimedBy to block re-farm.
						-- Drop both trophy grants; challenger must not keep unpaid credit.
						runnerProf.Currency.Trophies = prevRunnerT
						runnerProf.LastBountyClaimAt = prevLastClaims
						ownerProf.Currency.Trophies = prevOwnerT
						ownerProf.BountyTrophies = prevBountyLedger
						-- ownerProf.BountyClaimedBy[runnerKey] stays true
						DataManager.SaveProfileNow(currentOwner)
						DataManager.SaveProfileNow(runner)
						DataManager.SetProfileBusy(runner, false)
						DataManager.SetProfileBusy(currentOwner, false)
						DataManager.SyncAttributes(runner)
						DataManager.SyncAttributes(currentOwner)
						return
					end

					DataManager.SetProfileBusy(runner, false)
					DataManager.SetProfileBusy(currentOwner, false)
					DataManager.SyncAttributes(runner)
					DataManager.SyncAttributes(currentOwner)
					refreshLaneHologram(currentOwner)
					feedbackEvent:FireClient(
						runner,
						"BountyBeat",
						challengerPay,
						currentOwner.Name,
						verifiedPb,
						roundedTime
					)
					feedbackEvent:FireClient(
						currentOwner,
						"BountyPaid",
						creatorPay,
						runner.Name,
						verifiedPb,
						roundedTime
					)
					-- Phase 13: server-wide clip shout
					serverAnnounce:FireAllClients(
						"BountyShout",
						("%s beat %s's Verified PB (%.2fs → %.2fs)!"):format(
							runner.Name,
							currentOwner.Name,
							verifiedPb,
							roundedTime
						),
						runner.UserId,
						currentOwner.UserId
					)
					AnalyticsTracker.LogCustom(runner, "BountyBeat", roundedTime)
					return
				end
				task.wait(0.25)
			end
		end)
	end

	feedbackEvent:FireClient(
		runner,
		"CourseCompleted",
		finalReward,
		runnerProfile.Currency.Trophies,
		if isGuestRun and ownerPlayer then ownerPlayer.Name else nil,
		roundedTime,
		recordBonusGranted,
		firstClearBonus
	)

	-- Sprint 04 retention marks (no currency; recognition / weekly progress only)
	if isGuestRun then
		DataManager.MarkWeeklyObjective(runner, "GuestClearOther")
	else
		if newlyVerified or runnerProfile.CourseVerified == true then
			DataManager.MarkWeeklyObjective(runner, "PlaceVerify")
		end
		if verifiedPbToast then
			DataManager.MarkWeeklyObjective(runner, "PersonalBest")
		end
	end
	local rankUp, newRank = DataManager.EvaluateArchitectRecognition(runner)
	if rankUp and type(newRank) == "string" then
		AnalyticsTracker.LogCustom(runner, "ArchitectRankEarned", ArchitectRecognition.RankIndex(newRank), newRank)
		feedbackEvent:FireClient(runner, "Info", 0, ("Architect recognition: %s"):format(tostring(runner:GetAttribute("ArchitectTitle") or newRank)))
	end
	if ownerPlayer and isGuestRun then
		DataManager.EvaluateArchitectRecognition(ownerPlayer)
	end
end

-- Idempotent touch wiring (rebuild + CollectionService GetInstanceAddedSignal)
local wiredTouchParts: { [BasePart]: boolean } = {}

local function markPartWired(part: BasePart)
	wiredTouchParts[part] = true
	part:SetAttribute("RuntimeWired", true)
	part.Destroying:Connect(function()
		wiredTouchParts[part] = nil
	end)
end

local function wireStartPadTouch(startPad: BasePart, ownerUserId: number, ownerPlayer: Player)
	if wiredTouchParts[startPad] or startPad:GetAttribute("RuntimeWired") == true then
		return
	end
	markPartWired(startPad)
	startPad.Touched:Connect(function(hit: BasePart)
		local toucher = getToucherPlayer(hit)
		if not toucher then
			return
		end
		local currentOwnerProfile = DataManager.GetProfile(ownerPlayer)
		if not currentOwnerProfile or #currentOwnerProfile.ObbySegments == 0 then
			return
		end
		local existing = runStateByRunnerId[toucher.UserId]
		if not existing or not existing.Active or existing.TargetOwnerId ~= ownerUserId or existing.ClearedIndex > 0 then
			-- Replacing an active guest run → abandon prior RunId
			if existing and existing.Active and existing.IsGuest and not existing.TerminalEmitted then
				local seconds = math.max(0, math.floor(os.clock() - (existing.StartedAt or os.clock())))
				emitGuestTerminal(toucher.UserId, existing, "abandoned", seconds)
			end
			local segCount, mutationSum, hasGoldenRing = snapshotCourseForRun(currentOwnerProfile.ObbySegments)
			local courseTitle = "Lane Run"
			if currentOwnerProfile.CourseVerified == true then
				courseTitle = "Verified Lane"
			elseif segCount >= (tonumber(GameConfig.CourseVerification.MinPieces) or 5) then
				courseTitle = "Trial Run"
			else
				courseTitle = ownerPlayer.Name .. "'s Lane"
			end
			local isGuest = toucher.UserId ~= ownerUserId
			local meta = AnalyticsTracker.EnsureMeta(currentOwnerProfile)
			local courseRevision = if meta then math.max(0, math.floor(tonumber(meta.V2.CourseRevision) or 0)) else 0
			local starterCount = getStarterLaneStoneCount()
			runStateByRunnerId[toucher.UserId] = {
				Active = true,
				TargetOwnerId = ownerUserId,
				ClearedIndex = 0,
				StartedAt = os.clock(),
				PushedGates = {},
				SegmentCount = segCount,
				MutationSum = mutationSum,
				HasGoldenRing = hasGoldenRing,
				TouchedIndices = {},
				CourseTitle = courseTitle,
				RunId = HttpService:GenerateGUID(false),
				IsGuest = isGuest,
				TerminalEmitted = false,
				CourseRevision = courseRevision,
				HasHeavyPushGate = segmentsHaveHeavyPushGate(currentOwnerProfile.ObbySegments),
				HasManualPiece = segmentsHaveManualPiece(currentOwnerProfile.ObbySegments, starterCount),
			}
			syncOwnerGateCollision(ownerUserId)
			feedbackEvent:FireClient(toucher, "ResetGates", ownerUserId)
			feedbackEvent:FireClient(toucher, "RunStarted", segCount, ownerPlayer.Name, ownerUserId)
			if isGuest then
				notifyLaneOwner(ownerUserId, "VisitorStarted", toucher.DisplayName, segCount)
				AnalyticsTracker.LogCustom(toucher, "GuestRunStarted", segCount)
				AnalyticsTracker.MarkRealGuestActivity(currentOwnerProfile)
				DataManager.RecordGuestCompetitive(ownerPlayer, "attempt", toucher.DisplayName, nil)
				local runnerProfile = DataManager.GetProfile(toucher)
				if runnerProfile then
					AnalyticsTracker.MarkBuilderGuestAttempt(toucher, runnerProfile)
					-- Piggyback guest milestone on next natural save (no forced write)
					DataManager.RequestSaveSoon(toucher, 4)
					DataManager.RequestSaveSoon(ownerPlayer, 4)
				end
			else
				-- Own starter run for V2 step 2
				local runnerProfile = DataManager.GetProfile(toucher)
				if runnerProfile then
					local ftue = math.max(0, math.floor(tonumber(runnerProfile.FtueStep) or 0))
					if runnerProfile.StarterLaneSeeded == true and ftue <= 1 then
						AnalyticsTracker.LogV2Step(toucher, runnerProfile, 2)
					end
				end
			end
		end
	end)
end

local function wireSegmentTouch(segmentPart: BasePart, ownerUserId: number, segmentIndex: number, count: number, pieceType: string)
	if wiredTouchParts[segmentPart] or segmentPart:GetAttribute("RuntimeWired") == true then
		return
	end
	if isPushGateType(pieceType) or pieceType == "IllusionSplitBridge" then
		markPartWired(segmentPart)
		return
	end
	markPartWired(segmentPart)
	segmentPart.Touched:Connect(function(hit: BasePart)
		local toucher = getToucherPlayer(hit)
		local character = toucher and toucher.Character
		if not toucher or not character then
			return
		end
		local runner = toucher
		local runnerId = runner.UserId
		advanceCheckpoint(runner, ownerUserId, segmentIndex, count)
		if pieceType == "BouncePad" then
			applyBounceImpulse(runner, character, runnerId)
		elseif pieceType == "SpeedStrip" then
			applySpeedSurge(runner, character, runnerId)
		end
	end)
end

local function wireFinishPadTouch(finishPad: BasePart, ownerUserId: number)
	if wiredTouchParts[finishPad] or finishPad:GetAttribute("RuntimeWired") == true then
		return
	end
	markPartWired(finishPad)
	finishPad.Touched:Connect(function(hit: BasePart)
		local toucher = getToucherPlayer(hit)
		if not toucher then
			return
		end
		local state = runStateByRunnerId[toucher.UserId]
		if state and state.Active and state.TargetOwnerId == ownerUserId then
			tryCompleteRun(toucher)
		end
	end)
end

local function bindTaggedObbyInstance(inst: Instance)
	if not inst:IsA("BasePart") then
		return
	end
	if wiredTouchParts[inst] or inst:GetAttribute("RuntimeWired") == true then
		return
	end
	-- Featured showcase lanes are display-only
	if inst:GetAttribute("FeaturedFallback") == true then
		markPartWired(inst)
		return
	end
	local ownerUserId = tonumber(inst:GetAttribute("OwnerUserId"))
	if not ownerUserId then
		return
	end
	local ownerPlayer = Players:GetPlayerByUserId(ownerUserId)
	local order = tonumber(inst:GetAttribute("Order"))
	if order == 0 and ownerPlayer then
		wireStartPadTouch(inst, ownerUserId, ownerPlayer)
		return
	end
	if inst.Name == "FinishTrophyPad" or (type(order) == "number" and order > 0 and inst:GetAttribute("PieceType") == nil) then
		wireFinishPadTouch(inst, ownerUserId)
		return
	end
	local pieceType = tostring(inst:GetAttribute("PieceType") or inst:GetAttribute("ObstacleType") or "")
	local segmentIndex = math.max(1, math.floor(tonumber(inst:GetAttribute("SegmentIndex")) or tonumber(order) or 1))
	local profile = if ownerPlayer then DataManager.GetProfile(ownerPlayer) else nil
	local count = if profile and type(profile.ObbySegments) == "table" then #profile.ObbySegments else segmentIndex
	if pieceType ~= "" then
		local mutationName = tostring(inst:GetAttribute("Mutation") or "Standard")
		local isVip = ownerPlayer ~= nil and ownerPlayer:GetAttribute("Gamepass_VIPArchitect") == true
		local folder = obbyFoldersByUserId[ownerUserId]
		local origin = if folder then folder:FindFirstChild("StartPad") :: BasePart? else nil
		local laneOrigin = if origin then CFrame.new(origin.Position) else CFrame.new()
		ObstacleRuntime.AttachBehavior(
			inst,
			pieceType,
			laneOrigin,
			mutationName,
			isVip,
			function(runner: Player)
				advanceCheckpoint(runner, ownerUserId, segmentIndex, count)
			end
		)
		wireSegmentTouch(inst, ownerUserId, segmentIndex, count, pieceType)
	end
end

local function rebuildPlayerObby(ownerPlayer: Player, clearActiveRuns: boolean?)
	local ownerUserId = ownerPlayer.UserId
	local profile = DataManager.GetProfile(ownerPlayer)
	if not profile then
		return
	end

	local seeded = ensureStarterLaneSeed(ownerPlayer, profile)
	if seeded then
		DataManager.SyncAttributes(ownerPlayer)
		-- Persist seed so rejoin doesn't treat empty→seed as a fresh blank forever
		task.defer(function()
			if DataManager.GetProfile(ownerPlayer) then
				DataManager.SaveProfileNow(ownerPlayer)
			end
		end)
	end

	ownerPlayer:SetAttribute("ObbyCount", #profile.ObbySegments)
	if clearActiveRuns == true then
		clearRunsTargetingOwner(ownerUserId)
	end
	finishPadsByUserId[ownerUserId] = nil

	local folder = obbyFoldersByUserId[ownerUserId]
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "Obby_" .. tostring(ownerUserId)
		folder.Parent = obbyRoot
		obbyFoldersByUserId[ownerUserId] = folder
	end

	folder:ClearAllChildren()

	local laneIndex = allocateLaneIndex(ownerUserId)
	local origin = getLaneOrigin(laneIndex)

	-- Start platform: any connected player can arm a sequential run on this lane
	local startPad = Instance.new("Part")
	startPad.Name = "StartPad"
	startPad.Size = Vector3.new(12, 1, 12)
	startPad.Position = origin
	startPad.Anchored = true
	startPad.Material = Enum.Material.SmoothPlastic
	startPad.Color = Color3.fromRGB(80, 200, 120)
	startPad:SetAttribute("Order", 0)
	startPad:SetAttribute("PlotId", tostring(ownerUserId))
	startPad:SetAttribute("OwnerUserId", ownerUserId)
	startPad.Parent = folder
	wireStartPadTouch(startPad, ownerUserId, ownerPlayer)
	CollectionService:AddTag(startPad, "ObbyCheckpoint")

	local liveSegments = profile.ObbySegments
	local isFeaturedFallback = #liveSegments == 0
	local laneTitle = ownerPlayer.Name .. "'s Lane"
	if isFeaturedFallback then
		local presets = FeaturedLanes.Presets
		local preset = presets[((laneIndex - 1) % #presets) + 1]
		liveSegments = preset.Segments
		laneTitle = ("%s [%s]"):format(preset.Name, preset.Difficulty)
	end

	refreshLaneHologram(ownerPlayer)

	local count = #liveSegments
	local poses, tipAfter, facingAfter = LanePath.Compute(origin, liveSegments)
	local laneOrigin = CFrame.new(origin)
	for i, segment in ipairs(liveSegments) do
		local rawType = if type(segment) == "table" then tostring(segment.Type) else tostring(segment)
		local pieceType = GameConfig.ResolveObstacleId(rawType) or rawType
		local mutationName = if isFeaturedFallback then "Standard" else getSegmentMutation(segment)
		local spec = PIECE_SPECS[pieceType] or PIECE_SPECS.StoneBlock
		local pose = poses[i]
		local facing = if pose then pose.Facing else LanePath.DefaultFacing()
		local tip = if pose then pose.Tip else origin + Vector3.new(0, 0, LANE_RUN_SIGN * i * PIECE_SPACING_Z)

		local segmentPart = Instance.new("Part")
		segmentPart.Name = ("Piece_%d_%s"):format(i, pieceType)
		segmentPart.Size = spec.Size
		segmentPart.CFrame = LanePath.PieceWorldCFrame(tip, facing, pieceType)
		segmentPart.Anchored = true
		segmentPart:SetAttribute("PieceType", pieceType)
		segmentPart:SetAttribute("SegmentIndex", i)
		segmentPart:SetAttribute("OwnerUserId", ownerUserId)
		segmentPart:SetAttribute("Mutation", mutationName)
		segmentPart:SetAttribute("FeaturedFallback", isFeaturedFallback)
		segmentPart:SetAttribute("ObstacleType", pieceType)
		segmentPart:SetAttribute("PlotId", tostring(ownerUserId))
		segmentPart:SetAttribute("Order", i)
		segmentPart:SetAttribute("Facing", facing)
		segmentPart:SetAttribute("Turn", if pose then pose.Turn else "Forward")
		local pieceDef = GameConfig.ObbyPieces[pieceType]
		if pieceDef and type(pieceDef.RequiredAbility) == "string" then
			segmentPart:SetAttribute("RequiredAbility", pieceDef.RequiredAbility)
		end
		segmentPart.Parent = folder
		applyBlockTheme(segmentPart, ownerPlayer, spec.Color)
		dressSegmentWithKit(segmentPart, pieceType)
		-- Showcase fallbacks are display-only (StartPad requires real ObbySegments)
		if not isFeaturedFallback then
			local isVip = ownerPlayer ~= nil and ownerPlayer:GetAttribute("Gamepass_VIPArchitect") == true
			ObstacleRuntime.AttachBehavior(
				segmentPart,
				pieceType,
				laneOrigin,
				mutationName,
				isVip,
				function(runner: Player)
					advanceCheckpoint(runner, ownerUserId, i, count)
				end
			)
			wireSegmentTouch(segmentPart, ownerUserId, i, count, pieceType)
		else
			markPartWired(segmentPart)
		end
		CollectionService:AddTag(segmentPart, "ObbyObstacle")
		CollectionService:AddTag(segmentPart, "ObbyCheckpoint")
	end

	-- Finish Trophy platform (skip for featured showcase fallbacks)
	local finishCf: CFrame? = nil
	if not isFeaturedFallback then
		local finishPad = Instance.new("Part")
		finishPad.Name = "FinishTrophyPad"
		finishPad.Size = Vector3.new(12, 1.5, 12)
		finishPad.CFrame = LanePath.FinishCFrame(tipAfter, facingAfter)
		finishPad.Anchored = true
		finishPad.Material = Enum.Material.Neon
		finishPad.Color = Color3.fromRGB(255, 205, 50)
		finishPad:SetAttribute("Order", count + 1)
		finishPad:SetAttribute("PlotId", tostring(ownerUserId))
		finishPad:SetAttribute("OwnerUserId", ownerUserId)
		finishPad:SetAttribute("Facing", facingAfter)
		finishPad.Parent = folder
		finishPadsByUserId[ownerUserId] = finishPad
		wireFinishPadTouch(finishPad, ownerUserId)
		CollectionService:AddTag(finishPad, "ObbyCheckpoint")
		finishCf = finishPad.CFrame
	else
		finishPadsByUserId[ownerUserId] = nil
		-- Showcase preview still gets a visual finish frame at computed tip
		finishCf = LanePath.FinishCFrame(tipAfter, facingAfter)
	end

	-- Sprint 02A: Architect arena kit (decorative only — no collision / no checkpoint tags)
	local identity = if type(GameConfig.WorldIdentity) == "table" then GameConfig.WorldIdentity else nil
	if identity == nil or identity.ArchitectArenaKitEnabled ~= false then
		local verified = profile.CourseVerified == true
		WorldIdentityBuilder.DressArchitectArena(
			folder,
			origin,
			if isFeaturedFallback then laneTitle else ownerPlayer.DisplayName,
			count,
			finishCf,
			facingAfter,
			verified,
			isFeaturedFallback,
			if isFeaturedFallback then nil else tostring(ownerPlayer:GetAttribute("ArchitectTitle") or "")
		)
	end

	-- Tip/facing for client ghost preview (real lane segments only; empty = start pad)
	if not isFeaturedFallback then
		syncLaneTipAttributes(ownerPlayer, tipAfter, facingAfter)
	else
		local _, emptyTip, emptyFacing = LanePath.Compute(origin, profile.ObbySegments)
		syncLaneTipAttributes(ownerPlayer, emptyTip, emptyFacing)
	end
end

rebirthBindable.Event:Connect(function(player: any)
	if typeof(player) == "Instance" and player:IsA("Player") then
		rebuildPlayerObby(player, true)
	end
end)

-- Soft launch: DataManager fires after overnight mutations so world pieces match profile
laneRebuildBindable.Event:Connect(function(player: any)
	if typeof(player) == "Instance" and player:IsA("Player") and DataManager.GetProfile(player) then
		rebuildPlayerObby(player, false)
	end
end)

-- CollectionService: Studio/streaming-tagged pads bind when rebuild didn't already wire them
local function onTaggedObbyInstance(inst: Instance)
	task.defer(bindTaggedObbyInstance, inst)
end
for _, inst in ipairs(CollectionService:GetTagged("ObbyCheckpoint")) do
	onTaggedObbyInstance(inst)
end
for _, inst in ipairs(CollectionService:GetTagged("ObbyObstacle")) do
	onTaggedObbyInstance(inst)
end
CollectionService:GetInstanceAddedSignal("ObbyCheckpoint"):Connect(onTaggedObbyInstance)
CollectionService:GetInstanceAddedSignal("ObbyObstacle"):Connect(onTaggedObbyInstance)
CollectionService:GetInstanceRemovedSignal("ObbyCheckpoint"):Connect(function(inst: Instance)
	if inst:IsA("BasePart") then
		wiredTouchParts[inst] = nil
	end
end)
CollectionService:GetInstanceRemovedSignal("ObbyObstacle"):Connect(function(inst: Instance)
	if inst:IsA("BasePart") then
		wiredTouchParts[inst] = nil
	end
end)

local lastGuestCreditFlush = 0
RunService.Heartbeat:Connect(function()
	for runnerId, state in pairs(runStateByRunnerId) do
		if state.Active then
			local finishPad = finishPadsByUserId[state.TargetOwnerId]
			local runner = if finishPad and finishPad.Parent then Players:GetPlayerByUserId(runnerId) else nil
			local character = runner and runner.Character
			local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
			if runner and root and finishPad and (root.Position - finishPad.Position).Magnitude <= FINISH_PAD_RADIUS then
				tryCompleteRun(runner)
			end
		end
	end
	refreshServerRivalryBoard()
	local now = os.clock()
	if (now - lastGuestCreditFlush) >= 2.0 then
		lastGuestCreditFlush = now
		for ownerId, _ in pairs(pendingGuestCreditsByOwner) do
			tryFlushGuestOwnerCredit(ownerId)
		end
	end
end)

local function bindPlayer(player: Player)
	player.CharacterAdded:Connect(function()
		local existing = runStateByRunnerId[player.UserId]
		runStateByRunnerId[player.UserId] = nil
		if existing and existing.Active then
			local wipedOwnerId = existing.TargetOwnerId
			-- Wipe = death/reset mid-run (distinct from disconnect abandon)
			if existing.IsGuest and not existing.TerminalEmitted then
				emitGuestTerminal(player.UserId, existing, "wiped", math.max(0, math.floor(tonumber(existing.ClearedIndex) or 0)))
			end
			DataManager.RecordLaneOutcome(wipedOwnerId, false)
			syncOwnerGateCollision(wipedOwnerId)
			feedbackEvent:FireClient(player, "ResetGates", wipedOwnerId)
			if wipedOwnerId ~= player.UserId then
				notifyLaneOwner(wipedOwnerId, "VisitorWiped", player.DisplayName, existing.ClearedIndex)
			end
			local ownerPlr = Players:GetPlayerByUserId(wipedOwnerId)
			if ownerPlr then
				refreshLaneHologram(ownerPlr)
			end
		end
		-- Phase 1: early FTUE spawns on their Start Pad facing the lane
		task.defer(function()
			local profile = DataManager.GetProfile(player)
			if not profile or not shouldSpawnAtStartPad(profile) then
				return
			end
			if not obbyFoldersByUserId[player.UserId] then
				rebuildPlayerObby(player)
			end
			teleportPlayerToOwnStartPad(player)
		end)
	end)

	player:GetAttributeChangedSignal("Trophies"):Connect(function()
		if not obbyFoldersByUserId[player.UserId] then
			rebuildPlayerObby(player)
		end
	end)

	player:GetAttributeChangedSignal("Gamepass_VIPArchitect"):Connect(function()
		if DataManager.GetProfile(player) then
			rebuildPlayerObby(player)
		end
	end)
	player:GetAttributeChangedSignal("Gamepass_ExpandedPlot"):Connect(function()
		if DataManager.GetProfile(player) then
			rebuildPlayerObby(player)
		end
	end)

	task.defer(function()
		if DataManager.GetProfile(player) then
			rebuildPlayerObby(player)
			local profile = DataManager.GetProfile(player)
			if profile and shouldSpawnAtStartPad(profile) and player.Character then
				teleportPlayerToOwnStartPad(player)
			end
		end
	end)
end

for _, player in ipairs(Players:GetPlayers()) do
	bindPlayer(player)
end
Players.PlayerAdded:Connect(bindPlayer)

Players.PlayerRemoving:Connect(function(player)
	local userId = player.UserId
	-- Runner disconnect mid guest run → abandon
	local ownRun = runStateByRunnerId[userId]
	if ownRun and ownRun.Active and ownRun.IsGuest and not ownRun.TerminalEmitted then
		local seconds = math.max(0, math.floor(os.clock() - (ownRun.StartedAt or os.clock())))
		emitGuestTerminal(userId, ownRun, "abandoned", seconds)
	end
	-- Owner leave abandons guests targeting this lane
	clearRunsTargetingOwner(userId, "owner_leave")
	bounceDebounceByUserId[userId] = nil
	speedBoostTokenByUserId[userId] = nil
	if obbyFoldersByUserId[userId] then
		obbyFoldersByUserId[userId]:Destroy()
		obbyFoldersByUserId[userId] = nil
	end
	finishPadsByUserId[userId] = nil
	releaseLaneIndex(userId)
	runStateByRunnerId[userId] = nil
	completingRunByUserId[userId] = nil
	lastAbilityByUserId[userId] = nil
end)

placeFunc.OnServerInvoke = function(player: Player, pieceType: any, turnArg: any): (boolean, string)
	local placeStartedAt = os.clock()
	if type(pieceType) ~= "string" then
		return false, "Invalid piece type."
	end

	if DataManager.IsProfileBusy(player) then
		AnalyticsTracker.LogPlacementDiag(player, "PlacementBusyReject", 1)
		return false, "Inventory busy. Try again in a moment."
	end

	-- Accept catalog aliases (Stone/Gate/...) or canonical ObbyPieces ids
	local resolvedType = GameConfig.ResolveObstacleId(pieceType)
	if not resolvedType then
		return false, "Unknown obstacle type."
	end
	pieceType = resolvedType
	local turn = LanePath.NormalizeTurn(turnArg)

	local pieceDef = GameConfig.ObbyPieces[pieceType]
	if not pieceDef then
		return false, "Unknown obstacle type."
	end

	local profile = DataManager.GetProfile(player)
	if not profile then
		return false, "Profile still loading."
	end

	if type(profile.UnlockedMasteryPieces) ~= "table" then
		profile.UnlockedMasteryPieces = {}
	end

	if pieceDef.Unbuyable == true
		and profile.UnlockedMasteryPieces[pieceType] ~= true
		and not GameConfig.IsMasteryPieceUnlocked(profile, pieceType)
	then
		return false, ("Locked Mastery piece (%s). Earn via skill trial or milestones!"):format(
			tostring(pieceDef.Label or pieceType)
		)
	end

	local obbyCapTier = if type(profile.Upgrades) == "table" then (tonumber(profile.Upgrades.ObbyCapTier) or 1) else 1
	local hasExpandedPlot = player:GetAttribute("Gamepass_ExpandedPlot") == true
	local maxPieces = GameConfig.GetMaxObbyPieces(obbyCapTier, hasExpandedPlot)
	if #profile.ObbySegments >= maxPieces then
		return false, ("Max obby length (%d pieces) reached."):format(maxPieces)
	end
	local pieceSpec = PIECE_SPECS[pieceType]
	if not pieceSpec or pieceSpec.Size.X > PLOT_WIDTH or pieceSpec.Size.Z > PIECE_SPACING_Z then
		return false, "Obstacle does not fit within your plot."
	end

	local laneIndex = allocateLaneIndex(player.UserId)
	local origin = getLaneOrigin(laneIndex)
	local _, tipNow, facingNow = LanePath.Compute(origin, profile.ObbySegments)
	local nextTip, _nextFacing = LanePath.Step(tipNow, facingNow, turn)
	if not LanePath.IsTipInPlot(origin, nextTip) then
		return false, ("That %s turn leaves your plot — try Forward or the other way."):format(turn)
	end

	local requiredTier = tonumber(pieceDef.RequiredObbyCapTier) or 1
	if obbyCapTier < requiredTier then
		return false, ("Requires Architect Blueprint Tier %d!"):format(requiredTier)
	end

	if pieceDef.RequiredAbility and not profile.UnlockedAbilities[pieceDef.RequiredAbility] then
		return false, ("Requires %s first!"):format(GameConfig.GetAbilityLabel(pieceDef.RequiredAbility))
	end

	-- Unbuyable mastery pieces can never be placed via merchant / Robux blueprints
	local blueprintStock = if type(profile.BlueprintInventory) == "table" then (profile.BlueprintInventory[pieceType] or 0) else 0
	if pieceDef.Unbuyable == true then
		blueprintStock = 0
	end

	if pieceDef.RequiresBlueprint == true and blueprintStock <= 0 then
		return false, ("Forge the %s blueprint first (Ancient Forge)."):format(pieceDef.Label or pieceType)
	end

	-- Skill-unlocked mastery pieces place free (egg/guest unlock is the cost)
	local masteryUnlocked = pieceDef.Unbuyable == true
		and (
			profile.UnlockedMasteryPieces[pieceType] == true
			or GameConfig.IsMasteryPieceUnlocked(profile, pieceType)
		)

	DataManager.SetProfileBusy(player, true)

	local usedBlueprint = false
	local prevBlueprint = blueprintStock
	local prevOres: { [string]: number }? = nil
	if masteryUnlocked then
		-- no material / blueprint charge
	elseif blueprintStock > 0 then
		profile.BlueprintInventory[pieceType] = blueprintStock - 1
		usedBlueprint = true
	elseif pieceDef.MerchantExclusive then
		DataManager.SetProfileBusy(player, false)
		AnalyticsTracker.LogPlacementDiag(player, "PlacementRejected", 1)
		return false, ("Buy %s from the Forge Merchant first!"):format(pieceType)
	else
		local costTable = if type(pieceDef.Cost) == "table" then pieceDef.Cost else {}
		for oreName, requiredQty in pairs(costTable) do
			local currentQty = DataManager.GetMaterial(profile, oreName)
			if currentQty < requiredQty then
				DataManager.SetProfileBusy(player, false)
				return false, ("Need %d %s (have %d)."):format(requiredQty, oreName, currentQty)
			end
		end

		prevOres = DataManager.SnapshotMaterials(profile, costTable)
		for oreName, requiredQty in pairs(costTable) do
			DataManager.AddMaterial(profile, oreName, -requiredQty)
		end
	end

	local isSolarFlare = workspace:GetAttribute("ActiveArenaEvent") == "SolarFlare"
	local mutation = GameConfig.RollMutation(isSolarFlare)
	local prevSegmentCount = #profile.ObbySegments
	local prevVerified = profile.CourseVerified == true
	local prevVerifiedBest = profile.VerifiedBestTime
	local prevBountyClaimed = if type(profile.BountyClaimedBy) == "table" then table.clone(profile.BountyClaimedBy) else {}
	table.insert(profile.ObbySegments, { Type = pieceType, Mutation = mutation, Turn = turn })
	profile.CourseVerified = false
	resetVerifiedBestTime(profile)

	local saveStartedAt = os.clock()
	local saved = DataManager.SaveProfileNow(player)
	local saveMs = math.max(0, math.floor((os.clock() - saveStartedAt) * 1000))
	AnalyticsTracker.LogPlacementDiag(player, "PlacementSaveLatencyMs", saveMs)
	if not saved then
		if usedBlueprint then
			profile.BlueprintInventory[pieceType] = if prevBlueprint > 0 then prevBlueprint else nil
		elseif prevOres then
			DataManager.RestoreMaterials(profile, prevOres)
		end
		while #profile.ObbySegments > prevSegmentCount do
			table.remove(profile.ObbySegments)
		end
		profile.CourseVerified = prevVerified
		profile.VerifiedBestTime = prevVerifiedBest
		profile.BountyClaimedBy = prevBountyClaimed
		DataManager.SetProfileBusy(player, false)
		DataManager.SyncAttributes(player)
		AnalyticsTracker.LogPlacementDiag(player, "PlacementSaveFailed", 1)
		return false, "Place failed to save. Please try again."
	end

	-- Sprint 01: revision + guest-edit + builder milestones (piggybacked on this or next save)
	local newRev = AnalyticsTracker.BumpCourseRevision(profile)
	DataManager.OnCourseRevisionBumped(player, newRev)
	if AnalyticsTracker.TryCourseEditedAfterGuest(player, profile) then
		DataManager.MarkWeeklyObjective(player, "EditAfterGuest")
	end
	AnalyticsTracker.MarkBuilderManualPlace(player, profile)
	DataManager.MarkWeeklyObjective(player, "Variety", pieceType)
	local pieceDef = GameConfig.ObbyPieces[pieceType]
	if type(pieceDef) == "table" and (pieceDef.Category == "Mastery" or pieceDef.Unbuyable == true) then
		DataManager.MarkWeeklyObjective(player, "ShowcaseOrMastery")
	end
	if profile.CourseVerified == true then
		DataManager.MarkWeeklyObjective(player, "PlaceVerify")
	end
	local rankUp, newRank = DataManager.EvaluateArchitectRecognition(player)
	if rankUp and type(newRank) == "string" then
		AnalyticsTracker.LogCustom(player, "ArchitectRankEarned", ArchitectRecognition.RankIndex(newRank), newRank)
		feedbackEvent:FireClient(player, "Info", 0, ("Architect recognition: %s"):format(tostring(player:GetAttribute("ArchitectTitle") or newRank)))
	end
	if pieceType == "HeavyPushGate" then
		local meta = AnalyticsTracker.EnsureMeta(profile)
		if meta and meta.V2.FirstHeavyPushGatePlaced ~= true then
			meta.V2.FirstHeavyPushGatePlaced = true
			AnalyticsTracker.LogV2Step(player, profile, 7)
		end
	end

	-- Phase 8 FTUE: first StoneBlock place advances guide to step 1 (persist before unlock busy)
	if pieceType == "StoneBlock" then
		local prevFtue = math.max(0, math.floor(tonumber(profile.FtueStep) or 0))
		if prevFtue < 1 then
			profile.FtueStep = 1
			if not DataManager.SaveProfileNow(player) then
				profile.FtueStep = prevFtue
			else
				AnalyticsTracker.LogStep(player, 2, "Placed_First_Stone")
			end
		end
	end

	DataManager.SetProfileBusy(player, false)
	DataManager.SyncAttributes(player)
	-- AnalyticsMeta mutated after primary save — coalesce onto next persistence (no extra sync write)
	DataManager.RequestSaveSoon(player, 2.5)

	-- Ability-gated pieces placed mid-run can softlock guests who cannot clear them — reset those runs
	local clearsRuns = type(pieceDef.RequiredAbility) == "string" and pieceDef.RequiredAbility ~= ""
	local rebuildStartedAt = os.clock()
	rebuildPlayerObby(player, clearsRuns)
	AnalyticsTracker.LogPlacementDiag(player, "LaneRebuildMs", math.max(0, math.floor((os.clock() - rebuildStartedAt) * 1000)))
	AnalyticsTracker.LogPlacementDiag(player, "PlacementServerMs", math.max(0, math.floor((os.clock() - placeStartedAt) * 1000)))
	AnalyticsTracker.LogPlacementDiag(player, "PlacementSuccess", 1)

	if not clearsRuns then
		-- Re-open already-pushed gates for active runners (rebuild reseals gates)
		local ownerUserId = player.UserId
		local folder = obbyFoldersByUserId[ownerUserId]
		for runnerId, state in pairs(runStateByRunnerId) do
			if state.Active and state.TargetOwnerId == ownerUserId then
				local runner = Players:GetPlayerByUserId(runnerId)
				for segIdx, pushed in pairs(state.PushedGates) do
					if pushed == true then
						if folder then
							for _, child in ipairs(folder:GetChildren()) do
								if child:IsA("BasePart")
									and isPushGateType(child:GetAttribute("PieceType"))
									and child:GetAttribute("SegmentIndex") == segIdx
								then
									child.CanCollide = false
									child.Transparency = 0.85
								end
							end
						end
						if runner then
							task.delay(0.2, function()
								if runner.Parent then
									feedbackEvent:FireClient(runner, "GateRestored", ownerUserId, segIdx)
								end
							end)
						end
					end
				end
			end
		end
	end

	local mutationSuffix = if mutation ~= "Standard" then (" [%s]"):format(mutation) else ""
	local sourceSuffix = if usedBlueprint then " (Blueprint)" else ""
	feedbackEvent:FireClient(player, "PiecePlaced", pieceType, mutation)
	AnalyticsTracker.LogCustom(player, "PiecePlaced_" .. pieceType, #profile.ObbySegments, "place_" .. pieceType)
	local turnSuffix = if turn ~= "Forward" then (" [%s]"):format(turn) else ""
	return true, ("Placed %s%s%s%s (%d/%d)!"):format(pieceType, turnSuffix, mutationSuffix, sourceSuffix, #profile.ObbySegments, maxPieces)
end

clearFunc.OnServerInvoke = function(player: Player): (boolean, string)
	local profile = DataManager.GetProfile(player)
	if not profile then
		return false, "Profile still loading."
	end

	if DataManager.IsProfileBusy(player) then
		return false, "Please wait for current save to finish."
	end

	if #profile.ObbySegments == 0 then
		return false, "Obby is already empty."
	end

	DataManager.SetProfileBusy(player, true)
	local prevSegments = table.clone(profile.ObbySegments)
	local prevBestTime = profile.BestTime
	local prevBestRunner = profile.BestRunner
	local prevVerified = profile.CourseVerified == true
	local prevVerifiedBest = profile.VerifiedBestTime
	local prevBountyClaimed = if type(profile.BountyClaimedBy) == "table" then table.clone(profile.BountyClaimedBy) else {}
	table.clear(profile.ObbySegments)
	profile.BestTime = 0
	profile.BestRunner = ""
	profile.CourseVerified = false
	resetVerifiedBestTime(profile)
	local saved = DataManager.SaveProfileNow(player)
	if not saved then
		profile.ObbySegments = prevSegments
		profile.BestTime = prevBestTime
		profile.BestRunner = prevBestRunner
		profile.CourseVerified = prevVerified
		profile.VerifiedBestTime = prevVerifiedBest
		profile.BountyClaimedBy = prevBountyClaimed
		DataManager.SetProfileBusy(player, false)
		DataManager.SyncAttributes(player)
		return false, "Clear failed to save. Please try again."
	end

	local clearRev = AnalyticsTracker.BumpCourseRevision(profile)
	DataManager.OnCourseRevisionBumped(player, clearRev)
	DataManager.SetProfileBusy(player, false)
	DataManager.SyncAttributes(player)
	rebuildPlayerObby(player, true)

	return true, "Cleared obby course."
end

-- Phase 13: apply FeaturedLanes preset template onto an empty lane (no material cost)
applyTemplateFunc.OnServerInvoke = function(player: Player, presetIndex: any): (boolean, string)
	local idx = math.floor(tonumber(presetIndex) or 0)
	local presets = FeaturedLanes.Presets
	if idx < 1 or idx > #presets then
		return false, "Pick a valid lane template."
	end
	local profile = DataManager.GetProfile(player)
	if not profile then
		return false, "Profile still loading."
	end
	if DataManager.IsProfileBusy(player) then
		return false, "Please wait for current save to finish."
	end
	if type(profile.ObbySegments) == "table" and #profile.ObbySegments > 0 then
		return false, "Clear your lane first, then apply a template."
	end

	local preset = presets[idx]
	local built = {}
	local skippedGated = 0
	for _, seg in ipairs(preset.Segments) do
		local rawType = if type(seg) == "table" then tostring(seg.Type or "") else tostring(seg)
		local resolved = GameConfig.ResolveObstacleId(rawType) or rawType
		local pieceDef = GameConfig.ObbyPieces[resolved]
		if type(pieceDef) == "table" then
			-- Templates only place free starter pieces — never spend blueprints or skip gates
			local capTier = if type(profile.Upgrades) == "table" then (tonumber(profile.Upgrades.ObbyCapTier) or 1) else 1
			local reqTier = math.max(1, math.floor(tonumber(pieceDef.RequiredObbyCapTier) or 1))
			local reqAbility = pieceDef.RequiredAbility
			local needsAbility = type(reqAbility) == "string"
				and reqAbility ~= ""
				and not (type(profile.UnlockedAbilities) == "table" and profile.UnlockedAbilities[reqAbility] == true)
			local needsBlueprint = pieceDef.RequiresBlueprint == true
			local masteryLocked = pieceDef.Unbuyable == true
			local merchantLocked = pieceDef.MerchantExclusive == true
			local needsCap = reqTier > capTier
			if needsAbility or needsBlueprint or masteryLocked or merchantLocked or needsCap then
				skippedGated += 1
			else
				table.insert(built, { Type = resolved, Mutation = "Standard", Turn = "Forward" })
			end
		end
	end
	if #built == 0 then
		return false, if skippedGated > 0
			then "Template pieces need abilities/blueprints you don't have yet."
			else "Template has no placeable pieces."
	end

	local maxPieces = GameConfig.GetMaxObbyPieces(
		if type(profile.Upgrades) == "table" then (tonumber(profile.Upgrades.ObbyCapTier) or 1) else 1,
		player:GetAttribute("Gamepass_ExpandedPlot") == true
	)
	while #built > maxPieces do
		table.remove(built)
	end

	DataManager.SetProfileBusy(player, true)
	profile.ObbySegments = built
	profile.CourseVerified = false
	resetVerifiedBestTime(profile)
	local saved = DataManager.SaveProfileNow(player)
	if not saved then
		profile.ObbySegments = {}
		DataManager.SetProfileBusy(player, false)
		DataManager.SyncAttributes(player)
		return false, "Template failed to save."
	end
	local tmplRev = AnalyticsTracker.BumpCourseRevision(profile)
	DataManager.OnCourseRevisionBumped(player, tmplRev)
	DataManager.MarkWeeklyObjective(player, "ShowcaseOrMastery")
	DataManager.EvaluateArchitectRecognition(player)
	DataManager.SetProfileBusy(player, false)
	DataManager.SyncAttributes(player)
	rebuildPlayerObby(player, true)
	return true, ("Applied template: %s [%s]"):format(tostring(preset.Name), tostring(preset.Difficulty))
end

abilityEvent.OnServerEvent:Connect(function(player: Player, abilityName: any)
	if type(abilityName) ~= "string" then
		return
	end

	local profile = DataManager.GetProfile(player)
	if not profile or not profile.UnlockedAbilities[abilityName] then
		return
	end

	local now = os.clock()
	local userCooldowns = lastAbilityByUserId[player.UserId]
	if not userCooldowns then
		userCooldowns = {}
		lastAbilityByUserId[player.UserId] = userCooldowns
	end

	local cooldown = getAbilityCooldown(abilityName, player)
	if (now - (userCooldowns[abilityName] or 0)) < cooldown then
		return
	end

	if abilityName == "HeavyPush" then
		local state = runStateByRunnerId[player.UserId]
		if not state or not state.Active then
			feedbackEvent:FireClient(player, "Info", 0, "Start a lane run, then push the next gate")
			return
		end

		local ownerPlayer = Players:GetPlayerByUserId(state.TargetOwnerId)
		local ownerProfile = if ownerPlayer then DataManager.GetProfile(ownerPlayer) else nil
		local folder = obbyFoldersByUserId[state.TargetOwnerId]
		if not ownerProfile or not folder then
			return
		end

		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not root then
			return
		end

		local expectedIndex = state.ClearedIndex + 1
		local totalSegments = #ownerProfile.ObbySegments
		local pushReach = getPushReachForPlayer(player)

		-- Re-open a nearby gate that was already pushed then resealed by a mid-run rebuild
		for _, child in ipairs(folder:GetChildren()) do
			if child:IsA("BasePart") and isPushGateType(child:GetAttribute("PieceType")) and child.CanCollide then
				local segIdx = tonumber(child:GetAttribute("SegmentIndex"))
				if segIdx
					and state.PushedGates[segIdx]
					and (child.Position - root.Position).Magnitude <= pushReach
				then
					child.CanCollide = false
					child.Transparency = 0.85
					userCooldowns[abilityName] = now
					feedbackEvent:FireClient(player, "GateRestored", state.TargetOwnerId, segIdx)
					return
				end
			end
		end

		local pushed = false
		for _, child in ipairs(folder:GetChildren()) do
			if child:IsA("BasePart")
				and isPushGateType(child:GetAttribute("PieceType"))
				and child:GetAttribute("SegmentIndex") == expectedIndex
				and not state.PushedGates[expectedIndex]
				and (child.Position - root.Position).Magnitude <= pushReach
			then
				if advanceCheckpoint(player, state.TargetOwnerId, expectedIndex, totalSegments) then
					state.PushedGates[expectedIndex] = true
					child.CanCollide = false
					child.Transparency = 0.85
					userCooldowns[abilityName] = now
					pushed = true
					feedbackEvent:FireClient(player, "GateOpened", state.TargetOwnerId, expectedIndex)
				end
				break
			end
		end
		if not pushed then
			feedbackEvent:FireClient(player, "Info", 0, "Stand closer to the next push gate")
		end
	elseif abilityName == "Brace" then
		local braceDef = if abilityCfg and type(abilityCfg.Brace) == "table" then abilityCfg.Brace else nil
		local duration = if braceDef then (tonumber(braceDef.Duration) or 1.35) else 1.35
		if GameConfig.HasRelic(player, "VoidMaul") then
			local effects = GameConfig.GetRelicEffects("VoidMaul")
			duration += math.max(0, tonumber(effects and effects.BraceDurationBonus) or 0.55)
		end
		userCooldowns[abilityName] = now
		player:SetAttribute("BraceUntil", workspace:GetServerTimeNow() + duration)
		feedbackEvent:FireClient(player, "BraceStarted", duration)
	elseif abilityName == "GroundPound" then
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		local hum = character and character:FindFirstChildOfClass("Humanoid")
		if not root or not hum then
			return
		end
		-- Match client: dive / temper only while airborne
		if hum.FloorMaterial ~= Enum.Material.Air then
			return
		end
		local poundDef = if abilityCfg and type(abilityCfg.GroundPound) == "table" then abilityCfg.GroundPound else nil
		local reach = if poundDef then (tonumber(poundDef.SlamReach) or 12) else 12
		local temperSec = if poundDef then (tonumber(poundDef.TemperSeconds) or 8) else 8
		userCooldowns[abilityName] = now
		feedbackEvent:FireClient(player, "GroundPoundDive")
		local tempered = false
		local untilTime = workspace:GetServerTimeNow() + temperSec
		for _, folder in pairs(obbyFoldersByUserId) do
			for _, child in ipairs(folder:GetChildren()) do
				if child:IsA("BasePart")
					and child:GetAttribute("PieceType") == "CollapsingMagma"
					and (child.Position - root.Position).Magnitude <= reach
				then
					child:SetAttribute("TemperedUntil", untilTime)
					child.CanCollide = true
					child.Transparency = 0
					tempered = true
				end
			end
		end
		if tempered then
			feedbackEvent:FireClient(player, "MagmaTempered", temperSec)
		end
	elseif abilityName == "WallCling" then
		local clingDef = if abilityCfg and type(abilityCfg.WallCling) == "table" then abilityCfg.WallCling else nil
		local clingSec = if clingDef then (tonumber(clingDef.ClingSeconds) or 1.1) else 1.1
		userCooldowns[abilityName] = now
		feedbackEvent:FireClient(player, "WallClingStart", clingSec)
	elseif abilityName == "HighJump" or abilityName == "AirDash" then
		-- Client-authoritative movement impulse; server only validates unlock + cooldown
		userCooldowns[abilityName] = now
	end
end)
