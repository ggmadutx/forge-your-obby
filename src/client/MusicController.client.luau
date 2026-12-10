--!strict
-- Ambient hub music + ImpossibleTower stem during active lane runs + mute toggle.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local UserInputService = game:GetService("UserInputService")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local obbyFeedback = Remotes.GetEvent("ObbyFeedback")
local IS_TOUCH = UserInputService.TouchEnabled

local function resolveMusicId(key: string): string?
	local assets = GameConfig.Assets
	local music = if type(assets) == "table" then assets.Music else nil
	local id = if type(music) == "table" then music[key] else nil
	if GameConfig.IsLiveAssetId(id) then
		return id :: string
	end
	return nil
end

local hubId = resolveMusicId("HubLoop")
local towerId = resolveMusicId("ImpossibleTower")

local folder = SoundService:FindFirstChild("ForgeMusic") :: Folder?
if not folder then
	folder = Instance.new("Folder")
	folder.Name = "ForgeMusic"
	folder.Parent = SoundService
end

local function makeLoop(name: string, soundId: string, volume: number): Sound
	local existing = folder:FindFirstChild(name)
	if existing then
		existing:Destroy()
	end
	local sound = Instance.new("Sound")
	sound.Name = name
	sound.SoundId = soundId
	sound.Looped = true
	sound.Volume = volume
	sound.PlaybackSpeed = 1
	sound.Parent = folder
	return sound
end

local hubSound = if hubId then makeLoop("HubLoop", hubId, 0.28) else nil
local towerSound = if towerId then makeLoop("ImpossibleTower", towerId, 0) else nil

local muted = player:GetAttribute("MusicMuted") == true
local inRun = false

local function applyMix()
	local evt = tostring(workspace:GetAttribute("ActiveArenaEvent") or "None")
	local arenaDuck = evt ~= "None" and evt ~= ""
	local hubVol = if muted then 0 elseif inRun then 0.08 elseif arenaDuck then 0.16 else 0.28
	local towerVol = if muted then 0 elseif inRun then 0.32 else 0
	if hubSound then
		hubSound.Volume = hubVol
		if not muted and not hubSound.IsPlaying then
			hubSound:Play()
		elseif muted and hubSound.IsPlaying then
			hubSound:Pause()
		end
	end
	if towerSound then
		towerSound.Volume = towerVol
		if not muted and inRun and not towerSound.IsPlaying then
			towerSound:Play()
		elseif (muted or not inRun) and towerSound.IsPlaying and towerSound.Volume <= 0 then
			towerSound:Stop()
		end
	end
end

local gui = Instance.new("ScreenGui")
gui.Name = "ForgeMusicToggleGui"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 35
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.Parent = playerGui

local toggleBtn = Instance.new("TextButton")
toggleBtn.Name = "MusicToggle"
toggleBtn.Size = UDim2.fromOffset(if IS_TOUCH then 88 else 76, if IS_TOUCH then 36 else 30)
toggleBtn.Position = UDim2.new(1, if IS_TOUCH then -100 else -90, 0, if IS_TOUCH then 58 else 54)
toggleBtn.AnchorPoint = Vector2.new(0, 0)
toggleBtn.BackgroundColor3 = Color3.fromRGB(36, 48, 68)
toggleBtn.BorderSizePixel = 0
toggleBtn.Font = Enum.Font.GothamBold
toggleBtn.TextSize = if IS_TOUCH then 12 else 11
toggleBtn.TextColor3 = Color3.fromRGB(230, 240, 255)
toggleBtn.AutoButtonColor = true
toggleBtn.ZIndex = 2
toggleBtn.Parent = gui

local corner = Instance.new("UICorner")
corner.CornerRadius = UDim.new(0, 8)
corner.Parent = toggleBtn
local stroke = Instance.new("UIStroke")
stroke.Color = Color3.fromRGB(120, 170, 230)
stroke.Thickness = 1.25
stroke.Parent = toggleBtn

local function refreshToggleLabel()
	local hasAudio = hubSound ~= nil or towerSound ~= nil
	if not hasAudio then
		toggleBtn.Text = "MUSIC N/A"
		toggleBtn.BackgroundColor3 = Color3.fromRGB(50, 50, 58)
		return
	end
	toggleBtn.Text = if muted then "MUSIC OFF" else "MUSIC ON"
	toggleBtn.BackgroundColor3 = if muted then Color3.fromRGB(70, 48, 55) else Color3.fromRGB(36, 48, 68)
	stroke.Color = if muted then Color3.fromRGB(220, 120, 120) else Color3.fromRGB(120, 170, 230)
end

local function setMuted(nextMuted: boolean)
	muted = nextMuted
	player:SetAttribute("MusicMuted", muted)
	refreshToggleLabel()
	applyMix()
end

toggleBtn.MouseButton1Click:Connect(function()
	if not hubSound and not towerSound then
		return
	end
	setMuted(not muted)
end)

refreshToggleLabel()

if hubSound then
	hubSound:Play()
	hubSound.Loaded:Connect(applyMix)
end
player.CharacterAdded:Connect(function()
	inRun = false
	task.defer(applyMix)
end)

workspace:GetAttributeChangedSignal("ActiveArenaEvent"):Connect(applyMix)

obbyFeedback.OnClientEvent:Connect(function(kind: any)
	if kind == "RunStarted" then
		inRun = true
		applyMix()
	elseif kind == "CourseCompleted" or kind == "ResetGates" then
		inRun = false
		applyMix()
	end
end)

applyMix()
