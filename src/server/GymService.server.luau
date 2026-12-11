--!strict
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local GYM_STATION_TAG = "GymStation"
local MAX_STATION_REACH = 18

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local DataManager = require(ServerScriptService.Server.DataManager)
local AnalyticsTracker = require(ServerScriptService.Server.AnalyticsTracker)

-- Shared server-side BindableEvent helper
local rebirthBindable = ServerScriptService:FindFirstChild("PlayerRebirthedEvent") :: BindableEvent?
if not rebirthBindable then
	rebirthBindable = Instance.new("BindableEvent")
	rebirthBindable.Name = "PlayerRebirthedEvent"
	rebirthBindable.Parent = ServerScriptService
end

local gymTrain = if type(GameConfig.GymTraining) == "table" then GameConfig.GymTraining else nil
local REP_COOLDOWN = if gymTrain then (tonumber(gymTrain.RepCooldown) or 0.4) else 0.4
local XP_PER_STAT_POINT = if gymTrain then (tonumber(gymTrain.XPPerStatPoint) or 10) else 10

local lastRepByUserId: { [number]: number } = {}

local craftFunc = Remotes.GetFunction("CraftEquip")
local trainEvent = Remotes.GetEvent("TrainRep")
local feedbackEvent = Remotes.GetEvent("TrainingFeedback")

local function ownsEquipment(profile: any, equipName: string): boolean
	if type(profile.OwnedEquipment) == "table" and profile.OwnedEquipment[equipName] == true then
		return true
	end
	if type(profile.GymEquipment) == "table" then
		if profile.GymEquipment[equipName] == true then
			return true
		end
		for _, owned in ipairs(profile.GymEquipment) do
			if owned == equipName then
				return true
			end
		end
	end
	return false
end

local function applyMuscleScaling(player: Player, stats: { Upper: number, Lower: number, Cardio: number, Core: number? })
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return
	end

	-- R15 HumanoidDescription / NumberValue body scale multipliers (clamped for playable proportions)
	local upperScale = math.clamp(1 + (stats.Upper - 5) * 0.008, 1, 2.1)
	local lowerScale = math.clamp(1 + (stats.Lower - 5) * 0.007, 1, 1.9)
	local speedBonus = math.clamp((stats.Cardio - 5) * 0.12, 0, 14)
	-- Passive jump scales with Lower so training feels useful before HighJump unlocks
	local jumpHeight = math.clamp(7.2 + (stats.Lower - 5) * 0.085, 7.2, 14.5)

	local widthVal = humanoid:FindFirstChild("BodyWidthScale") :: NumberValue?
	local depthVal = humanoid:FindFirstChild("BodyDepthScale") :: NumberValue?
	local heightVal = humanoid:FindFirstChild("BodyHeightScale") :: NumberValue?

	if widthVal then
		widthVal.Value = upperScale
	end
	if depthVal then
		depthVal.Value = (upperScale + lowerScale) * 0.5
	end
	if heightVal then
		heightVal.Value = math.clamp(1 + (lowerScale - 1) * 0.35, 1, 1.35)
	end

	humanoid.WalkSpeed = 16 + speedBonus
	pcall(function()
		humanoid.JumpHeight = jumpHeight
	end)
	-- Legacy JumpPower places still respond
	pcall(function()
		humanoid.JumpPower = math.clamp(50 + (stats.Lower - 5) * 0.65, 50, 95)
	end)
end

local function syncCharacterScaling(player: Player)
	local profile = DataManager.GetProfile(player)
	if profile then
		applyMuscleScaling(player, profile.Stats)
	end
end

local function bindPlayer(player: Player)
	player.CharacterAdded:Connect(function()
		task.defer(syncCharacterScaling, player)
	end)

	if player.Character then
		task.defer(syncCharacterScaling, player)
	end

	-- Trigger scaling as soon as DataManager.SyncAttributes finishes async profile load
	for _, statName in ipairs({
		"Upper",
		"Lower",
		"Cardio",
		"Core",
		"Stat_Upper",
		"Stat_Lower",
		"Stat_Cardio",
		"Stat_Core",
	}) do
		player:GetAttributeChangedSignal(statName):Connect(function()
			syncCharacterScaling(player)
		end)
	end
end

for _, player in ipairs(Players:GetPlayers()) do
	bindPlayer(player)
end

