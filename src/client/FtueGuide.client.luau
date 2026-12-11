--!strict
--[[
	Sprint 02B — First-five-minutes activation coach.
	Server remains authoritative (FtueStep / abilities / CourseVerified).
	This UI: one primary objective, purpose copy, progress, world waypoint.
	ActivationLoop_v2 semantics are unchanged.
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)

local LocalPlayer = Players.LocalPlayer
local PlayerGui = LocalPlayer:WaitForChild("PlayerGui")
local TOUCH_ONLY = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled

local gui = Instance.new("ScreenGui")
gui.Name = "FtueGuideGui"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 25
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.Parent = PlayerGui

local function viewportSize(): Vector2
	local cam = Workspace.CurrentCamera
	if cam then
		return cam.ViewportSize
	end
	return Vector2.new(1280, 720)
end

local function bannerWidth(): number
	local desired = if TOUCH_ONLY then 520 else 560
	local vw = math.max(320, math.floor(viewportSize().X))
	return math.max(240, math.min(desired, vw - 24))
end

local banner = Instance.new("Frame")
banner.Name = "FtueBanner"
banner.Size = UDim2.fromOffset(bannerWidth(), if TOUCH_ONLY then 88 else 78)
banner.Position = UDim2.new(0.5, 0, 0, 126)
banner.AnchorPoint = Vector2.new(0.5, 0)
banner.BackgroundColor3 = Color3.fromRGB(20, 26, 40)
banner.BackgroundTransparency = 0.08
banner.Visible = false
banner.Parent = gui

local corner = Instance.new("UICorner")
corner.CornerRadius = UDim.new(0, 12)
corner.Parent = banner

local stroke = Instance.new("UIStroke")
stroke.Color = Color3.fromRGB(64, 214, 255)
stroke.Thickness = 2
stroke.Parent = banner

local actionLbl = Instance.new("TextLabel")
actionLbl.Name = "FtueAction"
actionLbl.Size = UDim2.new(1, -56, 0, if TOUCH_ONLY then 36 else 32)
actionLbl.Position = UDim2.fromOffset(12, 6)
actionLbl.BackgroundTransparency = 1
actionLbl.Font = Enum.Font.GothamBlack
actionLbl.TextSize = if TOUCH_ONLY then 14 else 15
actionLbl.TextWrapped = true
actionLbl.TextXAlignment = Enum.TextXAlignment.Left
actionLbl.TextYAlignment = Enum.TextYAlignment.Top
actionLbl.TextColor3 = Color3.fromRGB(255, 255, 255)
actionLbl.Text = ""
actionLbl.Parent = banner

local purposeLbl = Instance.new("TextLabel")
purposeLbl.Name = "FtuePurpose"
purposeLbl.Size = UDim2.new(1, -56, 0, 22)
purposeLbl.Position = UDim2.fromOffset(12, if TOUCH_ONLY then 42 else 38)
purposeLbl.BackgroundTransparency = 1
purposeLbl.Font = Enum.Font.Gotham
purposeLbl.TextSize = if TOUCH_ONLY then 12 else 13
purposeLbl.TextWrapped = true
purposeLbl.TextXAlignment = Enum.TextXAlignment.Left
purposeLbl.TextColor3 = Color3.fromRGB(160, 220, 255)
purposeLbl.Text = ""
purposeLbl.Parent = banner

local progressLbl = Instance.new("TextLabel")
progressLbl.Name = "FtueProgress"
progressLbl.Size = UDim2.new(1, -56, 0, 18)
progressLbl.Position = UDim2.fromOffset(12, if TOUCH_ONLY then 64 else 58)
progressLbl.BackgroundTransparency = 1
progressLbl.Font = Enum.Font.GothamMedium
progressLbl.TextSize = 11
progressLbl.TextXAlignment = Enum.TextXAlignment.Left
progressLbl.TextColor3 = Color3.fromRGB(255, 210, 120)
progressLbl.Text = ""
progressLbl.Parent = banner

local compass = Instance.new("TextLabel")
compass.Name = "FtueCompass"
compass.Size = UDim2.fromOffset(36, 36)
compass.Position = UDim2.new(1, -42, 0.5, -18)
compass.BackgroundTransparency = 1
compass.Font = Enum.Font.GothamBlack
compass.TextSize = 28
compass.TextColor3 = Color3.fromRGB(64, 214, 255)
compass.Text = "▲"
compass.Visible = false
compass.Parent = banner

-- World waypoint (one at a time)
local waypointPart: Part? = nil
local waypointGui: BillboardGui? = nil
local waypointBeam: Beam? = nil
local currentDest: BasePart? = nil
local orientationToasted = false
local competitionToasted = false

local function destroyWaypoint()
	if waypointBeam then
		waypointBeam:Destroy()
		waypointBeam = nil
	end
	if waypointGui then
		waypointGui:Destroy()
		waypointGui = nil
	end
	if waypointPart then
		waypointPart:Destroy()
		waypointPart = nil
	end
	currentDest = nil
end

local function ensureWaypoint(dest: BasePart?, label: string)
	if not dest or not dest.Parent then
		destroyWaypoint()
		return
	end
	if currentDest == dest and waypointPart and waypointPart.Parent then
		local title = waypointGui and waypointGui:FindFirstChild("Title") :: TextLabel?
		if title then
			title.Text = label
		end
		return
	end
	destroyWaypoint()
	currentDest = dest

	local marker = Instance.new("Part")
	marker.Name = "FtueWaypoint"
	marker.Size = Vector3.new(1.2, 1.2, 1.2)
	marker.Anchored = true
	marker.CanCollide = false
	marker.CanTouch = false
	marker.CanQuery = false
	marker.Material = Enum.Material.Neon
	marker.Color = Color3.fromRGB(64, 214, 255)
	marker.Transparency = 0.35
	marker.CFrame = dest.CFrame * CFrame.new(0, dest.Size.Y * 0.5 + 4, 0)
	marker.Parent = Workspace
	waypointPart = marker

	local bb = Instance.new("BillboardGui")
	bb.Name = "FtueWaypointGui"
	bb.Size = UDim2.fromOffset(160, 48)
	bb.StudsOffset = Vector3.new(0, 2.2, 0)
	bb.AlwaysOnTop = true
	bb.MaxDistance = 220
	bb.Parent = marker
	waypointGui = bb

	local title = Instance.new("TextLabel")
	title.Name = "Title"
	title.Size = UDim2.fromScale(1, 1)
	title.BackgroundColor3 = Color3.fromRGB(16, 22, 34)
	title.BackgroundTransparency = 0.2
	title.Font = Enum.Font.GothamBold
	title.TextSize = 13
	title.TextColor3 = Color3.fromRGB(255, 255, 255)
	title.TextWrapped = true
	title.Text = label
	title.Parent = bb
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 8)
	c.Parent = title

	-- Soft highlight ring on destination (non-colliding)
	local highlight = Instance.new("Highlight")
	highlight.Name = "FtueHighlight"
	highlight.FillTransparency = 0.85
	highlight.OutlineColor = Color3.fromRGB(64, 214, 255)
	highlight.OutlineTransparency = 0.2
	highlight.FillColor = Color3.fromRGB(64, 214, 255)
	highlight.Adornee = dest
	highlight.Parent = marker
