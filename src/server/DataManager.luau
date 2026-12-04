--!strict
local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Remotes = require(ReplicatedStorage.Shared.Remotes)

export type PlayerProfile = {
	SchemaVersion: number,
	Currency: { Trophies: number, Coins: number },
	Ores: { [string]: number },
	Stats: { Upper: number, Lower: number, Cardio: number, Core: number },
	UnlockedAbilities: { [string]: boolean },
	GymEquipment: { any },
	ObbySegments: { any },
	ProcessedReceipts: { [string]: boolean },
}

local DataManager = {}

local STORE_NAME = "ForgeYourObby_PlayerData_v1"
local SCHEMA_VERSION = 1
local SESSION_LOCK_TIMEOUT = 180
local AUTO_SAVE_INTERVAL = 90

local dataStore = DataStoreService:GetDataStore(STORE_NAME)
local profiles: { [number]: PlayerProfile } = {}
local sessionIds: { [number]: string } = {}
local isShuttingDown = false

local function createDefaultProfile(): PlayerProfile
	return {
		SchemaVersion = SCHEMA_VERSION,
		Currency = { Trophies = 0, Coins = 0 },
		Ores = { Iron = 0, Titanium = 0, Obsidian = 0 },
		Stats = { Upper = 5, Lower = 5, Cardio = 5, Core = 5 },
		UnlockedAbilities = {},
		GymEquipment = {},
		ObbySegments = {},
		ProcessedReceipts = {},
	}
end

local function reconcileProfile(raw: any): PlayerProfile
	local template = createDefaultProfile()
	if type(raw) ~= "table" then
		return template
	end

	if type(raw.Currency) == "table" then
		template.Currency.Trophies = tonumber(raw.Currency.Trophies) or 0
		template.Currency.Coins = tonumber(raw.Currency.Coins) or 0
	end

	if type(raw.Ores) == "table" then
		for oreName, defaultQty in pairs(template.Ores) do
			template.Ores[oreName] = tonumber(raw.Ores[oreName]) or defaultQty
		end
	end

	if type(raw.Stats) == "table" then
		template.Stats.Upper = tonumber(raw.Stats.Upper) or 5
		template.Stats.Lower = tonumber(raw.Stats.Lower) or 5
		template.Stats.Cardio = tonumber(raw.Stats.Cardio) or 5
		template.Stats.Core = tonumber(raw.Stats.Core) or 5
	end

	if type(raw.UnlockedAbilities) == "table" then
		for ability, unlocked in pairs(raw.UnlockedAbilities) do
			if unlocked == true then
				template.UnlockedAbilities[tostring(ability)] = true
			end
		end
	end

	if type(raw.GymEquipment) == "table" then
		template.GymEquipment = raw.GymEquipment
	end
	if type(raw.ObbySegments) == "table" then
		template.ObbySegments = raw.ObbySegments
	end
	if type(raw.ProcessedReceipts) == "table" then
		template.ProcessedReceipts = raw.ProcessedReceipts
	end

	return template
end

function DataManager.SyncAttributes(player: Player)
	local profile = profiles[player.UserId]
	if not profile then
		return
	end

	player:SetAttribute("Upper", profile.Stats.Upper)
	player:SetAttribute("Lower", profile.Stats.Lower)
	player:SetAttribute("Cardio", profile.Stats.Cardio)
	player:SetAttribute("Core", profile.Stats.Core)
	player:SetAttribute("Trophies", profile.Currency.Trophies)

	for oreName, qty in pairs(profile.Ores) do
		player:SetAttribute("Ore_" .. oreName, qty)
	end

	for abilityName, unlocked in pairs(profile.UnlockedAbilities) do
		player:SetAttribute("Ability_" .. abilityName, unlocked)
	end

	local syncEvent = Remotes.GetEvent("ProfileSynced")
	syncEvent:FireClient(player, {
		Ores = profile.Ores,
		Stats = profile.Stats,
		Currency = profile.Currency,
		UnlockedAbilities = profile.UnlockedAbilities,
	})
