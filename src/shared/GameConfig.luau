--!strict
local GameConfig = {}

GameConfig.Mining = {
	SwingCooldown = 0.35,
	MaxReach = 14,
	BaseDamage = 10,
	UpperDamageScale = 0.4,
	-- Phase 10C weak-spot rhythm combos
	WeakSpotWindow = 1.4,
	MaxCombo = 5,
	ComboMutationBonusPerStack = 0.03, -- +3% lucky mutation chance per streak (max +15%)
	ComboPitchPerStack = 0.04,
	-- Studio rock names → OreType (stats live in GameConfig.Ores only)
	Nodes = {
		IronRock = "Iron",
		TitaniumRock = "Titanium",
		ObsidianRock = "Obsidian",
	},
}

-- Light Architect lore shown once when each egg/relic is claimed (no cutscenes)
GameConfig.ArchitectLore = {
	UnderBridgeTroll = "The Architect left scrap under the bridge — 'build low before you leap high.'",
	ArchitectsTrialSummit = "Summit note: 'A true course teaches the body that forged it.'",
	WaterfallCrystalShrine = "Crystal inscription: 'Patience mines what haste cannot.'",
	SkyIslandAnvil = "Anvil etching: 'Headroom is a design choice — and a dare.'",
	ScrapyardHiddenCache = "Stamped crate lid: 'Salvage is a forge — leave nothing that still turns.'",
}

-- Expanded Material Registry (Mined, Scavenged, Elemental, Event-Dropped)
-- Canonical inventory: profile.Materials[materialId] (Iron/Ti/Obs mirrored to profile.Ores).
GameConfig.Materials = {
	Iron = { Label = "Iron", Tier = 1, Source = "Quarry" },
	Titanium = { Label = "Titanium", Tier = 2, Source = "Quarry" },
	Obsidian = { Label = "Obsidian", Tier = 3, Source = "Quarry" },
	Hardwood = { Label = "Hardwood", Tier = 1, Source = "HardwoodGrove" },
	ScrapGears = { Label = "Scrap Gears", Tier = 2, Source = "ScrapYard" },
	MagmaCore = { Label = "Magma Core", Tier = 3, Source = "MagmaVentRidge" },
	FrostCrystal = { Label = "Frost Crystal", Tier = 3, Source = "GlacierOutcrop" },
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

-- Phase 12: GainPerRep=1 + Required≈75 ≈ 8–10 min continuous train at Gym T1
GameConfig.GymEquipment = {
	AnvilDumbbells = {
		DisplayName = "Anvil Dumbbells",
		Stat = "Upper",
		GainPerRep = 1,
		XPPerRep = 1,
		Cost = { Iron = 8 },
		AbilityUnlock = { Ability = "HeavyPush", RequiredStat = 75 },
	},
	PistonSquatRack = {
		DisplayName = "Piston Squat Rack",
		Stat = "Lower",
		GainPerRep = 1,
		XPPerRep = 1,
		Cost = { Iron = 12, Titanium = 2 },
		AbilityUnlock = { Ability = "HighJump", RequiredStat = 75 },
	},
	TurbineTreadmill = {
		DisplayName = "Turbine Treadmill",
		Stat = "Cardio",
		GainPerRep = 1,
		XPPerRep = 1,
		Cost = { Iron = 10, Titanium = 4 },
		AbilityUnlock = { Ability = "AirDash", RequiredStat = 75 },
	},
}

GameConfig.Equipment = GameConfig.GymEquipment

GameConfig.AbilityThresholds = {
	HeavyPush = { Stat = "Upper", Required = 75 },
	HighJump = { Stat = "Lower", Required = 75 },
	AirDash = { Stat = "Cardio", Required = 75 },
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
		-- Icon filled from GameConfig.Assets.ForgeRecipeIcons after paste
		Icon = "rbxassetid://0",
	},
	GravityInverterBlueprint = {
		Label = "Gravity Inverter Blueprint",
		OutputPiece = "GravityInverter",
		DurationSeconds = 7200,
		Inputs = { AetherShard = 2, MagmaCore = 2 },
		Unbuyable = false,
		Icon = "rbxassetid://0",
	},
	ChronoBootsRelic = {
		Label = "Chrono Boots Relic",
		OutputRelic = "ChronoBoots",
		DurationSeconds = 14400,
		Unbuyable = true,
		Inputs = { AetherShard = 3, FrostCrystal = 3, Obsidian = 8 },
		Icon = "rbxassetid://0",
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
		{ Id = "AetherShardPack", Label = "Aether Sliver (+1 Aether)", TrophyCost = 8, BaseStock = 2 },
	},
	-- Soft launch: weekly FeaturedPiece injects into slot 1 when not already in Items
	WeeklyFeaturedTrophyCost = 8,
	WeeklyFeaturedStock = 2,
}

