--!strict
-- Plays rblxai PlayVFX packs from ReplicatedStorage.VFX for player/event hooks.
-- Soft-fails when a pack folder or PlayVFX module is missing (incomplete zip downloads).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

local LocalPlayer = Players.LocalPlayer
local PlayerGui = LocalPlayer:WaitForChild("PlayerGui")

local miningFeedback = Remotes.GetEvent("MiningFeedback")
local obbyFeedback = Remotes.GetEvent("ObbyFeedback")

local juiceBus = PlayerGui:FindFirstChild("ForgeJuiceBus") :: BindableEvent?
if not juiceBus then
	juiceBus = Instance.new("BindableEvent")
	juiceBus.Name = "ForgeJuiceBus"
	juiceBus.Parent = PlayerGui
end

type VfxHandle = {
	Stop: (self: VfxHandle) -> (),
}

type PlayVfxModule = {
	Play: (anchor: Instance, opts: { [string]: any }?) -> VfxHandle?,
}

local function findVfxRoot(): Instance
	-- Preferred: ReplicatedStorage.VFX (Rojo). Also accept Shared.VFX if packs were dropped there in Studio.
	local root = ReplicatedStorage:FindFirstChild("VFX")
	if root then
		return root
	end
	local shared = ReplicatedStorage:FindFirstChild("Shared")
	local sharedVfx = shared and shared:FindFirstChild("VFX")
	if sharedVfx then
		return sharedVfx
	end
	root = Instance.new("Folder")
	root.Name = "VFX"
	root.Parent = ReplicatedStorage
	return root
end

local vfxRoot = findVfxRoot()

local catalog = if type(GameConfig.Assets) == "table" and type(GameConfig.Assets.VFX) == "table"
	then GameConfig.Assets.VFX
	else {}

local fallbacks = if type(GameConfig.Assets) == "table" and type(GameConfig.Assets.VFXFallbacks) == "table"
	then GameConfig.Assets.VFXFallbacks
	else {}

local abilityVfxMap = if type(GameConfig.Assets) == "table" and type(GameConfig.Assets.AbilityVfxMap) == "table"
	then GameConfig.Assets.AbilityVfxMap
	else {}

local assetIdTables = if type(GameConfig.Assets) == "table" and type(GameConfig.Assets.VFXAssetIds) == "table"
	then GameConfig.Assets.VFXAssetIds
	else {}

local moduleCache: { [string]: PlayVfxModule? } = {}
local missingLogged: { [string]: boolean } = {}
local activeLoops: { [string]: VfxHandle } = {}
local hydratedPacks: { [string]: boolean } = {}
local activeOneShots = 0
local feel = if type(GameConfig.FeedbackFeel) == "table" then GameConfig.FeedbackFeel else {}
local MAX_ONE_SHOTS = math.max(3, math.floor(tonumber(feel.MaxClientFxParts) or 10))

local function reducedVfx(): boolean
	return LocalPlayer:GetAttribute("ReducedEffects") == true or feel.ReducedEffectsDefault == true
end

local function toRbxAssetUrl(raw: string): string?
	if type(raw) ~= "string" or raw == "" then
		return nil
	end
	if string.sub(raw, 1, 13) == "rbxassetid://" then
		return if GameConfig.IsLiveAssetId(raw) then raw else nil
	end
	local numeric = string.match(raw, "^(%d+)$")
	if numeric and tonumber(numeric) and (tonumber(numeric) :: number) > 0 then
		return "rbxassetid://" .. numeric
	end
	return nil
end

-- Fill rblxai Textures/Meshes StringValues from GameConfig so Studio paste is optional
local function hydratePackAssetIds(packKey: string, folder: Instance)
	if hydratedPacks[packKey] then
		return
	end
	hydratedPacks[packKey] = true
	local idMap = assetIdTables[packKey]
	if type(idMap) ~= "table" then
		return
	end
	for _, inst in ipairs(folder:GetDescendants()) do
		if inst:IsA("StringValue") then
			local url = toRbxAssetUrl(tostring(idMap[inst.Name]))
			if url then
				inst.Value = url
			end
		end
	end
end

local function isPackContainer(inst: Instance?): boolean
	return inst ~= nil and (inst:IsA("Folder") or inst:IsA("Model"))
end