end

local function getOwnObbyFolder(): Folder?
	local root = Workspace:FindFirstChild("PlayerObbies")
	if not root then
		return nil
	end
	local folder = root:FindFirstChild("Obby_" .. tostring(LocalPlayer.UserId))
	if folder and folder:IsA("Folder") then
		return folder
	end
	return nil
end

local function getOwnStartPad(): BasePart?
	local folder = getOwnObbyFolder()
	local pad = folder and folder:FindFirstChild("StartPad")
	if pad and pad:IsA("BasePart") then
		return pad
	end
	return nil
end

local function getOwnFinishPad(): BasePart?
	local folder = getOwnObbyFolder()
	local pad = folder and folder:FindFirstChild("FinishTrophyPad")
	if pad and pad:IsA("BasePart") then
		return pad
	end
	return nil
end

local function getNearestMineNode(oreType: string): BasePart?
	local character = LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local best: BasePart? = nil
	local bestDist = math.huge
	local origin = if root then root.Position else Vector3.zero
	for _, inst in ipairs(CollectionService:GetTagged("MineNode")) do
		if inst:IsA("BasePart") and tostring(inst:GetAttribute("OreType") or "") == oreType then
			local d = (inst.Position - origin).Magnitude
			if d < bestDist then
				bestDist = d
				best = inst
			end
		end
	end
	return best
