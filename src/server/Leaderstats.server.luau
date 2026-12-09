--!strict
local Players = game:GetService("Players")
local ServerScriptService = game:GetService("ServerScriptService")

local DataManager = require(ServerScriptService.Server.DataManager)

local function getMuscleScore(player: Player): number
	local upper = tonumber(player:GetAttribute("Upper")) or 5
	local lower = tonumber(player:GetAttribute("Lower")) or 5
	local cardio = tonumber(player:GetAttribute("Cardio")) or 5
	local core = tonumber(player:GetAttribute("Core")) or 5
	return upper + lower + cardio + core
end

local function setupLeaderstats(player: Player)
	local leaderstats = player:FindFirstChild("leaderstats") :: Folder?
	if not leaderstats then
		leaderstats = Instance.new("Folder")
		leaderstats.Name = "leaderstats"
		leaderstats.Parent = player
	end

	local trophiesVal = leaderstats:FindFirstChild("Trophies") :: IntValue?
	if not trophiesVal then
		trophiesVal = Instance.new("IntValue")
		trophiesVal.Name = "Trophies"
		trophiesVal.Parent = leaderstats
	end

	local muscleVal = leaderstats:FindFirstChild("Muscle") :: IntValue?
	if not muscleVal then
		muscleVal = Instance.new("IntValue")
		muscleVal.Name = "Muscle"
		muscleVal.Parent = leaderstats
	end

	local function refresh()
		local profile = DataManager.GetProfile(player)
		if profile then
			trophiesVal.Value = profile.Currency.Trophies
		else
			trophiesVal.Value = tonumber(player:GetAttribute("Trophies")) or 0
		end
		muscleVal.Value = getMuscleScore(player)
	end

	player:GetAttributeChangedSignal("Trophies"):Connect(refresh)
	player:GetAttributeChangedSignal("Upper"):Connect(refresh)
	player:GetAttributeChangedSignal("Lower"):Connect(refresh)
	player:GetAttributeChangedSignal("Cardio"):Connect(refresh)

	task.defer(refresh)
end

for _, player in ipairs(Players:GetPlayers()) do
	setupLeaderstats(player)
end
Players.PlayerAdded:Connect(setupLeaderstats)
