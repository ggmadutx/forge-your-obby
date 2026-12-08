--!strict
-- Builds vibrant color-zoned landmarks, Architect's Trial tower, and map Easter eggs.

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local DataManager = require(script.Parent:WaitForChild("DataManager"))
local SkyController = require(script.Parent:WaitForChild("SkyController"))

local feedbackEvent = Remotes.GetEvent("ObbyFeedback")

local function applyStudTexture(
	part: BasePart,
	textureId: string?,
	studsPerTile: number?,
	transparency: number?,
	tint: Color3?
)
	if not GameConfig.IsLiveAssetId(textureId) then
		return
	end
	local tile = studsPerTile or 12
	local alpha = if transparency ~= nil then transparency else 0.42
	local color = tint or Color3.fromRGB(255, 255, 255)
	for _, face in ipairs({
		Enum.NormalId.Top,
		Enum.NormalId.Bottom,
		Enum.NormalId.Front,
		Enum.NormalId.Back,
		Enum.NormalId.Left,
		Enum.NormalId.Right,
	}) do
		local tex = Instance.new("Texture")
		tex.Name = "MapPrint_" .. face.Name
		tex.Texture = textureId :: string
		tex.Face = face
		tex.StudsPerTileU = tile
		tex.StudsPerTileV = tile
		tex.Transparency = alpha
		tex.Color3 = color
		tex.Parent = part
	end
end

local function applySingleFaceTexture(
	part: BasePart,
	face: Enum.NormalId,
	textureId: string?,
	studsPerTile: number?,
	transparency: number?,
	tint: Color3?
)
	if not GameConfig.IsLiveAssetId(textureId) then
		return
	end
	local tex = Instance.new("Texture")
	tex.Name = "MapPrint_" .. face.Name
	tex.Texture = textureId :: string
	tex.Face = face
	tex.StudsPerTileU = studsPerTile or 14
	tex.StudsPerTileV = studsPerTile or 14
	tex.Transparency = if transparency ~= nil then transparency else 0.38
	tex.Color3 = tint or Color3.fromRGB(255, 255, 255)
	tex.Parent = part
end

-- 1. Lighting & Atmosphere — warm daylight that softens zone contrast
local function setupLighting()
	-- Lighting.Technology is RobloxScript-only; leave Studio/place default (ShadowMap/Future).
	Lighting.Ambient = Color3.fromRGB(118, 112, 108)
	Lighting.OutdoorAmbient = Color3.fromRGB(168, 162, 148)
	Lighting.Brightness = 1.85
	Lighting.ClockTime = 15.1
	Lighting.GeographicLatitude = 28
	Lighting.GlobalShadows = true

	for _, child in ipairs(Lighting:GetChildren()) do
		if child:IsA("Atmosphere") or child:IsA("BloomEffect") or child:IsA("ColorCorrectionEffect") or child:IsA("Sky") then
			child:Destroy()
		end
	end

	SkyController.ApplyVibrantDay()

	local atmosphere = Instance.new("Atmosphere")
	atmosphere.Name = "WorldAtmosphere"
	atmosphere.Density = 0.28
	atmosphere.Offset = 0.18
	atmosphere.Color = Color3.fromRGB(232, 228, 218)
	atmosphere.Decay = Color3.fromRGB(178, 168, 152)
	atmosphere.Glare = 0.08
	atmosphere.Haze = 1.05
	atmosphere.Parent = Lighting

	local bloom = Instance.new("BloomEffect")
	bloom.Name = "WorldBloom"
	bloom.Intensity = 0.16
	bloom.Size = 14
	bloom.Threshold = 1.35
	bloom.Parent = Lighting

	local colorCorrection = Instance.new("ColorCorrectionEffect")
	colorCorrection.Name = "WorldColorGrade"
	colorCorrection.Saturation = 0.04
	colorCorrection.Contrast = 0.04
	colorCorrection.Brightness = 0.02
	colorCorrection.TintColor = Color3.fromRGB(255, 248, 236)
	colorCorrection.Parent = Lighting
end

local function makePart(
	parent: Instance,
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material,
	anchored: boolean?,
	canCollide: boolean?,
	transparency: number?
): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.CFrame = cframe
	part.Color = color
	part.Material = material
	part.Anchored = if anchored == nil then true else anchored
	part.CanCollide = if canCollide == nil then true else canCollide
	part.Transparency = transparency or 0
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

local function makeZoneCurbRing(
	parent: Instance,
	namePrefix: string,
	center: CFrame,
	floorSize: Vector3,
	curbHeight: number,
	curbThickness: number,
	color: Color3
)
	local halfX = floorSize.X * 0.5
	local halfZ = floorSize.Z * 0.5
	local y = curbHeight * 0.5
	local north = makePart(
		parent,
		namePrefix .. "_CurbN",
		Vector3.new(floorSize.X + curbThickness * 2, curbHeight, curbThickness),
		center * CFrame.new(0, y, -halfZ - curbThickness * 0.5),
		color,
		Enum.Material.Slate
	)
	local south = makePart(
		parent,
		namePrefix .. "_CurbS",
		Vector3.new(floorSize.X + curbThickness * 2, curbHeight, curbThickness),
		center * CFrame.new(0, y, halfZ + curbThickness * 0.5),
		color,
		Enum.Material.Slate
	)
	local east = makePart(
		parent,
		namePrefix .. "_CurbE",
		Vector3.new(curbThickness, curbHeight, floorSize.Z),
		center * CFrame.new(halfX + curbThickness * 0.5, y, 0),
		color,
		Enum.Material.Slate
	)
	local west = makePart(
		parent,
		namePrefix .. "_CurbW",
		Vector3.new(curbThickness, curbHeight, floorSize.Z),
		center * CFrame.new(-halfX - curbThickness * 0.5, y, 0),
		color,
		Enum.Material.Slate
	)
	return { north, south, east, west }
