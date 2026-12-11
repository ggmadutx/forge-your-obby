--!strict
local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local AnalyticsTracker = require(script.Parent:WaitForChild("AnalyticsTracker"))

local DataManager = {}
local profileStore = DataStoreService:GetDataStore("ForgeYourObby_PlayerData_v1")
local legacyV1Store = DataStoreService:GetDataStore("ForgeYourObby_V1")

local profilesByUserId: { [number]: any } = {}
local sessionTokensByUserId: { [number]: string } = {}
local releasingByUserId: { [number]: boolean } = {}
local busyByUserId: { [number]: boolean } = {}
local loadingByUserId: { [number]: boolean } = {}

local function createEmptyMaterials(): { [string]: number }
	local materials: { [string]: number } = {}
	for matKey, _ in pairs(GameConfig.Materials) do
		materials[matKey] = 0
	end
	return materials
end

local function createDefaultProfile()
	return {
		-- Legacy quarry bag (kept mirrored for older readers); Materials is canonical
		Ores = { Iron = 0, Titanium = 0, Obsidian = 0 },
		Materials = createEmptyMaterials(),
		MutatedOres = { Molten = 0, Prismatic = 0, VoidTouched = 0 },
		Stats = { Upper = 5, Lower = 5, Cardio = 5, Core = 5 },
		StatProgress = { Upper = 0, Lower = 0, Cardio = 0, Core = 0 }, -- leftover gym XP toward next point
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
		-- Phase 10C: builder's own validated PB + bounty ledger
		VerifiedBestTime = nil,
		BountyTrophies = 0,
		BountyClaimedBy = {}, -- [runnerUserIdStr] = true until VerifiedBestTime resets
		LastBountyClaimAt = {}, -- [ownerUserIdStr] = unix on challenger (cooldown)
		LastLogoutUnix = 0,
		PendingOffline = { Trophies = 0, Iron = 0, Runs = 0, Mutations = 0 },
		MerchantPurchases = { Rotation = -1, Counts = {} },
		FoundEasterEggs = {},
		UnlockedMasteryPieces = {},
		UnlockedRelics = {},
		PrestigeCharges = 0,
		ForgeQueue = {},
		MaxForgeSlots = 2,
		PendingForgeSkips = 0,
		GuestCompletions = 0,
		VIPRoyaltyRemainder = 0,
		CourseVerified = false,
		ProcessedReceipts = {},
		ProcessedReceiptOrder = {},
		-- Phase 8 retention / FTUE
		FtueStep = 0,
		FirstJoinAt = 0,
		LaneFails = 0,
		LaneClears = 0,
		-- Sprint 03: real-guest competitive stats (revision-scoped + lifetime); NPC excluded
		CompetitiveMeta = nil,
		-- Sprint 04: architect rank + weekly objectives (no currency rewards)
		RetentionMeta = nil,
		StarterLaneSeeded = false,
		StarterPackClaimed = false,
		-- Paid chaos windows awaiting TriggerChaosBindable (survives ProcessReceipt grant)
		PendingPaidChaos = {},
		DoubleOreUntil = 0,
		LastFriendQuestDayUtc = 0,
		LastWeeklyGiftWeekUtc = -1,
		-- Retention: first offline accrual / first lane-grew claim celebration
		FirstOfflineGrowthSeen = false,
		FirstOfflineClaimSeen = false,
		-- Temporary warm-up rust (not a permanent stat cut)
		RustStacks = 0,
		RustRepsLeft = 0,
		-- Sprint 01: analytics milestones piggybacked on normal saves (no extra DataStore writes)
		AnalyticsMeta = nil,
	}
end

local function mirrorQuarryOres(profile: any)
	if type(profile.Ores) ~= "table" then
		profile.Ores = { Iron = 0, Titanium = 0, Obsidian = 0 }
	end
	if type(profile.Materials) ~= "table" then
		profile.Materials = createEmptyMaterials()
	end
	for _, oreKey in ipairs({ "Iron", "Titanium", "Obsidian" }) do
		local matQty = math.max(0, math.floor(tonumber(profile.Materials[oreKey]) or 0))
		profile.Materials[oreKey] = matQty
		profile.Ores[oreKey] = matQty
	end
end

local function tryGrantVoidMaulFromCharges(profile: any): string?
	local progress = if type(GameConfig.PrestigeProgress) == "table" then GameConfig.PrestigeProgress else nil
	local need = if progress then math.max(1, math.floor(tonumber(progress.VoidMaulChargesRequired) or 15)) else 15
	if type(profile.UnlockedRelics) ~= "table" then
		profile.UnlockedRelics = {}
	end
	if profile.UnlockedRelics.VoidMaul == true then
		return nil
	end
	if math.max(0, math.floor(tonumber(profile.PrestigeCharges) or 0)) < need then
		return nil
	end
	profile.UnlockedRelics.VoidMaul = true
	return "VoidMaul"
end

