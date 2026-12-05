--!strict
local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)

local DataManager = {}
local profileStore = DataStoreService:GetDataStore("ForgeYourObby_PlayerData_v1")
local legacyV1Store = DataStoreService:GetDataStore("ForgeYourObby_V1")

local profilesByUserId: { [number]: any } = {}
local sessionTokensByUserId: { [number]: string } = {}
local releasingByUserId: { [number]: boolean } = {}
local busyByUserId: { [number]: boolean } = {}
local loadingByUserId: { [number]: boolean } = {}

local function createDefaultProfile()
	return {
		Ores = { Iron = 0, Titanium = 0, Obsidian = 0 },
		Stats = { Upper = 5, Lower = 5, Cardio = 5 },
		OwnedEquipment = {},
		GymEquipment = {},
		UnlockedAbilities = {},
		Currency = { Trophies = 0 },
		ObbySegments = {},
		BlueprintInventory = {},
		Upgrades = {
			PickaxeTier = 1,
			GymTier = 1,
			ObbyCapTier = 1,
		},
		OwnedTrails = { None = true },
		EquippedTrail = "None",
		Rebirths = 0,
		ObbyLikes = 0,
		LikedOwnerIds = {},
		BestTime = 0,
		BestRunner = "",
		LastLogoutUnix = 0,
		PendingOffline = { Trophies = 0, Iron = 0, Runs = 0 },
		MerchantPurchases = { Rotation = -1, Counts = {} },
		FoundEasterEggs = {},
	}
end

local function reconcileProfile(data: any)
	local defaults = createDefaultProfile()
	if type(data) ~= "table" then
		return defaults
	end

	data.Ores = if type(data.Ores) == "table" then data.Ores else defaults.Ores
	data.Ores.Iron = tonumber(data.Ores.Iron) or 0
	data.Ores.Titanium = tonumber(data.Ores.Titanium) or 0
	data.Ores.Obsidian = tonumber(data.Ores.Obsidian) or 0

	data.Stats = if type(data.Stats) == "table" then data.Stats else defaults.Stats
	data.Stats.Upper = tonumber(data.Stats.Upper) or 5
	data.Stats.Lower = tonumber(data.Stats.Lower) or 5
	data.Stats.Cardio = tonumber(data.Stats.Cardio) or 5

	data.OwnedEquipment = if type(data.OwnedEquipment) == "table" then data.OwnedEquipment else {}
	data.GymEquipment = if type(data.GymEquipment) == "table" then data.GymEquipment else {}

	for k, v in pairs(data.OwnedEquipment) do
		if type(k) == "string" and v == true then
			data.GymEquipment[k] = true
		elseif type(v) == "string" then
			data.OwnedEquipment[v] = true
			data.GymEquipment[v] = true
		end
	end
	for k, v in pairs(data.GymEquipment) do
		if type(k) == "string" and v == true then
			data.OwnedEquipment[k] = true
		elseif type(v) == "string" then
			data.OwnedEquipment[v] = true
			data.GymEquipment[v] = true
		end
	end

	data.UnlockedAbilities = if type(data.UnlockedAbilities) == "table" then data.UnlockedAbilities else {}

	data.Currency = if type(data.Currency) == "table" then data.Currency else defaults.Currency
	data.Currency.Trophies = tonumber(data.Currency.Trophies) or 0

	data.ObbySegments = if type(data.ObbySegments) == "table" then data.ObbySegments else {}
	data.BlueprintInventory = if type(data.BlueprintInventory) == "table" then data.BlueprintInventory else {}

	data.Upgrades = if type(data.Upgrades) == "table" then data.Upgrades else defaults.Upgrades
	data.Upgrades.PickaxeTier = math.clamp(tonumber(data.Upgrades.PickaxeTier) or 1, 1, GameConfig.Upgrades.PickaxeTier.MaxTier)
	data.Upgrades.GymTier = math.clamp(tonumber(data.Upgrades.GymTier) or 1, 1, GameConfig.Upgrades.GymTier.MaxTier)
	data.Upgrades.ObbyCapTier = math.clamp(tonumber(data.Upgrades.ObbyCapTier) or 1, 1, GameConfig.Upgrades.ObbyCapTier.MaxTier)

	data.OwnedTrails = if type(data.OwnedTrails) == "table" then data.OwnedTrails else { None = true }
	data.OwnedTrails.None = true
	data.EquippedTrail = if type(data.EquippedTrail) == "string" and data.OwnedTrails[data.EquippedTrail] then data.EquippedTrail else "None"

	data.Rebirths = math.max(0, math.floor(tonumber(data.Rebirths) or 0))
	data.ObbyLikes = math.max(0, math.floor(tonumber(data.ObbyLikes) or 0))
	data.LikedOwnerIds = if type(data.LikedOwnerIds) == "table" then data.LikedOwnerIds else {}
	data.BestTime = math.max(0, tonumber(data.BestTime) or 0)
	data.BestRunner = if type(data.BestRunner) == "string" then data.BestRunner else ""
	data.LastLogoutUnix = math.max(0, math.floor(tonumber(data.LastLogoutUnix) or 0))

	data.PendingOffline = if type(data.PendingOffline) == "table" then data.PendingOffline else defaults.PendingOffline
	data.PendingOffline.Trophies = math.max(0, math.floor(tonumber(data.PendingOffline.Trophies) or 0))
	data.PendingOffline.Iron = math.max(0, math.floor(tonumber(data.PendingOffline.Iron) or 0))
	data.PendingOffline.Runs = math.max(0, math.floor(tonumber(data.PendingOffline.Runs) or 0))

	data.MerchantPurchases = if type(data.MerchantPurchases) == "table" then data.MerchantPurchases else defaults.MerchantPurchases
	data.MerchantPurchases.Rotation = math.floor(tonumber(data.MerchantPurchases.Rotation) or -1)
	data.MerchantPurchases.Counts = if type(data.MerchantPurchases.Counts) == "table" then data.MerchantPurchases.Counts else {}

	data.FoundEasterEggs = if type(data.FoundEasterEggs) == "table" then data.FoundEasterEggs else {}
	local cleanedEggs: { [string]: boolean } = {}
	for eggId, claimed in pairs(data.FoundEasterEggs) do
		if type(eggId) == "string" and claimed == true then
			cleanedEggs[eggId] = true
		end
	end
	data.FoundEasterEggs = cleanedEggs

	data.LegacyV1Migrated = data.LegacyV1Migrated == true

	return data
