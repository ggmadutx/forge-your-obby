--!strict
-- Builds vibrant color-zoned landmarks, Architect's Trial tower, and map Easter eggs.
-- Dresses the map with multi-part procedural architecture; optionally clones
-- stylized Models from ServerStorage when present (place-file art, not Rojo).

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

print("[WorldBuilder] Boot — loading modules…")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local DataManager = require(script.Parent:WaitForChild("DataManager"))
local SkyController = require(script.Parent:WaitForChild("SkyController"))
local DressKitBuilder = require(script.Parent:WaitForChild("DressKitBuilder"))

-- Incident P0 recovery: never hang forever if WorldIdentityBuilder failed to sync.
-- Missing identity module falls back to legacy PlazaAnvil so the core world still builds.
local WorldIdentityBuilder: any = nil
do
	local identityInst = script.Parent:FindFirstChild("WorldIdentityBuilder")
	if not identityInst then
		local okWait, waited = pcall(function()
			return script.Parent:WaitForChild("WorldIdentityBuilder", 8)
		end)
		if okWait then
			identityInst = waited
		end
	end
	if identityInst then
		local okReq, modOrErr = pcall(require, identityInst)
		if okReq then
			WorldIdentityBuilder = modOrErr
			print("[WorldBuilder] WorldIdentityBuilder loaded — GrandForge path available")
		else
			warn("[WorldBuilder] WorldIdentityBuilder require failed — using PlazaAnvil fallback:", modOrErr)
		end
	else
		warn("[WorldBuilder] WorldIdentityBuilder missing after 8s — using PlazaAnvil fallback (check Rojo sync)")
	end
end

local dressOk, dressErr = pcall(function()
	DressKitBuilder.EnsureAll()
end)
if not dressOk then
	warn("[WorldBuilder] DressKitBuilder.EnsureAll failed (continuing):", dressErr)
end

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

-- Lighting / atmosphere / day-night owned by SkyController (tweened moods + chaos overrides)
local function setupLighting()
	SkyController.Bootstrap()
	SkyController.StartDayNightCycle()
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

local function makeWedge(
	parent: Instance,
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material,
	canCollide: boolean?
): WedgePart
	local wedge = Instance.new("WedgePart")
	wedge.Name = name
	wedge.Size = size
	wedge.CFrame = cframe
	wedge.Color = color
	wedge.Material = material
	wedge.Anchored = true
	wedge.CanCollide = if canCollide == nil then true else canCollide
	wedge.Parent = parent
	return wedge
end

local function sanitizePropClone(root: Instance)
	for _, d in ipairs(root:GetDescendants()) do
		if d:IsA("Script") or d:IsA("LocalScript") or d:IsA("ModuleScript") then
			d:Destroy()
		elseif d:IsA("Humanoid") then
			d:Destroy()
		end
	end
end

