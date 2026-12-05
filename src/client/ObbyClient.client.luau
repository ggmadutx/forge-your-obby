--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

local player = Players.LocalPlayer
local placeFunc = Remotes.GetFunction("PlaceObbyPiece")
local clearFunc = Remotes.GetFunction("ClearObby")
local abilityEvent = Remotes.GetEvent("AbilityUsed")
local feedbackEvent = Remotes.GetEvent("ObbyFeedback")

local lastAbilityUse: { [string]: number } = {}
local airDashUsedInJump = false

local ORE_SHORT: { [string]: string } = {
	Iron = "Fe",
	Titanium = "Ti",
	Obsidian = "Obs",
}

local ORE_ORDER = { "Iron", "Titanium", "Obsidian" }

local function formatCost(costTable: { [string]: number }?): string
	if not costTable then
		return "?"
	end

	local parts = {}
	for _, oreName in ipairs(ORE_ORDER) do
		local qty = costTable[oreName]
		if qty and qty > 0 then
			table.insert(parts, ("%d %s"):format(qty, ORE_SHORT[oreName] or oreName))
		end
	end

	for oreName, qty in pairs(costTable) do
		if qty > 0 and not ORE_SHORT[oreName] then
			table.insert(parts, ("%d %s"):format(qty, oreName))
		end
	end

	return if #parts > 0 then table.concat(parts, "+") else "Free"
end

local function formatPieceCost(pieceType: string): string
	local def = GameConfig.ObbyPieces[pieceType]
	return formatCost(if def then def.Cost else nil)
end

local function formatEquipCost(equipName: string): string
	local def = GameConfig.GymEquipment[equipName]
	return formatCost(if def then def.Cost else nil)
end

-- Build Unified Forge Your Obby HUD
local playerGui = player:WaitForChild("PlayerGui")
for _, guiName in ipairs({ "ObbyPolishHud", "ForgeUnifiedHud" }) do
	local existingHud = playerGui:FindFirstChild(guiName)
	if existingHud then
		existingHud:Destroy()
	end
end

local toastBus = playerGui:FindFirstChild("ForgeToastBus") :: BindableEvent?
if not toastBus then
	toastBus = Instance.new("BindableEvent")
	toastBus.Name = "ForgeToastBus"
	toastBus.Parent = playerGui
end

local screenGui = Instance.new("ScreenGui")
screenGui.Name = "ForgeUnifiedHud"
screenGui.ResetOnSpawn = false
screenGui.Parent = playerGui

local function styleCard(frame: Frame, strokeColor: Color3, radius: number?)
	frame.BackgroundColor3 = Color3.fromRGB(16, 20, 28)
	frame.BackgroundTransparency = 0.14
	frame.BorderSizePixel = 0

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius or 10)
	corner.Parent = frame

	local stroke = Instance.new("UIStroke")
	stroke.Color = strokeColor
	stroke.Thickness = 1.25
	stroke.Parent = frame
end

-- 1. Top-Center Resource & Stat Pill Bar
local topBar = Instance.new("Frame")
topBar.Name = "TopResourceBar"
topBar.Size = UDim2.fromOffset(760, 38)
topBar.Position = UDim2.new(0.5, -380, 0, 10)
styleCard(topBar, Color3.fromRGB(68, 82, 108), 10)
topBar.Parent = screenGui

local topLayout = Instance.new("UIListLayout")
topLayout.FillDirection = Enum.FillDirection.Horizontal
topLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
topLayout.VerticalAlignment = Enum.VerticalAlignment.Center
topLayout.Padding = UDim.new(0, 14)
topLayout.Parent = topBar

local function makeTopStat(name: string, width: number, color: Color3): TextLabel
	local lbl = Instance.new("TextLabel")
	lbl.Name = name
	lbl.Size = UDim2.fromOffset(width, 28)
	lbl.BackgroundTransparency = 1
	lbl.Font = Enum.Font.GothamBold
	lbl.TextSize = 13
	lbl.TextColor3 = color
	lbl.Parent = topBar
	return lbl
end

local oresPill = makeTopStat("OresPill", 215, Color3.fromRGB(175, 225, 255))
local statsPill = makeTopStat("StatsPill", 255, Color3.fromRGB(255, 165, 95))
local coursePill = makeTopStat("CoursePill", 125, Color3.fromRGB(130, 235, 165))
local trophiesPill = makeTopStat("TrophiesPill", 115, Color3.fromRGB(255, 215, 70))