end

local function updateWithRetry(store: DataStore, key: string, transformFn: (any) -> any): (boolean, any)
	local lastErr: any = nil
	for attempt = 1, 3 do
		local ok, res = pcall(function()
			return store:UpdateAsync(key, transformFn)
		end)
		if ok then
			return true, res
		end
		lastErr = res
		task.wait(0.25 * attempt)
	end
	return false, lastErr
end

local savePlayer: (Player, boolean) -> boolean

function DataManager.GetProfile(player: Player)
	return profilesByUserId[player.UserId]
end

function DataManager.GetPendingOffline(player: Player)
	local profile = profilesByUserId[player.UserId]
	if not profile or not profile.PendingOffline or profile.PendingOffline.Trophies <= 0 then
		return nil
	end
	return profile.PendingOffline
end

function DataManager.IsClaimingOffline(player: Player): boolean
	return busyByUserId[player.UserId] == true
end

function DataManager.IsProfileBusy(player: Player): boolean
	return busyByUserId[player.UserId] == true
end

function DataManager.SetProfileBusy(player: Player, isBusy: boolean)
	if isBusy then
		busyByUserId[player.UserId] = true
	else
		busyByUserId[player.UserId] = nil
	end
end

function DataManager.ClaimOfflineRewards(player: Player)
	local userId = player.UserId
	if busyByUserId[userId] then
		return nil
	end

	local profile = profilesByUserId[userId]
	if not profile or not profile.PendingOffline or profile.PendingOffline.Trophies <= 0 then
		return nil
	end

	busyByUserId[userId] = true

	local claimed = {
		Trophies = profile.PendingOffline.Trophies,
		Iron = profile.PendingOffline.Iron,
		Runs = profile.PendingOffline.Runs,
	}

	profile.PendingOffline.Trophies = 0
	profile.PendingOffline.Iron = 0
	profile.PendingOffline.Runs = 0
	profile.Currency.Trophies += claimed.Trophies
	profile.Ores.Iron += claimed.Iron

	local saved = savePlayer(player, false)
	if not saved then
		profile.PendingOffline.Trophies = claimed.Trophies
		profile.PendingOffline.Iron = claimed.Iron
		profile.PendingOffline.Runs = claimed.Runs
		profile.Currency.Trophies -= claimed.Trophies
		profile.Ores.Iron -= claimed.Iron
		busyByUserId[userId] = nil
		return nil
	end

	busyByUserId[userId] = nil
	DataManager.SyncAttributes(player)
	return claimed