local function applyDecorativeFlags(root: Instance, canCollide: boolean, canQuery: boolean)
	if root:IsA("BasePart") then
		root.Anchored = true
		root.CanCollide = canCollide
		root.CanQuery = canQuery
		root.CanTouch = canCollide
	end
	for _, d in ipairs(root:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = canCollide
			d.CanQuery = canQuery
			d.CanTouch = canCollide
		end
	end
end

-- Optional Studio art: ServerStorage Models named below. Missing = procedural fallback.
-- Searches nested folders + case-insensitive / spaced names (Toolbox packs nest under folders).
local function findServerTemplate(templateName: string): Instance?
	local exactNested = ServerStorage:FindFirstChild(templateName, true)
	if exactNested and (exactNested:IsA("Model") or exactNested:IsA("BasePart")) then
		return exactNested
	end
	local lowerWanted = string.lower(templateName)
	local wantedCompact = string.gsub(lowerWanted, "[^%w]", "")
	local caseMatch: Instance? = nil
	local compactMatch: Instance? = nil
	for _, d in ipairs(ServerStorage:GetDescendants()) do
		if d:IsA("Model") or d:IsA("BasePart") then
			local n = string.lower(d.Name)
			if n == lowerWanted then
				caseMatch = d
				break
			end
			local compact = string.gsub(n, "[^%w]", "")
			if compact == wantedCompact and compactMatch == nil then
				compactMatch = d
			end
		end
	end
	return caseMatch or compactMatch
end

local loggedMissingProps = false

local function getPropHeight(inst: Instance): number
	if inst:IsA("Model") then
		local _, size = inst:GetBoundingBox()
		return size.Y
	elseif inst:IsA("BasePart") then
		return inst.Size.Y
	end
	return 1
end

local function groundAlignProp(inst: Instance, worldCf: CFrame)
	if inst:IsA("Model") then
		pcall(function()
			inst:PivotTo(worldCf)
			local bboxCf, bboxSize = inst:GetBoundingBox()
			local bottom = bboxCf.Position.Y - bboxSize.Y * 0.5
			local lift = worldCf.Position.Y - bottom
			inst:PivotTo(inst:GetPivot() * CFrame.new(0, lift, 0))
		end)
	elseif inst:IsA("BasePart") then
		inst.CFrame = worldCf * CFrame.new(0, inst.Size.Y * 0.5, 0)
	end
end

-- targetHeightStuds: optional — scales kits that are tiny/huge from Toolbox into readable sizes
local function tryPlaceServerProp(
	parent: Instance,
	templateName: string,
	instanceName: string,
	worldCf: CFrame,
	scale: number?,
	canCollide: boolean?,
	canQuery: boolean?,
	targetHeightStuds: number?
): boolean
	local template = findServerTemplate(templateName)
	if not template then
		return false
	end
	local clone = template:Clone()
	clone.Name = instanceName
	sanitizePropClone(clone)
	local s = if scale and scale > 0 then scale else 1
	local collide = if canCollide == nil then false else canCollide
	local query = if canQuery == nil then false else canQuery
	applyDecorativeFlags(clone, collide, query)
	clone.Parent = parent

	if clone:IsA("Model") then
		local primary = clone.PrimaryPart or clone:FindFirstChildWhichIsA("BasePart", true)
		if primary and not clone.PrimaryPart then
			clone.PrimaryPart = primary
		end
		if targetHeightStuds and targetHeightStuds > 0 then
			local h = getPropHeight(clone)
			if h > 0.2 then
				s *= (targetHeightStuds / h)
			end
		end
		if math.abs(s - 1) > 0.02 then
			pcall(function()
				clone:ScaleTo(s)
			end)
		end
		groundAlignProp(clone, worldCf)
	elseif clone:IsA("BasePart") then
		if targetHeightStuds and targetHeightStuds > 0 and clone.Size.Y > 0.2 then
			s *= (targetHeightStuds / clone.Size.Y)
		end
		if math.abs(s - 1) > 0.02 then
			clone.Size = clone.Size * s
		end
		groundAlignProp(clone, worldCf)
	else
		clone:Destroy()
		return false
	end
	return true
end

local function debugLogServerPropsOnce()
	if loggedMissingProps then
		return
	end
	loggedMissingProps = true
	local wanted = {
		"QuarryArch",
		"StoneArchway",
		"QuarryCliff",
		"StylizedRock",
		"ForgeCanopy",
		"PlazaAnvil",
		"StylizedTree",
		"StylizedBush",
		"StonePillar",
	}
	local found = {}
	local missing = {}
	local wrongType = {}
	for _, name in ipairs(wanted) do
		if findServerTemplate(name) then
			table.insert(found, name)
		else
			-- Same name may exist as Hat/Folder/etc. — not usable as decorative Model/BasePart
			local anyNamed = ServerStorage:FindFirstChild(name, true)
			if anyNamed and not (anyNamed:IsA("Model") or anyNamed:IsA("BasePart")) then
				table.insert(wrongType, name .. " (" .. anyNamed.ClassName .. ")")
			else
				table.insert(missing, name)
			end
		end
	end
	if #found > 0 then
		print("[WorldBuilder] ServerStorage props found (Model/BasePart): ", table.concat(found, ", "))
	end
	if #wrongType > 0 then
		warn(
			"[WorldBuilder] ServerStorage props WRONG TYPE (need Model or BasePart; using procedural): ",
			table.concat(wrongType, ", ")
		)
	end
	if #missing > 0 then
		warn(
			"[WorldBuilder] ServerStorage props missing (optional place-file art; using procedural — expected if never imported): ",
			table.concat(missing, ", ")
		)
	end
	-- List direct ServerStorage children so rename typos are obvious in Output
	local kids = {}
	for _, child in ipairs(ServerStorage:GetChildren()) do
		table.insert(kids, child.Name .. " (" .. child.ClassName .. ")")
	end
	if #kids > 0 then
		print("[WorldBuilder] ServerStorage children: ", table.concat(kids, " | "))
	else
		warn("[WorldBuilder] ServerStorage has no direct children — optional kits live in the place file (not Git/Rojo).")
	end
end

local function buildProceduralTree(parent: Instance, name: string, cf: CFrame, scale: number)
	local s = scale
	local trunk = makePart(
		parent,
		name .. "_Trunk",
		Vector3.new(1.8 * s, 7.2 * s, 1.8 * s),
		cf * CFrame.new(0, 3.6 * s, 0),
		Color3.fromRGB(92, 58, 32),
		Enum.Material.Wood,
		true,
		true
	)
	trunk.CanQuery = false
	local canopy = makePart(
		parent,
		name .. "_Canopy",
		Vector3.new(8.5 * s, 4.2 * s, 8.5 * s),
		cf * CFrame.new(0, 8.2 * s, 0),
		Color3.fromRGB(62, 148, 78),
		Enum.Material.LeafyGrass,
		true,
		false
	)
	canopy.CanQuery = false
	makePart(
		parent,
		name .. "_CanopyHigh",
		Vector3.new(5.5 * s, 3.2 * s, 5.5 * s),
		cf * CFrame.new(0.6 * s, 10.4 * s, -0.4 * s),
		Color3.fromRGB(48, 130, 68),
		Enum.Material.LeafyGrass,
		true,
		false
	).CanQuery = false
end

local function buildProceduralBush(parent: Instance, name: string, cf: CFrame, scale: number)
	local s = scale
	local bush = makePart(
		parent,
		name,
		Vector3.new(4.2 * s, 2.4 * s, 4.2 * s),
		cf * CFrame.new(0, 1.1 * s, 0),
		Color3.fromRGB(58, 132, 72),
		Enum.Material.LeafyGrass,
		true,
		false
	)
	bush.CanQuery = false
	makePart(
		parent,
		name .. "_Tuft",
		Vector3.new(2.6 * s, 1.6 * s, 2.6 * s),
		cf * CFrame.new(0.8 * s, 2.0 * s, 0.3 * s),
		Color3.fromRGB(72, 150, 84),
		Enum.Material.LeafyGrass,
		true,
		false
	).CanQuery = false
end

local function buildProceduralPillar(parent: Instance, name: string, cf: CFrame)
	makePart(parent, name .. "_Base", Vector3.new(3.2, 1.2, 3.2), cf * CFrame.new(0, 0.6, 0), Color3.fromRGB(210, 188, 150), Enum.Material.Sandstone)
	makePart(parent, name .. "_Shaft", Vector3.new(2.2, 9.5, 2.2), cf * CFrame.new(0, 5.8, 0), Color3.fromRGB(228, 208, 168), Enum.Material.Marble)
	makePart(parent, name .. "_Cap", Vector3.new(3.6, 1.0, 3.6), cf * CFrame.new(0, 11.0, 0), Color3.fromRGB(214, 168, 72), Enum.Material.Metal)
end

local function buildProceduralArch(parent: Instance, name: string, cf: CFrame)
	-- Plaza → Quarry mouth: walkable opening stays clear
	makePart(parent, name .. "_PillarL", Vector3.new(3.5, 14, 3.5), cf * CFrame.new(-8, 7, 0), Color3.fromRGB(92, 78, 68), Enum.Material.Rock)
	makePart(parent, name .. "_PillarR", Vector3.new(3.5, 14, 3.5), cf * CFrame.new(8, 7, 0), Color3.fromRGB(92, 78, 68), Enum.Material.Rock)
	makePart(parent, name .. "_Lintels", Vector3.new(20, 2.4, 4), cf * CFrame.new(0, 14.2, 0), Color3.fromRGB(78, 66, 58), Enum.Material.Rock)
	makePart(parent, name .. "_Beam", Vector3.new(19, 1.2, 1.4), cf * CFrame.new(0, 12.2, 0.6), Color3.fromRGB(110, 72, 42), Enum.Material.Wood, true, false)
	local runeL = makePart(parent, name .. "_RuneL", Vector3.new(0.4, 6, 0.4), cf * CFrame.new(-8, 7, 1.9), Color3.fromRGB(255, 140, 55), Enum.Material.Neon, true, false, 0.1)
	local runeR = makePart(parent, name .. "_RuneR", Vector3.new(0.4, 6, 0.4), cf * CFrame.new(8, 7, 1.9), Color3.fromRGB(255, 140, 55), Enum.Material.Neon, true, false, 0.1)
	runeL.CanQuery = false
	runeR.CanQuery = false
	local glow = Instance.new("PointLight")
	glow.Name = "ArchEmberLight"
	glow.Color = Color3.fromRGB(255, 150, 70)
	glow.Brightness = 1.2
	glow.Range = 28
	glow.Parent = runeL
end

local function buildProceduralCliff(parent: Instance, name: string, cf: CFrame, scale: number)
	local s = scale
	makePart(
		parent,
		name .. "_Mass",
		Vector3.new(14 * s, 18 * s, 7 * s),
		cf * CFrame.new(0, 9 * s, 0),
		Color3.fromRGB(72, 68, 64),
		Enum.Material.Rock
	)
	makeWedge(
		parent,
		name .. "_Slope",
		Vector3.new(10 * s, 10 * s, 6 * s),
		cf * CFrame.new(0, 5 * s, 4 * s) * CFrame.Angles(0, math.rad(180), 0),
		Color3.fromRGB(88, 82, 76),
		Enum.Material.Rock
	)
	local crack = makePart(
		parent,
		name .. "_EmberCrack",
		Vector3.new(0.5 * s, 10 * s, 0.5 * s),
		cf * CFrame.new(2 * s, 7 * s, 3.4 * s),
		Color3.fromRGB(255, 120, 45),
		Enum.Material.Neon,
		true,
		false,
		0.15
	)
	crack.CanQuery = false
end

local function buildProceduralForgeCanopy(parent: Instance, name: string, cf: CFrame)
	-- High pavilion over gym stations — no collision on roof so jumps/camera stay free
	makePart(parent, name .. "_PostFL", Vector3.new(1.4, 16, 1.4), cf * CFrame.new(-18, 8, -14), Color3.fromRGB(70, 74, 82), Enum.Material.Metal)
	makePart(parent, name .. "_PostFR", Vector3.new(1.4, 16, 1.4), cf * CFrame.new(18, 8, -14), Color3.fromRGB(70, 74, 82), Enum.Material.Metal)
	makePart(parent, name .. "_PostBL", Vector3.new(1.4, 16, 1.4), cf * CFrame.new(-18, 8, 14), Color3.fromRGB(70, 74, 82), Enum.Material.Metal)
	makePart(parent, name .. "_PostBR", Vector3.new(1.4, 16, 1.4), cf * CFrame.new(18, 8, 14), Color3.fromRGB(70, 74, 82), Enum.Material.Metal)
	local roof = makePart(
		parent,
		name .. "_Roof",
		Vector3.new(42, 1.6, 34),
		cf * CFrame.new(0, 16.4, 0),
		Color3.fromRGB(48, 52, 60),
		Enum.Material.Metal,
		true,
		false
	)
	roof.CanQuery = false
	makePart(parent, name .. "_Ridge", Vector3.new(44, 1.2, 2.2), cf * CFrame.new(0, 17.4, 0), Color3.fromRGB(178, 78, 88), Enum.Material.Metal, true, false).CanQuery = false
	makePart(parent, name .. "_BeamA", Vector3.new(38, 0.7, 0.7), cf * CFrame.new(0, 14.5, -8), Color3.fromRGB(110, 72, 42), Enum.Material.Wood, true, false).CanQuery = false
	makePart(parent, name .. "_BeamB", Vector3.new(38, 0.7, 0.7), cf * CFrame.new(0, 14.5, 8), Color3.fromRGB(110, 72, 42), Enum.Material.Wood, true, false).CanQuery = false
	local chimney = makePart(
		parent,
		name .. "_Chimney",
		Vector3.new(3.5, 8, 3.5),
		cf * CFrame.new(12, 20, -10),
		Color3.fromRGB(90, 86, 82),
		Enum.Material.Brick,
		true,
		false
	)
	chimney.CanQuery = false
	local ember = makePart(
		parent,
		name .. "_ChimneyGlow",
		Vector3.new(2.2, 1.2, 2.2),
		cf * CFrame.new(12, 24.2, -10),
		Color3.fromRGB(255, 130, 50),
		Enum.Material.Neon,
		true,
		false,
		0.2
	)
	ember.CanQuery = false
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 140, 70)
	light.Brightness = 1.4
	light.Range = 36
	light.Parent = ember