-- 2. Top-Center Toast Banner (positioned cleanly below TopResourceBar)
local toastFrame = Instance.new("Frame")
toastFrame.Name = "ToastBanner"
toastFrame.Size = UDim2.fromOffset(480, 36)
toastFrame.Position = UDim2.new(0.5, -240, 0, 56)
toastFrame.BackgroundColor3 = Color3.fromRGB(16, 20, 28)
toastFrame.BackgroundTransparency = 1
toastFrame.BorderSizePixel = 0
toastFrame.Visible = false
toastFrame.Parent = screenGui

local toastCorner = Instance.new("UICorner")
toastCorner.CornerRadius = UDim.new(0, 8)
toastCorner.Parent = toastFrame

local toastLabel = Instance.new("TextLabel")
toastLabel.Size = UDim2.fromScale(1, 1)
toastLabel.BackgroundTransparency = 1
toastLabel.Font = Enum.Font.GothamBold
toastLabel.TextSize = 13
toastLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
toastLabel.TextTransparency = 1
toastLabel.Parent = toastFrame

local toastToken = 0
local function showToast(message: string, accentColor: Color3?)
	toastToken += 1
	local currentToken = toastToken
	toastLabel.Text = message
	toastLabel.TextColor3 = accentColor or Color3.fromRGB(255, 255, 255)
	toastFrame.Visible = true
	toastFrame.BackgroundTransparency = 0.14
	toastLabel.TextTransparency = 0

	task.delay(2.5, function()
		if toastToken ~= currentToken then
			return
		end
		local fadeBg = TweenService:Create(toastFrame, TweenInfo.new(0.3), { BackgroundTransparency = 1 })
		local fadeTxt = TweenService:Create(toastLabel, TweenInfo.new(0.3), { TextTransparency = 1 })
		fadeBg:Play()
		fadeTxt:Play()
		fadeTxt.Completed:Connect(function()
			if toastToken == currentToken then
				toastFrame.Visible = false
			end
		end)
	end)
end

toastBus.Event:Connect(function(msg: any, col: any)
	showToast(tostring(msg), if typeof(col) == "Color3" then col else nil)
end)

-- 3. Bottom-Center Dual Action Dock (Forge & Gym on Left | Abilities & Builder on Right)
local dock = Instance.new("Frame")
dock.Name = "BottomActionDock"
dock.Size = UDim2.fromOffset(820, 96)
dock.Position = UDim2.new(0.5, -410, 1, -108)
dock.BackgroundTransparency = 1
dock.Parent = screenGui

local gymCard = Instance.new("Frame")
gymCard.Name = "GymCard"
gymCard.Size = UDim2.fromOffset(370, 96)
gymCard.Position = UDim2.fromOffset(0, 0)
styleCard(gymCard, Color3.fromRGB(235, 120, 60), 10)
gymCard.Parent = dock

local gymTitle = Instance.new("TextLabel")
gymTitle.Size = UDim2.new(1, -16, 0, 22)
gymTitle.Position = UDim2.fromOffset(10, 5)
gymTitle.BackgroundTransparency = 1
gymTitle.Font = Enum.Font.GothamBlack
gymTitle.TextSize = 12
gymTitle.TextColor3 = Color3.fromRGB(255, 145, 75)
gymTitle.TextXAlignment = Enum.TextXAlignment.Left
gymTitle.Text = "FORGE & GYM  (Press Keys Anywhere to Craft & Train)"
gymTitle.Parent = gymCard

local gymBody = Instance.new("TextLabel")
gymBody.Size = UDim2.new(1, -16, 0, 62)
gymBody.Position = UDim2.fromOffset(10, 28)
gymBody.BackgroundTransparency = 1
gymBody.Font = Enum.Font.Code
gymBody.TextSize = 11
gymBody.TextWrapped = true
gymBody.TextColor3 = Color3.fromRGB(220, 228, 240)
gymBody.TextXAlignment = Enum.TextXAlignment.Left
gymBody.TextYAlignment = Enum.TextYAlignment.Top
gymBody.Parent = gymCard

local obbyCard = Instance.new("Frame")
obbyCard.Name = "ObbyCard"
obbyCard.Size = UDim2.fromOffset(438, 96)
obbyCard.Position = UDim2.fromOffset(382, 0)
styleCard(obbyCard, Color3.fromRGB(85, 175, 245), 10)
obbyCard.Parent = dock