end

local function getGymStation(equipId: string): BasePart?
	for _, inst in ipairs(CollectionService:GetTagged("GymStation")) do
		if inst:IsA("BasePart") and tostring(inst:GetAttribute("EquipId") or "") == equipId then
			return inst
		end
	end
	-- Fallback: gym zone center part if tagged stations missing
	local layout = if type(GameConfig.ObbyLayout) == "table" then GameConfig.ObbyLayout else nil
	local center = if layout and typeof(layout.GymCenter) == "Vector3" then layout.GymCenter else Vector3.new(110, 0, -40)
	local proxy = Workspace:FindFirstChild("FtueGymProxy") :: BasePart?
	if not proxy then
		proxy = Instance.new("Part")
		proxy.Name = "FtueGymProxy"
		proxy.Size = Vector3.new(2, 2, 2)
		proxy.Anchored = true
		proxy.CanCollide = false
		proxy.CanTouch = false
		proxy.CanQuery = false
		proxy.Transparency = 1
		proxy.Position = center + Vector3.new(0, 3, 0)
		proxy.Parent = Workspace
	else
		proxy.Position = center + Vector3.new(0, 3, 0)
	end
	return proxy
end

local function readMat(matId: string): number
	local a = tonumber(LocalPlayer:GetAttribute("Mat_" .. matId))
	if a ~= nil then
		return math.max(0, math.floor(a))
	end
	a = tonumber(LocalPlayer:GetAttribute(matId))
	if a ~= nil then
		return math.max(0, math.floor(a))
	end
	-- Ores mirrored historically
	if matId == "Iron" or matId == "Titanium" or matId == "Obsidian" then
		return math.max(0, math.floor(tonumber(LocalPlayer:GetAttribute("Ore_" .. matId)) or 0))
	end
	return 0
end

local function costProgress(cost: any): (string, boolean)
	if type(cost) ~= "table" then
		return "", true
	end
	local parts = {}
	local ready = true
	for matId, need in pairs(cost) do
		if type(matId) == "string" then
			local req = math.max(0, math.floor(tonumber(need) or 0))
			local have = readMat(matId)
			local short = if type(GameConfig.OreShortLabels) == "table" and type(GameConfig.OreShortLabels[matId]) == "string"
				then GameConfig.OreShortLabels[matId]
				else matId
			table.insert(parts, ("%s %d/%d"):format(short, math.min(have, req), req))
			if have < req then
				ready = false
			end
		end
	end
	table.sort(parts)
	return table.concat(parts, " · "), ready
end

local function pushRequired(): number
	local abilities = GameConfig.Abilities
	local heavy = if type(abilities) == "table" then abilities.HeavyPush else nil
	if type(heavy) == "table" then
		return math.max(1, math.floor(tonumber(heavy.Required) or 26))
	end
	return 26
end

local function starterStoneCount(): number
	local moments = if type(GameConfig.FirstMoments) == "table" then GameConfig.FirstMoments else nil
	return math.max(1, math.floor(tonumber(moments and moments.StarterLaneStoneCount) or 3))
end

local function starterTrophies(): number
	local moments = if type(GameConfig.FirstMoments) == "table" then GameConfig.FirstMoments else nil
	return math.max(1, math.floor(tonumber(moments and moments.StarterClearTrophies) or 10))
end