end

local function buildProceduralPlazaAnvil(parent: Instance, name: string, cf: CFrame)
	makePart(parent, name .. "_Pedestal", Vector3.new(8, 2.4, 8), cf * CFrame.new(0, 1.2, 0), Color3.fromRGB(190, 168, 130), Enum.Material.Sandstone)
	makePart(parent, name .. "_Body", Vector3.new(5.5, 2.8, 3.6), cf * CFrame.new(0, 3.8, 0), Color3.fromRGB(70, 74, 84), Enum.Material.Metal)
	makePart(parent, name .. "_Horn", Vector3.new(7.2, 1.6, 2.2), cf * CFrame.new(0.4, 5.0, 0), Color3.fromRGB(95, 100, 112), Enum.Material.Metal)
	makePart(parent, name .. "_GoldBand", Vector3.new(5.8, 0.35, 3.9), cf * CFrame.new(0, 4.4, 0), Color3.fromRGB(255, 196, 70), Enum.Material.Neon, true, false, 0.05).CanQuery = false
end

local function placeLandmarkOrFallback(
	parent: Instance,
	templateName: string,
	instanceName: string,
	worldCf: CFrame,
	scale: number?,
	canCollide: boolean?,
	canQuery: boolean?,
	fallback: () -> (),
	targetHeightStuds: number?
)
	if tryPlaceServerProp(parent, templateName, instanceName, worldCf, scale, canCollide, canQuery, targetHeightStuds) then
		return
	end
	fallback()
end

local function placeRockOrCliff(
	parent: Instance,
	instanceName: string,
	worldCf: CFrame,
	scale: number,
	targetHeight: number
)
	if tryPlaceServerProp(parent, "QuarryCliff", instanceName, worldCf, scale, true, true, targetHeight) then
		return
	end
	if tryPlaceServerProp(parent, "StylizedRock", instanceName, worldCf, scale, true, true, targetHeight) then
		return
	end
	buildProceduralCliff(parent, instanceName, worldCf, scale)
end

