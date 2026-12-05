--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Remotes = require(ReplicatedStorage.Shared.Remotes)

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local craftFunc = Remotes.GetFunction("CraftEquip")
local trainEvent = Remotes.GetEvent("TrainRep")
local syncEvent = Remotes.GetEvent("ProfileSynced")
local feedbackEvent = Remotes.GetEvent("TrainingFeedback")

-- Compact live HUD for ores, stats, and status messages
local screenGui = Instance.new("ScreenGui")
screenGui.Name = "ForgeHud"
screenGui.ResetOnSpawn = false
screenGui.Parent = playerGui

local panel = Instance.new("Frame")
panel.Size = UDim2.fromOffset(320, 145)
panel.Position = UDim2.fromOffset(16, 16)
panel.BackgroundColor3 = Color3.fromRGB(20, 22, 28)
panel.BackgroundTransparency = 0.2
panel.BorderSizePixel = 0
panel.Parent = screenGui

local corner = Instance.new("UICorner")
corner.CornerRadius = UDim.new(0, 8)
corner.Parent = panel

local statusLabel = Instance.new("TextLabel")
statusLabel.Size = UDim2.new(1, -16, 1, -12)
statusLabel.Position = UDim2.fromOffset(8, 6)
statusLabel.BackgroundTransparency = 1
statusLabel.TextColor3 = Color3.fromRGB(240, 244, 250)
statusLabel.TextXAlignment = Enum.TextXAlignment.Left
statusLabel.TextYAlignment = Enum.TextYAlignment.Top
statusLabel.Font = Enum.Font.Code
statusLabel.TextSize = 13
statusLabel.TextWrapped = true
statusLabel.Text = "Loading Forge Your Obby HUD..."
statusLabel.Parent = panel

local lastBanner = "Mine Iron -> [1] Craft Dumbbells -> [2] Train Upper"

-- Authoritative client cache; ProfileSynced payload wins over delayed attribute replication
local hudState = {
	Iron = 0,
	Titanium = 0,
	Obsidian = 0,
	Upper = 5,
	Lower = 5,
	Cardio = 5,
	HeavyPush = false,
	HighJump = false,
	AirDash = false,
}

local function refreshHud()
	local pushUnlocked = if hudState.HeavyPush then "YES" else "no"
	local jumpUnlocked = if hudState.HighJump then "YES" else "no"
	local dashUnlocked = if hudState.AirDash then "YES" else "no"

	statusLabel.Text = table.concat({
		("ORES  | Iron: %d  Ti: %d  Obs: %d"):format(hudState.Iron, hudState.Titanium, hudState.Obsidian),
		("STATS | Upper: %d  Lower: %d  Cardio: %d"):format(hudState.Upper, hudState.Lower, hudState.Cardio),
		("SKILL | Push: %s  Jump: %s  Dash: %s"):format(pushUnlocked, jumpUnlocked, dashUnlocked),
		"KEYS  | [1] Craft Dumbbells (8 Iron)  [2] Train Upper",
		"      | [3] Craft SquatRack  [4] Train Lower",
		("> %s"):format(lastBanner),
	}, "\n")
end

local function applyAttributesFallback()
	local iron = player:GetAttribute("Ore_Iron")
	local titanium = player:GetAttribute("Ore_Titanium")
	local obsidian = player:GetAttribute("Ore_Obsidian")
	local upper = player:GetAttribute("Upper")
	local lower = player:GetAttribute("Lower")
	local cardio = player:GetAttribute("Cardio")

	if typeof(iron) == "number" then
		hudState.Iron = iron
	end
	if typeof(titanium) == "number" then
		hudState.Titanium = titanium
	end
	if typeof(obsidian) == "number" then
		hudState.Obsidian = obsidian
	end
	if typeof(upper) == "number" then
		hudState.Upper = upper
	end
	if typeof(lower) == "number" then
		hudState.Lower = lower
	end
	if typeof(cardio) == "number" then
		hudState.Cardio = cardio
	end

	-- Abilities are only set true by the server; nil means not unlocked yet or not replicated
	if player:GetAttribute("Ability_HeavyPush") == true then
		hudState.HeavyPush = true
	end
	if player:GetAttribute("Ability_HighJump") == true then
		hudState.HighJump = true
	end
	if player:GetAttribute("Ability_AirDash") == true then
		hudState.AirDash = true
	end