local function upperStat(): number
	return math.max(0, math.floor(tonumber(LocalPlayer:GetAttribute("Upper") or LocalPlayer:GetAttribute("Stat_Upper")) or 5))
end

local function obbyCount(): number
	return math.max(0, math.floor(tonumber(LocalPlayer:GetAttribute("ObbyCount")) or 0))
end

local function toastOnce(key: string, message: string, color: Color3)
	if key == "orient" then
		if orientationToasted then
			return
		end
		orientationToasted = true
	elseif key == "compete" then
		if competitionToasted then
			return
		end
		competitionToasted = true
	end
	local bus = PlayerGui:FindFirstChild("ForgeToastBus") :: BindableEvent?
	if bus then
		bus:Fire(message, color)
	end
end

type Objective = {
	Id: string,
	Action: string,
	Purpose: string,
	Progress: string,
	Dest: BasePart?,
	WaypointLabel: string,
}

local function resolveObjective(): Objective?
	local step = math.max(0, math.floor(tonumber(LocalPlayer:GetAttribute("FtueStep")) or 0))
	if step < 4 and LocalPlayer:GetAttribute("Equip_AnvilDumbbells") == true then
		step = 4
	end
	if step < 5 and LocalPlayer:GetAttribute("Ability_HeavyPush") == true then
		step = 5
	end

	local anvil = if type(GameConfig.GymEquipment) == "table" then GameConfig.GymEquipment.AnvilDumbbells else nil
	local anvilCost = if type(anvil) == "table" then anvil.Cost else { Iron = 8 }
	local gateDef = if type(GameConfig.ObbyPieces) == "table" then GameConfig.ObbyPieces.HeavyPushGate else nil
	local gateCost = if type(gateDef) == "table" then gateDef.Cost else { Iron = 6, Titanium = 1 }
	local placeable = if type(GameConfig.GetAbilityUnlockPlaceable) == "function"
		then GameConfig.GetAbilityUnlockPlaceable("HeavyPush")
		else "HeavyPushGate"
	local gateLabel = if type(gateDef) == "table" and type(gateDef.Label) == "string" then gateDef.Label else "Iron Gate"
	local req = pushRequired()
	local upper = upperStat()

	-- Core FTUE 0–1: own arena race
	if step <= 1 then
		toastOnce(
			"orient",
			"This is YOUR Architect Arena — build it, race it, make visitors wipe.",
			Color3.fromRGB(255, 210, 120)
		)
		local startPad = getOwnStartPad()
		local finish = getOwnFinishPad()
		local nearStart = true
		local character = LocalPlayer.Character
		local hrp = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if hrp and startPad and (hrp.Position - startPad.Position).Magnitude < 10 then
			nearStart = false
		end
		if nearStart or not finish then
			return {
				Id = "run_start",
				Action = "Touch your green Start Pad and race your lane",
				Purpose = "Learn your arena — guests will challenge this course later",
				Progress = ("Clear reward: +%d starter trophies"):format(starterTrophies()),
				Dest = startPad,
				WaypointLabel = "YOUR START",
			}
		end
		return {
			Id = "run_finish",
			Action = "Reach the gold Finish on your starter path",
			Purpose = "Prove the course — then upgrade it to make others wipe",
			Progress = ("Pieces: %d · Finish ahead"):format(obbyCount()),
			Dest = finish,
			WaypointLabel = "FINISH",
		}
	end

	-- Mine for craft materials
	if step == 2 then
		local prog, ready = costProgress(anvilCost)
		if ready then
			return {
				Id = "mine_ready",
				Action = "Head to Iron Forge Gym — you have the materials",
				Purpose = "Forge equipment that unlocks stronger obstacles",
				Progress = prog,
				Dest = getGymStation("AnvilDumbbells"),
				WaypointLabel = "GYM",
			}
		end
		return {
			Id = "mine_iron",
			Action = "Mine Iron at Ember Quarry",
			Purpose = "Gather materials to forge Anvil Dumbbells",
			Progress = prog,
			Dest = getNearestMineNode("Iron"),
			WaypointLabel = "IRON",
		}
	end

	-- Craft Anvil
	if step == 3 then
		local prog, ready = costProgress(anvilCost)
		local name = if type(anvil) == "table" and type(anvil.DisplayName) == "string" then anvil.DisplayName else "Anvil Dumbbells"
		return {
			Id = "craft_anvil",
			Action = if ready
				then ("Craft %s at the gym dock"):format(name)
				else ("Gather materials, then craft %s"):format(name),
			Purpose = "Forged gear unlocks training toward Heavy Push",
			Progress = prog .. if ready then " · READY" else "",
			Dest = getGymStation("AnvilDumbbells"),
			WaypointLabel = "CRAFT",
		}
	end

	-- Train Heavy Push
	if step == 4 then
		return {
			Id = "train_push",
			Action = ("Train Upper at Anvil Dumbbells (%d → %d)"):format(upper, req),
			Purpose = ("Unlock Heavy Push — then place %s on your lane"):format(gateLabel),
			Progress = ("Upper %d / %d · Next unlock: %s"):format(math.min(upper, req), req, tostring(placeable)),
			Dest = getGymStation("AnvilDumbbells"),
			WaypointLabel = "TRAIN",
		}
	end

	-- Continuation: place first HeavyPushGate (FtueStep already 5)
	-- Sprint 02C Task 11: do NOT advance on CourseVerified or piece count alone —
	-- require live HeavyPushGate on the architect's lane, then an authoritative verify clear.
	local hasPush = LocalPlayer:GetAttribute("Ability_HeavyPush") == true
	local verified = LocalPlayer:GetAttribute("CourseVerified") == true
	local count = obbyCount()

	local function laneHasHeavyPushGate(): boolean
		local root = Workspace:FindFirstChild("PlayerObbies")
		local folder = root and root:FindFirstChild("Obby_" .. tostring(LocalPlayer.UserId))
		if not folder then
			return false
		end
		for _, d in ipairs(folder:GetDescendants()) do
			if d:IsA("BasePart") and string.find(d.Name, "HeavyPushGate", 1, true) then
				return true
			end
		end
		return false
	end

	local hasGate = laneHasHeavyPushGate()

	if hasPush and not hasGate then
		local prog, ready = costProgress(gateCost)
		if not ready then
			return {
				Id = "gate_mats",
				Action = ("Mine materials for %s"):format(gateLabel),
				Purpose = "Gather what you need, then place the gate on your lane",
				Progress = prog,
				Dest = getNearestMineNode("Iron"),
				WaypointLabel = "MINE",
			}
		end
		return {
			Id = "place_gate",
			Action = ("Build dock → Iron Gate — place your first %s"):format(gateLabel),
			Purpose = "Add a skill gate so racers need Heavy Push to clear",
			Progress = prog .. " · READY TO PLACE",
			Dest = getOwnStartPad(),
			WaypointLabel = "BUILD HERE",
		}
	end

	-- Gate present: guide verify until CourseVerified after the upgraded clear
	-- (placing a piece clears CourseVerified server-side; clear with gate re-sets it)
	if hasPush and hasGate and not verified then
		return {
			Id = "verify_upgraded",
			Action = "Race your upgraded lane (with Iron Gate) to the Finish",
			Purpose = "Authoritative clear verifies the course guests will challenge",
			Progress = ("Pieces: %d · HeavyPushGate: yes · Verified: no"):format(count),
			Dest = getOwnStartPad(),
			WaypointLabel = "RACE IT",
		}
	end

	local continueCoach = true
	local moments = if type(GameConfig.FirstMoments) == "table" then GameConfig.FirstMoments else nil
	if moments and moments.ActivationCoachContinueAfterFtue == false then
		continueCoach = false
	end

	-- Compete tip only after verified clear of a lane that still has HeavyPushGate
	if continueCoach and hasPush and hasGate and verified then
		toastOnce(
			"compete",
			"Upgraded arena verified — Browse Lanes or Invite a friend to make them wipe!",
			Color3.fromRGB(120, 230, 160)
		)
		return {
			Id = "compete",
			Action = "Browse another architect's lane — or Invite a friend",
			Purpose = "Hosting and racing are the core loop — make them wipe",
			Progress = "Dock → Lane · Invite Friend",
			Dest = getOwnStartPad(),
			WaypointLabel = "YOUR ARENA",
		}
	end

	return nil
