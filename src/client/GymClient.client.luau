--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local craftFunc = Remotes.GetFunction("CraftEquip")
local trainEvent = Remotes.GetEvent("TrainRep")
local trainingFeedbackEvent = Remotes.GetEvent("TrainingFeedback")

local gymTrain = if type(GameConfig.GymTraining) == "table" then GameConfig.GymTraining else nil
local HOLD_TRAIN = gymTrain == nil or gymTrain.HoldRepeatEnabled ~= false
local holdEquip: string? = nil
local lastHoldFire = 0
local HOLD_INTERVAL = if gymTrain then (tonumber(gymTrain.RepCooldown) or 0.4) else 0.4

-- Remove legacy debug HUD if present
for _, hudName in ipairs({ "GymHud", "ForgeHud" }) do
	local legacyHud = playerGui:FindFirstChild(hudName)
	if legacyHud then
		legacyHud:Destroy()
	end
end

local function notify(message: string, color: Color3?)
	local toastBus = playerGui:FindFirstChild("ForgeToastBus") :: BindableEvent?
	if toastBus then
		toastBus:Fire(message, color or Color3.fromRGB(255, 195, 95))
	end
end

local function tryCraft(equipName: string)
	local def = GameConfig.GymEquipment[equipName]
	if not def then
		return
	end
	local ok, msg = craftFunc:InvokeServer(equipName)
	if ok and equipName == "AnvilDumbbells" then
		local abilities = GameConfig.Abilities
		local heavy = if type(abilities) == "table" then abilities.HeavyPush else nil
		local req = if type(heavy) == "table" then math.floor(tonumber(heavy.Required) or 26) else 26
		notify(("Forged! Hold Upper to unlock Heavy Push (need Upper %d)"):format(req), Color3.fromRGB(125, 240, 165))
	else
		notify(tostring(msg), if ok then Color3.fromRGB(125, 240, 165) else Color3.fromRGB(255, 120, 120))
	end
end

local function tryTrain(equipName: string)
	trainEvent:FireServer(equipName)
end

local function beginHoldTrain(equipName: string)
	holdEquip = equipName
	tryTrain(equipName)
	lastHoldFire = os.clock()
end

local function endHoldTrain(equipName: string?)
	if equipName == nil or holdEquip == equipName then
		holdEquip = nil
	end
end

if HOLD_TRAIN then
	RunService.Heartbeat:Connect(function()
		if not holdEquip then
			return
		end
		local now = os.clock()
		if (now - lastHoldFire) >= HOLD_INTERVAL then
			lastHoldFire = now
			tryTrain(holdEquip)
		end
	end)
end

