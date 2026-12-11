--!strict
-- Plays tactile audio cues and subtle camera FOV kicks on mining, mutations, and clears.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local AbilityPoseAnimator = require(script.Parent.AbilityPoseAnimator)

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
AbilityPoseAnimator.BindJuiceBus(juiceBus)

local assetSfx = if type(GameConfig.Assets) == "table" and type(GameConfig.Assets.SFX) == "table"
	then GameConfig.Assets.SFX
	else {}

local SFX_IDS = {
	MineHit = tostring(assetSfx.MineHit or "rbxassetid://0"),
	MutationChime = tostring(assetSfx.MutationChime or "rbxassetid://0"),
	CourseClear = tostring(assetSfx.CourseClear or "rbxassetid://0"),
	EasterEgg = tostring(assetSfx.EasterEgg or "rbxassetid://0"),
	Fail = tostring(assetSfx.Fail or "rbxassetid://0"),
	ObbyPlacement = tostring(assetSfx.ObbyPlacement or "rbxassetid://0"),
	BounceSpring = tostring(assetSfx.BounceSpring or "rbxassetid://0"),
	AnvilHammer = tostring(assetSfx.AnvilHammer or "rbxassetid://0"),
}

local inActiveRun = false

local function playOneShot(soundId: string, volume: number, pitchMin: number, pitchMax: number)
	if not GameConfig.IsLiveAssetId(soundId) then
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
	-- Non-live / rbxassetid://0 never reach here (IsLiveAssetId gate above).
	-- Soft-fail silently if a live asset is slow to stream — no warn spam at runtime.
	sound.Ended:Once(function()
		sound:Destroy()
	end)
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

local function playMineHit(combo: number?)
	local streak = math.max(1, math.floor(tonumber(combo) or 1))
	local pitchStep = tonumber(GameConfig.Mining.ComboPitchPerStack) or 0.04
	local pitch = 1.0 + (streak - 1) * pitchStep
	-- Narrow random window around the combo pitch so streaks read clearly
	playOneShot(SFX_IDS.MineHit, 0.55 + math.min(0.2, (streak - 1) * 0.03), pitch - 0.02, pitch + 0.02)
	pulseCameraFov(72 + math.min(4, streak), 0.14)
end

local function onJuice(category: string, combo: number?)
	if category == "Mine" then
		playMineHit(combo)
	elseif category == "MineMiss" then
		-- Soft muted/pitched-down clink for blocked / non-ore swings
		playOneShot(SFX_IDS.MineHit, 0.28, 0.62, 0.72)
		pulseCameraFov(69, 0.1)
	elseif category == "MineWeak" then
		-- Pitched-down metallic clink; Fail SFX if available as secondary weight
		if GameConfig.IsLiveAssetId(SFX_IDS.Fail) then
			playOneShot(SFX_IDS.Fail, 0.28, 0.68, 0.8)
		else
			playOneShot(SFX_IDS.MineHit, 0.3, 0.55, 0.68)
		end
		pulseCameraFov(68, 0.12)
	elseif category == "Mutation" then
		playOneShot(SFX_IDS.MutationChime, 0.75, 1.0, 1.05)
		pulseCameraFov(74, 0.22)
	elseif category == "VoidMutation" then
		playOneShot(SFX_IDS.MutationChime, 0.9, 0.85, 0.95)
		pulseCameraFov(78, 0.35)
		-- Full-screen purple flash for clip-ready Void moments
		local pg = LocalPlayer:FindFirstChildOfClass("PlayerGui")
		if pg then
			local flash = Instance.new("Frame")
			flash.Name = "VoidScreenFlash"
			flash.Size = UDim2.fromScale(1, 1)
			flash.BackgroundColor3 = Color3.fromRGB(120, 40, 180)
			flash.BackgroundTransparency = 0.35
			flash.BorderSizePixel = 0
			flash.ZIndex = 100
			local sg = Instance.new("ScreenGui")
			sg.Name = "VoidFlashGui"
			sg.IgnoreGuiInset = true
			sg.ResetOnSpawn = false
			sg.DisplayOrder = 80
			flash.Parent = sg
			sg.Parent = pg
			task.delay(0.18, function()
				if sg.Parent then
					sg:Destroy()
				end
			end)
		end
	elseif category == "CourseClear" or category == "Trophy" then
		playOneShot(SFX_IDS.CourseClear, 0.7, 0.98, 1.04)
		pulseCameraFov(75, 0.28)
	elseif category == "FirstClear" then
		playOneShot(SFX_IDS.CourseClear, 0.85, 1.02, 1.12)
		pulseCameraFov(78, 0.38)
		task.delay(0.22, function()
			playOneShot(SFX_IDS.CourseClear, 0.55, 1.08, 1.16)
			pulseCameraFov(76, 0.22)
		end)
	elseif category == "LaneGrew" then
		playOneShot(SFX_IDS.CourseClear, 0.65, 0.92, 1.05)
		pulseCameraFov(74, 0.3)
	elseif category == "EasterEgg" then
		playOneShot(SFX_IDS.EasterEgg, 0.8, 1.0, 1.06)
		pulseCameraFov(75, 0.25)
	elseif category == "Fail" then
		playOneShot(SFX_IDS.Fail, 0.4, 0.75, 0.85)
		pulseCameraFov(68, 0.18)
	elseif category == "PlaceTap" then
		-- Immediate dock acknowledgement before remote returns
		playOneShot(SFX_IDS.ObbyPlacement, 0.28, 1.15, 1.25)
		pulseCameraFov(70.5, 0.06)
	elseif category == "PlacePending" then
		playOneShot(SFX_IDS.AnvilHammer, 0.22, 1.08, 1.18)
	elseif category == "PlaceFail" then
		if GameConfig.IsLiveAssetId(SFX_IDS.Fail) then
			playOneShot(SFX_IDS.Fail, 0.42, 0.72, 0.86)
		else
			playOneShot(SFX_IDS.ObbyPlacement, 0.32, 0.55, 0.68)
		end
		pulseCameraFov(67.5, 0.14)
	elseif category == "ObbyPlacement" then
		-- Metallic construction impact: placement + anvil layer
		playOneShot(SFX_IDS.ObbyPlacement, 0.62, 0.96, 1.05)
		task.delay(0.04, function()
			playOneShot(SFX_IDS.AnvilHammer, 0.38, 0.92, 1.04)
		end)
		pulseCameraFov(72.5, 0.14)
	elseif category == "Bounce" then
		playOneShot(SFX_IDS.BounceSpring, 0.55, 0.95, 1.08)
	elseif category == "Anvil" then
		playOneShot(SFX_IDS.AnvilHammer, 0.55, 0.94, 1.04)
	elseif category == "AbilityJump" then
		playOneShot(SFX_IDS.BounceSpring, 0.4, 1.05, 1.15)
		pulseCameraFov(74, 0.16)
	elseif category == "AbilityDash" then
		playOneShot(SFX_IDS.ObbyPlacement, 0.45, 1.1, 1.2)
		pulseCameraFov(76, 0.14)
	elseif category == "AbilityPush" then
		playOneShot(SFX_IDS.AnvilHammer, 0.5, 0.9, 1.02)
		pulseCameraFov(73, 0.12)
	elseif category == "AbilityBrace" then
		playOneShot(SFX_IDS.AnvilHammer, 0.45, 0.75, 0.9)
		pulseCameraFov(70, 0.18)
	elseif category == "AbilityPound" then
		playOneShot(SFX_IDS.Fail, 0.45, 0.7, 0.85)
		pulseCameraFov(78, 0.2)
	elseif category == "AbilityCling" then
		playOneShot(SFX_IDS.ObbyPlacement, 0.35, 0.85, 0.95)
	elseif category == "AbilitySecondWind" then
		playOneShot(SFX_IDS.BounceSpring, 0.5, 1.15, 1.25)
		pulseCameraFov(77, 0.16)
	end
