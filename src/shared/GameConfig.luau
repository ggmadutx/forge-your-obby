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

-- MiningService reads ore defs from GameConfig.Ores (MaxHP / MinUpperStat / BaseYield / RespawnSeconds)
GameConfig.Ores = {
	Iron = { MaxHP = 30, BaseYield = 2, RespawnSeconds = 4, MinUpperStat = 0 },
	Titanium = { MaxHP = 60, BaseYield = 2, RespawnSeconds = 6, MinUpperStat = 15 },
	Obsidian = { MaxHP = 100, BaseYield = 2, RespawnSeconds = 8, MinUpperStat = 30 },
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

GameConfig.ObbyPieces = {
	StoneBlock = { Cost = { Iron = 2 }, RequiredAbility = nil, RequiredObbyCapTier = 1 },
	HeavyPushGate = { Cost = { Iron = 6, Titanium = 1 }, RequiredAbility = "HeavyPush", RequiredObbyCapTier = 1 },
	HighLedge = { Cost = { Titanium = 3 }, RequiredAbility = "HighJump", RequiredObbyCapTier = 1 },
	DashGap = { Cost = { Titanium = 4, Obsidian = 1 }, RequiredAbility = "AirDash", RequiredObbyCapTier = 1 },
	BouncePad = { Cost = { Titanium = 2, Obsidian = 1 }, RequiredAbility = nil, RequiredObbyCapTier = 1 },
	SpeedStrip = { Cost = { Iron = 3, Titanium = 2 }, RequiredAbility = nil, RequiredObbyCapTier = 1 },
	GoldenTrophyRing = {
		Cost = { Titanium = 5, Obsidian = 3 },
		RequiredAbility = nil,
		RequiredObbyCapTier = 1,
		MerchantExclusive = true,
		TrophyMultiplier = 2.0,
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
	},
}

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
