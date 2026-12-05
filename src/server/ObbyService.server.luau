--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local DataManager = require(ServerScriptService.Server.DataManager)

local MAX_OBBY_PIECES = 20
local PIECE_SPACING_Z = 12
local PUSH_REACH = 10
local FINISH_PAD_RADIUS = 8.5
local MIN_SECONDS_PER_PIECE = 0.45
local ABILITY_COOLDOWN = 1.5

local PIECE_SPECS: { [string]: { Size: Vector3, Color: Color3, YOffset: number } } = {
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
}

type RunState = {
	Active: boolean,
	ClearedIndex: number,
	StartedAt: number,
}

local obbyFoldersByUserId: { [number]: Folder } = {}
local finishPadsByUserId: { [number]: BasePart } = {}
local slotIndexByUserId: { [number]: number } = {}
local nextLaneIndex = 0
local runStateByUserId: { [number]: RunState } = {}
local lastAbilityByUserId: { [number]: { [string]: number } } = {}

local placeFunc = Remotes.GetFunction("PlaceObbyPiece")
local clearFunc = Remotes.GetFunction("ClearObby")
local abilityEvent = Remotes.GetEvent("AbilityUsed")
local feedbackEvent = Remotes.GetEvent("ObbyFeedback")

local obbyRoot = workspace:FindFirstChild("PlayerObbies") :: Folder?
if not obbyRoot then
	obbyRoot = Instance.new("Folder")
	obbyRoot.Name = "PlayerObbies"
	obbyRoot.Parent = workspace
end

local function getLaneOrigin(laneIndex: number): Vector3
	return Vector3.new(40 + (laneIndex * 24), 1, -20)
end

local function resetFolderGates(folder: Folder?)
	if not folder then
		return
	end
	for _, child in ipairs(folder:GetChildren()) do
		if child:IsA("BasePart") and child:GetAttribute("PieceType") == "HeavyPushGate" then
			child.CanCollide = true
			child.Transparency = 0
		end
	end
end

local function advanceCheckpoint(player: Player, segmentIndex: number, totalSegments: number): boolean
	local state = runStateByUserId[player.UserId]
	if not state or not state.Active then
		return false
	end

	-- Enforce strict sequential order (1 -> 2 -> ... -> N) so side-walking cannot skip pieces
	if segmentIndex == state.ClearedIndex + 1 then
		state.ClearedIndex = segmentIndex
		feedbackEvent:FireClient(player, "CheckpointCleared", segmentIndex, totalSegments)
		return true
	end

	return false
end

local function tryCompleteRun(player: Player)
	local userId = player.UserId
	local state = runStateByUserId[userId]
	if not state or not state.Active then
		return
	end

	local currentProfile = DataManager.GetProfile(player)
	local segmentCount = if currentProfile then #currentProfile.ObbySegments else 0
	if not currentProfile or segmentCount == 0 then
		runStateByUserId[userId] = nil
		return
	end

	-- Require traversing every placed obby segment in sequence
	if state.ClearedIndex < segmentCount then
		return
	end

	-- Require minimum elapsed run time from StartPad contact
	local minDuration = segmentCount * MIN_SECONDS_PER_PIECE
	if (os.clock() - state.StartedAt) < minDuration then
		return
	end

	-- Consume run synchronously and credit trophies immediately
	runStateByUserId[userId] = nil

	local reward = math.max(1, segmentCount)
	currentProfile.Currency.Trophies += reward
	DataManager.SyncAttributes(player)

	feedbackEvent:FireClient(player, "CourseCompleted", reward, currentProfile.Currency.Trophies)
end

