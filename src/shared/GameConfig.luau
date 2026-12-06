--!strict
local GameConfig = {}

GameConfig.Mining = {
	SwingCooldown = 0.35,
	MaxReach = 14,
	BaseDamage = 10,
	UpperDamageScale = 0.4,
	Nodes = {
		IronRock = {
			Ore = "Iron",
			MaxHP = 30,
			BaseYield = 2,
			RespawnSeconds = 4,
			MinUpperStat = 0,
		},
		TitaniumRock = {
			Ore = "Titanium",
			MaxHP = 60,
			BaseYield = 2,
			RespawnSeconds = 6,
			MinUpperStat = 15,
		},
		ObsidianRock = {
			Ore = "Obsidian",
			MaxHP = 100,
			BaseYield = 2,
			RespawnSeconds = 8,
			MinUpperStat = 30,
		},
	},
	IronRock = { Ore = "Iron", MaxHP = 30, BaseYield = 2, RespawnSeconds = 4, MinUpperStat = 0 },
	TitaniumRock = { Ore = "Titanium", MaxHP = 60, BaseYield = 2, RespawnSeconds = 6, MinUpperStat = 15 },
	ObsidianRock = { Ore = "Obsidian", MaxHP = 100, BaseYield = 2, RespawnSeconds = 8, MinUpperStat = 30 },
}

-- Expanded Material Registry (Mined, Scavenged, Elemental, Event-Dropped)
-- Canonical inventory: profile.Materials[materialId] (Iron/Ti/Obs mirrored to profile.Ores).
GameConfig.Materials = {
	Iron = { Label = "Iron", Tier = 1, Source = "Quarry" },
	Titanium = { Label = "Titanium", Tier = 2, Source = "Quarry" },
	Obsidian = { Label = "Obsidian", Tier = 3, Source = "Quarry" },
	Hardwood = { Label = "Hardwood", Tier = 1, Source = "PerimeterTrees" },
	ScrapGears = { Label = "Scrap Gears", Tier = 2, Source = "MapCrates" },
	MagmaCore = { Label = "Magma Core", Tier = 3, Source = "LavaVent" },
	FrostCrystal = { Label = "Frost Crystal", Tier = 3, Source = "GlacierPeak" },
	AetherShard = { Label = "Aether Shard", Tier = 4, Source = "MeteorEvent" },
}

-- MiningService reads ore defs from GameConfig.Ores (MaxHP / MinUpperStat / BaseYield / RespawnSeconds)
-- Includes scavenged / elemental mats so MineNode OreType grants the full Materials registry.
GameConfig.Ores = {
	Iron = { MaxHP = 30, BaseYield = 2, RespawnSeconds = 4, MinUpperStat = 0 },
	Titanium = { MaxHP = 60, BaseYield = 2, RespawnSeconds = 6, MinUpperStat = 15 },
	Obsidian = { MaxHP = 100, BaseYield = 2, RespawnSeconds = 8, MinUpperStat = 30 },
	Hardwood = { MaxHP = 22, BaseYield = 2, RespawnSeconds = 5, MinUpperStat = 0 },
	ScrapGears = { MaxHP = 40, BaseYield = 1, RespawnSeconds = 7, MinUpperStat = 10 },
	MagmaCore = { MaxHP = 85, BaseYield = 1, RespawnSeconds = 11, MinUpperStat = 25 },
	FrostCrystal = { MaxHP = 75, BaseYield = 1, RespawnSeconds = 10, MinUpperStat = 20 },
	AetherShard = { MaxHP = 55, BaseYield = 1, RespawnSeconds = 14, MinUpperStat = 0 },
}

GameConfig.NodeMutations = {
	Standard = { Name = "Standard", YieldMultiplier = 1.0, Weight = 75, Color = Color3.fromRGB(200, 205, 215) },
	Rich = { Name = "Rich Vein", YieldMultiplier = 1.5, Weight = 15, Color = Color3.fromRGB(255, 200, 75) },
	Crystal = { Name = "Crystal", YieldMultiplier = 2.0, Weight = 8, Color = Color3.fromRGB(95, 225, 255) },
	Overcharged = { Name = "Overcharged", YieldMultiplier = 3.0, Weight = 2, Color = Color3.fromRGB(190, 105, 255) },
}

-- Aliases for MiningService rollMutation() names
GameConfig.NodeMutations.Normal = GameConfig.NodeMutations.Standard
GameConfig.NodeMutations.Gold = GameConfig.NodeMutations.Rich
GameConfig.NodeMutations.Supercharged = GameConfig.NodeMutations.Overcharged

