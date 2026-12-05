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

local function formatPieceCost(pieceType: string): string
	local def = GameConfig.ObbyPieces[pieceType]
	if not def or not def.Cost then
		return "?"
	end

	local parts = {}
	for _, oreName in ipairs(ORE_ORDER) do
		local qty = def.Cost[oreName]
		if qty and qty > 0 then
			table.insert(parts, ("%d %s"):format(qty, ORE_SHORT[oreName] or oreName))
		end
	end

	-- Fallback for any future ore keys not in ORE_ORDER
	for oreName, qty in pairs(def.Cost) do
		if qty > 0 and not ORE_SHORT[oreName] then
			table.insert(parts, ("%d %s"):format(qty, oreName))
		end
	end

	return if #parts > 0 then table.concat(parts, "+") else "Free"
end

-- Build Phase 4 Obby & Abilities HUD + Toast Banner
local playerGui = player:WaitForChild("PlayerGui")
local screenGui = Instance.new("ScreenGui")
screenGui.Name = "ObbyPolishHud"
screenGui.ResetOnSpawn = false
screenGui.Parent = playerGui

local card = Instance.new("Frame")
card.Name = "ObbyCard"
card.Size = UDim2.fromOffset(390, 126)
card.Position = UDim2.new(0, 14, 1, -140)
card.BackgroundColor3 = Color3.fromRGB(20, 24, 32)
card.BackgroundTransparency = 0.16
card.BorderSizePixel = 0
card.Parent = screenGui

local corner = Instance.new("UICorner")
corner.CornerRadius = UDim.new(0, 8)
corner.Parent = card

local stroke = Instance.new("UIStroke")
stroke.Color = Color3.fromRGB(72, 85, 110)
stroke.Thickness = 1
stroke.Parent = card

local headerLabel = Instance.new("TextLabel")
headerLabel.Size = UDim2.new(1, -20, 0, 26)
headerLabel.Position = UDim2.fromOffset(10, 6)
headerLabel.BackgroundTransparency = 1
headerLabel.Font = Enum.Font.GothamBold
headerLabel.TextSize = 14
headerLabel.TextColor3 = Color3.fromRGB(255, 215, 75)
headerLabel.TextXAlignment = Enum.TextXAlignment.Left
headerLabel.Parent = card

local abilitiesLabel = Instance.new("TextLabel")
abilitiesLabel.Size = UDim2.new(1, -20, 0, 22)
abilitiesLabel.Position = UDim2.fromOffset(10, 34)
abilitiesLabel.BackgroundTransparency = 1
abilitiesLabel.Font = Enum.Font.GothamMedium
abilitiesLabel.TextSize = 12
abilitiesLabel.TextColor3 = Color3.fromRGB(130, 220, 255)
abilitiesLabel.TextXAlignment = Enum.TextXAlignment.Left
abilitiesLabel.Parent = card

local buildKeysLabel = Instance.new("TextLabel")
buildKeysLabel.Size = UDim2.new(1, -20, 0, 36)
buildKeysLabel.Position = UDim2.fromOffset(10, 58)
buildKeysLabel.BackgroundTransparency = 1
buildKeysLabel.Font = Enum.Font.Code
buildKeysLabel.TextSize = 11
buildKeysLabel.TextWrapped = true
buildKeysLabel.TextColor3 = Color3.fromRGB(215, 222, 235)
buildKeysLabel.TextXAlignment = Enum.TextXAlignment.Left
buildKeysLabel.TextYAlignment = Enum.TextYAlignment.Top
buildKeysLabel.Text = ("BUILD: [Z] Stone (%s)  [X] Gate (%s)\n       [C] Ledge (%s)  [V] DashGap (%s)  [Bksp] Clear"):format(
	formatPieceCost("StoneBlock"),
	formatPieceCost("HeavyPushGate"),
	formatPieceCost("HighLedge"),
	formatPieceCost("DashGap")
)
buildKeysLabel.Parent = card

local hintLabel = Instance.new("TextLabel")
hintLabel.Size = UDim2.new(1, -20, 0, 20)
hintLabel.Position = UDim2.fromOffset(10, 98)
hintLabel.BackgroundTransparency = 1
hintLabel.Font = Enum.Font.Gotham
hintLabel.TextSize = 11
hintLabel.TextColor3 = Color3.fromRGB(165, 235, 175)
hintLabel.TextXAlignment = Enum.TextXAlignment.Left
hintLabel.Text = "Step on Green StartPad -> Clear pieces -> Touch Gold Finish!"
hintLabel.Parent = card

-- Top-center Toast Banner
local toastFrame = Instance.new("Frame")
toastFrame.Name = "ToastBanner"
toastFrame.Size = UDim2.fromOffset(440, 38)
toastFrame.Position = UDim2.new(0.5, -220, 0, 14)
toastFrame.BackgroundColor3 = Color3.fromRGB(18, 22, 30)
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
toastLabel.TextSize = 14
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
	toastFrame.BackgroundTransparency = 0.15
	toastLabel.TextTransparency = 0

	task.delay(2.6, function()
		if toastToken ~= currentToken then
			return
		end
		local fadeBg = TweenService:Create(toastFrame, TweenInfo.new(0.35), { BackgroundTransparency = 1 })
		local fadeTxt = TweenService:Create(toastLabel, TweenInfo.new(0.35), { TextTransparency = 1 })
		fadeBg:Play()
		fadeTxt:Play()
		fadeTxt.Completed:Connect(function()
			if toastToken == currentToken then
				toastFrame.Visible = false
			end
		end)
	end)
end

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

local function refreshObbyHud()
	local trophies = tonumber(player:GetAttribute("Trophies")) or 0
	local segments = tonumber(player:GetAttribute("ObbyCount")) or 0
	headerLabel.Text = ("TROPHIES: %d   |   YOUR OBBY: %d / 20 Pieces"):format(trophies, segments)

	local hasPush = player:GetAttribute("Ability_HeavyPush") == true
	local hasJump = player:GetAttribute("Ability_HighJump") == true
	local hasDash = player:GetAttribute("Ability_AirDash") == true

	abilitiesLabel.Text = ("ABILITIES: [E] Push: %s   [F] Jump: %s   [Q] Dash: %s"):format(
		if hasPush then "READY" else "LOCKED",
		if hasJump then "READY" else "LOCKED",
		if hasDash then "READY" else "LOCKED"
	)
end

player:GetAttributeChangedSignal("Trophies"):Connect(refreshObbyHud)
player:GetAttributeChangedSignal("ObbyCount"):Connect(refreshObbyHud)
player:GetAttributeChangedSignal("Ability_HeavyPush"):Connect(refreshObbyHud)
player:GetAttributeChangedSignal("Ability_HighJump"):Connect(refreshObbyHud)
player:GetAttributeChangedSignal("Ability_AirDash"):Connect(refreshObbyHud)
refreshObbyHud()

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

feedbackEvent.OnClientEvent:Connect(function(kind: string, arg1: any, arg2: any, arg3: any)
	if kind == "GateOpened" then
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
	elseif kind == "RunStarted" then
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
	end
end)