end

local function makeSign(parent: Instance, name: string, position: Vector3, title: string, subtitle: string, accent: Color3)
	local anchor = makePart(parent, name .. "_SignAnchor", Vector3.new(1, 1, 1), CFrame.new(position), accent, Enum.Material.Neon, true, false, 1)

	local billboard = Instance.new("BillboardGui")
	billboard.Name = name .. "_Label"
	billboard.Size = UDim2.fromOffset(210, 58)
	billboard.StudsOffset = Vector3.new(0, 3.4, 0)
	billboard.AlwaysOnTop = false
	billboard.MaxDistance = 55
	billboard.Parent = anchor

	local frame = Instance.new("Frame")
	frame.Size = UDim2.fromScale(1, 1)
	frame.BackgroundColor3 = Color3.fromRGB(20, 24, 34)
	frame.BackgroundTransparency = 0.15
	frame.BorderSizePixel = 0
	frame.Parent = billboard

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 10)
	corner.Parent = frame

	local stroke = Instance.new("UIStroke")
	stroke.Color = accent
	stroke.Thickness = 2
	stroke.Parent = frame

	local titleLabel = Instance.new("TextLabel")
	titleLabel.Size = UDim2.new(1, -12, 0.56, 0)
	titleLabel.Position = UDim2.fromOffset(6, 4)
	titleLabel.BackgroundTransparency = 1
	titleLabel.Font = Enum.Font.GothamBold
	titleLabel.TextScaled = true
	titleLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
	titleLabel.Text = title
	titleLabel.Parent = frame

	local subLabel = Instance.new("TextLabel")
	subLabel.Size = UDim2.new(1, -12, 0.36, 0)
	subLabel.Position = UDim2.new(0, 6, 0.58, 0)
	subLabel.BackgroundTransparency = 1
	subLabel.Font = Enum.Font.GothamMedium
	subLabel.TextScaled = true
	subLabel.TextColor3 = accent
	subLabel.Text = subtitle
	subLabel.Parent = frame
end

local function attachEasterEggPrompt(part: BasePart, eggId: string, rewardLabel: string, trophyReward: number, toastLabel: string, unlockPieceId: string?)
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "EasterEggPrompt"
	prompt.ObjectText = "SECRET RELIC"
	prompt.ActionText = "Claim " .. rewardLabel
	prompt.HoldDuration = 0.35
	prompt.MaxActivationDistance = 12
	prompt.RequiresLineOfSight = false
	prompt.Parent = part

	local debounceByUser: { [number]: number } = {}
	prompt.Triggered:Connect(function(player: Player)
		local now = os.clock()
		if (debounceByUser[player.UserId] or 0) > now then
			return
		end
		debounceByUser[player.UserId] = now + 2

		local ok, msg = DataManager.ClaimEasterEgg(player, eggId, trophyReward, unlockPieceId)
		if ok then
			feedbackEvent:FireClient(player, "EasterEgg", trophyReward, toastLabel)
			if unlockPieceId then
				local label = if GameConfig.ObbyPieces[unlockPieceId] then GameConfig.ObbyPieces[unlockPieceId].Label else unlockPieceId
				feedbackEvent:FireClient(player, "Info", 0, ("Mastery unlocked: %s"):format(tostring(label)))
			end
		else
			feedbackEvent:FireClient(player, "Info", 0, tostring(msg))
		end
	end)
end

local function addZoneSignOnPart(parent: BasePart, title: string, subtitle: string, accentColor: Color3, maxDist: number?)
	local old = parent:FindFirstChild("ZoneBanner")
	if old then
		old:Destroy()
	end

	local gui = Instance.new("BillboardGui")
	gui.Name = "ZoneBanner"
	gui.Size = UDim2.fromOffset(200, 50)
	gui.StudsOffset = Vector3.new(0, 3.8, 0)
	gui.AlwaysOnTop = false
	gui.MaxDistance = maxDist or 28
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
			addZoneSignOnPart(
				child,
				ownerName:upper() .. "'S LANE",
				subtitle,
				if count > 0 then Color3.fromRGB(105, 240, 145) else Color3.fromRGB(185, 195, 210),
				55
			)
		end
	end

	for _, c in ipairs(obbyFolder:GetChildren()) do
		bindStartPad(c)
	end
	obbyFolder.ChildAdded:Connect(bindStartPad)
end