local function resolveFolder(packKey: string): Instance?
	local folderName = catalog[packKey]
	if type(folderName) ~= "string" or folderName == "" then
		return nil
	end
	-- Refresh root in case Studio/Rojo moved packs after script start
	vfxRoot = findVfxRoot()
	local searchRoots = { vfxRoot }
	local preferred = ReplicatedStorage:FindFirstChild("VFX")
	local shared = ReplicatedStorage:FindFirstChild("Shared")
	local sharedVfx = shared and shared:FindFirstChild("VFX")
	if preferred and preferred ~= vfxRoot then
		table.insert(searchRoots, preferred)
	end
	if sharedVfx and sharedVfx ~= vfxRoot then
		table.insert(searchRoots, sharedVfx)
	end

	for _, root in ipairs(searchRoots) do
		local folder = root:FindFirstChild(folderName)
		if isPackContainer(folder) then
			return folder
		end
		folder = root:FindFirstChild(packKey)
		if isPackContainer(folder) then
			return folder
		end
	end
	return nil
end

local function resolvePlayModule(packKey: string): PlayVfxModule?
	if moduleCache[packKey] ~= nil then
		return moduleCache[packKey]
	end
	local folder = resolveFolder(packKey)
	if not folder then
		if not missingLogged[packKey] then
			missingLogged[packKey] = true
			-- One-time soft note in output; not a warn spam
			print(("[VfxDirector] Pack missing: ReplicatedStorage.VFX.%s (drop rblxai folder when zip is ready)"):format(
				tostring(catalog[packKey] or packKey)
			))
		end
		moduleCache[packKey] = nil
		return nil
	end

	local playInst = folder:FindFirstChild("PlayVFX")
	if not playInst then
		-- Some rbxmx roots ARE the effect folder with PlayVFX nested one level down
		for _, child in ipairs(folder:GetChildren()) do
			local nested = child:FindFirstChild("PlayVFX")
			if nested then
				playInst = nested
				break
			end
		end
	end
	if not (playInst and playInst:IsA("ModuleScript")) then
		if not missingLogged[packKey .. "_mod"] then
			missingLogged[packKey .. "_mod"] = true
			print(("[VfxDirector] PlayVFX ModuleScript missing inside %s"):format(folder:GetFullName()))
		end
		moduleCache[packKey] = nil
		return nil
	end

	hydratePackAssetIds(packKey, folder)

	local ok, mod = pcall(require, playInst)
	if not ok or type(mod) ~= "table" or type(mod.Play) ~= "function" then
		if not missingLogged[packKey .. "_req"] then
			missingLogged[packKey .. "_req"] = true
			print(("[VfxDirector] Failed to require PlayVFX for %s"):format(packKey))
		end
		moduleCache[packKey] = nil
		return nil
	end

	moduleCache[packKey] = mod :: PlayVfxModule
	return moduleCache[packKey]
end

local function getCharacterAnchor(): BasePart?
	local character = LocalPlayer.Character
	if not character then
		return nil
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		return root
	end
	return nil
end

local function stopLoop(loopKey: string)
	local handle = activeLoops[loopKey]
	if handle then
		pcall(function()
			handle:Stop()
		end)
		activeLoops[loopKey] = nil
	end
end

local VFX_MAX_DISTANCE = 120

local function isAnchorInRange(anchor: Instance?): boolean
	if not anchor then
		return true
	end
	local char = LocalPlayer.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return true
	end
	local pos: Vector3? = nil
	if anchor:IsA("BasePart") then
		pos = anchor.Position
	elseif anchor:IsA("Model") then
		local pp = anchor.PrimaryPart or anchor:FindFirstChildWhichIsA("BasePart")
		pos = if pp then pp.Position else nil
	elseif anchor:IsA("Attachment") then
		pos = anchor.WorldPosition
	end
	if not pos then
		return true
	end
	return (pos - root.Position).Magnitude <= VFX_MAX_DISTANCE
end

