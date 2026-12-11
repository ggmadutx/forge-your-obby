--!strict
-- Soft-launch readiness: catalog Ids, PieceSpecs, remotes, tags, bindables, VFX, lane/gym clearance.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local PieceSpecs = require(ReplicatedStorage.Shared.PieceSpecs)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

-- Ensure remotes exist before other services race clients
local remotesFolder = Remotes.GetFolder()

local soft = if type(GameConfig.SoftLaunch) == "table" then GameConfig.SoftLaunch else {}
local enabled = soft.Enabled ~= false

local REQUIRED_FUNCTIONS = {
	"ClaimOfflineRewards",
	"ClaimWeeklyUpdateGift",
	"GiftObbyPiece",
	"BuyMerchantItem",
	"CraftEquip",
	"PlaceObbyPiece",
	"ClearObby",
	"VerifyCourse",
	"ApplyLaneTemplate",
	"ClaimFriendDailyQuest",
	"StartForge",
	"ClaimForge",
	"StartForgeRecipe", -- alias of StartForge
	"ClaimCompletedForge", -- alias of ClaimForge
	"BuyUpgrade",
	"LikeObby",
	"EquipTrail",
	"Rebirth",
	"SendCourseChallenge",
	"RespondCourseChallenge",
}

local REQUIRED_EVENTS = {
	"MineNode",
	"MiningFeedback",
	"TrainRep",
	"TrainingFeedback",
	"AbilityUsed",
	"ObbyFeedback",
	"ServerAnnounce",
	"ClientMetric",
	"ClutchAlertEvent",
	"ChallengeInvite",
}

local REQUIRED_VFX_PACKS = {
	"MoltenOreBurst",
	"CourseClearFountain",
	"SkyfallMeteor",
	"WindUpdraftVortex",
	"TrailSummitPortal",
	"AbilityHeavyPush",
	"AbilityHighJump",
	"AbilityAirDash",
	"AbilityBrace",
	"AbilityGroundPound",
	"AbilityWallCling",
	"AbilitySecondWind",
	"AbilityIceGrip",
	"PieceMagmaTemper",
	"PieceSweeperHit",
	"PieceGlacierTraction",
	"PieceGravityInvert",
}

local function checkCatalog()
	local missing: { string } = {}
	local catalog = GameConfig.StoreCatalog
	if type(catalog) == "table" and type(catalog.DevProducts) == "table" then
		for _, prod in ipairs(catalog.DevProducts) do
			if type(prod) == "table" then
				local id = tonumber(prod.Id) or 0
				local key = tostring(prod.Key or prod.Title or "?")
				if not GameConfig.IsLiveCatalogId(id) then
					table.insert(missing, key)
				end
			end
		end
	end
	if type(catalog) == "table" and type(catalog.Gamepasses) == "table" then
		for _, pass in ipairs(catalog.Gamepasses) do
			if type(pass) == "table" then
				local id = tonumber(pass.Id) or 0
				local key = tostring(pass.Key or pass.Title or "?")
				if not GameConfig.IsLiveCatalogId(id) then
					table.insert(missing, "GP:" .. key)
				end
			end
		end
	end
	return missing
end

local function checkPieceSpecs(): { string }
	local missing: { string } = {}
	local pieces = GameConfig.ObbyPieces
	if type(pieces) ~= "table" then
		return missing
	end
	for pieceId, _ in pairs(pieces) do
		if type(pieceId) == "string" and type(PieceSpecs[pieceId]) ~= "table" then
			table.insert(missing, pieceId)
		end
	end
	table.sort(missing)
	return missing
end

local function checkRemotes(): { string }
	local missing: { string } = {}
	for _, name in ipairs(REQUIRED_FUNCTIONS) do
		local inst = remotesFolder:FindFirstChild(name)
		if not (inst and inst:IsA("RemoteFunction")) then
			table.insert(missing, "RF:" .. name)
		end
	end
	for _, name in ipairs(REQUIRED_EVENTS) do
		local inst = remotesFolder:FindFirstChild(name)
		if not (inst and inst:IsA("RemoteEvent")) then
			table.insert(missing, "RE:" .. name)
		end
	end
	return missing
