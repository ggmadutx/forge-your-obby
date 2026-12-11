--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local PieceSpecs = require(ReplicatedStorage.Shared.PieceSpecs)
local LanePath = require(ReplicatedStorage.Shared.LanePath)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local AbilityPoseAnimator = require(script.Parent.AbilityPoseAnimator)
-- Split HUD/dock modules (ObbyHudChrome / ObbySmartDock / ObbyDockActions / ObbySmartDockWidgets)
-- keep this file well under Luau's 200-local main-chunk limit.

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local juiceBus = playerGui:FindFirstChild("ForgeJuiceBus") :: BindableEvent?
if not juiceBus then
	juiceBus = Instance.new("BindableEvent")
	juiceBus.Name = "ForgeJuiceBus"
	juiceBus.Parent = playerGui
end
-- Touch-primary: hide [Key] hints; still enlarge hit targets whenever TouchEnabled
local IS_TOUCH = UserInputService.TouchEnabled
local TOUCH_ONLY = IS_TOUCH and not UserInputService.KeyboardEnabled
local TOUCH_MIN_PX = 44
local MOBILE_CONTROL_CLEARANCE = 148 -- keep dock above jump / thumbstick zones

local function keyLabel(key: string?, label: string): string
	if TOUCH_ONLY or type(key) ~= "string" or key == "" then
		return label
	end
	return ("[%s] %s"):format(key, label)
end
local placeFunc = Remotes.GetFunction("PlaceObbyPiece")
local clearFunc = Remotes.GetFunction("ClearObby")
local likeFunc = Remotes.GetFunction("LikeObby")
local claimOfflineFunc = Remotes.GetFunction("ClaimOfflineRewards")
local buyUpgradeFunc = Remotes.GetFunction("BuyUpgrade")
local equipTrailFunc = Remotes.GetFunction("EquipTrail")
local rebirthFunc = Remotes.GetFunction("Rebirth")
local applyTemplateFunc = Remotes.GetFunction("ApplyLaneTemplate")
local serverAnnounce = Remotes.GetEvent("ServerAnnounce")
local clientMetric = Remotes.GetEvent("ClientMetric")
local buyMerchantFunc = Remotes.GetFunction("BuyMerchantItem")
local giftPieceFunc = Remotes.GetFunction("GiftObbyPiece")
local claimWeeklyGiftFunc = Remotes.GetFunction("ClaimWeeklyUpdateGift")

local craftFunc = Remotes.GetFunction("CraftEquip")
local trainEvent = Remotes.GetEvent("TrainRep")
local abilityEvent = Remotes.GetEvent("AbilityUsed")
local feedbackEvent = Remotes.GetEvent("ObbyFeedback")

local lastAbilityUse: { [string]: number } = {}
local airDashUsedInJump = false
local secondWindUsedInJump = false
local wallClingUntil = 0
local iceGripPropsApplied = false
local activeRunStart: number? = nil
local lastVisitedOwnerId: number? = nil
local celebratedUpgradedVerify = false
local lastVisitedOwnerName: string? = nil
local selectedTurn: string = "Forward"

local ORE_SHORT: { [string]: string } = {
	Iron = "Fe",
	Titanium = "Ti",
	Obsidian = "Obs",
	Hardwood = "Wd",
	ScrapGears = "Gear",
	MagmaCore = "Mag",
	FrostCrystal = "Fr",
	AetherShard = "Ae",
}
local ORE_ORDER = {
	"Iron",
	"Titanium",
	"Obsidian",
	"Hardwood",
	"ScrapGears",
	"MagmaCore",
	"FrostCrystal",
	"AetherShard",
}

local function formatCost(costTable: { [string]: number }?): string
	if not costTable then
		return "?"
	end
	local parts = {}
	for _, oreName in ipairs(ORE_ORDER) do
		local qty = costTable[oreName]
		if qty and qty > 0 then
			table.insert(parts, ("%d %s"):format(qty, ORE_SHORT[oreName] or oreName))
		end
	end
	-- Catch any mats not in ORE_ORDER
	for oreName, qty in pairs(costTable) do
		local n = tonumber(qty) or 0
		if n > 0 and ORE_SHORT[oreName] == nil then
			table.insert(parts, ("%d %s"):format(n, tostring(oreName)))
		end
	end
	return if #parts > 0 then table.concat(parts, "+") else "Free"
end

local function formatPieceCost(pieceType: string): string
	local def = GameConfig.ObbyPieces[pieceType]
	return formatCost(if def then def.Cost else nil)
end

local function formatEquipCost(equipName: string): string
	local def = GameConfig.GymEquipment[equipName]
	return formatCost(if def then def.Cost else nil)
end

for _, guiName in ipairs({ "ObbyPolishHud", "ForgeUnifiedHud" }) do
	local existingHud = playerGui:FindFirstChild(guiName)
	if existingHud then
		existingHud:Destroy()
	end
end

local toastBus = playerGui:FindFirstChild("ForgeToastBus") :: BindableEvent?
if not toastBus then
	toastBus = Instance.new("BindableEvent")
	toastBus.Name = "ForgeToastBus"
	toastBus.Parent = playerGui
end


local createObbyHud = require(script.Parent.ObbyHudChrome)
local createObbySmartDockUi = require(script.Parent.ObbySmartDock)
local wireObbySmartDock = require(script.Parent.ObbyDockActions)

local ctx: any = {
	player = player,
	playerGui = playerGui,
	IS_TOUCH = IS_TOUCH,
	TOUCH_ONLY = TOUCH_ONLY,
	TOUCH_MIN_PX = TOUCH_MIN_PX,
	MOBILE_CONTROL_CLEARANCE = MOBILE_CONTROL_CLEARANCE,
	keyLabel = keyLabel,
	formatCost = formatCost,
	formatPieceCost = formatPieceCost,
	formatEquipCost = formatEquipCost,
	placeFunc = placeFunc,
	clearFunc = clearFunc,
	likeFunc = likeFunc,
	claimOfflineFunc = claimOfflineFunc,
	claimWeeklyGiftFunc = claimWeeklyGiftFunc,
	buyUpgradeFunc = buyUpgradeFunc,
	equipTrailFunc = equipTrailFunc,
	rebirthFunc = rebirthFunc,
	applyTemplateFunc = applyTemplateFunc,
	serverAnnounce = serverAnnounce,
	clientMetric = clientMetric,
	buyMerchantFunc = buyMerchantFunc,
	giftPieceFunc = giftPieceFunc,
	craftFunc = craftFunc,
	trainEvent = trainEvent,
	selectedTurn = selectedTurn,
	ORE_SHORT = ORE_SHORT,
	ORE_ORDER = ORE_ORDER,
	toastBus = toastBus,
	activeRunStart = activeRunStart,
	lastVisitedOwnerId = lastVisitedOwnerId,
	lastVisitedOwnerName = lastVisitedOwnerName,
}