Players.PlayerAdded:Connect(bindPlayer)

Players.PlayerRemoving:Connect(function(player)
	lastRepByUserId[player.UserId] = nil
end)

rebirthBindable.Event:Connect(function(player: any)
	if typeof(player) ~= "Instance" or not player:IsA("Player") then
		return
	end
	lastRepByUserId[player.UserId] = nil
	task.defer(syncCharacterScaling, player)
end)

craftFunc.OnServerInvoke = function(player: Player, equipName: any): (boolean, string)
	if type(equipName) ~= "string" then
		return false, "Invalid equipment request."
	end

	local equipDef = GameConfig.GymEquipment[equipName]
	if not equipDef then
		return false, "Unknown equipment."
	end

	local profile = DataManager.GetProfile(player)
	if not profile then
		return false, "Profile still loading."
	end

	if DataManager.IsProfileBusy(player) or DataManager.IsClaimingOffline(player) then
		return false, "Please wait for current save to finish."
	end

	if ownsEquipment(profile, equipName) then
		-- Soft-launch / out-of-order craft can leave FtueStep behind; catch up on re-press.
		DataManager.ReconcileFtueFromProgress(player)
		return false, "You already forged " .. equipName .. "."
	end

	-- Validate ore balance atomically before deducting
	for oreName, requiredQty in pairs(equipDef.Cost) do
		local currentQty = DataManager.GetMaterial(profile, oreName)
		if currentQty < requiredQty then
			return false, ("Need %d %s (have %d)."):format(requiredQty, oreName, currentQty)
		end
	end

	DataManager.SetProfileBusy(player, true)
	local prevOres = DataManager.SnapshotMaterials(profile, equipDef.Cost)
	for oreName, requiredQty in pairs(equipDef.Cost) do
		DataManager.AddMaterial(profile, oreName, -requiredQty)
	end

	if type(profile.OwnedEquipment) ~= "table" then
		profile.OwnedEquipment = {}
	end
	if type(profile.GymEquipment) ~= "table" then
		profile.GymEquipment = {}
	end
	profile.OwnedEquipment[equipName] = true
	profile.GymEquipment[equipName] = true

	local saved = DataManager.SaveProfileNow(player)
	if not saved then
		DataManager.RestoreMaterials(profile, prevOres)
		profile.OwnedEquipment[equipName] = nil
		profile.GymEquipment[equipName] = nil
		DataManager.SetProfileBusy(player, false)
		DataManager.SyncAttributes(player)
		return false, "Forge failed to save. Please try again."
	end

	DataManager.SetProfileBusy(player, false)
	AnalyticsTracker.LogStep(player, 5, "Crafted_First_Equipment")
	if equipName == "AnvilDumbbells" then
		AnalyticsTracker.LogV2Step(player, profile, 5)
	end
	DataManager.AdvanceFtueStep(player, 4)
	DataManager.ReconcileFtueFromProgress(player)
	DataManager.SyncAttributes(player)

	return true, "Forged " .. equipName .. "!"
end