-- Deterministic 3-slot merchant stock (server + client must match). Weekly featured locked to slot 1.
function GameConfig.GetActiveMerchantCatalog(rotationIdx: number, weeklyFeaturedPiece: string?): { any }
	local rot = math.max(0, math.floor(tonumber(rotationIdx) or 0))
	local rng = Random.new(rot * 7919 + 101)
	local pool = table.clone(GameConfig.Merchant.Items)
	for i = #pool, 2, -1 do
		local j = rng:NextInteger(1, i)
		pool[i], pool[j] = pool[j], pool[i]
	end

	local soft = if type(GameConfig.SoftLaunch) == "table" then GameConfig.SoftLaunch else nil
	local featured = if type(weeklyFeaturedPiece) == "string" then weeklyFeaturedPiece else ""
	local showWeekly = soft == nil or soft.ShowWeeklyMerchantStar ~= false
	if showWeekly and featured ~= "" then
		local weeklyEntry: any = nil
		local filtered: { any } = {}
		for _, item in ipairs(pool) do
			if type(item) == "table" and tostring(item.Id) == featured then
				weeklyEntry = item
			else
				table.insert(filtered, item)
			end
		end
		if not weeklyEntry then
			local pieceDef = GameConfig.ObbyPieces[featured]
			local label = if type(pieceDef) == "table" and type(pieceDef.Label) == "string"
				then (pieceDef.Label .. " Blueprint")
				else (featured .. " Blueprint")
			weeklyEntry = {
				Id = featured,
				Label = label,
				TrophyCost = math.max(1, math.floor(tonumber(GameConfig.Merchant.WeeklyFeaturedTrophyCost) or 8)),
				BaseStock = math.max(1, math.floor(tonumber(GameConfig.Merchant.WeeklyFeaturedStock) or 2)),
			}
		end
		local slots: { any } = { weeklyEntry }
		for _, item in ipairs(filtered) do
			if #slots >= 3 then
				break
			end
			table.insert(slots, item)
		end
		return slots
	end

	return { pool[1], pool[2], pool[3] }
end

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

-- Phase 10C: guest beats builder VerifiedBestTime
GameConfig.VerifiedBounty = {
	ChallengerTrophies = 5,
	CreatorTrophies = 3,
	ClaimCooldownSeconds = 300, -- anti-farm per runner→owner pair
}

-- Lane build layout (client ghost preview + server placement must match)
-- Lanes sit north of HubPlaza and run +Z so they never enter Gym/Quarry AABBs.
GameConfig.ObbyLayout = {
	PieceSpacingZ = 16,
	-- Vertical step for Up / Down turns (also advances forward one spacing)
	PieceSpacingY = 8,
	-- Plot corridor so Left/Right cannot invade neighbor lanes (LaneSpacingX=28)
	PlotHalfX = 12,
	PlotMaxDepth = 720,
	PlotMaxHeight = 72,
	PlotMinHeight = -16,
	QuarryCenter = Vector3.new(-110, 0, -40),
	GymCenter = Vector3.new(110, 0, -40),
	ZoneHalfExtent = 30, -- studs from zone center (floor 56 + curb)
	-- Parallel lane starts (north of 68-stud plaza). Keep X in (-48..72) to clear gym [80..140].
	LaneOriginBase = Vector3.new(-48, 1, 50),
	LaneSpacingX = 28,
	LaneColumns = 5,
	-- Extra row gap ≈ max plot length (40 pieces * 16) + buffer when columns wrap
	LaneRowSpacingZ = 720,
	-- +1 = pieces place toward +Z from start pad; -1 = legacy -Z
	LaneRunSign = 1,
}