local abilitiesLabel = Instance.new("TextLabel")
abilitiesLabel.Size = UDim2.new(1, -16, 0, 22)
abilitiesLabel.Position = UDim2.fromOffset(10, 5)
abilitiesLabel.BackgroundTransparency = 1
abilitiesLabel.Font = Enum.Font.GothamBlack
abilitiesLabel.TextSize = 12
abilitiesLabel.TextColor3 = Color3.fromRGB(115, 215, 255)
abilitiesLabel.TextXAlignment = Enum.TextXAlignment.Left
abilitiesLabel.Parent = obbyCard

local buildKeysLabel = Instance.new("TextLabel")
buildKeysLabel.Size = UDim2.new(1, -16, 0, 42)
buildKeysLabel.Position = UDim2.fromOffset(10, 28)
buildKeysLabel.BackgroundTransparency = 1
buildKeysLabel.Font = Enum.Font.Code
buildKeysLabel.TextSize = 11
buildKeysLabel.TextWrapped = true
buildKeysLabel.TextColor3 = Color3.fromRGB(220, 228, 240)
buildKeysLabel.TextXAlignment = Enum.TextXAlignment.Left
buildKeysLabel.TextYAlignment = Enum.TextYAlignment.Top
buildKeysLabel.Text = ("BUILD: [Z] Stone (%s)   [X] Gate (%s)\n       [C] Ledge (%s)   [V] DashGap (%s)   [Bksp] Clear"):format(
	formatPieceCost("StoneBlock"),
	formatPieceCost("HeavyPushGate"),
	formatPieceCost("HighLedge"),
	formatPieceCost("DashGap")
)
buildKeysLabel.Parent = obbyCard

local hintLabel = Instance.new("TextLabel")
hintLabel.Size = UDim2.new(1, -16, 0, 18)
hintLabel.Position = UDim2.fromOffset(10, 72)
hintLabel.BackgroundTransparency = 1
hintLabel.Font = Enum.Font.GothamMedium
hintLabel.TextSize = 11
hintLabel.TextColor3 = Color3.fromRGB(145, 235, 170)
hintLabel.TextXAlignment = Enum.TextXAlignment.Left
hintLabel.Text = "Step on Green StartPad -> Clear pieces in order -> Gold Finish!"
hintLabel.Parent = obbyCard

local function emitBurst(color: Color3, count: number)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return
	end

	local emitter = Instance.new("ParticleEmitter")
	emitter.Color = ColorSequence.new(color)
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.55),
		NumberSequenceKeypoint.new(1, 0),
	})
	emitter.Lifetime = NumberRange.new(0.35, 0.65)
	emitter.Speed = NumberRange.new(8, 16)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Rate = 0
	emitter.Parent = root
	emitter:Emit(count)

	task.delay(0.8, function()
		if emitter.Parent then
			emitter:Destroy()
		end
	end)
end

local function playTone(pitch: number, volume: number)
	local sound = Instance.new("Sound")
	sound.SoundId = "rbxasset://sounds/electronicpingshort.wav"
	sound.PlaybackSpeed = pitch
	sound.Volume = volume
	sound.Parent = SoundService
	sound:Play()
	sound.Ended:Connect(function()
		sound:Destroy()
	end)
end

local function refreshUnifiedHud()
	local iron = tonumber(player:GetAttribute("Ore_Iron")) or 0
	local ti = tonumber(player:GetAttribute("Ore_Titanium")) or 0
	local obs = tonumber(player:GetAttribute("Ore_Obsidian")) or 0
	oresPill.Text = ("ORES  Fe: %d  |  Ti: %d  |  Obs: %d"):format(iron, ti, obs)

	local upper = tonumber(player:GetAttribute("Upper")) or 5
	local lower = tonumber(player:GetAttribute("Lower")) or 5
	local cardio = tonumber(player:GetAttribute("Cardio")) or 5
	statsPill.Text = ("MUSCLE  Up: %d  |  Low: %d  |  Cardio: %d"):format(upper, lower, cardio)

	local segments = tonumber(player:GetAttribute("ObbyCount")) or 0
	coursePill.Text = ("OBBY: %d / 20"):format(segments)

	local trophies = tonumber(player:GetAttribute("Trophies")) or 0
	trophiesPill.Text = ("TROPHIES: %d"):format(trophies)

	local hasDb = player:GetAttribute("Equip_AnvilDumbbells") == true
	local hasSq = player:GetAttribute("Equip_PistonSquatRack") == true
	local hasTm = player:GetAttribute("Equip_TurbineTreadmill") == true

	local row1 = if hasDb then "[2] Train Upper (Dumbbells)" else ("[1] Craft Dumbbells (%s)"):format(formatEquipCost("AnvilDumbbells"))
	local row2 = if hasSq then "[4] Train Lower (SquatRack)" else ("[3] Craft SquatRack (%s)"):format(formatEquipCost("PistonSquatRack"))
	local row3 = if hasTm then "[6] Train Cardio (Treadmill)" else ("[5] Craft Treadmill (%s)"):format(formatEquipCost("TurbineTreadmill"))
	gymBody.Text = ("%s\n%s\n%s"):format(row1, row2, row3)

	local hasPush = player:GetAttribute("Ability_HeavyPush") == true
	local hasJump = player:GetAttribute("Ability_HighJump") == true
	local hasDash = player:GetAttribute("Ability_AirDash") == true

	abilitiesLabel.Text = ("ABILITIES: [E] Push: %s  |  [F] Jump: %s  |  [Q] Dash: %s"):format(
		if hasPush then "READY" else "LOCKED",
		if hasJump then "READY" else "LOCKED",
		if hasDash then "READY" else "LOCKED"
	)
