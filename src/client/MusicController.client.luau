--!strict
-- Ambient hub music + ImpossibleTower stem during active lane runs

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

local player = Players.LocalPlayer
local obbyFeedback = Remotes.GetEvent("ObbyFeedback")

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
if not hubId and not towerId then
	return
end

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

local inRun = false

local function applyMix()
	local evt = tostring(workspace:GetAttribute("ActiveArenaEvent") or "None")
	local arenaDuck = evt ~= "None" and evt ~= ""
	if hubSound then
		hubSound.Volume = if inRun then 0.08 elseif arenaDuck then 0.16 else 0.28
		if not hubSound.IsPlaying then
			hubSound:Play()
		end
	end
	if towerSound then
		towerSound.Volume = if inRun then 0.32 else 0
		if inRun and not towerSound.IsPlaying then
			towerSound:Play()
		elseif not inRun and towerSound.IsPlaying and towerSound.Volume <= 0 then
			towerSound:Stop()
		end
	end
end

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
