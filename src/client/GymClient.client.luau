--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local craftFunc = Remotes.GetFunction("CraftEquip")
local trainEvent = Remotes.GetEvent("TrainRep")
local trainingFeedbackEvent = Remotes.GetEvent("TrainingFeedback")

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
	notify(tostring(msg), if ok then Color3.fromRGB(125, 240, 165) else Color3.fromRGB(255, 120, 120))
end

local function tryTrain(equipName: string)
	trainEvent:FireServer(equipName)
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
			notify(("UNLOCKED ABILITY: %s!"):format(abilityName), Color3.fromRGB(115, 225, 255))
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
		local statInfo = if extra2 ~= nil then (" (" .. tostring(extra2) .. ")") else ""
		notify(("UNLOCKED ABILITY: %s%s!"):format(abilityName, statInfo), Color3.fromRGB(115, 225, 255))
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
		tryTrain("AnvilDumbbells")
	elseif input.KeyCode == Enum.KeyCode.Three then
		tryCraft("PistonSquatRack")
	elseif input.KeyCode == Enum.KeyCode.Four then
		tryTrain("PistonSquatRack")
	elseif input.KeyCode == Enum.KeyCode.Five then
		tryCraft("TurbineTreadmill")
	elseif input.KeyCode == Enum.KeyCode.Six then
		tryTrain("TurbineTreadmill")
	end
end)
