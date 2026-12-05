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
local releasedSessions: { [string]: boolean } = {}
local activeSaveCount: { [number]: number } = {}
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

local function clearLockForSession(userId: number, targetSessionId: string)
	local key = "Player_" .. tostring(userId)
	for attempt = 1, 3 do
		local ok = pcall(function()
			dataStore:UpdateAsync(key, function(oldRecord: any)
				if type(oldRecord) == "table" and type(oldRecord._Lock) == "table" then
					if oldRecord._Lock.SessionId == targetSessionId then
						return {
							_Lock = nil,
							Data = oldRecord.Data,
						}
					end
				end
				return nil
			end)
		end)
		if ok then
			return
		end
		task.wait(1)
	end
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

	for _, equipName in ipairs(profile.GymEquipment) do
		if type(equipName) == "string" then
			player:SetAttribute("Equip_" .. equipName, true)
		end
	end

	local syncEvent = Remotes.GetEvent("ProfileSynced")
	syncEvent:FireClient(player, {
		Ores = profile.Ores,
		Stats = profile.Stats,
		Currency = profile.Currency,
		UnlockedAbilities = profile.UnlockedAbilities,
		GymEquipment = profile.GymEquipment,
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
	releasedSessions[mySessionId] = nil

	local loadedProfile: PlayerProfile? = nil

	for attempt = 1, 5 do
		if not player:IsDescendantOf(Players) or sessionIds[userId] ~= mySessionId then
			return
		end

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

	-- If player left or session was superseded during load, release our lock immediately
	if not player:IsDescendantOf(Players) or sessionIds[userId] ~= mySessionId or releasedSessions[mySessionId] then
		if loadedProfile then
			task.spawn(clearLockForSession, userId, mySessionId)
		end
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

	if not releaseLock and releasedSessions[mySessionId] then
		return false
	end

	local key = "Player_" .. tostring(userId)
	activeSaveCount[userId] = (activeSaveCount[userId] or 0) + 1

	local saved = false
	for attempt = 1, 4 do
		if not releaseLock and (releasedSessions[mySessionId] or sessionIds[userId] ~= mySessionId) then
			break
		end

		local lockAborted = false
		local ok, result = pcall(function()
			return dataStore:UpdateAsync(key, function(oldRecord: any)
				if not releaseLock and (releasedSessions[mySessionId] or sessionIds[userId] ~= mySessionId) then
					lockAborted = true
					return nil
				end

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
			warn(("[DataManager] Save aborted for %s due to session lock state"):format(player.Name))
			break
		end

		if ok and type(result) == "table" and type(result.Data) == "table" then
			saved = true
			break
		end

		task.wait(1.5 ^ attempt)
	end

	activeSaveCount[userId] = math.max(0, (activeSaveCount[userId] or 1) - 1)
	return saved
end

local function handlePlayerLeave(player: Player)
	local userId = player.UserId
	local currentSession = sessionIds[userId]
	if currentSession then
		releasedSessions[currentSession] = true
	end

	-- During BindToClose, the shutdown flusher owns save/lock cleanup from a pre-wait snapshot.
	if not isShuttingDown then
		if profiles[userId] and currentSession then
			local saved = DataManager.SaveProfile(player, true)
			if not saved then
				clearLockForSession(userId, currentSession)
			end
		elseif currentSession then
			clearLockForSession(userId, currentSession)
		end
	end

	profiles[userId] = nil
	if sessionIds[userId] == currentSession then
		sessionIds[userId] = nil
	end
end

local function init()
	Remotes.GetFolder()

	for _, player in ipairs(Players:GetPlayers()) do
		task.spawn(loadPlayerProfile, player)
	end

	Players.PlayerAdded:Connect(loadPlayerProfile)
	Players.PlayerRemoving:Connect(handlePlayerLeave)

	task.spawn(function()
		while not isShuttingDown do
			task.wait(AUTO_SAVE_INTERVAL)
			for _, player in ipairs(Players:GetPlayers()) do
				local sid = sessionIds[player.UserId]
				if sid and not releasedSessions[sid] then
					task.spawn(DataManager.SaveProfile, player, false)
				end
			end
		end
	end)

	game:BindToClose(function()
		-- Snapshot before isShuttingDown / Studio yield so PlayerRemoving cannot wipe
		-- the only copy of profile/session state before we flush.
		local flushList: {
			{
				player: Player,
				userId: number,
				sessionId: string,
				profile: PlayerProfile?,
			}
		} = {}
		for _, player in ipairs(Players:GetPlayers()) do
			local userId = player.UserId
			local sid = sessionIds[userId]
			if sid then
				table.insert(flushList, {
					player = player,
					userId = userId,
					sessionId = sid,
					profile = profiles[userId],
				})
				releasedSessions[sid] = true
			end
		end

		isShuttingDown = true
		if RunService:IsStudio() then
			task.wait(1)
		end

		local pending = 0
		for _, entry in ipairs(flushList) do
			pending += 1
			task.spawn(function()
				if entry.profile then
					profiles[entry.userId] = entry.profile
					sessionIds[entry.userId] = entry.sessionId
					local saved = DataManager.SaveProfile(entry.player, true)
					if not saved then
						clearLockForSession(entry.userId, entry.sessionId)
					end
					profiles[entry.userId] = nil
					if sessionIds[entry.userId] == entry.sessionId then
						sessionIds[entry.userId] = nil
					end
				else
					clearLockForSession(entry.userId, entry.sessionId)
				end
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