end

local function checkChaosProductIcons(): { string }
	local missing: { string } = {}
	local catalog = GameConfig.StoreCatalog
	local products = if type(catalog) == "table" then catalog.DevProducts else nil
	if type(products) ~= "table" then
		return missing
	end
	for _, key in ipairs({ "TrophyFrenzyWindow", "LowGravityMeteorWindow" }) do
		for _, prod in ipairs(products) do
			if type(prod) == "table" and tostring(prod.Key) == key then
				if not GameConfig.IsLiveAssetId(prod.Icon) then
					table.insert(missing, key .. ".Icon")
				end
				break
			end
		end
	end
	return missing
end

local function checkLaneGymClearance(): { string }
	local bad: { string } = {}
	local spacing = if type(GameConfig.ObbyLayout) == "table" then (tonumber(GameConfig.ObbyLayout.PieceSpacingZ) or 16) else 16
	local plotLength = spacing * 42 -- expanded-cap style length sample
	-- Sample denser lane band so SoftLaunchReady catches far-slot overlap too
	for i = 0, 39 do
		local origin = GameConfig.GetLaneOrigin(i)
		if GameConfig.LaneOriginOverlapsGym(origin, plotLength) then
			table.insert(bad, ("lane%d@%.0f,%.0f"):format(i, origin.X, origin.Z))
		end
	end
	return bad
end

local function checkWeeklyGift(): string?
	local reward = GameConfig.GetWeeklyUpdateGiftReward(GameConfig.GetUtcWeekIndex())
	if type(reward) ~= "table" then
		return "WeeklyUpdateGift.Rewards empty"
	end
	return nil
end

local function checkOreMutations(): string?
	local muts = GameConfig.OreMutations
	if type(muts) ~= "table" then
		return "OreMutations missing"
	end
	for _, key in ipairs({ "Molten", "Prismatic", "VoidTouched" }) do
		if type(muts[key]) ~= "table" then
			return "OreMutations." .. key .. " missing"
		end
	end
	return nil
end

local function checkFirstMoments(): string?
	local moments = GameConfig.FirstMoments
	if type(moments) ~= "table" then
		return "FirstMoments missing"
	end
	if (tonumber(moments.StarterClearTrophies) or 0) < 1 then
		return "FirstMoments.StarterClearTrophies invalid"
	end
	if (tonumber(moments.StarterLaneStoneCount) or 0) < 1 then
		return "FirstMoments.StarterLaneStoneCount invalid"
	end
	local offline = GameConfig.Offline
	if type(offline) ~= "table" then
		return "Offline missing"
	end
	if offline.GuaranteeFirstMutation == false then
		return "Offline.GuaranteeFirstMutation off"
	end
	return nil
end

local function checkLanePath(): string?
	local layout = GameConfig.ObbyLayout
	if type(layout) ~= "table" then
		return "ObbyLayout missing"
	end
	local halfX = tonumber(layout.PlotHalfX) or 0
	local spacingX = tonumber(layout.LaneSpacingX) or 28
	if halfX < 8 or halfX * 2 >= spacingX then
		return "PlotHalfX must leave a gap between neighbor lanes"
	end
	local lanePath = ReplicatedStorage.Shared:FindFirstChild("LanePath")
	if not lanePath then
		return "LanePath module missing"
	end
	return nil
end

local function checkGameplayTags(): { string }
	local missing: { string } = {}
	-- WorldBuilder tags after defer; wait briefly so soft-launch smoke is honest
	local deadline = os.clock() + 6.0
	while os.clock() < deadline do
		local mines = #CollectionService:GetTagged("MineNode")
		local gyms = #CollectionService:GetTagged("GymStation")
		if mines > 0 and gyms > 0 then
			return missing
		end
		task.wait(0.25)
	end
	if #CollectionService:GetTagged("MineNode") == 0 then
		table.insert(missing, "tag:MineNode")
	end
	if #CollectionService:GetTagged("GymStation") == 0 then
		table.insert(missing, "tag:GymStation")
	end
	return missing
end