end

local watchedAttrs = {
	"Ore_Iron",
	"Ore_Titanium",
	"Ore_Obsidian",
	"Upper",
	"Lower",
	"Cardio",
	"Trophies",
	"ObbyCount",
	"Equip_AnvilDumbbells",
	"Equip_PistonSquatRack",
	"Equip_TurbineTreadmill",
	"Ability_HeavyPush",
	"Ability_HighJump",
	"Ability_AirDash",
}

for _, attr in ipairs(watchedAttrs) do
	player:GetAttributeChangedSignal(attr):Connect(refreshUnifiedHud)
end
refreshUnifiedHud()

local function setLocalGateState(ownerUserId: number, targetSegmentIndex: number?, isOpen: boolean)
	local obbyRoot = workspace:FindFirstChild("PlayerObbies")
	local folder = obbyRoot and obbyRoot:FindFirstChild("Obby_" .. tostring(ownerUserId))
	if not folder then
		return
	end

	for _, child in ipairs(folder:GetChildren()) do
		if child:IsA("BasePart") and child:GetAttribute("PieceType") == "HeavyPushGate" then
			local segIdx = child:GetAttribute("SegmentIndex")
			if targetSegmentIndex == nil or segIdx == targetSegmentIndex then
				child.CanCollide = not isOpen
				child.Transparency = if isOpen then 0.75 else 0
			end
		end
	end
end

local function canUseAbility(abilityName: string, cooldown: number): boolean
	if player:GetAttribute("Ability_" .. abilityName) ~= true then
		return false
	end
	local now = os.clock()
	if (now - (lastAbilityUse[abilityName] or 0)) < cooldown then
		return false
	end
	lastAbilityUse[abilityName] = now
	return true
end

local function isGrounded(humanoid: Humanoid): boolean
	local state = humanoid:GetState()
	if state == Enum.HumanoidStateType.Freefall or state == Enum.HumanoidStateType.Jumping then
		return false
	end
	return humanoid.FloorMaterial ~= Enum.Material.Air
end

local function isAirborne(humanoid: Humanoid): boolean
	local state = humanoid:GetState()
	return (state == Enum.HumanoidStateType.Freefall or state == Enum.HumanoidStateType.Jumping)
		and humanoid.FloorMaterial == Enum.Material.Air
end

local function bindCharacter(character: Model)
	airDashUsedInJump = false
	local humanoid = character:WaitForChild("Humanoid") :: Humanoid
	humanoid.StateChanged:Connect(function(_, newState)
		if newState == Enum.HumanoidStateType.Landed or newState == Enum.HumanoidStateType.Running then
			airDashUsedInJump = false
		end
	end)
end

if player.Character then
	bindCharacter(player.Character)
end
player.CharacterAdded:Connect(bindCharacter)

local function triggerHighJump()
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not humanoid or not root or not isGrounded(humanoid) then
		return
	end

	if canUseAbility("HighJump", 1.5) then
		humanoid:ChangeState(Enum.HumanoidStateType.Jumping)
		local vel = root.AssemblyLinearVelocity
		root.AssemblyLinearVelocity = Vector3.new(vel.X, 78, vel.Z)
		abilityEvent:FireServer("HighJump")
		emitBurst(Color3.fromRGB(80, 230, 140), 16)
		playTone(1.25, 0.45)
	end
end

