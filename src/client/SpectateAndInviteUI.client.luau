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

local function refreshInviteLabel()
	local coop = LocalPlayer:GetAttribute("FriendCoOpActive") == true
	inviteBtn.Text = if coop then "FRIEND CO-OP ON (+15%)" else "INVITE FRIEND (+15%)"
	inviteBtn.BackgroundColor3 = if coop then Color3.fromRGB(82, 235, 168) else Color3.fromRGB(54, 178, 255)
end

LocalPlayer:GetAttributeChangedSignal("FriendCoOpActive"):Connect(refreshInviteLabel)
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

-- Clutch Spectate Banner
local spectateBar = Instance.new("Frame")
spectateBar.Name = "ClutchSpectateBar"
spectateBar.Size = UDim2.fromOffset(520, 46)
spectateBar.Position = UDim2.new(0.5, 0, 0, 132)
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
alertText.TextXAlignment = Enum.TextXAlignment.Left
alertText.TextColor3 = Color3.fromRGB(255, 224, 112)
alertText.Text = ""
alertText.Parent = spectateBar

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

watchBtn.MouseButton1Click:Connect(function()
	if isSpectating then
		stopSpectating()
		return
	end
	if not targetUserId then
		return
	end
	local targetPlr = Players:GetPlayerByUserId(targetUserId)
	local targetHum = targetPlr and targetPlr.Character and targetPlr.Character:FindFirstChildOfClass("Humanoid")
	if targetHum then
		Workspace.CurrentCamera.CameraSubject = targetHum
		isSpectating = true
		watchBtn.Text = "STOP"
	end
end)

clutchEvent.OnClientEvent:Connect(function(userId: any, runnerName: any, courseLabel: any)
	local uid = tonumber(userId)
	if not uid or uid == LocalPlayer.UserId then
		return
	end
	targetUserId = uid
	alertText.Text = ("%s is clutch on %s!"):format(tostring(runnerName or "Runner"), tostring(courseLabel or "Verified Run"))
	spectateBar.Visible = true
	hideToken += 1
	local myToken = hideToken
	task.delay(8, function()
		if myToken == hideToken and not isSpectating and targetUserId == uid then
			spectateBar.Visible = false
		end
	end)
end)

LocalPlayer.CharacterAdded:Connect(function()
	if isSpectating then
		stopSpectating()
	end
end)