-- Rare Mutated Ore Variants (catalog; piece placement still uses GameConfig.Mutations + RollMutation)
GameConfig.OreMutations = {
	Molten = { Label = "Molten", Chance = 0.06, RoyaltyMultiplier = 1.5 },
	Prismatic = { Label = "Prismatic", Chance = 0.025, RoyaltyMultiplier = 2.0 },
	VoidTouched = { Label = "Void-Touched", Chance = 0.01, RoyaltyMultiplier = 3.0 },
}

GameConfig.GymEquipment = {
	AnvilDumbbells = {
		DisplayName = "Anvil Dumbbells",
		Stat = "Upper",
		GainPerRep = 5,
		XPPerRep = 5,
		Cost = { Iron = 8 },
		AbilityUnlock = { Ability = "HeavyPush", RequiredStat = 25 },
	},
	PistonSquatRack = {
		DisplayName = "Piston Squat Rack",
		Stat = "Lower",
		GainPerRep = 5,
		XPPerRep = 5,
		Cost = { Iron = 12, Titanium = 2 },
		AbilityUnlock = { Ability = "HighJump", RequiredStat = 25 },
	},
	TurbineTreadmill = {
		DisplayName = "Turbine Treadmill",
		Stat = "Cardio",
		GainPerRep = 5,
		XPPerRep = 5,
		Cost = { Iron = 10, Titanium = 4 },
		AbilityUnlock = { Ability = "AirDash", RequiredStat = 25 },
	},
}

GameConfig.Equipment = GameConfig.GymEquipment

GameConfig.AbilityThresholds = {
	HeavyPush = { Stat = "Upper", Required = 25 },
	HighJump = { Stat = "Lower", Required = 25 },
	AirDash = { Stat = "Cardio", Required = 25 },
}

-- Placement keys used by ObbyService / client hotkeys (stable IDs)
GameConfig.ObbyPieces = {
	StoneBlock = {
		Label = "Stone Block",
		Category = "Starter",
		Cost = { Iron = 2 },
		RequiredAbility = nil,
		RequiredObbyCapTier = 1,
		Unbuyable = false,
	},
	HeavyPushGate = {
		Label = "Iron Gate",
		Category = "Starter",
		Cost = { Iron = 6, Titanium = 1 },
		RequiredAbility = "HeavyPush",
		RequiredObbyCapTier = 1,
		Unbuyable = false,
	},
	HighLedge = {
		Label = "Narrow Ledge",
		Category = "Starter",
		Cost = { Titanium = 3 },
		RequiredAbility = "HighJump",
		RequiredObbyCapTier = 1,
		Unbuyable = false,
	},
	DashGap = {
		Label = "Dash Gap",
		Category = "Starter",
		Cost = { Titanium = 4, Obsidian = 1 },
		RequiredAbility = "AirDash",
		RequiredObbyCapTier = 1,
		Unbuyable = false,
	},
	BouncePad = {
		Label = "Bounce Pad",
		Category = "Starter",
		Cost = { Titanium = 2, Obsidian = 1 },
		RequiredAbility = nil,
		RequiredObbyCapTier = 1,
		Unbuyable = false,
	},
	SpeedStrip = {
		Label = "Speed Strip",
		Category = "Starter",
		Cost = { Iron = 3, Titanium = 2 },
		RequiredAbility = nil,
		RequiredObbyCapTier = 1,
		Unbuyable = false,
	},
	GoldenTrophyRing = {
		Label = "Golden Trophy Ring",
		Category = "Merchant",
		Cost = { Titanium = 5, Obsidian = 3 },
		RequiredAbility = nil,
		RequiredObbyCapTier = 1,
		MerchantExclusive = true,
		TrophyMultiplier = 2.0,
		Unbuyable = false,
	},

	-- Tier 2 Dynamic & Vertical
	SweeperBeam = {
		Label = "Spinning Sweeper",
		Category = "Dynamic",
		Cost = { Iron = 6, ScrapGears = 2 },
		RequiredAbility = nil,
		RequiredObbyCapTier = 2,
		Unbuyable = false,
	},
	ConveyorBridge = {
		Label = "Conveyor Bridge",
		Category = "Dynamic",
		Cost = { Iron = 5, Hardwood = 4 },
		RequiredAbility = nil,
		RequiredObbyCapTier = 2,
		Unbuyable = false,
	},
	CollapsingMagma = {
		Label = "Collapsing Magma",
		Category = "Dynamic",
		Cost = { Obsidian = 3, MagmaCore = 1 },
		RequiredAbility = nil,
		RequiredObbyCapTier = 2,
		Unbuyable = false,
	},
	WindUpdraft = {
		Label = "Wind Updraft",
		Category = "Vertical",
		Cost = { Titanium = 4, AetherShard = 1 },
		RequiredAbility = nil,
		RequiredObbyCapTier = 3,
		Unbuyable = false,
		RequiresBlueprint = true,
	},

	-- Tier 3 Ability-Gated & Chaos
	BoulderPushGate = {
		Label = "Boulder Push-Gate",
		Category = "Ability",
		Cost = { Obsidian = 4, Iron = 6 },
		RequiredAbility = "HeavyPush",
		RequiredObbyCapTier = 3,
		Unbuyable = false,
	},
	GlacierSlalom = {
		Label = "Glacier Ice Slalom",
		Category = "Ability",
		Cost = { Titanium = 4, FrostCrystal = 2 },
		RequiredAbility = nil,
		RequiredObbyCapTier = 3,
		Unbuyable = false,
	},
	GravityInverter = {
		Label = "Gravity Inverter",
		Category = "Chaos",
		Cost = { AetherShard = 2, MagmaCore = 1 },
		RequiredAbility = nil,
		RequiredObbyCapTier = 4,
		Unbuyable = false,
		RequiresBlueprint = true,
	},

	-- Tier 4 Unbuyable Mastery (no Robux / merchant bypass)
	WraparoundWall = {
		Label = "Wraparound Wall",
		Category = "Mastery",
		Cost = { Obsidian = 5, ScrapGears = 3 },
		RequiredAbility = nil,
		RequiredObbyCapTier = 1,
		Unbuyable = true,
		UnlockRule = "ArchitectsTrialSummit",
	},
	HeadhitterArch = {
		Label = "Headhitter Arch",
		Category = "Mastery",
		Cost = { Obsidian = 6, FrostCrystal = 2 },
		RequiredAbility = nil,
		RequiredObbyCapTier = 1,
		Unbuyable = true,
		UnlockRule = "SkyIslandAnvil",
	},
	IllusionSplitBridge = {
		Label = "Illusion Split-Bridge",
		Category = "Mastery",
		Cost = { AetherShard = 2, Obsidian = 5 },
		RequiredAbility = nil,
		RequiredObbyCapTier = 1,
		Unbuyable = true,
		UnlockRule = "GuestCompletions_100",
		UnlockGuestCompletions = 100,
	},
}