end

local competeHideAt = 0

local function refreshLayout()
	local w = bannerWidth()
	local h = if TOUCH_ONLY then 88 else 78
	if w < 360 then
		h = 100
	end
	banner.Size = UDim2.fromOffset(w, h)
	purposeLbl.Position = UDim2.fromOffset(12, if h >= 100 then 44 else (if TOUCH_ONLY then 42 else 38))
	progressLbl.Position = UDim2.fromOffset(12, h - 22)
end

local function refreshFtue()
	refreshLayout()
	local obj = resolveObjective()
	if not obj then
		banner.Visible = false
		compass.Visible = false
		destroyWaypoint()
		return
	end

	-- Auto-hide competition tip after a short window
	if obj.Id == "compete" then
		if competeHideAt == 0 then
			competeHideAt = os.clock() + 18
		elseif os.clock() > competeHideAt then
			banner.Visible = false
			compass.Visible = false
			destroyWaypoint()
			return
		end
	else
		competeHideAt = 0
	end

	banner.Visible = true
	actionLbl.Text = obj.Action
	purposeLbl.Text = obj.Purpose
	progressLbl.Text = obj.Progress
	ensureWaypoint(obj.Dest, obj.WaypointLabel)
	compass.Visible = obj.Dest ~= nil
end

-- Attribute / inventory listeners
local watchAttrs = {
	"FtueStep",
	"Equip_AnvilDumbbells",
	"Ability_HeavyPush",
	"CourseVerified",
	"ObbyCount",
	"Upper",
	"Stat_Upper",
	"Mat_Iron",
	"Mat_Titanium",
	"Iron",
	"Titanium",
	"Ore_Iron",
	"Ore_Titanium",
}
for _, attr in ipairs(watchAttrs) do
	LocalPlayer:GetAttributeChangedSignal(attr):Connect(function()
		refreshFtue()
	end)