local function hydrateProfile(raw: any)
	local defaults = createDefaultProfile()
	local profile = if type(raw) == "table" then raw else defaults
	if type(raw) ~= "table" then
		return defaults
	end

	-- Materials inventory (migrate from legacy profile.Ores when needed)
	profile.Materials = if type(profile.Materials) == "table" then profile.Materials else {}
	local legacyOres = if type(profile.Ores) == "table" then profile.Ores else nil
	for matKey in pairs(GameConfig.Materials) do
		if type(profile.Materials[matKey]) ~= "number" then
			local legacyOre = if legacyOres then legacyOres[matKey] else nil
			profile.Materials[matKey] = if type(legacyOre) == "number" then math.max(0, math.floor(legacyOre)) else 0
		else
			profile.Materials[matKey] = math.max(0, math.floor(tonumber(profile.Materials[matKey]) or 0))
		end
	end
	mirrorQuarryOres(profile)

	profile.MutatedOres = if type(profile.MutatedOres) == "table" then profile.MutatedOres else {
		Molten = 0,
		Prismatic = 0,
		VoidTouched = 0,
	}
	for mutKey, _ in pairs(GameConfig.OreMutations) do
		profile.MutatedOres[mutKey] = math.max(0, math.floor(tonumber(profile.MutatedOres[mutKey]) or 0))
	end
	profile.MutatedOres.Molten = math.max(0, math.floor(tonumber(profile.MutatedOres.Molten) or 0))
	profile.MutatedOres.Prismatic = math.max(0, math.floor(tonumber(profile.MutatedOres.Prismatic) or 0))
	profile.MutatedOres.VoidTouched = math.max(0, math.floor(tonumber(profile.MutatedOres.VoidTouched) or 0))

	profile.Stats = if type(profile.Stats) == "table" then profile.Stats else defaults.Stats
	if type(profile.StatProgress) ~= "table" then
		profile.StatProgress = { Upper = 0, Lower = 0, Cardio = 0, Core = 0 }
	end
	profile.StatProgress.Upper = math.max(0, math.floor(tonumber(profile.StatProgress.Upper) or 0))
	profile.StatProgress.Lower = math.max(0, math.floor(tonumber(profile.StatProgress.Lower) or 0))
	profile.StatProgress.Cardio = math.max(0, math.floor(tonumber(profile.StatProgress.Cardio) or 0))
	profile.StatProgress.Core = math.max(0, math.floor(tonumber(profile.StatProgress.Core) or 0))

	profile.Stats.Upper = tonumber(profile.Stats.Upper) or 5
	profile.Stats.Lower = tonumber(profile.Stats.Lower) or 5
	profile.Stats.Cardio = tonumber(profile.Stats.Cardio) or 5
	profile.Stats.Core = tonumber(profile.Stats.Core) or 5

	profile.OwnedEquipment = if type(profile.OwnedEquipment) == "table" then profile.OwnedEquipment else {}
	profile.GymEquipment = if type(profile.GymEquipment) == "table" then profile.GymEquipment else {}

	for k, v in pairs(profile.OwnedEquipment) do
		if type(k) == "string" and v == true then
			profile.GymEquipment[k] = true
		elseif type(v) == "string" then
			profile.OwnedEquipment[v] = true
			profile.GymEquipment[v] = true
		end
	end
	for k, v in pairs(profile.GymEquipment) do
		if type(k) == "string" and v == true then
			profile.OwnedEquipment[k] = true
		elseif type(v) == "string" then
			profile.OwnedEquipment[v] = true
			profile.GymEquipment[v] = true
		end
	end

	profile.UnlockedAbilities = if type(profile.UnlockedAbilities) == "table" then profile.UnlockedAbilities else {}

	profile.Currency = if type(profile.Currency) == "table" then profile.Currency else defaults.Currency
	profile.Currency.Trophies = tonumber(profile.Currency.Trophies) or 0

	profile.ObbySegments = if type(profile.ObbySegments) == "table" then profile.ObbySegments else {}
	profile.BlueprintInventory = if type(profile.BlueprintInventory) == "table" then profile.BlueprintInventory else {}

	profile.Upgrades = if type(profile.Upgrades) == "table" then profile.Upgrades else defaults.Upgrades
	profile.Upgrades.PickaxeTier = math.clamp(tonumber(profile.Upgrades.PickaxeTier) or 1, 1, GameConfig.Upgrades.PickaxeTier.MaxTier)
	profile.Upgrades.GymTier = math.clamp(tonumber(profile.Upgrades.GymTier) or 1, 1, GameConfig.Upgrades.GymTier.MaxTier)
	profile.Upgrades.ObbyCapTier = math.clamp(tonumber(profile.Upgrades.ObbyCapTier) or 1, 1, GameConfig.Upgrades.ObbyCapTier.MaxTier)

	profile.OwnedTrails = if type(profile.OwnedTrails) == "table" then profile.OwnedTrails else { None = true }
	profile.OwnedTrails.None = true
	profile.EquippedTrail = if type(profile.EquippedTrail) == "string" and profile.OwnedTrails[profile.EquippedTrail] then profile.EquippedTrail else "None"

	profile.Rebirths = math.max(0, math.floor(tonumber(profile.Rebirths) or 0))
	profile.ObbyLikes = math.max(0, math.floor(tonumber(profile.ObbyLikes) or 0))
	profile.LikedOwnerIds = if type(profile.LikedOwnerIds) == "table" then profile.LikedOwnerIds else {}
	profile.BestTime = math.max(0, tonumber(profile.BestTime) or 0)
	profile.BestRunner = if type(profile.BestRunner) == "string" then profile.BestRunner else ""
	do
		local vbt = tonumber(profile.VerifiedBestTime)
		profile.VerifiedBestTime = if vbt and vbt > 0 then (math.floor(vbt * 100 + 0.5) / 100) else nil
	end
	profile.BountyTrophies = math.max(0, math.floor(tonumber(profile.BountyTrophies) or 0))
	profile.BountyClaimedBy = if type(profile.BountyClaimedBy) == "table" then profile.BountyClaimedBy else {}
	profile.LastBountyClaimAt = if type(profile.LastBountyClaimAt) == "table" then profile.LastBountyClaimAt else {}
	profile.LastLogoutUnix = math.max(0, math.floor(tonumber(profile.LastLogoutUnix) or 0))

	profile.PendingOffline = if type(profile.PendingOffline) == "table" then profile.PendingOffline else defaults.PendingOffline
	profile.PendingOffline.Trophies = math.max(0, math.floor(tonumber(profile.PendingOffline.Trophies) or 0))
	profile.PendingOffline.Iron = math.max(0, math.floor(tonumber(profile.PendingOffline.Iron) or 0))
	profile.PendingOffline.Runs = math.max(0, math.floor(tonumber(profile.PendingOffline.Runs) or 0))
	profile.PendingOffline.Mutations = math.max(0, math.floor(tonumber(profile.PendingOffline.Mutations) or 0))

	profile.MerchantPurchases = if type(profile.MerchantPurchases) == "table" then profile.MerchantPurchases else defaults.MerchantPurchases
	profile.MerchantPurchases.Rotation = math.floor(tonumber(profile.MerchantPurchases.Rotation) or -1)
	profile.MerchantPurchases.Counts = if type(profile.MerchantPurchases.Counts) == "table" then profile.MerchantPurchases.Counts else {}

	profile.FoundEasterEggs = if type(profile.FoundEasterEggs) == "table" then profile.FoundEasterEggs else {}
	local cleanedEggs: { [string]: boolean } = {}
	for eggId, claimed in pairs(profile.FoundEasterEggs) do
		if type(eggId) == "string" and claimed == true then
			cleanedEggs[eggId] = true
		end
	end
	profile.FoundEasterEggs = cleanedEggs

	profile.UnlockedMasteryPieces = if type(profile.UnlockedMasteryPieces) == "table" then profile.UnlockedMasteryPieces else {}
	local cleanedMastery: { [string]: boolean } = {}
	for pieceId, unlocked in pairs(profile.UnlockedMasteryPieces) do
		if type(pieceId) == "string" and unlocked == true and GameConfig.ObbyPieces[pieceId] then
			cleanedMastery[pieceId] = true
		end
	end
	local eggPieceUnlocks = GameConfig.MasteryUnlocks.EggPieceUnlocks
	if type(eggPieceUnlocks) == "table" then
		for eggId, pieceId in pairs(eggPieceUnlocks) do
			if cleanedEggs[eggId] == true and type(pieceId) == "string" then
				cleanedMastery[pieceId] = true
			end
		end
	end
	local eggRewardCatalog = if type(GameConfig.EasterEggs) == "table" then GameConfig.EasterEggs else nil
	if eggRewardCatalog then
		for eggId, claimed in pairs(cleanedEggs) do
			if claimed == true then
				local eggDef = eggRewardCatalog[eggId]
				if type(eggDef) == "table" and type(eggDef.UnlockPiece) == "string" then
					cleanedMastery[eggDef.UnlockPiece] = true
				end
			end
		end
	end
	profile.UnlockedMasteryPieces = cleanedMastery

	-- Prefer UnlockedRelics; migrate OwnedRelics if present
	profile.UnlockedRelics = if type(profile.UnlockedRelics) == "table" then profile.UnlockedRelics else {}
	if type(profile.OwnedRelics) == "table" then
		for relicId, owned in pairs(profile.OwnedRelics) do
			if type(relicId) == "string" and owned == true then
				profile.UnlockedRelics[relicId] = true
			end
		end
		profile.OwnedRelics = nil
	end
	local cleanedRelics: { [string]: boolean } = {}
	for relicId, owned in pairs(profile.UnlockedRelics) do
		if type(relicId) == "string" and owned == true then
			cleanedRelics[relicId] = true
		end
	end
	profile.UnlockedRelics = cleanedRelics
	-- Backfill prestige relics for eggs claimed before UnlockRelic was added
	local eggCatalog = if type(GameConfig.EasterEggs) == "table" then GameConfig.EasterEggs else nil
	if eggCatalog then
		for eggId, claimed in pairs(cleanedEggs) do
			if claimed == true then
				local eggDef = eggCatalog[eggId]
				if type(eggDef) == "table" and type(eggDef.UnlockRelic) == "string" then
					profile.UnlockedRelics[eggDef.UnlockRelic] = true
				end
			end
		end
	end
	profile.PrestigeCharges = math.max(0, math.floor(tonumber(profile.PrestigeCharges) or 0))
	-- Retroactively forge Void Maul if charges already meet threshold
	tryGrantVoidMaulFromCharges(profile)

	profile.ForgeQueue = if type(profile.ForgeQueue) == "table" then profile.ForgeQueue else {}
	local cleanedQueue = {}
	for _, job in ipairs(profile.ForgeQueue) do
		if type(job) == "table" and type(job.RecipeId) == "string" and GameConfig.ForgeRecipes[job.RecipeId] then
			local readyAt = tonumber(job.ReadyAt) or tonumber(job.CompletesAt)
			if readyAt then
				local recipe = GameConfig.ForgeRecipes[job.RecipeId]
				table.insert(cleanedQueue, {
					RecipeId = job.RecipeId,
					ReadyAt = math.floor(readyAt),
					Unbuyable = job.Unbuyable == true or recipe.Unbuyable == true,
				})
			end
		end
	end
	profile.ForgeQueue = cleanedQueue

	profile.MaxForgeSlots = math.max(1, math.floor(tonumber(profile.MaxForgeSlots) or 2))
	profile.PendingForgeSkips = math.max(0, math.floor(tonumber(profile.PendingForgeSkips) or 0))
	profile.GuestCompletions = math.max(0, math.floor(tonumber(profile.GuestCompletions) or 0))
	profile.VIPRoyaltyRemainder = math.clamp(tonumber(profile.VIPRoyaltyRemainder) or 0, 0, 0.999)
	profile.CourseVerified = profile.CourseVerified == true

	profile.FtueStep = math.max(0, math.floor(tonumber(profile.FtueStep) or 0))
	profile.FirstOfflineGrowthSeen = profile.FirstOfflineGrowthSeen == true
	profile.FirstOfflineClaimSeen = profile.FirstOfflineClaimSeen == true
	profile.RustStacks = math.max(0, math.floor(tonumber(profile.RustStacks) or 0))
	profile.RustRepsLeft = math.max(0, math.floor(tonumber(profile.RustRepsLeft) or 0))
	if profile.RustStacks <= 0 then
		profile.RustRepsLeft = 0
	end
	-- Veterans who already have mutated lane pieces already "saw" the fantasy
	if not profile.FirstOfflineGrowthSeen and type(profile.ObbySegments) == "table" then
		for _, seg in ipairs(profile.ObbySegments) do
			if type(seg) == "table" then
				local mut = if type(seg.Mutation) == "string" then seg.Mutation else "Standard"
				if mut ~= "Standard" then
					profile.FirstOfflineGrowthSeen = true
					profile.FirstOfflineClaimSeen = true
					break
				end
			end
		end
	end
	profile.LaneFails = math.max(0, math.floor(tonumber(profile.LaneFails) or 0))
	profile.LaneClears = math.max(0, math.floor(tonumber(profile.LaneClears) or 0))
	do
		local CourseCompetition = require(ReplicatedStorage.Shared.CourseCompetition)
		profile.CompetitiveMeta = CourseCompetition.HydrateMeta(profile.CompetitiveMeta)
	end
	do
		local ArchitectRecognition = require(ReplicatedStorage.Shared.ArchitectRecognition)
		profile.RetentionMeta = ArchitectRecognition.HydrateRetentionMeta(profile.RetentionMeta)
		local weekIndex = if type(GameConfig.GetUtcWeekIndex) == "function" then GameConfig.GetUtcWeekIndex() else math.floor(os.time() / (86400 * 7))
		ArchitectRecognition.EnsureWeeklyWeek(profile.RetentionMeta, weekIndex)
	end
	profile.StarterLaneSeeded = profile.StarterLaneSeeded == true
	profile.StarterPackClaimed = profile.StarterPackClaimed == true
	-- Sprint 01 analytics metadata (backward-compatible; EnsureMeta fills defaults)
	if type(profile.AnalyticsMeta) ~= "table" then
		profile.AnalyticsMeta = {}
	end
	AnalyticsTracker.EnsureMeta(profile)
	if type(profile.PendingPaidChaos) ~= "table" then
		profile.PendingPaidChaos = {}
	else
		local cleaned: { any } = {}
		for _, entry in ipairs(profile.PendingPaidChaos) do
			if type(entry) == "table" and type(entry.EventName) == "string" and entry.EventName ~= "" then
				table.insert(cleaned, {
					EventName = entry.EventName,
					TriggeredBy = if type(entry.TriggeredBy) == "string" then entry.TriggeredBy else "",
					DisplayName = if type(entry.DisplayName) == "string" then entry.DisplayName else "",
					PurchaseId = if type(entry.PurchaseId) == "string" then entry.PurchaseId else "",
					Attempts = math.max(0, math.floor(tonumber(entry.Attempts) or 0)),
					-- Fulfilled = chaos already fired; kept until prune save succeeds (anti double-fire)
					Fulfilled = entry.Fulfilled == true,
				})
			end
		end
		profile.PendingPaidChaos = cleaned
	end
	profile.DoubleOreUntil = math.max(0, math.floor(tonumber(profile.DoubleOreUntil) or 0))
	profile.LastFriendQuestDayUtc = math.max(0, math.floor(tonumber(profile.LastFriendQuestDayUtc) or 0))
	profile.LastWeeklyGiftWeekUtc = math.floor(tonumber(profile.LastWeeklyGiftWeekUtc) or -1)

	-- Pre-FTUE / legacy progress only (do not treat mid-FTUE FtueStep=1 as "veteran done")
	local hasLegacyProgress = (tonumber(profile.Currency and profile.Currency.Trophies) or 0) > 0
		or (type(profile.ObbySegments) == "table" and #profile.ObbySegments > 0)
		or (tonumber(profile.Rebirths) or 0) > 0

	-- Only the first hydrate of a brand-new save may seed starter Iron (prevents rejoin top-ups)
	local rawFirstJoinAt = tonumber(raw.FirstJoinAt)
	local isBrandNewJoin = rawFirstJoinAt == nil or rawFirstJoinAt <= 0

	if type(profile.FirstJoinAt) == "number" and profile.FirstJoinAt > 0 then
		profile.FirstJoinAt = math.floor(profile.FirstJoinAt)
	else
		-- Existing progress: stamp outside the 24h starter window so veterans aren't offered the pack
		profile.FirstJoinAt = if hasLegacyProgress then 1 else os.time()
		if hasLegacyProgress then
			profile.StarterPackClaimed = true
		end
	end

	-- Veterans who never saw FTUE (step still 0) skip the full 1–5 guide
	if hasLegacyProgress and profile.FtueStep == 0 then
		profile.FtueStep = 5
	end

	if type(profile.BlueprintInventory) ~= "table" then
		profile.BlueprintInventory = {}
	end
	if type(profile.Materials) ~= "table" then
		profile.Materials = createEmptyMaterials()
	end

	-- Brand-new FTUE only: seed Iron + StoneBlock blueprint once (never on later rejoins)
	if profile.FtueStep == 0 and not hasLegacyProgress and isBrandNewJoin then
		local ironQty = math.max(0, math.floor(tonumber(profile.Materials.Iron) or 0))
		if ironQty < 4 then
			profile.Materials.Iron = 4
			mirrorQuarryOres(profile)
		end
		local stoneStock = math.max(0, math.floor(tonumber(profile.BlueprintInventory.StoneBlock) or 0))
		local aliasStock = math.max(0, math.floor(tonumber(profile.BlueprintInventory.Stone) or 0))
		profile.BlueprintInventory.StoneBlock = math.max(stoneStock, aliasStock, 1)
		profile.BlueprintInventory.Stone = nil
	end

	profile.ProcessedReceipts = if type(profile.ProcessedReceipts) == "table" then profile.ProcessedReceipts else {}
	local cleanedReceipts: { [string]: boolean } = {}
	for purchaseId, processed in pairs(profile.ProcessedReceipts) do
		if type(purchaseId) == "string" and processed == true then
			cleanedReceipts[purchaseId] = true
		end
	end

	profile.ProcessedReceiptOrder = if type(profile.ProcessedReceiptOrder) == "table" then profile.ProcessedReceiptOrder else {}
	local cleanedOrder = {}
	local seenReceipt: { [string]: boolean } = {}
	for _, purchaseId in ipairs(profile.ProcessedReceiptOrder) do
		if type(purchaseId) == "string" and cleanedReceipts[purchaseId] == true and not seenReceipt[purchaseId] then
			seenReceipt[purchaseId] = true
			table.insert(cleanedOrder, purchaseId)
		end
	end
	for purchaseId in pairs(cleanedReceipts) do
		if not seenReceipt[purchaseId] then
			table.insert(cleanedOrder, purchaseId)
		end
	end
	while #cleanedOrder > 200 do
		table.remove(cleanedOrder, 1)
	end
	profile.ProcessedReceiptOrder = cleanedOrder
	-- Keep full ProcessedReceipts map for idempotency (do not prune grants)
	profile.ProcessedReceipts = cleanedReceipts

	for pieceId, needed in pairs(GameConfig.MasteryUnlocks.GuestCompletionPieces) do
		if profile.GuestCompletions >= needed then
			profile.UnlockedMasteryPieces[pieceId] = true
		end
	end

	profile.LegacyV1Migrated = profile.LegacyV1Migrated == true

	return profile
end

local function reconcileProfile(data: any)
	return hydrateProfile(data)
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

function DataManager.CalculateCreatorRoyalty(player: Player, profile: any): (number, number)
	local previousRemainder = math.clamp(tonumber(profile.VIPRoyaltyRemainder) or 0, 0, 0.999)
	if player:GetAttribute("Gamepass_VIPArchitect") ~= true then
		return 1, previousRemainder
	end

	local multiplier = tonumber(GameConfig.Monetization.VIPArchitectRoyaltyMultiplier) or 1.25
	local totalRoyalty = previousRemainder + (multiplier - 1)
	profile.VIPRoyaltyRemainder = totalRoyalty % 1
	return 1 + math.floor(totalRoyalty), previousRemainder
end

function DataManager.GetMaterial(profile: any, matKey: string): number
	if type(profile) ~= "table" then
		return 0
	end
	if type(profile.Materials) == "table" then
		return math.max(0, math.floor(tonumber(profile.Materials[matKey]) or 0))
	end
	if type(profile.Ores) == "table" then
		return math.max(0, math.floor(tonumber(profile.Ores[matKey]) or 0))
	end
	return 0
end

function DataManager.SetMaterial(profile: any, matKey: string, amount: number)
	if type(profile) ~= "table" or type(matKey) ~= "string" then
		return
	end
	if type(profile.Materials) ~= "table" then
		profile.Materials = createEmptyMaterials()
	end
	local qty = math.max(0, math.floor(tonumber(amount) or 0))
	profile.Materials[matKey] = qty
	if matKey == "Iron" or matKey == "Titanium" or matKey == "Obsidian" then
		if type(profile.Ores) ~= "table" then
			profile.Ores = { Iron = 0, Titanium = 0, Obsidian = 0 }
		end
		profile.Ores[matKey] = qty
	end
end

function DataManager.AddMaterial(profile: any, matKey: string, delta: number)
	local nextQty = DataManager.GetMaterial(profile, matKey) + (tonumber(delta) or 0)
	DataManager.SetMaterial(profile, matKey, nextQty)
	return DataManager.GetMaterial(profile, matKey)
end

function DataManager.SnapshotMaterials(profile: any, costTable: { [string]: number }): { [string]: number }
	local snap: { [string]: number } = {}
	for matKey, _ in pairs(costTable) do
		snap[matKey] = DataManager.GetMaterial(profile, matKey)
	end
	return snap
end

function DataManager.RestoreMaterials(profile: any, snapshot: { [string]: number })
	for matKey, qty in pairs(snapshot) do
		DataManager.SetMaterial(profile, matKey, qty)
	end
end

local function getRustConfig(): any
	return if type(GameConfig.Rust) == "table" then GameConfig.Rust else nil
end

function DataManager.GetRustStacks(player: Player): number
	local profile = profilesByUserId[player.UserId]
	if not profile then
		return 0
	end
	return math.max(0, math.floor(tonumber(profile.RustStacks) or 0))
end

function DataManager.GetMineDamageMultiplier(player: Player): number
	local rust = getRustConfig()
	if not rust or rust.Enabled == false then
		return 1
	end
	local stacks = DataManager.GetRustStacks(player)
	if stacks <= 0 then
		return 1
	end
	local penalty = math.clamp(tonumber(rust.MineDamagePenaltyPerStack) or 0.08, 0, 0.2)
	return math.clamp(1 - stacks * penalty, 0.5, 1)
end

function DataManager.GetTrainGainMultiplier(player: Player): number
	local rust = getRustConfig()
	if not rust or rust.Enabled == false then
		return 1
	end
	local stacks = DataManager.GetRustStacks(player)
	if stacks <= 0 then
		return 1
	end
	local penalty = math.clamp(tonumber(rust.TrainGainPenaltyPerStack) or 0.12, 0, 0.25)
	return math.clamp(1 - stacks * penalty, 0.5, 1)
end

function DataManager.ClearRust(player: Player): boolean
	local profile = profilesByUserId[player.UserId]
	if not profile then
		return false
	end
	local had = (tonumber(profile.RustStacks) or 0) > 0
	profile.RustStacks = 0
	profile.RustRepsLeft = 0
	if had then
		player:SetAttribute("RustStacks", 0)
		player:SetAttribute("RustRepsLeft", 0)
	end
	return had
end

-- Returns true when rust just finished clearing on this rep
function DataManager.TickRustGymRep(player: Player): boolean
	local profile = profilesByUserId[player.UserId]
	if not profile then
		return false
	end
	local stacks = math.max(0, math.floor(tonumber(profile.RustStacks) or 0))
	if stacks <= 0 then
		return false
	end
	local left = math.max(0, math.floor(tonumber(profile.RustRepsLeft) or 0))
	left = math.max(0, left - 1)
	profile.RustRepsLeft = left
	if left <= 0 then
		profile.RustStacks = 0
		player:SetAttribute("RustStacks", 0)
		player:SetAttribute("RustRepsLeft", 0)
		return true
	end
	player:SetAttribute("RustStacks", stacks)
	player:SetAttribute("RustRepsLeft", left)
	return false
end

function DataManager.ApplyRustFromOffline(profile: any, elapsedSeconds: number): number
	local rust = getRustConfig()
	if not rust or rust.Enabled == false then
		return 0
	end
	local elapsed = math.max(0, math.floor(tonumber(elapsedSeconds) or 0))
	local minAway = math.max(60, math.floor(tonumber(rust.MinOfflineSeconds) or 1800))
	if elapsed < minAway then
		return 0
	end
	local minFtue = math.max(0, math.floor(tonumber(rust.MinFtueStep) or 5))
	local ftue = math.max(0, math.floor(tonumber(profile.FtueStep) or 0))
	if ftue < minFtue then
		return 0
	end
	local perStack = math.max(60, math.floor(tonumber(rust.SecondsPerStack) or 3600))
	local maxStacks = math.max(1, math.floor(tonumber(rust.MaxStacks) or 3))
	local stacks = math.clamp(math.max(1, math.floor(elapsed / perStack)), 1, maxStacks)
	local reps = math.max(1, math.floor(tonumber(rust.GymRepsToClear) or 3))
	profile.RustStacks = stacks
	profile.RustRepsLeft = reps
	return stacks
end

local function profileOwnsGymEquip(profile: any, equipName: string): boolean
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

-- Catch-up FTUE when soft-launch / seeded ores let players craft before mining banner beats.
function DataManager.ReconcileFtueFromProgress(player: Player)
	local profile = profilesByUserId[player.UserId]
	if not profile then
		return
	end
	local step = math.max(0, math.floor(tonumber(profile.FtueStep) or 0))
	local bumped = step

	local ownsCraftedGear = false
	for equipId, _ in pairs(GameConfig.GymEquipment) do
		if type(equipId) == "string" and profileOwnsGymEquip(profile, equipId) then
			ownsCraftedGear = true
			break
		end
	end
	-- Craft beat is step 4 (banner shows 5/5 train). Don't leave players stuck on 4/5 after forge.
	if ownsCraftedGear and bumped < 4 then
		bumped = 4
	end

	local abilities = if type(profile.UnlockedAbilities) == "table" then profile.UnlockedAbilities else nil
	if abilities and abilities.HeavyPush == true and bumped < 5 then
		bumped = 5
	end

	if bumped ~= step then
		profile.FtueStep = bumped
		player:SetAttribute("FtueStep", bumped)
	end
end

function DataManager.AdvanceFtueStep(player: Player, targetStep: number)
	local step = math.floor(tonumber(targetStep) or 0)
	if step ~= step or step == math.huge or step < 0 then
		return
	end
	local profile = profilesByUserId[player.UserId]
	if not profile then
		return
	end
	local current = math.max(0, math.floor(tonumber(profile.FtueStep) or 0))
	-- Strict +1 for early FTUE (blocks mining 0→3). Catch-up from step 2+ so soft-launch
	-- craft after lane clear (before mine) can still reach the ability beat.
	local canAdvance = step == current + 1 or (step > current and current >= 2 and step <= 5)
	if canAdvance then
		profile.FtueStep = step
		player:SetAttribute("FtueStep", step)
	end
	DataManager.ReconcileFtueFromProgress(player)
end

function DataManager.RecordLaneOutcome(ownerUserId: number, didClear: boolean)
	local uid = math.floor(tonumber(ownerUserId) or 0)
	if uid <= 0 then
		return
	end
	local profile = profilesByUserId[uid]
	if not profile then
		return
	end
	local plr = Players:GetPlayerByUserId(uid)
	if not plr then
		return
	end
	if didClear then
		profile.LaneClears = math.max(0, math.floor(tonumber(profile.LaneClears) or 0)) + 1
		plr:SetAttribute("LaneClears", profile.LaneClears)
	else
		profile.LaneFails = math.max(0, math.floor(tonumber(profile.LaneFails) or 0)) + 1
		plr:SetAttribute("LaneFails", profile.LaneFails)
	end
end

local function syncCompetitiveAttributes(player: Player, profile: any)
	local CourseCompetition = require(ReplicatedStorage.Shared.CourseCompetition)
	local meta = CourseCompetition.HydrateMeta(profile.CompetitiveMeta)
	profile.CompetitiveMeta = meta
	player:SetAttribute("CompDiff", meta.DifficultyClass)
	player:SetAttribute("CompDiffSource", meta.DifficultySource)
	player:SetAttribute("CompRevAttempts", meta.RevAttempts)
	player:SetAttribute("CompRevClears", meta.RevClears)
	player:SetAttribute("CompRevWipes", meta.RevWipes)
	player:SetAttribute("CompRevAbandons", meta.RevAbandons)
	player:SetAttribute("CompLifeAttempts", meta.LifetimeAttempts)
	player:SetAttribute("CompLifeClears", meta.LifetimeClears)
	player:SetAttribute("CompLifeWipes", meta.LifetimeWipes)
	local fastest = meta.FastestGuestClear
	player:SetAttribute("CompFastestGuest", if fastest then fastest else 0)
	local insight = CourseCompetition.BuildInsight(meta)
	player:SetAttribute("CompInsight", if insight then string.sub(insight, 1, 120) else "")
end

function DataManager.SyncCompetitiveAttributes(player: Player)
	local profile = profilesByUserId[player.UserId]
	if profile then
		syncCompetitiveAttributes(player, profile)
	end
end

-- kind: "attempt" | "cleared" | "wiped" | "abandoned"
function DataManager.RecordGuestCompetitive(ownerPlayer: Player, kind: string, runnerName: string?, clearTime: number?): boolean
	local profile = profilesByUserId[ownerPlayer.UserId]
	if not profile then
		return false
	end
	local CourseCompetition = require(ReplicatedStorage.Shared.CourseCompetition)
	local meta = CourseCompetition.HydrateMeta(profile.CompetitiveMeta)
	profile.CompetitiveMeta = meta
	local name = if type(runnerName) == "string" and runnerName ~= "" then runnerName else "Guest"
	if kind == "attempt" then
		meta.RevAttempts += 1
		meta.LifetimeAttempts += 1
		CourseCompetition.PushRecent(meta, "Attempt", name, nil)
	elseif kind == "cleared" then
		meta.RevClears += 1
		meta.LifetimeClears += 1
		local t = tonumber(clearTime)
		if t and t > 0 then
			if not meta.FastestGuestClear or t < meta.FastestGuestClear then
				meta.FastestGuestClear = t
			end
			CourseCompetition.PushRecent(meta, "Clear", name, string.format("%.2fs", t))
		else
			CourseCompetition.PushRecent(meta, "Clear", name, nil)
		end
	elseif kind == "wiped" then
		meta.RevWipes += 1
		meta.LifetimeWipes += 1
		CourseCompetition.PushRecent(meta, "Wipe", name, nil)
	elseif kind == "abandoned" then
		meta.RevAbandons += 1
		meta.LifetimeAbandons += 1
		CourseCompetition.PushRecent(meta, "Abandon", name, nil)
	else
		return false
	end
	local class, source = CourseCompetition.Classify(profile.ObbySegments, {
		GuestAttempts = meta.RevAttempts,
		GuestClears = meta.RevClears,
		GuestWipes = meta.RevWipes,
		GuestAbandons = meta.RevAbandons,
	})
	meta.DifficultyClass = class
	meta.DifficultySource = source
	syncCompetitiveAttributes(ownerPlayer, profile)
	DataManager.EvaluateArchitectRecognition(ownerPlayer)
	return true
end

function DataManager.RefreshCourseDifficulty(player: Player)
	local profile = profilesByUserId[player.UserId]
	if not profile then
		return
	end
	local CourseCompetition = require(ReplicatedStorage.Shared.CourseCompetition)
	local meta = CourseCompetition.HydrateMeta(profile.CompetitiveMeta)
	profile.CompetitiveMeta = meta
	local class, source = CourseCompetition.Classify(profile.ObbySegments, {
		GuestAttempts = meta.RevAttempts,
		GuestClears = meta.RevClears,
		GuestWipes = meta.RevWipes,
		GuestAbandons = meta.RevAbandons,
	})
	meta.DifficultyClass = class
	meta.DifficultySource = source
	syncCompetitiveAttributes(player, profile)
end

function DataManager.OnCourseRevisionBumped(player: Player, newRev: number)
	local profile = profilesByUserId[player.UserId]
	if not profile then
		return
	end
	local CourseCompetition = require(ReplicatedStorage.Shared.CourseCompetition)
	local meta = CourseCompetition.HydrateMeta(profile.CompetitiveMeta)
	profile.CompetitiveMeta = meta
	CourseCompetition.ResetRevisionStats(meta, newRev, profile.ObbySegments)
	syncCompetitiveAttributes(player, profile)
	-- Lifetime recognition is NOT reset on revision (rank never decreases)
	DataManager.EvaluateArchitectRecognition(player)
end

local function syncRetentionAttributes(player: Player, profile: any)
	local ArchitectRecognition = require(ReplicatedStorage.Shared.ArchitectRecognition)
	local retention = ArchitectRecognition.HydrateRetentionMeta(profile.RetentionMeta)
	profile.RetentionMeta = retention
	local weekIndex = if type(GameConfig.GetUtcWeekIndex) == "function" then GameConfig.GetUtcWeekIndex() else math.floor(os.time() / (86400 * 7))
	ArchitectRecognition.EnsureWeeklyWeek(retention, weekIndex)
	local rank = tostring(retention.ArchitectRank or "Apprentice")
	player:SetAttribute("ArchitectRank", rank)
	player:SetAttribute("ArchitectTitle", ArchitectRecognition.RankLabel(rank))
	local done, total = ArchitectRecognition.WeeklyProgress(retention)
	player:SetAttribute("WeeklyObjDone", done)
	player:SetAttribute("WeeklyObjTotal", total)
	player:SetAttribute("WeeklyObjLine", string.sub(ArchitectRecognition.WeeklySummaryLine(retention), 1, 140))
	player:SetAttribute("RustFeatureEnabled", (type(GameConfig.Rust) == "table" and GameConfig.Rust.Enabled == true))
end

function DataManager.EvaluateArchitectRecognition(player: Player): (boolean, string?)
	local profile = profilesByUserId[player.UserId]
	if not profile then
		return false, nil
	end
	local ArchitectRecognition = require(ReplicatedStorage.Shared.ArchitectRecognition)
	local CourseCompetition = require(ReplicatedStorage.Shared.CourseCompetition)
	local retention = ArchitectRecognition.HydrateRetentionMeta(profile.RetentionMeta)
	profile.RetentionMeta = retention
	local comp = CourseCompetition.HydrateMeta(profile.CompetitiveMeta)
	profile.CompetitiveMeta = comp
	local moments = if type(GameConfig.FirstMoments) == "table" then GameConfig.FirstMoments else nil
	local starterN = math.max(1, math.floor(tonumber(moments and moments.StarterLaneStoneCount) or 3))
	local segments = if type(profile.ObbySegments) == "table" then profile.ObbySegments else {}
	-- Sprint 05A integrity: template-applied segments are NOT manual construction.
	-- AnalyticsMeta.V2.ManualPlace is set only by PlaceObbyPiece (authoritative).
	local analytics = AnalyticsTracker.EnsureMeta(profile)
	local trueManual = analytics ~= nil and type(analytics.V2) == "table" and analytics.V2.ManualPlace == true
	local lengthSuggestsManual = ArchitectRecognition.SegmentsHaveManual(segments, starterN)
	local hasManual = trueManual and lengthSuggestsManual
	local evidence = {
		FtueStep = math.max(0, math.floor(tonumber(profile.FtueStep) or 0)),
		HasManualPiece = hasManual,
		CourseVerified = profile.CourseVerified == true,
		HasHeavyPushGate = hasManual and ArchitectRecognition.SegmentsHaveHeavyPushGate(segments),
		UniquePieceTypes = if hasManual then ArchitectRecognition.CountUniquePieceTypes(segments) else 0,
		CompLifeAttempts = comp.LifetimeAttempts,
		CompLifeClears = comp.LifetimeClears,
		CompLifeWipes = comp.LifetimeWipes,
		GuestCompletions = math.max(0, math.floor(tonumber(profile.GuestCompletions) or 0)),
		HasVerifiedBestTime = tonumber(profile.VerifiedBestTime) ~= nil and (tonumber(profile.VerifiedBestTime) or 0) > 0,
		Rebirths = math.max(0, math.floor(tonumber(profile.Rebirths) or 0)),
	}
	local computed = ArchitectRecognition.EvaluateRank(evidence)
	local prev = tostring(retention.ArchitectRank or "Apprentice")
	local nextRank = ArchitectRecognition.MaxRank(prev, computed)
	local upgraded = ArchitectRecognition.RankIndex(nextRank) > ArchitectRecognition.RankIndex(prev)
	retention.ArchitectRank = nextRank
	syncRetentionAttributes(player, profile)
	if upgraded then
		return true, nextRank
	end
	return false, nextRank
end

-- Weekly objective marks (idempotent; week boundary via EnsureWeeklyWeek)
function DataManager.MarkWeeklyObjective(player: Player, key: string, pieceType: string?): boolean
	local profile = profilesByUserId[player.UserId]
	if not profile then
		return false
	end
	local weeklyCfg = if type(GameConfig.WeeklyArchitectObjectives) == "table" then GameConfig.WeeklyArchitectObjectives else nil
	if weeklyCfg and weeklyCfg.Enabled == false then
		return false
	end
	local ArchitectRecognition = require(ReplicatedStorage.Shared.ArchitectRecognition)
	local retention = ArchitectRecognition.HydrateRetentionMeta(profile.RetentionMeta)
	profile.RetentionMeta = retention
	local weekIndex = if type(GameConfig.GetUtcWeekIndex) == "function" then GameConfig.GetUtcWeekIndex() else math.floor(os.time() / (86400 * 7))
	ArchitectRecognition.EnsureWeeklyWeek(retention, weekIndex)
	local w = retention.Weekly
	local changed = false
	if key == "PlaceVerify" and not w.PlaceVerify and profile.CourseVerified == true then
		w.PlaceVerify = true
		changed = true
	elseif key == "GuestClearOther" and not w.GuestClearOther then
		w.GuestClearOther = true
		changed = true
	elseif key == "EditAfterGuest" and not w.EditAfterGuest then
		w.EditAfterGuest = true
		changed = true
	elseif key == "PersonalBest" and not w.PersonalBest then
		w.PersonalBest = true
		changed = true
	elseif key == "ShowcaseOrMastery" and not w.ShowcaseOrMastery then
		w.ShowcaseOrMastery = true
		changed = true
	elseif key == "Variety" and type(pieceType) == "string" and pieceType ~= "" then
		if type(w.VarietyTypes) ~= "table" then
			w.VarietyTypes = {}
		end
		local resolved = if type(GameConfig.ResolveObstacleId) == "function"
			then (GameConfig.ResolveObstacleId(pieceType) or pieceType)
			else pieceType
		if w.VarietyTypes[resolved] ~= true then
			local n = 0
			for _, v in pairs(w.VarietyTypes) do
				if v == true then
					n += 1
				end
			end
			if n < 12 then
				w.VarietyTypes[resolved] = true
				changed = true
			end
		end
	end
	if changed then
		syncRetentionAttributes(player, profile)
		-- Bounded custom: objective key ordinal only (no free-form strings / user ids)
		local keyOrdinal = if key == "PlaceVerify" then 1
			elseif key == "GuestClearOther" then 2
			elseif key == "EditAfterGuest" then 3
			elseif key == "PersonalBest" then 4
			elseif key == "Variety" then 5
			elseif key == "ShowcaseOrMastery" then 6
			else 0
		local done, total = ArchitectRecognition.WeeklyProgress(retention)
		AnalyticsTracker.LogCustom(player, "WeeklyObjProgress", keyOrdinal, "weekly_obj_" .. tostring(weekIndex) .. "_" .. key)
		if done >= total and total > 0 then
			AnalyticsTracker.LogCustom(player, "WeeklyObjComplete", weekIndex, "weekly_complete_" .. tostring(weekIndex))
		end
	end
	return changed
end

function DataManager.AddPrestigeCharges(player: Player, amount: number, reason: string?): (boolean, string?, string?)
	local add = math.max(0, math.floor(tonumber(amount) or 0))
	if add <= 0 then
		return false, nil, nil
	end
	local profile = profilesByUserId[player.UserId]
	if not profile then
		return false, nil, nil
	end
	if DataManager.IsProfileBusy(player) then
		return false, nil, nil
	end
	DataManager.SetProfileBusy(player, true)
	local prevCharges = math.max(0, math.floor(tonumber(profile.PrestigeCharges) or 0))
	local prevRelics = table.clone(if type(profile.UnlockedRelics) == "table" then profile.UnlockedRelics else {})
	profile.PrestigeCharges = prevCharges + add
	local grantedRelic = tryGrantVoidMaulFromCharges(profile)
	local saved = DataManager.SaveProfileNow(player)
	if not saved then
		profile.PrestigeCharges = prevCharges
		profile.UnlockedRelics = prevRelics
		DataManager.SetProfileBusy(player, false)
		DataManager.SyncAttributes(player)
		return false, nil, nil
	end
	DataManager.SetProfileBusy(player, false)
	DataManager.SyncAttributes(player)
	local msg = ("+%d Prestige Charge%s"):format(add, if add == 1 then "" else "s")
	if type(reason) == "string" and reason ~= "" then
		msg = msg .. (" (%s)"):format(reason)
	end
	return true, msg, grantedRelic
end

function DataManager.ClaimEasterEgg(player: Player, eggId: string, trophyReward: number?, unlockPieceId: string?): (boolean, string, string?)
	if type(eggId) ~= "string" or eggId == "" then
		return false, "Invalid relic id.", nil
	end

	local eggDef = if type(GameConfig.EasterEggs) == "table" then GameConfig.EasterEggs[eggId] else nil
	local reward = if type(eggDef) == "table"
		then math.max(0, math.floor(tonumber(eggDef.Trophies) or 0))
		else math.max(0, math.floor(tonumber(trophyReward) or 0))
	if reward ~= reward or reward == math.huge then
		return false, "Invalid trophy reward.", nil
	end
	local pieceUnlock = if type(eggDef) == "table" and type(eggDef.UnlockPiece) == "string"
		then eggDef.UnlockPiece
		elseif type(unlockPieceId) == "string" and unlockPieceId ~= "" then unlockPieceId
		else nil
	local relicUnlock = if type(eggDef) == "table" and type(eggDef.UnlockRelic) == "string"
		then eggDef.UnlockRelic
		else nil
	local chargeGain = if type(eggDef) == "table" then math.max(0, math.floor(tonumber(eggDef.PrestigeCharges) or 0)) else 0
	local matAwards = if type(eggDef) == "table" and type(eggDef.Materials) == "table" then eggDef.Materials else nil

	if DataManager.IsProfileBusy(player) then
		return false, "Please wait for current save to finish.", nil
	end

	local profile = profilesByUserId[player.UserId]
	if not profile then
		return false, "Profile not loaded.", nil
	end

	if type(profile.FoundEasterEggs) ~= "table" then
		profile.FoundEasterEggs = {}
	end
	if type(profile.UnlockedMasteryPieces) ~= "table" then
		profile.UnlockedMasteryPieces = {}
	end
	if type(profile.UnlockedRelics) ~= "table" then
		profile.UnlockedRelics = {}
	end

	if profile.FoundEasterEggs[eggId] == true then
		return false, "Secret relic already claimed.", nil
	end

	DataManager.SetProfileBusy(player, true)

	local prevTrophies = profile.Currency.Trophies or 0
	local prevMastery = table.clone(profile.UnlockedMasteryPieces)
	local prevRelics = table.clone(profile.UnlockedRelics)
	local prevCharges = math.max(0, math.floor(tonumber(profile.PrestigeCharges) or 0))
	local prevMats = if matAwards then DataManager.SnapshotMaterials(profile, matAwards) else nil

	profile.FoundEasterEggs[eggId] = true
	profile.Currency.Trophies = prevTrophies + reward
	profile.PrestigeCharges = prevCharges + chargeGain

	if pieceUnlock then
		profile.UnlockedMasteryPieces[pieceUnlock] = true
	end
	if relicUnlock then
		profile.UnlockedRelics[relicUnlock] = true
	end
	if matAwards then
		for matId, qty in pairs(matAwards) do
			DataManager.AddMaterial(profile, tostring(matId), math.max(0, math.floor(tonumber(qty) or 0)))
		end
	end
	local voidFromCharges = tryGrantVoidMaulFromCharges(profile)

	local saved = DataManager.SaveProfileNow(player)
	if not saved then
		profile.FoundEasterEggs[eggId] = nil
		profile.Currency.Trophies = prevTrophies
		profile.UnlockedMasteryPieces = prevMastery
		profile.UnlockedRelics = prevRelics
		profile.PrestigeCharges = prevCharges
		if prevMats then
			DataManager.RestoreMaterials(profile, prevMats)
		end
		DataManager.SetProfileBusy(player, false)
		DataManager.SyncAttributes(player)
		return false, "Failed to save discovery. Try again.", nil
	end

	DataManager.SetProfileBusy(player, false)
	player:SetAttribute("EggFound_" .. eggId, true)
	DataManager.SyncAttributes(player)
	local lore = if type(GameConfig.ArchitectLore) == "table" then GameConfig.ArchitectLore[eggId] else nil
	local loreLine = if type(lore) == "string" and lore ~= "" then (" " .. lore) else ""
	local bits = { ("+%d Trophies"):format(reward) }
	if relicUnlock then
		local relicDef = if type(GameConfig.PrestigeRelics) == "table" then GameConfig.PrestigeRelics[relicUnlock] else nil
		local rLabel = if type(relicDef) == "table" and type(relicDef.Label) == "string" then relicDef.Label else relicUnlock
		table.insert(bits, ("unlocked %s"):format(rLabel))
	end
	if chargeGain > 0 then
		table.insert(bits, ("+%d Prestige"):format(chargeGain))
	end
	if voidFromCharges then
		table.insert(bits, "forged Void Maul!")
	end
	return true, ("Discovered! %s.%s"):format(table.concat(bits, " · "), loreLine), relicUnlock or voidFromCharges
end

function DataManager.StartForgeRecipe(player: Player, recipeId: string): (boolean, string)
	if type(recipeId) ~= "string" or recipeId == "" then
		return false, "Invalid forge recipe."
	end

	if DataManager.IsProfileBusy(player) then
		return false, "Please wait for current save to finish."
	end

	local recipe = GameConfig.ForgeRecipes[recipeId]
	if not recipe then
		return false, "Unknown forge recipe."
	end

	-- Unbuyable recipes (relics) are craftable with materials + time; InstantForge cannot skip them.
	local profile = profilesByUserId[player.UserId]
	if not profile then
		return false, "Profile not loaded."
	end

	if type(profile.ForgeQueue) ~= "table" then
		profile.ForgeQueue = {}
	end
	if type(profile.Materials) ~= "table" then
		profile.Materials = createEmptyMaterials()
	end

	local maxSlots = math.max(1, math.floor(tonumber(profile.MaxForgeSlots) or 2))
	if #profile.ForgeQueue >= maxSlots then
		return false, ("Forge queue full (%d/%d slots)."):format(#profile.ForgeQueue, maxSlots)
	end

	local inputs = if type(recipe.Inputs) == "table" then recipe.Inputs else {}
	for matKey, requiredQty in pairs(inputs) do
		if type(matKey) ~= "string" or type(requiredQty) ~= "number" or requiredQty ~= requiredQty or requiredQty < 0 then
			return false, "Invalid recipe inputs."
		end
		if DataManager.GetMaterial(profile, matKey) < requiredQty then
			return false, ("Need %d %s."):format(requiredQty, matKey)
		end
	end

	DataManager.SetProfileBusy(player, true)

	local prevMats = DataManager.SnapshotMaterials(profile, inputs)
	local prevQueueLen = #profile.ForgeQueue
	local duration = math.max(1, math.floor(tonumber(recipe.DurationSeconds) or 1))

	for matKey, requiredQty in pairs(inputs) do
		DataManager.AddMaterial(profile, matKey, -requiredQty)
	end

	local readyAt = os.time() + duration
	local usedPendingSkip = false
	local pendingSkips = math.max(0, math.floor(tonumber(profile.PendingForgeSkips) or 0))
	if pendingSkips > 0 and recipe.Unbuyable ~= true then
		readyAt = os.time()
		profile.PendingForgeSkips = pendingSkips - 1
		usedPendingSkip = true
	end

	table.insert(profile.ForgeQueue, {
		RecipeId = recipeId,
		ReadyAt = readyAt,
		Unbuyable = recipe.Unbuyable == true,
	})

	local prevPendingSkips = pendingSkips
	local saved = DataManager.SaveProfileNow(player)
	if not saved then
		DataManager.RestoreMaterials(profile, prevMats)
		while #profile.ForgeQueue > prevQueueLen do
			table.remove(profile.ForgeQueue)
		end
		profile.PendingForgeSkips = prevPendingSkips
		DataManager.SetProfileBusy(player, false)
		DataManager.SyncAttributes(player)
		return false, "Failed to start forge timer. Please try again."
	end

	DataManager.SetProfileBusy(player, false)
	DataManager.SyncAttributes(player)
	if usedPendingSkip then
		return true, ("Forging %s — Instant Finish applied!"):format(tostring(recipe.Label or recipeId))
	end
	return true, ("Forging %s (%ds)."):format(tostring(recipe.Label or recipeId), duration)
end

function DataManager.ClaimCompletedForge(player: Player, slotIndex: number): (boolean, string)
	local idx = math.floor(tonumber(slotIndex) or 0)

	if DataManager.IsProfileBusy(player) then
		return false, "Please wait for current save to finish."
	end

	local profile = profilesByUserId[player.UserId]
	if not profile then
		return false, "Profile not loaded."
	end

	if type(profile.ForgeQueue) ~= "table" then
		profile.ForgeQueue = {}
	end
	if type(profile.BlueprintInventory) ~= "table" then
		profile.BlueprintInventory = {}
	end
	if type(profile.UnlockedRelics) ~= "table" then
		profile.UnlockedRelics = {}
	end

	-- idx <= 0 means "claim earliest ready slot" (VIP multi-slot safe)
	if idx < 1 then
		local now = os.time()
		local bestIdx = 0
		local bestReady = math.huge
		for i, job in ipairs(profile.ForgeQueue) do
			if type(job) == "table" then
				local readyAt = tonumber(job.ReadyAt) or tonumber(job.CompletesAt) or 0
				if readyAt > 0 and readyAt <= now and readyAt < bestReady then
					bestReady = readyAt
					bestIdx = i
				end
			end
		end
		if bestIdx < 1 then
			return false, "No forge jobs ready to claim."
		end
		idx = bestIdx
	end

	local entry = profile.ForgeQueue[idx]
	if type(entry) ~= "table" or type(entry.RecipeId) ~= "string" then
		return false, "Invalid forge slot."
	end

	local readyAt = tonumber(entry.ReadyAt) or tonumber(entry.CompletesAt) or 0
	if os.time() < readyAt then
		local remaining = math.max(1, readyAt - os.time())
		return false, ("Forge still cooking (%ds left)."):format(remaining)
	end

	local recipe = GameConfig.ForgeRecipes[entry.RecipeId]
	if not recipe then
		return false, "Recipe missing."
	end

	DataManager.SetProfileBusy(player, true)

	local prevQueue = table.clone(profile.ForgeQueue)
	local prevBlueprints = table.clone(profile.BlueprintInventory)
	local prevRelics = table.clone(profile.UnlockedRelics)
	local outputPiece = if type(recipe.OutputPiece) == "string" then recipe.OutputPiece else nil
	local outputRelic = if type(recipe.OutputRelic) == "string" then recipe.OutputRelic else nil
	local prevPieceStock = if outputPiece then (profile.BlueprintInventory[outputPiece] or 0) else 0

	table.remove(profile.ForgeQueue, idx)
	if outputPiece then
		profile.BlueprintInventory[outputPiece] = prevPieceStock + 1
	end
	if outputRelic then
		profile.UnlockedRelics[outputRelic] = true
	end

	local saved = DataManager.SaveProfileNow(player)
	if not saved then
		profile.ForgeQueue = prevQueue
		profile.BlueprintInventory = prevBlueprints
		profile.UnlockedRelics = prevRelics
		DataManager.SetProfileBusy(player, false)
		DataManager.SyncAttributes(player)
		return false, "Failed to claim forged item. Please try again."
	end

	DataManager.SetProfileBusy(player, false)
	DataManager.SyncAttributes(player)
	return true, ("Claimed %s!"):format(tostring(recipe.Label or entry.RecipeId))
end

function DataManager.HasProcessedReceipt(player: Player, receiptId: string): boolean
	if type(receiptId) ~= "string" or receiptId == "" then
		return false
	end
	local profile = profilesByUserId[player.UserId]
	if not profile then
		return false
	end
	if type(profile.ProcessedReceipts) ~= "table" then
		profile.ProcessedReceipts = {}
	end
	return profile.ProcessedReceipts[receiptId] == true
end

function DataManager.ApplyDevProductGrant(
	player: Player,
	receiptId: string,
	mutateFn: (profile: any) -> boolean
): boolean
	if type(receiptId) ~= "string" or receiptId == "" then
		return false
	end
	if type(mutateFn) ~= "function" then
		return false
	end

	if DataManager.HasProcessedReceipt(player, receiptId) then
		return true
	end

	local waitDeadline = os.clock() + 5.0
	while player.Parent and DataManager.IsProfileBusy(player) and os.clock() < waitDeadline do
		task.wait(0.1)
	end

	local profile = profilesByUserId[player.UserId]
	if not profile or not player.Parent then
		return false
	end
	if DataManager.IsProfileBusy(player) then
		return false
	end

	if type(profile.ProcessedReceipts) ~= "table" then
		profile.ProcessedReceipts = {}
	end
	if type(profile.Materials) ~= "table" then
		profile.Materials = createEmptyMaterials()
	end
	if type(profile.Ores) ~= "table" then
		profile.Ores = { Iron = 0, Titanium = 0, Obsidian = 0 }
	end
	if type(profile.ForgeQueue) ~= "table" then
		profile.ForgeQueue = {}
	end
	if type(profile.BlueprintInventory) ~= "table" then
		profile.BlueprintInventory = {}
	end
	if type(profile.UnlockedRelics) ~= "table" then
		profile.UnlockedRelics = {}
	end
	if type(profile.Currency) ~= "table" then
		profile.Currency = { Trophies = 0 }
	end

	-- Idempotent re-check after wait
	if profile.ProcessedReceipts[receiptId] == true then
		return true
	end

	DataManager.SetProfileBusy(player, true)

	local function deepCloneForgeQueue(queue: { any }): { any }
		local copy = {}
		for i, entry in ipairs(queue) do
			if type(entry) == "table" then
				copy[i] = table.clone(entry)
			else
				copy[i] = entry
			end
		end
		return copy
	end

	local prevTrophies = profile.Currency.Trophies or 0
	local prevOres = table.clone(profile.Ores)
	local prevMaterials = table.clone(profile.Materials)
	local prevQueue = deepCloneForgeQueue(if type(profile.ForgeQueue) == "table" then profile.ForgeQueue else {})
	local prevMaxSlots = tonumber(profile.MaxForgeSlots) or 2
	local prevPendingSkips = math.max(0, math.floor(tonumber(profile.PendingForgeSkips) or 0))
	local prevBlueprints = table.clone(profile.BlueprintInventory)
	local prevRelics = table.clone(profile.UnlockedRelics)
	local prevMutated = table.clone(if type(profile.MutatedOres) == "table" then profile.MutatedOres else {})
	local prevStarterPackClaimed = profile.StarterPackClaimed == true
	local prevDoubleOreUntil = math.max(0, math.floor(tonumber(profile.DoubleOreUntil) or 0))
	local prevReceipts = table.clone(profile.ProcessedReceipts)
	local prevReceiptOrder = table.clone(if type(profile.ProcessedReceiptOrder) == "table" then profile.ProcessedReceiptOrder else {})
	local prevPendingPaidChaos: { any } = {}
	if type(profile.PendingPaidChaos) == "table" then
		for i, entry in ipairs(profile.PendingPaidChaos) do
			prevPendingPaidChaos[i] = if type(entry) == "table" then table.clone(entry) else entry
		end
	end

	local okMutate, appliedOrErr = pcall(mutateFn, profile)
	if not okMutate or appliedOrErr ~= true then
		profile.Currency.Trophies = prevTrophies
		profile.Ores = prevOres
		profile.Materials = prevMaterials
		profile.ForgeQueue = prevQueue
		profile.MaxForgeSlots = prevMaxSlots
		profile.PendingForgeSkips = prevPendingSkips
		profile.BlueprintInventory = prevBlueprints
		profile.UnlockedRelics = prevRelics
		profile.MutatedOres = prevMutated
		profile.StarterPackClaimed = prevStarterPackClaimed
		profile.DoubleOreUntil = prevDoubleOreUntil
		profile.ProcessedReceipts = prevReceipts
		profile.ProcessedReceiptOrder = prevReceiptOrder
		profile.PendingPaidChaos = prevPendingPaidChaos
		DataManager.SetProfileBusy(player, false)
		DataManager.SyncAttributes(player)
		return false
	end

	profile.ProcessedReceipts[receiptId] = true
	if type(profile.ProcessedReceiptOrder) ~= "table" then
		profile.ProcessedReceiptOrder = {}
	end
	table.insert(profile.ProcessedReceiptOrder, receiptId)
	-- Trim the recent-order log only — never delete from ProcessedReceipts (Roblox may redeliver old PurchaseIds)
	while #profile.ProcessedReceiptOrder > 200 do
		table.remove(profile.ProcessedReceiptOrder, 1)
	end

	local saved = DataManager.SaveProfileNow(player)
	if not saved then
		profile.ProcessedReceipts = prevReceipts
		profile.ProcessedReceiptOrder = prevReceiptOrder
		profile.Currency.Trophies = prevTrophies
		profile.Ores = prevOres
		profile.Materials = prevMaterials
		profile.ForgeQueue = prevQueue
		profile.MaxForgeSlots = prevMaxSlots
		profile.PendingForgeSkips = prevPendingSkips
		profile.BlueprintInventory = prevBlueprints
		profile.UnlockedRelics = prevRelics
		profile.MutatedOres = prevMutated
		profile.StarterPackClaimed = prevStarterPackClaimed
		profile.DoubleOreUntil = prevDoubleOreUntil
		profile.PendingPaidChaos = prevPendingPaidChaos
		DataManager.SetProfileBusy(player, false)
		DataManager.SyncAttributes(player)
		return false
	end

	DataManager.SetProfileBusy(player, false)
	DataManager.SyncAttributes(player)
	return true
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
		Mutations = math.max(0, math.floor(tonumber(profile.PendingOffline.Mutations) or 0)),
		FirstLaneGrew = false,
	}

	local prevClaimSeen = profile.FirstOfflineClaimSeen == true
	if claimed.Mutations > 0 and not prevClaimSeen then
		claimed.FirstLaneGrew = true
		profile.FirstOfflineClaimSeen = true
	end

	profile.PendingOffline.Trophies = 0
	profile.PendingOffline.Iron = 0
	profile.PendingOffline.Runs = 0
	profile.PendingOffline.Mutations = 0
	profile.Currency.Trophies += claimed.Trophies
	DataManager.AddMaterial(profile, "Iron", claimed.Iron)

	local saved = savePlayer(player, false)
	if not saved then
		profile.PendingOffline.Trophies = claimed.Trophies
		profile.PendingOffline.Iron = claimed.Iron
		profile.PendingOffline.Runs = claimed.Runs
		profile.PendingOffline.Mutations = claimed.Mutations
		profile.Currency.Trophies -= claimed.Trophies
		DataManager.AddMaterial(profile, "Iron", -claimed.Iron)
		profile.FirstOfflineClaimSeen = prevClaimSeen
		claimed.FirstLaneGrew = false
		busyByUserId[userId] = nil
		return nil
	end

	busyByUserId[userId] = nil
	DataManager.SyncAttributes(player)
	return claimed
end

function DataManager.ClaimWeeklyUpdateGift(player: Player): (boolean, string)
	local userId = player.UserId
	if busyByUserId[userId] then
		return false, "Please wait for current save to finish."
	end

	local profile = profilesByUserId[userId]
	if not profile then
		return false, "Profile still loading."
	end

	local weekIndex = GameConfig.GetUtcWeekIndex()
	local lastWeek = math.floor(tonumber(profile.LastWeeklyGiftWeekUtc) or -1)
	if lastWeek >= weekIndex then
		return false, "Weekly Update Gift already claimed. Come back next week!"
	end

	local reward = GameConfig.GetWeeklyUpdateGiftReward(weekIndex)
	if type(reward) ~= "table" then
		return false, "Weekly gift is not configured."
	end

	busyByUserId[userId] = true
	local prevWeek = lastWeek
	local prevTrophies = profile.Currency.Trophies
	local prevTrail = profile.OwnedTrails[tostring(reward.Id or "")] == true
	local prevBp = 0
	local matKey = ""
	local prevMat = 0

	profile.LastWeeklyGiftWeekUtc = weekIndex
	local kind = tostring(reward.Kind or "")
	local label = tostring(reward.Label or "Weekly gift")

	if kind == "Trophies" then
		local amount = math.max(1, math.floor(tonumber(reward.Amount) or 1))
		profile.Currency.Trophies += amount
	elseif kind == "Material" then
		matKey = tostring(reward.Id or "")
		local amount = math.max(1, math.floor(tonumber(reward.Amount) or 1))
		if GameConfig.Materials[matKey] == nil then
			profile.LastWeeklyGiftWeekUtc = prevWeek
			busyByUserId[userId] = nil
			return false, "Invalid gift material."
		end
		prevMat = DataManager.GetMaterial(profile, matKey)
		DataManager.AddMaterial(profile, matKey, amount)
	elseif kind == "Blueprint" then
		local pieceId = tostring(reward.Id or "")
		local amount = math.max(1, math.floor(tonumber(reward.Amount) or 1))
		if GameConfig.ObbyPieces[pieceId] == nil then
			profile.LastWeeklyGiftWeekUtc = prevWeek
			busyByUserId[userId] = nil
			return false, "Invalid gift blueprint."
		end
		if type(profile.BlueprintInventory) ~= "table" then
			profile.BlueprintInventory = {}
		end
		prevBp = math.max(0, math.floor(tonumber(profile.BlueprintInventory[pieceId]) or 0))
		profile.BlueprintInventory[pieceId] = prevBp + amount
	elseif kind == "Trail" then
		local trailId = tostring(reward.Id or "")
		if type(GameConfig.Trails[trailId]) ~= "table" then
			profile.LastWeeklyGiftWeekUtc = prevWeek
			busyByUserId[userId] = nil
			return false, "Invalid gift trail."
		end
		profile.OwnedTrails[trailId] = true
	else
		profile.LastWeeklyGiftWeekUtc = prevWeek
		busyByUserId[userId] = nil
		return false, "Unknown weekly gift kind."
	end

	local saved = savePlayer(player, false)
	if not saved then
		profile.LastWeeklyGiftWeekUtc = prevWeek
		profile.Currency.Trophies = prevTrophies
		if kind == "Material" and matKey ~= "" then
			DataManager.SetMaterial(profile, matKey, prevMat)
		elseif kind == "Blueprint" then
			local pieceId = tostring(reward.Id or "")
			profile.BlueprintInventory[pieceId] = if prevBp > 0 then prevBp else nil
		elseif kind == "Trail" then
			local trailId = tostring(reward.Id or "")
			profile.OwnedTrails[trailId] = if prevTrail then true else nil
		end
		busyByUserId[userId] = nil
		DataManager.SyncAttributes(player)
		return false, "Weekly gift failed to save. Try again."
	end

	busyByUserId[userId] = nil
	DataManager.SyncAttributes(player)
	AnalyticsTracker.LogCustom(player, "WeeklyUpdateGiftClaimed", weekIndex)
	return true, ("Saturday Update Gift: %s!"):format(label)
end

function DataManager.SyncAttributes(player: Player)
	local profile = profilesByUserId[player.UserId]
	if not profile then
		return
	end

	local upper = profile.Stats.Upper or 5
	local lower = profile.Stats.Lower or 5
	local cardio = profile.Stats.Cardio or 5
	local core = profile.Stats.Core or 5

	mirrorQuarryOres(profile)
	for materialId, _ in pairs(GameConfig.Materials) do
		local qty = DataManager.GetMaterial(profile, materialId)
		player:SetAttribute("Ore_" .. materialId, qty)
		player:SetAttribute("Mat_" .. materialId, qty)
	end
	local mutated = if type(profile.MutatedOres) == "table" then profile.MutatedOres else {}
	player:SetAttribute("Mutated_Molten", tonumber(mutated.Molten) or 0)
	player:SetAttribute("Mutated_Prismatic", tonumber(mutated.Prismatic) or 0)
	player:SetAttribute("Mutated_VoidTouched", tonumber(mutated.VoidTouched) or 0)

	player:SetAttribute("Stat_Upper", upper)
	player:SetAttribute("Stat_Lower", lower)
	player:SetAttribute("Stat_Cardio", cardio)
	player:SetAttribute("Stat_Core", core)
	player:SetAttribute("Upper", upper)
	player:SetAttribute("Lower", lower)
	player:SetAttribute("Cardio", cardio)
	player:SetAttribute("Core", core)
	player:SetAttribute("Muscle", upper + lower + cardio + core)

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

	local abilities = if type(GameConfig.Abilities) == "table" then GameConfig.Abilities else {}
	for abilityName, _ in pairs(abilities) do
		if type(abilityName) == "string" then
			player:SetAttribute("Ability_" .. abilityName, profile.UnlockedAbilities[abilityName] == true)
		end
	end
	-- Keep explicit mirrors for older client readers
	player:SetAttribute("Ability_HeavyPush", profile.UnlockedAbilities.HeavyPush == true)
	player:SetAttribute("Ability_HighJump", profile.UnlockedAbilities.HighJump == true)
	player:SetAttribute("Ability_AirDash", profile.UnlockedAbilities.AirDash == true)

	player:SetAttribute("Trophies", profile.Currency.Trophies or 0)
	player:SetAttribute("ObbyCount", #profile.ObbySegments)

	player:SetAttribute("Upgrade_PickaxeTier", profile.Upgrades.PickaxeTier)
	player:SetAttribute("Upgrade_GymTier", profile.Upgrades.GymTier)
	player:SetAttribute("Upgrade_ObbyCapTier", profile.Upgrades.ObbyCapTier)
	player:SetAttribute(
		"MaxObbyPieces",
		GameConfig.GetMaxObbyPieces(profile.Upgrades.ObbyCapTier, player:GetAttribute("Gamepass_ExpandedPlot") == true)
	)

	for trailId, _ in pairs(GameConfig.Trails) do
		player:SetAttribute("TrailOwned_" .. trailId, profile.OwnedTrails[trailId] == true)
	end
	player:SetAttribute("EquippedTrail", profile.EquippedTrail)

	player:SetAttribute("Rebirths", profile.Rebirths)
	player:SetAttribute("ObbyLikes", profile.ObbyLikes)
	player:SetAttribute("ObbyBestTime", profile.BestTime)
	player:SetAttribute("ObbyBestRunner", profile.BestRunner)
	player:SetAttribute("VerifiedBestTime", profile.VerifiedBestTime or 0)
	player:SetAttribute("BountyTrophies", profile.BountyTrophies or 0)

	local pending = profile.PendingOffline
	player:SetAttribute("PendingOfflineTrophies", if pending then pending.Trophies else 0)
	player:SetAttribute("PendingOfflineIron", if pending then pending.Iron else 0)
	player:SetAttribute("PendingOfflineRuns", if pending then pending.Runs else 0)
	player:SetAttribute("PendingOfflineMutations", if pending then (tonumber(pending.Mutations) or 0) else 0)
	player:SetAttribute("RustStacks", math.max(0, math.floor(tonumber(profile.RustStacks) or 0)))
	player:SetAttribute("RustRepsLeft", math.max(0, math.floor(tonumber(profile.RustRepsLeft) or 0)))

	local foundEggs = if type(profile.FoundEasterEggs) == "table" then profile.FoundEasterEggs else {}
	-- Baseline known eggs from SSOT so unclaimed clear to false across sessions
	local eggCatalog = if type(GameConfig.EasterEggs) == "table" then GameConfig.EasterEggs else {}
	for eggId, _ in pairs(eggCatalog) do
		if type(eggId) == "string" then
			player:SetAttribute("EggFound_" .. eggId, foundEggs[eggId] == true)
		end
	end
	-- Hydrate every persisted discovery key (including future eggs)
	for eggId, claimed in pairs(foundEggs) do
		if type(eggId) == "string" and claimed == true then
			player:SetAttribute("EggFound_" .. eggId, true)
		end
	end

	local mastery = if type(profile.UnlockedMasteryPieces) == "table" then profile.UnlockedMasteryPieces else {}
	local blueprints = if type(profile.BlueprintInventory) == "table" then profile.BlueprintInventory else {}
	for pieceId, pieceDef in pairs(GameConfig.ObbyPieces) do
		if pieceDef.Unbuyable == true then
			player:SetAttribute("Mastery_" .. pieceId, mastery[pieceId] == true or GameConfig.IsMasteryPieceUnlocked(profile, pieceId))
		end
		-- Client ghost / dock reads Blueprint_<PieceId>
		player:SetAttribute("Blueprint_" .. pieceId, math.max(0, math.floor(tonumber(blueprints[pieceId]) or 0)))
	end

	local relics = if type(profile.UnlockedRelics) == "table" then profile.UnlockedRelics else {}
	local relicCatalog = if type(GameConfig.PrestigeRelics) == "table" then GameConfig.PrestigeRelics else {}
	for relicId, _ in pairs(relicCatalog) do
		if type(relicId) == "string" then
			player:SetAttribute("Relic_" .. relicId, relics[relicId] == true)
		end
	end
	-- Legacy explicit mirrors
	player:SetAttribute("Relic_ChronoBoots", relics.ChronoBoots == true)
	player:SetAttribute("PrestigeCharges", math.max(0, math.floor(tonumber(profile.PrestigeCharges) or 0)))
	local progress = if type(GameConfig.PrestigeProgress) == "table" then GameConfig.PrestigeProgress else nil
	player:SetAttribute(
		"PrestigeVoidMaulNeed",
		if progress then math.max(1, math.floor(tonumber(progress.VoidMaulChargesRequired) or 15)) else 15
	)
	player:SetAttribute("GuestCompletions", tonumber(profile.GuestCompletions) or 0)
	player:SetAttribute("CourseVerified", profile.CourseVerified == true)
	player:SetAttribute("MaxForgeSlots", tonumber(profile.MaxForgeSlots) or 2)
	player:SetAttribute("PendingForgeSkips", math.max(0, math.floor(tonumber(profile.PendingForgeSkips) or 0)))

	DataManager.ReconcileFtueFromProgress(player)
	player:SetAttribute("FtueStep", math.max(0, math.floor(tonumber(profile.FtueStep) or 0)))
	player:SetAttribute("FirstJoinAt", math.max(0, math.floor(tonumber(profile.FirstJoinAt) or 0)))
	player:SetAttribute("LaneFails", math.max(0, math.floor(tonumber(profile.LaneFails) or 0)))
	player:SetAttribute("LaneClears", math.max(0, math.floor(tonumber(profile.LaneClears) or 0)))
	syncCompetitiveAttributes(player, profile)
	syncRetentionAttributes(player, profile)
	player:SetAttribute("StarterPackClaimed", profile.StarterPackClaimed == true)
	player:SetAttribute("LastFriendQuestDayUtc", math.max(0, math.floor(tonumber(profile.LastFriendQuestDayUtc) or 0)))
	local utcDay = math.floor(os.time() / 86400)
	player:SetAttribute("FriendQuestAvailable", profile.LastFriendQuestDayUtc < utcDay)
	local weekIndex = GameConfig.GetUtcWeekIndex()
	local lastGiftWeek = math.floor(tonumber(profile.LastWeeklyGiftWeekUtc) or -1)
	player:SetAttribute("LastWeeklyGiftWeekUtc", lastGiftWeek)
	player:SetAttribute("WeeklyGiftAvailable", lastGiftWeek < weekIndex)
	local giftReward = GameConfig.GetWeeklyUpdateGiftReward(weekIndex)
	player:SetAttribute("WeeklyGiftLabel", if type(giftReward) == "table" then tostring(giftReward.Label or "Weekly Gift") else "Weekly Gift")
	player:SetAttribute("DoubleOreUntil", math.max(0, math.floor(tonumber(profile.DoubleOreUntil) or 0)))

	local queue = if type(profile.ForgeQueue) == "table" then profile.ForgeQueue else {}
	player:SetAttribute("ForgeQueueCount", #queue)
	local now = os.time()
	local nextReadyAt = 0
	local claimSlot = 0
	local claimReadyAt = math.huge
	for i, job in ipairs(queue) do
		if type(job) == "table" then
			local readyAt = tonumber(job.ReadyAt) or tonumber(job.CompletesAt) or 0
			if readyAt > 0 and (nextReadyAt == 0 or readyAt < nextReadyAt) then
				nextReadyAt = readyAt
			end
			if readyAt > 0 and readyAt <= now and readyAt < claimReadyAt then
				claimReadyAt = readyAt
				claimSlot = i
			end
		end
	end
	player:SetAttribute("ForgeQueueNextAt", nextReadyAt)
	player:SetAttribute("ForgeQueueClaimSlot", claimSlot)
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

	-- Accumulate offline simulated visitor runs + idle piece mutations; persist atomically
	local prevLogoutUnix = loadedProfile.LastLogoutUnix
	local prevTrophies = loadedProfile.PendingOffline.Trophies
	local prevIron = loadedProfile.PendingOffline.Iron
	local prevRuns = loadedProfile.PendingOffline.Runs
	local prevMutations = math.max(0, math.floor(tonumber(loadedProfile.PendingOffline.Mutations) or 0))
	-- Deep-enough clone so Mutation edits can revert cleanly if save fails
	local prevSegments = {}
	for i, seg in ipairs(loadedProfile.ObbySegments) do
		if type(seg) == "table" then
			prevSegments[i] = table.clone(seg)
		else
			prevSegments[i] = seg
		end
	end
	local prevFirstOfflineGrowth = loadedProfile.FirstOfflineGrowthSeen == true
	local prevCourseVerified = loadedProfile.CourseVerified == true
	-- Shallow+V2 clones: revision bump mutates these tables in place
	local prevCompetitiveMeta = if type(loadedProfile.CompetitiveMeta) == "table"
		then table.clone(loadedProfile.CompetitiveMeta)
		else nil
	local prevAnalyticsMeta: any = nil
	if type(loadedProfile.AnalyticsMeta) == "table" then
		prevAnalyticsMeta = table.clone(loadedProfile.AnalyticsMeta)
		if type(loadedProfile.AnalyticsMeta.V2) == "table" then
			prevAnalyticsMeta.V2 = table.clone(loadedProfile.AnalyticsMeta.V2)
		end
	end

	local accrued = false
	local nowUnix = os.time()
	local maxOfflineSec = GameConfig.Offline.MaxHours * 3600
	local elapsedAway = if prevLogoutUnix > 0
		then math.clamp(nowUnix - prevLogoutUnix, 0, maxOfflineSec)
		else 0
	local prevRustStacks = math.max(0, math.floor(tonumber(loadedProfile.RustStacks) or 0))
	local prevRustReps = math.max(0, math.floor(tonumber(loadedProfile.RustRepsLeft) or 0))
	local appliedRustStacks = DataManager.ApplyRustFromOffline(loadedProfile, elapsedAway)

	if prevLogoutUnix > 0 and #loadedProfile.ObbySegments > 0 then
		local elapsed = elapsedAway
		local minOffline = math.max(30, math.floor(tonumber(GameConfig.Offline.MinSeconds) or 120))
		if not prevFirstOfflineGrowth then
			local firstMin = math.max(30, math.floor(tonumber(GameConfig.Offline.FirstOfflineMinSeconds) or 90))
			minOffline = math.min(minOffline, firstMin)
		end
		if elapsed >= minOffline then
			local runs = math.max(1, math.floor(elapsed / GameConfig.Offline.SecondsPerSimulatedRun))
			local qualityFactor = 1 + (#loadedProfile.ObbySegments * 0.1) + (loadedProfile.ObbyLikes * 0.15)
			local rebirthMult = GameConfig.GetRebirthTrophyMultiplier(loadedProfile.Rebirths)
			local trophiesEarned = math.max(1, math.floor(runs * GameConfig.Offline.BaseTrophiesPerRun * qualityFactor * rebirthMult * 0.35 + 0.5))
			local ironEarned = math.max(1, math.floor(runs * 0.5))

			loadedProfile.PendingOffline.Trophies += trophiesEarned
			loadedProfile.PendingOffline.Iron += ironEarned
			loadedProfile.PendingOffline.Runs += runs

			-- Phase 12: overnight mutation chance on idle Standard pieces
			local mutChance = tonumber(GameConfig.Offline.IdleMutationChancePerPiece) or 0.1
			local mutCap = math.max(0, math.floor(tonumber(GameConfig.Offline.MaxIdleMutationsPerLogin) or 3))
			local mutatedNow = 0
			for _, seg in ipairs(loadedProfile.ObbySegments) do
				if mutatedNow >= mutCap then
					break
				end
				if type(seg) == "table" then
					local cur = if type(seg.Mutation) == "string" then seg.Mutation else "Standard"
					if cur == "Standard" and math.random() < mutChance then
						seg.Mutation = GameConfig.RollMutation(false)
						if seg.Mutation ~= "Standard" then
							mutatedNow += 1
						end
					end
				end
			end
			-- First return: guarantee at least one glowing piece so "lane grew" is unmistakable
			if mutatedNow == 0 and GameConfig.Offline.GuaranteeFirstMutation ~= false and not prevFirstOfflineGrowth then
				for _, seg in ipairs(loadedProfile.ObbySegments) do
					if type(seg) == "table" then
						local cur = if type(seg.Mutation) == "string" then seg.Mutation else "Standard"
						if cur == "Standard" then
							local rolled = GameConfig.RollMutation(false)
							if rolled == "Standard" then
								rolled = "Molten"
							end
							seg.Mutation = rolled
							mutatedNow = 1
							break
						end
					end
				end
			end
			if mutatedNow > 0 then
				loadedProfile.PendingOffline.Mutations = prevMutations + mutatedNow
				-- Mutations change the course — same integrity as a place: unverified until re-cleared.
				-- Lifetime Comp* / ArchitectRank are NOT reset (revision bump only).
				if loadedProfile.CourseVerified == true then
					loadedProfile.CourseVerified = false
				end
				local newRev = AnalyticsTracker.BumpCourseRevision(loadedProfile)
				DataManager.OnCourseRevisionBumped(
					-- player may not be fully session-bound yet; OnCourseRevisionBumped needs Player
					player,
					newRev
				)
			end

			loadedProfile.FirstOfflineGrowthSeen = true
			loadedProfile.LastLogoutUnix = nowUnix
			accrued = true
		end
	end

	local mutatedLane = false
	-- Persist whenever a fresh away-period applies rust (even if stack count matches — reps reset)
	local rustChanged = appliedRustStacks > 0
	if accrued or rustChanged then
		busyByUserId[userId] = true
		local persisted = savePlayer(player, false)
		busyByUserId[userId] = nil
		if not persisted then
			-- Revert in-memory accrual if DataStore write failed so state stays consistent
			loadedProfile.PendingOffline.Trophies = prevTrophies
			loadedProfile.PendingOffline.Iron = prevIron
			loadedProfile.PendingOffline.Runs = prevRuns
			loadedProfile.PendingOffline.Mutations = prevMutations
			loadedProfile.ObbySegments = prevSegments
			loadedProfile.LastLogoutUnix = prevLogoutUnix
			loadedProfile.FirstOfflineGrowthSeen = prevFirstOfflineGrowth
			loadedProfile.RustStacks = prevRustStacks
			loadedProfile.RustRepsLeft = prevRustReps
			loadedProfile.CourseVerified = prevCourseVerified
			loadedProfile.CompetitiveMeta = prevCompetitiveMeta
			loadedProfile.AnalyticsMeta = prevAnalyticsMeta
		else
			local soft = if type(GameConfig.SoftLaunch) == "table" then GameConfig.SoftLaunch else nil
			local mutCount = math.max(0, math.floor(tonumber(loadedProfile.PendingOffline.Mutations) or 0))
			if soft and soft.RebuildLaneAfterOfflineMutations ~= false and mutCount > prevMutations then
				mutatedLane = true
			end
			if not prevFirstOfflineGrowth and mutCount > prevMutations then
				AnalyticsTracker.LogCustom(player, "FirstOfflineLaneGrew", mutCount - prevMutations)
			end
			if appliedRustStacks > 0 then
				AnalyticsTracker.LogCustom(player, "RustApplied", appliedRustStacks)
			end
		end
	end

	DataManager.SyncAttributes(player)
	AnalyticsTracker.StartPlayerSession(player)
	-- V2 enroll / Profile_Ready (multi-session funnel; veterans skipped — no fabricated history)
	AnalyticsTracker.OnProfileReady(player, loadedProfile)

	-- Soft launch: rebuild world pieces so overnight mutations are visible
	if mutatedLane then
		local rebuildBindable = ServerScriptService:FindFirstChild("RequestLaneRebuild") :: BindableEvent?
		if rebuildBindable then
			task.defer(function()
				if player.Parent then
					rebuildBindable:Fire(player)
				end
			end)
		end
	end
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

-- Coalesce high-frequency progress (mining/gym) into a short delayed save
local pendingSoonSaveToken: { [number]: number } = {}
function DataManager.RequestSaveSoon(player: Player, delaySeconds: number?)
	if not player or not player.Parent then
		return
	end
	local uid = player.UserId
	local waitSec = math.clamp(tonumber(delaySeconds) or 2.5, 0.5, 15)
	local token = (pendingSoonSaveToken[uid] or 0) + 1
	pendingSoonSaveToken[uid] = token
	task.delay(waitSec, function()
		if pendingSoonSaveToken[uid] ~= token then
			return
		end
		pendingSoonSaveToken[uid] = nil
		if not player.Parent then
			return
		end
		if DataManager.IsProfileBusy(player) then
			-- Still busy — nudge again shortly
			DataManager.RequestSaveSoon(player, 2)
			return
		end
		DataManager.SaveProfileNow(player)
	end)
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
	local total = #remainingIds
	if total == 0 then
		return
	end
	local finished = 0
	for _, userId in ipairs(remainingIds) do
		task.spawn(function()
			saveByUserId(userId, true)
			finished += 1
		end)
	end
	-- Roblox BindToClose ~30s budget — parallel flush with hard stop
	local deadline = os.clock() + 25
	while finished < total and os.clock() < deadline do
		task.wait(0.05)
	end
	if finished < total then
		warn(("[DataManager] BindToClose timed out — saved %d/%d profiles"):format(finished, total))
	end
end)

return DataManager