function GameConfig.GetLaneOrigin(laneIndex: number): Vector3
	local layout = GameConfig.ObbyLayout
	local idx = math.max(0, math.floor(tonumber(laneIndex) or 0))
	local base = if typeof(layout.LaneOriginBase) == "Vector3" then layout.LaneOriginBase else Vector3.new(-48, 1, 50)
	local spacingX = math.max(12, tonumber(layout.LaneSpacingX) or 28)
	local cols = math.max(1, math.floor(tonumber(layout.LaneColumns) or 5))
	local rowGap = math.max(64, tonumber(layout.LaneRowSpacingZ) or 720)
	local col = idx % cols
	local row = math.floor(idx / cols)
	return Vector3.new(base.X + col * spacingX, base.Y, base.Z + row * rowGap)
end

function GameConfig.GetLaneRunSign(): number
	local sign = tonumber(GameConfig.ObbyLayout.LaneRunSign) or 1
	return if sign < 0 then -1 else 1
end

function GameConfig.LaneOriginOverlapsGym(origin: Vector3, plotLength: number?): boolean
	local layout = GameConfig.ObbyLayout
	local gym = if typeof(layout.GymCenter) == "Vector3" then layout.GymCenter else Vector3.new(110, 0, -40)
	local half = (tonumber(layout.ZoneHalfExtent) or 30) + 8
	local run = GameConfig.GetLaneRunSign()
	local length = math.max(16, tonumber(plotLength) or ((tonumber(layout.PieceSpacingZ) or 16) * 24))
	local endZ = origin.Z + run * length
	local minZ = math.min(origin.Z, endZ)
	local maxZ = math.max(origin.Z, endZ)
	local gymMinX, gymMaxX = gym.X - half, gym.X + half
	local gymMinZ, gymMaxZ = gym.Z - half, gym.Z + half
	local overlapX = origin.X >= gymMinX and origin.X <= gymMaxX
	local overlapZ = maxZ >= gymMinZ and minZ <= gymMaxZ
	return overlapX and overlapZ
end

-- Live Creator Hub catalog IDs. Add only products that are published and purchasable.
GameConfig.StoreCatalog = {
	Gamepasses = {
		{
			Id = 2107635423,
			Key = "ExpandedPlot",
			Title = "Expanded Obby Plot",
			Subtitle = "Expand your build area and raise your piece cap",
			PriceLabel = "249 R$",
			-- TODO: rbxassetid://... Paste the uploaded Expanded Plot icon ID.
			Icon = "rbxassetid://105356091135278",
			Accent = Color3.fromRGB(100, 195, 255),
		},
		{
			Id = 2105541906,
			Key = "DoubleOres",
			Title = "2x Quarry Ores",
			Subtitle = "Double quarry ores & scavenged drops permanently",
			PriceLabel = "299 R$",
			-- TODO: rbxassetid://... Paste the uploaded Double Ores icon ID.
			Icon = "rbxassetid://82038624114237",
			Accent = Color3.fromRGB(64, 214, 255),
		},
		{
			Id = 2108751322,
			Key = "VIPArchitect",
			Title = "VIP Architect",
			Subtitle = "+25% creator royalties, VIP block theme & forge slot",
			PriceLabel = "399 R$",
			-- TODO: rbxassetid://... Paste the uploaded VIP Architect icon ID.
			Icon = "rbxassetid://81634455860919",
			Accent = Color3.fromRGB(255, 204, 64),
		},
	},
	DevProducts = {
		{
			Id = 3740806415,
			Key = "StarterOrePack",
			Title = "Starter Ore Pack",
			Subtitle = "50 Iron, 15 Titanium & 5 Obsidian",
			PriceLabel = "49 R$",
			-- TODO: rbxassetid://... Paste the uploaded Starter Ore Pack icon ID.
			Icon = "rbxassetid://87260867692996",
			Accent = Color3.fromRGB(255, 206, 68),
		},
		{
			Id = 3740805725,
			Key = "InstantForge",
			Title = "Instant Forge Finish",
			Subtitle = "Finish an active standard forge timer immediately",
			PriceLabel = "30 R$",
			-- TODO: rbxassetid://... Paste the uploaded Instant Forge icon ID.
			Icon = "rbxassetid://137177023883663",
			Accent = Color3.fromRGB(82, 235, 168),
		},
		{
			Id = 3741439869,
			Key = "TrophyFrenzyWindow",
			Title = "Trophy Frenzy (5 min)",
			Subtitle = "Start a server-wide 2x trophy chaos window",
			PriceLabel = "99 R$",
			Icon = "rbxassetid://131885403959056",
			Accent = Color3.fromRGB(255, 196, 64),
		},
		{
			Id = 3741439173,
			Key = "LowGravityMeteorWindow",
			Title = "Low-G Meteor (90s)",
			Subtitle = "Trigger chaos low-g + Aether meteor rain",
			PriceLabel = "79 R$",
			Icon = "rbxassetid://100949117847976",
			Accent = Color3.fromRGB(150, 120, 255),
		},
	},
}