local Hud = createObbyHud(ctx)
ctx.screenGui = Hud.screenGui
ctx.HUD_BELOW_TOP = Hud.HUD_BELOW_TOP
ctx.styleCard = Hud.styleCard
ctx.makeActionBtn = Hud.makeActionBtn
ctx.showToast = Hud.showToast
ctx.shopToggleBtn = Hud.shopToggleBtn
ctx.topRowSecondary = Hud.topRowSecondary
ctx.makeTopStat = Hud.makeTopStat
ctx.browseModal = Hud.browseModal
ctx.refreshLaneBrowser = Hud.refreshLaneBrowser

local DockUi = createObbySmartDockUi(ctx)
local Dock = wireObbySmartDock(ctx, DockUi)

local HUD_BELOW_TOP = Hud.HUD_BELOW_TOP
local coursePill = Hud.coursePill
local trophiesPill = Hud.trophiesPill
local statsPill = Hud.statsPill
local oresPill = Hud.oresPill
local MUTATED_ORDER = Hud.MUTATED_ORDER
local MUTATED_SHORT = Hud.MUTATED_SHORT
local mutatedPill = Hud.mutatedPill
local trophyBadge = Hud.trophyBadge
local verifiedBadge = Hud.verifiedBadge
local subStatusPill = Hud.subStatusPill
local showToast = Hud.showToast
local refreshRustBanner = Hud.refreshRustBanner
local refreshWhileAwayHud = Hud.refreshWhileAway
local lastRunOwnerId = Hud.lastRunOwnerId
local lastRunOwnerName = Hud.lastRunOwnerName
local lastRunPb = Hud.lastRunPb
local setLastRunMeta = Hud.setLastRunMeta
local runCard = Hud.runCard
local findStartPadForUser = Hud.findStartPadForUser
local teleportToStartPad = Hud.teleportToStartPad
local showEndOfRunCard = Hud.showEndOfRunCard
local previewPieceType = Dock.previewPieceType
local buildPreviewMode = Dock.buildPreviewMode
local dock = Dock.dock
local btnPush = Dock.btnPush
local btnJump = Dock.btnJump
local btnDash = Dock.btnDash
local btnBrace = Dock.btnBrace
local btnPound = Dock.btnPound
local btnCling = Dock.btnCling
local btnLike = Dock.btnLike
local btnPreview = Dock.btnPreview
local cycleTurn = Dock.cycleTurn
local setTrophyShopOpen = Dock.setTrophyShopOpen
local tryPlace = Dock.tryPlace
local refreshSmartDockLabels = Dock.refreshSmartDockLabels
local shopModal = Dock.shopModal
local upgPickaxeBtn = Dock.upgPickaxeBtn
local upgGymBtn = Dock.upgGymBtn
local upgCapBtn = Dock.upgCapBtn
local rebirthBtn = Dock.rebirthBtn
local refreshMerchantDisplay = Dock.refreshMerchantDisplay
local destroyGhost = Dock.destroyGhost
local updateGhostPreview = Dock.updateGhostPreview

-- selectedTurn lives in dock; keep a syncing local for ability/input code
local function refreshUnifiedHud()
	local matParts = {}
	for _, matId in ipairs(ORE_ORDER) do
		local qty = tonumber(player:GetAttribute("Ore_" .. matId)) or 0
		table.insert(matParts, ("%s %d"):format(ORE_SHORT[matId] or matId, qty))
	end
	oresPill.Text = table.concat(matParts, " · ")

	local mutParts = {}
	local mutTotal = 0
	for _, mutId in ipairs(MUTATED_ORDER) do
		local qty = math.max(0, math.floor(tonumber(player:GetAttribute("Mutated_" .. mutId)) or 0))
		mutTotal += qty
		local def = if type(GameConfig.OreMutations) == "table" then GameConfig.OreMutations[mutId] else nil
		local short = MUTATED_SHORT[mutId] or mutId
		local label = if type(def) == "table" and type(def.Label) == "string" then def.Label else short
		table.insert(mutParts, ("%s %d"):format(if qty > 0 then label else short, qty))
	end
	mutatedPill.Text = ("MUT BAG: %s"):format(table.concat(mutParts, " · "))
	mutatedPill.Visible = mutTotal > 0
	mutatedPill.TextColor3 = Color3.fromRGB(230, 190, 255)
	mutatedPill.BackgroundColor3 = Color3.fromRGB(42, 28, 62)

	local upper = tonumber(player:GetAttribute("Stat_Upper")) or 5
	local lower = tonumber(player:GetAttribute("Stat_Lower")) or 5
	local cardio = tonumber(player:GetAttribute("Stat_Cardio")) or 5
	local core = tonumber(player:GetAttribute("Stat_Core")) or 5
	statsPill.Text = ("Up:%d Low:%d Cardio:%d Core:%d"):format(upper, lower, cardio, core)

	local segments = tonumber(player:GetAttribute("ObbyCount")) or 0
	local maxPieces = tonumber(player:GetAttribute("MaxObbyPieces")) or 20
	coursePill.Text = ("OBBY: %d/%d"):format(segments, maxPieces)

	local trophies = tonumber(player:GetAttribute("Trophies")) or 0
	local rebirths = tonumber(player:GetAttribute("Rebirths")) or 0
	trophiesPill.Text = ("TROPHIES: %d (R%d)"):format(trophies, rebirths)
	trophyBadge.Visible = GameConfig.IsLiveAssetId(trophyBadge.Image) and trophies > 0
	verifiedBadge.Visible = GameConfig.IsLiveAssetId(verifiedBadge.Image) and player:GetAttribute("CourseVerified") == true

	-- Ability dock CD/readiness refreshed every frame in RenderStepped

	refreshSmartDockLabels()

	local pTier = tonumber(player:GetAttribute("Upgrade_PickaxeTier")) or 1
	local gTier = tonumber(player:GetAttribute("Upgrade_GymTier")) or 1
	local cTier = tonumber(player:GetAttribute("Upgrade_ObbyCapTier")) or 1

	local pNext = GameConfig.Upgrades.PickaxeTier.Costs[pTier + 1]
	local gNext = GameConfig.Upgrades.GymTier.Costs[gTier + 1]
	local cNext = GameConfig.Upgrades.ObbyCapTier.Costs[cTier + 1]

	upgPickaxeBtn.Text = if pNext then ("Pickaxe Tier %d -> %d (%d T)"):format(pTier, pTier + 1, pNext) else "Pickaxe Tier MAX"
	upgGymBtn.Text = if gNext then ("Gym Mult Tier %d -> %d (%d T)"):format(gTier, gTier + 1, gNext) else "Gym Mult Tier MAX"
	upgCapBtn.Text = if cNext then ("Max Obby Tier %d -> %d (%d T)"):format(cTier, cTier + 1, cNext) else "Max Obby Tier MAX"

	local totalStats = upper + lower + cardio + core
	rebirthBtn.Text = ("REBIRTH R%d -> R%d (%d / %d Total Stats)"):format(
		rebirths,
		rebirths + 1,
		totalStats,
		GameConfig.Rebirth.RequiredTotalStats
	)

	-- Phase 4: offline + rust + weekly gift share one WHILE YOU WERE AWAY line
	if typeof(refreshWhileAwayHud) == "function" then
		refreshWhileAwayHud()
	else
		refreshRustBanner()
	end
