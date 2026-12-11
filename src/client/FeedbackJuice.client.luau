--!strict
--[[
	Sprint 02C — Feedback hierarchy hub (audio + light FOV).
	Level 1 routine · 2 success · 3 milestone · 4 major achievement.
	Reuses GameConfig.Assets.SFX only (no invented asset IDs).
	Respects FeedbackFeel.ReducedEffects + MusicMuted-adjacent camera restraint.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local AbilityPoseAnimator = require(script.Parent.AbilityPoseAnimator)

local LocalPlayer = Players.LocalPlayer
local PlayerGui = LocalPlayer:WaitForChild("PlayerGui")
local miningFeedback = Remotes.GetEvent("MiningFeedback")
local obbyFeedback = Remotes.GetEvent("ObbyFeedback")
local IS_TOUCH = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled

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

local feel = if type(GameConfig.FeedbackFeel) == "table" then GameConfig.FeedbackFeel else {}
local LEVEL_GAP = if type(feel.LevelThrottleSec) == "table" then feel.LevelThrottleSec else {
	[1] = 0.05,
	[2] = 0.1,
	[3] = 0.22,
	[4] = 0.45,
}
local lastByLevel: { [number]: number } = { [1] = 0, [2] = 0, [3] = 0, [4] = 0 }
local lastCategoryAt: { [string]: number } = {}
local inActiveRun = false
local fovTweenToken = 0

local function reducedEffects(): boolean
	if LocalPlayer:GetAttribute("ReducedEffects") == true then
		return true
	end
	if feel.ReducedEffectsDefault == true then
		return true
	end
	-- Mobile defaults slightly quieter camera
	return IS_TOUCH and feel.MobileSoftCamera ~= false
end

local function canPlayLevel(level: number, category: string): boolean
	local now = os.clock()
	local gap = tonumber(LEVEL_GAP[level]) or 0.1
	if (now - (lastByLevel[level] or 0)) < gap then
		return false
	end
	local catGap = if level >= 3 then 0.35 else (if level == 2 then 0.08 else 0.04)
	if (now - (lastCategoryAt[category] or 0)) < catGap then
		return false
	end
	lastByLevel[level] = now
	lastCategoryAt[category] = now
	return true
end

local function playOneShot(soundId: string, volume: number, pitchMin: number, pitchMax: number)
	if not GameConfig.IsLiveAssetId(soundId) then
		return
	end
	local volScale = if reducedEffects() then 0.72 else 1
	local lo = math.floor(pitchMin * 100)
	local hi = math.floor(pitchMax * 100)
	if hi < lo then
		hi = lo
	end
	local sound = Instance.new("Sound")
	sound.SoundId = soundId
	sound.Volume = volume * volScale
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
	sound.Ended:Once(function()
		sound:Destroy()
	end)
	task.delay(6, function()
		if sound.Parent then
			sound:Destroy()
		end
	end)
end

local function pulseCameraFov(peakFov: number, duration: number, level: number)
	if reducedEffects() and level < 3 then
		return
	end
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	local baseFov = camera.FieldOfView
	if baseFov < 50 or baseFov > 90 then
		baseFov = 70
	end
	local scale = if reducedEffects() then 0.35 else (if IS_TOUCH then 0.7 else 1)
	local delta = (peakFov - baseFov) * scale
	-- Cap kick so we never runaway shake
	delta = math.clamp(delta, -4.5, 8)
	local target = baseFov + delta
	fovTweenToken += 1
	local token = fovTweenToken
	local kickIn = TweenService:Create(camera, TweenInfo.new(duration * 0.4, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		FieldOfView = target,
	})
	local kickOut = TweenService:Create(camera, TweenInfo.new(duration * 0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
		FieldOfView = baseFov,
	})
	kickIn:Play()
	kickIn.Completed:Once(function()
		if token ~= fovTweenToken then
			return
		end
		kickOut:Play()
	end)
end

local function playMineHit(combo: number?, oreHint: string?)
	local streak = math.max(1, math.floor(tonumber(combo) or 1))
	local pitchStep = tonumber(GameConfig.Mining.ComboPitchPerStack) or 0.04
	local pitch = 1.0 + (streak - 1) * pitchStep
	local hint = oreHint or ""
	-- Material vocabulary via pitch/volume on the authorized MineHit asset
	if hint == "Hardwood" then
		pitch *= 0.88
	elseif hint == "FrostCrystal" or hint == "AetherShard" then
		pitch *= 1.12
	elseif hint == "Iron" or hint == "Titanium" or hint == "ScrapGears" then
		pitch *= 0.96
	elseif hint == "MagmaCore" or hint == "Obsidian" then
		pitch *= 0.82
	end
	playOneShot(SFX_IDS.MineHit, 0.55 + math.min(0.2, (streak - 1) * 0.03), pitch - 0.02, pitch + 0.02)
	pulseCameraFov(72 + math.min(4, streak), 0.14, 2)
end

local function onJuice(category: string, combo: number?, oreHint: string?)
	-- Level map
	local level = 2
	if category == "Jump" or category == "Land" or category == "MineMiss" or category == "PlaceTap"
		or category == "PlacePending" or category == "CraftTap" or category == "CraftPending"
		or category == "TrainRep" or category == "NpcRoyalty" or category == "ArchitectVisitStart"
	then
		level = 1
	elseif category == "ClearFirstStarter" or category == "ClearUpgradedVerify" or category == "BountyBeat"
		or category == "VoidMutation" or category == "AbilityUnlock"
	then
		level = 4
	elseif category == "ClearPersonalBest" or category == "ArchitectWipe" or category == "ArchitectGuestClear"
		or category == "BountyPaid" or category == "CraftSuccess" or category == "TrainMilestone"
		or category == "FirstClear" or category == "Mutation" or category == "LaneGrew"
	then
		level = 3
	end

	if not canPlayLevel(level, category) then
		return
	end

	if category == "Mine" or category == "MineBreak" then
		playMineHit(combo, oreHint)
		if category == "MineBreak" then
			playOneShot(SFX_IDS.ObbyPlacement, 0.28, 0.9, 1.0)
			pulseCameraFov(73, 0.12, 2)
		end
	elseif category == "MineMiss" then
		playOneShot(SFX_IDS.MineHit, 0.28, 0.62, 0.72)
	elseif category == "MineWeak" then
		if GameConfig.IsLiveAssetId(SFX_IDS.Fail) then
			playOneShot(SFX_IDS.Fail, 0.28, 0.68, 0.8)
		else
			playOneShot(SFX_IDS.MineHit, 0.3, 0.55, 0.68)
		end
		pulseCameraFov(68, 0.12, 2)
	elseif category == "Jump" then
		playOneShot(SFX_IDS.BounceSpring, 0.22, 1.05, 1.15)
	elseif category == "Land" then
		playOneShot(SFX_IDS.ObbyPlacement, 0.18, 0.75, 0.85)
	elseif category == "Mutation" then
		playOneShot(SFX_IDS.MutationChime, 0.75, 1.0, 1.05)
		pulseCameraFov(74, 0.22, 3)
	elseif category == "VoidMutation" then
		playOneShot(SFX_IDS.MutationChime, 0.9, 0.85, 0.95)
		pulseCameraFov(76, 0.28, 4)
		-- Soft edge vignette only — no rapid full-screen flash (a11y)
		if not reducedEffects() then
			local pg = LocalPlayer:FindFirstChildOfClass("PlayerGui")
			if pg then
				local sg = Instance.new("ScreenGui")
				sg.Name = "VoidFlashGui"
				sg.IgnoreGuiInset = true
				sg.ResetOnSpawn = false
				sg.DisplayOrder = 80
				local flash = Instance.new("Frame")
				flash.Size = UDim2.fromScale(1, 1)
				flash.BackgroundColor3 = Color3.fromRGB(120, 40, 180)
				flash.BackgroundTransparency = 0.72
				flash.BorderSizePixel = 0
				flash.Parent = sg
				sg.Parent = pg
				task.delay(0.12, function()
					if sg.Parent then
						sg:Destroy()
					end
				end)
			end
		end
	elseif category == "ClearOwnRoutine" or category == "CourseClear" or category == "Trophy" then
		playOneShot(SFX_IDS.CourseClear, 0.48, 0.98, 1.04)
		pulseCameraFov(73, 0.18, 2)
	elseif category == "ClearGuestCourse" then
		playOneShot(SFX_IDS.CourseClear, 0.55, 1.0, 1.06)
		pulseCameraFov(74, 0.2, 2)
	elseif category == "ClearPersonalBest" then
		playOneShot(SFX_IDS.CourseClear, 0.72, 1.04, 1.12)
		pulseCameraFov(76, 0.26, 3)
	elseif category == "ClearFirstStarter" or category == "FirstClear" then
		playOneShot(SFX_IDS.CourseClear, 0.85, 1.02, 1.12)
		pulseCameraFov(78, 0.34, 4)
		task.delay(0.22, function()
			playOneShot(SFX_IDS.CourseClear, 0.5, 1.08, 1.16)
		end)
	elseif category == "ClearUpgradedVerify" then
		playOneShot(SFX_IDS.CourseClear, 0.8, 1.0, 1.08)
		task.delay(0.08, function()
			playOneShot(SFX_IDS.AnvilHammer, 0.45, 0.95, 1.05)
		end)
		pulseCameraFov(77, 0.32, 4)
	elseif category == "BountyBeat" then
		playOneShot(SFX_IDS.CourseClear, 0.8, 1.06, 1.14)
		playOneShot(SFX_IDS.MutationChime, 0.45, 1.05, 1.12)
		pulseCameraFov(78, 0.3, 4)
	elseif category == "BountyPaid" then
		playOneShot(SFX_IDS.MutationChime, 0.55, 0.95, 1.05)
		pulseCameraFov(74, 0.22, 3)
	elseif category == "ArchitectVisitStart" then
		playOneShot(SFX_IDS.ObbyPlacement, 0.25, 1.1, 1.2)
	elseif category == "ArchitectWipe" then
		playOneShot(SFX_IDS.AnvilHammer, 0.55, 0.85, 0.95)
		playOneShot(SFX_IDS.Fail, 0.25, 0.9, 1.0)
		pulseCameraFov(73, 0.16, 3)
	elseif category == "ArchitectGuestClear" then
		playOneShot(SFX_IDS.CourseClear, 0.55, 0.95, 1.05)
		pulseCameraFov(74, 0.2, 3)
	elseif category == "NpcRoyalty" then
		playOneShot(SFX_IDS.ObbyPlacement, 0.2, 1.0, 1.08)
	elseif category == "LaneGrew" then
		playOneShot(SFX_IDS.CourseClear, 0.65, 0.92, 1.05)
		pulseCameraFov(74, 0.28, 3)
	elseif category == "EasterEgg" then
		playOneShot(SFX_IDS.EasterEgg, 0.8, 1.0, 1.06)
		pulseCameraFov(75, 0.25, 3)
	elseif category == "Fail" then
		playOneShot(SFX_IDS.Fail, 0.4, 0.75, 0.85)
		pulseCameraFov(68, 0.16, 2)
	elseif category == "PlaceTap" then
		playOneShot(SFX_IDS.ObbyPlacement, 0.28, 1.15, 1.25)
	elseif category == "PlacePending" then
		playOneShot(SFX_IDS.AnvilHammer, 0.22, 1.08, 1.18)
	elseif category == "PlaceFail" then
		if GameConfig.IsLiveAssetId(SFX_IDS.Fail) then
			playOneShot(SFX_IDS.Fail, 0.42, 0.72, 0.86)
		else
			playOneShot(SFX_IDS.ObbyPlacement, 0.32, 0.55, 0.68)
		end
		pulseCameraFov(67.5, 0.14, 2)
	elseif category == "ObbyPlacement" then
		playOneShot(SFX_IDS.ObbyPlacement, 0.62, 0.96, 1.05)
		task.delay(0.04, function()
			playOneShot(SFX_IDS.AnvilHammer, 0.38, 0.92, 1.04)
		end)
		pulseCameraFov(72.5, 0.14, 2)
	elseif category == "CraftTap" then
		playOneShot(SFX_IDS.AnvilHammer, 0.25, 1.1, 1.2)
	elseif category == "CraftPending" then
		playOneShot(SFX_IDS.ObbyPlacement, 0.22, 0.95, 1.05)
	elseif category == "CraftFail" then
		playOneShot(SFX_IDS.Fail, 0.35, 0.75, 0.88)
	elseif category == "CraftSuccess" then
		playOneShot(SFX_IDS.AnvilHammer, 0.6, 0.95, 1.05)
		task.delay(0.06, function()
			playOneShot(SFX_IDS.MutationChime, 0.4, 1.0, 1.08)
		end)
		pulseCameraFov(74, 0.2, 3)
	elseif category == "TrainRep" then
		playOneShot(SFX_IDS.AnvilHammer, 0.28, 1.05, 1.15)
	elseif category == "TrainMilestone" then
		playOneShot(SFX_IDS.AnvilHammer, 0.45, 0.95, 1.05)
		playOneShot(SFX_IDS.MutationChime, 0.35, 1.05, 1.12)
		pulseCameraFov(73, 0.18, 3)
	elseif category == "AbilityUnlock" then
		playOneShot(SFX_IDS.CourseClear, 0.55, 1.05, 1.15)
		playOneShot(SFX_IDS.AnvilHammer, 0.4, 0.9, 1.0)
		pulseCameraFov(76, 0.28, 4)
	elseif category == "Bounce" then
		playOneShot(SFX_IDS.BounceSpring, 0.55, 0.95, 1.08)
	elseif category == "Anvil" then
		playOneShot(SFX_IDS.AnvilHammer, 0.55, 0.94, 1.04)
	elseif category == "AbilityJump" then
		-- High Jump — springy lift
		playOneShot(SFX_IDS.BounceSpring, 0.48, 1.08, 1.2)
		pulseCameraFov(74, 0.14, 2)
	elseif category == "AbilityDash" then
		-- Air Dash — electric mechanical zip
		playOneShot(SFX_IDS.ObbyPlacement, 0.42, 1.18, 1.3)
		pulseCameraFov(75, 0.12, 2)
	elseif category == "AbilityPush" then
		-- Heavy Push — forge hammer shove
		playOneShot(SFX_IDS.AnvilHammer, 0.58, 0.85, 0.98)
		pulseCameraFov(73, 0.12, 2)
	elseif category == "AbilityBrace" then
		-- Iron Brace — heavy plate lock
		playOneShot(SFX_IDS.AnvilHammer, 0.5, 0.7, 0.85)
		pulseCameraFov(70, 0.16, 2)
	elseif category == "AbilityPound" then
		-- Ground Pound — impact thud
		if GameConfig.IsLiveAssetId(SFX_IDS.Fail) then
			playOneShot(SFX_IDS.Fail, 0.5, 0.65, 0.8)
		end
		playOneShot(SFX_IDS.AnvilHammer, 0.35, 0.75, 0.9)
		pulseCameraFov(76, 0.18, 2)
	elseif category == "AbilityCling" then
		-- Wall Cling — grip latch
		playOneShot(SFX_IDS.ObbyPlacement, 0.38, 0.8, 0.92)
	elseif category == "AbilityIceGrip" then
		-- Ice Grip — crystal traction (high MineHit + soft spring)
		playOneShot(SFX_IDS.MineHit, 0.35, 1.2, 1.35)
		playOneShot(SFX_IDS.BounceSpring, 0.22, 1.25, 1.35)
	elseif category == "AbilitySecondWind" then
		-- Second Wind — cardio burst
		playOneShot(SFX_IDS.BounceSpring, 0.52, 1.18, 1.3)
		pulseCameraFov(76, 0.14, 2)
	end
end

local function failActiveRun()
	if not inActiveRun then
		return
	end
	inActiveRun = false
	onJuice("Fail")
end

miningFeedback.OnClientEvent:Connect(function(kind: any, _arg1: any, _arg2: any, _arg3: any, arg4: any, _arg5: any)
	-- Hit / Broke juice owned by MiningClient (carries oreType). Mutation chime stays here.
	if kind == "Broke" then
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
	juiceBus.Event:Connect(function(category: any, combo: any, oreHint: any)
		if type(category) == "string" and category ~= "" then
			onJuice(
				category,
				if type(combo) == "number" then combo else nil,
				if type(oreHint) == "string" then oreHint else nil
			)
		end
	end)
end

obbyFeedback.OnClientEvent:Connect(function(kind: any, ...: any)
	local args = { ... }
	if kind == "RunStarted" then
		inActiveRun = true
	elseif kind == "CourseCompleted" or kind == "Trophy" then
		inActiveRun = false
		-- Prefer explicit juice from ObbyClient; fallback for Trophy-only paths
		if kind == "Trophy" then
			onJuice("ClearOwnRoutine")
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
	elseif kind == "VisitorStarted" then
		onJuice("ArchitectVisitStart")
	elseif kind == "VisitorWiped" then
		onJuice("ArchitectWipe")
	elseif kind == "CreatorRoyalty" then
		onJuice("ArchitectGuestClear")
	elseif kind == "NpcRoyalty" then
		onJuice("NpcRoyalty")
	elseif kind == "BountyBeat" then
		onJuice("BountyBeat")
	elseif kind == "BountyPaid" then
		onJuice("BountyPaid")
	elseif kind == "Clear rejected" or (kind == "Info" and type(args[2]) == "string" and string.find(args[2], "Clear rejected", 1, true)) then
		failActiveRun()
	elseif kind == "ResetGates" then
		failActiveRun()
	end
end)

LocalPlayer.CharacterAdded:Connect(function()
	failActiveRun()
end)