local function playPack(packKey: string, anchor: Instance?, opts: { [string]: any }?, loopKey: string?): boolean
	if not isAnchorInRange(anchor) then
		return false
	end
	if reducedVfx() and loopKey == nil then
		-- Soft mode: skip non-loop one-shots that are purely cosmetic
		if packKey ~= "CourseClearFountain" and packKey ~= "AbilityHeavyPush" then
			return false
		end
	end
	if loopKey == nil and activeOneShots >= MAX_ONE_SHOTS then
		return false
	end
	local mod = resolvePlayModule(packKey)
	if not mod then
		return false
	end
	local target = anchor or getCharacterAnchor()
	if not target then
		return false
	end
	if loopKey then
		stopLoop(loopKey)
	end
	local playOpts = opts
	if reducedVfx() and type(opts) == "table" then
		playOpts = table.clone(opts)
		playOpts.scale = (tonumber(playOpts.scale) or 1) * 0.65
	end
	local ok, handle = pcall(function()
		return mod.Play(target, playOpts)
	end)
	if not ok then
		return false
	end
	if loopKey and handle then
		activeLoops[loopKey] = handle
	elseif loopKey == nil then
		activeOneShots += 1
		task.delay(tonumber(feel.FxLifetimeSec) or 0.85, function()
			activeOneShots = math.max(0, activeOneShots - 1)
		end)
	end
	return true
end

local function playPackOrFallback(packKey: string, anchor: Instance?, opts: { [string]: any }?, loopKey: string?): boolean
	if playPack(packKey, anchor, opts, loopKey) then
		return true
	end
	local fb = fallbacks[packKey]
	if type(fb) == "string" and fb ~= "" and fb ~= packKey then
		return playPack(fb, anchor, opts, loopKey)
	end
	return false
end

local function playAbilityJuice(category: string)
	local map = abilityVfxMap[category]
	if type(map) ~= "table" then
		return
	end
	local packKey = tostring(map.Pack or "")
	if packKey == "" then
		return
	end
	local opts = {
		scale = tonumber(map.Scale) or 1,
		speed = tonumber(map.Speed) or 1,
	}
	playPackOrFallback(packKey, nil, opts, nil)
end

local function playAtWorld(packKey: string, worldPos: Vector3, opts: { [string]: any }?)
	local char = LocalPlayer.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root and (worldPos - root.Position).Magnitude > VFX_MAX_DISTANCE then
		return
	end
	local anchor = Instance.new("Part")
	anchor.Name = "VfxAnchor_" .. packKey
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Transparency = 1
	anchor.Size = Vector3.new(0.2, 0.2, 0.2)
	anchor.Position = worldPos
	anchor.Parent = Workspace
	playPack(packKey, anchor, opts, nil)
	task.delay(6, function()
		if anchor.Parent then
			anchor:Destroy()
		end
	end)
end

local function findNodePart(nodeId: string): BasePart?
	for _, inst in ipairs(Workspace:GetDescendants()) do
		if inst:IsA("BasePart") and inst:GetAttribute("NodeId") == nodeId then
			return inst
		end
	end
	return nil
end

-- Ore break → MoltenOreBurst at the vein (falls back to player root)
miningFeedback.OnClientEvent:Connect(function(kind: any, arg1: any, _arg2: any, _arg3: any, arg4: any, arg5: any)
	if kind ~= "Broke" then
		return
	end
	local combo = math.max(1, math.floor(tonumber(arg5) or 1))
	local scale = 1 + math.min(0.35, (combo - 1) * 0.07)
	local mut = tostring(arg4 or "")
	local hue = if mut == "Gold" or mut == "Rich" then 20
		elseif mut == "Supercharged" or mut == "Overcharged" then 280
		else 0
	local opts = {
		scale = scale,
		speed = 1 + (combo - 1) * 0.05,
		hue = hue,
	}
	local nodePart = findNodePart(tostring(arg1))
	if nodePart then
		playAtWorld("MoltenOreBurst", nodePart.Position + Vector3.new(0, nodePart.Size.Y * 0.4, 0), opts)
	else
		playPack("MoltenOreBurst", nil, opts, nil)
	end
end)

