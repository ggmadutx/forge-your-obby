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

--[[
	Prestige relics — permanent identity rewards for hard paths.
	Eggs / charges grant these; ChronoBoots remains forge-craftable.
]]
GameConfig.PrestigeRelics = {
	ChronoBoots = {
		Label = "Chrono Boots",
		Source = "Forge",
		Effects = { AirDashSpeedMult = 1.22, AirDashLiftBonus = 8 },
	},
	SummitHammer = {
		Label = "Forgehammer of the Summit",
		Source = "ArchitectsTrialSummit",
		Effects = {
			HeavyPushCooldownMult = 0.6,
			PushReachBonus = 5,
		},
	},
	EmbercorePickaxe = {
		Label = "Embercore Pickaxe",
		Source = "SkyIslandAnvil",
		Effects = {
			MineDamageMult = 1.4,
			OreDamageBonus = { Obsidian = 0.28, MagmaCore = 0.4 },
			MoltenProcBonus = 0.1,
			ExtraYieldChance = 0.15,
		},
	},
	VoidMaul = {
		Label = "Void Maul",
		Source = "PrestigeCharges",
		Effects = {
			MineDamageMult = 1.22,
			VoidProcBonus = 0.08,
			BraceDurationBonus = 0.55,
			AirDashCooldownMult = 0.82,
		},
	},
	GlacierChisel = {
		Label = "Glacier Chisel",
		Source = "WaterfallCrystalShrine",
		Effects = {
			FrostYieldBonus = 1,
			IceGripPassiveBoost = true,
			MineDamageMult = 1.12,
		},
	},
}

-- Charge sink toward Void Maul (verified clears, chaos, guest milestones)
GameConfig.PrestigeProgress = {
	VoidMaulChargesRequired = 15,
	ChargesOnVerifiedClear = 2,
	ChargesOnHardLaneClear = 1, -- lane with ≥1 mastery/chaos piece
	ChargesOnChaosWindow = 1,
	GuestClearChargeMilestones = { [25] = 1, [50] = 2, [100] = 3 },
}

-- Shared loot when a fresh chaos window opens (paid or schedule)
GameConfig.ChaosParticipation = {
	Trophies = 3,
	Materials = { ScrapGears = 1, Iron = 2 },
	PrestigeCharges = 1, -- mirrors ChargesOnChaosWindow; grant once per fresh window
}

function GameConfig.GetRelicEffects(relicId: string): { [string]: any }?
	local catalog = GameConfig.PrestigeRelics
	if type(catalog) ~= "table" then
		return nil
	end
	local def = catalog[relicId]
	if type(def) ~= "table" or type(def.Effects) ~= "table" then
		return nil
	end
	return def.Effects
end

function GameConfig.HasRelic(profileOrPlayer: any, relicId: string): boolean
	if type(relicId) ~= "string" or relicId == "" then
		return false
	end
	if typeof(profileOrPlayer) == "Instance" and profileOrPlayer:IsA("Player") then
		return profileOrPlayer:GetAttribute("Relic_" .. relicId) == true
	end
	if type(profileOrPlayer) == "table" then
		local relics = profileOrPlayer.UnlockedRelics
		return type(relics) == "table" and relics[relicId] == true
	end
	return false
end