-- Catalog aliases (design names → placement IDs)
GameConfig.ObstacleCatalog = {
	Stone = "StoneBlock",
	Gate = "HeavyPushGate",
	Ledge = "HighLedge",
	Bounce = "BouncePad",
	DashGap = "DashGap",
	SweeperBeam = "SweeperBeam",
	ConveyorBridge = "ConveyorBridge",
	CollapsingMagma = "CollapsingMagma",
	WindUpdraft = "WindUpdraft",
	BoulderPushGate = "BoulderPushGate",
	GlacierSlalom = "GlacierSlalom",
	GravityInverter = "GravityInverter",
	WraparoundWall = "WraparoundWall",
	HeadhitterArch = "HeadhitterArch",
	IllusionSplitBridge = "IllusionSplitBridge",
}

-- Time-Gated Ancient Forge Recipes (ForgeQueue jobs: { RecipeId, ReadyAt, Unbuyable })
GameConfig.ForgeRecipes = {
	WindUpdraftBlueprint = {
		Label = "Wind Updraft Blueprint",
		OutputPiece = "WindUpdraft",
		DurationSeconds = 1800,
		Inputs = { Titanium = 6, AetherShard = 1 },
		Unbuyable = false,
	},
	GravityInverterBlueprint = {
		Label = "Gravity Inverter Blueprint",
		OutputPiece = "GravityInverter",
		DurationSeconds = 7200,
		Inputs = { AetherShard = 2, MagmaCore = 2 },
		Unbuyable = false,
	},
	ChronoBootsRelic = {
		Label = "Chrono Boots Relic",
		OutputRelic = "ChronoBoots",
		DurationSeconds = 14400,
		Unbuyable = true,
		Inputs = { AetherShard = 3, FrostCrystal = 3, Obsidian = 8 },
	},
}

