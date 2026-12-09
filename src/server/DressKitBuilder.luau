--!strict
--[[
	Procedural ServerStorage dress kits (Option B).
	Skips any kit name that already exists as a Model/BasePart in ServerStorage
	so manual Studio mesh imports always win.
]]

local ServerStorage = game:GetService("ServerStorage")

local DressKitBuilder = {}

local builtOnce = false

local ORANGE = Color3.fromRGB(255, 115, 25)
local MAGMA = Color3.fromRGB(255, 70, 35)
local CYAN = Color3.fromRGB(50, 225, 255)
local ICE_BLUE = Color3.fromRGB(170, 230, 255)
local VIOLET = Color3.fromRGB(165, 85, 255)
local IRON = Color3.fromRGB(48, 52, 60)
local IRON_LIGHT = Color3.fromRGB(78, 84, 94)
local BASALT = Color3.fromRGB(42, 38, 44)
local SAND = Color3.fromRGB(168, 140, 100)
local GOLD = Color3.fromRGB(255, 180, 55)

local function deco(
	parent: Instance,
	name: string,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	material: Enum.Material,
	transparency: number?
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.Massless = true
	p.CastShadow = true
	p.Transparency = transparency or 0
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local function wedge(
	parent: Instance,
	name: string,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	material: Enum.Material,
	transparency: number?
): WedgePart
	local p = Instance.new("WedgePart")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.Massless = true
	p.Transparency = transparency or 0
	p.Parent = parent
	return p
end

local function rootPart(model: Model, size: Vector3): Part
	local root = deco(model, "KitRoot", size, CFrame.new(), Color3.fromRGB(255, 255, 255), Enum.Material.SmoothPlastic, 1)
	root.CastShadow = false
	model.PrimaryPart = root
	return root
end

local function finishModel(model: Model, name: string)
	model.Name = name
	model.Parent = ServerStorage
end

local function alreadyExists(name: string): boolean
	local existing = ServerStorage:FindFirstChild(name, true)
	return existing ~= nil and (existing:IsA("Model") or existing:IsA("BasePart"))
end

local function buildHeavyPushGate()
	local m = Instance.new("Model")
	rootPart(m, Vector3.new(10, 10, 3))
	-- Pillars
	deco(m, "PillarL", Vector3.new(1.4, 10, 1.4), CFrame.new(-4.2, 0, 0), IRON, Enum.Material.DiamondPlate)
	deco(m, "PillarR", Vector3.new(1.4, 10, 1.4), CFrame.new(4.2, 0, 0), IRON, Enum.Material.DiamondPlate)
	deco(m, "PillarBandL", Vector3.new(1.7, 0.45, 1.7), CFrame.new(-4.2, 2.5, 0), IRON_LIGHT, Enum.Material.Metal)
	deco(m, "PillarBandR", Vector3.new(1.7, 0.45, 1.7), CFrame.new(4.2, 2.5, 0), IRON_LIGHT, Enum.Material.Metal)
	-- Lintel + rune strips
	deco(m, "Lintel", Vector3.new(9.2, 1.2, 1.6), CFrame.new(0, 4.4, 0), IRON, Enum.Material.Metal)
	deco(m, "RuneTop", Vector3.new(8.4, 0.18, 0.22), CFrame.new(0, 4.9, -0.75), ORANGE, Enum.Material.Neon)
	deco(m, "RuneL", Vector3.new(0.18, 7.5, 0.22), CFrame.new(-4.2, 0.2, -0.75), ORANGE, Enum.Material.Neon)
	deco(m, "RuneR", Vector3.new(0.18, 7.5, 0.22), CFrame.new(4.2, 0.2, -0.75), ORANGE, Enum.Material.Neon)
	deco(m, "Threshold", Vector3.new(8.4, 0.35, 1.2), CFrame.new(0, -4.7, 0), IRON_LIGHT, Enum.Material.DiamondPlate)
	finishModel(m, "PieceKit_HeavyPushGate")
end

local function buildSweeperBeam()
	local m = Instance.new("Model")
	rootPart(m, Vector3.new(12, 1.5, 3))
	deco(m, "Hub", Vector3.new(1.8, 1.8, 1.8), CFrame.new(), IRON, Enum.Material.DiamondPlate)
	deco(m, "HubBand", Vector3.new(2.1, 0.35, 2.1), CFrame.new(0, 0.1, 0), IRON_LIGHT, Enum.Material.Metal)
	deco(m, "Bar", Vector3.new(11.2, 0.55, 0.7), CFrame.new(), IRON, Enum.Material.Metal)
	deco(m, "CapL", Vector3.new(0.7, 1.1, 1.1), CFrame.new(-5.4, 0, 0), ORANGE, Enum.Material.Neon)
	deco(m, "CapR", Vector3.new(0.7, 1.1, 1.1), CFrame.new(5.4, 0, 0), ORANGE, Enum.Material.Neon)
	deco(m, "StripTop", Vector3.new(10.4, 0.12, 0.18), CFrame.new(0, 0.4, 0), ORANGE, Enum.Material.Neon)
	deco(m, "RivetL", Vector3.new(0.35, 0.35, 0.35), CFrame.new(-2.2, 0.55, 0), IRON_LIGHT, Enum.Material.Metal)
	deco(m, "RivetR", Vector3.new(0.35, 0.35, 0.35), CFrame.new(2.2, 0.55, 0), IRON_LIGHT, Enum.Material.Metal)
	finishModel(m, "PieceKit_SweeperBeam")
end

local function buildCollapsingMagma()
	local m = Instance.new("Model")
	rootPart(m, Vector3.new(10, 1.2, 10))
	deco(m, "BasaltSlab", Vector3.new(9.6, 0.85, 9.6), CFrame.new(0, -0.1, 0), BASALT, Enum.Material.Basalt)
	deco(m, "Border", Vector3.new(10, 0.35, 10), CFrame.new(0, -0.35, 0), Color3.fromRGB(70, 62, 58), Enum.Material.Slate)
	deco(m, "CrackA", Vector3.new(6.5, 0.12, 0.28), CFrame.new(-0.4, 0.35, 0.6) * CFrame.Angles(0, math.rad(18), 0), MAGMA, Enum.Material.Neon)
	deco(m, "CrackB", Vector3.new(4.8, 0.12, 0.22), CFrame.new(1.2, 0.35, -1.4) * CFrame.Angles(0, math.rad(-32), 0), MAGMA, Enum.Material.Neon)
	deco(m, "CrackC", Vector3.new(3.4, 0.12, 0.2), CFrame.new(-2.1, 0.35, -2.0) * CFrame.Angles(0, math.rad(55), 0), ORANGE, Enum.Material.Neon)
	deco(m, "EmberPool", Vector3.new(2.2, 0.15, 2.2), CFrame.new(0.5, 0.4, 0.2), ORANGE, Enum.Material.Neon, 0.15)
	finishModel(m, "PieceKit_CollapsingMagma")
end

local function buildGlacierSlalom()
	local m = Instance.new("Model")
	rootPart(m, Vector3.new(10, 1, 14))
	deco(m, "FrostBase", Vector3.new(9.4, 0.55, 13.2), CFrame.new(0, -0.15, 0), Color3.fromRGB(210, 230, 245), Enum.Material.Snow)
	deco(m, "StoneShelf", Vector3.new(9.6, 0.3, 13.4), CFrame.new(0, -0.4, 0), Color3.fromRGB(150, 165, 180), Enum.Material.Slate)
	-- Crystal spires (angled)
	wedge(m, "SpireA", Vector3.new(1.6, 4.2, 1.6), CFrame.new(-2.8, 1.8, -3.2) * CFrame.Angles(0, math.rad(20), math.rad(12)), ICE_BLUE, Enum.Material.Ice, 0.2)
	wedge(m, "SpireB", Vector3.new(1.3, 5.0, 1.3), CFrame.new(2.4, 2.2, -1.0) * CFrame.Angles(0, math.rad(-35), math.rad(-10)), CYAN, Enum.Material.Glass, 0.25)
	wedge(m, "SpireC", Vector3.new(1.1, 3.6, 1.1), CFrame.new(-1.2, 1.5, 3.5) * CFrame.Angles(0, math.rad(48), math.rad(8)), ICE_BLUE, Enum.Material.Ice, 0.22)
	wedge(m, "SpireD", Vector3.new(0.9, 3.0, 0.9), CFrame.new(3.0, 1.2, 4.0) * CFrame.Angles(0, math.rad(10), math.rad(-14)), CYAN, Enum.Material.Glass, 0.28)
	deco(m, "CrystalGlow", Vector3.new(1.2, 0.2, 1.2), CFrame.new(0.2, 0.2, 0), CYAN, Enum.Material.Neon, 0.35)
	finishModel(m, "PieceKit_GlacierSlalom")
end

local function buildBoulderPushGate()
	local m = Instance.new("Model")
	rootPart(m, Vector3.new(10, 12, 4))
	deco(m, "RailL", Vector3.new(1.2, 11.5, 1.0), CFrame.new(-4.2, 0, 0), SAND, Enum.Material.Sandstone)
	deco(m, "RailR", Vector3.new(1.2, 11.5, 1.0), CFrame.new(4.2, 0, 0), SAND, Enum.Material.Sandstone)
	deco(m, "RailCapL", Vector3.new(1.5, 0.5, 1.3), CFrame.new(-4.2, 5.5, 0), Color3.fromRGB(120, 100, 80), Enum.Material.Slate)
	deco(m, "RailCapR", Vector3.new(1.5, 0.5, 1.3), CFrame.new(4.2, 5.5, 0), Color3.fromRGB(120, 100, 80), Enum.Material.Slate)
	-- Faceted boulder core
	deco(m, "BoulderCore", Vector3.new(5.2, 5.8, 3.2), CFrame.new(0, -0.5, 0), Color3.fromRGB(110, 100, 95), Enum.Material.Rock)
	deco(m, "BoulderFacetA", Vector3.new(3.4, 2.8, 2.4), CFrame.new(-1.2, 1.6, 0.4) * CFrame.Angles(math.rad(18), math.rad(25), 0), Color3.fromRGB(95, 90, 88), Enum.Material.Slate)
	deco(m, "BoulderFacetB", Vector3.new(2.8, 2.4, 2.2), CFrame.new(1.4, -2.0, -0.3) * CFrame.Angles(math.rad(-12), math.rad(-20), 0), Color3.fromRGB(125, 115, 105), Enum.Material.Rock)
	deco(m, "StrapMid", Vector3.new(5.6, 0.35, 3.4), CFrame.new(0, 0.4, 0), IRON, Enum.Material.Metal)
	deco(m, "StrapLow", Vector3.new(5.4, 0.3, 3.2), CFrame.new(0, -2.2, 0), IRON_LIGHT, Enum.Material.Metal)
	finishModel(m, "PieceKit_BoulderPushGate")
end

local function buildGravityInverter()
	local m = Instance.new("Model")
	rootPart(m, Vector3.new(10, 1.4, 10))
	deco(m, "Plinth", Vector3.new(4.5, 0.55, 4.5), CFrame.new(0, -0.35, 0), Color3.fromRGB(70, 65, 85), Enum.Material.Slate)
	deco(m, "PlinthRim", Vector3.new(5.2, 0.2, 5.2), CFrame.new(0, -0.55, 0), IRON, Enum.Material.Metal)
	deco(m, "RingOuter", Vector3.new(7.2, 0.22, 7.2), CFrame.new(0, 1.4, 0), VIOLET, Enum.Material.Neon, 0.15)
	deco(m, "RingInner", Vector3.new(4.6, 0.18, 4.6), CFrame.new(0, 2.0, 0), CYAN, Enum.Material.Neon, 0.2)
	deco(m, "CrystalCore", Vector3.new(1.6, 2.4, 1.6), CFrame.new(0, 2.6, 0) * CFrame.Angles(0, math.rad(45), math.rad(18)), Color3.fromRGB(210, 160, 255), Enum.Material.Glass, 0.25)
	deco(m, "CoreGlow", Vector3.new(0.9, 0.9, 0.9), CFrame.new(0, 2.6, 0), VIOLET, Enum.Material.Neon, 0.1)
	finishModel(m, "PieceKit_GravityInverter")
end

local function buildWraparoundWall()
	local m = Instance.new("Model")
	rootPart(m, Vector3.new(14, 8, 2))
	deco(m, "WallFace", Vector3.new(13.4, 7.6, 1.2), CFrame.new(0, 0, 0.15), Color3.fromRGB(88, 95, 110), Enum.Material.Slate)
	deco(m, "IronClad", Vector3.new(13.6, 1.0, 1.5), CFrame.new(0, 3.2, 0), IRON, Enum.Material.Metal)
	deco(m, "IronCladLow", Vector3.new(13.6, 0.7, 1.5), CFrame.new(0, -3.3, 0), IRON, Enum.Material.DiamondPlate)
	deco(m, "GripRailHigh", Vector3.new(12.8, 0.22, 0.35), CFrame.new(0, 2.0, -0.7), IRON_LIGHT, Enum.Material.Metal)
	deco(m, "GripRailMid", Vector3.new(12.8, 0.22, 0.35), CFrame.new(0, 0.2, -0.7), IRON_LIGHT, Enum.Material.Metal)
	deco(m, "GripRailLow", Vector3.new(12.8, 0.22, 0.35), CFrame.new(0, -1.6, -0.7), IRON_LIGHT, Enum.Material.Metal)
	deco(m, "CornerL", Vector3.new(0.55, 7.8, 1.6), CFrame.new(-6.6, 0, 0), IRON, Enum.Material.Metal)
	deco(m, "CornerR", Vector3.new(0.55, 7.8, 1.6), CFrame.new(6.6, 0, 0), IRON, Enum.Material.Metal)
	deco(m, "RivetTL", Vector3.new(0.35, 0.35, 0.35), CFrame.new(-6.5, 3.4, -0.6), Color3.fromRGB(160, 160, 170), Enum.Material.Metal)
	deco(m, "RivetTR", Vector3.new(0.35, 0.35, 0.35), CFrame.new(6.5, 3.4, -0.6), Color3.fromRGB(160, 160, 170), Enum.Material.Metal)
	finishModel(m, "PieceKit_WraparoundWall")
end

local function buildWindUpdraft()
	local m = Instance.new("Model")
	rootPart(m, Vector3.new(8, 1, 8))
	deco(m, "Collar", Vector3.new(7.6, 0.55, 7.6), CFrame.new(0, -0.15, 0), Color3.fromRGB(120, 125, 135), Enum.Material.Slate)
	-- Octagon-ish bevels via corner pads
	for i = 0, 7 do
		local a = i * (math.pi * 2 / 8)
		local x = math.cos(a) * 3.2
		local z = math.sin(a) * 3.2
		deco(m, "Oct_" .. i, Vector3.new(1.5, 0.45, 0.7), CFrame.new(x, -0.1, z) * CFrame.Angles(0, -a, 0), Color3.fromRGB(100, 108, 118), Enum.Material.Concrete)
	end
	deco(m, "LouverA", Vector3.new(5.2, 0.12, 0.55), CFrame.new(0, 0.25, -1.1), IRON, Enum.Material.Metal)
	deco(m, "LouverB", Vector3.new(5.2, 0.12, 0.55), CFrame.new(0, 0.25, 0), IRON, Enum.Material.Metal)
	deco(m, "LouverC", Vector3.new(5.2, 0.12, 0.55), CFrame.new(0, 0.25, 1.1), IRON, Enum.Material.Metal)
	deco(m, "ChevronN", Vector3.new(1.4, 0.12, 0.35), CFrame.new(0, 0.4, -2.6), CYAN, Enum.Material.Neon)
	deco(m, "ChevronS", Vector3.new(1.4, 0.12, 0.35), CFrame.new(0, 0.4, 2.6), CYAN, Enum.Material.Neon)
	deco(m, "ChevronE", Vector3.new(0.35, 0.12, 1.4), CFrame.new(2.6, 0.4, 0), CYAN, Enum.Material.Neon)
	deco(m, "ChevronW", Vector3.new(0.35, 0.12, 1.4), CFrame.new(-2.6, 0.4, 0), CYAN, Enum.Material.Neon)
	finishModel(m, "PieceKit_WindUpdraft")
end

local function buildCoreCrucible()
	local m = Instance.new("Model")
	rootPart(m, Vector3.new(5, 5.5, 5))
	deco(m, "PedestalBase", Vector3.new(4.6, 0.55, 4.6), CFrame.new(0, -2.4, 0), SAND, Enum.Material.Sandstone)
	deco(m, "PedestalMid", Vector3.new(3.6, 0.7, 3.6), CFrame.new(0, -1.85, 0), Color3.fromRGB(140, 115, 85), Enum.Material.Sandstone)
	deco(m, "Cauldron", Vector3.new(3.4, 2.0, 3.4), CFrame.new(0, -0.4, 0), IRON, Enum.Material.Metal)
	deco(m, "CauldronRim", Vector3.new(3.8, 0.35, 3.8), CFrame.new(0, 0.55, 0), IRON_LIGHT, Enum.Material.DiamondPlate)
	deco(m, "MoltenCore", Vector3.new(2.4, 1.3, 2.4), CFrame.new(0, 0.15, 0), GOLD, Enum.Material.Neon, 0.05)
	deco(m, "EmberGlow", Vector3.new(1.4, 0.6, 1.4), CFrame.new(0, 0.85, 0), ORANGE, Enum.Material.Neon, 0.2)
	deco(m, "BracketL", Vector3.new(0.35, 1.6, 0.55), CFrame.new(-1.9, 0.1, 0), IRON, Enum.Material.Metal)
	deco(m, "BracketR", Vector3.new(0.35, 1.6, 0.55), CFrame.new(1.9, 0.1, 0), IRON, Enum.Material.Metal)
	deco(m, "HandleL", Vector3.new(0.3, 0.3, 1.4), CFrame.new(-2.2, 0.7, 0), IRON_LIGHT, Enum.Material.Metal)
	deco(m, "HandleR", Vector3.new(0.3, 0.3, 1.4), CFrame.new(2.2, 0.7, 0), IRON_LIGHT, Enum.Material.Metal)
	local light = Instance.new("PointLight")
	light.Name = "CrucibleLight"
	light.Color = GOLD
	light.Brightness = 2.2
	light.Range = 14
	light.Parent = m:FindFirstChild("MoltenCore")
	finishModel(m, "GymKit_CoreCrucible")
end

local KIT_BUILDERS: { [string]: () -> () } = {
	PieceKit_HeavyPushGate = buildHeavyPushGate,
	PieceKit_SweeperBeam = buildSweeperBeam,
	PieceKit_CollapsingMagma = buildCollapsingMagma,
	PieceKit_GlacierSlalom = buildGlacierSlalom,
	PieceKit_BoulderPushGate = buildBoulderPushGate,
	PieceKit_GravityInverter = buildGravityInverter,
	PieceKit_WraparoundWall = buildWraparoundWall,
	PieceKit_WindUpdraft = buildWindUpdraft,
	GymKit_CoreCrucible = buildCoreCrucible,
}

function DressKitBuilder.EnsureAll(): { created: number, skipped: number }
	local created = 0
	local skipped = 0
	for name, builder in pairs(KIT_BUILDERS) do
		if alreadyExists(name) then
			skipped += 1
		else
			builder()
			created += 1
		end
	end
	if not builtOnce or created > 0 then
		print(("[DressKitBuilder] Kits ready — created %d, skipped %d (manual overrides win)"):format(created, skipped))
	end
	builtOnce = true
	return { created = created, skipped = skipped }
end

function DressKitBuilder.GetKitNames(): { string }
	local names = {}
	for name in pairs(KIT_BUILDERS) do
		table.insert(names, name)
	end
	table.sort(names)
	return names
end

return DressKitBuilder