-- SSOT for secret egg / trial rewards (WorldBuilder prompts read Labels)
GameConfig.EasterEggs = {
	UnderBridgeTroll = {
		Label = "No Shortcuts! Troll Relic",
		Trophies = 35,
		Materials = { Iron = 10, ScrapGears = 2 },
		PrestigeCharges = 1,
	},
	ArchitectsTrialSummit = {
		Label = "Architect's Trial Summit",
		Trophies = 80,
		UnlockPiece = "WraparoundWall",
		UnlockRelic = "SummitHammer",
		Materials = { Obsidian = 4, MagmaCore = 1 },
		PrestigeCharges = 3,
	},
	WaterfallCrystalShrine = {
		Label = "Waterfall Crystal Shrine",
		Trophies = 45,
		UnlockRelic = "GlacierChisel",
		Materials = { FrostCrystal = 3, AetherShard = 1 },
		PrestigeCharges = 2,
	},
	SkyIslandAnvil = {
		Label = "Sky-Island Anvil",
		Trophies = 70,
		UnlockPiece = "HeadhitterArch",
		UnlockRelic = "EmbercorePickaxe",
		Materials = { MagmaCore = 2, Titanium = 6 },
		PrestigeCharges = 3,
	},
	ScrapyardHiddenCache = {
		Label = "Scrapyard Forgotten Cache",
		Trophies = 30,
		Materials = { ScrapGears = 5, Hardwood = 6, Iron = 8 },
		PrestigeCharges = 2,
	},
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

-- Soft-launch gym: hold-to-train. Ability unlocks are staggered (Push → Jump → Dash).
GameConfig.GymTraining = {
	RepCooldown = 0.4,
	XPPerStatPoint = 10,
	HoldRepeatEnabled = true,
}

--[[
	Player abilities (SSOT for unlock + feel + progression):
	Tier 1 — HeavyPush / HighJump / AirDash (FTUE → early lane gates)
	Tier 2 — Brace / IceGrip / GroundPound (mid pieces + Core gym)
	Tier 3 — WallCling / SecondWind (mastery + post-rebirth Cardio)
	Forge Pulse intentionally omitted (overlaps HeavyPush).
	Phase 4: never grant AirDash (or any ability) free at spawn — gym unlock only.
]]
GameConfig.Abilities = {
	HeavyPush = {
		Stat = "Upper",
		Required = 26,
		Cooldown = 0.95,
		PushReach = 14,
		Tier = 1,
		Label = "Heavy Push",
	},
	HighJump = {
		Stat = "Lower",
		Required = 34,
		Cooldown = 1.15,
		BaseImpulseY = 70,
		ImpulsePerStat = 0.45, -- +Y beyond base from (Lower - 5)
		MaxImpulseY = 96,
		Tier = 1,
		Label = "High Jump",
	},
	AirDash = {
		Stat = "Cardio",
		Required = 42,
		Cooldown = 1.35,
		BaseSpeed = 78,
		SpeedPerStat = 0.55,
		MaxSpeed = 110,
		BaseLift = 16,
		LiftPerStat = 0.12,
		MaxLift = 28,
		Tier = 1,
		Label = "Air Dash",
	},
	-- Mid-game (same gym machines, higher thresholds + prior ability)
	Brace = {
		Stat = "Upper",
		Required = 48,
		Cooldown = 4.5,
		Duration = 1.35,
		RequiresAbility = "HeavyPush",
		RequiredObbyCapTier = 2,
		Tier = 2,
		Label = "Iron Brace",
	},
	IceGrip = {
		Stat = "Lower",
		Required = 52,
		Cooldown = 0, -- passive traction on ice / GlacierSlalom
		Passive = true,
		RequiresAbility = "HighJump",
		RequiredObbyCapTier = 2,
		Tier = 2,
		Label = "Ice Grip",
	},
	GroundPound = {
		Stat = "Core",
		Required = 40,
		Cooldown = 1.6,
		DiveImpulseY = -130,
		TemperSeconds = 8,
		SlamReach = 12,
		RequiresAbility = "HeavyPush",
		RequiredObbyCapTier = 2,
		Tier = 2,
		Label = "Ground Pound",
	},
	-- Late / post-rebirth
	WallCling = {
		Stat = "Core",
		Required = 58,
		Cooldown = 2.2,
		ClingSeconds = 1.1,
		RequiresAbility = "GroundPound",
		MinRebirths = 1,
		RequiredObbyCapTier = 3,
		Tier = 3,
		Label = "Wall Cling",
	},
	SecondWind = {
		Stat = "Cardio",
		Required = 60,
		Cooldown = 0, -- grants one extra AirDash charge per airtime
		Passive = true,
		RequiresAbility = "AirDash",
		MinRebirths = 1,
		RequiredObbyCapTier = 3,
		Tier = 3,
		Label = "Second Wind",
	},
}

GameConfig.GymEquipment = {
	AnvilDumbbells = {
		DisplayName = "Anvil Dumbbells",
		Stat = "Upper",
		GainPerRep = 3,
		XPPerRep = 3,
		Cost = { Iron = 8 },
		AbilityUnlock = { Ability = "HeavyPush", RequiredStat = GameConfig.Abilities.HeavyPush.Required },
		AbilityUnlocks = {
			{ Ability = "HeavyPush", RequiredStat = GameConfig.Abilities.HeavyPush.Required },
			{
				Ability = "Brace",
				RequiredStat = GameConfig.Abilities.Brace.Required,
				RequiresAbility = GameConfig.Abilities.Brace.RequiresAbility,
			},
		},
	},
	PistonSquatRack = {
		DisplayName = "Piston Squat Rack",
		Stat = "Lower",
		GainPerRep = 3,
		XPPerRep = 3,
		Cost = { Iron = 12, Titanium = 2 },
		AbilityUnlock = { Ability = "HighJump", RequiredStat = GameConfig.Abilities.HighJump.Required },
		AbilityUnlocks = {
			{ Ability = "HighJump", RequiredStat = GameConfig.Abilities.HighJump.Required },
			{
				Ability = "IceGrip",
				RequiredStat = GameConfig.Abilities.IceGrip.Required,
				RequiresAbility = GameConfig.Abilities.IceGrip.RequiresAbility,
			},
		},
	},
	TurbineTreadmill = {
		DisplayName = "Turbine Treadmill",
		Stat = "Cardio",
		GainPerRep = 3,
		XPPerRep = 3,
		Cost = { Iron = 10, Titanium = 4 },
		AbilityUnlock = { Ability = "AirDash", RequiredStat = GameConfig.Abilities.AirDash.Required },
		AbilityUnlocks = {
			{ Ability = "AirDash", RequiredStat = GameConfig.Abilities.AirDash.Required },
			{
				Ability = "SecondWind",
				RequiredStat = GameConfig.Abilities.SecondWind.Required,
				RequiresAbility = GameConfig.Abilities.SecondWind.RequiresAbility,
				MinRebirths = GameConfig.Abilities.SecondWind.MinRebirths,
			},
		},
	},
	CoreCrucible = {
		DisplayName = "Core Crucible",
		Stat = "Core",
		GainPerRep = 3,
		XPPerRep = 3,
		Cost = { Iron = 14, Obsidian = 3, MagmaCore = 1 },
		AbilityUnlock = { Ability = "GroundPound", RequiredStat = GameConfig.Abilities.GroundPound.Required },
		AbilityUnlocks = {
			{
				Ability = "GroundPound",
				RequiredStat = GameConfig.Abilities.GroundPound.Required,
				RequiresAbility = GameConfig.Abilities.GroundPound.RequiresAbility,
			},
			{
				Ability = "WallCling",
				RequiredStat = GameConfig.Abilities.WallCling.Required,
				RequiresAbility = GameConfig.Abilities.WallCling.RequiresAbility,
				MinRebirths = GameConfig.Abilities.WallCling.MinRebirths,
			},
		},
	},
}

GameConfig.Equipment = GameConfig.GymEquipment

-- Back-compat alias used by older readers (tier-1 only)
GameConfig.AbilityThresholds = {
	HeavyPush = { Stat = "Upper", Required = GameConfig.Abilities.HeavyPush.Required },
	HighJump = { Stat = "Lower", Required = GameConfig.Abilities.HighJump.Required },
	AirDash = { Stat = "Cardio", Required = GameConfig.Abilities.AirDash.Required },
	Brace = { Stat = "Upper", Required = GameConfig.Abilities.Brace.Required },
	IceGrip = { Stat = "Lower", Required = GameConfig.Abilities.IceGrip.Required },
	GroundPound = { Stat = "Core", Required = GameConfig.Abilities.GroundPound.Required },
	WallCling = { Stat = "Core", Required = GameConfig.Abilities.WallCling.Required },
	SecondWind = { Stat = "Cardio", Required = GameConfig.Abilities.SecondWind.Required },
}

function GameConfig.CanUnlockAbility(profile: any, abilityName: string): boolean
	local def = GameConfig.Abilities[abilityName]
	if type(def) ~= "table" or type(profile) ~= "table" then
		return false
	end
	local stats = if type(profile.Stats) == "table" then profile.Stats else nil
	if not stats then
		return false
	end
	local statName = def.Stat
	if type(statName) ~= "string" then
		return false
	end
	local required = tonumber(def.Required) or 0
	if (tonumber(stats[statName]) or 0) < required then
		return false
	end
	local prior = def.RequiresAbility
	if type(prior) == "string" then
		local unlocked = profile.UnlockedAbilities
		if type(unlocked) ~= "table" or unlocked[prior] ~= true then
			return false
		end
	end
	local minRebirths = math.max(0, math.floor(tonumber(def.MinRebirths) or 0))
	if (tonumber(profile.Rebirths) or 0) < minRebirths then
		return false
	end
	local reqCap = math.max(0, math.floor(tonumber(def.RequiredObbyCapTier) or 0))
	if reqCap > 0 then
		local capTier = 1
		if type(profile.Upgrades) == "table" then
			capTier = math.max(1, math.floor(tonumber(profile.Upgrades.ObbyCapTier) or 1))
		end
		if capTier < reqCap then
			return false
		end
	end
	return true
end

-- Multiple independent MineNodes per ore so servers don't fight one shared vein
GameConfig.QuarryVeins = {
	Iron = {
		Label = "IRON VEIN",
		Sub = "Tier 1 Ore  |  Base Pickaxe",
		Color = Color3.fromRGB(195, 205, 220),
		Offsets = {
			Vector3.new(-8, 2.5, 6),
			Vector3.new(-18, 2.5, 2),
			Vector3.new(-4, 2.5, 14),
			Vector3.new(-14, 2.5, -6),
		},
	},
	Titanium = {
		Label = "TITANIUM VEIN",
		Sub = "Tier 2 Ore  |  Heavy Gear",
		Color = Color3.fromRGB(95, 210, 255),
		Offsets = {
			Vector3.new(0, 2.5, -4),
			Vector3.new(10, 2.5, -10),
			Vector3.new(-6, 2.5, -12),
		},
	},
	Obsidian = {
		Label = "OBSIDIAN VEIN",
		Sub = "Tier 3 Ore  |  Endgame Forge",
		Color = Color3.fromRGB(190, 110, 255),
		Offsets = {
			Vector3.new(8, 2.5, 6),
			Vector3.new(16, 2.5, 0),
			Vector3.new(12, 2.5, 12),
		},
	},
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
		RequiredAbility = "Brace",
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
		RequiredAbility = "GroundPound",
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
		RequiredAbility = "IceGrip",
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
		RequiredAbility = "WallCling",
		RequiredObbyCapTier = 3,
		Unbuyable = true,
		UnlockRule = "ArchitectsTrialSummit",
	},
	HeadhitterArch = {
		Label = "Headhitter Arch",
		Category = "Mastery",
		Cost = { Obsidian = 6, FrostCrystal = 2 },
		RequiredAbility = nil,
		RequiredObbyCapTier = 3,
		Unbuyable = true,
		UnlockRule = "SkyIslandAnvil",
	},
	IllusionSplitBridge = {
		Label = "Illusion Split-Bridge",
		Category = "Mastery",
		Cost = { AetherShard = 2, Obsidian = 5 },
		RequiredAbility = nil,
		RequiredObbyCapTier = 4,
		Unbuyable = true,
		UnlockRule = "GuestCompletions_100",
		UnlockGuestCompletions = 100,
	},
}

