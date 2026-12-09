--!strict
--[[
	Procedural R15 ability poses — no Animation asset uploads required.
	Applies Motor6D / AnimationConstraint Transform offsets after Animate
	via PreSimulation so locomotion still blends underneath.
	Optional GameConfig.Assets.AbilityAnims (or .Anims) rbxassetid:// overrides.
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
	WallCling = {
		Duration = 1.1,
		PeakAt = 0.15,
		Joints = {
			Waist = ang(-5, 0, 0),
			LeftShoulder = ang(-100, 40, -50),
			RightShoulder = ang(-100, -40, 50),
			LeftElbow = ang(-40, 0, 0),
			RightElbow = ang(-40, 0, 0),
			LeftHip = ang(-20, 0, -12),
			RightHip = ang(-20, 0, 12),
			LeftKnee = ang(45, 0, 0),
			RightKnee = ang(45, 0, 0),
		},
	},
}

-- JuiceBus category → pose id
local JUICE_TO_POSE: { [string]: string } = {
	AbilityPush = "HeavyPush",
	AbilityJump = "HighJump",
	AbilityDash = "AirDash",
	AbilitySecondWind = "AirDash",
	AbilityBrace = "Brace",
	AbilityPound = "GroundPound",
	AbilityCling = "WallCling",
}

local activePoseId: string? = nil
local activeStartedAt = 0.0
local activeDuration = 0.0
local activePeakAt = 0.35
local activeJoints: JointMap = {}
local lastPlayAt = 0.0
local lastPlayId: string? = nil

local boundCharacter: Model? = nil
local transformTargets: { [string]: { Kind: string, Inst: Instance } } = {}
local steppedConn: RBXScriptConnection? = nil
local juiceConn: RBXScriptConnection? = nil

local assetTracks: { [string]: AnimationTrack } = {}
local assetTrackChar: Model? = nil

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
	local maps = { assets.AbilityAnims, assets.Anims }
	for _, map in ipairs(maps) do
		if type(map) == "table" then
			local id = map[poseId]
			if type(id) == "string" and GameConfig.IsLiveAssetId(id) then
				return id
			end
		end
	end
	return nil
end

local function playAssetOverride(poseId: string, character: Model): boolean
	local assetId = getAnimAssetId(poseId)
	if not assetId then
		return false
	end
	local hum = character:FindFirstChildOfClass("Humanoid")
	if not hum then
		return false
	end
	local animatorInst = hum:FindFirstChildOfClass("Animator")
	local animator: Animator
	if animatorInst and animatorInst:IsA("Animator") then
		animator = animatorInst
	else
		animator = Instance.new("Animator")
		animator.Parent = hum
	end
	if assetTrackChar ~= character then
		table.clear(assetTracks)
		assetTrackChar = character
	end
	local track = assetTracks[poseId]
	if not track then
		local anim = Instance.new("Animation")
		anim.AnimationId = assetId
		local loaded = animator:LoadAnimation(anim)
		loaded.Priority = Enum.AnimationPriority.Action
		loaded.Looped = poseId == "WallCling"
		assetTracks[poseId] = loaded
		track = loaded
	end
	if track.IsPlaying then
		track:Stop(0.05)
	end
	track:Play(0.08)
	return true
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
					-- Prefer Motor6D if both exist; AnimationConstraint fills gaps
					if transformTargets[wanted] == nil then
						transformTargets[wanted] = { Kind = "AnimationConstraint", Inst = desc }
					end
					break
				end
			end
		end
	end
end

local function ensureStepped()
	if steppedConn then
		return
	end
	steppedConn = RunService.PreSimulation:Connect(function()
		if not activePoseId then
			return
		end
		local character = player.Character
		if not character or character ~= boundCharacter then
			activePoseId = nil
			return
		end
		local elapsed = os.clock() - activeStartedAt
		local alpha = if activeDuration > 0 then elapsed / activeDuration else 1
		if alpha >= 1 then
			activePoseId = nil
			return
		end
		local weight = poseWeight(alpha, activePeakAt)
		if weight <= 0.001 then
			return
		end
		for jointName, peakCf in pairs(activeJoints) do
			local target = transformTargets[jointName]
			if target then
				local offset = CFrame.new():Lerp(peakCf, weight)
				if target.Kind == "Motor6D" and target.Inst:IsA("Motor6D") then
					target.Inst.Transform = target.Inst.Transform * offset
				elseif target.Kind == "AnimationConstraint" and target.Inst:IsA("AnimationConstraint") then
					-- AnimationConstraint.Transform is also written by Animator; layer the same way
					(target.Inst :: any).Transform = (target.Inst :: any).Transform * offset
				end
			end
		end
	end)
end

function AbilityPoseAnimator.Play(poseId: string)
	if type(poseId) ~= "string" or poseId == "" then
		return
	end
	local def = POSES[poseId]
	if not def then
		return
	end
	-- ObbyClient + juiceBus may both fire; ignore same-pose restarts within 80ms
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
	-- Live uploaded anim wins when present
	if playAssetOverride(poseId, character) then
		activePoseId = nil
		return
	end
	if boundCharacter ~= character then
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
	elseif next(transformTargets) == nil then
		cacheTransformTargets(character)
	end
	activePoseId = poseId
	activeStartedAt = os.clock()
	activeDuration = math.max(0.15, def.Duration)
	activePeakAt = def.PeakAt
	activeJoints = def.Joints
	ensureStepped()
end

function AbilityPoseAnimator.PlayFromJuice(category: string)
	local poseId = JUICE_TO_POSE[category]
	if poseId then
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

player.CharacterAdded:Connect(function(character)
	boundCharacter = character
	activePoseId = nil
	table.clear(assetTracks)
	assetTrackChar = nil
	task.defer(function()
		if player.Character == character then
			cacheTransformTargets(character)
		end
	end)
end)

return AbilityPoseAnimator