GameConfig.MasteryUnlocks = {
	TrialSummitEggId = "ArchitectsTrialSummit",
	EggPieceUnlocks = {
		ArchitectsTrialSummit = "WraparoundWall",
		SkyIslandAnvil = "HeadhitterArch",
	},
	GuestCompletionPieces = {
		IllusionSplitBridge = 100,
	},
}

GameConfig.Mutations = {
	Standard = { Name = "Standard", Multiplier = 1.0, Weight = 72, Color = nil },
	Molten = { Name = "Molten", Multiplier = 1.5, Weight = 18, Color = Color3.fromRGB(255, 95, 35) },
	Crystal = { Name = "Crystal", Multiplier = 2.5, Weight = 8, Color = Color3.fromRGB(95, 235, 255) },
	Void = { Name = "Void", Multiplier = 4.0, Weight = 2, Color = Color3.fromRGB(185, 75, 255) },
}

GameConfig.Merchant = {
	RotationSeconds = 300,
	Items = {
		{ Id = "BouncePad", Label = "Bounce Pad Blueprint", TrophyCost = 4, BaseStock = 3 },
		{ Id = "SpeedStrip", Label = "Speed Strip Blueprint", TrophyCost = 6, BaseStock = 2 },
		{ Id = "GoldenTrophyRing", Label = "Golden Trophy Ring (2x Payout)", TrophyCost = 12, BaseStock = 1 },
		{ Id = "VoidCrystalPack", Label = "Void Ore Cache (+5 Obs, +10 Ti)", TrophyCost = 10, BaseStock = 2 },
	},
}

GameConfig.ArenaEvents = {
	IntervalSeconds = 480,
	DurationSeconds = 90,
	Pool = {
		{ Id = "SolarFlare", Name = "SOLAR FLARE", Desc = "3x Mutation Chance & +50% Trophy Payouts!" },
		{ Id = "ZeroGravity", Name = "ZERO GRAVITY", Desc = "Low Gravity in the Obby Arena!" },
		{ Id = "DoubleOreStorm", Name = "METEOR ORE STORM", Desc = "2x Ore Drops in The Quarry!" },
		{ Id = "LowGravityMeteor", Name = "LOW GRAVITY METEOR", Desc = "Chaos low-g in the arena — Aether shards rain!" },
	},
}

GameConfig.ChaosEvents = {
	LowGravityMeteor = {
		DurationSeconds = 90,
		LiftFactor = 0.55, -- counteract 55% of gravity (~88/196 effective feel without mutating Workspace.Gravity)
		Name = "LOW GRAVITY METEOR",
		Desc = "Chaos low-g surge + Aether shard meteor rain!",
		MeteorRain = {
			IntervalSeconds = 7,
			Material = "AetherShard",
			Amount = 1,
			Chance = 0.55,
		},
	},
	TrophyFrenzy = {
		DurationSeconds = 300,
		TrophyMultiplier = 2.0,
		Name = "TROPHY FRENZY",
		Desc = "Server-wide 2x trophy payouts!",
	},
}

GameConfig.CourseVerification = {
	MinPieces = 5,
	TrophyBonus = 3,
}

-- Replace placeholder Ids (0) with live Roblox catalog IDs before publish.
-- Ids <= 1000 are treated as disabled so VIP/DoubleOre never bind to wrong assets.
GameConfig.StoreCatalog = {
	Gamepasses = {
		{
			Id = 0, -- ArchitectVip — set live gamepass id before publish
			Key = "ArchitectVip",
			Title = "Architect VIP",
			Subtitle = "+25% Trophies • +1 Forge Slot • Gold Marble Theme",
			PriceLabel = "349 R$",
			Icon = "rbxassetid://0",
			Accent = Color3.fromRGB(255, 204, 64),
		},
		{
			Id = 0, -- DoubleOre — set live gamepass id before publish
			Key = "DoubleOre",
			Title = "2x Ore & Materials",
			Subtitle = "Double quarry ores & scavenged drops permanently",
			PriceLabel = "249 R$",
			Icon = "rbxassetid://0",
			Accent = Color3.fromRGB(64, 214, 255),
		},
	},
	DevProducts = {
		{
			Id = 0, -- TrophyBundleSmall — set live developer product id before publish
			Key = "TrophyBundleSmall",
			Title = "+50 Trophy Crate",
			Subtitle = "Instant Trophy boost for gear & blueprints",
			PriceLabel = "49 R$",
			Icon = "rbxassetid://0",
			Accent = Color3.fromRGB(255, 188, 52),
		},
		{
			Id = 0, -- ChaosLowGravity
			Key = "ChaosLowGravity",
			Title = "Low-Gravity Meteor Chaos",
			Subtitle = "Server-wide 3m low gravity + meteor ore spawns",
			PriceLabel = "79 R$",
			Icon = "rbxassetid://0",
			Accent = Color3.fromRGB(178, 96, 255),
		},
		{
			Id = 0, -- ChaosTrophyFrenzy
			Key = "ChaosTrophyFrenzy",
			Title = "2x Trophy Frenzy (5m)",
			Subtitle = "Doubles Trophy payouts for the entire server",
			PriceLabel = "99 R$",
			Icon = "rbxassetid://0",
			Accent = Color3.fromRGB(255, 92, 118),
		},
		{
			Id = 0, -- InstantForgeFinish
			Key = "InstantForgeFinish",
			Title = "Instant Forge Finish",
			Subtitle = "Completes active standard forge timer immediately",
			PriceLabel = "29 R$",
			Icon = "rbxassetid://0",
			Accent = Color3.fromRGB(82, 235, 168),
		},
		{
			Id = 0, -- StarterArchitectPack (first 24 hours only) — set live developer product id before publish
			Key = "StarterArchitectPack",
			Title = "Starter Architect Pack",
			Subtitle = "250 Trophies + 1 Sweeper Blueprint + 60m 2x Ore",
			PriceLabel = "49 R$",
			Icon = "rbxassetid://0",
			Accent = Color3.fromRGB(255, 206, 68),
			First24HoursOnly = true,
		},
	},
}