-- Surface print & material themes applied to placed obby segments
GameConfig.BlockThemes = {
	Standard = {
		Material = Enum.Material.SmoothPlastic,
		TrimColor = Color3.fromRGB(72, 198, 255),
		-- Wired: Map Material/StandardBlockGrid.png
		PrintTexture = "rbxassetid://113421050140780",
	},
	VIPArchitect = {
		Material = Enum.Material.Marble,
		TrimColor = Color3.fromRGB(255, 208, 68),
		-- Wired: Map Material/VIPGoldMarble.png
		PrintTexture = "rbxassetid://78531415039663",
	},
}

-- Non-VFX uploaded assets (sky / SFX / music / icons / map prints). Local: ~/Desktop/rblxai-images/
GameConfig.Assets = {
	Sky = {
		VibrantDay = {
			SkyboxBk = "rbxassetid://74897052013329",
			SkyboxDn = "rbxassetid://100903854156939",
			SkyboxFt = "rbxassetid://81211383674704",
			SkyboxLf = "rbxassetid://122367084204423",
			SkyboxRt = "rbxassetid://73721425163057",
			SkyboxUp = "rbxassetid://96448069865823",
		},
		MeteorChaos = {
			SkyboxBk = "rbxassetid://85741871108301",
			SkyboxDn = "rbxassetid://124377137789527",
			SkyboxFt = "rbxassetid://73046030568651",
			SkyboxLf = "rbxassetid://101854206438215",
			SkyboxRt = "rbxassetid://103183569854192",
			SkyboxUp = "rbxassetid://132989507812008",
		},
	},
	SFX = {
		MineHit = "rbxassetid://124854421472802",
		MutationChime = "rbxassetid://109989262857431",
		CourseClear = "rbxassetid://133709450138621",
		ObbyPlacement = "rbxassetid://137318736970498",
		EasterEgg = "rbxassetid://90608163689068",
		Fail = "rbxassetid://138498271882776",
		AnvilHammer = "rbxassetid://127411504543171",
		BounceSpring = "rbxassetid://113816025440542",
	},
	Music = {
		HubLoop = "rbxassetid://100061391613430",
		ImpossibleTower = "rbxassetid://120480573337990",
	},
	ForgeRecipeIcons = {
		WindUpdraftBlueprint = "rbxassetid://130802753674931",
		GravityInverterBlueprint = "rbxassetid://126753233879980",
		ChronoBootsRelic = "rbxassetid://111914742586706",
	},
	MapTextures = {
		HazardCaution = "rbxassetid://137113713840399",
		HubSandstoneTile = "rbxassetid://130623744938724",
		MeadowStylizedGrass = "rbxassetid://111730978316777",
		QuarryEmberRock = "rbxassetid://82620979101045",
	},
	QuarryIcons = {
		Iron = "rbxassetid://134062500376093",
		Titanium = "rbxassetid://100413500168475",
		Obsidian = "rbxassetid://106429973131522",
		MagmaCore = "rbxassetid://135626255620257",
		FrostCrystal = "rbxassetid://133698003290321",
		AetherShard = "rbxassetid://124757855799185",
	},
	Hud = {
		TrophyBadge = "rbxassetid://92907396079522",
		VerifiedArchitectBadge = "rbxassetid://92099412528331",
	},
	-- Creator Hub listing + in-game brand:
	-- GameLogo = ReplicatedFirst loading/splash (LoadingSplash.client.luau)
	-- AssetIcon = Creator Hub / Studio experience icon (square tile)
	-- Thumbnails = experience page gallery (+ chaos shop product icons where wired)
	Branding = {
		GameLogo = "rbxassetid://128001715643016",
		AssetIcon = "rbxassetid://139224992147229",
		Thumbnails = {
			"rbxassetid://131885403959056",
			"rbxassetid://100949117847976",
			"rbxassetid://137272866175746",
		},
	},
	-- Studio folders under ReplicatedStorage.VFX (drop rblxai PlayVFX packs here)
	VFX = {
		MoltenOreBurst = "MoltenOreBurst", -- ore break / crit burst (player)
		CourseClearFountain = "CourseClearFountain", -- own/guest clear (player)
		SkyfallMeteor = "SkyfallMeteor", -- LowGravityMeteor / MeteorChaos arena (world+player)
		WindUpdraftVortex = "WindUpdraftVortex", -- WindUpdraft piece / updraft touch (player)
		TrailSummitPortal = "TrailSummitPortal", -- trail equip / summit egg (player)
	},
	-- Pasted Creator Hub Image / Mesh IDs for rblxai PlayVFX StringValue slots (numeric only)
	VFXAssetIds = {
		WindUpdraftVortex = {
			["mesh-ring"] = "88511728067253",
			["mesh-spiral"] = "130081613421113",
			["star4"] = "84284761986869",
			["streak-soft"] = "93440922973361",
			-- Zip was incomplete for custom wind plates; map uploaded Default images here
			["custom-wind-band"] = "135702138064724",
			["custom-wind-wisp"] = "79215962467146",
			["custom-gust-curl"] = "93440922973361", -- reuse streak-soft until a dedicated upload exists
		},
		TrailSummitPortal = {
			["shockwave"] = "78065925770421",
			["mesh-swirl"] = "103724309649729",
			["glow-core"] = "71193273724245",
			["spark"] = "131159039659909",
			["beam-core"] = "110074547098302",
			["dot"] = "125157569011818",
			-- Incomplete custom plates: Default + sensible reuse
			["custom-portal-void"] = "88323171715191",
			["custom-vortex-arms"] = "110074547098302", -- beam-core
			["custom-energy-ribbon"] = "110074547098302", -- beam-core
			["custom-rune-ring"] = "71193273724245", -- glow-core
			["custom-rune-glyphs"] = "131159039659909", -- spark
		},
	},
}

