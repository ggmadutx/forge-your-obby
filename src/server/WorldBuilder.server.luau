--!strict
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")

local worldFolder = workspace:FindFirstChild("ForgeWorld") :: Folder?
if worldFolder then
	worldFolder:Destroy()
end

worldFolder = Instance.new("Folder")
worldFolder.Name = "ForgeWorld"
worldFolder.Parent = workspace

local function makePart(props: {
	Name: string?,
	Size: Vector3,
	CFrame: CFrame,
	Color: Color3,
	Material: Enum.Material?,
	Transparency: number?,
	CanCollide: boolean?,
	Shape: Enum.PartType?,
	Parent: Instance?,
}): Part
	local p = Instance.new("Part")
	p.Name = props.Name or "WorldPart"
	p.Size = props.Size
	p.CFrame = props.CFrame
	p.Color = props.Color
	p.Material = props.Material or Enum.Material.SmoothPlastic
	p.Transparency = props.Transparency or 0
	p.CanCollide = if props.CanCollide ~= nil then props.CanCollide else true
	if props.Shape then
		p.Shape = props.Shape
	end
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = props.Parent or worldFolder
	return p
end

local function addZoneSign(parent: BasePart, title: string, subtitle: string, accentColor: Color3, maxDist: number?)
	-- Remove existing banner if re-attaching on course rebuild
	local old = parent:FindFirstChild("ZoneBanner")
	if old then
		old:Destroy()
	end

	local gui = Instance.new("BillboardGui")
	gui.Name = "ZoneBanner"
	gui.Size = UDim2.fromOffset(230, 58)
	gui.StudsOffset = Vector3.new(0, 5, 0)
	gui.AlwaysOnTop = false
	gui.MaxDistance = maxDist or 45
	gui.Parent = parent

	local bg = Instance.new("Frame")
	bg.Size = UDim2.fromScale(1, 1)
	bg.BackgroundColor3 = Color3.fromRGB(16, 20, 28)
	bg.BackgroundTransparency = 0.2
	bg.BorderSizePixel = 0
	bg.Parent = gui

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = bg

	local stroke = Instance.new("UIStroke")
	stroke.Color = accentColor
	stroke.Thickness = 1.5
	stroke.Parent = bg

	local titleLbl = Instance.new("TextLabel")
	titleLbl.Size = UDim2.new(1, -12, 0, 28)
	titleLbl.Position = UDim2.fromOffset(6, 4)
	titleLbl.BackgroundTransparency = 1
	titleLbl.Font = Enum.Font.GothamBlack
	titleLbl.TextSize = 16
	titleLbl.TextColor3 = accentColor
	titleLbl.Text = title
	titleLbl.Parent = bg

	local subLbl = Instance.new("TextLabel")
	subLbl.Size = UDim2.new(1, -12, 0, 22)
	subLbl.Position = UDim2.fromOffset(6, 32)
	subLbl.BackgroundTransparency = 1
	subLbl.Font = Enum.Font.GothamMedium
	subLbl.TextSize = 12
	subLbl.TextColor3 = Color3.fromRGB(220, 228, 240)
	subLbl.Text = subtitle
	subLbl.Parent = bg
end

local function buildArchway(center: Vector3, yawDeg: number, width: number, height: number, pillarColor: Color3, trimColor: Color3, title: string, subtitle: string)
	local baseCf = CFrame.new(center) * CFrame.Angles(0, math.rad(yawDeg), 0)
	local halfW = width * 0.5

	makePart({
		Name = "ArchPillarL",
		Size = Vector3.new(3, height, 3),
		CFrame = baseCf * CFrame.new(-halfW, height * 0.5, 0),
		Color = pillarColor,
		Material = Enum.Material.Slate,
	})
	makePart({
		Name = "ArchPillarR",
		Size = Vector3.new(3, height, 3),
		CFrame = baseCf * CFrame.new(halfW, height * 0.5, 0),
		Color = pillarColor,
		Material = Enum.Material.Slate,
	})
	local lintel = makePart({
		Name = "ArchLintel",
		Size = Vector3.new(width + 5, 2.5, 3.6),
		CFrame = baseCf * CFrame.new(0, height + 1.25, 0),
		Color = pillarColor,
		Material = Enum.Material.Metal,
	})
	makePart({
		Name = "ArchNeonStrip",
		Size = Vector3.new(width + 3, 0.5, 3.8),
		CFrame = baseCf * CFrame.new(0, height + 0.1, 0),
		Color = trimColor,
		Material = Enum.Material.Neon,
		CanCollide = false,
	})

	addZoneSign(lintel, title, subtitle, trimColor, 140)
end

-- 1. Lighting & Atmosphere
Lighting.ClockTime = 16.5
Lighting.Brightness = 2.2
Lighting.Ambient = Color3.fromRGB(70, 78, 95)
Lighting.OutdoorAmbient = Color3.fromRGB(115, 122, 138)
Lighting.GlobalShadows = true

