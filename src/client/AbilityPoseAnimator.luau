--!strict
--[[
	Procedural R15 ability poses — no Animation asset uploads required.
	Applies Motor6D / AnimationConstraint Transform offsets after Animate
	via PreSimulation so locomotion still blends underneath.
	Optional GameConfig.Assets.AbilityAnims / Anims rbxassetid:// overrides.
	Loopable poses: startLoop("WallCling") / stopLoop("WallCling").
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)

local AbilityPoseAnimator = {}

local player = Players.LocalPlayer

type JointMap = { [string]: CFrame }
type PoseDef = {
	Duration: number,
	PeakAt: number,
	Joints: JointMap,
	Loopable: boolean?,
	BreatheHz: number?,
	BreatheAmount: number?,
}

local JOINT_NAMES = {
	"Root",
	"Waist",
	"Neck",
	"LeftShoulder",
	"RightShoulder",
	"LeftElbow",
	"RightElbow",
	"LeftWrist",
	"RightWrist",
	"LeftHip",
	"RightHip",
	"LeftKnee",
	"RightKnee",
	"LeftAnkle",
	"RightAnkle",
}

local function ang(rx: number, ry: number, rz: number): CFrame
	return CFrame.Angles(math.rad(rx), math.rad(ry), math.rad(rz))
end

local POSES: { [string]: PoseDef } = {
	HeavyPush = {
		Duration = 0.4,
		PeakAt = 0.38,
		Joints = {
			Waist = ang(12, 0, 0),
			Neck = ang(-6, 0, 0),
			LeftShoulder = ang(-55, 25, -20),
			RightShoulder = ang(-60, -20, 25),
			LeftElbow = ang(-35, 0, 0),
			RightElbow = ang(-40, 0, 0),
			LeftHip = ang(8, 0, -4),
			RightHip = ang(8, 0, 4),
		},
	},
	HighJump = {
		Duration = 0.35,
		PeakAt = 0.32,
		Joints = {
			Waist = ang(-8, 0, 0),
			LeftShoulder = ang(-120, 15, -10),
			RightShoulder = ang(-120, -15, 10),
			LeftElbow = ang(-20, 0, 0),
			RightElbow = ang(-20, 0, 0),
			LeftHip = ang(-55, 0, -6),
			RightHip = ang(-55, 0, 6),
			LeftKnee = ang(70, 0, 0),
			RightKnee = ang(70, 0, 0),
		},
	},
	AirDash = {
		Duration = 0.3,
		PeakAt = 0.4,
		Joints = {
			Waist = ang(28, 0, 0),
			Neck = ang(-10, 0, 0),
			LeftShoulder = ang(-25, 35, -55),
			RightShoulder = ang(-25, -35, 55),
			LeftElbow = ang(-15, 0, 0),
			RightElbow = ang(-15, 0, 0),
			LeftHip = ang(20, 0, -8),
			RightHip = ang(-10, 0, 8),
			LeftKnee = ang(25, 0, 0),
			RightKnee = ang(15, 0, 0),
		},
	},
	GroundPound = {
		Duration = 0.5,
		PeakAt = 0.45,
		Joints = {
			Waist = ang(35, 0, 0),
			Neck = ang(12, 0, 0),
			LeftShoulder = ang(-90, 10, -35),
			RightShoulder = ang(-95, -10, 35),
			LeftElbow = ang(-55, 0, 0),
			RightElbow = ang(-60, 0, 0),
			LeftHip = ang(-70, 0, -8),
			RightHip = ang(-70, 0, 8),
			LeftKnee = ang(95, 0, 0),
			RightKnee = ang(95, 0, 0),
		},
	},
	Brace = {
		Duration = 0.45,
		PeakAt = 0.4,
		Joints = {
			Waist = ang(6, 0, 0),
			Neck = ang(-4, 0, 0),
			LeftShoulder = ang(-70, 55, -70),
			RightShoulder = ang(-70, -55, 70),
			LeftElbow = ang(-95, 0, 25),
			RightElbow = ang(-95, 0, -25),
			LeftHip = ang(12, 0, -10),
			RightHip = ang(12, 0, 10),
			LeftKnee = ang(18, 0, 0),
			RightKnee = ang(18, 0, 0),
		},
	},
	-- Asymmetric climb: right arm/leg high reach, left low brace + wall-pressed torso
	WallCling = {
		Duration = 0.28, -- blend-in only when looping
		PeakAt = 1,
		Loopable = true,
		BreatheHz = 1.35,
		BreatheAmount = 0.08,
		Joints = {
			Waist = ang(-8, 12, -6),
			Neck = ang(6, -8, 0),
			RightShoulder = ang(-125, -35, 55),
			RightElbow = ang(-55, 0, -15),
			LeftShoulder = ang(-70, 45, -35),
			LeftElbow = ang(-85, 0, 20),
			RightHip = ang(-55, 8, 18),
			RightKnee = ang(35, 0, 0),
			LeftHip = ang(-15, -10, -22),
			LeftKnee = ang(75, 0, 0),
		},
	},
}

-- JuiceBus category → pose id (WallCling uses startLoop via Play)
local JUICE_TO_POSE: { [string]: string } = {
	AbilityPush = "HeavyPush",
	AbilityJump = "HighJump",
	AbilityDash = "AirDash",
	AbilitySecondWind = "AirDash",
	AbilityBrace = "Brace",
	AbilityPound = "GroundPound",
	AbilityCling = "WallCling",
}

-- Pose id → AbilityAnims keys and optional Anims.Anim* paste slots from RblxaiQueue.
local ALIAS_ANIM_KEYS: { [string]: { string } } = {
	HeavyPush = { "HeavyPush", "AnimHeavyPush" },
	HighJump = { "HighJump", "AnimHighJump" },
	AirDash = { "AirDash", "AnimAirDash" },
	GroundPound = { "GroundPound", "AnimGroundPound" },
	Brace = { "Brace", "AnimBrace" },
	WallCling = { "WallCling", "AnimWallCling" },
}

local activePoseId: string? = nil
local activeStartedAt = 0.0
local activeDuration = 0.0
local activePeakAt = 0.35
local activeJoints: JointMap = {}
local lastPlayAt = 0.0
local lastPlayId: string? = nil

local loopPoseId: string? = nil
local loopStartedAt = 0.0
local loopBlendIn = 0.28
local loopJoints: JointMap = {}
local loopBreatheHz = 1.35
local loopBreatheAmount = 0.08
local loopFadeOutUntil = 0.0
local loopFadeFromWeight = 1.0
local LOOP_FADE_SEC = 0.18

local boundCharacter: Model? = nil
local transformTargets: { [string]: { Kind: string, Inst: Instance } } = {}
local steppedConn: RBXScriptConnection? = nil
local juiceConn: RBXScriptConnection? = nil

local assetTracks: { [string]: AnimationTrack } = {}
local assetTrackChar: Model? = nil
local loopAssetTrack: AnimationTrack? = nil

local function smoothstep(t: number): number
	local x = math.clamp(t, 0, 1)
	return x * x * (3 - 2 * x)
end

local function poseWeight(alpha: number, peakAt: number): number
	local peak = math.clamp(peakAt, 0.08, 0.9)
	local w: number
	if alpha <= peak then
		w = smoothstep(alpha / peak)
	else
		w = smoothstep(1 - (alpha - peak) / math.max(0.001, 1 - peak))
	end
	return w
end

local function getAnimAssetId(poseId: string): string?
	local assets = if type(GameConfig.Assets) == "table" then GameConfig.Assets else nil
	if not assets then
		return nil
	end
	local keys = ALIAS_ANIM_KEYS[poseId] or { poseId }
	local maps = { assets.AbilityAnims, assets.Anims }
	for _, map in ipairs(maps) do
		if type(map) == "table" then
			for _, key in ipairs(keys) do
				local id = map[key]
				if type(id) == "string" and GameConfig.IsLiveAssetId(id) then
					return id
				end
			end
		end
	end
	return nil
end

local function getAnimator(character: Model): Animator?
	local hum = character:FindFirstChildOfClass("Humanoid")
	if not hum then
		return nil
	end
	local animatorInst = hum:FindFirstChildOfClass("Animator")
	if animatorInst and animatorInst:IsA("Animator") then
		return animatorInst
	end
	local created = Instance.new("Animator")
	created.Parent = hum
	return created
end

local function playAssetOverride(poseId: string, character: Model, looped: boolean): boolean
	local assetId = getAnimAssetId(poseId)
	if not assetId then
		return false
	end
	local animator = getAnimator(character)
	if not animator then
		return false
	end
	if assetTrackChar ~= character then
		table.clear(assetTracks)
		assetTrackChar = character
		loopAssetTrack = nil
	end
	local track = assetTracks[poseId]
	if not track then
		local anim = Instance.new("Animation")
		anim.AnimationId = assetId
		local loaded = animator:LoadAnimation(anim)
		loaded.Priority = Enum.AnimationPriority.Action
		loaded.Looped = looped
		assetTracks[poseId] = loaded
		track = loaded
	else
		track.Looped = looped
	end
	if track.IsPlaying then
		track:Stop(0.05)
	end
	track:Play(0.1)
	if looped then
		loopAssetTrack = track
	end
	return true
end

local function stopAssetLoop()
	if loopAssetTrack and loopAssetTrack.IsPlaying then
		loopAssetTrack:Stop(0.12)
	end
	loopAssetTrack = nil
end

local function cacheTransformTargets(character: Model)
	table.clear(transformTargets)
	for _, desc in ipairs(character:GetDescendants()) do
		if desc:IsA("Motor6D") then
			local name = desc.Name
			for _, wanted in ipairs(JOINT_NAMES) do
				if name == wanted then
					transformTargets[wanted] = { Kind = "Motor6D", Inst = desc }
					break
				end
			end
		elseif desc:IsA("AnimationConstraint") then
			local name = desc.Name
			for _, wanted in ipairs(JOINT_NAMES) do
				if name == wanted then
					if transformTargets[wanted] == nil then
						transformTargets[wanted] = { Kind = "AnimationConstraint", Inst = desc }
					end
					break
				end
			end
		end
	end
end

local function bindCharacter(character: Model)
	if boundCharacter == character and next(transformTargets) ~= nil then
		return
	end
	boundCharacter = character
	cacheTransformTargets(character)
	character.DescendantAdded:Connect(function(desc)
		if character ~= boundCharacter then
			return
		end
		if desc:IsA("Motor6D") or desc:IsA("AnimationConstraint") then
			cacheTransformTargets(character)
		end
	end)
end

local function applyJointOffsets(joints: JointMap, weight: number, breathe: number)
	if weight <= 0.001 then
		return
	end
	local breatheScale = 1 + breathe
	for jointName, peakCf in pairs(joints) do
		local target = transformTargets[jointName]
		if target then
			local scaled = CFrame.new():Lerp(peakCf, weight * breatheScale)
			if target.Kind == "Motor6D" and target.Inst:IsA("Motor6D") then
				target.Inst.Transform = target.Inst.Transform * scaled
			elseif target.Kind == "AnimationConstraint" and target.Inst:IsA("AnimationConstraint") then
				(target.Inst :: any).Transform = (target.Inst :: any).Transform * scaled
			end
		end
	end
end

local function ensureStepped()
	if steppedConn then
		return
	end
	steppedConn = RunService.PreSimulation:Connect(function()
		local character = player.Character
		if not character or character ~= boundCharacter then
			activePoseId = nil
			loopPoseId = nil
			return
		end

		-- One-shot burst
		if activePoseId then
			local elapsed = os.clock() - activeStartedAt
			local alpha = if activeDuration > 0 then elapsed / activeDuration else 1
			if alpha >= 1 then
				activePoseId = nil
			else
				local weight = poseWeight(alpha, activePeakAt)
				applyJointOffsets(activeJoints, weight, 0)
			end
		end

		-- Loop (WallCling) + optional fade-out
		local now = os.clock()
		if loopPoseId then
			local blend = smoothstep(math.clamp((now - loopStartedAt) / math.max(0.05, loopBlendIn), 0, 1))
			local breathe = math.sin(now * loopBreatheHz * math.pi * 2) * loopBreatheAmount
			applyJointOffsets(loopJoints, blend, breathe)
		elseif loopFadeOutUntil > now then
			local t = 1 - (loopFadeOutUntil - now) / LOOP_FADE_SEC
			local weight = loopFadeFromWeight * (1 - smoothstep(t))
			local breathe = math.sin(now * loopBreatheHz * math.pi * 2) * loopBreatheAmount * weight
			applyJointOffsets(loopJoints, weight, breathe)
		end
	end)
end

local function beginProceduralOneShot(poseId: string, def: PoseDef, character: Model)
	bindCharacter(character)
	-- One-shots cancel loops so locomotion isn't stuck in cling
	if loopPoseId then
		AbilityPoseAnimator.StopLoop(loopPoseId)
	end
	activePoseId = poseId
	activeStartedAt = os.clock()
	activeDuration = math.max(0.15, def.Duration)
	activePeakAt = def.PeakAt
	activeJoints = def.Joints
	ensureStepped()
end

function AbilityPoseAnimator.StartLoop(poseId: string)
	if type(poseId) ~= "string" or poseId == "" then
		return
	end
	local def = POSES[poseId]
	if not def or def.Loopable ~= true then
		return
	end
	local character = player.Character
	if not character then
		return
	end
	-- Live uploaded loop anim wins when present
	if playAssetOverride(poseId, character, true) then
		loopPoseId = poseId
		activePoseId = nil
		loopFadeOutUntil = 0
		return
	end
	bindCharacter(character)
	activePoseId = nil
	loopPoseId = poseId
	loopStartedAt = os.clock()
	loopBlendIn = math.max(0.12, def.Duration)
	loopJoints = def.Joints
	loopBreatheHz = tonumber(def.BreatheHz) or 1.35
	loopBreatheAmount = tonumber(def.BreatheAmount) or 0.08
	loopFadeOutUntil = 0
	ensureStepped()
end

function AbilityPoseAnimator.StopLoop(poseId: string?)
	if poseId ~= nil and type(poseId) == "string" and loopPoseId ~= nil and loopPoseId ~= poseId then
		return
	end
	if loopAssetTrack then
		stopAssetLoop()
		loopPoseId = nil
		loopFadeOutUntil = 0
		return
	end
	if loopPoseId == nil and loopFadeOutUntil <= os.clock() then
		return
	end
	local now = os.clock()
	local blend = if loopPoseId
		then smoothstep(math.clamp((now - loopStartedAt) / math.max(0.05, loopBlendIn), 0, 1))
		else loopFadeFromWeight
	loopFadeFromWeight = blend
	loopFadeOutUntil = now + LOOP_FADE_SEC
	loopPoseId = nil
	ensureStepped()
end

function AbilityPoseAnimator.IsLooping(poseId: string?): boolean
	if type(poseId) == "string" then
		return loopPoseId == poseId
	end
	return loopPoseId ~= nil
end

function AbilityPoseAnimator.Play(poseId: string)
	if type(poseId) ~= "string" or poseId == "" then
		return
	end
	local def = POSES[poseId]
	if not def then
		return
	end
	if def.Loopable == true then
		AbilityPoseAnimator.StartLoop(poseId)
		return
	end
	local now = os.clock()
	if lastPlayId == poseId and (now - lastPlayAt) < 0.08 then
		return
	end
	lastPlayId = poseId
	lastPlayAt = now
	local character = player.Character
	if not character then
		return
	end
	if playAssetOverride(poseId, character, false) then
		activePoseId = nil
		return
	end
	beginProceduralOneShot(poseId, def, character)
end

function AbilityPoseAnimator.PlayFromJuice(category: string)
	local poseId = JUICE_TO_POSE[category]
	if not poseId then
		return
	end
	local def = POSES[poseId]
	if def and def.Loopable == true then
		AbilityPoseAnimator.StartLoop(poseId)
	else
		AbilityPoseAnimator.Play(poseId)
	end
end

function AbilityPoseAnimator.BindJuiceBus(juiceBus: BindableEvent)
	if juiceConn then
		juiceConn:Disconnect()
		juiceConn = nil
	end
	juiceConn = juiceBus.Event:Connect(function(category: any)
		if type(category) == "string" then
			AbilityPoseAnimator.PlayFromJuice(category)
		end
	end)
end

-- Lowercase aliases matching the user-facing API
AbilityPoseAnimator.startLoop = AbilityPoseAnimator.StartLoop
AbilityPoseAnimator.stopLoop = AbilityPoseAnimator.StopLoop

player.CharacterAdded:Connect(function(character)
	boundCharacter = character
	activePoseId = nil
	loopPoseId = nil
	loopFadeOutUntil = 0
	stopAssetLoop()
	table.clear(assetTracks)
	assetTrackChar = nil
	task.defer(function()
		if player.Character == character then
			cacheTransformTargets(character)
		end
	end)
end)

return AbilityPoseAnimator
