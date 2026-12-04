--!strict
local GameConfig = {}

export type OreDef = {
	MaxHP: number,
	BaseYield: number,
	RespawnSeconds: number,
	MinUpperStat: number,
}

export type MutationDef = {
	YieldMultiplier: number,
	Color: Color3,
}

GameConfig.Ores = {
	Iron = {
		MaxHP = 30,
		BaseYield = 2,
		RespawnSeconds = 6,
		MinUpperStat = 0,
	},
	Titanium = {
		MaxHP = 90,
		BaseYield = 2,
		RespawnSeconds = 10,
		MinUpperStat = 25,
	},
	Obsidian = {
		MaxHP = 240,
		BaseYield = 3,
		RespawnSeconds = 15,
		MinUpperStat = 75,
	},
} :: { [string]: OreDef }

GameConfig.NodeMutations = {
	Normal = { YieldMultiplier = 1, Color = Color3.fromRGB(163, 162, 165) },
	Gold = { YieldMultiplier = 2, Color = Color3.fromRGB(255, 200, 45) },
	Supercharged = { YieldMultiplier = 3, Color = Color3.fromRGB(0, 235, 255) },
} :: { [string]: MutationDef }

GameConfig.Mining = {
	MaxReach = 18,
	SwingCooldown = 0.35,
	BaseDamage = 8,
	UpperDamageScale = 0.5,
}

GameConfig.GymEquipment = {
	AnvilDumbbells = {
		Stat = "Upper",
		XPPerRep = 12,
		Cost = { Iron = 8 },
		AbilityUnlock = { Name = "HeavyPush", Stat = "Upper", Required = 25 },
	},
	PistonSquatRack = {
		Stat = "Lower",
		XPPerRep = 14,
		Cost = { Iron = 12, Titanium = 2 },
		AbilityUnlock = { Name = "HighJump", Stat = "Lower", Required = 25 },
	},
	TurbineTreadmill = {
		Stat = "Cardio",
		XPPerRep = 15,
		Cost = { Iron = 10, Titanium = 4 },
		AbilityUnlock = { Name = "AirDash", Stat = "Cardio", Required = 25 },
	},
}

GameConfig.ObbyPieces = {
	StoneBlock = { Cost = { Iron = 2 }, RequiredAbility = nil },
	HeavyPushGate = { Cost = { Iron = 6, Titanium = 1 }, RequiredAbility = "HeavyPush" },
	HighLedge = { Cost = { Titanium = 3 }, RequiredAbility = "HighJump" },
	DashGap = { Cost = { Titanium = 4, Obsidian = 1 }, RequiredAbility = "AirDash" },
}

return GameConfig