trainingFeedbackEvent.OnClientEvent:Connect(function(kindOrMessage: any, extra1: any, extra2: any, unlockedNow: any)
	if kindOrMessage == "NotOwned" then
		notify(("Craft %s first!"):format(tostring(extra1 or "that equipment")), Color3.fromRGB(255, 125, 125))
		return
	end

	if kindOrMessage == "TooFar" then
		notify(tostring(extra1 or "Train inside the Iron Forge Gym"), Color3.fromRGB(255, 185, 95))
		return
	end

	if kindOrMessage == "RepComplete" then
		local statName = tostring(extra1 or "Muscle")
		local newValue = tonumber(extra2) or 0
		notify(("+%s training! %s is now %d"):format(statName, statName, newValue), Color3.fromRGB(255, 195, 95))

		local abilityName = if type(unlockedNow) == "string" then unlockedNow else nil
		if abilityName and abilityName ~= "" then
			local abilities = GameConfig.Abilities
			local def = if type(abilities) == "table" then abilities[abilityName] else nil
			local label = if type(def) == "table" and type(def.Label) == "string" then def.Label else abilityName
			notify(("UNLOCKED: %s!"):format(label), Color3.fromRGB(115, 225, 255))
			-- Phase 3: one earned placeable — fantasy matches progression
			local pieceId = GameConfig.GetAbilityUnlockPlaceable(abilityName)
			if pieceId then
				local pieceDef = GameConfig.ObbyPieces[pieceId]
				local pieceLabel = if type(pieceDef) == "table" and type(pieceDef.Label) == "string"
					then pieceDef.Label
					else pieceId
				local cost = GameConfig.FormatCostShort(if type(pieceDef) == "table" then pieceDef.Cost else nil)
				local costBit = if cost ~= "" then (" · %s"):format(cost) else ""
				notify(
					("NEW OBSTACLE: %s%s — open Build and place it to make racers wipe!"):format(pieceLabel, costBit),
					Color3.fromRGB(255, 210, 120)
				)
			end
		end
		return
	end

	if kindOrMessage == "RustCleared" then
		notify("Rust shaken off — gym warm-up complete!", Color3.fromRGB(140, 230, 160))
		return
	end

	if kindOrMessage == "RustTick" then
		local stacks = tonumber(extra1) or 0
		local left = tonumber(extra2) or 0
		if stacks > 0 and left > 0 then
			notify(("Warming up… %d gym rep%s left to clear rust."):format(left, if left == 1 then "" else "s"), Color3.fromRGB(220, 200, 150))
		end
		return
	end

	if kindOrMessage == "AbilityUnlocked" then
		local abilityName = tostring(extra1 or "Ability")
		local abilities = GameConfig.Abilities
		local def = if type(abilities) == "table" then abilities[abilityName] else nil
		local label = if type(def) == "table" and type(def.Label) == "string" then def.Label else abilityName
		local statInfo = if extra2 ~= nil then (" (" .. tostring(extra2) .. ")") else ""
		notify(("UNLOCKED: %s%s!"):format(label, statInfo), Color3.fromRGB(115, 225, 255))
		local pieceId = GameConfig.GetAbilityUnlockPlaceable(abilityName)
		if pieceId then
			local pieceDef = GameConfig.ObbyPieces[pieceId]
			local pieceLabel = if type(pieceDef) == "table" and type(pieceDef.Label) == "string"
				then pieceDef.Label
				else pieceId
			notify(("Earned placeable: %s — place it on your lane!"):format(pieceLabel), Color3.fromRGB(255, 210, 120))
		end
		return
	end

	if type(kindOrMessage) == "string" and kindOrMessage ~= "" then
		local lower = string.lower(kindOrMessage)
		local isWarning = string.find(lower, "craft", 1, true) ~= nil
			or string.find(lower, "need", 1, true) ~= nil
			or string.find(lower, "invalid", 1, true) ~= nil
		notify(kindOrMessage, if isWarning then Color3.fromRGB(255, 125, 125) else Color3.fromRGB(255, 195, 95))
	end
end)

UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
	if gameProcessed then
		return
	end

	if input.KeyCode == Enum.KeyCode.One then
		tryCraft("AnvilDumbbells")
	elseif input.KeyCode == Enum.KeyCode.Two then
		if HOLD_TRAIN then
			beginHoldTrain("AnvilDumbbells")
		else
			tryTrain("AnvilDumbbells")
		end
	elseif input.KeyCode == Enum.KeyCode.Three then
		tryCraft("PistonSquatRack")
	elseif input.KeyCode == Enum.KeyCode.Four then
		if HOLD_TRAIN then
			beginHoldTrain("PistonSquatRack")
		else
			tryTrain("PistonSquatRack")
		end
	elseif input.KeyCode == Enum.KeyCode.Five then
		tryCraft("TurbineTreadmill")
	elseif input.KeyCode == Enum.KeyCode.Six then
		if HOLD_TRAIN then
			beginHoldTrain("TurbineTreadmill")
		else
			tryTrain("TurbineTreadmill")
		end
	elseif input.KeyCode == Enum.KeyCode.Seven then
		tryCraft("CoreCrucible")
	elseif input.KeyCode == Enum.KeyCode.Eight then
		if HOLD_TRAIN then
			beginHoldTrain("CoreCrucible")
		else
			tryTrain("CoreCrucible")
		end
	end
end)

UserInputService.InputEnded:Connect(function(input: InputObject, _gameProcessed: boolean)
	if input.KeyCode == Enum.KeyCode.Two then
		endHoldTrain("AnvilDumbbells")
	elseif input.KeyCode == Enum.KeyCode.Four then
		endHoldTrain("PistonSquatRack")
	elseif input.KeyCode == Enum.KeyCode.Six then
		endHoldTrain("TurbineTreadmill")
	elseif input.KeyCode == Enum.KeyCode.Eight then
		endHoldTrain("CoreCrucible")
	end
end)