local function checkBindables(): { string }
	local missing: { string } = {}
	local deadline = os.clock() + 6.0
	while os.clock() < deadline do
		local chaos = ServerScriptService:FindFirstChild("TriggerChaosBindable")
		local clutch = ServerScriptService:FindFirstChild("BroadcastClutchRunner")
		if chaos and chaos:IsA("BindableEvent") and clutch and clutch:IsA("BindableEvent") then
			return missing
		end
		task.wait(0.25)
	end
	local chaos = ServerScriptService:FindFirstChild("TriggerChaosBindable")
	local clutch = ServerScriptService:FindFirstChild("BroadcastClutchRunner")
	if not (chaos and chaos:IsA("BindableEvent")) then
		table.insert(missing, "Bindable:TriggerChaosBindable")
	end
	if not (clutch and clutch:IsA("BindableEvent")) then
		table.insert(missing, "Bindable:BroadcastClutchRunner")
	end
	return missing
end

local function checkAtmosphereConfig(): { string }
	local missing: { string } = {}
	if type(GameConfig.ChaosSchedule) ~= "table" then
		table.insert(missing, "ChaosSchedule")
	end
	if type(GameConfig.WorldAtmosphere) ~= "table" then
		table.insert(missing, "WorldAtmosphere")
	end
	local branding = if type(GameConfig.Assets) == "table" then GameConfig.Assets.Branding else nil
	if type(branding) ~= "table" or not GameConfig.IsLiveAssetId(branding.GameLogo) then
		table.insert(missing, "Assets.Branding.GameLogo")
	end
	return missing
end

local function resolveVfxRoot(): Instance?
	local root = ReplicatedStorage:FindFirstChild("VFX")
	if root then
		return root
	end
	local shared = ReplicatedStorage:FindFirstChild("Shared")
	if shared then
		return shared:FindFirstChild("VFX")
	end
	return nil
end

local function checkVfxPacks(): { string }
	local missing: { string } = {}
	local deadline = os.clock() + 4.0
	local root: Instance? = nil
	while os.clock() < deadline do
		root = resolveVfxRoot()
		if root then
			break
		end
		task.wait(0.25)
	end
	if not root then
		table.insert(missing, "ReplicatedStorage.VFX")
		return missing
	end
	for _, packName in ipairs(REQUIRED_VFX_PACKS) do
		local folder = root:FindFirstChild(packName)
		if not folder then
			table.insert(missing, "VFX." .. packName)
		end
	end
	return missing
end