-- Surface print & material themes applied to placed obby segments
GameConfig.BlockThemes = {
	Standard = {
		Material = Enum.Material.SmoothPlastic,
		TrimColor = Color3.fromRGB(72, 198, 255),
		PrintTexture = "", -- Optional rbxassetid:// tile print
	},
	ArchitectVip = {
		Material = Enum.Material.Marble,
		TrimColor = Color3.fromRGB(255, 208, 68),
		PrintTexture = "",
	},
}

local function buildIdMap(entries: { any }): { [string]: number }
	local map: { [string]: number } = {}
	for _, entry in ipairs(entries) do
		if type(entry) == "table" and type(entry.Key) == "string" and tonumber(entry.Id) then
			local id = math.floor(tonumber(entry.Id) :: number)
			-- Keep placeholder/disabled ids out of the live map (must be replaced before publish)
			if id > 1000 then
				map[entry.Key] = id
			end
		end
	end
	return map
end

function GameConfig.IsLiveCatalogId(id: number?): boolean
	return type(id) == "number" and id == id and id > 1000
end

GameConfig.Monetization = {
	Gamepasses = buildIdMap(GameConfig.StoreCatalog.Gamepasses),
	DevProducts = buildIdMap(GameConfig.StoreCatalog.DevProducts),
	ArchitectVipTrophyMultiplier = 1.25,
	DoubleOreMultiplier = 2.0,
	TrophyBundleAmount = 50,
	ChaosLowGravitySeconds = 180,
	ChaosTrophyFrenzySeconds = 300,
	StarterArchitectPack = {
		TrophyAmount = 250,
		BlueprintPiece = "SweeperBeam",
		BlueprintAmount = 1,
		DoubleOreSeconds = 3600, -- 60m personal 2x ore boost
		First24HoursOnly = true,
	},
}

function GameConfig.GetBlockTheme(themeKey: string?): any
	local key = if type(themeKey) == "string" and GameConfig.BlockThemes[themeKey] then themeKey else "Standard"
	return GameConfig.BlockThemes[key]
end

GameConfig.Offline = {
	MaxHours = 12,
	SecondsPerSimulatedRun = 90,
	BaseTrophiesPerRun = 1,
}

GameConfig.Upgrades = {
	PickaxeTier = {
		Name = "Pickaxe Mastery",
		MaxTier = 5,
		Costs = { [2] = 3, [3] = 8, [4] = 18, [5] = 35 },
		BonusOrePerTier = 1,
	},
	GymTier = {
		Name = "Gym Amplifier",
		MaxTier = 5,
		Costs = { [2] = 3, [3] = 8, [4] = 18, [5] = 35 },
		MultiplierPerTier = 0.25,
	},
	ObbyCapTier = {
		Name = "Architect Blueprint",
		MaxTier = 5,
		Costs = { [2] = 5, [3] = 12, [4] = 25, [5] = 45 },
		BaseMaxPieces = 20,
		PiecesPerTier = 5,
	},
}