trainEvent.OnServerEvent:Connect(function(player: Player, equipName: any)
	if type(equipName) ~= "string" then
		return
	end

	local equipDef = GameConfig.GymEquipment[equipName]
	if not equipDef then
		return
	end

	local now = os.clock()
	local lastRep = lastRepByUserId[player.UserId] or 0
	if (now - lastRep) < REP_COOLDOWN then
		return
	end

	local profile = DataManager.GetProfile(player)
	if not profile then
		return
	end

	if DataManager.IsProfileBusy(player) or DataManager.IsClaimingOffline(player) then
		return
	end

	if not ownsEquipment(profile, equipName) then
		feedbackEvent:FireClient(player, "NotOwned", equipName)
		return
	end

	-- Soft launch: prefer GymStation tags; fall back to gym AABB if none tagged
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return
	end
	local stations = CollectionService:GetTagged(GYM_STATION_TAG)
	local hasStations = false
	local nearMatching = false
	for _, inst in ipairs(stations) do
		if inst:IsA("BasePart") then
			hasStations = true
			local equipId = tostring(inst:GetAttribute("EquipId") or "")
			if equipId == equipName and (root.Position - inst.Position).Magnitude <= MAX_STATION_REACH then
				nearMatching = true
				break
			end
		end
	end
	if hasStations then
		if not nearMatching then
			feedbackEvent:FireClient(player, "TooFar", "Stand at the matching gym station")
			return
		end
	else
		local layout = if type(GameConfig.ObbyLayout) == "table" then GameConfig.ObbyLayout else nil
		local gymCenter = if layout and typeof(layout.GymCenter) == "Vector3" then layout.GymCenter else Vector3.new(110, 0, -40)
		local half = if layout then (tonumber(layout.ZoneHalfExtent) or 30) else 30
		local p = root.Position
		if math.abs(p.X - gymCenter.X) > half or math.abs(p.Z - gymCenter.Z) > half then
			feedbackEvent:FireClient(player, "TooFar", "Train at the Iron Forge Gym")
			return
		end
	end

	lastRepByUserId[player.UserId] = now

	local statName = equipDef.Stat :: "Upper" | "Lower" | "Cardio" | "Core"
	if type(profile.StatProgress) ~= "table" then
		profile.StatProgress = { Upper = 0, Lower = 0, Cardio = 0, Core = 0 }
	end
	if profile.Stats[statName] == nil then
		profile.Stats[statName] = 5
	end
	if profile.StatProgress[statName] == nil then
		profile.StatProgress[statName] = 0
	end

	local baseGain = tonumber(equipDef.XPPerRep) or tonumber(equipDef.GainPerRep) or 1
	local gymTier = if type(profile.Upgrades) == "table" then (tonumber(profile.Upgrades.GymTier) or 1) else 1
	local gymMult = GameConfig.GetGymMultiplier(gymTier)
	local rustMult = DataManager.GetTrainGainMultiplier(player)
	local awardedGain = math.max(1, math.floor(baseGain * gymMult * rustMult + 0.5))

	local totalXP = math.max(0, math.floor(tonumber(profile.StatProgress[statName]) or 0)) + awardedGain
	local gainedPoints = math.floor(totalXP / XP_PER_STAT_POINT)
	profile.StatProgress[statName] = totalXP % XP_PER_STAT_POINT

	if gainedPoints > 0 and type(profile.Stats[statName]) == "number" then
		profile.Stats[statName] += gainedPoints
	end

	local unlockedNow: string? = nil
	local unlockRules: { any } = {}
	if type(equipDef.AbilityUnlocks) == "table" then
		for _, rule in ipairs(equipDef.AbilityUnlocks) do
			table.insert(unlockRules, rule)
		end
	elseif type(equipDef.AbilityUnlock) == "table" then
		table.insert(unlockRules, equipDef.AbilityUnlock)
	end
	for _, unlockRule in ipairs(unlockRules) do
		local abilityName = unlockRule.Ability or unlockRule.Name
		if type(abilityName) == "string" and not profile.UnlockedAbilities[abilityName] then
			if GameConfig.CanUnlockAbility(profile, abilityName) then
				profile.UnlockedAbilities[abilityName] = true
				unlockedNow = abilityName
			end
		end
	end

	local rustCleared = DataManager.TickRustGymRep(player)
	DataManager.SyncAttributes(player)
	applyMuscleScaling(player, profile.Stats)
	if unlockedNow then
		AnalyticsTracker.LogStep(player, 6, "Unlocked_First_Ability")
		if unlockedNow == "HeavyPush" then
			AnalyticsTracker.LogV2Step(player, profile, 6)
		end
		DataManager.AdvanceFtueStep(player, 5)
		-- Persist ability + FTUE immediately so crash cannot drop Heavy Push / merchant gate
		task.defer(function()
			if player.Parent and not DataManager.IsProfileBusy(player) then
				DataManager.SaveProfileNow(player)
			else
				DataManager.RequestSaveSoon(player, 1.5)
			end
		end)
	else
		-- Coalesce normal gym progress so abrupt death loses less XP/stat
		DataManager.RequestSaveSoon(player, 4)
	end

	feedbackEvent:FireClient(player, "RepComplete", statName, profile.Stats[statName], unlockedNow)
	if rustCleared then
		feedbackEvent:FireClient(player, "RustCleared", "Gym")
	elseif DataManager.GetRustStacks(player) > 0 then
		feedbackEvent:FireClient(
			player,
			"RustTick",
			DataManager.GetRustStacks(player),
			math.max(0, math.floor(tonumber(player:GetAttribute("RustRepsLeft")) or 0))
		)
	end
end)