local function scatterMeadowLife(parent: Instance)
	-- Phase 6 Package B: denser fringe on CURRENT coords only (no Ring 2/3 / pad moves).
	local treeSpots: { { any } } = {
		-- South meadow
		{ CFrame.new(-48, 0, 52), 1.0 },
		{ CFrame.new(-68, 0, 44), 0.92 },
		{ CFrame.new(-88, 0, 54), 1.12 },
		{ CFrame.new(-28, 0, 62), 0.88 },
		{ CFrame.new(-8, 0, 68), 1.05 },
		{ CFrame.new(12, 0, 70), 0.95 },
		{ CFrame.new(36, 0, 60), 1.1 },
		{ CFrame.new(58, 0, 50), 0.9 },
		{ CFrame.new(78, 0, 42), 1.08 },
		{ CFrame.new(98, 0, 56), 0.98 },
		-- North fringe (behind trial / away from quarry wall)
		{ CFrame.new(-40, 0, -78), 0.95 },
		{ CFrame.new(-18, 0, -86), 1.05 },
		{ CFrame.new(18, 0, -84), 0.9 },
		{ CFrame.new(42, 0, -78), 1.12 },
		-- Far wings
		{ CFrame.new(-155, 0, -10), 1.15 },
		{ CFrame.new(-148, 0, 18), 0.92 },
		{ CFrame.new(150, 0, -8), 1.05 },
		{ CFrame.new(148, 0, 22), 0.88 },
		-- Path lining (offset off the sand roads)
		{ CFrame.new(-55, 0, -8), 0.85 },
		{ CFrame.new(-70, 0, -32), 0.9 },
		{ CFrame.new(55, 0, -8), 0.88 },
		{ CFrame.new(72, 0, -30), 0.95 },
		-- Package B: explore-zone silhouette densify (Grove / Scrap / Vent / Glacier shoulders)
		{ CFrame.new(-100, 0, 18), 0.95 },
		{ CFrame.new(-78, 0, 32), 1.05 },
		{ CFrame.new(42, 0, 28), 0.9 },
		{ CFrame.new(62, 0, 8), 1.0 },
		{ CFrame.new(-138, 0, -58), 1.08 },
		{ CFrame.new(-112, 0, -88), 0.92 },
		{ CFrame.new(-148, 0, 22), 0.98 },
		{ CFrame.new(-122, 0, -12), 0.88 },
	}
	for i, spot in ipairs(treeSpots) do
		local cf = spot[1] :: CFrame
		local scale = spot[2] :: number
		local yaw = CFrame.Angles(0, math.rad((i * 47) % 360), 0)
		placeLandmarkOrFallback(parent, "StylizedTree", "MeadowTree_" .. i, cf * yaw, scale, false, false, function()
			buildProceduralTree(parent, "MeadowTree_" .. i, cf * yaw, scale)
		end, 14)
	end

	local bushSpots: { CFrame } = {
		CFrame.new(-58, 0, 28),
		CFrame.new(-42, 0, 38),
		CFrame.new(-30, 0, 48),
		CFrame.new(-16, 0, 54),
		CFrame.new(8, 0, 56),
		CFrame.new(28, 0, 50),
		CFrame.new(46, 0, 40),
		CFrame.new(64, 0, 28),
		CFrame.new(-85, 0, -55),
		CFrame.new(-60, 0, -68),
		CFrame.new(60, 0, -66),
		CFrame.new(88, 0, -55),
		CFrame.new(-125, 0, 28),
		CFrame.new(-135, 0, -5),
		CFrame.new(128, 0, 26),
		CFrame.new(138, 0, -6),
		-- Path shoulders
		CFrame.new(-40, 0, -14),
		CFrame.new(-90, 0, -28),
		CFrame.new(40, 0, -14),
		CFrame.new(92, 0, -26),
		CFrame.new(30, 0, 24),
		CFrame.new(70, 0, 20),
		-- Package B bush densify (still clear of pads / nodes)
		CFrame.new(-96, 0, 12),
		CFrame.new(-74, 0, 16),
		CFrame.new(48, 0, 12),
		CFrame.new(68, 0, 6),
		CFrame.new(-130, 0, -64),
		CFrame.new(-118, 0, -48),
		CFrame.new(-142, 0, 14),
		CFrame.new(-128, 0, 0),
	}
	for i, cf in ipairs(bushSpots) do
		local yaw = CFrame.Angles(0, math.rad((i * 63) % 360), 0)
		local scale = 0.85 + ((i % 5) * 0.06)
		placeLandmarkOrFallback(parent, "StylizedBush", "MeadowBush_" .. i, cf * yaw, scale, false, false, function()
			buildProceduralBush(parent, "MeadowBush_" .. i, cf * yaw, scale)
		end, 3.2)
	end

	-- Boulder accents (uses QuarryCliff / StylizedRock)
	local rockSpots: { { any } } = {
		{ CFrame.new(-95, 0, -18), 0.7, 7 },
		{ CFrame.new(-78, 0, 8), 0.55, 5 },
		{ CFrame.new(82, 0, 10), 0.6, 5.5 },
		{ CFrame.new(105, 0, -18), 0.75, 7.5 },
		{ CFrame.new(-25, 0, 50), 0.5, 4.5 },
		{ CFrame.new(28, 0, 52), 0.55, 5 },
		{ CFrame.new(-120, 0, 5), 0.65, 6 },
		{ CFrame.new(118, 0, 8), 0.6, 5.5 },
		-- Package B rocks near explore ridges (collision ok — away from MineNodes)
		{ CFrame.new(-108, 0, -78), 0.58, 5.2 },
		{ CFrame.new(-142, 0, -4), 0.62, 5.8 },
		{ CFrame.new(56, 0, 32), 0.5, 4.2 },
	}
	for i, spot in ipairs(rockSpots) do
		local cf = spot[1] :: CFrame
		local scale = spot[2] :: number
		local height = spot[3] :: number
		local yaw = CFrame.Angles(0, math.rad((i * 51) % 360), 0)
		placeRockOrCliff(parent, "MeadowRock_" .. i, cf * yaw, scale, height)
	end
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

local function makeSign(parent: Instance, name: string, position: Vector3, title: string, subtitle: string, accent: Color3, maxDist: number?): BasePart
	local anchor = makePart(parent, name .. "_SignAnchor", Vector3.new(1, 1, 1), CFrame.new(position), accent, Enum.Material.Neon, true, false, 1)

	local billboard = Instance.new("BillboardGui")
	billboard.Name = name .. "_Label"
	billboard.Size = UDim2.fromOffset(200, 52)
	billboard.StudsOffset = Vector3.new(0, 5.2, 0)
	billboard.AlwaysOnTop = false
	billboard.MaxDistance = maxDist or 42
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
	return anchor
end

local function attachEasterEggPrompt(part: BasePart, eggId: string)
	local eggDef = if type(GameConfig.EasterEggs) == "table" then GameConfig.EasterEggs[eggId] else nil
	local rewardLabel = if type(eggDef) == "table" and type(eggDef.Label) == "string" then eggDef.Label else eggId
	local trophyReward = if type(eggDef) == "table" then math.max(0, math.floor(tonumber(eggDef.Trophies) or 0)) else 0
	local unlockPieceId = if type(eggDef) == "table" and type(eggDef.UnlockPiece) == "string" then eggDef.UnlockPiece else nil
	local unlockRelic = if type(eggDef) == "table" and type(eggDef.UnlockRelic) == "string" then eggDef.UnlockRelic else nil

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

		local ok, msg, grantedRelic = DataManager.ClaimEasterEgg(player, eggId, trophyReward, unlockPieceId)
		if ok then
			feedbackEvent:FireClient(player, "EasterEgg", trophyReward, rewardLabel)
			feedbackEvent:FireClient(player, "Info", 0, tostring(msg))
			if unlockPieceId then
				local label = if GameConfig.ObbyPieces[unlockPieceId] then GameConfig.ObbyPieces[unlockPieceId].Label else unlockPieceId
				feedbackEvent:FireClient(player, "Info", 0, ("Mastery unlocked: %s"):format(tostring(label)))
			end
			local relicId = grantedRelic or unlockRelic
			if type(relicId) == "string" and relicId ~= "" then
				local relicDef = if type(GameConfig.PrestigeRelics) == "table" then GameConfig.PrestigeRelics[relicId] else nil
				local rLabel = if type(relicDef) == "table" and type(relicDef.Label) == "string" then relicDef.Label else relicId
				feedbackEvent:FireClient(player, "Info", 0, ("Relic forged: %s"):format(rLabel))
			end
		else
			feedbackEvent:FireClient(player, "Info", 0, tostring(msg))
		end
	end)