end

local function failActiveRun()
	if not inActiveRun then
		return
	end
	inActiveRun = false
	onJuice("Fail")
end

miningFeedback.OnClientEvent:Connect(function(kind: any, _arg1: any, _arg2: any, _arg3: any, arg4: any, arg5: any)
	if kind == "Hit" then
		-- Hit payload: nodeId, hp, maxHp, combo — MiningClient also fires juiceBus; skip double SFX here
		return
	elseif kind == "Broke" then
		-- Broke payload: nodeId, oreType, yield, mutation, combo — MiningClient fires Mine juice
		local mutName = tostring(arg4 or "")
		if mutName ~= "" and mutName ~= "Normal" and mutName ~= "Standard" then
			onJuice("Mutation")
		end
	elseif kind == "TooWeak" then
		onJuice("MineWeak")
	elseif kind == "TooFar" or kind == "Miss" then
		onJuice("MineMiss")
	end
end)

if juiceBus then
	juiceBus.Event:Connect(function(category: any, combo: any)
		if type(category) == "string" and category ~= "" then
			onJuice(category, if type(combo) == "number" then combo else nil)
		end
	end)
end

obbyFeedback.OnClientEvent:Connect(function(kind: any, ...: any)
	local args = { ... }
	if kind == "RunStarted" then
		inActiveRun = true
	elseif kind == "CourseCompleted" or kind == "Trophy" then
		inActiveRun = false
		local firstClearBonus = math.max(0, math.floor(tonumber(args[6]) or 0))
		if firstClearBonus > 0 then
			onJuice("FirstClear")
		else
			onJuice("CourseClear")
		end
	elseif kind == "FirstLaneGrew" or kind == "LaneGrewClaimed" then
		onJuice("LaneGrew")
	elseif kind == "EasterEgg" then
		onJuice("EasterEgg")
	elseif kind == "PiecePlaced" then
		onJuice("ObbyPlacement")
		local mut = tostring(args[2] or "")
		if mut == "Void" then
			onJuice("VoidMutation")
		elseif mut ~= "" and mut ~= "Standard" then
			onJuice("Mutation")
		end
	elseif kind == "BouncePad" then
		onJuice("Bounce")
	elseif kind == "Clear rejected" or (kind == "Info" and type(args[2]) == "string" and string.find(args[2], "Clear rejected", 1, true)) then
		failActiveRun()
	elseif kind == "ResetGates" then
		failActiveRun()
	end
end)

LocalPlayer.CharacterAdded:Connect(function()
	failActiveRun()
end)