end

LocalPlayer.CharacterAdded:Connect(function()
	task.defer(refreshFtue)
end)

task.spawn(function()
	while gui.Parent do
		refreshFtue()
		task.wait(1.25)
	end
end)

-- Compass faces destination in screen space
RunService.RenderStepped:Connect(function()
	if not banner.Visible or not currentDest or not currentDest.Parent then
		compass.Visible = false
		return
	end
	local cam = Workspace.CurrentCamera
	local character = LocalPlayer.Character
	local hrp = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not cam or not hrp then
		return
	end
	-- Keep marker above dest
	if waypointPart and waypointPart.Parent then
		waypointPart.CFrame = currentDest.CFrame * CFrame.new(0, currentDest.Size.Y * 0.5 + 4, 0)
	end
	local to = (currentDest.Position - hrp.Position) * Vector3.new(1, 0, 1)
	if to.Magnitude < 6 then
		compass.Text = "●"
		return
	end
	local look = cam.CFrame.LookVector * Vector3.new(1, 0, 1)
	if look.Magnitude < 0.05 then
		return
	end
	look = look.Unit
	local dir = to.Unit
	local cross = look.X * dir.Z - look.Z * dir.X
	local dot = look.X * dir.X + look.Z * dir.Z
	local ang = math.atan2(cross, dot)
	compass.Rotation = math.deg(-ang)
	compass.Text = "▲"
	compass.Visible = true
end)

local function bindViewport(cam: Camera?)
	if cam then
		cam:GetPropertyChangedSignal("ViewportSize"):Connect(refreshFtue)
	end
end
bindViewport(Workspace.CurrentCamera)
Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
	bindViewport(Workspace.CurrentCamera)
	refreshFtue()
end)

refreshFtue()