end

local function addZoneSignOnPart(parent: BasePart, title: string, subtitle: string, accentColor: Color3, maxDist: number?, studsY: number?)
	local old = parent:FindFirstChild("ZoneBanner")
	if old then
		old:Destroy()
	end

	local gui = Instance.new("BillboardGui")
	gui.Name = "ZoneBanner"
	gui.Size = UDim2.fromOffset(176, 44)
	-- Lift station labels above HUD/FTUE/toast stack so they don't crush into screen center
	gui.StudsOffset = Vector3.new(0, studsY or 6.8, 0)
	gui.AlwaysOnTop = false
	gui.MaxDistance = maxDist or 18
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
	titleLbl.Size = UDim2.new(1, -10, 0, 22)
	titleLbl.Position = UDim2.fromOffset(5, 3)
	titleLbl.BackgroundTransparency = 1
	titleLbl.Font = Enum.Font.GothamBlack
	titleLbl.TextSize = 14
	titleLbl.TextColor3 = accentColor
	titleLbl.Text = title
	titleLbl.Parent = bg

	local subLbl = Instance.new("TextLabel")
	subLbl.Size = UDim2.new(1, -10, 0, 16)
	subLbl.Position = UDim2.fromOffset(5, 24)
	subLbl.BackgroundTransparency = 1
	subLbl.Font = Enum.Font.GothamMedium
	subLbl.TextSize = 11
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

	-- StartPad signage is owned by FeaturedLanes.LaneStatsHolo only.
	-- A second ZoneBanner here double-stacked titles and made the lane overlay unreadable.
	local function bindStartPad(child: Instance)
		if child.Name == "StartPad" and child:IsA("BasePart") then
			local old = child:FindFirstChild("ZoneBanner")
			if old then
				old:Destroy()
			end
		end
	end

	for _, c in ipairs(obbyFolder:GetChildren()) do
		bindStartPad(c)
	end
	obbyFolder.ChildAdded:Connect(bindStartPad)
end