end

function DataManager.GetProfile(player: Player): PlayerProfile?
	return profiles[player.UserId]
end

local function loadPlayerProfile(player: Player)
	local userId = player.UserId
	local key = "Player_" .. tostring(userId)
	local mySessionId = game.JobId .. "_" .. tostring(os.time()) .. "_" .. tostring(math.random(1000, 9999))
	sessionIds[userId] = mySessionId

	local loadedProfile: PlayerProfile? = nil

	for attempt = 1, 5 do
		local ok, result = pcall(function()
			return dataStore:UpdateAsync(key, function(oldRecord: any)
				local now = os.time()
				if type(oldRecord) == "table" and type(oldRecord._Lock) == "table" then
					local lockAge = now - (tonumber(oldRecord._Lock.Timestamp) or 0)
					if oldRecord._Lock.SessionId ~= mySessionId and lockAge < SESSION_LOCK_TIMEOUT then
						return nil
					end
				end

				local cleanData = reconcileProfile(type(oldRecord) == "table" and oldRecord.Data or oldRecord)
				return {
					_Lock = {
						SessionId = mySessionId,
						Timestamp = now,
					},
					Data = cleanData,
				}
			end)
		end)

		if ok and type(result) == "table" and type(result.Data) == "table" then
			loadedProfile = result.Data
			break
		end

		task.wait(2 ^ (attempt - 1))
	end

	if not player:IsDescendantOf(Players) then
		return
	end

	if not loadedProfile then
		player:Kick("Unable to load your save data safely. Please rejoin in a moment.")
		return
	end

	profiles[userId] = loadedProfile
	DataManager.SyncAttributes(player)
end

function DataManager.SaveProfile(player: Player, releaseLock: boolean): boolean
	local userId = player.UserId
	local profile = profiles[userId]
	local mySessionId = sessionIds[userId]
	if not profile or not mySessionId then
		return false
	end

	local key = "Player_" .. tostring(userId)

	for attempt = 1, 4 do
		local lockAborted = false
		local ok, result = pcall(function()
			return dataStore:UpdateAsync(key, function(oldRecord: any)
				if type(oldRecord) == "table" and type(oldRecord._Lock) == "table" then
					if oldRecord._Lock.SessionId ~= mySessionId then
						lockAborted = true
						return nil
					end
				end

				return {
					_Lock = if releaseLock
						then nil
						else {
							SessionId = mySessionId,
							Timestamp = os.time(),
						},
					Data = profile,
				}
			end)
		end)

		if lockAborted then
			warn(("[DataManager] Save aborted for %s due to session lock mismatch"):format(player.Name))
			return false
		end

		if ok and type(result) == "table" and type(result.Data) == "table" then
			return true
		end

		task.wait(1.5 ^ attempt)
	end

	return false
end

local function init()
	Remotes.GetFolder()

	for _, player in ipairs(Players:GetPlayers()) do
		task.spawn(loadPlayerProfile, player)
	end

	Players.PlayerAdded:Connect(loadPlayerProfile)

	Players.PlayerRemoving:Connect(function(player)
		if not isShuttingDown then
			DataManager.SaveProfile(player, true)
		end
		profiles[player.UserId] = nil
		sessionIds[player.UserId] = nil
	end)

	task.spawn(function()
		while not isShuttingDown do
			task.wait(AUTO_SAVE_INTERVAL)
			for _, player in ipairs(Players:GetPlayers()) do
				task.spawn(DataManager.SaveProfile, player, false)
			end
		end
	end)

	game:BindToClose(function()
		isShuttingDown = true
		if RunService:IsStudio() then
			task.wait(1)
		end
		local pending = 0
		for _, player in ipairs(Players:GetPlayers()) do
			pending += 1
			task.spawn(function()
				DataManager.SaveProfile(player, true)
				pending -= 1
			end)
		end
		local deadline = os.clock() + 25
		while pending > 0 and os.clock() < deadline do
			task.wait(0.1)
		end
	end)
end

init()

return DataManager