end

for _, attr in ipairs({
	"Ore_Iron", "Ore_Titanium", "Ore_Obsidian",
	"Ore_Hardwood", "Ore_ScrapGears", "Ore_MagmaCore", "Ore_FrostCrystal", "Ore_AetherShard",
	"Mutated_Molten", "Mutated_Prismatic", "Mutated_VoidTouched",
	"Stat_Upper", "Stat_Lower", "Stat_Cardio", "Stat_Core",
	"Trophies", "ObbyCount", "MaxObbyPieces", "Rebirths",
	"CourseVerified",
	"Equip_AnvilDumbbells", "Equip_PistonSquatRack", "Equip_TurbineTreadmill", "Equip_CoreCrucible",
	"Ability_HeavyPush", "Ability_HighJump", "Ability_AirDash",
	"Ability_Brace", "Ability_IceGrip", "Ability_GroundPound", "Ability_WallCling", "Ability_SecondWind",
	"Upgrade_PickaxeTier", "Upgrade_GymTier", "Upgrade_ObbyCapTier",
	"PendingOfflineTrophies", "PendingOfflineIron", "PendingOfflineRuns", "PendingOfflineMutations",
}) do
	player:GetAttributeChangedSignal(attr):Connect(refreshUnifiedHud)
end
refreshUnifiedHud()
refreshRustBanner()

for _, tipAttr in ipairs({ "LaneTipX", "LaneTipY", "LaneTipZ", "LaneFacing", "ObbyCount" }) do
	player:GetAttributeChangedSignal(tipAttr):Connect(function()
		if updateGhostPreview then
			updateGhostPreview()
		end
	end)
end
refreshMerchantDisplay()

local refreshAbilityDockButtons: (() -> ())? = nil

RunService.RenderStepped:Connect(function()
	refreshMerchantDisplay()
	if refreshAbilityDockButtons then
		refreshAbilityDockButtons()
	end

	-- Ice Grip: local traction while standing on ice / glacier pieces
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if root and hum then
		local clinging = os.clock() < wallClingUntil
		if clinging then
			-- Hold in place (XZ + Y) so Wraparound Wall cling is climbable
			root.AssemblyLinearVelocity = Vector3.zero
		elseif AbilityPoseAnimator.IsLooping("WallCling") then
			-- Timer ended or interrupted — release pose back to locomotion
			AbilityPoseAnimator.StopLoop("WallCling")
		end
		local onIce = hum.FloorMaterial == Enum.Material.Ice or hum.FloorMaterial == Enum.Material.Glacier
		local hasIceGrip = player:GetAttribute("Ability_IceGrip") == true
		local hasGlacier = player:GetAttribute("Relic_GlacierChisel") == true
		if onIce and (hasIceGrip or hasGlacier) then
			if not iceGripPropsApplied then
				-- Glacier Chisel alone = light grip; with IceGrip = max traction
				local friction = if hasIceGrip and hasGlacier then 1.45 elseif hasGlacier then 1.05 else 1.2
				root.CustomPhysicalProperties = PhysicalProperties.new(0.9, friction, 0.1, 1, 1)
				iceGripPropsApplied = true
				if juiceBus then
					juiceBus:Fire("AbilityIceGrip")
				end
			end
		elseif iceGripPropsApplied then
			root.CustomPhysicalProperties = PhysicalProperties.new(0.7, 0.3, 0.5, 1, 1)
			iceGripPropsApplied = false
		end
	end

	local activeEvent = tostring(workspace:GetAttribute("ActiveArenaEvent") or "None")
	local chaosName = tostring(ReplicatedStorage:GetAttribute("ChaosEvent") or "")
	local chaosEnds = tonumber(ReplicatedStorage:GetAttribute("ChaosEventEndsAt")) or 0
	local nowServer = workspace:GetServerTimeNow()
	if activeRunStart then
		local dt = os.clock() - activeRunStart
		subStatusPill.Text = ("RUN TIMER: %.2fs"):format(dt)
		subStatusPill.TextColor3 = Color3.fromRGB(255, 220, 95)
		subStatusPill.Visible = true
	elseif chaosName ~= "" and chaosEnds > nowServer then
		local left = math.max(0, math.ceil(chaosEnds - nowServer))
		subStatusPill.Text = ("CHAOS: %s — %ds"):format(chaosName, left)
		subStatusPill.TextColor3 = Color3.fromRGB(230, 160, 255)
		subStatusPill.Visible = true
	elseif activeEvent ~= "None" then
		subStatusPill.Text = ("EVENT: %s — %s"):format(activeEvent, tostring(workspace:GetAttribute("ActiveArenaEventDesc") or ""))
		subStatusPill.TextColor3 = Color3.fromRGB(255, 220, 95)
		subStatusPill.Visible = true
	else
		subStatusPill.Visible = false
	end
end)

-- Abilities & Keyboard Shortcuts (feel + CDs from GameConfig.Abilities)
local abilitiesCfg = if type(GameConfig.Abilities) == "table" then GameConfig.Abilities else {}

local function getAbilityDef(abilityName: string): { [string]: any }?
	local def = abilitiesCfg[abilityName]
	return if type(def) == "table" then def else nil
end

local function getAbilityCooldown(abilityName: string): number
	local def = getAbilityDef(abilityName)
	local cd = 1.2
	if def then
		local raw = tonumber(def.Cooldown)
		if raw == nil then
			cd = 1.2
		elseif raw <= 0 then
			return 0
		else
			cd = math.max(0.35, raw)
		end
	end
	if abilityName == "HeavyPush" and player:GetAttribute("Relic_SummitHammer") == true then
		local effects = GameConfig.GetRelicEffects("SummitHammer")
		cd *= math.clamp(tonumber(effects and effects.HeavyPushCooldownMult) or 0.6, 0.35, 1)
	elseif abilityName == "AirDash" and player:GetAttribute("Relic_VoidMaul") == true then
		local effects = GameConfig.GetRelicEffects("VoidMaul")
		cd *= math.clamp(tonumber(effects and effects.AirDashCooldownMult) or 0.82, 0.35, 1)
	end
	return math.max(0.35, cd)
end

local function isLocalPushGate(pieceType: any): boolean
	return pieceType == "HeavyPushGate" or pieceType == "BoulderPushGate"
end

local function setLocalGateState(ownerUserId: number, targetSegmentIndex: number?, isOpen: boolean)
	local obbyRoot = workspace:FindFirstChild("PlayerObbies")
	local folder = obbyRoot and obbyRoot:FindFirstChild("Obby_" .. tostring(ownerUserId))
	if not folder then
		return
	end
	for _, child in ipairs(folder:GetChildren()) do
		if child:IsA("BasePart") and isLocalPushGate(child:GetAttribute("PieceType")) then
			local segIdx = child:GetAttribute("SegmentIndex")
			if targetSegmentIndex == nil or segIdx == targetSegmentIndex then
				child.CanCollide = not isOpen
				child.Transparency = if isOpen then 0.75 else 0
			end
		end
	end