local function buildWorldZones()
	debugLogServerPropsOnce()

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

	local dress = Instance.new("Folder")
	dress.Name = "WorldDressing"
	dress.Parent = root
	scatterMeadowLife(dress)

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
	local fountainWater = makePart(hub, "FountainWater", Vector3.new(11, 1.2, 11), CFrame.new(0, 0.6, -14), Color3.fromRGB(58, 184, 245), Enum.Material.Glass, true, false, 0.25)
	local fountainLight = Instance.new("PointLight")
	fountainLight.Name = "FountainGlow"
	fountainLight.Color = Color3.fromRGB(120, 210, 255)
	fountainLight.Brightness = 0.85
	fountainLight.Range = 22
	fountainLight.Parent = fountainWater

	-- Sprint 02A: Grand Forge landmark (replaces small PlazaAnvil). Pedestal-only collision.
	-- Prefer ServerStorage "GrandForge" mesh kit when authored; else procedural.
	-- If WorldIdentityBuilder is unavailable, always fall back so HubPlaza still completes.
	local identity = if type(GameConfig.WorldIdentity) == "table" then GameConfig.WorldIdentity else nil
	local usedIdentity = false
	if WorldIdentityBuilder and (identity == nil or identity.GrandForgeEnabled ~= false) then
		local okId, idErr = pcall(function()
			WorldIdentityBuilder.BuildGrandForge(hub, CFrame.new(0, 0, 10))
			WorldIdentityBuilder.ApplyPlazaAccents(hub)
			WorldIdentityBuilder.BuildShowcaseBeacon(hub)
		end)
		if okId then
			usedIdentity = true
		else
			warn("[WorldBuilder] GrandForge identity failed — PlazaAnvil fallback:", idErr)
		end
	end
	if not usedIdentity then
		placeLandmarkOrFallback(hub, "PlazaAnvil", "PlazaAnvil", CFrame.new(0, 0, 10), 1, true, true, function()
			buildProceduralPlazaAnvil(hub, "PlazaAnvil", CFrame.new(0, 0, 10))
		end)
	end
	for i, pillarCf in ipairs({
		CFrame.new(-22, 0, -22),
		CFrame.new(22, 0, -22),
		CFrame.new(-22, 0, 22),
		CFrame.new(22, 0, 22),
	}) do
		placeLandmarkOrFallback(hub, "StonePillar", "PlazaPillar_" .. i, pillarCf, 1, true, true, function()
			buildProceduralPillar(hub, "PlazaPillar_" .. i, pillarCf)
		end)
	end

	makeSign(hub, "HubSign", Vector3.new(0, 5, -14), "FORGE YOUR OBBY", "Forge the course · Make them wipe", Color3.fromRGB(255, 196, 54))

	local trollLedge = makePart(
		hub,
		"UnderBridgeTrollLedge",
		Vector3.new(12, 1.5, 10),
		CFrame.new(0, -13, 38),
		Color3.fromRGB(165, 85, 225),
		Enum.Material.SmoothPlastic
	)
	makeSign(hub, "TrollSign", Vector3.new(0, -10, 38), "NO SHORTCUTS!", "Secret Troll Relic", Color3.fromRGB(195, 115, 255))
	attachEasterEggPrompt(trollLedge, "UnderBridgeTroll")

	-- 3. ARCHITECT'S TRIAL TOWER
	local tower = Instance.new("Folder")
	tower.Name = "ArchitectsTrialTower"
	tower.Parent = root

	local towerBase = CFrame.new(0, 0, -56)
	makePart(tower, "TrialBasePad", Vector3.new(24, 1.5, 24), towerBase * CFrame.new(0, 0.4, 0), Color3.fromRGB(42, 46, 66), Enum.Material.Slate)
	-- Phase 4: leave climb geometry alone until wipe-rate data says it's too easy
	makeSign(
		tower,
		"TrialSign",
		towerBase.Position + Vector3.new(0, 6, 10),
		"ARCHITECT'S TRIAL",
		"Expect wipes • No checkpoints • Mastery only",
		Color3.fromRGB(255, 86, 128)
	)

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
	attachEasterEggPrompt(crownPad, "ArchitectsTrialSummit")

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

	-- Quarry mouth on the path from plaza (gameplay floor / veins untouched)
	local quarryArchCf = quarryCenter * CFrame.new(0, 0, 30) * CFrame.Angles(0, math.rad(180), 0)
	if not tryPlaceServerProp(quarry, "QuarryArch", "QuarryArch", quarryArchCf, 1, true, false)
		and not tryPlaceServerProp(quarry, "StoneArchway", "QuarryArch", quarryArchCf, 1, true, false)
	then
		buildProceduralArch(quarry, "QuarryArch", quarryArchCf)
	end

	local cliffPlacements: { { any } } = {
		{ quarryCenter * CFrame.new(-30, 0, -8) * CFrame.Angles(0, math.rad(70), 0), 1.0, 16 },
		{ quarryCenter * CFrame.new(30, 0, -6) * CFrame.Angles(0, math.rad(-70), 0), 1.0, 16 },
		{ quarryCenter * CFrame.new(-22, 0, -22) * CFrame.Angles(0, math.rad(25), 0), 0.9, 14 },
		{ quarryCenter * CFrame.new(22, 0, -24) * CFrame.Angles(0, math.rad(-30), 0), 0.95, 14 },
		{ quarryCenter * CFrame.new(0, 0, -34), 1.15, 18 },
		{ quarryCenter * CFrame.new(-34, 0, 6) * CFrame.Angles(0, math.rad(90), 0), 0.85, 12 },
		{ quarryCenter * CFrame.new(34, 0, 8) * CFrame.Angles(0, math.rad(-90), 0), 0.85, 12 },
		{ quarryCenter * CFrame.new(-16, 0, 18) * CFrame.Angles(0, math.rad(140), 0), 0.7, 9 },
		{ quarryCenter * CFrame.new(16, 0, 18) * CFrame.Angles(0, math.rad(-140), 0), 0.7, 9 },
	}
	for i, entry in ipairs(cliffPlacements) do
		local cf = entry[1] :: CFrame
		local scale = entry[2] :: number
		local height = entry[3] :: number
		placeRockOrCliff(quarry, "QuarryCliff_" .. i, cf, scale, height)
	end

	makeSign(
		quarry,
		"QuarrySign",
		quarryCenter.Position + Vector3.new(0, 6, 16),
		"EMBER QUARRY",
		"Fe / Ti / Obs → gym gear + early lane pieces",
		Color3.fromRGB(210, 128, 64)
	)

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
	attachEasterEggPrompt(caveShrine, "WaterfallCrystalShrine")

	-- Multi-vein quarry: each ore type gets several independent MineNodes (no shared single rock)
	local quarryIcons = if type(GameConfig.Assets) == "table" then GameConfig.Assets.QuarryIcons else nil
	local veinCfg = if type(GameConfig.QuarryVeins) == "table" then GameConfig.QuarryVeins else nil
	local legacyStudioNames: { [string]: string } = {
		Iron = "IronRock",
		Titanium = "TitaniumRock",
		Obsidian = "ObsidianRock",
	}

	local function placeQuarryVein(oreKey: string, index: number, worldPos: Vector3, label: string, sub: string, color: Color3)
		local partName = oreKey .. "Vein_" .. tostring(index)
		local targetPart: BasePart? = nil
		-- First Iron/Titanium/Obsidian slot can adopt a Studio-authored rock if present
		if index == 1 then
			local legacyName = legacyStudioNames[oreKey]
			local rock = if legacyName then Workspace:FindFirstChild(legacyName) else nil
			if rock and rock:IsA("BasePart") then
				rock.Name = partName
				rock.Position = worldPos
				rock.Parent = quarry
				targetPart = rock
			elseif rock and rock:IsA("Model") then
				rock.Name = partName
				rock:PivotTo(CFrame.new(worldPos))
				rock.Parent = quarry
				targetPart = rock.PrimaryPart or rock:FindFirstChildWhichIsA("BasePart")
			end
		end
		if not targetPart then
			targetPart = makePart(
				quarry,
				partName,
				Vector3.new(6.2, 4.6, 6.2),
				CFrame.new(worldPos) * CFrame.Angles(0, math.rad((index * 37) % 360), 0),
				color,
				Enum.Material.Rock
			)
		end
		targetPart:SetAttribute("OreType", oreKey)
		CollectionService:AddTag(targetPart, "MineNode")
		addZoneSignOnPart(targetPart, label, sub, color, 26)
		local iconId = if type(quarryIcons) == "table" then quarryIcons[oreKey] else nil
		if GameConfig.IsLiveAssetId(iconId) then
			applyStudTexture(targetPart, iconId, 5, 0.35, Color3.fromRGB(245, 240, 230))
		end
		local idCfg = if type(GameConfig.WorldIdentity) == "table" then GameConfig.WorldIdentity else nil
		if WorldIdentityBuilder and (idCfg == nil or idCfg.ResourceDressEnabled ~= false) then
			pcall(function()
				WorldIdentityBuilder.DressMineNode(targetPart, oreKey)
			end)
		end
	end

	if type(veinCfg) == "table" then
		for oreKey, def in pairs(veinCfg) do
			if type(oreKey) == "string" and type(def) == "table" and type(def.Offsets) == "table" then
				local label = if type(def.Label) == "string" then def.Label else (oreKey:upper() .. " VEIN")
				local sub = if type(def.Sub) == "string" then def.Sub else "Mineable ore"
				local color = if typeof(def.Color) == "Color3" then def.Color else Color3.fromRGB(180, 180, 190)
				for i, offset in ipairs(def.Offsets) do
					if typeof(offset) == "Vector3" then
						local worldPos = (quarryCenter * CFrame.new(offset)).Position
						placeQuarryVein(oreKey, i, worldPos, label, sub, color)
					end
				end
			end
		end
	else
		-- Hard fallback if config missing
		placeQuarryVein("Iron", 1, (quarryCenter * CFrame.new(-8, 2.5, 6)).Position, "IRON VEIN", "Tier 1", Color3.fromRGB(195, 205, 220))
		placeQuarryVein("Titanium", 1, (quarryCenter * CFrame.new(0, 2.5, -4)).Position, "TITANIUM VEIN", "Tier 2", Color3.fromRGB(95, 210, 255))
		placeQuarryVein("Obsidian", 1, (quarryCenter * CFrame.new(8, 2.5, 6)).Position, "OBSIDIAN VEIN", "Tier 3", Color3.fromRGB(190, 110, 255))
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
		local idCfg = if type(GameConfig.WorldIdentity) == "table" then GameConfig.WorldIdentity else nil
		if WorldIdentityBuilder and (idCfg == nil or idCfg.ResourceDressEnabled ~= false) then
			pcall(function()
				WorldIdentityBuilder.DressMineNode(node, oreType)
			end)
		end
	end

	-- HARDWOOD GROVE (west meadow) — Tier 1 explore mat
	local groveOrigin = CFrame.new(-88, 0, 22)
	makePart(explore, "GroveFloor", Vector3.new(28, 1, 22), groveOrigin * CFrame.new(0, -0.4, 0), Color3.fromRGB(78, 118, 72), Enum.Material.Grass)
	makeSign(
		explore,
		"GroveSign",
		groveOrigin.Position + Vector3.new(0, 7, 8),
		"HARDWOOD GROVE",
		"Advanced mat — unlock mid pieces with strength",
		Color3.fromRGB(150, 210, 120)
	)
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
	tagMineNode(
		hardwoodNode,
		"Hardwood",
		"HARDWOOD STUMP",
		"→ Conveyor Bridge  |  get stronger first",
		Color3.fromRGB(160, 110, 70)
	)

	-- SCRAP YARD (between plaza & gym path) — Tier 2 explore mat
	local scrapOrigin = CFrame.new(52, 0, 18)
	makePart(explore, "ScrapPad", Vector3.new(24, 1, 18), scrapOrigin * CFrame.new(0, -0.4, 0), Color3.fromRGB(92, 96, 102), Enum.Material.Asphalt)
	makeSign(
		explore,
		"ScrapSign",
		scrapOrigin.Position + Vector3.new(0, 7, 7),
		"SCRAP YARD",
		"Advanced mat — mid pieces after gym strength",
		Color3.fromRGB(180, 190, 205)
	)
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
	tagMineNode(
		scrapNode,
		"ScrapGears",
		"SCRAP CRATE",
		"→ Spinning Sweeper  |  Brace-tier mat",
		Color3.fromRGB(190, 200, 210)
	)
	local scrapEgg = makePart(
		explore,
		"ScrapyardHiddenCache",
		Vector3.new(3.2, 1.2, 3.2),
		scrapOrigin * CFrame.new(7.5, 0.7, -5.5),
		Color3.fromRGB(255, 190, 70),
		Enum.Material.Neon
	)
	makeSign(explore, "ScrapEggSign", scrapOrigin.Position + Vector3.new(7.5, 3.5, -5.5), "FORGOTTEN CACHE", "Peek behind the piles…", Color3.fromRGB(255, 200, 90))
	attachEasterEggPrompt(scrapEgg, "ScrapyardHiddenCache")

	-- MAGMA VENT RIDGE (south-west of quarry) — Tier 3
	local ventOrigin = CFrame.new(-125, 0, -72)
	makePart(explore, "VentRockFloor", Vector3.new(22, 1.4, 18), ventOrigin * CFrame.new(0, -0.2, 0), Color3.fromRGB(70, 52, 48), Enum.Material.Rock)
	makePart(explore, "VentGlowRing", Vector3.new(10, 0.6, 10), ventOrigin * CFrame.new(0, 0.4, 0), Color3.fromRGB(255, 110, 40), Enum.Material.Neon, true, false, 0.15)
	makeSign(
		explore,
		"VentSign",
		ventOrigin.Position + Vector3.new(0, 8, 7),
		"MAGMA VENT RIDGE",
		"Late mat — unlock with Core strength",
		Color3.fromRGB(255, 130, 70)
	)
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
	tagMineNode(
		magmaNode,
		"MagmaCore",
		"LAVA VENT",
		"→ Collapsing Magma  |  Ground Pound tier",
		Color3.fromRGB(255, 140, 70)
	)

	-- GLACIER OUTCROP (far west) — Tier 3
	local glacierOrigin = CFrame.new(-135, 0, 8)
	makePart(explore, "GlacierShelf", Vector3.new(24, 1.2, 20), glacierOrigin * CFrame.new(0, -0.2, 0), Color3.fromRGB(190, 230, 245), Enum.Material.Ice)
	makePart(explore, "GlacierWall", Vector3.new(20, 10, 4), glacierOrigin * CFrame.new(0, 5, -8), Color3.fromRGB(160, 220, 245), Enum.Material.Glacier)
	makeSign(
		explore,
		"GlacierSign",
		glacierOrigin.Position + Vector3.new(0, 9, 8),
		"GLACIER OUTCROP",
		"Late mat — Ice Grip + strength unlock",
		Color3.fromRGB(150, 230, 255)
	)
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
	tagMineNode(
		frostNode,
		"FrostCrystal",
		"FROST CRYSTAL",
		"→ Glacier Slalom  |  not a starter piece",
		Color3.fromRGB(160, 235, 255)
	)

	-- Phase 2: server rivalry board (updated live by ObbyService)
	local rivalryAnchor = makePart(
		hub,
		"ServerRivalryBoard",
		Vector3.new(1.2, 1.2, 1.2),
		CFrame.new(0, 6, 28),
		Color3.fromRGB(255, 196, 54),
		Enum.Material.Neon,
		true,
		false,
		1
	)
	local rivalryGui = Instance.new("BillboardGui")
	rivalryGui.Name = "RivalryBillboard"
	rivalryGui.Size = UDim2.fromOffset(280, 200)
	rivalryGui.StudsOffset = Vector3.new(0, 4.5, 0)
	rivalryGui.MaxDistance = 55
	rivalryGui.AlwaysOnTop = false
	rivalryGui.Parent = rivalryAnchor
	local rivalryBg = Instance.new("Frame")
	rivalryBg.Size = UDim2.fromScale(1, 1)
	rivalryBg.BackgroundColor3 = Color3.fromRGB(14, 18, 28)
	rivalryBg.BackgroundTransparency = 0.08
	rivalryBg.BorderSizePixel = 0
	rivalryBg.Parent = rivalryGui
	local rivalryCorner = Instance.new("UICorner")
	rivalryCorner.CornerRadius = UDim.new(0, 10)
	rivalryCorner.Parent = rivalryBg
	local rivalryStroke = Instance.new("UIStroke")
	rivalryStroke.Color = Color3.fromRGB(255, 196, 54)
	rivalryStroke.Thickness = 2
	rivalryStroke.Parent = rivalryBg
	local rivalryTitle = Instance.new("TextLabel")
	rivalryTitle.Name = "Title"
	rivalryTitle.Size = UDim2.new(1, -16, 0, 22)
	rivalryTitle.Position = UDim2.fromOffset(8, 8)
	rivalryTitle.BackgroundTransparency = 1
	rivalryTitle.Font = Enum.Font.GothamBlack
	rivalryTitle.TextSize = 15
	rivalryTitle.TextColor3 = Color3.fromRGB(255, 220, 120)
	rivalryTitle.TextXAlignment = Enum.TextXAlignment.Left
	rivalryTitle.Text = "SERVER RIVALRY"
	rivalryTitle.Parent = rivalryBg
	local rivalryBody = Instance.new("TextLabel")
	rivalryBody.Name = "Body"
	rivalryBody.Size = UDim2.new(1, -16, 1, -40)
	rivalryBody.Position = UDim2.fromOffset(8, 34)
	rivalryBody.BackgroundTransparency = 1
	rivalryBody.Font = Enum.Font.GothamMedium
	rivalryBody.TextSize = 13
	rivalryBody.TextWrapped = true
	rivalryBody.TextYAlignment = Enum.TextYAlignment.Top
	rivalryBody.TextXAlignment = Enum.TextXAlignment.Left
	rivalryBody.TextColor3 = Color3.fromRGB(230, 236, 248)
	rivalryBody.Text = "Waiting for racers…"
	rivalryBody.Parent = rivalryBg

	-- Hub explore tour pad (was a dead sign — now ProximityPrompt cycles explore zones)
	local exploreHint = makeSign(
		hub,
		"ExploreHintSign",
		Vector3.new(0, 5, 18),
		"EXPLORE ADVANCED MATS",
		"Unlock with strength — not starter pieces",
		Color3.fromRGB(120, 210, 255)
	)
	local exploreStops = {
		{ Name = "Hardwood Grove", Cf = CFrame.new(-88, 6, 22) },
		{ Name = "Scrap Yard", Cf = CFrame.new(52, 6, 18) },
		{ Name = "Magma Vent Ridge", Cf = CFrame.new(-125, 6, -72) },
		{ Name = "Glacier Outcrop", Cf = CFrame.new(-135, 6, 8) },
	}
	local exploreTourIndexByUserId: { [number]: number } = {}
	local explorePrompt = Instance.new("ProximityPrompt")
	explorePrompt.Name = "ExploreTourPrompt"
	explorePrompt.ActionText = "Tour advanced mats"
	explorePrompt.ObjectText = "Strength-gated zones"
	explorePrompt.HoldDuration = 0
	explorePrompt.MaxActivationDistance = 14
	explorePrompt.RequiresLineOfSight = false
	explorePrompt.Parent = exploreHint
	explorePrompt.Triggered:Connect(function(player: Player)
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not root then
			return
		end
		local uid = player.UserId
		local idx = (exploreTourIndexByUserId[uid] or 0) % #exploreStops + 1
		exploreTourIndexByUserId[uid] = idx
		local stop = exploreStops[idx]
		root.CFrame = stop.Cf
		feedbackEvent:FireClient(
			player,
			"Info",
			0,
			("Advanced mat zone: %s (%d/%d) — mine after you get stronger!"):format(stop.Name, idx, #exploreStops)
		)
	end)

	-- 5. IRON GYM PAVILION + SKY-ISLAND EASTER EGG
	local gym = Instance.new("Folder")
	gym.Name = "IronGymZone"
	gym.Parent = root

	local gymCenter = CFrame.new(110, 0, -40)
	local gymFloorSize = Vector3.new(64, 1.4, 64)
	makePart(gym, "GymFloor", gymFloorSize, gymCenter * CFrame.new(0, -0.3, 0), Color3.fromRGB(72, 74, 82), Enum.Material.Cobblestone)
	makeZoneCurbRing(gym, "Gym", gymCenter * CFrame.new(0, -0.3, 0), gymFloorSize, 1.1, 1.6, Color3.fromRGB(118, 96, 92))
	makePart(gym, "GymCrimsonBorder", Vector3.new(64, 0.7, 1.4), gymCenter * CFrame.new(0, 0.2, -30), Color3.fromRGB(178, 78, 88), Enum.Material.Metal)

	-- Forge canopy over stations (roof non-colliding); pads / equipment coords unchanged
	local canopyCf = gymCenter * CFrame.new(0, 0, 4)
	placeLandmarkOrFallback(gym, "ForgeCanopy", "ForgeCanopy", canopyCf, 1, false, false, function()
		buildProceduralForgeCanopy(gym, "ForgeCanopy", canopyCf)
	end)

	makeSign(
		gym,
		"GymSign",
		gymCenter.Position + Vector3.new(0, 12, 24),
		"IRON FORGE GYM",
		"Craft gear • Train stats • Climb to Sky Anvil",
		Color3.fromRGB(210, 96, 108),
		32
	)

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
		addZoneSignOnPart(bar, "ANVIL DUMBBELLS", "[1] Craft  |  [2] Train Upper", Color3.fromRGB(230, 140, 95), 16, 7.2)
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
		addZoneSignOnPart(cross, "PISTON SQUAT RACK", "[3] Craft  |  [4] Train Lower", Color3.fromRGB(230, 180, 95), 16, 7.2)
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
		addZoneSignOnPart(belt, "TURBINE TREADMILL", "[5] Craft  |  [6] Train Cardio", Color3.fromRGB(110, 200, 150), 16, 7.2)
	end

	local function buildCoreCrucibleStation(anchor: CFrame)
		local pad = makePart(gym, "StationPad_Core", Vector3.new(9, 0.4, 9), anchor * CFrame.new(0, 0.6, 0), Color3.fromRGB(58, 64, 76), Enum.Material.DiamondPlate)
		tagGym(pad, "CoreCrucible")
		local bowl = makePart(gym, "CoreBowl", Vector3.new(3.6, 1.2, 3.6), anchor * CFrame.new(0, 1.4, 0), Color3.fromRGB(48, 36, 58), Enum.Material.Metal)
		tagGym(bowl, "CoreCrucible")
		-- Prefer ServerStorage GymKit_CoreCrucible dress (procedural or Studio override)
		local dressed = tryPlaceServerProp(
			gym,
			"GymKit_CoreCrucible",
			"CoreCrucibleDress",
			anchor * CFrame.new(0, 2.2, 0),
			1,
			false,
			false,
			5.2
		)
		if not dressed then
			makePart(gym, "CoreEmber", Vector3.new(2.2, 1.4, 2.2), anchor * CFrame.new(0, 2.2, 0), Color3.fromRGB(255, 120, 48), Enum.Material.Neon, true, false, 0.15)
			makePart(gym, "CoreRing", Vector3.new(4.4, 0.35, 4.4), anchor * CFrame.new(0, 1.9, 0), Color3.fromRGB(190, 90, 255), Enum.Material.Metal)
		end
		addZoneSignOnPart(bowl, "CORE CRUCIBLE", "[7] Craft  |  [8] Train Core", Color3.fromRGB(210, 120, 255), 16, 7.2)
	end

	-- Spread stations so billboards don't stack in the same screen column
	buildDumbbellStation(gymCenter * CFrame.new(-18, 0, 6))
	buildSquatStation(gymCenter * CFrame.new(0, 0, 10))
	buildTreadmillStation(gymCenter * CFrame.new(18, 0, 6))
	buildCoreCrucibleStation(gymCenter * CFrame.new(0, 0, -18))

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
	attachEasterEggPrompt(skyIsland, "SkyIslandAnvil")
end

local bootOk, bootErr = xpcall(function()
	setupLighting()
	buildWorldZones()
end, function(err)
	return debug.traceback(tostring(err), 2)
end)

if bootOk then
	local zones = Workspace:FindFirstChild("WorldZones")
	local partCount = 0
	if zones then
		for _, d in ipairs(zones:GetDescendants()) do
			if d:IsA("BasePart") then
				partCount += 1
			end
		end
	end
	print(("[WorldBuilder] READY — WorldZones parts=%d (expect hundreds)"):format(partCount))
	if not zones or partCount < 50 then
		warn("[WorldBuilder] WorldZones look incomplete — check Output for earlier errors")
	end
else
	warn("[WorldBuilder] FATAL — world build aborted:\n", bootErr)
end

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
