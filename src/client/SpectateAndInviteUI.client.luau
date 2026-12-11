--!strict
-- Provides Friend Invite button via SocialService and 1-click Clutch Spectate bar.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SocialService = game:GetService("SocialService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Remotes = require(ReplicatedStorage.Shared.Remotes)

local LocalPlayer = Players.LocalPlayer
local PlayerGui = LocalPlayer:WaitForChild("PlayerGui")
local clutchEvent = Remotes.GetEvent("ClutchAlertEvent")
local friendQuestFunc = Remotes.GetFunction("ClaimFriendDailyQuest")
local IS_TOUCH = UserInputService.TouchEnabled
local TOUCH_MIN_PX = 44

local gui = Instance.new("ScreenGui")
gui.Name = "SocialAndSpectateGui"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.Parent = PlayerGui

-- Friend Invite Button (+15% Co-Op Trophy boost when friends share the server)
local inviteBtn = Instance.new("TextButton")
inviteBtn.Name = "InviteFriendBtn"
inviteBtn.Size = UDim2.fromOffset(210, if IS_TOUCH then TOUCH_MIN_PX else 36)
inviteBtn.Position = UDim2.new(1, -226, 0, 16)
inviteBtn.BackgroundColor3 = Color3.fromRGB(54, 178, 255)
inviteBtn.Font = Enum.Font.GothamBold
inviteBtn.TextSize = 13
inviteBtn.TextColor3 = Color3.fromRGB(16, 20, 30)
inviteBtn.Text = "INVITE FRIEND (+15%)"
inviteBtn.Parent = gui

local inviteCorner = Instance.new("UICorner")
inviteCorner.CornerRadius = UDim.new(0, 8)
inviteCorner.Parent = inviteBtn

local questBtn = Instance.new("TextButton")
questBtn.Name = "FriendQuestBtn"
questBtn.Size = UDim2.fromOffset(210, if IS_TOUCH then TOUCH_MIN_PX else 32)
questBtn.Position = UDim2.new(1, -226, 0, if IS_TOUCH then 64 else 56)
questBtn.BackgroundColor3 = Color3.fromRGB(255, 196, 64)
questBtn.Font = Enum.Font.GothamBold
questBtn.TextSize = 12
questBtn.TextColor3 = Color3.fromRGB(20, 24, 32)
questBtn.Text = "CLAIM FRIEND QUEST"
questBtn.Visible = false
questBtn.Parent = gui
local questCorner = Instance.new("UICorner")
questCorner.CornerRadius = UDim.new(0, 8)
questCorner.Parent = questBtn

local autoCam = false -- opt-in only — never hijack FTUE / new-player camera
local autoCamBtn = Instance.new("TextButton")
autoCamBtn.Name = "AutoCamToggle"
autoCamBtn.Size = UDim2.fromOffset(210, 28)
autoCamBtn.Position = UDim2.new(1, -226, 0, if IS_TOUCH then 112 else 92)
autoCamBtn.BackgroundColor3 = Color3.fromRGB(70, 48, 48)
autoCamBtn.Font = Enum.Font.GothamBold
autoCamBtn.TextSize = 11
autoCamBtn.TextColor3 = Color3.fromRGB(200, 220, 240)
autoCamBtn.Text = "AUTO SPECTATE: OFF"
autoCamBtn.Parent = gui
gui.DisplayOrder = 22
local autoCorner = Instance.new("UICorner")
autoCorner.CornerRadius = UDim.new(0, 8)
autoCorner.Parent = autoCamBtn

local function ftueDone(): boolean
	return math.max(0, math.floor(tonumber(LocalPlayer:GetAttribute("FtueStep")) or 0)) >= 5
end

local function refreshInviteLabel()
	local showSocial = ftueDone()
	inviteBtn.Visible = showSocial
	autoCamBtn.Visible = showSocial
	local coop = LocalPlayer:GetAttribute("FriendCoOpActive") == true
	inviteBtn.Text = if coop then "FRIEND CO-OP ON (+15%)" else "INVITE FRIEND (+15%)"
	inviteBtn.BackgroundColor3 = if coop then Color3.fromRGB(82, 235, 168) else Color3.fromRGB(54, 178, 255)
	local questAvail = LocalPlayer:GetAttribute("FriendQuestAvailable") == true
	questBtn.Visible = showSocial and coop and questAvail
end

LocalPlayer:GetAttributeChangedSignal("FriendCoOpActive"):Connect(refreshInviteLabel)
LocalPlayer:GetAttributeChangedSignal("FriendQuestAvailable"):Connect(refreshInviteLabel)
LocalPlayer:GetAttributeChangedSignal("FtueStep"):Connect(refreshInviteLabel)
refreshInviteLabel()

inviteBtn.MouseButton1Click:Connect(function()
	local ok, canInvite = pcall(function()
		return SocialService:CanSendGameInviteAsync(LocalPlayer)
	end)
	if ok and canInvite then
		pcall(function()
			SocialService:PromptGameInvite(LocalPlayer)
		end)
	end
end)

questBtn.MouseButton1Click:Connect(function()
	local ok, msg = friendQuestFunc:InvokeServer()
	local toastBus = PlayerGui:FindFirstChild("ForgeToastBus") :: BindableEvent?
	if toastBus then
		toastBus:Fire(tostring(msg), if ok then Color3.fromRGB(125, 240, 165) else Color3.fromRGB(255, 140, 120))
	end
	refreshInviteLabel()
end)

autoCamBtn.MouseButton1Click:Connect(function()
	autoCam = not autoCam
	autoCamBtn.Text = if autoCam then "AUTO SPECTATE: ON" else "AUTO SPECTATE: OFF"
	autoCamBtn.BackgroundColor3 = if autoCam then Color3.fromRGB(42, 52, 70) else Color3.fromRGB(70, 48, 48)
end)

local clientMetric = Remotes.GetEvent("ClientMetric")

local function viewportSize(): Vector2
	local cam = Workspace.CurrentCamera
	if cam then
		return cam.ViewportSize
	end
	return Vector2.new(1280, 720)
end

local function clampBarWidth(desired: number): number
	local vw = math.max(320, math.floor(viewportSize().X))
	return math.max(220, math.min(desired, vw - 24))
end

-- Clutch Spectate Banner
local spectateBar = Instance.new("Frame")
spectateBar.Name = "ClutchSpectateBar"
-- Align with FtueGuide STACK_GUIDE_Y (~144); FTUE is done before clutch spectate unlocks
local spectateW = clampBarWidth(520)
spectateBar.Size = UDim2.fromOffset(spectateW, math.max(46, if IS_TOUCH then TOUCH_MIN_PX + 2 else 46))
spectateBar.Position = UDim2.new(0.5, 0, 0, 144)
spectateBar.AnchorPoint = Vector2.new(0.5, 0)
spectateBar.BackgroundColor3 = Color3.fromRGB(32, 18, 44)
spectateBar.Visible = false
spectateBar.Parent = gui

local barCorner = Instance.new("UICorner")
barCorner.CornerRadius = UDim.new(0, 10)
barCorner.Parent = spectateBar

local alertText = Instance.new("TextLabel")
alertText.Size = UDim2.new(1, -130, 1, 0)
alertText.Position = UDim2.fromOffset(12, 0)
alertText.BackgroundTransparency = 1
alertText.Font = Enum.Font.GothamBold
alertText.TextSize = 13
alertText.TextWrapped = true
alertText.TextXAlignment = Enum.TextXAlignment.Left
alertText.TextColor3 = Color3.fromRGB(255, 224, 112)
alertText.Text = ""
alertText.Parent = spectateBar

local function refreshSpectateLayout()
	local w = clampBarWidth(520)
	local h = math.max(46, if IS_TOUCH then TOUCH_MIN_PX + 2 else 46)
	spectateBar.Size = UDim2.fromOffset(w, h)
end

local watchBtn = Instance.new("TextButton")
local watchH = if IS_TOUCH then TOUCH_MIN_PX else 30
watchBtn.Size = UDim2.fromOffset(104, watchH)
watchBtn.Position = UDim2.new(1, -114, 0.5, -math.floor(watchH / 2))
watchBtn.BackgroundColor3 = Color3.fromRGB(255, 88, 124)
watchBtn.Font = Enum.Font.GothamBold
watchBtn.TextSize = 12
watchBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
watchBtn.Text = "SPECTATE"
watchBtn.Parent = spectateBar

local watchCorner = Instance.new("UICorner")
watchCorner.CornerRadius = UDim.new(0, 7)
watchCorner.Parent = watchBtn

local targetUserId: number? = nil
local isSpectating = false
local hideToken = 0

local function stopSpectating()
	isSpectating = false
	targetUserId = nil
	spectateBar.Visible = false
	watchBtn.Text = "SPECTATE"
	local char = LocalPlayer.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if hum then
		Workspace.CurrentCamera.CameraSubject = hum
	end
end

local function startSpectating(uid: number)
	local targetPlr = Players:GetPlayerByUserId(uid)
	local targetHum = targetPlr and targetPlr.Character and targetPlr.Character:FindFirstChildOfClass("Humanoid")
	if targetHum then
		Workspace.CurrentCamera.CameraSubject = targetHum
		isSpectating = true
		watchBtn.Text = "STOP"
		-- SpectateStarted = actual camera takeover (clutch alert alone does not count)
		pcall(function()
			clientMetric:FireServer("SpectateStarted", 1)
		end)
		return true
	end
	return false
end

watchBtn.MouseButton1Click:Connect(function()
	if isSpectating then
		stopSpectating()
		return
	end
	if not targetUserId then
		return
	end
	startSpectating(targetUserId)
end)

do
	local function bindCam(cam: Camera?)
		if cam then
			cam:GetPropertyChangedSignal("ViewportSize"):Connect(refreshSpectateLayout)
		end
	end
	bindCam(Workspace.CurrentCamera)
	Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
		bindCam(Workspace.CurrentCamera)
		refreshSpectateLayout()
	end)
	refreshSpectateLayout()
