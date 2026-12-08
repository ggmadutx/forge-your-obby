--!strict
-- Single source of truth for obby piece Size / Color / YOffset (server place + client ghosts).

export type PieceSpec = {
	Size: Vector3,
	Color: Color3,
	YOffset: number,
}

local PieceSpecs: { [string]: PieceSpec } = {
	StoneBlock = {
		Size = Vector3.new(10, 1, 10),
		Color = Color3.fromRGB(130, 134, 142),
		YOffset = 0.6,
	},
	HeavyPushGate = {
		Size = Vector3.new(10, 10, 3),
		Color = Color3.fromRGB(205, 92, 52),
		YOffset = 6,
	},
	HighLedge = {
		Size = Vector3.new(10, 2, 10),
		Color = Color3.fromRGB(66, 175, 115),
		YOffset = 10,
	},
	DashGap = {
		Size = Vector3.new(10, 2, 8),
		Color = Color3.fromRGB(56, 165, 235),
		YOffset = 6,
	},
	BouncePad = {
		Size = Vector3.new(10, 1.2, 10),
		Color = Color3.fromRGB(255, 140, 220),
		YOffset = 0.7,
	},
	SpeedStrip = {
		Size = Vector3.new(10, 0.8, 14),
		Color = Color3.fromRGB(255, 230, 80),
		YOffset = 0.5,
	},
	GoldenTrophyRing = {
		Size = Vector3.new(10, 4, 2),
		Color = Color3.fromRGB(255, 205, 50),
		YOffset = 3,
	},
	SweeperBeam = {
		Size = Vector3.new(12, 1.5, 3),
		Color = Color3.fromRGB(255, 120, 70),
		YOffset = 4,
	},
	ConveyorBridge = {
		Size = Vector3.new(10, 1, 16),
		Color = Color3.fromRGB(90, 110, 130),
		YOffset = 0.6,
	},
	CollapsingMagma = {
		Size = Vector3.new(10, 1.2, 10),
		Color = Color3.fromRGB(255, 70, 35),
		YOffset = 0.7,
	},
	WindUpdraft = {
		Size = Vector3.new(8, 1, 8),
		Color = Color3.fromRGB(140, 230, 255),
		YOffset = 0.5,
	},
	BoulderPushGate = {
		Size = Vector3.new(10, 12, 4),
		Color = Color3.fromRGB(120, 95, 75),
		YOffset = 7,
	},
	GlacierSlalom = {
		Size = Vector3.new(10, 1, 14),
		Color = Color3.fromRGB(170, 230, 255),
		YOffset = 0.55,
	},
	GravityInverter = {
		Size = Vector3.new(10, 1.4, 10),
		Color = Color3.fromRGB(190, 100, 255),
		YOffset = 0.8,
	},
	WraparoundWall = {
		Size = Vector3.new(14, 8, 2),
		Color = Color3.fromRGB(80, 90, 110),
		YOffset = 5,
	},
	HeadhitterArch = {
		Size = Vector3.new(10, 3, 8),
		Color = Color3.fromRGB(210, 180, 120),
		YOffset = 9,
	},
	IllusionSplitBridge = {
		Size = Vector3.new(5, 1, 14),
		Color = Color3.fromRGB(180, 160, 255),
		YOffset = 0.6,
	},
}

return PieceSpecs