for _, child in ipairs(Lighting:GetChildren()) do
	if child:IsA("Atmosphere") or child:IsA("BloomEffect") or child:IsA("ColorCorrectionEffect") then
		child:Destroy()
	end
end

local atmosphere = Instance.new("Atmosphere")
atmosphere.Density = 0.24
atmosphere.Offset = 0.15
atmosphere.Color = Color3.fromRGB(190, 205, 225)
atmosphere.Decay = Color3.fromRGB(120, 135, 160)
atmosphere.Glare = 0.15
atmosphere.Haze = 1.4
atmosphere.Parent = Lighting

local bloom = Instance.new("BloomEffect")
bloom.Intensity = 0.35
bloom.Size = 20
bloom.Threshold = 1.1
bloom.Parent = Lighting

local colorCorrection = Instance.new("ColorCorrectionEffect")
colorCorrection.Contrast = 0.08
colorCorrection.Saturation = 0.12
colorCorrection.Parent = Lighting

-- Style existing Baseplate into dark slate ground
local baseplate = workspace:FindFirstChild("Baseplate") :: BasePart?
if baseplate then
	baseplate.Color = Color3.fromRGB(48, 54, 64)
	baseplate.Material = Enum.Material.Slate
end

-- 2. Central Hub Plaza around (0, 0, 0)
makePart({
	Name = "HubPlaza",
	Size = Vector3.new(44, 0.4, 44),
	CFrame = CFrame.new(0, 0.2, 0),
	Color = Color3.fromRGB(72, 79, 92),
	Material = Enum.Material.Cobblestone,
})
makePart({
	Name = "HubTrimRing",
	Size = Vector3.new(46, 0.3, 46),
	CFrame = CFrame.new(0, 0.15, 0),
	Color = Color3.fromRGB(245, 185, 65),
	Material = Enum.Material.Neon,
})

-- Walkways radiating to Quarry (-X), Gym (+Z), and Obby Arena (+X)
makePart({
	Name = "PathToQuarry",
	Size = Vector3.new(36, 0.35, 8),
	CFrame = CFrame.new(-32, 0.18, 0),
	Color = Color3.fromRGB(85, 92, 105),
	Material = Enum.Material.Concrete,
})
makePart({
	Name = "PathToGym",
	Size = Vector3.new(10, 0.35, 28),
	CFrame = CFrame.new(0, 0.18, 26),
	Color = Color3.fromRGB(85, 92, 105),
	Material = Enum.Material.Concrete,
})
makePart({
	Name = "PathToArena",
	Size = Vector3.new(36, 0.35, 10),
	CFrame = CFrame.new(32, 0.18, -14),
	Color = Color3.fromRGB(85, 92, 105),
	Material = Enum.Material.Concrete,
})

-- 3. The Quarry (Mining Zone around existing ore rocks)
local quarryCenter = Vector3.new(-42, 0, 0)
makePart({
	Name = "QuarryFloor",
	Size = Vector3.new(38, 0.5, 46),
	CFrame = CFrame.new(quarryCenter + Vector3.new(0, 0.25, 0)),
	Color = Color3.fromRGB(64, 60, 58),
	Material = Enum.Material.Rock,
})

-- Cliff backdrop behind the ore nodes
local cliffConfigs = {
	{ Offset = Vector3.new(-18, 9, 0), Size = Vector3.new(6, 18, 46) },
	{ Offset = Vector3.new(-4, 7, -21), Size = Vector3.new(32, 14, 6) },
	{ Offset = Vector3.new(-4, 7, 21), Size = Vector3.new(32, 14, 6) },
}
for i, cfg in ipairs(cliffConfigs) do
	makePart({
		Name = "QuarryCliff_" .. tostring(i),
		Size = cfg.Size,
		CFrame = CFrame.new(quarryCenter + cfg.Offset),
		Color = Color3.fromRGB(76, 72, 70),
		Material = Enum.Material.Rock,
	})
end

buildArchway(
	Vector3.new(-22, 0.3, 0),
	90,
	12,
	11,
	Color3.fromRGB(78, 82, 90),
	Color3.fromRGB(115, 215, 255),
	"THE QUARRY",
	"Mine Iron, Titanium & Obsidian"
)

-- Decorate existing ore nodes in Workspace with overhead tags & crystal accents
local oreMeta: { [string]: { Label: string, Sub: string, Color: Color3, Pos: Vector3 } } = {
	IronRock = {
		Label = "IRON VEIN",
		Sub = "Tier 1 Ore  |  Base Pickaxe",
		Color = Color3.fromRGB(195, 205, 220),
		Pos = Vector3.new(-36, 2.5, -11),
	},
	TitaniumRock = {
		Label = "TITANIUM VEIN",
		Sub = "Tier 2 Ore  |  Heavy Gear",
		Color = Color3.fromRGB(95, 210, 255),
		Pos = Vector3.new(-44, 2.5, 0),
	},
	ObsidianRock = {
		Label = "OBSIDIAN VEIN",
		Sub = "Tier 3 Ore  |  Endgame Forge",
		Color = Color3.fromRGB(190, 110, 255),
		Pos = Vector3.new(-36, 2.5, 11),
	},
}