end

local function abilityReady(abilityName: string): boolean
	if player:GetAttribute("Ability_" .. abilityName) ~= true then
		return false
	end
	local now = os.clock()
	return (now - (lastAbilityUse[abilityName] or 0)) >= getAbilityCooldown(abilityName)
end

local function markAbilityUsed(abilityName: string)
	lastAbilityUse[abilityName] = os.clock()
end

-- Procedural R15 poses by default; live AbilityAnims rbxassetid:// overrides when set
local function playAbilityAnim(abilityName: string)
	AbilityPoseAnimator.Play(abilityName)
end

-- Phase 4: first unlock juice (pose + VFX) — abilities stay gym-earned, never free at spawn
local ABILITY_JUICE: { [string]: string } = {
	HeavyPush = "AbilityPush",
	HighJump = "AbilityJump",
	AirDash = "AbilityDash",
	Brace = "AbilityBrace",
	GroundPound = "AbilityPound",
	WallCling = "AbilityCling",
	IceGrip = "AbilityIceGrip",
	SecondWind = "AbilitySecondWind",
}
local knownAbilityUnlock: { [string]: boolean } = {}
for abilityName, _ in pairs(ABILITY_JUICE) do
	knownAbilityUnlock[abilityName] = player:GetAttribute("Ability_" .. abilityName) == true
end
local function celebrateAbilityUnlock(abilityName: string)
	if knownAbilityUnlock[abilityName] then
		return
	end
	if player:GetAttribute("Ability_" .. abilityName) ~= true then
		return
	end
	knownAbilityUnlock[abilityName] = true
	-- Pose + VFX only here; GymClient owns the unlock toast + earned-placeable line
	local poseId = if abilityName == "IceGrip"
		then "HighJump"
		elseif abilityName == "SecondWind" then "AirDash"
		else abilityName
	playAbilityAnim(poseId)
	local juiceKind = ABILITY_JUICE[abilityName]
	if juiceBus and juiceKind then
		juiceBus:Fire(juiceKind)
	end
end
for abilityName, _ in pairs(ABILITY_JUICE) do
	player:GetAttributeChangedSignal("Ability_" .. abilityName):Connect(function()
		if player:GetAttribute("Ability_" .. abilityName) == true then
			celebrateAbilityUnlock(abilityName)
		end
	end)
end

local function triggerHighJump()
	if player:GetAttribute("Ability_HighJump") ~= true then
		local def = getAbilityDef("HighJump")
		local req = if def then math.floor(tonumber(def.Required) or 34) else 34
		local cur = tonumber(player:GetAttribute("Stat_Lower")) or 5
		showToast(("High Jump at Lower %d — now %d. Train squat rack"):format(req, cur), Color3.fromRGB(255, 170, 110))
		return
	end
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not hum or not root or hum.FloorMaterial == Enum.Material.Air then
		return
	end
	if not abilityReady("HighJump") then
		return
	end
	local def = getAbilityDef("HighJump")
	local lower = tonumber(player:GetAttribute("Stat_Lower")) or 5
	local baseY = if def then (tonumber(def.BaseImpulseY) or 70) else 70
	local perStat = if def then (tonumber(def.ImpulsePerStat) or 0.45) else 0.45
	local maxY = if def then (tonumber(def.MaxImpulseY) or 96) else 96
	local impulseY = math.clamp(baseY + math.max(0, lower - 5) * perStat, baseY, maxY)
	markAbilityUsed("HighJump")
	playAbilityAnim("HighJump")
	hum:ChangeState(Enum.HumanoidStateType.Jumping)
	local v = root.AssemblyLinearVelocity
	root.AssemblyLinearVelocity = Vector3.new(v.X, impulseY, v.Z)
	abilityEvent:FireServer("HighJump")
	if juiceBus then
		juiceBus:Fire("AbilityJump")
	end
end

local function triggerAirDash()
	if player:GetAttribute("Ability_AirDash") ~= true then
		local def = getAbilityDef("AirDash")
		local req = if def then math.floor(tonumber(def.Required) or 42) else 42
		local cur = tonumber(player:GetAttribute("Stat_Cardio")) or 5
		showToast(("Air Dash at Cardio %d — now %d. Train treadmill"):format(req, cur), Color3.fromRGB(255, 170, 110))
		return
	end
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not hum or not root or hum.FloorMaterial ~= Enum.Material.Air then
		return
	end
	local usingSecondWind = false
	if airDashUsedInJump then
		if player:GetAttribute("Ability_SecondWind") == true and not secondWindUsedInJump then
			usingSecondWind = true
		else
			return
		end
	elseif not abilityReady("AirDash") then
		return
	end
	local def = getAbilityDef("AirDash")
	local cardio = tonumber(player:GetAttribute("Stat_Cardio")) or 5
	local baseSpeed = if def then (tonumber(def.BaseSpeed) or 78) else 78
	local speedPer = if def then (tonumber(def.SpeedPerStat) or 0.55) else 0.55
	local maxSpeed = if def then (tonumber(def.MaxSpeed) or 110) else 110
	local baseLift = if def then (tonumber(def.BaseLift) or 16) else 16
	local liftPer = if def then (tonumber(def.LiftPerStat) or 0.12) else 0.12
	local maxLift = if def then (tonumber(def.MaxLift) or 28) else 28
	local dashSpeed = math.clamp(baseSpeed + math.max(0, cardio - 5) * speedPer, baseSpeed, maxSpeed)
	local dashLift = math.clamp(baseLift + math.max(0, cardio - 5) * liftPer, baseLift, maxLift)
	local hasChrono = player:GetAttribute("Relic_ChronoBoots") == true
	if hasChrono then
		local chronoFx = GameConfig.GetRelicEffects("ChronoBoots")
		local speedMult = tonumber(chronoFx and chronoFx.AirDashSpeedMult) or 1.22
		local liftBonus = tonumber(chronoFx and chronoFx.AirDashLiftBonus) or 8
		dashSpeed = math.min(maxSpeed + 12, dashSpeed * speedMult)
		dashLift = math.min(maxLift + 6, dashLift + liftBonus)
	end
	if usingSecondWind then
		secondWindUsedInJump = true
	else
		markAbilityUsed("AirDash")
		airDashUsedInJump = true
	end
	local look = root.CFrame.LookVector
	local dir = Vector3.new(look.X, 0, look.Z)
	dir = if dir.Magnitude > 0.01 then dir.Unit else Vector3.new(0, 0, -1)
	playAbilityAnim("AirDash")
	root.AssemblyLinearVelocity = dir * dashSpeed + Vector3.new(0, dashLift, 0)
	if hasChrono then
		local trail = root:FindFirstChild("ChronoDashTrail") :: Trail?
		if trail then
			trail.Enabled = true
			task.delay(0.45, function()
				if trail.Parent then
					trail.Enabled = false
				end
			end)
		end
	end
	abilityEvent:FireServer("AirDash")
	if juiceBus then
		juiceBus:Fire(if usingSecondWind then "AbilitySecondWind" else "AbilityDash")
	end
