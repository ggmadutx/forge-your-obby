--!strict
--[[
	Sprint 02A — Industrial Fantasy Playground world identity.
	Procedural landmark / arena / resource dress kits (decorative only).
	Studio may override by placing Models in ServerStorage with matching names.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)

local WorldIdentityBuilder = {}

-- Industrial Fantasy palette
local STEEL = Color3.fromRGB(52, 58, 68)
local STEEL_LIGHT = Color3.fromRGB(88, 96, 110)
local OBSIDIAN = Color3.fromRGB(28, 30, 38)
local ELECTRIC = Color3.fromRGB(48, 196, 255)
local MOLTEN = Color3.fromRGB(255, 168, 48)
local GOLD = Color3.fromRGB(255, 196, 72)
local EMBER = Color3.fromRGB(255, 96, 36)
local NATURAL = Color3.fromRGB(72, 140, 78)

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

local function collideBase(
	parent: Instance,
	name: string,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	material: Enum.Material
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material
	p.Anchored = true
	p.CanCollide = true
	p.CanTouch = false
	p.CanQuery = true
	p.CastShadow = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local function pointLight(parent: BasePart, color: Color3, brightness: number, range: number)
	local light = Instance.new("PointLight")
	light.Color = color
	light.Brightness = brightness
	light.Range = range
	light.Parent = parent
end

local function tryStudioOverride(parent: Instance, templateName: string, instanceName: string, worldCf: CFrame): boolean
	local template = ServerStorage:FindFirstChild(templateName, true)
	if not (template and (template:IsA("Model") or template:IsA("BasePart"))) then
		return false
	end
	local clone = template:Clone()
	clone.Name = instanceName
	if clone:IsA("Model") then
		clone:PivotTo(worldCf)
	else
		(clone :: BasePart).CFrame = worldCf
	end
	clone.Parent = parent
	return true
end

----------------------------------------------------------------------
-- Grand Forge (plaza landmark)
----------------------------------------------------------------------

function WorldIdentityBuilder.BuildGrandForge(parent: Instance, worldCf: CFrame): Model
	local existing = parent:FindFirstChild("GrandForge")
	if existing then
		existing:Destroy()
	end
	-- Remove legacy small anvil if present
	local legacy = parent:FindFirstChild("PlazaAnvil")
	if legacy then
		legacy:Destroy()
	end
	for _, child in ipairs(parent:GetChildren()) do
		if string.sub(child.Name, 1, 10) == "PlazaAnvil" then
			child:Destroy()
		end
	end

	if tryStudioOverride(parent, "GrandForge", "GrandForge", worldCf) then
		local override = parent:FindFirstChild("GrandForge")
		if override and override:IsA("Model") then
			return override
		end
	end

	local model = Instance.new("Model")
	model.Name = "GrandForge"
	model:SetAttribute("WorldIdentity", "GrandForge")
	model.Parent = parent

	-- Pedestal (only intentional collision — keeps silhouette walkable around)
	collideBase(model, "Pedestal", Vector3.new(14, 2.2, 14), worldCf * CFrame.new(0, 1.1, 0), STEEL, Enum.Material.DiamondPlate)
	deco(model, "PedestalTrim", Vector3.new(14.6, 0.35, 14.6), worldCf * CFrame.new(0, 2.25, 0), GOLD, Enum.Material.Metal)
	deco(model, "PedestalRing", Vector3.new(12.5, 0.2, 12.5), worldCf * CFrame.new(0, 2.35, 0), ELECTRIC, Enum.Material.Neon, 0.35)

	-- Monumental anvil
	deco(model, "AnvilBody", Vector3.new(8.5, 4.2, 5.2), worldCf * CFrame.new(0, 4.8, 0), STEEL, Enum.Material.Metal)
	deco(model, "AnvilFace", Vector3.new(9.2, 1.4, 5.8), worldCf * CFrame.new(0, 6.6, 0), STEEL_LIGHT, Enum.Material.DiamondPlate)
	deco(model, "AnvilHorn", Vector3.new(5.5, 1.8, 2.4), worldCf * CFrame.new(5.2, 6.2, 0), STEEL_LIGHT, Enum.Material.Metal)
	deco(model, "AnvilHeel", Vector3.new(3.2, 2.4, 3.6), worldCf * CFrame.new(-4.2, 4.2, 0), STEEL, Enum.Material.Metal)
	deco(model, "AnvilGoldBand", Vector3.new(9.0, 0.28, 5.5), worldCf * CFrame.new(0, 5.5, 0), GOLD, Enum.Material.Neon, 0.05)
	deco(model, "AnvilBlueVein", Vector3.new(7.5, 0.16, 0.22), worldCf * CFrame.new(0, 6.95, -2.7), ELECTRIC, Enum.Material.Neon, 0.1)

	-- Furnace stack (behind anvil, south)
	deco(model, "FurnaceBase", Vector3.new(6, 5, 5), worldCf * CFrame.new(0, 3.5, 7.5), OBSIDIAN, Enum.Material.Basalt)
	deco(model, "FurnaceMouth", Vector3.new(3.6, 2.4, 0.4), worldCf * CFrame.new(0, 3.2, 5.0), MOLTEN, Enum.Material.Neon, 0.15)
	local mouthGlow = deco(model, "FurnaceGlow", Vector3.new(2.8, 1.6, 1.2), worldCf * CFrame.new(0, 3.2, 5.6), EMBER, Enum.Material.Neon, 0.25)
	pointLight(mouthGlow, Color3.fromRGB(255, 150, 55), 2.2, 42)
	mouthGlow:SetAttribute("FxPulse", "Furnace")
	deco(model, "Chimney", Vector3.new(3.2, 10, 3.2), worldCf * CFrame.new(0, 10, 8.2), STEEL, Enum.Material.Metal)
	deco(model, "ChimneyCap", Vector3.new(4.2, 0.6, 4.2), worldCf * CFrame.new(0, 15.2, 8.2), STEEL_LIGHT, Enum.Material.DiamondPlate)
	local ember = deco(model, "ChimneyEmber", Vector3.new(2.2, 1.4, 2.2), worldCf * CFrame.new(0, 16.2, 8.2), EMBER, Enum.Material.Neon, 0.2)
	pointLight(ember, Color3.fromRGB(255, 120, 40), 1.6, 28)
	ember:SetAttribute("FxPulse", "Ember")

	-- Mechanical supports + gears
	deco(model, "SupportL", Vector3.new(1.2, 9, 1.2), worldCf * CFrame.new(-7.5, 5.5, 2), STEEL, Enum.Material.Metal)
	deco(model, "SupportR", Vector3.new(1.2, 9, 1.2), worldCf * CFrame.new(7.5, 5.5, 2), STEEL, Enum.Material.Metal)
	deco(model, "CrossBeam", Vector3.new(16, 0.8, 0.8), worldCf * CFrame.new(0, 9.8, 2), STEEL_LIGHT, Enum.Material.Metal)
	local gearA = deco(model, "GearA", Vector3.new(3.4, 0.6, 3.4), worldCf * CFrame.new(-7.5, 7.2, 2), STEEL_LIGHT, Enum.Material.DiamondPlate)
	gearA:SetAttribute("FxSpin", "GearSlow")
	local gearB = deco(model, "GearB", Vector3.new(2.4, 0.5, 2.4), worldCf * CFrame.new(7.5, 6.6, 2), STEEL_LIGHT, Enum.Material.DiamondPlate)
	gearB:SetAttribute("FxSpin", "GearFast")

	-- Oversized mechanical hammer (client rotates HammerRig about pivot)
	local hammerRig = Instance.new("Model")
	hammerRig.Name = "HammerRig"
	hammerRig:SetAttribute("FxHammerRig", true)
	hammerRig.Parent = model
	local hammerPivot = deco(hammerRig, "HammerPivot", Vector3.new(1.2, 1.2, 1.2), worldCf * CFrame.new(-1.5, 11.5, -1.5), STEEL, Enum.Material.Metal, 1)
	hammerPivot.CastShadow = false
	hammerRig.PrimaryPart = hammerPivot
	deco(hammerRig, "HammerArm", Vector3.new(1.1, 10, 1.1), worldCf * CFrame.new(-1.5, 7.2, -1.5), STEEL, Enum.Material.Metal)
	deco(hammerRig, "HammerHead", Vector3.new(4.5, 2.8, 2.8), worldCf * CFrame.new(-1.5, 2.8, -1.5), STEEL_LIGHT, Enum.Material.DiamondPlate)
	deco(hammerRig, "HammerFace", Vector3.new(4.7, 0.35, 2.9), worldCf * CFrame.new(-1.5, 1.5, -1.5), GOLD, Enum.Material.Neon, 0.1)

	-- Electric-blue energy accents
	local core = deco(model, "EnergyCore", Vector3.new(1.8, 1.8, 1.8), worldCf * CFrame.new(0, 8.2, 0), ELECTRIC, Enum.Material.Neon, 0.15)
	pointLight(core, ELECTRIC, 1.8, 36)
	core:SetAttribute("FxPulse", "Energy")
	deco(model, "EnergyArcL", Vector3.new(0.25, 6, 0.25), worldCf * CFrame.new(-5, 6, -3) * CFrame.Angles(0, 0, math.rad(18)), ELECTRIC, Enum.Material.Neon, 0.25)
	deco(model, "EnergyArcR", Vector3.new(0.25, 6, 0.25), worldCf * CFrame.new(5, 6, -3) * CFrame.Angles(0, 0, math.rad(-18)), ELECTRIC, Enum.Material.Neon, 0.25)

	-- Controlled spark markers (client particles)
	for i = 1, 4 do
		local ang = (i - 1) * (math.pi * 0.5)
		local spark = deco(
			model,
			"Spark_" .. i,
			Vector3.new(0.4, 0.4, 0.4),
			worldCf * CFrame.new(math.cos(ang) * 3.5, 7.2, math.sin(ang) * 2.2 - 0.5),
			MOLTEN,
			Enum.Material.Neon,
			0.4
		)
		spark:SetAttribute("FxSpark", true)
	end

	-- Landmark plaque (non-blocking)
	local plaque = deco(model, "IdentityPlaque", Vector3.new(8, 1.2, 0.3), worldCf * CFrame.new(0, 3.4, -7.2), OBSIDIAN, Enum.Material.SmoothPlastic)
	local gui = Instance.new("SurfaceGui")
	gui.Name = "GrandForgePlaque"
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.Parent = plaque
	local title = Instance.new("TextLabel")
	title.Size = UDim2.fromScale(1, 1)
	title.BackgroundTransparency = 1
	title.Font = Enum.Font.GothamBlack
	title.TextScaled = true
	title.TextColor3 = GOLD
	title.Text = "THE GRAND FORGE"
	title.Parent = gui

	CollectionService:AddTag(model, "WorldIdentityLandmark")
	return model
end

----------------------------------------------------------------------
-- Architect arena kit (per player lane — decorative)
----------------------------------------------------------------------

local function arenaPalette(verified: boolean): (Color3, Color3)
	if verified then
		return GOLD, ELECTRIC
	end
	return STEEL_LIGHT, ELECTRIC
end

function WorldIdentityBuilder.DressArchitectArena(
	folder: Folder,
	origin: Vector3,
	ownerName: string,
	segmentCount: number,
	finishCf: CFrame?,
	facingAfter: string?,
	courseVerified: boolean,
	isShowcase: boolean,
	architectTitle: string?
)
	local existing = folder:FindFirstChild("ArenaDress")
	if existing then
		existing:Destroy()
	end

	local dress = Instance.new("Folder")
	dress.Name = "ArenaDress"
	dress.Parent = folder

	local accent, energy = arenaPalette(courseVerified == true)
	local runSign = if type(GameConfig.GetLaneRunSign) == "function" then GameConfig.GetLaneRunSign() else 1
	local halfX = math.min(11, tonumber(GameConfig.ObbyLayout and GameConfig.ObbyLayout.PlotHalfX) or 12) - 1
	local startCf = CFrame.new(origin)

	-- Entrance pylons flanking StartPad (outside 12×12 pad)
	deco(dress, "GatePostL", Vector3.new(1.4, 8, 1.4), startCf * CFrame.new(-7.2, 4, -runSign * 1.5), STEEL, Enum.Material.Metal)
	deco(dress, "GatePostR", Vector3.new(1.4, 8, 1.4), startCf * CFrame.new(7.2, 4, -runSign * 1.5), STEEL, Enum.Material.Metal)
	deco(dress, "GateCapL", Vector3.new(1.8, 0.5, 1.8), startCf * CFrame.new(-7.2, 8.2, -runSign * 1.5), accent, Enum.Material.Neon, 0.1)
	deco(dress, "GateCapR", Vector3.new(1.8, 0.5, 1.8), startCf * CFrame.new(7.2, 8.2, -runSign * 1.5), accent, Enum.Material.Neon, 0.1)
	deco(dress, "GateLintel", Vector3.new(15.2, 0.7, 1.0), startCf * CFrame.new(0, 8.0, -runSign * 1.5), STEEL_LIGHT, Enum.Material.DiamondPlate)
	local lintelGlow = deco(dress, "GateLintelGlow", Vector3.new(14, 0.18, 0.25), startCf * CFrame.new(0, 8.35, -runSign * 1.5), energy, Enum.Material.Neon, 0.2)
	lintelGlow:SetAttribute("FxPulse", "ArenaGate")

	-- Nameplate
	local plate = deco(dress, "ArchitectPlate", Vector3.new(10, 1.6, 0.35), startCf * CFrame.new(0, 9.2, -runSign * 1.5), OBSIDIAN, Enum.Material.SmoothPlastic)
	local plateGui = Instance.new("SurfaceGui")
	plateGui.Face = Enum.NormalId.Front
	plateGui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	plateGui.PixelsPerStud = 35
	plateGui.Parent = plate
	local plateText = Instance.new("TextLabel")
	plateText.Size = UDim2.fromScale(1, 1)
	plateText.BackgroundTransparency = 1
	plateText.Font = Enum.Font.GothamBold
	plateText.TextScaled = true
	plateText.TextColor3 = if isShowcase then MOLTEN else accent
	local titleBit = if type(architectTitle) == "string" and architectTitle ~= "" and not isShowcase
		then (architectTitle .. " · ")
		else ""
	local label = if isShowcase then ("SHOWCASE · " .. ownerName) else (titleBit .. ownerName .. "'s Arena")
	if courseVerified then
		label = "★ " .. label
	end
	plateText.Text = label
	plateText.Parent = plateGui

	-- Foundation skirt under start (no collision bump)
	deco(dress, "Foundation", Vector3.new(16, 0.4, 16), startCf * CFrame.new(0, -0.35, 0), STEEL, Enum.Material.DiamondPlate, 0.15)

	-- Plot boundary rails (outside run corridor; CanCollide false)
	local depth = math.clamp(8 + segmentCount * 16, 24, 200)
	deco(dress, "BoundL", Vector3.new(0.35, 1.2, depth), startCf * CFrame.new(-halfX, 0.8, runSign * depth * 0.45), STEEL, Enum.Material.Metal, 0.25)
	deco(dress, "BoundR", Vector3.new(0.35, 1.2, depth), startCf * CFrame.new(halfX, 0.8, runSign * depth * 0.45), STEEL, Enum.Material.Metal, 0.25)
	deco(dress, "BoundAccentL", Vector3.new(0.12, 0.2, depth * 0.9), startCf * CFrame.new(-halfX, 1.3, runSign * depth * 0.45), energy, Enum.Material.Neon, 0.45)
	deco(dress, "BoundAccentR", Vector3.new(0.12, 0.2, depth * 0.9), startCf * CFrame.new(halfX, 1.3, runSign * depth * 0.45), energy, Enum.Material.Neon, 0.45)

	-- Finish framing
	if finishCf then
		deco(dress, "FinishPostL", Vector3.new(1.2, 7, 1.2), finishCf * CFrame.new(-6.5, 3.5, 0), STEEL, Enum.Material.Metal)
		deco(dress, "FinishPostR", Vector3.new(1.2, 7, 1.2), finishCf * CFrame.new(6.5, 3.5, 0), STEEL, Enum.Material.Metal)
		deco(dress, "FinishArch", Vector3.new(14.5, 0.7, 1.0), finishCf * CFrame.new(0, 7.0, 0), GOLD, Enum.Material.Neon, 0.05)
		local finishLight = deco(dress, "FinishGlow", Vector3.new(2, 2, 2), finishCf * CFrame.new(0, 5, 0), GOLD, Enum.Material.Neon, 0.55)
		pointLight(finishLight, GOLD, 1.4, 24)
		finishLight:SetAttribute("FxPulse", "Finish")
	end

	-- Corner beacon lights (atmosphere)
	for _, offset in ipairs({
		Vector3.new(-halfX + 0.5, 2.5, -2),
		Vector3.new(halfX - 0.5, 2.5, -2),
	}) do
		local beacon = deco(dress, "Beacon", Vector3.new(0.6, 0.6, 0.6), startCf * CFrame.new(offset), energy, Enum.Material.Neon, 0.2)
		pointLight(beacon, energy, 0.9, 16)
		beacon:SetAttribute("FxPulse", "Beacon")
	end
end

----------------------------------------------------------------------
-- Resource visual dress (MineNode stays authoritative)
----------------------------------------------------------------------

local RESOURCE_LOOK: { [string]: { Color3, Color3, Enum.Material } } = {
	Iron = { Color3.fromRGB(168, 178, 190), Color3.fromRGB(120, 130, 145), Enum.Material.Rock },
	Titanium = { Color3.fromRGB(70, 190, 230), Color3.fromRGB(40, 120, 180), Enum.Material.Metal },
	Obsidian = { Color3.fromRGB(90, 50, 140), Color3.fromRGB(35, 28, 48), Enum.Material.Slate },
	Hardwood = { Color3.fromRGB(110, 160, 70), Color3.fromRGB(70, 100, 45), Enum.Material.Wood },
	ScrapGears = { Color3.fromRGB(180, 140, 70), Color3.fromRGB(90, 90, 95), Enum.Material.DiamondPlate },
	MagmaCore = { Color3.fromRGB(255, 90, 40), Color3.fromRGB(60, 30, 28), Enum.Material.Neon },
	FrostCrystal = { Color3.fromRGB(170, 230, 255), Color3.fromRGB(90, 140, 190), Enum.Material.Ice },
	AetherShard = { Color3.fromRGB(200, 140, 255), Color3.fromRGB(60, 40, 90), Enum.Material.Neon },
}

function WorldIdentityBuilder.DressMineNode(node: BasePart, oreType: string)
	local existing = node:FindFirstChild("ResourceDress")
	if existing then
		existing:Destroy()
	end

	local look = RESOURCE_LOOK[oreType] or RESOURCE_LOOK.Iron
	local primary, secondary, mat = look[1], look[2], look[3]
	node.Color = secondary
	node.Material = if mat == Enum.Material.Neon then Enum.Material.Rock else mat

	local dress = Instance.new("Folder")
	dress.Name = "ResourceDress"
	dress.Parent = node

	local cf = node.CFrame
	local sx, sy, sz = node.Size.X, node.Size.Y, node.Size.Z
	-- Crystal / ore clusters slightly larger than hitbox for silhouette (no collision)
	deco(dress, "CrystalA", Vector3.new(sx * 0.35, sy * 0.85, sz * 0.35), cf * CFrame.new(sx * 0.15, sy * 0.15, 0) * CFrame.Angles(0, 0, math.rad(12)), primary, mat, if mat == Enum.Material.Neon then 0.15 else 0)
	deco(dress, "CrystalB", Vector3.new(sx * 0.28, sy * 0.7, sz * 0.28), cf * CFrame.new(-sx * 0.2, sy * 0.05, sz * 0.1) * CFrame.Angles(0, 0, math.rad(-18)), primary, mat, if mat == Enum.Material.Neon then 0.2 else 0)
	deco(dress, "CrystalC", Vector3.new(sx * 0.22, sy * 0.55, sz * 0.22), cf * CFrame.new(0, sy * 0.25, -sz * 0.15), primary, Enum.Material.Neon, 0.35)
	local pulse = deco(dress, "VeinPulse", Vector3.new(sx * 0.5, 0.25, sz * 0.5), cf * CFrame.new(0, sy * 0.05, 0), primary, Enum.Material.Neon, 0.55)
	pulse:SetAttribute("FxPulse", "Resource")
	pointLight(pulse, primary, 0.7, 14)

	if oreType == "ScrapGears" then
		local gear = deco(dress, "GearSilhouette", Vector3.new(sx * 0.7, 0.4, sz * 0.7), cf * CFrame.new(0, sy * 0.35, 0), STEEL_LIGHT, Enum.Material.DiamondPlate)
		gear:SetAttribute("FxSpin", "GearSlow")
	end
end

function WorldIdentityBuilder.DressAllTaggedMineNodes()
	for _, inst in ipairs(CollectionService:GetTagged("MineNode")) do
		if inst:IsA("BasePart") then
			local ore = tostring(inst:GetAttribute("OreType") or "Iron")
			WorldIdentityBuilder.DressMineNode(inst, ore)
		end
	end
end

----------------------------------------------------------------------
-- Showcase plaza teaser (near lane row, not a new service)
----------------------------------------------------------------------

function WorldIdentityBuilder.BuildShowcaseBeacon(parent: Instance)
	local existing = parent:FindFirstChild("ShowcaseBeacon")
	if existing then
		existing:Destroy()
	end
	-- North edge of plaza facing lanes (z≈42) — discoverable from hub → arenas
	local cf = CFrame.new(0, 0, 38)
	local model = Instance.new("Model")
	model.Name = "ShowcaseBeacon"
	model.Parent = parent

	collideBase(model, "Plinth", Vector3.new(6, 1.5, 6), cf * CFrame.new(0, 0.75, 0), STEEL, Enum.Material.DiamondPlate)
	deco(model, "Obelisk", Vector3.new(1.6, 10, 1.6), cf * CFrame.new(0, 6.5, 0), OBSIDIAN, Enum.Material.Slate)
	local tip = deco(model, "Tip", Vector3.new(2.2, 2.2, 2.2), cf * CFrame.new(0, 12.2, 0), ELECTRIC, Enum.Material.Neon, 0.1)
	pointLight(tip, ELECTRIC, 2.0, 40)
	tip:SetAttribute("FxPulse", "Showcase")
	deco(model, "Ring", Vector3.new(5, 0.25, 5), cf * CFrame.new(0, 3.2, 0), GOLD, Enum.Material.Neon, 0.25)

	local board = deco(model, "Board", Vector3.new(8, 3.2, 0.3), cf * CFrame.new(0, 5, -3.2), OBSIDIAN, Enum.Material.SmoothPlastic)
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.Parent = board
	local title = Instance.new("TextLabel")
	title.Size = UDim2.new(1, -8, 0.45, 0)
	title.Position = UDim2.fromOffset(4, 4)
	title.BackgroundTransparency = 1
	title.Font = Enum.Font.GothamBlack
	title.TextScaled = true
	title.TextColor3 = GOLD
	title.Text = "FORGE MASTERWORK"
	title.Parent = gui
	local sub = Instance.new("TextLabel")
	sub.Size = UDim2.new(1, -8, 0.45, 0)
	sub.Position = UDim2.new(0, 4, 0.5, 0)
	sub.BackgroundTransparency = 1
	sub.Font = Enum.Font.Gotham
	sub.TextScaled = true
	sub.TextColor3 = ELECTRIC
	sub.Text = "Empty lanes preview advanced builds → walk north"
	sub.Parent = gui

	return model
end

----------------------------------------------------------------------
-- Plaza visual consistency accents
----------------------------------------------------------------------

function WorldIdentityBuilder.ApplyPlazaAccents(hub: Instance)
	-- Soft electric / molten rim lights on existing gold trim if present
	for _, name in ipairs({ "GoldTrimNorth", "GoldTrimSouth", "GoldTrimEast", "GoldTrimWest" }) do
		local trim = hub:FindFirstChild(name)
		if trim and trim:IsA("BasePart") then
			local accent = deco(hub, name .. "_BlueEdge", Vector3.new(trim.Size.X * 0.98, 0.12, trim.Size.Z * 0.98), trim.CFrame * CFrame.new(0, 0.5, 0), ELECTRIC, Enum.Material.Neon, 0.55)
			accent.Parent = hub
		end
	end
	-- Natural planter hints at plaza corners (preserve meadow identity)
	for i, pos in ipairs({
		Vector3.new(-28, 1.2, -28),
		Vector3.new(28, 1.2, -28),
		Vector3.new(-28, 1.2, 28),
		Vector3.new(28, 1.2, 28),
	}) do
		deco(hub, "Planter_" .. i, Vector3.new(3.5, 1.2, 3.5), CFrame.new(pos), STEEL, Enum.Material.Metal)
		deco(hub, "Foliage_" .. i, Vector3.new(2.8, 2.2, 2.8), CFrame.new(pos + Vector3.new(0, 1.6, 0)), NATURAL, Enum.Material.Grass)
	end
end

return WorldIdentityBuilder
