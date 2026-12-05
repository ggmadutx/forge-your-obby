--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local DataManager = require(ServerScriptService.Server.DataManager)

local REP_COOLDOWN = 0.55
local XP_PER_STAT_POINT = 10

local lastRepByUserId: { [number]: number } = {}
local statProgressByUserId: { [number]: { [string]: number } } = {}

local craftFunc = Remotes.GetFunction("CraftEquip")
local trainEvent = Remotes.GetEvent("TrainRep")
local feedbackEvent = Remotes.GetEvent("TrainingFeedback")

local function ownsEquipment(profile: DataManager.PlayerProfile, equipName: string): boolean
	for _, owned in ipairs(profile.GymEquipment) do
		if owned == equipName then
			return true
		end
	end
	return false
end

local function applyMuscleScaling(player: Player, stats: { Upper: number, Lower: number, Cardio: number, Core: number })
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return
	end

	-- R15 HumanoidDescription / NumberValue body scale multipliers (clamped for playable proportions)
	local upperScale = math.clamp(1 + (stats.Upper - 5) * 0.008, 1, 2.1)
	local lowerScale = math.clamp(1 + (stats.Lower - 5) * 0.007, 1, 1.9)
	local speedBonus = math.clamp((stats.Cardio - 5) * 0.12, 0, 14)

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
	for _, statName in ipairs({ "Upper", "Lower", "Cardio", "Core" }) do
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
	statProgressByUserId[player.UserId] = nil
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

	if ownsEquipment(profile, equipName) then
		return false, "You already forged " .. equipName .. "."
	end

	-- Validate ore balance atomically before deducting
	for oreName, requiredQty in pairs(equipDef.Cost) do
		local currentQty = profile.Ores[oreName] or 0
		if currentQty < requiredQty then
			return false, ("Need %d %s (have %d)."):format(requiredQty, oreName, currentQty)
		end
	end

	for oreName, requiredQty in pairs(equipDef.Cost) do
		profile.Ores[oreName] = (profile.Ores[oreName] or 0) - requiredQty
	end

	table.insert(profile.GymEquipment, equipName)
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

	if not ownsEquipment(profile, equipName) then
		feedbackEvent:FireClient(player, "NotOwned", equipName)
		return
	end

	lastRepByUserId[player.UserId] = now

	local statName = equipDef.Stat :: "Upper" | "Lower" | "Cardio" | "Core"
	local userProgress = statProgressByUserId[player.UserId]
	if not userProgress then
		userProgress = {}
		statProgressByUserId[player.UserId] = userProgress
	end

	local totalXP = (userProgress[statName] or 0) + equipDef.XPPerRep
	local gainedPoints = math.floor(totalXP / XP_PER_STAT_POINT)
	userProgress[statName] = totalXP % XP_PER_STAT_POINT

	if gainedPoints > 0 then
		profile.Stats[statName] += gainedPoints
	end

	local unlockedNow: string? = nil
	local unlockRule = equipDef.AbilityUnlock
	if unlockRule and profile.Stats[statName] >= unlockRule.Required then
		if not profile.UnlockedAbilities[unlockRule.Name] then
			profile.UnlockedAbilities[unlockRule.Name] = true
			unlockedNow = unlockRule.Name
		end
	end

	DataManager.SyncAttributes(player)
	applyMuscleScaling(player, profile.Stats)

	feedbackEvent:FireClient(player, "RepComplete", statName, profile.Stats[statName], unlockedNow)
end)