local function rebuildPlayerObby(player: Player)
	local userId = player.UserId
	local profile = DataManager.GetProfile(player)
	if not profile then
		return
	end

	runStateByUserId[userId] = nil
	finishPadsByUserId[userId] = nil

	local folder = obbyFoldersByUserId[userId]
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "Obby_" .. tostring(userId)
		folder.Parent = obbyRoot
		obbyFoldersByUserId[userId] = folder
	end

	folder:ClearAllChildren()

	local laneIndex = slotIndexByUserId[userId]
	if laneIndex == nil then
		laneIndex = nextLaneIndex
		nextLaneIndex += 1
		slotIndexByUserId[userId] = laneIndex
	end

	local origin = getLaneOrigin(laneIndex)

	-- Start platform: touching arms a fresh sequential run from checkpoint 0 and closes gates
	local startPad = Instance.new("Part")
	startPad.Name = "StartPad"
	startPad.Size = Vector3.new(12, 1, 12)
	startPad.Position = origin
	startPad.Anchored = true
	startPad.Material = Enum.Material.SmoothPlastic
	startPad.Color = Color3.fromRGB(80, 200, 120)
	startPad.Parent = folder

	startPad.Touched:Connect(function(hit: BasePart)
		local character = hit.Parent
		local toucher = character and Players:GetPlayerFromCharacter(character)
		if not toucher or toucher.UserId ~= userId then
			return
		end

		local currentProfile = DataManager.GetProfile(toucher)
		if not currentProfile or #currentProfile.ObbySegments == 0 then
			return
		end

		local existing = runStateByUserId[userId]
		if not existing or not existing.Active or existing.ClearedIndex > 0 then
			resetFolderGates(folder)
			runStateByUserId[userId] = {
				Active = true,
				ClearedIndex = 0,
				StartedAt = os.clock(),
			}
			feedbackEvent:FireClient(toucher, "RunStarted", #currentProfile.ObbySegments)
		end
	end)

	local count = #profile.ObbySegments
	for i, segment in ipairs(profile.ObbySegments) do
		local pieceType = if type(segment) == "table" then tostring(segment.Type) else tostring(segment)
		local spec = PIECE_SPECS[pieceType] or PIECE_SPECS.StoneBlock

		local part = Instance.new("Part")
		part.Name = ("Piece_%d_%s"):format(i, pieceType)
		part.Size = spec.Size
		part.Position = origin + Vector3.new(0, spec.YOffset, -(i * PIECE_SPACING_Z))
		part.Anchored = true
		part.Material = Enum.Material.Concrete
		part.Color = spec.Color
		part:SetAttribute("PieceType", pieceType)
		part:SetAttribute("SegmentIndex", i)
		part:SetAttribute("OwnerUserId", userId)
		part.Parent = folder

		-- Solid platforms register checkpoint on physical landing; HeavyPushGate clears when pushed open
		if pieceType ~= "HeavyPushGate" then
			part.Touched:Connect(function(hit: BasePart)
				local character = hit.Parent
				local toucher = character and Players:GetPlayerFromCharacter(character)
				if toucher and toucher.UserId == userId then
					advanceCheckpoint(toucher, i, count)
				end
			end)
		end
	end

	-- Finish Trophy platform placed immediately after the last piece
	local finishZ = -((count + 1) * PIECE_SPACING_Z)
	local finishPad = Instance.new("Part")
	finishPad.Name = "FinishTrophyPad"
	finishPad.Size = Vector3.new(12, 1.5, 12)
	finishPad.Position = origin + Vector3.new(0, 1.25, finishZ)
	finishPad.Anchored = true
	finishPad.Material = Enum.Material.Neon
	finishPad.Color = Color3.fromRGB(255, 205, 50)
	finishPad.Parent = folder
	finishPadsByUserId[userId] = finishPad

	finishPad.Touched:Connect(function(hit: BasePart)
		local character = hit.Parent
		local toucher = character and Players:GetPlayerFromCharacter(character)
		if not toucher or toucher.UserId ~= userId then
			return
		end

		tryCompleteRun(toucher)
	end)
end

-- Continuously check players standing on their FinishTrophyPad so early arrival never gets stuck on Touched
RunService.Heartbeat:Connect(function()
	for userId, state in pairs(runStateByUserId) do
		if state.Active then
			local finishPad = finishPadsByUserId[userId]
			local player = if finishPad and finishPad.Parent then Players:GetPlayerByUserId(userId) else nil
			local character = player and player.Character
			local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
			if player and root and finishPad and (root.Position - finishPad.Position).Magnitude <= FINISH_PAD_RADIUS then
				tryCompleteRun(player)
			end
		end
	end
end)

local function bindPlayer(player: Player)
	player.CharacterAdded:Connect(function()
		runStateByUserId[player.UserId] = nil
	end)

	player:GetAttributeChangedSignal("Trophies"):Connect(function()
		if not obbyFoldersByUserId[player.UserId] then
			rebuildPlayerObby(player)
		end
	end)

	task.defer(function()
		if DataManager.GetProfile(player) then
			rebuildPlayerObby(player)
		end
	end)
end

for _, player in ipairs(Players:GetPlayers()) do
	bindPlayer(player)
end
Players.PlayerAdded:Connect(bindPlayer)

Players.PlayerRemoving:Connect(function(player)
	local userId = player.UserId
	if obbyFoldersByUserId[userId] then
		obbyFoldersByUserId[userId]:Destroy()
		obbyFoldersByUserId[userId] = nil
	end
	finishPadsByUserId[userId] = nil
	slotIndexByUserId[userId] = nil
	runStateByUserId[userId] = nil
	lastAbilityByUserId[userId] = nil
end)

placeFunc.OnServerInvoke = function(player: Player, pieceType: any): (boolean, string)
	if type(pieceType) ~= "string" then
		return false, "Invalid piece type."
	end

	local pieceDef = GameConfig.ObbyPieces[pieceType]
	if not pieceDef then
		return false, "Unknown obby piece."
	end

	local profile = DataManager.GetProfile(player)
	if not profile then
		return false, "Profile still loading."
	end

	if #profile.ObbySegments >= MAX_OBBY_PIECES then
		return false, ("Max obby length (%d pieces) reached."):format(MAX_OBBY_PIECES)
	end

	if pieceDef.RequiredAbility and not profile.UnlockedAbilities[pieceDef.RequiredAbility] then
		return false, ("Requires %s ability first!"):format(pieceDef.RequiredAbility)
	end

	for oreName, requiredQty in pairs(pieceDef.Cost) do
		local currentQty = profile.Ores[oreName] or 0
		if currentQty < requiredQty then
			return false, ("Need %d %s (have %d)."):format(requiredQty, oreName, currentQty)
		end
	end

	for oreName, requiredQty in pairs(pieceDef.Cost) do
		profile.Ores[oreName] = (profile.Ores[oreName] or 0) - requiredQty
	end

	table.insert(profile.ObbySegments, { Type = pieceType })
	DataManager.SyncAttributes(player)
	rebuildPlayerObby(player)

	return true, ("Placed %s (%d/%d)!"):format(pieceType, #profile.ObbySegments, MAX_OBBY_PIECES)
end

clearFunc.OnServerInvoke = function(player: Player): (boolean, string)
	local profile = DataManager.GetProfile(player)
	if not profile then
		return false, "Profile still loading."
	end

	if #profile.ObbySegments == 0 then
		return false, "Obby is already empty."
	end

	table.clear(profile.ObbySegments)
	DataManager.SyncAttributes(player)
	rebuildPlayerObby(player)

	return true, "Cleared obby course."
end

abilityEvent.OnServerEvent:Connect(function(player: Player, abilityName: any)
	if type(abilityName) ~= "string" then
		return
	end

	local profile = DataManager.GetProfile(player)
	if not profile or not profile.UnlockedAbilities[abilityName] then
		return
	end

	local now = os.clock()
	local userCooldowns = lastAbilityByUserId[player.UserId]
	if not userCooldowns then
		userCooldowns = {}
		lastAbilityByUserId[player.UserId] = userCooldowns
	end

	if (now - (userCooldowns[abilityName] or 0)) < ABILITY_COOLDOWN then
		return
	end

	if abilityName == "HeavyPush" then
		local state = runStateByUserId[player.UserId]
		if not state or not state.Active then
			return
		end

		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not root then
			return
		end

		local folder = obbyFoldersByUserId[player.UserId]
		if not folder then
			return
		end

		local expectedIndex = state.ClearedIndex + 1
		local totalSegments = #profile.ObbySegments
		for _, child in ipairs(folder:GetChildren()) do
			if child:IsA("BasePart")
				and child:GetAttribute("PieceType") == "HeavyPushGate"
				and child:GetAttribute("SegmentIndex") == expectedIndex
				and child.CanCollide
				and (child.Position - root.Position).Magnitude <= PUSH_REACH
			then
				if advanceCheckpoint(player, expectedIndex, totalSegments) then
					userCooldowns[abilityName] = now
					child.CanCollide = false
					child.Transparency = 0.75
				end
				break
			end
		end
	else
		userCooldowns[abilityName] = now
	end
end)