end

Players.PlayerRemoving:Connect(function(plr)
	if targetUserId == plr.UserId then
		stopSpectating()
	end
end)

clutchEvent.OnClientEvent:Connect(function(userId: any, runnerName: any, courseLabel: any)
	local uid = tonumber(userId)
	if not uid or uid == LocalPlayer.UserId then
		return
	end
	if not ftueDone() then
		return
	end
	targetUserId = uid
	alertText.Text = ("%s is clutch on %s!"):format(tostring(runnerName or "Runner"), tostring(courseLabel or "Verified Run"))
	spectateBar.Visible = true
	hideToken += 1
	local myToken = hideToken

	local targetPlr = Players:GetPlayerByUserId(uid)
	if targetPlr then
		targetPlr.CharacterRemoving:Once(function()
			if isSpectating and targetUserId == uid then
				stopSpectating()
			end
		end)
	end

	local didAuto = false
	if autoCam and not isSpectating then
		didAuto = startSpectating(uid)
	end

	task.delay(8, function()
		if myToken ~= hideToken then
			return
		end
		-- Auto-cam must release after clutch window (CourseCompleted isn't broadcast to spectators)
		if didAuto and isSpectating and targetUserId == uid then
			stopSpectating()
		elseif not isSpectating and targetUserId == uid then
			spectateBar.Visible = false
		end
	end)
end)

LocalPlayer.CharacterAdded:Connect(function()
	if isSpectating then
		stopSpectating()
	end
end)