end

local function triggerHeavyPush()
	if player:GetAttribute("Ability_HeavyPush") ~= true then
		local def = getAbilityDef("HeavyPush")
		local req = if def then math.floor(tonumber(def.Required) or 26) else 26
		local cur = tonumber(player:GetAttribute("Stat_Upper")) or 5
		showToast(("Heavy Push at Upper %d — now %d. Hold train at dumbbells"):format(req, cur), Color3.fromRGB(255, 170, 110))
		return
	end
	if not abilityReady("HeavyPush") then
		return
	end
	if not activeRunStart then
		showToast("Start a lane run, then push the next gate", Color3.fromRGB(255, 185, 95))
		return
	end
	playAbilityAnim("HeavyPush")
	abilityEvent:FireServer("HeavyPush")
end

local function triggerBrace()
	if player:GetAttribute("Ability_Brace") ~= true then
		local def = getAbilityDef("Brace")
		local req = if def then math.floor(tonumber(def.Required) or 48) else 48
		local cur = tonumber(player:GetAttribute("Stat_Upper")) or 5
		showToast(("Iron Brace at Upper %d (need Heavy Push) — now %d"):format(req, cur), Color3.fromRGB(255, 170, 110))
		return
	end
	if not abilityReady("Brace") then
		return
	end
	markAbilityUsed("Brace")
	playAbilityAnim("Brace")
	abilityEvent:FireServer("Brace")
	if juiceBus then
		juiceBus:Fire("AbilityBrace")
	end
end

local lastMissingAbilityToastAt = 0
local function triggerGroundPound()
	if player:GetAttribute("Ability_GroundPound") ~= true then
		local now = os.clock()
		if (now - lastMissingAbilityToastAt) < 2.5 then
			return
		end
		lastMissingAbilityToastAt = now
		local def = getAbilityDef("GroundPound")
		local req = if def then math.floor(tonumber(def.Required) or 40) else 40
		local cur = tonumber(player:GetAttribute("Stat_Core")) or 5
		showToast(("Ground Pound at Core %d — now %d. Craft Core Crucible"):format(req, cur), Color3.fromRGB(255, 170, 110))
		return
	end
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not hum or not root or hum.FloorMaterial ~= Enum.Material.Air then
		return
	end
	if not abilityReady("GroundPound") then
		return
	end
	local def = getAbilityDef("GroundPound")
	local diveY = if def then (tonumber(def.DiveImpulseY) or -130) else -130
	markAbilityUsed("GroundPound")
	playAbilityAnim("GroundPound")
	local v = root.AssemblyLinearVelocity
	root.AssemblyLinearVelocity = Vector3.new(v.X * 0.35, diveY, v.Z * 0.35)
	abilityEvent:FireServer("GroundPound")
	if juiceBus then
		juiceBus:Fire("AbilityPound")
	end
end

local function tryWallCling()
	if player:GetAttribute("Ability_WallCling") ~= true then
		return
	end
	if not abilityReady("WallCling") then
		return
	end
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not root or not hum or hum.FloorMaterial ~= Enum.Material.Air then
		return
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { char }
	local candidates = {
		workspace:Raycast(root.Position, root.CFrame.LookVector * 4.5, params),
		workspace:Raycast(root.Position, -root.CFrame.RightVector * 4.5, params),
		workspace:Raycast(root.Position, root.CFrame.RightVector * 4.5, params),
	}
	local hit: RaycastResult? = nil
	-- Prefer ObstacleRuntime WraparoundWall ClingSurface, else any vertical
	for _, result in ipairs(candidates) do
		if result and math.abs(result.Normal.Y) <= 0.45 then
			local inst = result.Instance
			if inst:GetAttribute("ClingSurface") == true or inst:GetAttribute("RequiredAbility") == "WallCling" then
				hit = result
				break
			end
			if hit == nil then
				hit = result
			end
		end
	end
	if not hit then
		return
	end
	markAbilityUsed("WallCling")
	-- Press into the wall and face it for the cling loop pose
	local n = hit.Normal
	local flat = Vector3.new(n.X, 0, n.Z)
	if flat.Magnitude > 0.05 then
		flat = flat.Unit
		local pressPos = root.Position - flat * 0.45
		root.CFrame = CFrame.lookAt(pressPos, pressPos - flat)
	end
	root.AssemblyLinearVelocity = Vector3.zero
	local clingDef = getAbilityDef("WallCling")
	local clingSec = if clingDef then (tonumber(clingDef.ClingSeconds) or 1.1) else 1.1
	wallClingUntil = os.clock() + clingSec
	AbilityPoseAnimator.StartLoop("WallCling")
	abilityEvent:FireServer("WallCling")
	if juiceBus then
		juiceBus:Fire("AbilityCling")
	end
end

btnPush.MouseButton1Click:Connect(triggerHeavyPush)
btnJump.MouseButton1Click:Connect(triggerHighJump)
btnDash.MouseButton1Click:Connect(triggerAirDash)
btnBrace.MouseButton1Click:Connect(triggerBrace)
btnPound.MouseButton1Click:Connect(triggerGroundPound)
btnCling.MouseButton1Click:Connect(tryWallCling)

local function abilityDockVisual(
	shortName: string,
	abilityKey: string,
	unlocked: boolean,
	ready: boolean
): (string, Color3)
	if not unlocked then
		local def = getAbilityDef(abilityKey)
		local req = if def then math.max(1, math.floor(tonumber(def.Required) or 1)) else 1
		local statName = if def and type(def.Stat) == "string" then def.Stat else nil
		local cur = if statName then (tonumber(player:GetAttribute("Stat_" .. statName)) or 5) else 5
		local minReb = if def then math.max(0, math.floor(tonumber(def.MinRebirths) or 0)) else 0
		local rebirths = tonumber(player:GetAttribute("Rebirths")) or 0
		if minReb > rebirths then
			return ("%s R%d"):format(shortName, minReb), Color3.fromRGB(44, 52, 68)
		end
		return ("%s %d/%d"):format(shortName, math.min(cur, req), req), Color3.fromRGB(44, 52, 68)
	end
	if ready then
		return shortName .. " ✓", Color3.fromRGB(48, 92, 72)
	end
	local cd = getAbilityCooldown(abilityKey)
	local elapsed = os.clock() - (lastAbilityUse[abilityKey] or 0)
	local left = math.max(0, cd - elapsed)
	return ("%s %.1f"):format(shortName, left), Color3.fromRGB(72, 58, 48)
end