task.spawn(function()
	if not enabled then
		ReplicatedStorage:SetAttribute("SoftLaunchReady", true)
		return
	end

	-- Give WorldBuilder / Event services a beat to tag and create bindables
	task.wait(1.0)

	local missing = checkCatalog()
	local missingSpecs = checkPieceSpecs()
	local missingRemotes = checkRemotes()
	local missingIcons = checkChaosProductIcons()
	local overlappingLanes = checkLaneGymClearance()
	local weeklyErr = checkWeeklyGift()
	local mutErr = checkOreMutations()
	local firstMomentsErr = checkFirstMoments()
	local lanePathErr = checkLanePath()
	local missingTags = checkGameplayTags()
	local missingBindables = checkBindables()
	local missingAtmosphere = checkAtmosphereConfig()
	local missingVfx = checkVfxPacks()

	local requireLive = soft.RequireLiveProducts == true
	local catalogOk = (#missing == 0) or not requireLive
	-- VFX packs live in Studio (not Rojo); warn if missing but don't block SoftLaunchReady.
	local ready = catalogOk
		and (#missingSpecs == 0)
		and (#missingRemotes == 0)
		and (#missingIcons == 0)
		and (#overlappingLanes == 0)
		and weeklyErr == nil
		and mutErr == nil
		and firstMomentsErr == nil
		and lanePathErr == nil
		and (#missingTags == 0)
		and (#missingBindables == 0)
		and (#missingAtmosphere == 0)

	ReplicatedStorage:SetAttribute("SoftLaunchReady", ready)
	ReplicatedStorage:SetAttribute("SoftLaunchMissingProducts", table.concat(missing, ","))
	ReplicatedStorage:SetAttribute("SoftLaunchMissingPieceSpecs", table.concat(missingSpecs, ","))
	ReplicatedStorage:SetAttribute("SoftLaunchSmokeFailed", table.concat({
		table.concat(missingRemotes, ","),
		table.concat(overlappingLanes, ","),
		table.concat(missingIcons, ","),
		table.concat(missingTags, ","),
		table.concat(missingBindables, ","),
		table.concat(missingAtmosphere, ","),
		table.concat(missingVfx, ","),
		weeklyErr or "",
		mutErr or "",
		firstMomentsErr or "",
		lanePathErr or "",
	}, ";"))

	if #missing > 0 then
		warn(("[SoftLaunch] Placeholder catalog keys: %s"):format(table.concat(missing, ", ")))
	else
		print("[SoftLaunch] Store catalog Ids look live.")
	end
	if #missingSpecs > 0 then
		warn(("[SoftLaunch] PieceSpecs missing: %s"):format(table.concat(missingSpecs, ", ")))
	else
		print("[SoftLaunch] PieceSpecs cover all ObbyPieces.")
	end
	if #missingRemotes > 0 then
		warn(("[SoftLaunch] Missing remotes: %s"):format(table.concat(missingRemotes, ", ")))
	else
		print("[SoftLaunch] Required remotes present.")
	end
	if #missingIcons > 0 then
		warn(("[SoftLaunch] Chaos product icons blank: %s"):format(table.concat(missingIcons, ", ")))
	else
		print("[SoftLaunch] Trophy Frenzy / Low-G shop icons live.")
	end
	if #overlappingLanes > 0 then
		warn(("[SoftLaunch] Lane/gym overlap: %s"):format(table.concat(overlappingLanes, ", ")))
	else
		print("[SoftLaunch] Lane origins clear gym AABB (sampled 0–39).")
	end
	if #missingTags > 0 then
		warn(("[SoftLaunch] Missing gameplay tags: %s"):format(table.concat(missingTags, ", ")))
	else
		print("[SoftLaunch] MineNode + GymStation tags present.")
	end
	if #missingBindables > 0 then
		warn(("[SoftLaunch] Missing bindables: %s"):format(table.concat(missingBindables, ", ")))
	else
		print("[SoftLaunch] Chaos + clutch bindables present.")
	end
	if #missingAtmosphere > 0 then
		warn(("[SoftLaunch] Config gaps: %s"):format(table.concat(missingAtmosphere, ", ")))
	else
		print("[SoftLaunch] ChaosSchedule / WorldAtmosphere / Branding OK.")
	end
	if #missingVfx > 0 then
		warn(("[SoftLaunch] VFX packs missing (confirm Studio drop): %s"):format(table.concat(missingVfx, ", ")))
	else
		print("[SoftLaunch] P1 VFX packs present under ReplicatedStorage.VFX.")
	end
	if weeklyErr then
		warn("[SoftLaunch] " .. weeklyErr)
	else
		print("[SoftLaunch] Weekly Update Gift reward configured.")
	end
	if mutErr then
		warn("[SoftLaunch] " .. mutErr)
	else
		print("[SoftLaunch] OreMutations bag keys present.")
	end
	if firstMomentsErr then
		warn("[SoftLaunch] " .. firstMomentsErr)
	else
		print("[SoftLaunch] FirstMoments + first offline mutation guarantee configured.")
	end
	if lanePathErr then
		warn("[SoftLaunch] " .. lanePathErr)
	else
		print("[SoftLaunch] LanePath turns (Fwd/Left/Right/Up/Down) + plot corridor OK.")
	end
	-- AbilityAnims Ids may be 0; AbilityPoseAnimator procedural poses are the soft-launch default.
	print("[SoftLaunch] Ability poses: procedural AbilityPoseAnimator (uploaded Anims optional).")

	local ctr = if type(GameConfig.CtrScale) == "table" then GameConfig.CtrScale else nil
	if ctr then
		local pack = tostring(ctr.MapDressPackage or "B")
		local minDau = math.max(0, math.floor(tonumber(ctr.MinDauForThumbnailAB) or 1000))
		local ring = if ctr.AllowRingExpansion == true then "ALLOWED" else "LOCKED (current hub coords only)"
		print(("[SoftLaunch] Phase 6 CTR: MapDressPackage=%s · RingExpansion=%s · ThumbnailAB after ~%d DAU"):format(
			pack,
			ring,
			minDau
		))
		local notes = ctr.OpsNotes
		if type(notes) == "table" then
			for _, note in ipairs(notes) do
				if type(note) == "string" and note ~= "" then
					print("[SoftLaunch] CTR ops: " .. note)
				end
			end
		end
	end

	print("[SoftLaunch] Manual Studio smoke:")
	print("  1) FIRST CLEAR: place stone → Start Pad → Finish → FIRST CLEAR card + GO MINE")
	print("  2) TURNS: [R] / Turn btn → Left/Right/Up ghost, place bends off last piece")
	print("  3) LANE GREW: leave ≥90s with pieces → rejoin → purple banner → CLAIM & SEE glow")
	print("  4) RUST: leave ≥30m (FTUE done) → rusty banner → 3 gym reps or own clear shakes it off")
	print("  5) EXPLORE: Grove / Scrap Yard / Magma Vent / Glacier nodes + Scrapyard egg")
	print("  6) GYM LOOK: Anvil dumbbells, squat rack, turbine treadmill props")
	print("  7) FTUE 3–5 + weekly gift / shop products")
	print("  Sprint01: ActivationLoop_v2 = NEW cohort only · Partial = ActivationV2_PartialStep customs")
	print("  Sprint01: GuestRun* exclusivity · BuilderActivated · SpectateStarted on WATCH only")
	print("  Sprint01: mobile banner/shop clamp · Placement* diag · revision-matched verify")
	print("  Sprint02A: GrandForge + ArchitectArena kit + resource dress + client WorldIdentityFx")
	print("  Sprint02B: FTUE coach — purpose copy, waypoints, place-gate → verify → compete tip")
	print("  Sprint02C: placement juice — ghost outline/facing, PlaceTap/Pending/Fail, construct burst")
	print("  Sprint02C: feedback hierarchy L1–L4 · ability SFX identity · clear tiers · architect wipe")
	print("  Sprint02C: mine debris/dress pulse · craft/train juice · FtueGuide requires HeavyPushGate")
	print("  Sprint02C: ReducedEffects attr + mobile soft FOV · no invented SFX ids")
	print("  Sprint03: Course discovery filters · Comp* guest stats · difficulty blend")
	print("  Sprint03: SendCourseChallenge / ChallengeInvite · spectate EXIT restore")
	print("  Sprint03: solo showcase labeled · NPC vs real guests separated")
	print("  Sprint04: Architect recognition ranks · weekly objectives (no currency)")
	print("  Sprint04: Rust.Enabled=false (retention experiment) · SIM/OFFLINE return copy")
	print("  Sprint04: Welcome Back banner · friend presence quest labeled distinctly")
	local identity = if type(GameConfig.WorldIdentity) == "table" then GameConfig.WorldIdentity else nil
	if identity then
		print(("[SoftLaunch] WorldIdentity art=%s · forge=%s · arenas=%s · resources=%s"):format(
			tostring(identity.ArtDirection or "?"),
			tostring(identity.GrandForgeEnabled ~= false),
			tostring(identity.ArchitectArenaKitEnabled ~= false),
			tostring(identity.ResourceDressEnabled ~= false)
		))
	end
	print(("  SoftLaunchReady=%s"):format(tostring(ready)))

	local analytics = if type(GameConfig.Analytics) == "table" then GameConfig.Analytics else nil
	if analytics then
		print(("[SoftLaunch] Analytics: V1=%s (deprecated activation) · V2=%s · diagSample=%.2f"):format(
			tostring(analytics.FunnelV1Name or "CoreOnboardingLoop"),
			tostring(analytics.FunnelV2Name or "ActivationLoop_v2"),
			tonumber(analytics.PlacementDiagSampleRate) or 1
		))
	end
end)