--[[
	Lane build ladder (SSOT for dock order + unlock messaging).
	Starter = hotkey row · Advanced = scroll · Merchant = lane tab ring.
	Place rules: Cap tier + ability (you place what you can clear) + blueprint/mastery.
]]
GameConfig.BuildPalette = {
	Starter = {
		{ Id = "StoneBlock", Short = "Stone", Hotkey = "Z", Color = Color3.fromRGB(42, 48, 62) },
		{ Id = "HeavyPushGate", Short = "IronGate", Hotkey = "X", Color = Color3.fromRGB(42, 48, 62) },
		{ Id = "HighLedge", Short = "Ledge", Hotkey = "C", Color = Color3.fromRGB(42, 48, 62) },
		{ Id = "DashGap", Short = "DashGap", Hotkey = "V", Color = Color3.fromRGB(42, 48, 62) },
		{ Id = "BouncePad", Short = "Bounce", Hotkey = "N", Color = Color3.fromRGB(58, 42, 74) },
		{ Id = "SpeedStrip", Short = "Speed", Hotkey = "M", Color = Color3.fromRGB(68, 56, 36) },
	},
	Advanced = {
		-- Cap T2 — mid gym abilities
		{ Id = "ConveyorBridge", Short = "Convey", Color = Color3.fromRGB(90, 110, 130) },
		{ Id = "SweeperBeam", Short = "Sweep", Color = Color3.fromRGB(255, 120, 70) },
		{ Id = "CollapsingMagma", Short = "Magma", Color = Color3.fromRGB(255, 70, 35) },
		-- Cap T3 — late abilities / forge blueprint
		{ Id = "BoulderPushGate", Short = "Boulder", Color = Color3.fromRGB(120, 95, 75) },
		{ Id = "GlacierSlalom", Short = "Glacier", Color = Color3.fromRGB(170, 230, 255) },
		{ Id = "WindUpdraft", Short = "Wind", Color = Color3.fromRGB(140, 230, 255) },
		-- Cap T4 — chaos blueprint
		{ Id = "GravityInverter", Short = "Gravity", Color = Color3.fromRGB(190, 100, 255) },
		-- Mastery (egg / guest) — shown locked until earned
		{ Id = "WraparoundWall", Short = "Wrap", Color = Color3.fromRGB(80, 90, 110) },
		{ Id = "HeadhitterArch", Short = "Headhit", Color = Color3.fromRGB(210, 180, 120) },
		{ Id = "IllusionSplitBridge", Short = "Illusion", Color = Color3.fromRGB(180, 160, 255) },
	},
	Merchant = {
		{ Id = "GoldenTrophyRing", Short = "2x Ring", Color = Color3.fromRGB(78, 66, 32) },
	},
}

-- Catalog aliases (design names → placement IDs)
GameConfig.ObstacleCatalog = {
	Stone = "StoneBlock",
	StoneBlock = "StoneBlock",
	Gate = "HeavyPushGate",
	HeavyPushGate = "HeavyPushGate",
	Ledge = "HighLedge",
	HighLedge = "HighLedge",
	Bounce = "BouncePad",
	BouncePad = "BouncePad",
	Speed = "SpeedStrip",
	SpeedStrip = "SpeedStrip",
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
	GoldenTrophyRing = "GoldenTrophyRing",
}