-- Course clear → fountain on the runner
obbyFeedback.OnClientEvent:Connect(function(kind: any, ...: any)
	local args = { ... }
	if kind == "CourseCompleted" or kind == "Trophy" then
		local firstClearBonus = math.max(0, math.floor(tonumber(args[6]) or 0))
		local scale = if firstClearBonus > 0 then 1.45 else 1.15
		playPack("CourseClearFountain", nil, { scale = scale }, nil)
		if firstClearBonus > 0 then
			task.delay(0.35, function()
				playPack("CourseClearFountain", nil, { scale = 1.2 }, nil)
			end)
		end
	elseif kind == "FirstLaneGrew" or kind == "LaneGrewClaimed" then
		playPack("TrailSummitPortal", nil, { scale = 1.15 }, nil)
	elseif kind == "BouncePad" then
		-- light accent; Wind pack is looping so use one-shot scale burst if present
		playPackOrFallback("WindUpdraftVortex", nil, { scale = 0.85, speed = 1.3 }, "bouncePulse")
		task.delay(1.2, function()
			stopLoop("bouncePulse")
		end)
	elseif kind == "BraceStarted" then
		playAbilityJuice("AbilityBrace")
	elseif kind == "BraceHold" then
		playPackOrFallback("AbilityBrace", nil, { scale = 0.65, speed = 1.2 }, nil)
	elseif kind == "GroundPoundDive" then
		playAbilityJuice("AbilityPound")
	elseif kind == "MagmaTempered" then
		playPackOrFallback("PieceMagmaTemper", nil, { scale = 1.1, speed = 1 }, nil)
	elseif kind == "SweeperKnock" then
		playPackOrFallback("PieceSweeperHit", nil, { scale = 0.95, speed = 1.15 }, nil)
	elseif kind == "WallClingStart" then
		playAbilityJuice("AbilityCling")
	elseif kind == "GravityInvert" then
		playPackOrFallback("PieceGravityInvert", nil, { scale = 1.05, speed = 0.95 }, "gravityInvert")
		task.delay(math.clamp(tonumber(args[1]) or 3.5, 0.5, 8), function()
			stopLoop("gravityInvert")
		end)
	elseif kind == "EasterEgg" then
		playPack("TrailSummitPortal", nil, { scale = 1.2 }, nil)
	elseif kind == "PiecePlaced" then
		local pieceType = tostring(args[1] or "")
		local placedPart: BasePart? = nil
		local folder = Workspace:FindFirstChild("PlayerObbies")
		local mine = folder and folder:FindFirstChild("Obby_" .. tostring(LocalPlayer.UserId))
		if mine then
			local bestIdx = -1
			for _, d in ipairs(mine:GetDescendants()) do
				if d:IsA("BasePart") then
					local idx = tonumber(string.match(d.Name, "^Piece_(%d+)_"))
					if idx and idx > bestIdx then
						bestIdx = idx
						placedPart = d
					end
				end
			end
		end
		if placedPart then
			-- Brief highlight + metallic construct flash at the new piece
			local hl = Instance.new("Highlight")
			hl.Name = "ConstructHighlight"
			hl.Adornee = placedPart
			hl.FillColor = Color3.fromRGB(160, 210, 255)
			hl.OutlineColor = Color3.fromRGB(220, 235, 255)
			hl.FillTransparency = 0.45
			hl.OutlineTransparency = 0.1
			hl.Parent = placedPart
			task.delay(0.45, function()
				if hl.Parent then
					hl:Destroy()
				end
			end)
			playAtWorld("TrailSummitPortal", placedPart.Position + Vector3.new(0, placedPart.Size.Y * 0.35, 0), { scale = 0.55, speed = 1.25 })
		end
		if pieceType == "WindUpdraft" then
			playPackOrFallback("WindUpdraftVortex", placedPart, { scale = 1 }, "placeWind")
			task.delay(2.2, function()
				stopLoop("placeWind")
			end)
		elseif pieceType == "CollapsingMagma" then
			playPackOrFallback("PieceMagmaTemper", placedPart, { scale = 0.85, speed = 1.1 }, nil)
		elseif pieceType == "GlacierSlalom" then
			playPackOrFallback("PieceGlacierTraction", placedPart, { scale = 0.8, speed = 1 }, nil)
		elseif pieceType == "GravityInverter" then
			playPackOrFallback("PieceGravityInvert", placedPart, { scale = 0.9, speed = 1 }, nil)
		elseif pieceType == "SweeperBeam" then
			playPackOrFallback("PieceSweeperHit", placedPart, { scale = 0.7, speed = 0.9 }, nil)
		elseif pieceType == "HeavyPushGate" or pieceType == "BoulderPushGate" then
			playPackOrFallback("AbilityHeavyPush", placedPart, { scale = 0.7, speed = 0.95 }, nil)
		elseif not placedPart then
			playPackOrFallback("TrailSummitPortal", nil, { scale = 0.5, speed = 1.2 }, nil)
		end
	end
end)