refreshAbilityDockButtons = function()
	local pushUnlocked = player:GetAttribute("Ability_HeavyPush") == true
	local jumpUnlocked = player:GetAttribute("Ability_HighJump") == true
	local dashUnlocked = player:GetAttribute("Ability_AirDash") == true
	local braceUnlocked = player:GetAttribute("Ability_Brace") == true
	local poundUnlocked = player:GetAttribute("Ability_GroundPound") == true
	local clingUnlocked = player:GetAttribute("Ability_WallCling") == true
	local pushReady = pushUnlocked and abilityReady("HeavyPush")
	local jumpReady = jumpUnlocked and abilityReady("HighJump")
	local dashReady = dashUnlocked and abilityReady("AirDash")
	local braceReady = braceUnlocked and abilityReady("Brace")
	local poundReady = poundUnlocked and abilityReady("GroundPound")
	local clingReady = clingUnlocked and abilityReady("WallCling")
	local pushLabel, pushColor = abilityDockVisual("Push", "HeavyPush", pushUnlocked, pushReady)
	local jumpLabel, jumpColor = abilityDockVisual("Jump", "HighJump", jumpUnlocked, jumpReady)
	local dashLabel, dashColor = abilityDockVisual("Dash", "AirDash", dashUnlocked, dashReady)
	local braceLabel, braceColor = abilityDockVisual("Brace", "Brace", braceUnlocked, braceReady)
	local poundLabel, poundColor = abilityDockVisual("Pound", "GroundPound", poundUnlocked, poundReady)
	local clingLabel, clingColor = abilityDockVisual("Cling", "WallCling", clingUnlocked, clingReady)
	btnPush.Text = keyLabel("E", pushLabel)
	btnJump.Text = keyLabel("F", jumpLabel)
	btnDash.Text = keyLabel("Q", dashLabel)
	btnBrace.Text = keyLabel("T", braceLabel)
	btnPound.Text = keyLabel("Ctrl", poundLabel)
	btnCling.Text = keyLabel(if TOUCH_ONLY then nil else "Space", clingLabel)
	btnPush.BackgroundColor3 = pushColor
	btnJump.BackgroundColor3 = jumpColor
	btnDash.BackgroundColor3 = dashColor
	btnBrace.BackgroundColor3 = braceColor
	btnPound.BackgroundColor3 = poundColor
	btnCling.BackgroundColor3 = clingColor
	local showMid = pushUnlocked or jumpUnlocked or dashUnlocked or braceUnlocked or poundUnlocked or clingUnlocked
	btnBrace.Visible = showMid
	btnPound.Visible = showMid
	btnCling.Visible = showMid
end

local function ensureChronoTrail(character: Model)
	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return
	end
	local existing = root:FindFirstChild("ChronoDashTrail")
	if existing then
		existing:Destroy()
	end
	if player:GetAttribute("Relic_ChronoBoots") ~= true then
		return
	end
	local a0 = root:FindFirstChild("ChronoAtt0") :: Attachment?
	local a1 = root:FindFirstChild("ChronoAtt1") :: Attachment?
	if not a0 then
		a0 = Instance.new("Attachment")
		a0.Name = "ChronoAtt0"
		a0.Position = Vector3.new(-0.6, -1, 0)
		a0.Parent = root
	end
	if not a1 then
		a1 = Instance.new("Attachment")
		a1.Name = "ChronoAtt1"
		a1.Position = Vector3.new(0.6, -1, 0)
		a1.Parent = root
	end
	local trail = Instance.new("Trail")
	trail.Name = "ChronoDashTrail"
	trail.Attachment0 = a0
	trail.Attachment1 = a1
	trail.Color = ColorSequence.new(Color3.fromRGB(90, 220, 255), Color3.fromRGB(180, 120, 255))
	trail.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.15),
		NumberSequenceKeypoint.new(1, 1),
	})
	trail.Lifetime = 0.35
	trail.MinLength = 0.1
	trail.FaceCamera = true
	trail.Enabled = false
	trail.Parent = root
end

local function bindCharacter(character: Model)
	airDashUsedInJump = false
	secondWindUsedInJump = false
	wallClingUntil = 0
	iceGripPropsApplied = false
	AbilityPoseAnimator.StopLoop("WallCling")
	task.defer(ensureChronoTrail, character)
	local hum = character:WaitForChild("Humanoid") :: Humanoid
	hum.StateChanged:Connect(function(_, newState)
		if newState == Enum.HumanoidStateType.Landed or newState == Enum.HumanoidStateType.Running then
			airDashUsedInJump = false
			secondWindUsedInJump = false
		end
	end)
end
if player.Character then
	bindCharacter(player.Character)
end
player.CharacterAdded:Connect(bindCharacter)
player:GetAttributeChangedSignal("Relic_ChronoBoots"):Connect(function()
	if player.Character then
		ensureChronoTrail(player.Character)
	end
end)

UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
	if gameProcessed then
		return
	end
	if input.KeyCode == Enum.KeyCode.B then
		setTrophyShopOpen(not shopModal.Visible)
	elseif input.KeyCode == Enum.KeyCode.R then
		cycleTurn()
	elseif input.KeyCode == Enum.KeyCode.Z then
		tryPlace("StoneBlock")
	elseif input.KeyCode == Enum.KeyCode.X then
		tryPlace("HeavyPushGate")
	elseif input.KeyCode == Enum.KeyCode.C then
		tryPlace("HighLedge")
	elseif input.KeyCode == Enum.KeyCode.V then
		tryPlace("DashGap")
	elseif input.KeyCode == Enum.KeyCode.N then
		tryPlace("BouncePad")
	elseif input.KeyCode == Enum.KeyCode.M then
		tryPlace("SpeedStrip")
	elseif input.KeyCode == Enum.KeyCode.Backspace then
		local ok, msg = clearFunc:InvokeServer()
		showToast(tostring(msg), if ok then Color3.fromRGB(255, 210, 120) else Color3.fromRGB(255, 120, 120))
		Dock.previewPieceType = nil
		Dock.buildPreviewMode = false
		btnPreview.Text = "Preview Off"
		btnPreview.BackgroundColor3 = Color3.fromRGB(70, 88, 120)
		destroyGhost()
	elseif input.KeyCode == Enum.KeyCode.E then
		triggerHeavyPush()
	elseif input.KeyCode == Enum.KeyCode.F then
		triggerHighJump()
	elseif input.KeyCode == Enum.KeyCode.Q then
		triggerAirDash()
	elseif input.KeyCode == Enum.KeyCode.T then
		triggerBrace()
	elseif input.KeyCode == Enum.KeyCode.LeftControl or input.KeyCode == Enum.KeyCode.RightControl then
		triggerGroundPound()
	elseif input.KeyCode == Enum.KeyCode.Space then
		tryWallCling()
	elseif input.KeyCode == Enum.KeyCode.G and lastVisitedOwnerId then
		local ok, msg = likeFunc:InvokeServer(lastVisitedOwnerId)
		showToast(tostring(msg), if ok then Color3.fromRGB(125, 240, 165) else Color3.fromRGB(255, 120, 120))
	end
	-- Gym hotkeys 1–6 owned solely by GymClient (avoid double craft/train fires)
end)