local function triggerAirDash()
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not humanoid or not root or airDashUsedInJump or not isAirborne(humanoid) then
		return
	end

	if canUseAbility("AirDash", 1.5) then
		airDashUsedInJump = true
		local look = root.CFrame.LookVector
		local flatDir = Vector3.new(look.X, 0, look.Z)
		flatDir = if flatDir.Magnitude > 0.01 then flatDir.Unit else Vector3.new(0, 0, -1)
		root.AssemblyLinearVelocity = flatDir * 85 + Vector3.new(0, 18, 0)
		abilityEvent:FireServer("AirDash")
		emitBurst(Color3.fromRGB(75, 190, 255), 18)
		playTone(1.45, 0.45)
	end
end

local function triggerHeavyPush()
	if player:GetAttribute("Ability_HeavyPush") ~= true then
		return
	end
	if (os.clock() - (lastAbilityUse["HeavyPush"] or 0)) < 1.5 then
		return
	end
	abilityEvent:FireServer("HeavyPush")
end

local function tryPlace(pieceType: string)
	local ok, msg = placeFunc:InvokeServer(pieceType)
	if ok then
		showToast(msg, Color3.fromRGB(130, 240, 165))
		playTone(1.15, 0.35)
	else
		showToast(msg, Color3.fromRGB(255, 120, 120))
		playTone(0.75, 0.3)
	end
end

UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
	if gameProcessed then
		return
	end

	if input.KeyCode == Enum.KeyCode.Z then
		tryPlace("StoneBlock")
	elseif input.KeyCode == Enum.KeyCode.X then
		tryPlace("HeavyPushGate")
	elseif input.KeyCode == Enum.KeyCode.C then
		tryPlace("HighLedge")
	elseif input.KeyCode == Enum.KeyCode.V then
		tryPlace("DashGap")
	elseif input.KeyCode == Enum.KeyCode.Backspace then
		local ok, msg = clearFunc:InvokeServer()
		showToast(msg, if ok then Color3.fromRGB(255, 210, 120) else Color3.fromRGB(255, 120, 120))
	elseif input.KeyCode == Enum.KeyCode.E then
		triggerHeavyPush()
	elseif input.KeyCode == Enum.KeyCode.F then
		triggerHighJump()
	elseif input.KeyCode == Enum.KeyCode.Q then
		triggerAirDash()
	end
end)

feedbackEvent.OnClientEvent:Connect(function(kind: string, arg1: any, arg2: any, arg3: any)
	if kind == "RunStarted" then
		local count = tonumber(arg1) or 0
		local ownerName = tostring(arg2 or "Your")
		showToast(("Run Started on %s's Obby (%d pieces)!"):format(ownerName, count), Color3.fromRGB(110, 235, 145))
		playTone(1.1, 0.35)
	elseif kind == "CheckpointCleared" then
		local idx = tonumber(arg1) or 0
		local total = tonumber(arg2) or 0
		showToast(("Checkpoint %d / %d Cleared!"):format(idx, total), Color3.fromRGB(135, 215, 255))
		emitBurst(Color3.fromRGB(135, 215, 255), 10)
		playTone(1.3, 0.3)
	elseif kind == "CourseCompleted" then
		local reward = tonumber(arg1) or 1
		local totalTrophies = tonumber(arg2) or 0
		local visitedOwner = arg3
		local suffix = if type(visitedOwner) == "string" then (" (%s's Course)"):format(visitedOwner) else ""
		showToast(("COURSE COMPLETE%s! +%d Trophies (Total: %d)"):format(suffix, reward, totalTrophies), Color3.fromRGB(255, 220, 75))
		emitBurst(Color3.fromRGB(255, 215, 65), 32)
		playTone(1.6, 0.55)
	elseif kind == "CreatorRoyalty" then
		local bonus = tonumber(arg1) or 1
		local visitorName = tostring(arg2 or "A player")
		showToast(("+%d Creator Trophy! %s beat your obby!"):format(bonus, visitorName), Color3.fromRGB(255, 200, 95))
		playTone(1.5, 0.45)
	elseif kind == "GateOpened" then
		local ownerUserId = tonumber(arg1)
		local segIdx = tonumber(arg2)
		if ownerUserId and segIdx then
			lastAbilityUse["HeavyPush"] = os.clock()
			setLocalGateState(ownerUserId, segIdx, true)
			emitBurst(Color3.fromRGB(255, 145, 70), 14)
			playTone(0.95, 0.45)
		end
	elseif kind == "ResetGates" then
		local ownerUserId = tonumber(arg1)
		if ownerUserId then
			setLocalGateState(ownerUserId, nil, false)
		end
	end
end)