-- Time-Gated Ancient Forge Recipes (ForgeQueue jobs: { RecipeId, ReadyAt, Unbuyable })
GameConfig.ForgeRecipes = {
	WindUpdraftBlueprint = {
		Label = "Wind Updraft Blueprint",
		OutputPiece = "WindUpdraft",
		DurationSeconds = 1800,
		Inputs = { Titanium = 6, AetherShard = 1 },
		Unbuyable = false,
		-- Mirrored at load from GameConfig.Assets.ForgeRecipeIcons
		Icon = "rbxassetid://0",
	},
	GravityInverterBlueprint = {
		Label = "Gravity Inverter Blueprint",
		OutputPiece = "GravityInverter",
		DurationSeconds = 7200,
		Inputs = { AetherShard = 2, MagmaCore = 2 },
		Unbuyable = false,
		Icon = "rbxassetid://0", -- mirrored from ForgeRecipeIcons
	},
	ChronoBootsRelic = {
		Label = "Chrono Boots Relic",
		OutputRelic = "ChronoBoots",
		DurationSeconds = 14400,
		Unbuyable = true,
		Inputs = { AetherShard = 3, FrostCrystal = 3, Obsidian = 8 },
		Icon = "rbxassetid://0", -- mirrored from ForgeRecipeIcons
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
	-- Meteor chaos is owned by ChaosSchedule (sky + low-g). Arena pool stays zone buffs / zero-g.
	Pool = {
		{ Id = "SolarFlare", Name = "SOLAR FLARE", Desc = "3x Mutation Chance & +50% Trophy Payouts!" },
		{ Id = "ZeroGravity", Name = "ZERO GRAVITY", Desc = "Low Gravity in the Obby Arena!" },
		{ Id = "DoubleOreStorm", Name = "METEOR ORE STORM", Desc = "2x Ore Drops in The Quarry!" },
	},
}

-- Soft-launch sky loop (paused automatically while chaos moods are active)
GameConfig.WorldAtmosphere = {
	DaySeconds = 420, -- ~7 min bright plaza
	GoldenHourSeconds = 90,
	NightSeconds = 180, -- ~3 min night — best window for meteor chaos
	TransitionSeconds = 2.6,
}

--[[
	When chaos activates (priority order):
	1) Paid shop products — always immediate (MonetizationService).
	2) ChaosSchedule — free server windows after FTUE breathing room.
	3) Arena surges no longer fire LowGravityMeteor (avoids double meteor).

	Schedule policy:
	- First window after FirstDelaySeconds from server start.
	- Then every IntervalSeconds while ≥ MinPlayers online.
	- Skip tick if any chaos is already active.
	- Night phase → prefer LowGravityMeteor; Day/Golden → prefer TrophyFrenzy.
]]
GameConfig.ChaosSchedule = {
	Enabled = true,
	FirstDelaySeconds = 180, -- let first-clear / FTUE land before first free chaos
	IntervalSeconds = 540, -- ~9 min between free chaos rolls
	MinPlayers = 1,
	NightMeteorChance = 0.7, -- during Night cycle phase
	DayFrenzyChance = 0.75, -- during Day / GoldenHour
	-- Durations fall back to ChaosEvents.*.DurationSeconds when omitted
}

