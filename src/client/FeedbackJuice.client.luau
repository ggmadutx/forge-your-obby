--!strict
-- Plays tactile audio cues and subtle camera FOV kicks on mining, mutations, and clears.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Remotes = require(ReplicatedStorage.Shared.Remotes)

local LocalPlayer = Players.LocalPlayer
local miningFeedback = Remotes.GetEvent("MiningFeedback")
local obbyFeedback = Remotes.GetEvent("ObbyFeedback")

local SFX_IDS = {
	-- TODO: rbxassetid://... Paste the uploaded mine-hit SFX ID.
	MineHit = "rbxassetid://124854421472802",
	-- TODO: rbxassetid://... Paste the uploaded mutation-chime SFX ID.
	MutationChime = "rbxassetid://109989262857431",
	-- TODO: rbxassetid://... Paste the uploaded course-clear SFX ID.
	CourseClear = "rbxassetid://133709450138621",
	-- TODO: rbxassetid://... Paste the uploaded easter-egg SFX ID.
	EasterEgg = "rbxassetid://0",
	-- TODO: rbxassetid://... Paste the uploaded fail SFX ID.
	Fail = "rbxassetid://0",
}

local inActiveRun = false

local function playOneShot(soundId: string, volume: number, pitchMin: number, pitchMax: number)
	if soundId == "" or soundId == "rbxassetid://0" then
		return
	end
	local lo = math.floor(pitchMin * 100)
	local hi = math.floor(pitchMax * 100)
	if hi < lo then
		hi = lo
	end
	local sound = Instance.new("Sound")
	sound.SoundId = soundId
	sound.Volume = volume
	sound.PlaybackSpeed = math.random(lo, hi) / 100
	sound.Parent = SoundService
	local played = false
	sound.Loaded:Once(function()
		if not played and sound.Parent then
			played = true
			sound:Play()
		end
	end)
	sound:Play()
	task.delay(0.35, function()
		if sound.Parent and not sound.IsPlaying and not sound.IsLoaded then
			warn("[FeedbackJuice] SFX not loaded yet:", soundId)
		end
	end)
	sound.Ended:Once(function()
		sound:Destroy()
	end)
	-- Safety destroy if Ended never fires (stream fail)
	task.delay(6, function()
		if sound.Parent then
			sound:Destroy()
		end
	end)
end

local function pulseCameraFov(peakFov: number, duration: number)
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	local baseFov = camera.FieldOfView
	if baseFov < 50 or baseFov > 90 then
		baseFov = 70
	end
	local kickIn = TweenService:Create(camera, TweenInfo.new(duration * 0.4, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		FieldOfView = peakFov,
	})
	local kickOut = TweenService:Create(camera, TweenInfo.new(duration * 0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
		FieldOfView = baseFov,
	})
	kickIn:Play()
	kickIn.Completed:Once(function()
		kickOut:Play()
	end)
end

local function onJuice(category: string)
	if category == "Mine" then
		playOneShot(SFX_IDS.MineHit, 0.55, 0.92, 1.08)
		pulseCameraFov(72, 0.14)
	elseif category == "Mutation" then
		playOneShot(SFX_IDS.MutationChime, 0.75, 1.0, 1.05)
		pulseCameraFov(74, 0.22)
	elseif category == "CourseClear" or category == "Trophy" then
		playOneShot(SFX_IDS.CourseClear, 0.7, 0.98, 1.04)
		pulseCameraFov(75, 0.28)
	elseif category == "EasterEgg" then
		playOneShot(SFX_IDS.EasterEgg, 0.8, 1.0, 1.06)
		pulseCameraFov(75, 0.25)
	elseif category == "Fail" then
		playOneShot(SFX_IDS.Fail, 0.4, 0.75, 0.85)
		pulseCameraFov(68, 0.18)
	end
end

local function failActiveRun()
	if not inActiveRun then
		return
	end
	inActiveRun = false
	onJuice("Fail")
end

miningFeedback.OnClientEvent:Connect(function(kind: any, _nodeId: any, _arg1: any, _arg2: any, mutation: any)
	if kind == "Hit" then
		onJuice("Mine")
	elseif kind == "Broke" then
		onJuice("Mine")
		local mutName = tostring(mutation or "")
		if mutName ~= "" and mutName ~= "Normal" and mutName ~= "Standard" then
			onJuice("Mutation")
		end
	end
end)

obbyFeedback.OnClientEvent:Connect(function(kind: any, ...: any)
	local args = { ... }
	if kind == "RunStarted" then
		inActiveRun = true
	elseif kind == "CourseCompleted" or kind == "Trophy" then
		inActiveRun = false
		onJuice("CourseClear")
	elseif kind == "EasterEgg" then
		onJuice("EasterEgg")
	elseif kind == "Clear rejected" or (kind == "Info" and type(args[2]) == "string" and string.find(args[2], "Clear rejected", 1, true)) then
		failActiveRun()
	elseif kind == "ResetGates" then
		-- Fired at run start (before RunStarted) and on fail/reject mid-run
		failActiveRun()
	end
end)

LocalPlayer.CharacterAdded:Connect(function()
	-- Death / respawn mid-run — server clears run state; play fail once here
	failActiveRun()
end)