end

function DataManager.SyncAttributes(player: Player)
	local profile = profilesByUserId[player.UserId]
	if not profile then
		return
	end

	local upper = profile.Stats.Upper or 5
	local lower = profile.Stats.Lower or 5
	local cardio = profile.Stats.Cardio or 5

	player:SetAttribute("Ore_Iron", profile.Ores.Iron or 0)
	player:SetAttribute("Ore_Titanium", profile.Ores.Titanium or 0)
	player:SetAttribute("Ore_Obsidian", profile.Ores.Obsidian or 0)

	player:SetAttribute("Stat_Upper", upper)
	player:SetAttribute("Stat_Lower", lower)
	player:SetAttribute("Stat_Cardio", cardio)
	player:SetAttribute("Upper", upper)
	player:SetAttribute("Lower", lower)
	player:SetAttribute("Cardio", cardio)
	player:SetAttribute("Muscle", upper + lower + cardio)

	local ownedMap: { [string]: boolean } = {}
	if type(profile.OwnedEquipment) == "table" then
		for k, v in pairs(profile.OwnedEquipment) do
			if type(k) == "string" and v == true then
				ownedMap[k] = true
			elseif type(v) == "string" then
				ownedMap[v] = true
			end
		end
	end
	if type(profile.GymEquipment) == "table" then
		for k, v in pairs(profile.GymEquipment) do
			if type(k) == "string" and v == true then
				ownedMap[k] = true
			elseif type(v) == "string" then
				ownedMap[v] = true
			end
		end
	end

	for equipId, _ in pairs(GameConfig.GymEquipment) do
		player:SetAttribute("Equip_" .. equipId, ownedMap[equipId] == true)
	end

	player:SetAttribute("Ability_HeavyPush", profile.UnlockedAbilities.HeavyPush == true)
	player:SetAttribute("Ability_HighJump", profile.UnlockedAbilities.HighJump == true)
	player:SetAttribute("Ability_AirDash", profile.UnlockedAbilities.AirDash == true)

	player:SetAttribute("Trophies", profile.Currency.Trophies or 0)
	player:SetAttribute("ObbyCount", #profile.ObbySegments)

	player:SetAttribute("Upgrade_PickaxeTier", profile.Upgrades.PickaxeTier)
	player:SetAttribute("Upgrade_GymTier", profile.Upgrades.GymTier)
	player:SetAttribute("Upgrade_ObbyCapTier", profile.Upgrades.ObbyCapTier)
	player:SetAttribute("MaxObbyPieces", GameConfig.GetMaxObbyPieces(profile.Upgrades.ObbyCapTier))

	for trailId, _ in pairs(GameConfig.Trails) do
		player:SetAttribute("TrailOwned_" .. trailId, profile.OwnedTrails[trailId] == true)
	end
	player:SetAttribute("EquippedTrail", profile.EquippedTrail)

	player:SetAttribute("Rebirths", profile.Rebirths)
	player:SetAttribute("ObbyLikes", profile.ObbyLikes)
	player:SetAttribute("ObbyBestTime", profile.BestTime)
	player:SetAttribute("ObbyBestRunner", profile.BestRunner)

	local pending = profile.PendingOffline
	player:SetAttribute("PendingOfflineTrophies", if pending then pending.Trophies else 0)
	player:SetAttribute("PendingOfflineIron", if pending then pending.Iron else 0)
	player:SetAttribute("PendingOfflineRuns", if pending then pending.Runs else 0)

	local foundEggs = if type(profile.FoundEasterEggs) == "table" then profile.FoundEasterEggs else {}
	local knownEggs = {
		"UnderBridgeTroll",
		"ArchitectsTrialSummit",
		"WaterfallCrystalShrine",
		"SkyIslandAnvil",
	}
	for _, eggId in ipairs(knownEggs) do
		player:SetAttribute("EggFound_" .. eggId, foundEggs[eggId] == true)
	end
end

local function loadPlayer(player: Player)
	local userId = player.UserId
	if loadingByUserId[userId] or profilesByUserId[userId] then
		return
	end
	loadingByUserId[userId] = true

	local key = "Player_" .. tostring(userId)
	local sessionToken = HttpService:GenerateGUID(false)
	releasingByUserId[userId] = nil

	-- Legacy import from ForgeYourObby_V1; prefer decision uses live UpdateAsync envelope flag
	local legacyData: any = nil
	pcall(function()
		local rawLegacy = legacyV1Store:GetAsync(key)
		if type(rawLegacy) == "table" then
			legacyData = if type(rawLegacy._Profile) == "table" then rawLegacy._Profile else rawLegacy
		end
	end)

	local lockRejected = false
	local loadedProfile: any = nil

	local ok = updateWithRetry(profileStore, key, function(old)
		if type(old) == "table" and old._SessionToken and old._ActiveSession and old._SessionToken ~= sessionToken then
			local age = os.time() - (tonumber(old._LastHeartbeat) or 0)
			if age < 120 then
				lockRejected = true
				return nil
			end
		end

		lockRejected = false
		local storeProfile = if type(old) == "table" and type(old._Profile) == "table" then old._Profile else old
		local alreadyMigratedInStore = type(storeProfile) == "table" and storeProfile.LegacyV1Migrated == true

		-- Only import from legacyV1Store when live store has no profile yet.
		-- Never let a stale V1 snapshot overwrite an existing PlayerData_v1 record.
		local chosenRaw = storeProfile
		if not alreadyMigratedInStore and legacyData ~= nil and storeProfile == nil then
			chosenRaw = legacyData
		end

		local base = reconcileProfile(chosenRaw)
		base.LegacyV1Migrated = true
		loadedProfile = base
		return {
			_Profile = base,
			_SessionToken = sessionToken,
			_ActiveSession = true,
			_LastHeartbeat = os.time(),
		}
	end)

	if lockRejected then
		loadingByUserId[userId] = nil
		if player.Parent then
			player:Kick("Your profile is still closing on another server. Please rejoin in a few seconds.")
		end
		return
	end

	if not ok or not loadedProfile then
		loadingByUserId[userId] = nil
		if player.Parent then
			player:Kick("Unable to load your profile safely. Please rejoin in a moment.")
		end
		return
	end

	sessionTokensByUserId[userId] = sessionToken
	profilesByUserId[userId] = loadedProfile
	loadingByUserId[userId] = nil

	if not player.Parent then
		savePlayer(player, true)
		return
	end

	-- Accumulate offline simulated visitor runs and persist atomically
	local prevLogoutUnix = loadedProfile.LastLogoutUnix
	local prevTrophies = loadedProfile.PendingOffline.Trophies
	local prevIron = loadedProfile.PendingOffline.Iron
	local prevRuns = loadedProfile.PendingOffline.Runs

	local accrued = false
	local nowUnix = os.time()
	if prevLogoutUnix > 0 and #loadedProfile.ObbySegments > 0 then
		local maxOfflineSec = GameConfig.Offline.MaxHours * 3600
		local elapsed = math.clamp(nowUnix - prevLogoutUnix, 0, maxOfflineSec)
		if elapsed >= 120 then
			local runs = math.max(1, math.floor(elapsed / GameConfig.Offline.SecondsPerSimulatedRun))
			local qualityFactor = 1 + (#loadedProfile.ObbySegments * 0.1) + (loadedProfile.ObbyLikes * 0.15)
			local rebirthMult = GameConfig.GetRebirthTrophyMultiplier(loadedProfile.Rebirths)
			local trophiesEarned = math.max(1, math.floor(runs * GameConfig.Offline.BaseTrophiesPerRun * qualityFactor * rebirthMult * 0.35 + 0.5))
			local ironEarned = math.max(1, math.floor(runs * 0.5))

			loadedProfile.PendingOffline.Trophies += trophiesEarned
			loadedProfile.PendingOffline.Iron += ironEarned
			loadedProfile.PendingOffline.Runs += runs
			loadedProfile.LastLogoutUnix = nowUnix
			accrued = true
		end
	end

	if accrued then
		busyByUserId[userId] = true
		local persisted = savePlayer(player, false)
		busyByUserId[userId] = nil
		if not persisted then
			-- Revert in-memory accrual if DataStore write failed so state stays consistent
			loadedProfile.PendingOffline.Trophies = prevTrophies
			loadedProfile.PendingOffline.Iron = prevIron
			loadedProfile.PendingOffline.Runs = prevRuns
			loadedProfile.LastLogoutUnix = prevLogoutUnix
		end
	end

	DataManager.SyncAttributes(player)
end

local function saveByUserId(userId: number, releaseLock: boolean): boolean
	local profile = profilesByUserId[userId]
	local token = sessionTokensByUserId[userId]
	if not profile or not token then
		return false
	end

	if releaseLock then
		-- Wait out transactional busy so gift/shop refunds can finish before session release
		local busyDeadline = os.clock() + 15.0
		while busyByUserId[userId] and os.clock() < busyDeadline do
			task.wait(0.1)
		end
		releasingByUserId[userId] = true
		profile.LastLogoutUnix = os.time()
	elseif releasingByUserId[userId] then
		return false
	end

	local key = "Player_" .. tostring(userId)
	local updateOk, savedValue = updateWithRetry(profileStore, key, function(old)
		if type(old) == "table" then
			if old._SessionToken and old._SessionToken ~= token and old._ActiveSession then
				return nil
			end
			-- Prevent a late autosave from reactivating a released session
			if not releaseLock and old._SessionToken == token and old._ActiveSession == false then
				return nil
			end
		end

		return {
			_Profile = profile,
			_SessionToken = token,
			_ActiveSession = not releaseLock,
			_LastHeartbeat = os.time(),
		}
	end)

	local savedOk = updateOk and savedValue ~= nil
	if releaseLock and savedOk then
		profilesByUserId[userId] = nil
		sessionTokensByUserId[userId] = nil
		releasingByUserId[userId] = nil
		busyByUserId[userId] = nil
	end

	return savedOk
end

savePlayer = function(player: Player, releaseLock: boolean): boolean
	local ok = saveByUserId(player.UserId, releaseLock)
	if releaseLock and not ok and not player.Parent then
		-- Kept in profilesByUserId/releasingByUserId so background retry & BindToClose flush it
		return false
	end
	return ok
end

function DataManager.SaveProfileNow(player: Player): boolean
	return savePlayer(player, false)
end

-- Periodic autosave (60s for active players) + retry flush (15s for departed players with pending lock release)
task.spawn(function()
	local elapsedSinceAutosave = 0
	while true do
		task.wait(15)
		elapsedSinceAutosave += 15

		for userId, _ in pairs(releasingByUserId) do
			if profilesByUserId[userId] then
				saveByUserId(userId, true)
			end
		end

		if elapsedSinceAutosave >= 60 then
			elapsedSinceAutosave = 0
			for _, player in ipairs(Players:GetPlayers()) do
				if profilesByUserId[player.UserId]
					and not releasingByUserId[player.UserId]
					and not DataManager.IsProfileBusy(player)
				then
					saveByUserId(player.UserId, false)
				end
			end
		end
	end
end)

Players.PlayerAdded:Connect(loadPlayer)
for _, player in ipairs(Players:GetPlayers()) do
	task.spawn(loadPlayer, player)
end

Players.PlayerRemoving:Connect(function(player)
	-- Let in-flight gift/shop/rebirth saves finish before releasing the session lock
	local waitDeadline = os.clock() + 15.0
	while busyByUserId[player.UserId] and os.clock() < waitDeadline do
		task.wait(0.1)
	end
	local ok = savePlayer(player, true)
	if not ok then
		savePlayer(player, true)
	end
end)

game:BindToClose(function()
	local remainingIds = {}
	for userId, _ in pairs(profilesByUserId) do
		table.insert(remainingIds, userId)
	end
	for _, userId in ipairs(remainingIds) do
		saveByUserId(userId, true)
	end
end)

return DataManager