local function buildWorldZones()
	local existing = Workspace:FindFirstChild("WorldZones")
	if existing then
		existing:Destroy()
	end
	local oldForge = Workspace:FindFirstChild("ForgeWorld")
	if oldForge then
		oldForge:Destroy()
	end

	local root = Instance.new("Folder")
	root.Name = "WorldZones"
	root.Parent = Workspace

	local baseplate = Workspace:FindFirstChild("Baseplate") :: BasePart?
	if baseplate then
		baseplate.Transparency = 1
		baseplate.CanCollide = false
	end

	-- Lush meadow turf & pathways around the zones
	local meadow = Instance.new("Folder")
	meadow.Name = "MeadowBase"
	meadow.Parent = root

	local mapTex = if type(GameConfig.Assets) == "table" then GameConfig.Assets.MapTextures else nil
	local meadowTex = if type(mapTex) == "table" then mapTex.MeadowStylizedGrass else nil
	local hubTex = if type(mapTex) == "table" then mapTex.HubSandstoneTile else nil
	local quarryTex = if type(mapTex) == "table" then mapTex.QuarryEmberRock else nil
	local hazardTex = if type(mapTex) == "table" then mapTex.HazardCaution else nil

	local turf = makePart(
		meadow,
		"SunlitTurf",
		Vector3.new(420, 4, 420),
		CFrame.new(0, -2.5, 0),
		Color3.fromRGB(118, 168, 112),
		Enum.Material.Grass
	)
	applySingleFaceTexture(turf, Enum.NormalId.Top, meadowTex, 28, 0.48, Color3.fromRGB(210, 230, 190))

	-- Path connecting Hub (0,0,0) -> Quarry (-110,0,-40)
	local quarryPath = makePart(
		meadow,
		"QuarryPath",
		Vector3.new(115, 0.6, 14),
		CFrame.new(-55, -0.2, -20) * CFrame.Angles(0, math.rad(19.5), 0),
		Color3.fromRGB(224, 193, 134),
		Enum.Material.Sandstone
	)
	applySingleFaceTexture(quarryPath, Enum.NormalId.Top, hubTex, 14, 0.4, Color3.fromRGB(245, 228, 190))

	-- Path connecting Hub (0,0,0) -> Gym (110,0,-40)
	local gymPath = makePart(
		meadow,
		"GymPath",
		Vector3.new(115, 0.6, 14),
		CFrame.new(55, -0.2, -20) * CFrame.Angles(0, math.rad(-19.5), 0),
		Color3.fromRGB(224, 193, 134),
		Enum.Material.Sandstone
	)
	applySingleFaceTexture(gymPath, Enum.NormalId.Top, hubTex, 14, 0.4, Color3.fromRGB(245, 228, 190))

	-- Path toward Obby lanes (+X)
	local arenaPath = makePart(
		meadow,
		"ArenaPath",
		Vector3.new(90, 0.6, 14),
		CFrame.new(48, -0.2, 18) * CFrame.Angles(0, math.rad(-8), 0),
		Color3.fromRGB(224, 193, 134),
		Enum.Material.Sandstone
	)
	applySingleFaceTexture(arenaPath, Enum.NormalId.Top, hubTex, 14, 0.4, Color3.fromRGB(245, 228, 190))

	-- 2. HUB PLAZA (Warm Sandstone + Gold Trim)
	local hub = Instance.new("Folder")
	hub.Name = "HubPlaza"
	hub.Parent = root

	local plazaFloor = makePart(hub, "PlazaFloor", Vector3.new(68, 1.2, 68), CFrame.new(0, -0.4, 0), Color3.fromRGB(214, 188, 142), Enum.Material.Sandstone)
	applySingleFaceTexture(plazaFloor, Enum.NormalId.Top, hubTex, 12, 0.35, Color3.fromRGB(255, 236, 200))
	local trimN = makePart(hub, "GoldTrimNorth", Vector3.new(70, 0.8, 2), CFrame.new(0, 0.1, -34), Color3.fromRGB(214, 168, 72), Enum.Material.Metal)
	local trimS = makePart(hub, "GoldTrimSouth", Vector3.new(70, 0.8, 2), CFrame.new(0, 0.1, 34), Color3.fromRGB(214, 168, 72), Enum.Material.Metal)
	local trimE = makePart(hub, "GoldTrimEast", Vector3.new(2, 0.8, 70), CFrame.new(34, 0.1, 0), Color3.fromRGB(214, 168, 72), Enum.Material.Metal)
	local trimW = makePart(hub, "GoldTrimWest", Vector3.new(2, 0.8, 70), CFrame.new(-34, 0.1, 0), Color3.fromRGB(214, 168, 72), Enum.Material.Metal)
	for _, trim in ipairs({ trimN, trimS, trimE, trimW }) do
		applyStudTexture(trim, hazardTex, 6, 0.55, Color3.fromRGB(255, 220, 140))
	end

	makePart(hub, "FountainRim", Vector3.new(14, 1.6, 14), CFrame.new(0, 0.5, -14), Color3.fromRGB(245, 240, 228), Enum.Material.Marble)
	makePart(hub, "FountainWater", Vector3.new(11, 1.2, 11), CFrame.new(0, 0.6, -14), Color3.fromRGB(58, 184, 245), Enum.Material.Glass, true, false, 0.25)

	makeSign(hub, "HubSign", Vector3.new(0, 5, -14), "FORGE & OBBY PLAZA", "Build • Mine • Compete", Color3.fromRGB(255, 196, 54))

	local trollLedge = makePart(
		hub,
		"UnderBridgeTrollLedge",
		Vector3.new(12, 1.5, 10),
		CFrame.new(0, -13, 38),
		Color3.fromRGB(165, 85, 225),
		Enum.Material.SmoothPlastic
	)
	makeSign(hub, "TrollSign", Vector3.new(0, -10, 38), "NO SHORTCUTS!", "Secret Troll Relic", Color3.fromRGB(195, 115, 255))
	attachEasterEggPrompt(trollLedge, "UnderBridgeTroll", "+25 Trophies", 25, "Found 'No Shortcuts!' Troll Relic", nil)

	-- 3. ARCHITECT'S TRIAL TOWER
	local tower = Instance.new("Folder")
	tower.Name = "ArchitectsTrialTower"
	tower.Parent = root

	local towerBase = CFrame.new(0, 0, -56)
	makePart(tower, "TrialBasePad", Vector3.new(24, 1.5, 24), towerBase * CFrame.new(0, 0.4, 0), Color3.fromRGB(42, 46, 66), Enum.Material.Slate)
	makeSign(tower, "TrialSign", towerBase.Position + Vector3.new(0, 6, 10), "ARCHITECT'S TRIAL", "No Checkpoints • Unbuyable Mastery Rewards", Color3.fromRGB(255, 86, 128))

	for stage = 1, 10 do
		local angle = math.rad(stage * 32)
		local radius = 7.5
		local yHeight = stage * 5.2
		local offset = Vector3.new(math.cos(angle) * radius, yHeight, math.sin(angle) * radius)
		local stepColor = if stage % 2 == 0 then Color3.fromRGB(255, 112, 67) else Color3.fromRGB(64, 212, 255)
		makePart(
			tower,
			"TrialStep_" .. stage,
			Vector3.new(5.5, 1.2, 5.5),
			towerBase * CFrame.new(offset),
			stepColor,
			Enum.Material.SmoothPlastic
		)
	end

	local crownPad = makePart(
		tower,
		"TrialCrownPad",
		Vector3.new(10, 1.6, 10),
		towerBase * CFrame.new(0, 56, 0),
		Color3.fromRGB(255, 215, 72),
		Enum.Material.Neon
	)
	attachEasterEggPrompt(crownPad, "ArchitectsTrialSummit", "+50 Trophies", 50, "Conquered Architect's Trial Summit!", "WraparoundWall")

	-- 4. QUARRY ZONE + WATERFALL CAVE EASTER EGG
	local quarry = Instance.new("Folder")
	quarry.Name = "QuarryZone"
	quarry.Parent = root

	local quarryCenter = CFrame.new(-110, 0, -40)
	local quarryFloorSize = Vector3.new(56, 1.4, 56)
	local quarryFloor = makePart(quarry, "QuarryFloor", quarryFloorSize, quarryCenter * CFrame.new(0, -0.3, 0), Color3.fromRGB(96, 92, 88), Enum.Material.Slate)
	applySingleFaceTexture(quarryFloor, Enum.NormalId.Top, quarryTex, 16, 0.5, Color3.fromRGB(200, 170, 145))
	makeZoneCurbRing(quarry, "Quarry", quarryCenter * CFrame.new(0, -0.3, 0), quarryFloorSize, 1.1, 1.6, Color3.fromRGB(122, 112, 98))
	local quarryWall = makePart(quarry, "QuarryBackWall", Vector3.new(56, 26, 5), quarryCenter * CFrame.new(0, 12.5, -26), Color3.fromRGB(88, 84, 80), Enum.Material.Rock)
	applyStudTexture(quarryWall, quarryTex, 14, 0.52, Color3.fromRGB(190, 160, 140))
	local quarryLavaTrim = makePart(quarry, "QuarryLavaTrim", Vector3.new(54, 0.7, 1.2), quarryCenter * CFrame.new(0, 0.2, -23.2), Color3.fromRGB(210, 118, 64), Enum.Material.Metal)
	applyStudTexture(quarryLavaTrim, hazardTex, 5, 0.45, Color3.fromRGB(255, 190, 120))
	makeSign(quarry, "QuarrySign", quarryCenter.Position + Vector3.new(0, 6, 16), "EMBER QUARRY", "Iron • Titanium • Obsidian • Waterfall Cave", Color3.fromRGB(210, 128, 64))

	makePart(
		quarry,
		"WaterfallCurtain",
		Vector3.new(10, 22, 2.2),
		quarryCenter * CFrame.new(-16, 11, -22.5),
		Color3.fromRGB(56, 198, 255),
		Enum.Material.Glass,
		true,
		false,
		0.35
	)
	local caveShrine = makePart(
		quarry,
		"WaterfallCaveShrine",
		Vector3.new(8, 1.4, 8),
		quarryCenter * CFrame.new(-16, 0.5, -28.5),
		Color3.fromRGB(48, 245, 210),
		Enum.Material.Neon
	)
	attachEasterEggPrompt(caveShrine, "WaterfallCrystalShrine", "+35 Trophies", 35, "Discovered Waterfall Crystal Shrine", nil)

	-- Reposition Studio-placed mine rocks into the new quarry footprint
	local oreMeta: { [string]: { Label: string, Sub: string, Color: Color3, Pos: Vector3 } } = {
		IronRock = {
			Label = "IRON VEIN",
			Sub = "Tier 1 Ore  |  Base Pickaxe",
			Color = Color3.fromRGB(195, 205, 220),
			Pos = (quarryCenter * CFrame.new(-8, 2.5, 6)).Position,
		},
		TitaniumRock = {
			Label = "TITANIUM VEIN",
			Sub = "Tier 2 Ore  |  Heavy Gear",
			Color = Color3.fromRGB(95, 210, 255),
			Pos = (quarryCenter * CFrame.new(0, 2.5, -4)).Position,
		},
		ObsidianRock = {
			Label = "OBSIDIAN VEIN",
			Sub = "Tier 3 Ore  |  Endgame Forge",
			Color = Color3.fromRGB(190, 110, 255),
			Pos = (quarryCenter * CFrame.new(8, 2.5, 6)).Position,
		},
	}
	local quarryIcons = if type(GameConfig.Assets) == "table" then GameConfig.Assets.QuarryIcons else nil
	local rockOreType: { [string]: string } = {
		IronRock = "Iron",
		TitaniumRock = "Titanium",
		ObsidianRock = "Obsidian",
	}
	for rockName, meta in pairs(oreMeta) do
		local rock = Workspace:FindFirstChild(rockName)
		local targetPart: BasePart? = nil
		if rock and rock:IsA("BasePart") then
			rock.Position = meta.Pos
			targetPart = rock
			addZoneSignOnPart(rock, meta.Label, meta.Sub, meta.Color, 26)
		elseif rock and rock:IsA("Model") then
			rock:PivotTo(CFrame.new(meta.Pos))
			local primary = rock.PrimaryPart or rock:FindFirstChildWhichIsA("BasePart")
			if primary then
				targetPart = primary
				addZoneSignOnPart(primary, meta.Label, meta.Sub, meta.Color, 26)
			end
		end
		local oreKey = rockOreType[rockName]
		-- If Studio rocks are missing, spawn procedural veins in the quarry
		if not targetPart and oreKey then
			targetPart = makePart(
				quarry,
				rockName,
				Vector3.new(7, 5, 7),
				CFrame.new(meta.Pos),
				meta.Color,
				Enum.Material.Rock
			)
			addZoneSignOnPart(targetPart, meta.Label, meta.Sub, meta.Color, 26)
		end
		-- Auto-tag so authors don't need Tag Editor / Properties Tags UI
		if targetPart and oreKey then
			targetPart:SetAttribute("OreType", oreKey)
			CollectionService:AddTag(targetPart, "MineNode")
		end
		local iconId = if oreKey and type(quarryIcons) == "table" then quarryIcons[oreKey] else nil
		if targetPart and GameConfig.IsLiveAssetId(iconId) then
			applyStudTexture(targetPart, iconId, 5, 0.35, Color3.fromRGB(245, 240, 230))
		end
	end

	-- Scavenged / elemental MineNodes as explore landmarks (procedural — meshes optional later)
	local explore = Instance.new("Folder")
	explore.Name = "ExploreLandmarks"
	explore.Parent = root

	local function tagMineNode(node: BasePart, oreType: string, label: string, sub: string, color: Color3)
		node:SetAttribute("OreType", oreType)
		CollectionService:AddTag(node, "MineNode")
		addZoneSignOnPart(node, label, sub, color, 28)
		local iconId = if type(quarryIcons) == "table" then quarryIcons[oreType] else nil
		if GameConfig.IsLiveAssetId(iconId) then
			applyStudTexture(node, iconId, 5, 0.35, Color3.fromRGB(245, 240, 230))
		end
	end

	-- HARDWOOD GROVE (west meadow) — Tier 1 explore mat
	local groveOrigin = CFrame.new(-88, 0, 22)
	makePart(explore, "GroveFloor", Vector3.new(28, 1, 22), groveOrigin * CFrame.new(0, -0.4, 0), Color3.fromRGB(78, 118, 72), Enum.Material.Grass)
	makeSign(explore, "GroveSign", groveOrigin.Position + Vector3.new(0, 7, 8), "HARDWOOD GROVE", "Explore west • Chop stumps for lumber", Color3.fromRGB(150, 210, 120))
	for i, offset in ipairs({
		Vector3.new(-6, 0, -2),
		Vector3.new(2, 0, 3),
		Vector3.new(7, 0, -4),
	}) do
		local stumpCf = groveOrigin * CFrame.new(offset.X, 1.6, offset.Z)
		makePart(explore, "GroveTrunk_" .. i, Vector3.new(2.4, 5.5, 2.4), stumpCf * CFrame.new(0, 1.2, 0), Color3.fromRGB(92, 58, 28), Enum.Material.Wood)
		makePart(explore, "GroveCanopy_" .. i, Vector3.new(7, 2.2, 7), stumpCf * CFrame.new(0, 5.2, 0), Color3.fromRGB(54, 140, 72), Enum.Material.LeafyGrass)
	end
	local hardwoodNode = makePart(
		explore,
		"HardwoodStump",
		Vector3.new(5.2, 3.6, 5.2),
		groveOrigin * CFrame.new(-1, 1.9, 1),
		Color3.fromRGB(120, 78, 42),
		Enum.Material.Wood
	)
	tagMineNode(hardwoodNode, "Hardwood", "HARDWOOD STUMP", "Mine for lumber  |  Tier 1", Color3.fromRGB(160, 110, 70))

	-- SCRAP YARD (between plaza & gym path) — Tier 2 explore mat
	local scrapOrigin = CFrame.new(52, 0, 18)
	makePart(explore, "ScrapPad", Vector3.new(24, 1, 18), scrapOrigin * CFrame.new(0, -0.4, 0), Color3.fromRGB(92, 96, 102), Enum.Material.Asphalt)
	makeSign(explore, "ScrapSign", scrapOrigin.Position + Vector3.new(0, 7, 7), "SCRAP YARD", "Explore east • Salvage gears from crates", Color3.fromRGB(180, 190, 205))
	makePart(explore, "ScrapPileA", Vector3.new(4, 2.2, 3), scrapOrigin * CFrame.new(-6, 1.1, -3), Color3.fromRGB(130, 136, 145), Enum.Material.CorrodedMetal)
	makePart(explore, "ScrapPileB", Vector3.new(3.2, 1.6, 4.5), scrapOrigin * CFrame.new(5, 0.9, 2), Color3.fromRGB(150, 120, 90), Enum.Material.Metal)
	local scrapNode = makePart(
		explore,
		"ScrapCrate",
		Vector3.new(4.8, 3.4, 4.8),
		scrapOrigin * CFrame.new(0, 1.8, 0),
		Color3.fromRGB(160, 168, 178),
		Enum.Material.Metal
	)
	tagMineNode(scrapNode, "ScrapGears", "SCRAP CRATE", "Mine for gears  |  Tier 2", Color3.fromRGB(190, 200, 210))
	local scrapEgg = makePart(
		explore,
		"ScrapyardHiddenCache",
		Vector3.new(3.2, 1.2, 3.2),
		scrapOrigin * CFrame.new(7.5, 0.7, -5.5),
		Color3.fromRGB(255, 190, 70),
		Enum.Material.Neon
	)
	makeSign(explore, "ScrapEggSign", scrapOrigin.Position + Vector3.new(7.5, 3.5, -5.5), "FORGOTTEN CACHE", "Peek behind the piles…", Color3.fromRGB(255, 200, 90))
	attachEasterEggPrompt(scrapEgg, "ScrapyardHiddenCache", "+20 Trophies", 20, "Found the Scrapyard Forgotten Cache!", nil)

	-- MAGMA VENT RIDGE (south-west of quarry) — Tier 3
	local ventOrigin = CFrame.new(-125, 0, -72)
	makePart(explore, "VentRockFloor", Vector3.new(22, 1.4, 18), ventOrigin * CFrame.new(0, -0.2, 0), Color3.fromRGB(70, 52, 48), Enum.Material.Rock)
	makePart(explore, "VentGlowRing", Vector3.new(10, 0.6, 10), ventOrigin * CFrame.new(0, 0.4, 0), Color3.fromRGB(255, 110, 40), Enum.Material.Neon, true, false, 0.15)
	makeSign(explore, "VentSign", ventOrigin.Position + Vector3.new(0, 8, 7), "MAGMA VENT RIDGE", "Explore SW of quarry • Heat-forged cores", Color3.fromRGB(255, 130, 70))
	makePart(explore, "VentSpireA", Vector3.new(2.5, 7, 2.5), ventOrigin * CFrame.new(-5, 3.5, -3), Color3.fromRGB(90, 55, 45), Enum.Material.Rock)
	makePart(explore, "VentSpireB", Vector3.new(2.2, 5.5, 2.2), ventOrigin * CFrame.new(5, 2.8, 2), Color3.fromRGB(100, 60, 48), Enum.Material.Rock)
	local magmaNode = makePart(
		explore,
		"LavaVentCore",
		Vector3.new(5.8, 3.8, 5.8),
		ventOrigin * CFrame.new(0, 2.1, 0),
		Color3.fromRGB(255, 96, 36),
		Enum.Material.CrackedLava
	)
	tagMineNode(magmaNode, "MagmaCore", "LAVA VENT", "Mine Magma Cores  |  Tier 3", Color3.fromRGB(255, 140, 70))

	-- GLACIER OUTCROP (far west) — Tier 3
	local glacierOrigin = CFrame.new(-135, 0, 8)
	makePart(explore, "GlacierShelf", Vector3.new(24, 1.2, 20), glacierOrigin * CFrame.new(0, -0.2, 0), Color3.fromRGB(190, 230, 245), Enum.Material.Ice)
	makePart(explore, "GlacierWall", Vector3.new(20, 10, 4), glacierOrigin * CFrame.new(0, 5, -8), Color3.fromRGB(160, 220, 245), Enum.Material.Glacier)
	makeSign(explore, "GlacierSign", glacierOrigin.Position + Vector3.new(0, 9, 8), "GLACIER OUTCROP", "Explore far west • Frost crystals", Color3.fromRGB(150, 230, 255))
	makePart(explore, "IceSpikeA", Vector3.new(2, 6, 2), glacierOrigin * CFrame.new(-6, 3.2, 0), Color3.fromRGB(200, 245, 255), Enum.Material.Ice)
	makePart(explore, "IceSpikeB", Vector3.new(1.6, 4.5, 1.6), glacierOrigin * CFrame.new(5, 2.4, 2), Color3.fromRGB(180, 235, 255), Enum.Material.Ice)
	local frostNode = makePart(
		explore,
		"GlacierCrystal",
		Vector3.new(5.2, 5.4, 5.2),
		glacierOrigin * CFrame.new(0, 2.9, 1),
		Color3.fromRGB(145, 232, 255),
		Enum.Material.Ice
	)
	tagMineNode(frostNode, "FrostCrystal", "FROST CRYSTAL", "Mine for frost  |  Tier 3", Color3.fromRGB(160, 235, 255))

	-- Hub explore hint (Aether still event-only)
	makeSign(hub, "ExploreHintSign", Vector3.new(0, 5, 18), "EXPLORE THE MAP", "Grove • Scrap Yard • Magma Vent • Glacier  |  Aether = Meteor events", Color3.fromRGB(120, 210, 255))

	-- 5. IRON GYM PAVILION + SKY-ISLAND EASTER EGG
	local gym = Instance.new("Folder")
	gym.Name = "IronGymZone"
	gym.Parent = root

	local gymCenter = CFrame.new(110, 0, -40)
	local gymFloorSize = Vector3.new(56, 1.4, 56)
	makePart(gym, "GymFloor", gymFloorSize, gymCenter * CFrame.new(0, -0.3, 0), Color3.fromRGB(72, 74, 82), Enum.Material.Cobblestone)
	makeZoneCurbRing(gym, "Gym", gymCenter * CFrame.new(0, -0.3, 0), gymFloorSize, 1.1, 1.6, Color3.fromRGB(118, 96, 92))
	makePart(gym, "GymCrimsonBorder", Vector3.new(56, 0.7, 1.4), gymCenter * CFrame.new(0, 0.2, -26), Color3.fromRGB(178, 78, 88), Enum.Material.Metal)
	makeSign(gym, "GymSign", gymCenter.Position + Vector3.new(0, 6, 16), "IRON FORGE GYM", "Craft gear • Train stats • Climb to Sky Anvil", Color3.fromRGB(210, 96, 108))

	local function tagGym(part: BasePart, equipId: string)
		part:SetAttribute("EquipId", equipId)
		CollectionService:AddTag(part, "GymStation")
	end

	local function buildDumbbellStation(anchor: CFrame)
		local pad = makePart(gym, "StationPad_Dumbbells", Vector3.new(9, 0.4, 9), anchor * CFrame.new(0, 0.6, 0), Color3.fromRGB(58, 64, 76), Enum.Material.DiamondPlate)
		tagGym(pad, "AnvilDumbbells")
		-- Anvil base
		makePart(gym, "AnvilBase", Vector3.new(3.2, 1.4, 2.2), anchor * CFrame.new(0, 1.4, -1.2), Color3.fromRGB(70, 74, 82), Enum.Material.Metal)
		makePart(gym, "AnvilHorn", Vector3.new(4.2, 1.1, 1.4), anchor * CFrame.new(0, 2.2, -1.2), Color3.fromRGB(95, 100, 110), Enum.Material.Metal)
		-- Dumbbell bar + plates
		local bar = makePart(gym, "DumbbellBar", Vector3.new(5.5, 0.35, 0.35), anchor * CFrame.new(0, 2.6, 1.4), Color3.fromRGB(200, 205, 215), Enum.Material.Metal)
		tagGym(bar, "AnvilDumbbells")
		makePart(gym, "DumbbellPlateL1", Vector3.new(0.5, 1.6, 1.6), anchor * CFrame.new(-2.3, 2.6, 1.4), Color3.fromRGB(230, 140, 95), Enum.Material.Metal)
		makePart(gym, "DumbbellPlateL2", Vector3.new(0.4, 1.2, 1.2), anchor * CFrame.new(-2.7, 2.6, 1.4), Color3.fromRGB(210, 120, 80), Enum.Material.Metal)
		makePart(gym, "DumbbellPlateR1", Vector3.new(0.5, 1.6, 1.6), anchor * CFrame.new(2.3, 2.6, 1.4), Color3.fromRGB(230, 140, 95), Enum.Material.Metal)
		makePart(gym, "DumbbellPlateR2", Vector3.new(0.4, 1.2, 1.2), anchor * CFrame.new(2.7, 2.6, 1.4), Color3.fromRGB(210, 120, 80), Enum.Material.Metal)
		addZoneSignOnPart(bar, "ANVIL DUMBBELLS", "[1] Craft  |  [2] Train Upper", Color3.fromRGB(230, 140, 95), 30)
	end

	local function buildSquatStation(anchor: CFrame)
		local pad = makePart(gym, "StationPad_Squat", Vector3.new(9, 0.4, 9), anchor * CFrame.new(0, 0.6, 0), Color3.fromRGB(58, 64, 76), Enum.Material.DiamondPlate)
		tagGym(pad, "PistonSquatRack")
		makePart(gym, "SquatUprightL", Vector3.new(0.55, 7, 0.55), anchor * CFrame.new(-2.2, 3.8, 0), Color3.fromRGB(90, 94, 105), Enum.Material.Metal)
		makePart(gym, "SquatUprightR", Vector3.new(0.55, 7, 0.55), anchor * CFrame.new(2.2, 3.8, 0), Color3.fromRGB(90, 94, 105), Enum.Material.Metal)
		local cross = makePart(gym, "SquatCrossbar", Vector3.new(5.2, 0.4, 0.4), anchor * CFrame.new(0, 5.6, 0), Color3.fromRGB(230, 180, 95), Enum.Material.Metal)
		tagGym(cross, "PistonSquatRack")
		makePart(gym, "SquatSafetyL", Vector3.new(1.4, 0.3, 0.6), anchor * CFrame.new(-2.2, 3.2, 0.6), Color3.fromRGB(200, 160, 80), Enum.Material.Metal)
		makePart(gym, "SquatSafetyR", Vector3.new(1.4, 0.3, 0.6), anchor * CFrame.new(2.2, 3.2, 0.6), Color3.fromRGB(200, 160, 80), Enum.Material.Metal)
		makePart(gym, "SquatPiston", Vector3.new(0.7, 2.4, 0.7), anchor * CFrame.new(0, 2.0, -1.6), Color3.fromRGB(120, 160, 200), Enum.Material.Metal)
		addZoneSignOnPart(cross, "PISTON SQUAT RACK", "[3] Craft  |  [4] Train Lower", Color3.fromRGB(230, 180, 95), 30)
	end

	local function buildTreadmillStation(anchor: CFrame)
		local pad = makePart(gym, "StationPad_Treadmill", Vector3.new(9, 0.4, 9), anchor * CFrame.new(0, 0.6, 0), Color3.fromRGB(58, 64, 76), Enum.Material.DiamondPlate)
		tagGym(pad, "TurbineTreadmill")
		local belt = makePart(gym, "TreadBelt", Vector3.new(3.2, 0.5, 7.5), anchor * CFrame.new(0, 1.0, 0.4), Color3.fromRGB(40, 44, 52), Enum.Material.Fabric)
		tagGym(belt, "TurbineTreadmill")
		makePart(gym, "TreadRailL", Vector3.new(0.25, 1.2, 6.5), anchor * CFrame.new(-1.7, 1.8, 0.2), Color3.fromRGB(110, 200, 150), Enum.Material.Metal)
		makePart(gym, "TreadRailR", Vector3.new(0.25, 1.2, 6.5), anchor * CFrame.new(1.7, 1.8, 0.2), Color3.fromRGB(110, 200, 150), Enum.Material.Metal)
		makePart(gym, "TreadConsole", Vector3.new(2.4, 1.6, 0.6), anchor * CFrame.new(0, 2.4, -3.2), Color3.fromRGB(70, 78, 90), Enum.Material.SmoothPlastic)
		makePart(gym, "TreadTurbine", Vector3.new(1.8, 1.8, 0.8), anchor * CFrame.new(0, 2.0, 3.6), Color3.fromRGB(90, 220, 180), Enum.Material.Neon, true, false, 0.2)
		addZoneSignOnPart(belt, "TURBINE TREADMILL", "[5] Craft  |  [6] Train Cardio", Color3.fromRGB(110, 200, 150), 30)
	end

	buildDumbbellStation(gymCenter * CFrame.new(-12, 0, 4))
	buildSquatStation(gymCenter * CFrame.new(0, 0, 4))
	buildTreadmillStation(gymCenter * CFrame.new(12, 0, 4))

	for stepIdx = 1, 6 do
		local stepCf = gymCenter * CFrame.new(14 + stepIdx * 2.2, stepIdx * 5.5, -10 - stepIdx * 1.5)
		makePart(
			gym,
			"SkyStep_" .. stepIdx,
			Vector3.new(6, 1.2, 6),
			stepCf,
			Color3.fromRGB(255, 246, 214),
			Enum.Material.SmoothPlastic
		)
	end

	local skyIsland = makePart(
		gym,
		"SkyIslandRelicPad",
		Vector3.new(14, 2.2, 14),
		gymCenter * CFrame.new(28, 36, -21),
		Color3.fromRGB(255, 214, 92),
		Enum.Material.Neon
	)
	-- Mini anvil silhouette on the sky island (readable egg landmark)
	makePart(gym, "SkyAnvilBase", Vector3.new(3.5, 1.5, 2.4), gymCenter * CFrame.new(28, 38, -21), Color3.fromRGB(70, 74, 82), Enum.Material.Metal)
	makePart(gym, "SkyAnvilTop", Vector3.new(4.5, 1.2, 1.6), gymCenter * CFrame.new(28, 39, -21), Color3.fromRGB(255, 200, 80), Enum.Material.Neon)
	attachEasterEggPrompt(skyIsland, "SkyIslandAnvil", "+40 Trophies", 40, "Reached the Sky-Island Anvil", "HeadhitterArch")
end

setupLighting()
buildWorldZones()

task.defer(function()
	local obbyRoot = Workspace:FindFirstChild("PlayerObbies") or Workspace:WaitForChild("PlayerObbies", 30)
	if not obbyRoot then
		return
	end
	for _, folder in ipairs(obbyRoot:GetChildren()) do
		attachLaneHeader(folder)
	end
	obbyRoot.ChildAdded:Connect(attachLaneHeader)
end)