function GameConfig.IsLiveAssetId(assetId: string?): boolean
	if type(assetId) ~= "string" or assetId == "" or assetId == "rbxassetid://0" then
		return false
	end
	local numeric = string.match(assetId, "^rbxassetid://(%d+)$")
	return numeric ~= nil and tonumber(numeric) ~= nil and tonumber(numeric) :: number > 0
end

-- Keep recipe Icon fields mirrored to Assets so Shop UI can read either path
do
	local icons = GameConfig.Assets.ForgeRecipeIcons
	for recipeId, recipe in pairs(GameConfig.ForgeRecipes) do
		if type(recipe) == "table" and type(icons[recipeId]) == "string" then
			recipe.Icon = icons[recipeId]
		end
	end
end

local function buildIdMap(entries: { any }): { [string]: number }
	local map: { [string]: number } = {}
	for _, entry in ipairs(entries) do
		if type(entry) == "table" and type(entry.Key) == "string" and tonumber(entry.Id) then
			local id = math.floor(tonumber(entry.Id) :: number)
			-- Keep placeholder IDs out of the live map.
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
	VIPArchitectRoyaltyMultiplier = 1.25,
	DoubleOreMultiplier = 2.0,
	ExpandedPlotPieces = 20,
	StarterOrePack = {
		Ores = { Iron = 50, Titanium = 15, Obsidian = 5 },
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
	-- Chance each Standard piece mutates while owner is away (per login accrual)
	IdleMutationChancePerPiece = 0.1,
	MaxIdleMutationsPerLogin = 3,
	MinSeconds = 120,
	-- First return teaches the fantasy a bit sooner + guarantees at least one glow
	FirstOfflineMinSeconds = 90,
	GuaranteeFirstMutation = true,
}