GameConfig.ChaosEvents = {
	LowGravityMeteor = {
		DurationSeconds = 90,
		LiftFactor = 0.55, -- counteract 55% of gravity (~88/196 effective feel without mutating Workspace.Gravity)
		Name = "LOW GRAVITY METEOR",
		Desc = "Chaos low-g surge + Aether shard meteor rain!",
		SkyMood = "MeteorChaos",
		MeteorRain = {
			IntervalSeconds = 7,
			Material = "AetherShard",
			Amount = 1,
			Chance = 0.55,
		},
	},
	TrophyFrenzy = {
		DurationSeconds = 300, -- paid shop default
		ScheduleDurationSeconds = 150, -- free ChaosSchedule windows
		TrophyMultiplier = 2.0,
		Name = "TROPHY FRENZY",
		Desc = "Server-wide 2x trophy payouts!",
		SkyMood = "TrophyFrenzy",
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
-- Phase 5: pitch as loop fuel (lanes you build / ores you mine / server moments) — not menu fluff.
GameConfig.StoreCatalog = {
	Gamepasses = {
		{
			Id = 2107635423,
			Key = "ExpandedPlot",
			Title = "Expanded Obby Plot",
			Subtitle = "Bigger lane · +20 piece cap on courses YOU build",
			PriceLabel = "249 R$",
			Section = "Passes",
			Icon = "rbxassetid://105356091135278", -- live Creator Hub icon
			Accent = Color3.fromRGB(100, 195, 255),
		},
		{
			Id = 2105541906,
			Key = "DoubleOres",
			Title = "2x Quarry Ores",
			Subtitle = "Mine once → place twice · permanent ore fuel for your lane",
			PriceLabel = "299 R$",
			Section = "Passes",
			Icon = "rbxassetid://82038624114237", -- live Creator Hub icon
			Accent = Color3.fromRGB(64, 214, 255),
		},
		{
			Id = 2108751322,
			Key = "VIPArchitect",
			Title = "VIP Architect",
			Subtitle = "Gold lane flex · +25% royalties when visitors clear YOUR course",
			PriceLabel = "399 R$",
			Section = "Passes",
			Icon = "rbxassetid://81634455860919", -- live Creator Hub icon
			Accent = Color3.fromRGB(255, 204, 64),
		},
	},
	DevProducts = {
		{
			Id = 3740806415,
			Key = "StarterOrePack",
			Title = "Starter Ore Pack",
			Subtitle = "Instant Fe/Ti/Obs to place your next lane pieces",
			PriceLabel = "49 R$",
			Section = "Boosts",
			Icon = "rbxassetid://87260867692996", -- live Creator Hub icon
			Accent = Color3.fromRGB(255, 206, 68),
		},
		{
			Id = 3740805725,
			Key = "InstantForge",
			Title = "Instant Forge Finish",
			Subtitle = "Skip the wait · claim your blueprint and get back on the lane",
			PriceLabel = "30 R$",
			Section = "Boosts",
			Icon = "rbxassetid://137177023883663", -- live Creator Hub icon
			Accent = Color3.fromRGB(82, 235, 168),
		},
		{
			Id = 3741439869,
			Key = "TrophyFrenzyWindow",
			Title = "Trophy Frenzy (5 min)",
			Subtitle = "Ignite the server · 2x trophies — everyone races your moment",
			PriceLabel = "99 R$",
			Section = "Chaos",
			Icon = "rbxassetid://131885403959056",
			Accent = Color3.fromRGB(255, 196, 64),
		},
		{
			Id = 3741439173,
			Key = "LowGravityMeteorWindow",
			Title = "Low-G Meteor (90s)",
			Subtitle = "Drop low-g + meteors · whole server feels your chaos",
			PriceLabel = "79 R$",
			Section = "Chaos",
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
		HazardCaution = "rbxassetid://137115713840399",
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
	-- Studio folders under ReplicatedStorage.VFX (P1+ packs already dropped in Studio).
	-- VFXFallbacks only used if a named folder is temporarily missing.
	VFX = {
		MoltenOreBurst = "MoltenOreBurst", -- ore break / crit burst (player)
		CourseClearFountain = "CourseClearFountain", -- own/guest clear (player)
		SkyfallMeteor = "SkyfallMeteor", -- LowGravityMeteor / MeteorChaos arena (world+player)
		WindUpdraftVortex = "WindUpdraftVortex", -- WindUpdraft piece / updraft touch (player)
		TrailSummitPortal = "TrailSummitPortal", -- trail equip / summit egg (player)
		AbilityHeavyPush = "AbilityHeavyPush",
		AbilityHighJump = "AbilityHighJump",
		AbilityAirDash = "AbilityAirDash",
		AbilityBrace = "AbilityBrace",
		AbilityGroundPound = "AbilityGroundPound",
		AbilityWallCling = "AbilityWallCling",
		AbilitySecondWind = "AbilitySecondWind",
		AbilityIceGrip = "AbilityIceGrip",
		PieceMagmaTemper = "PieceMagmaTemper",
		PieceSweeperHit = "PieceSweeperHit",
		PieceGlacierTraction = "PieceGlacierTraction",
		PieceGravityInvert = "PieceGravityInvert",
	},
	-- Safety net if a Studio pack folder is renamed/missing mid-session
	VFXFallbacks = {
		AbilityHeavyPush = "MoltenOreBurst",
		AbilityHighJump = "WindUpdraftVortex",
		AbilityAirDash = "TrailSummitPortal",
		AbilityBrace = "CourseClearFountain",
		AbilityGroundPound = "SkyfallMeteor",
		AbilityWallCling = "WindUpdraftVortex",
		AbilitySecondWind = "TrailSummitPortal",
		AbilityIceGrip = "WindUpdraftVortex",
		PieceMagmaTemper = "MoltenOreBurst",
		PieceSweeperHit = "MoltenOreBurst",
		PieceGlacierTraction = "WindUpdraftVortex",
		PieceGravityInvert = "TrailSummitPortal",
	},
	-- JuiceBus category → VFX pack key + default play opts
	AbilityVfxMap = {
		AbilityPush = { Pack = "AbilityHeavyPush", Scale = 0.95, Speed = 1.05 },
		AbilityJump = { Pack = "AbilityHighJump", Scale = 0.8, Speed = 1.35 },
		AbilityDash = { Pack = "AbilityAirDash", Scale = 0.9, Speed = 1.2 },
		AbilitySecondWind = { Pack = "AbilitySecondWind", Scale = 1.05, Speed = 1.25 },
		AbilityBrace = { Pack = "AbilityBrace", Scale = 0.85, Speed = 0.95 },
		AbilityPound = { Pack = "AbilityGroundPound", Scale = 1.15, Speed = 1.1 },
		AbilityCling = { Pack = "AbilityWallCling", Scale = 0.75, Speed = 0.9 },
		AbilityIceGrip = { Pack = "AbilityIceGrip", Scale = 0.7, Speed = 0.85 },
	},
	-- Optional ServerStorage Model names for lane piece mesh dress (gameplay Part stays authoritative)
	PieceKits = {
		HeavyPushGate = "PieceKit_HeavyPushGate",
		BoulderPushGate = "PieceKit_BoulderPushGate",
		SweeperBeam = "PieceKit_SweeperBeam",
		CollapsingMagma = "PieceKit_CollapsingMagma",
		GlacierSlalom = "PieceKit_GlacierSlalom",
		GravityInverter = "PieceKit_GravityInverter",
		WraparoundWall = "PieceKit_WraparoundWall",
		WindUpdraft = "PieceKit_WindUpdraft",
		CoreCrucible = "GymKit_CoreCrucible",
	},
	--[[
		rblxai production queue (drop folders into ReplicatedStorage.VFX with matching names).
		Priority 1 = soft-launch feel; 2 = mid abilities/pieces; 3 = polish.
	]]
	RblxaiQueue = {
		{ Priority = 1, Kind = "VFX", Id = "AbilityHeavyPush", Prompt = "Short orange forge shove burst at player feet/hands, 0.4s, no loop" },
		{ Priority = 1, Kind = "VFX", Id = "AbilityHighJump", Prompt = "Green upward dust kick + small shockwave under feet, 0.35s" },
		{ Priority = 1, Kind = "VFX", Id = "AbilityAirDash", Prompt = "Cyan forward streak ribbons from torso, 0.3s, one-shot" },
		{ Priority = 1, Kind = "VFX", Id = "AbilityGroundPound", Prompt = "Heavy downward slam crater rings + ember sparks on land, 0.5s" },
		{ Priority = 1, Kind = "VFX", Id = "AbilityBrace", Prompt = "Iron hexagonal shield flash around torso, metallic, 0.45s" },
		{ Priority = 2, Kind = "VFX", Id = "AbilityWallCling", Prompt = "Purple grip sparks on wall contact, clinging particles, 0.4s" },
		{ Priority = 2, Kind = "VFX", Id = "AbilitySecondWind", Prompt = "Bright cardio wind burst reusing dash language, gold-cyan, 0.35s" },
		{ Priority = 2, Kind = "VFX", Id = "AbilityIceGrip", Prompt = "Frost shoe crystals / ice traction shimmer at feet, 0.5s" },
		{ Priority = 2, Kind = "VFX", Id = "PieceMagmaTemper", Prompt = "Lava plate cools to solid basalt with steam, 0.6s" },
		{ Priority = 2, Kind = "VFX", Id = "PieceSweeperHit", Prompt = "Red impact sparks when sweeper knocks player, 0.3s" },
		{ Priority = 2, Kind = "VFX", Id = "PieceGlacierTraction", Prompt = "Ice grip frost bloom under feet on glacier, 0.4s" },
		{ Priority = 2, Kind = "VFX", Id = "PieceGravityInvert", Prompt = "Violet gravity invert swirl above pad, 0.7s" },
		-- Anims default to procedural AbilityPoseAnimator (skip rblxai unless you want asset overrides)
		{ Priority = 3, Kind = "Anim", Id = "AnimHeavyPush", Prompt = "OPTIONAL override — procedural default. R15 shove 0.4s" },
		{ Priority = 3, Kind = "Anim", Id = "AnimHighJump", Prompt = "OPTIONAL override — procedural default. R15 jump 0.35s" },
		{ Priority = 3, Kind = "Anim", Id = "AnimAirDash", Prompt = "OPTIONAL override — procedural default. R15 dash 0.3s" },
		{ Priority = 3, Kind = "Anim", Id = "AnimGroundPound", Prompt = "OPTIONAL override — procedural default. R15 pound 0.5s" },
		{ Priority = 3, Kind = "Anim", Id = "AnimBrace", Prompt = "OPTIONAL override — procedural default. R15 brace 0.45s" },
		{ Priority = 3, Kind = "Anim", Id = "AnimWallCling", Prompt = "OPTIONAL override — procedural default. R15 cling loop" },
		-- Meshes: DressKitBuilder fills ServerStorage procedurally; Studio models with same names override
		{ Priority = 3, Kind = "Mesh", Id = "PieceKit_HeavyPushGate", Prompt = "OPTIONAL Studio override — procedural DressKitBuilder default" },
		{ Priority = 3, Kind = "Mesh", Id = "PieceKit_SweeperBeam", Prompt = "OPTIONAL Studio override — procedural DressKitBuilder default" },
		{ Priority = 3, Kind = "Mesh", Id = "PieceKit_CollapsingMagma", Prompt = "OPTIONAL Studio override — procedural DressKitBuilder default" },
		{ Priority = 3, Kind = "Mesh", Id = "PieceKit_GlacierSlalom", Prompt = "OPTIONAL Studio override — procedural DressKitBuilder default" },
		{ Priority = 3, Kind = "Mesh", Id = "PieceKit_BoulderPushGate", Prompt = "OPTIONAL Studio override — procedural DressKitBuilder default" },
		{ Priority = 3, Kind = "Mesh", Id = "PieceKit_GravityInverter", Prompt = "OPTIONAL Studio override — procedural DressKitBuilder default" },
		{ Priority = 3, Kind = "Mesh", Id = "PieceKit_WraparoundWall", Prompt = "OPTIONAL Studio override — procedural DressKitBuilder default" },
		{ Priority = 3, Kind = "Mesh", Id = "PieceKit_WindUpdraft", Prompt = "OPTIONAL Studio override — procedural DressKitBuilder default" },
		{ Priority = 3, Kind = "Mesh", Id = "GymKit_CoreCrucible", Prompt = "OPTIONAL Studio override — procedural DressKitBuilder default" },
	},
	--[[
		DONE: AbilityPoseAnimator ships procedural R15 poses (incl. WallCling loops).
		0 = intentional — no Creator Hub Animation uploads required for soft launch.
		Paste a live rbxassetid:// here only if you want an uploaded override.
	]]
	AbilityAnims = {
		HeavyPush = "rbxassetid://0",
		HighJump = "rbxassetid://0",
		AirDash = "rbxassetid://0",
		GroundPound = "rbxassetid://0",
		Brace = "rbxassetid://0",
		WallCling = "rbxassetid://0",
	},
	-- Optional Anim* override slots (same procedural default as AbilityAnims).
	Anims = {
		AnimHeavyPush = "rbxassetid://0",
		AnimHighJump = "rbxassetid://0",
		AnimAirDash = "rbxassetid://0",
		AnimGroundPound = "rbxassetid://0",
		AnimBrace = "rbxassetid://0",
		AnimWallCling = "rbxassetid://0",
	} :: { [string]: string },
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
			-- mesh-swirl / custom-portal-void cleared (invalid Output IDs)
			["glow-core"] = "71193273724245",
			["spark"] = "131159039659909",
			["beam-core"] = "110074547098302",
			["dot"] = "125157569011818",
			["custom-portal-void"] = "71193273724245", -- reuse glow-core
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
	-- Phase 1: brand-new players get a runnable StoneBlock path (never elemental pieces)
	StarterLaneStoneCount = 3,
	-- Teleport/face Start Pad while FtueStep < 2 so the first 60s is "run → want more"
	SpawnAtStartPadWhileFtue = true,
	-- Phase 3: merchant / blueprints stay mid-game flex until FTUE Heavy Push finishes
	MerchantMinFtueStep = 5,
	-- Sprint 02B: FTUE coach continues past step 5 for place-gate → verify → compete tip
	-- (client-only continuation; no second tutorial system / no analytics funnel changes)
	ActivationCoachContinueAfterFtue = true,
}

--[[
	Sprint 02C — client feedback feel (cosmetic only; no economy / balance).
	Player attribute ReducedEffects=true forces soft mode; mobile softens FOV kicks.
]]
GameConfig.FeedbackFeel = {
	ReducedEffectsDefault = false,
	MobileSoftCamera = true,
	LevelThrottleSec = {
		[1] = 0.05,
		[2] = 0.1,
		[3] = 0.22,
		[4] = 0.45,
	},
	MaxClientFxParts = 10,
	FxLifetimeSec = 0.85,
	--[[
		Authorized SFX vocabulary (GameConfig.Assets.SFX) — industrial fantasy mapping:
		MineHit = material strike / crystal chip · AnvilHammer = forge / Heavy Push / brace
		ObbyPlacement = construct / dash latch · BounceSpring = jump / second wind
		CourseClear = achievement · MutationChime = rare / bounty · Fail = wipe / pound / reject
		Documented gaps (do NOT invent rbxassetid): dedicated wood-chip, electric arc, ice crack,
		crowd-wipe cheer — currently remapped via pitch layers on the assets above.
	]]
	DocumentedMissingSfx = {
		"WoodChipDedicated",
		"ElectricArcDedicated",
		"IceCrackDedicated",
		"CrowdWipeCheer",
	},
}

-- Phase 3: first ability unlock also teaches the one earned placeable (not the full catalog)
GameConfig.AbilityUnlockPlaceables = {
	HeavyPush = "HeavyPushGate",
	HighJump = "HighLedge",
	AirDash = "DashGap",
	Brace = "SweeperBeam",
	IceGrip = "GlacierSlalom",
	GroundPound = "CollapsingMagma",
	WallCling = "WraparoundWall",
}

GameConfig.OreShortLabels = {
	Iron = "Fe",
	Titanium = "Ti",
	Obsidian = "Obs",
	Hardwood = "Wd",
	ScrapGears = "Gear",
	MagmaCore = "Mag",
	FrostCrystal = "Fr",
	AetherShard = "Ae",
}

-- Temporary warm-up after long absence (never deletes Stats — session rust only until cleared)
GameConfig.Rust = {
	-- Sprint 04 retention experiment: punitive rust disabled (AUTHORIZED exception).
	-- Multipliers short-circuit to 1; ApplyRustFromOffline returns 0; no RustApplied emit.
	-- Persisted RustStacks remain for hydration / restore via Enabled=true.
	Enabled = false,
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

--[[
	Sprint 04 — Architect recognition (earned; no economy multipliers).
	Thresholds are PROPOSED — not empirically validated D1/D7 cohorts.
	VIPArchitect gamepass remains a separate paid identity surface.
]]
GameConfig.ArchitectRecognition = {
	Labels = {
		Apprentice = "Apprentice",
		Forgemaster = "Forgemaster",
		CourseEngineer = "Course Engineer",
		ArenaArchitect = "Arena Architect",
		LegendaryArchitect = "Legendary Architect",
	},
	Thresholds = {
		EngineerUniquePieces = 4,
		EngineerLifeClears = 3,
		ArenaLifeAttempts = 5,
		LegendaryLifeClears = 12,
		LegendaryLifeAttempts = 20,
		-- Deprecated for recognition (Sprint 05A): GuestCompletions alone is farmable by one ally.
		-- Kept for docs/compat; EvaluateRank no longer uses this path.
		LegendaryGuestCompletions = 50,
	},
	EligibilityNotes = "Manual construction, verified courses, piece variety, real guest CompLifeClears, verified PB. Legendary requires verified+manual+clears. Not wipe-farming, wealth, Robux, playtime, or GuestCompletions-alone.",
}

--[[
	Sprint 04 — weekly architect objectives (progress/recognition feedback only).
	Period = GameConfig.GetUtcWeekIndex() (same clock as WeeklyUpdateGift).
	No new trophies/materials/Robux for completion in this sprint.
]]
GameConfig.WeeklyArchitectObjectives = {
	Enabled = true,
	VarietyPieceTypes = 3,
	Objectives = {
		"PlaceVerify — place and hold a verified course this week",
		"GuestClearOther — clear another real player's course",
		"EditAfterGuest — improve your course after real guest activity",
		"PersonalBest — set/improve VerifiedBestTime",
		"Variety — place ≥3 distinct obstacle types",
		"ShowcaseOrMastery — apply a template or place a mastery/showcase piece",
	},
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
	-- Includes Core so mid-game CoreCrucible training counts toward rebirth
	RequiredTotalStats = 180,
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
	-- SoftLaunchReady stays false until all StoreCatalog Ids are live (>1000)
	RequireLiveProducts = true,
	-- Hide Id<=1000 Robux rows from Shop UI (still warn via SoftLaunchGuard)
	HideUnpublishedProducts = true,
	ShowWeeklyMerchantStar = true,
	RebuildLaneAfterOfflineMutations = true,
	-- Soft-launch private places: keep diagnostics on. Before public launch set false
	-- (or lower Analytics.PlacementDiagSampleRate) to bound custom-event volume.
	PlacementDiagnostics = true,
}

--[[
	Sprint 01 analytics.
	V1 CoreOnboardingLoop is deprecated for activation analysis (kept for history).
	V2 ActivationLoop_v2 = multi-session onboarding completion for new/partial cohorts.
	Roblox limits: ≤10 funnels, ≤100 custom event names, 120+(20*CCU) req/min.
]]
GameConfig.Analytics = {
	FunnelV1Name = "CoreOnboardingLoop",
	-- New-player conversion only; partial uses ActivationV2_PartialStep customs
	FunnelV2Name = "ActivationLoop_v2",
	PlacementDiagSampleRate = 1,
	ClientMetricMinIntervalSeconds = 0.35,
	--[[
		Sprint 04 retention customs (bounded cardinality; no user/course ids):
		- ArchitectRankEarned: value=rank index 1–5; onceKey=rank id (once per rank/life)
		- WeeklyObjProgress: value=objective ordinal 1–6; onceKey=weekIndex+key
		- WeeklyObjComplete: value=utc week index; onceKey=week
		- ReturnSummaryShown / ReturnSummaryDismiss: ClientMetric (session UX)
		- RematchInitiate: existing challenge path (same-server only)
		RustApplied: unchanged semantics — emits ONLY when stacks newly applied (Enabled=true).
		Do not claim D1/D7 retention lift without cohort measurement.
	]]
}

--[[
	Phase 6 — CTR scale (Discover clicks) after retention boxes are green.
	Code stays on CURRENT hub coords; Package B = dress-only; no Ring 2/3 rebuild.
]]
GameConfig.CtrScale = {
	-- WorldBuilder Package B dress densifies fringe on live Plaza/Quarry/Gym/explore coords
	MapDressPackage = "B",
	AllowRingExpansion = false,
	-- Creator Hub: keep ONE homepage thumbnail Active until this DAU threshold
	MinDauForThumbnailAB = 1000,
	ThumbnailPersonalizationEnabled = false,
	-- Ops checklist (SoftLaunchGuard echoes these)
	OpsNotes = {
		"Keep experience icon = middle FORGE YOUR OBBY logo",
		"One Active homepage thumbnail until ~1000 DAU",
		"Dress kits only — never move StartPad / MineNode / GymStation / lane slots",
	},
}

--[[
	Sprint 02A — Industrial Fantasy Playground visual identity.
	Procedural kits in WorldIdentityBuilder; optional ServerStorage mesh overrides.
]]
GameConfig.WorldIdentity = {
	ArtDirection = "IndustrialFantasyPlayground",
	GrandForgeEnabled = true,
	ArchitectArenaKitEnabled = true,
	ResourceDressEnabled = true,
	ClientFxEnabled = true,
	-- Optional authored overrides (place in ServerStorage; not Roblox asset IDs)
	OptionalStudioMeshes = {
		{
			Name = "GrandForge",
			Kind = "Model",
			Pivot = "bottom-center of pedestal",
			ApproxSizeStuds = Vector3.new(16, 18, 16),
			Collision = "Pedestal only; hammer/furnace CanCollide=false",
			Material = "Forged steel + molten gold accents + electric blue neon",
			Integration = "WorldIdentityBuilder.BuildGrandForge / HubPlaza @ (0,0,10)",
		},
		{
			Name = "MineNode_Iron_Dress",
			Kind = "Model",
			Pivot = "node center",
			ApproxSizeStuds = Vector3.new(7, 6, 7),
			Collision = "None on dress; MineNode part remains hitbox",
			Material = "Layered iron crystal / slag",
			Integration = "Optional future: WorldIdentityBuilder.DressMineNode override",
		},
	},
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
		{ Id = "VoidWeek", ArenaPrefer = "ZeroGravity", FeaturedPiece = "GravityInverter", Label = "Void Week" },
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

--[[
	Sprint 03 — competitive discovery / difficulty thresholds (no economy multipliers).
	Full methodology lives in Shared.CourseCompetition.
]]
GameConfig.CourseCompetition = {
	MinAttemptsForOutcomeClass = 5, -- clears+wipes only; abandons excluded
	ClearRateEasy = 0.55,
	ClearRateHard = 0.25,
	RecentActivityMax = 8,
	ChallengeCooldownSec = 45,
	ChallengeInviteTtlSec = 75,
	Methodology = "Provisional composition class from EstimateLaneDifficulty; outcome blend after ≥5 real guest finishes (clears+wipes); abandons/NPC excluded; revision reset on edit.",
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

function GameConfig.GetAbilityLabel(abilityName: string?): string
	if type(abilityName) ~= "string" or abilityName == "" then
		return "Ability"
	end
	local def = GameConfig.Abilities[abilityName]
	if type(def) == "table" and type(def.Label) == "string" then
		return def.Label
	end
	return abilityName
end

function GameConfig.FormatCostShort(costTable: any): string
	if type(costTable) ~= "table" then
		return ""
	end
	local order = {
		"Iron",
		"Titanium",
		"Obsidian",
		"Hardwood",
		"ScrapGears",
		"MagmaCore",
		"FrostCrystal",
		"AetherShard",
	}
	local shorts = if type(GameConfig.OreShortLabels) == "table" then GameConfig.OreShortLabels else {}
	local parts: { string } = {}
	local seen: { [string]: boolean } = {}
	for _, oreName in ipairs(order) do
		local n = math.max(0, math.floor(tonumber(costTable[oreName]) or 0))
		if n > 0 then
			seen[oreName] = true
			local short = if type(shorts[oreName]) == "string" then shorts[oreName] else oreName
			table.insert(parts, ("%s%d"):format(short, n))
		end
	end
	for oreName, qty in pairs(costTable) do
		local key = tostring(oreName)
		if not seen[key] then
			local n = math.max(0, math.floor(tonumber(qty) or 0))
			if n > 0 then
				local short = if type(shorts[key]) == "string" then shorts[key] else key
				table.insert(parts, ("%s%d"):format(short, n))
			end
		end
	end
	return table.concat(parts, "+")
end

function GameConfig.GetAbilityUnlockPlaceable(abilityName: string): string?
	local map = GameConfig.AbilityUnlockPlaceables
	if type(map) ~= "table" then
		return nil
	end
	local pieceId = map[abilityName]
	if type(pieceId) == "string" and GameConfig.ObbyPieces[pieceId] then
		return pieceId
	end
	return nil
end

export type PlaceLockContext = {
	ObbyCount: number?,
	MaxObbyPieces: number?,
	ObbyCapTier: number?,
	Rebirths: number?,
	HasAbility: ((string) -> boolean)?,
	HasMastery: ((string) -> boolean)?,
	BlueprintCount: ((string) -> number)?,
	MaterialCount: ((string) -> number)?,
	SkipMaterialCheck: boolean?,
}

function GameConfig.GetPlaceLockReason(pieceId: string, ctx: PlaceLockContext): string?
	local def = GameConfig.ObbyPieces[pieceId]
	if type(def) ~= "table" then
		return "Unknown piece"
	end

	local costHint = GameConfig.FormatCostShort(def.Cost)
	local function withCost(msg: string): string
		if costHint ~= "" then
			return ("%s · %s"):format(msg, costHint)
		end
		return msg
	end

	local count = math.max(0, math.floor(tonumber(ctx.ObbyCount) or 0))
	local maxPieces = math.max(1, math.floor(tonumber(ctx.MaxObbyPieces) or 20))
	local hardCap = math.min(maxPieces, 40)
	if count >= hardCap then
		return ("Lane full (%d)"):format(hardCap)
	end

	local reqCap = math.max(1, math.floor(tonumber(def.RequiredObbyCapTier) or 1))
	local haveCap = math.max(1, math.floor(tonumber(ctx.ObbyCapTier) or 1))
	if haveCap < reqCap then
		return withCost(("★ Cap T%d"):format(reqCap))
	end

	local reqAbility = def.RequiredAbility
	if type(reqAbility) == "string" and reqAbility ~= "" then
		local hasAbility = ctx.HasAbility
		if not hasAbility or not hasAbility(reqAbility) then
			return withCost(("★ Need %s"):format(GameConfig.GetAbilityLabel(reqAbility)))
		end
	end

	if def.Unbuyable == true then
		local hasMastery = ctx.HasMastery
		if not hasMastery or not hasMastery(pieceId) then
			return withCost("★ Mastery unlock")
		end
	end

	local needsBlueprintStock = def.RequiresBlueprint == true or def.MerchantExclusive == true
	if needsBlueprintStock then
		local bpFn = ctx.BlueprintCount
		local bp = if bpFn then bpFn(pieceId) else 0
		if bp <= 0 then
			if def.MerchantExclusive == true then
				return "★ Forge Merchant (mid-game)"
			end
			return withCost("★ Forge blueprint")
		end
	end

	if ctx.SkipMaterialCheck == true or needsBlueprintStock then
		return nil
	end
	if def.Unbuyable == true then
		return nil
	end

	local costTable = def.Cost
	local matFn = ctx.MaterialCount
	if type(costTable) == "table" and matFn then
		local shorts = if type(GameConfig.OreShortLabels) == "table" then GameConfig.OreShortLabels else {}
		for oreName, qty in pairs(costTable) do
			local need = math.max(0, math.floor(tonumber(qty) or 0))
			local have = math.max(0, math.floor(tonumber(matFn(tostring(oreName))) or 0))
			if have < need then
				local key = tostring(oreName)
				local short = if type(shorts[key]) == "string" then shorts[key] else key
				return ("Need %s%d (have %d)"):format(short, need, have)
			end
		end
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