GameConfig.Trails = {
	None = { Name = "No Trail", Cost = 0, Color = Color3.fromRGB(255, 255, 255) },
	Ember = { Name = "Ember Trail", Cost = 5, Color = Color3.fromRGB(255, 115, 45) },
	CyberBlue = { Name = "Cyber Surge", Cost = 12, Color = Color3.fromRGB(70, 205, 255) },
	ChampionGold = { Name = "Champion Aura", Cost = 30, Color = Color3.fromRGB(255, 215, 55) },
}

GameConfig.Rebirth = {
	RequiredTotalStats = 150,
	TrophyBonusPerRebirth = 0.5,
}

function GameConfig.GetMaterialIds(): { string }
	local ids = {}
	for materialId, _ in pairs(GameConfig.Materials) do
		table.insert(ids, materialId)
	end
	table.sort(ids)
	return ids
end

function GameConfig.CreateEmptyMaterialsBag(): { [string]: number }
	local materials: { [string]: number } = {}
	for materialId, _ in pairs(GameConfig.Materials) do
		materials[materialId] = 0
	end
	return materials
end

-- Back-compat alias
GameConfig.CreateEmptyOreBag = GameConfig.CreateEmptyMaterialsBag

function GameConfig.GetMaxObbyPieces(obbyCapTier: number): number
	local tier = math.clamp(obbyCapTier, 1, GameConfig.Upgrades.ObbyCapTier.MaxTier)
	return GameConfig.Upgrades.ObbyCapTier.BaseMaxPieces + (tier - 1) * GameConfig.Upgrades.ObbyCapTier.PiecesPerTier
end

function GameConfig.GetGymMultiplier(gymTier: number): number
	local tier = math.clamp(gymTier, 1, GameConfig.Upgrades.GymTier.MaxTier)
	return 1 + (tier - 1) * GameConfig.Upgrades.GymTier.MultiplierPerTier
end

function GameConfig.GetPickaxeBonus(pickaxeTier: number): number
	local tier = math.clamp(pickaxeTier, 1, GameConfig.Upgrades.PickaxeTier.MaxTier)
	return (tier - 1) * GameConfig.Upgrades.PickaxeTier.BonusOrePerTier
end

function GameConfig.GetRebirthTrophyMultiplier(rebirths: number): number
	return 1 + math.max(0, rebirths) * GameConfig.Rebirth.TrophyBonusPerRebirth
end

function GameConfig.ResolveObstacleId(catalogOrPieceId: string): string?
	if GameConfig.ObbyPieces[catalogOrPieceId] then
		return catalogOrPieceId
	end
	local mapped = GameConfig.ObstacleCatalog[catalogOrPieceId]
	if type(mapped) == "string" and GameConfig.ObbyPieces[mapped] then
		return mapped
	end
	return nil
end

function GameConfig.IsMasteryPieceUnlocked(profile: any, pieceId: string): boolean
	local pieceDef = GameConfig.ObbyPieces[pieceId]
	if not pieceDef or pieceDef.Unbuyable ~= true then
		return true
	end

	local unlocked = if type(profile) == "table" and type(profile.UnlockedMasteryPieces) == "table"
		then profile.UnlockedMasteryPieces
		else nil
	if unlocked and unlocked[pieceId] == true then
		return true
	end

	local rule = pieceDef.UnlockRule
	local eggs = if type(profile) == "table" and type(profile.FoundEasterEggs) == "table"
		then profile.FoundEasterEggs
		else nil

	-- UnlockRule may be an Easter egg id (ArchitectsTrialSummit / SkyIslandAnvil)
	if type(rule) == "string" and eggs and eggs[rule] == true then
		return true
	end
	if rule == "TrialSummit" then
		return eggs ~= nil and eggs[GameConfig.MasteryUnlocks.TrialSummitEggId] == true
	end

	if rule == "GuestCompletions_100" then
		local needed = tonumber(pieceDef.UnlockGuestCompletions) or 100
		local completions = if type(profile) == "table" then tonumber(profile.GuestCompletions) or 0 else 0
		return completions >= needed
	end

	return false
end

function GameConfig.RollMutation(isSolarFlare: boolean): string
	local roll = math.random(1, 100)
	if isSolarFlare then
		if roll <= 10 then
			return "Void"
		elseif roll <= 32 then
			return "Crystal"
		elseif roll <= 68 then
			return "Molten"
		end
		return "Standard"
	end

	if roll <= 2 then
		return "Void"
	elseif roll <= 10 then
		return "Crystal"
	elseif roll <= 28 then
		return "Molten"
	end
	return "Standard"
end

return GameConfig