for rockName, meta in pairs(oreMeta) do
	local rock = workspace:FindFirstChild(rockName)
	if rock and rock:IsA("BasePart") then
		rock.Position = meta.Pos
		addZoneSign(rock, meta.Label, meta.Sub, meta.Color, 48)
	elseif rock and rock:IsA("Model") then
		rock:PivotTo(CFrame.new(meta.Pos))
		local primary = rock.PrimaryPart or rock:FindFirstChildWhichIsA("BasePart")
		if primary then
			addZoneSign(primary, meta.Label, meta.Sub, meta.Color, 48)
		end
	end
end

-- 4. The Iron Forge Gym (Training Pavilion at Z = +38)
local gymCenter = Vector3.new(0, 0, 42)
makePart({
	Name = "GymFloor",
	Size = Vector3.new(40, 0.5, 32),
	CFrame = CFrame.new(gymCenter + Vector3.new(0, 0.25, 0)),
	Color = Color3.fromRGB(36, 40, 48),
	Material = Enum.Material.Rubber,
})
makePart({
	Name = "GymBorder",
	Size = Vector3.new(42, 0.4, 34),
	CFrame = CFrame.new(gymCenter + Vector3.new(0, 0.2, 0)),
	Color = Color3.fromRGB(255, 115, 55),
	Material = Enum.Material.Neon,
})

buildArchway(
	Vector3.new(0, 0.3, 25),
	0,
	14,
	11,
	Color3.fromRGB(62, 66, 75),
	Color3.fromRGB(255, 125, 55),
	"IRON FORGE GYM",
	"Craft Equipment & Train Muscle"
)

-- Visual Gym Stations (Dumbbells, Squat Rack, Treadmill)
local stations = {
	{ X = -12, Title = "DUMBBELL RACK", Sub = "[1] Craft  |  [2] Train Upper", Color = Color3.fromRGB(255, 130, 75) },
	{ X = 0, Title = "SQUAT RACK", Sub = "[3] Craft  |  [4] Train Lower", Color = Color3.fromRGB(255, 185, 65) },
	{ X = 12, Title = "CARDIO TRACK", Sub = "[5] Craft  |  [6] Train Cardio", Color = Color3.fromRGB(95, 230, 150) },
}

for _, st in ipairs(stations) do
	local pad = makePart({
		Name = "StationPad_" .. st.Title,
		Size = Vector3.new(8, 0.4, 8),
		CFrame = CFrame.new(gymCenter + Vector3.new(st.X, 0.6, 4)),
		Color = Color3.fromRGB(58, 64, 76),
		Material = Enum.Material.DiamondPlate,
	})
	local prop = makePart({
		Name = "StationProp_" .. st.Title,
		Size = Vector3.new(4.5, 2.2, 2.5),
		CFrame = CFrame.new(gymCenter + Vector3.new(st.X, 1.9, 5.5)),
		Color = st.Color,
		Material = Enum.Material.Metal,
	})
	addZoneSign(prop, st.Title, st.Sub, st.Color)
	pad:SetAttribute("StationZone", st.Title)
end

-- 5. The Obby Arena Entrance & Dynamic Lane Owner Signs
buildArchway(
	Vector3.new(28, 0.3, -14),
	90,
	14,
	12,
	Color3.fromRGB(68, 74, 88),
	Color3.fromRGB(255, 215, 65),
	"OBBY ARENA",
	"Build Lanes & Race for Trophies"
)

local function attachLaneHeader(obbyFolder: Instance)
	if not obbyFolder:IsA("Folder") then
		return
	end
	local userIdStr = string.match(obbyFolder.Name, "^Obby_(%d+)$")
	local userId = if userIdStr then tonumber(userIdStr) else nil
	if not userId then
		return
	end

	local function bindStartPad(child: Instance)
		if child.Name == "StartPad" and child:IsA("BasePart") then
			local owner = Players:GetPlayerByUserId(userId)
			local ownerName = if owner then owner.Name else ("Player " .. tostring(userId))
			local count = if owner then (tonumber(owner:GetAttribute("ObbyCount")) or 0) else 0
			local subtitle = if count > 0
				then ("Reward: %d %s  |  Step on Green Pad"):format(count, if count == 1 then "Trophy" else "Trophies")
				else "No Pieces Yet  |  Build with [Z] [X] [C] [V]"
			addZoneSign(
				child,
				ownerName:upper() .. "'S LANE",
				subtitle,
				if count > 0 then Color3.fromRGB(105, 240, 145) else Color3.fromRGB(185, 195, 210)
			)
		end
	end

	for _, c in ipairs(obbyFolder:GetChildren()) do
		bindStartPad(c)
	end
	obbyFolder.ChildAdded:Connect(bindStartPad)
end

local obbyRoot = workspace:WaitForChild("PlayerObbies")
for _, folder in ipairs(obbyRoot:GetChildren()) do
	attachLaneHeader(folder)
end
obbyRoot.ChildAdded:Connect(attachLaneHeader)