-- Retention beats: first own-lane clear + first "lane grew while away"
GameConfig.FirstMoments = {
	StarterClearTrophies = 10,
}

-- Temporary warm-up after long absence (never deletes Stats — session rust only until cleared)
GameConfig.Rust = {
	Enabled = true,
	-- Must finish FTUE before rust can apply (don't punish brand-new players)
	MinFtueStep = 5,
	MinOfflineSeconds = 30 * 60, -- 30 minutes away
	SecondsPerStack = 60 * 60, -- +1 stack per hour away
	MaxStacks = 3,
	-- Negligible: 8%/stack mine damage, 12%/stack train XP (max ~24% / ~36%)
	MineDamagePenaltyPerStack = 0.08,
	TrainGainPenaltyPerStack = 0.12,
	GymRepsToClear = 3, -- any gym reps shake it off; own-lane clear also clears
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
	-- Soft-cap: full bonus through SoftCapRebirths, then SoftCapBonusPerRebirth after
	SoftCapRebirths = 8,
	SoftCapBonusPerRebirth = 0.15,
	-- Keep the first N lane pieces after soft rebirth (identity continuity)
	KeepFirstPieces = 5,
}

GameConfig.DailyChallenge = {
	-- Rotates FeaturedLanes.Presets index by UTC day
	NamePrefix = "Daily Challenge",
}

-- Soft launch: feature flags + publish readiness (SoftLaunchGuard.server.luau)
GameConfig.SoftLaunch = {
	Enabled = true,
	-- When true, SoftLaunchReady stays false until all StoreCatalog Ids are live (>1000)
	RequireLiveProducts = false,
	-- Hide Id<=1000 Robux rows from Shop UI (still warn via SoftLaunchGuard)
	HideUnpublishedProducts = true,
	ShowWeeklyMerchantStar = true,
	RebuildLaneAfterOfflineMutations = true,
}

-- Phase 12 Saturday Update Gift: once per UTC week (rotating small drip)
GameConfig.WeeklyUpdateGift = {
	-- Lua os.date("*t").wday: Sunday=1 … Saturday=7. Soft prefer Saturday; claimable all week.
	PreferWeekday = 7,
	Rewards = {
		{ Kind = "Blueprint", Id = "SpeedStrip", Amount = 1, Label = "Speed Strip Blueprint" },
		{ Kind = "Material", Id = "AetherShard", Amount = 1, Label = "+1 Aether Shard" },
		{ Kind = "Trophies", Amount = 5, Label = "+5 Trophies" },
		{ Kind = "Trail", Id = "Ember", Label = "Ember Trail unlock" },
		{ Kind = "Blueprint", Id = "BouncePad", Amount = 1, Label = "Bounce Pad Blueprint" },
		{ Kind = "Material", Id = "MagmaCore", Amount = 1, Label = "+1 Magma Core" },
		{ Kind = "Trophies", Amount = 3, Label = "+3 Trophies" },
	},
}

function GameConfig.GetUtcWeekIndex(unixNow: number?): number
	local now = math.max(0, math.floor(tonumber(unixNow) or os.time()))
	return math.floor(now / (86400 * 7))
end

function GameConfig.GetWeeklyUpdateGiftReward(weekIndex: number?): any
	local cfg = GameConfig.WeeklyUpdateGift
	local rewards = if type(cfg) == "table" then cfg.Rewards else nil
	if type(rewards) ~= "table" or #rewards == 0 then
		return nil
	end
	local week = math.max(0, math.floor(tonumber(weekIndex) or GameConfig.GetUtcWeekIndex()))
	local idx = (week % #rewards) + 1
	return rewards[idx]
end

GameConfig.FriendDailyQuest = {
	TrophyReward = 5,
	-- UTC day stamp stored on profile.LastFriendQuestDayUtc
}

-- Phase 13 live ops: weekly arena theme + featured piece of the week
GameConfig.WeeklyOps = {
	Themes = {
		{ Id = "EmberWeek", ArenaPrefer = "SolarFlare", FeaturedPiece = "CollapsingMagma", Label = "Ember Week" },
		{ Id = "FrostWeek", ArenaPrefer = "ZeroGravity", FeaturedPiece = "GlacierSlalom", Label = "Frost Week" },
		{ Id = "VoidWeek", ArenaPrefer = "LowGravityMeteor", FeaturedPiece = "GravityInverter", Label = "Void Week" },
		{ Id = "SpeedWeek", ArenaPrefer = "DoubleOreStorm", FeaturedPiece = "SpeedStrip", Label = "Speed Week" },
	},
}

function GameConfig.GetWeeklyOpsTheme(): any
	local themes = GameConfig.WeeklyOps.Themes
	if type(themes) ~= "table" or #themes == 0 then
		return nil
	end
	local weekIndex = math.floor(os.time() / (86400 * 7))
	local idx = (weekIndex % #themes) + 1
	return themes[idx]
end

function GameConfig.EstimateLaneDifficulty(segments: { any }): string
	local count = if type(segments) == "table" then #segments else 0
	if count <= 0 then
		return "Empty"
	end
	local abilityGates = 0
	local chaosOrMastery = 0
	for _, seg in ipairs(segments) do
		local pieceId = if type(seg) == "table" then tostring(seg.Type or "") else tostring(seg)
		local resolved = GameConfig.ResolveObstacleId(pieceId) or pieceId
		local def = GameConfig.ObbyPieces[resolved]
		if def then
			if type(def.RequiredAbility) == "string" then
				abilityGates += 1
			end
			if def.Category == "Chaos" or def.Category == "Mastery" or def.Unbuyable == true then
				chaosOrMastery += 1
			end
		end
		local mut = if type(seg) == "table" and type(seg.Mutation) == "string" then seg.Mutation else "Standard"
		if mut == "Void" or mut == "Crystal" then
			chaosOrMastery += 1
		end
	end
	if count >= 8 or chaosOrMastery >= 2 or abilityGates >= 3 then
		return "Hard"
	elseif count >= 4 or abilityGates >= 1 or chaosOrMastery >= 1 then
		return "Medium"
	end
	return "Easy"
end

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

function GameConfig.GetMaxObbyPieces(obbyCapTier: number, hasExpandedPlot: boolean?): number
	local tier = math.clamp(obbyCapTier, 1, GameConfig.Upgrades.ObbyCapTier.MaxTier)
	local baseMax = GameConfig.Upgrades.ObbyCapTier.BaseMaxPieces + (tier - 1) * GameConfig.Upgrades.ObbyCapTier.PiecesPerTier
	return baseMax + (if hasExpandedPlot then GameConfig.Monetization.ExpandedPlotPieces else 0)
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
	local r = math.max(0, math.floor(tonumber(rebirths) or 0))
	local fullBonus = tonumber(GameConfig.Rebirth.TrophyBonusPerRebirth) or 0.5
	local softCap = math.max(0, math.floor(tonumber(GameConfig.Rebirth.SoftCapRebirths) or 8))
	local softBonus = tonumber(GameConfig.Rebirth.SoftCapBonusPerRebirth) or 0.15
	if r <= softCap then
		return 1 + r * fullBonus
	end
	return 1 + softCap * fullBonus + (r - softCap) * softBonus
end

function GameConfig.GetDailyChallengePresetIndex(presetCount: number): number
	local n = math.max(1, math.floor(tonumber(presetCount) or 1))
	local dayIndex = math.floor(os.time() / 86400)
	return (dayIndex % n) + 1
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