end

local function applySyncPayload(payload: any)
	if type(payload) ~= "table" then
		applyAttributesFallback()
		return
	end

	if type(payload.Ores) == "table" then
		hudState.Iron = tonumber(payload.Ores.Iron) or hudState.Iron
		hudState.Titanium = tonumber(payload.Ores.Titanium) or hudState.Titanium
		hudState.Obsidian = tonumber(payload.Ores.Obsidian) or hudState.Obsidian
	end

	if type(payload.Stats) == "table" then
		hudState.Upper = tonumber(payload.Stats.Upper) or hudState.Upper
		hudState.Lower = tonumber(payload.Stats.Lower) or hudState.Lower
		hudState.Cardio = tonumber(payload.Stats.Cardio) or hudState.Cardio
	end

	if type(payload.UnlockedAbilities) == "table" then
		hudState.HeavyPush = payload.UnlockedAbilities.HeavyPush == true
		hudState.HighJump = payload.UnlockedAbilities.HighJump == true
		hudState.AirDash = payload.UnlockedAbilities.AirDash == true
	end
end

syncEvent.OnClientEvent:Connect(function(payload: any)
	applySyncPayload(payload)
	refreshHud()
end)

feedbackEvent.OnClientEvent:Connect(function(kind: string, arg1: any, arg2: any, arg3: any)
	if kind == "RepComplete" then
		local statName = tostring(arg1)
		local statValue = tonumber(arg2)
		if statValue then
			if statName == "Upper" then
				hudState.Upper = statValue
			elseif statName == "Lower" then
				hudState.Lower = statValue
			elseif statName == "Cardio" then
				hudState.Cardio = statValue
			end
		end
		if type(arg3) == "string" then
			if arg3 == "HeavyPush" then
				hudState.HeavyPush = true
			elseif arg3 == "HighJump" then
				hudState.HighJump = true
			elseif arg3 == "AirDash" then
				hudState.AirDash = true
			end
			lastBanner = ("UNLOCKED ABILITY: %s! (%s = %d)"):format(arg3, statName, statValue or 0)
		else
			lastBanner = ("Rep complete! %s is now %d"):format(statName, statValue or 0)
		end
	elseif kind == "NotOwned" then
		lastBanner = ("Craft %s first before training!"):format(tostring(arg1))
	end
	refreshHud()
end)

local function tryCraft(equipName: string)
	local ok, msg = craftFunc:InvokeServer(equipName)
	lastBanner = tostring(msg)
	refreshHud()
	if ok then
		print("[Forge Your Obby]", msg)
	else
		warn("[Forge Your Obby]", msg)
	end
end

UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
	if gameProcessed then
		return
	end

	if input.KeyCode == Enum.KeyCode.One then
		tryCraft("AnvilDumbbells")
	elseif input.KeyCode == Enum.KeyCode.Two then
		trainEvent:FireServer("AnvilDumbbells")
	elseif input.KeyCode == Enum.KeyCode.Three then
		tryCraft("PistonSquatRack")
	elseif input.KeyCode == Enum.KeyCode.Four then
		trainEvent:FireServer("PistonSquatRack")
	elseif input.KeyCode == Enum.KeyCode.Five then
		tryCraft("TurbineTreadmill")
	elseif input.KeyCode == Enum.KeyCode.Six then
		trainEvent:FireServer("TurbineTreadmill")
	end
end)

-- Keep HUD warm if attributes replicate without a ProfileSynced race, or for late joiners
local watchedAttrs = {
	"Ore_Iron",
	"Ore_Titanium",
	"Ore_Obsidian",
	"Upper",
	"Lower",
	"Cardio",
	"Ability_HeavyPush",
	"Ability_HighJump",
	"Ability_AirDash",
}
for _, attrName in ipairs(watchedAttrs) do
	player:GetAttributeChangedSignal(attrName):Connect(function()
		applyAttributesFallback()
		refreshHud()
	end)
end

applyAttributesFallback()
task.defer(refreshHud)