feedbackEvent.OnClientEvent:Connect(function(kind: string, arg1: any, arg2: any, arg3: any, arg4: any, arg5: any, arg6: any)
	if kind == "RunStarted" then
		activeRunStart = os.clock()
		ctx.activeRunStart = activeRunStart
		runCard.Visible = false
		destroyGhost()
		local ownerId = tonumber(arg3)
		lastRunOwnerId = ownerId or player.UserId
		lastRunOwnerName = tostring(arg2 or player.DisplayName)
		if ownerId and ownerId ~= player.UserId then
			lastVisitedOwnerId = ownerId
			lastVisitedOwnerName = tostring(arg2 or "Player")
			ctx.lastVisitedOwnerId = lastVisitedOwnerId
			ctx.lastVisitedOwnerName = lastVisitedOwnerName
			btnLike.Text = keyLabel("G", ("Upvote %s"):format(lastVisitedOwnerName))
			local ownerPlr = Players:GetPlayerByUserId(ownerId)
			lastRunPb = if ownerPlr then tonumber(ownerPlr:GetAttribute("VerifiedBestTime")) else nil
		else
			lastRunPb = tonumber(player:GetAttribute("VerifiedBestTime")) or tonumber(player:GetAttribute("ObbyBestTime"))
		end
		setLastRunMeta(lastRunOwnerId, lastRunOwnerName, lastRunPb)
		showToast(("Run Started on %s's Obby (%d pieces)!"):format(tostring(arg2 or "Your"), tonumber(arg1) or 0), Color3.fromRGB(110, 235, 145))
	elseif kind == "PiecePlaced" then
		local pieceType = tostring(arg1 or "")
		local pieceDef = if type(GameConfig.ObbyPieces) == "table" then GameConfig.ObbyPieces[pieceType] else nil
		local label = if type(pieceDef) == "table" and type(pieceDef.Label) == "string" then pieceDef.Label else pieceType
		if pieceType == "HeavyPushGate" and player:GetAttribute("CourseVerified") ~= true then
			showToast(
				("%s placed — race your upgraded lane to verify!"):format(label),
				Color3.fromRGB(120, 220, 255)
			)
		else
			showToast(("%s placed"):format(label), Color3.fromRGB(140, 210, 255))
		end
	elseif kind == "CheckpointCleared" then
		showToast(("Checkpoint %d / %d Cleared!"):format(tonumber(arg1) or 0, tonumber(arg2) or 0), Color3.fromRGB(135, 215, 255))
	elseif kind == "CourseCompleted" then
		activeRunStart = nil
		ctx.activeRunStart = nil
		updateGhostPreview()
		local reward = tonumber(arg1) or 1
		local totalTrophies = tonumber(arg2) or 0
		local visitedOwner = arg3
		local runTime = tonumber(arg4) or 0
		local isRecord = arg5 == true
		local firstClearBonus = math.max(0, math.floor(tonumber(arg6) or 0))
		local ownerLabel = if type(visitedOwner) == "string" then visitedOwner else lastRunOwnerName
		local isGuestClear = type(visitedOwner) == "string" and visitedOwner ~= ""
		local hasGate = false
		do
			local root = workspace:FindFirstChild("PlayerObbies")
			local folder = root and root:FindFirstChild("Obby_" .. tostring(player.UserId))
			if folder then
				for _, d in ipairs(folder:GetDescendants()) do
					if d:IsA("BasePart") and string.find(d.Name, "HeavyPushGate", 1, true) then
						hasGate = true
						break
					end
				end
			end
		end
		-- Sprint 02C hierarchy: fire one clear-tier juice (FeedbackJuice no longer auto-FirstClear)
		local upgradedVerifyBeat = not isGuestClear
			and hasGate
			and player:GetAttribute("CourseVerified") == true
			and not celebratedUpgradedVerify
		if upgradedVerifyBeat then
			celebratedUpgradedVerify = true
		end
		if juiceBus then
			if firstClearBonus > 0 then
				juiceBus:Fire("ClearFirstStarter")
			elseif isGuestClear and isRecord then
				juiceBus:Fire("ClearPersonalBest")
			elseif isGuestClear then
				juiceBus:Fire("ClearGuestCourse")
			elseif isRecord then
				juiceBus:Fire("ClearPersonalBest")
			elseif upgradedVerifyBeat then
				juiceBus:Fire("ClearUpgradedVerify")
			else
				juiceBus:Fire("ClearOwnRoutine")
			end
		end
		showEndOfRunCard(runTime, reward, totalTrophies, isRecord, ownerLabel, firstClearBonus)
		if firstClearBonus > 0 then
			showToast(
				("Arena cleared! +%d · +%d starter — mine Iron, forge Anvil Dumbbells, unlock Heavy Push"):format(
					reward,
					firstClearBonus
				),
				Color3.fromRGB(255, 230, 110)
			)
		elseif upgradedVerifyBeat then
			showToast(
				("Upgraded course verified in %.2fs! +%d — invite a friend to wipe"):format(runTime, reward),
				Color3.fromRGB(120, 230, 180)
			)
		elseif isRecord then
			showToast(("PERSONAL BEST %.2fs! +%d Trophies"):format(runTime, reward), Color3.fromRGB(255, 230, 100))
		elseif isGuestClear then
			showToast(("Guest clear in %.2fs! +%d Trophies"):format(runTime, reward), Color3.fromRGB(255, 210, 90))
		else
			showToast(("Cleared in %.2fs · +%d"):format(runTime, reward), Color3.fromRGB(200, 215, 140))
		end
	elseif kind == "FirstLaneGrew" or kind == "LaneGrewClaimed" then
		local muts = math.max(0, math.floor(tonumber(arg1) or 0))
		local pad = findStartPadForUser(player.UserId)
		if pad then
			teleportToStartPad(pad)
		end
		if kind == "FirstLaneGrew" then
			showToast(
				("Overnight growth! %d pieces mutated — rewards claimed, walk the glow."):format(math.max(1, muts)),
				Color3.fromRGB(210, 150, 255)
			)
		elseif muts > 0 then
			showToast(("Overnight mutations live — %d glowing pieces on your lane."):format(muts), Color3.fromRGB(195, 140, 255))
		end
	elseif kind == "RustCleared" then
		refreshRustBanner()
		local how = tostring(arg1 or "Warmup")
		showToast(
			if how == "LaneClear" then "Rust shaken off — lane clear warmed you up!" else "Rust shaken off — you're sharp again!",
			Color3.fromRGB(140, 230, 160)
		)
	elseif kind == "VisitorStarted" then
		showToast(
			("%s challenged YOUR arena (%d pcs) — make them wipe!"):format(tostring(arg1 or "Someone"), tonumber(arg2) or 0),
			Color3.fromRGB(120, 210, 255)
		)
	elseif kind == "VisitorWiped" then
		showToast(
			("%s WIPED on your obstacles (checkpoint %d) — the forge holds"):format(
				tostring(arg1 or "A runner"),
				tonumber(arg2) or 0
			),
			Color3.fromRGB(255, 155, 90)
		)
	elseif kind == "CreatorRoyalty" then
		showToast(
			("%s cleared your course — +%d Creator Trophy"):format(tostring(arg2 or "A player"), tonumber(arg1) or 1),
			Color3.fromRGB(255, 200, 95)
		)
	elseif kind == "NpcRoyalty" then
		-- Softer than real guest activity (Sprint 02C Task 7)
		showToast(
			("Sim visitor cleared · +%d"):format(tonumber(arg1) or 1),
			Color3.fromRGB(170, 185, 160)
		)
	elseif kind == "BountyBeat" then
		showToast(
			("BOUNTY! Beat Verified PB (%.2fs → %.2fs) — +%d Trophies"):format(
				tonumber(arg3) or 0,
				tonumber(arg4) or 0,
				tonumber(arg1) or 5
			),
			Color3.fromRGB(255, 220, 75)
		)
	elseif kind == "BountyPaid" then
		showToast(
			("%s beat your Verified PB! +%d Bounty Trophies"):format(tostring(arg2 or "A challenger"), tonumber(arg1) or 3),
			Color3.fromRGB(130, 235, 165)
		)
	elseif kind == "ArenaEventStarted" then
		-- Phase 5: chaos reads as a server moment, not inventory fluff
		showToast(
			("SERVER MOMENT: %s — %s"):format(tostring(arg1 or "SURGE"), tostring(arg2 or "")),
			Color3.fromRGB(195, 130, 255)
		)
	elseif kind == "GiftReceived" then
		showToast(("GIFT from %s: +1 %s Blueprint!"):format(tostring(arg1 or "A player"), tostring(arg2 or "Blueprint")), Color3.fromRGB(115, 240, 175))
	elseif kind == "GateOpened" then
		local ownerUserId = tonumber(arg1)
		local segIdx = tonumber(arg2)
		if ownerUserId and segIdx then
			lastAbilityUse["HeavyPush"] = os.clock()
			setLocalGateState(ownerUserId, segIdx, true)
			if juiceBus then
				juiceBus:Fire("AbilityPush")
			end
		end
	elseif kind == "GateRestored" then
		-- Mid-run rebuild reopen — do not burn HeavyPush cooldown
		local ownerUserId = tonumber(arg1)
		local segIdx = tonumber(arg2)
		if ownerUserId and segIdx then
			setLocalGateState(ownerUserId, segIdx, true)
			if juiceBus then
				juiceBus:Fire("AbilityPush")
			end
		end
	elseif kind == "ResetGates" then
		local ownerUserId = tonumber(arg1)
		if ownerUserId then
			setLocalGateState(ownerUserId, nil, false)
		end
		activeRunStart = nil
		ctx.activeRunStart = nil
		updateGhostPreview()
	elseif kind == "BraceStarted" then
		showToast("Iron Brace!", Color3.fromRGB(255, 200, 120))
	elseif kind == "BraceHold" then
		showToast("Braced — knockback ignored", Color3.fromRGB(180, 230, 160))
	elseif kind == "GroundPoundDive" then
		-- Impulse already applied locally; server ack
	elseif kind == "MagmaTempered" then
		showToast(("Magma tempered %ds"):format(math.floor(tonumber(arg1) or 8)), Color3.fromRGB(255, 160, 90))
	elseif kind == "WallClingStart" then
		local clingSec = tonumber(arg1) or 1.1
		wallClingUntil = os.clock() + clingSec
		AbilityPoseAnimator.StartLoop("WallCling")
	elseif kind == "SweeperKnock" then
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root then
			local braceUntil = tonumber(player:GetAttribute("BraceUntil")) or 0
			if workspace:GetServerTimeNow() < braceUntil then
				return
			end
			local dx = tonumber(arg1) or 0
			local dy = tonumber(arg2) or 0
			local dz = tonumber(arg3) or 0
			local dir = Vector3.new(dx, dy, dz)
			if dir.Magnitude > 0.05 then
				dir = dir.Unit
				local v = root.AssemblyLinearVelocity
				root.AssemblyLinearVelocity = v + dir * 48 + Vector3.new(0, 22, 0)
			end
		end
	elseif kind == "BouncePad" then
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		local hum = character and character:FindFirstChildOfClass("Humanoid")
		if root and hum then
			hum:ChangeState(Enum.HumanoidStateType.Jumping)
			local v = root.AssemblyLinearVelocity
			root.AssemblyLinearVelocity = Vector3.new(v.X, 85, v.Z)
		end
	elseif kind == "WindUpdraft" then
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		local hum = character and character:FindFirstChildOfClass("Humanoid")
		if root and hum then
			hum:ChangeState(Enum.HumanoidStateType.Jumping)
			local v = root.AssemblyLinearVelocity
			root.AssemblyLinearVelocity = Vector3.new(v.X, 78, v.Z)
		end
	elseif kind == "ConveyorBoost" then
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root then
			local dx = tonumber(arg1) or 0
			local dy = tonumber(arg2) or 0
			local dz = tonumber(arg3) or 0
			local dir = Vector3.new(dx, dy, dz)
			if dir.Magnitude > 0.05 then
				dir = dir.Unit
				local v = root.AssemblyLinearVelocity
				root.AssemblyLinearVelocity = v + dir * 22
			end
		end
	elseif kind == "GravityInvert" then
		local duration = math.clamp(tonumber(arg1) or 3.5, 0.5, 8)
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		local hum = character and character:FindFirstChildOfClass("Humanoid")
		if root and hum then
			-- Do not stack obstacle invert with server chaos/arena lift forces
			local nowServer = workspace:GetServerTimeNow()
			local chaosLowG = (tonumber(ReplicatedStorage:GetAttribute("ChaosLowGravityEndsAt")) or 0) > nowServer
			local arenaZero = workspace:GetAttribute("ActiveArenaEvent") == "ZeroGravity"
			if chaosLowG or arenaZero then
				showToast("Gravity already warped — invert skipped", Color3.fromRGB(180, 200, 230))
				return
			end

			local oldForce = root:FindFirstChild("GravityInvertForce")
			if oldForce then
				oldForce:Destroy()
			end
			local attachment = root:FindFirstChild("GravityInvertAtt") :: Attachment?
			if not attachment then
				attachment = Instance.new("Attachment")
				attachment.Name = "GravityInvertAtt"
				attachment.Parent = root
			end
			local force = Instance.new("VectorForce")
			force.Name = "GravityInvertForce"
			force.Attachment0 = attachment
			force.RelativeTo = Enum.ActuatorRelativeTo.World
			-- Cancel default gravity and push upward lightly for the invert window
			local mass = root.AssemblyMass
			force.Force = Vector3.new(0, workspace.Gravity * mass * 1.65, 0)
			force.Parent = root
			task.delay(duration, function()
				if force.Parent then
					force:Destroy()
				end
			end)
		end
	elseif kind == "EasterEgg" then
		local reward = tonumber(arg1) or 0
		local label = tostring(arg2 or "Secret Relic")
		showToast(("SECRET: %s (+%d Trophies)"):format(label, reward), Color3.fromRGB(255, 170, 255))
	elseif kind == "Info" then
		showToast(tostring(arg2 or arg1 or ""), Color3.fromRGB(180, 200, 230))
	end
end)