-- Juice bus bridge (abilities + named packs)
if juiceBus then
	juiceBus.Event:Connect(function(category: any, arg2: any)
		if type(category) ~= "string" then
			return
		end
		if string.sub(category, 1, 7) == "Ability" then
			playAbilityJuice(category)
			return
		end
		if category == "VFX_MoltenOreBurst" then
			playPack("MoltenOreBurst", nil, nil, nil)
		elseif category == "VFX_CourseClear" then
			playPack("CourseClearFountain", nil, nil, nil)
		elseif category == "VFX_Meteor" then
			playPack("SkyfallMeteor", nil, { scale = 1.2 }, "arenaMeteor")
		elseif category == "VFX_Wind" then
			playPack("WindUpdraftVortex", nil, nil, "arenaWind")
		elseif category == "VFX_Portal" or category == "VFX_Trail" then
			playPack("TrailSummitPortal", nil, nil, "trailPortal")
		elseif category == "VFX_Stop" and type(arg2) == "string" then
			stopLoop(arg2)
		end
	end)
end

-- Arena / chaos events → meteor loop while LowGravityMeteor / MeteorChaos sky is active
local function syncArenaVfx()
	local active = tostring(Workspace:GetAttribute("ActiveArenaEvent") or "None")
	local chaos = tostring(ReplicatedStorage:GetAttribute("ChaosEvent") or "")
	local mood = tostring(ReplicatedStorage:GetAttribute("ActiveSkyMood") or "")
	local meteorActive = active == "LowGravityMeteor" or chaos == "LowGravityMeteor" or mood == "MeteorChaos"
	if meteorActive then
		if not activeLoops["arenaMeteor"] then
			playPack("SkyfallMeteor", nil, { scale = 1.25 }, "arenaMeteor")
		end
	else
		stopLoop("arenaMeteor")
	end
end

Workspace:GetAttributeChangedSignal("ActiveArenaEvent"):Connect(syncArenaVfx)
ReplicatedStorage:GetAttributeChangedSignal("ChaosEvent"):Connect(syncArenaVfx)
ReplicatedStorage:GetAttributeChangedSignal("ActiveSkyMood"):Connect(syncArenaVfx)
syncArenaVfx()

-- WindUpdraft obstacles: play vortex while local player overlaps tagged parts
local windTouched: { [BasePart]: boolean } = {}
local function bindWindPart(part: BasePart)
	if windTouched[part] then
		return
	end
	windTouched[part] = true
	part.Touched:Connect(function(hit)
		local character = LocalPlayer.Character
		if not character or not hit:IsDescendantOf(character) then
			return
		end
		if activeLoops["windObstacle"] then
			return
		end
		playPack("WindUpdraftVortex", part, { scale = 1, follow = true }, "windObstacle")
		task.delay(2.4, function()
			stopLoop("windObstacle")
		end)
	end)
end

local function scanWindParts()
	for _, inst in ipairs(Workspace:GetDescendants()) do
		if inst:IsA("BasePart") and inst:GetAttribute("PieceType") == "WindUpdraft" then
			bindWindPart(inst)
		end
	end
end

scanWindParts()
Workspace.DescendantAdded:Connect(function(inst)
	if inst:IsA("BasePart") and inst:GetAttribute("PieceType") == "WindUpdraft" then
		bindWindPart(inst)
	end
end)

-- Trail equip → portal flourish on character
LocalPlayer:GetAttributeChangedSignal("EquippedTrail"):Connect(function()
	local trail = tostring(LocalPlayer:GetAttribute("EquippedTrail") or "None")
	if trail ~= "" and trail ~= "None" then
		playPack("TrailSummitPortal", nil, { scale = 0.9 }, nil)
	end
end)

-- Hot-reload: if Studio pastes packs mid-session, clear module cache for that name
vfxRoot.ChildAdded:Connect(function(child)
	for packKey, folderName in pairs(catalog) do
		if child.Name == folderName or child.Name == packKey then
			moduleCache[packKey] = nil
			missingLogged[packKey] = nil
			missingLogged[packKey .. "_mod"] = nil
			missingLogged[packKey .. "_req"] = nil
		end
	end
end)
