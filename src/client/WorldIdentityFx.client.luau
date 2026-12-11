--!strict
--[[
	Sprint 02A — client-local cosmetic motion for World Identity landmarks.
	No server Heartbeat; driven by attributes from WorldIdentityBuilder.
]]

local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

type PulseEntry = { part: BasePart, baseBright: number }
type SpinEntry = { part: BasePart, origin: CFrame, speed: number }
type HammerEntry = { rig: Model, origin: CFrame }

local pulseEntries: { PulseEntry } = {}
local spinEntries: { SpinEntry } = {}
local hammerEntries: { HammerEntry } = {}
local tracked: { [Instance]: boolean } = {}

local function trackPart(part: BasePart)
	if tracked[part] then
		return
	end
	tracked[part] = true

	local pulse = part:GetAttribute("FxPulse")
	if type(pulse) == "string" then
		local light = part:FindFirstChildOfClass("PointLight")
		table.insert(pulseEntries, {
			part = part,
			baseBright = if light then light.Brightness else 1,
		})
	end

	local spin = part:GetAttribute("FxSpin")
	if type(spin) == "string" then
		table.insert(spinEntries, {
			part = part,
			origin = part.CFrame,
			speed = if spin == "GearFast" then 0.9 else 0.35,
		})
	end

	if part:GetAttribute("FxSpark") == true then
		local emitter = Instance.new("ParticleEmitter")
		emitter.Name = "IdentitySpark"
		emitter.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		emitter.Rate = 2.5
		emitter.Lifetime = NumberRange.new(0.2, 0.5)
		emitter.Speed = NumberRange.new(0.8, 2.5)
		emitter.SpreadAngle = Vector2.new(35, 35)
		emitter.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.12),
			NumberSequenceKeypoint.new(1, 0),
		})
		emitter.Color = ColorSequence.new(Color3.fromRGB(255, 170, 60), Color3.fromRGB(255, 80, 30))
		emitter.LightEmission = 0.55
		emitter.Enabled = true
		emitter.Parent = part
	end
end

local function trackHammerRig(rig: Model)
	if tracked[rig] then
		return
	end
	tracked[rig] = true
	local pivot = rig.PrimaryPart or rig:FindFirstChild("HammerPivot")
	if pivot and pivot:IsA("BasePart") then
		table.insert(hammerEntries, { rig = rig, origin = pivot.CFrame })
	end
end

local function scan(root: Instance)
	if root:IsA("Model") and root:GetAttribute("FxHammerRig") == true then
		trackHammerRig(root)
	end
	for _, d in ipairs(root:GetDescendants()) do
		if d:IsA("BasePart") then
			trackPart(d)
		elseif d:IsA("Model") and d:GetAttribute("FxHammerRig") == true then
			trackHammerRig(d)
		end
	end
end

for _, inst in ipairs(CollectionService:GetTagged("WorldIdentityLandmark")) do
	scan(inst)
end
CollectionService:GetInstanceAddedSignal("WorldIdentityLandmark"):Connect(scan)

Workspace.DescendantAdded:Connect(function(inst)
	if inst:IsA("BasePart") then
		task.defer(function()
			if inst.Parent then
				trackPart(inst)
			end
		end)
	elseif inst:IsA("Model") and (inst:GetAttribute("FxHammerRig") == true or inst.Name == "GrandForge" or inst.Name == "ArenaDress" or inst.Name == "ResourceDress") then
		task.defer(function()
			if inst.Parent then
				scan(inst)
			end
		end)
	elseif inst.Name == "ArenaDress" or inst.Name == "ResourceDress" or inst.Name == "GrandForge" then
		task.defer(function()
			if inst.Parent then
				scan(inst)
			end
		end)
	end
end)

task.delay(1.25, function()
	scan(Workspace)
end)
task.delay(3.5, function()
	scan(Workspace)
end)

local t0 = os.clock()
RunService.RenderStepped:Connect(function()
	local t = os.clock() - t0

	for _, entry in ipairs(pulseEntries) do
		local part = entry.part
		if part.Parent then
			local light = part:FindFirstChildOfClass("PointLight")
			if light then
				light.Brightness = entry.baseBright * (0.72 + 0.28 * math.sin(t * 2.15 + part.Position.X * 0.04))
			end
			if part.Material == Enum.Material.Neon then
				local kind = tostring(part:GetAttribute("FxPulse") or "")
				local speed = if kind == "Resource" then 1.5 elseif kind == "Furnace" then 2.6 else 2.0
				part.Transparency = math.clamp(0.12 + 0.18 * (0.5 + 0.5 * math.sin(t * speed)), 0.05, 0.6)
			end
		end
	end

	for _, entry in ipairs(spinEntries) do
		if entry.part.Parent then
			entry.part.CFrame = entry.origin * CFrame.Angles(0, t * entry.speed * math.pi * 2, 0)
		end
	end

	for _, entry in ipairs(hammerEntries) do
		if entry.rig.Parent then
			local swing = math.sin(t * 1.1) * math.rad(26)
			entry.rig:PivotTo(entry.origin * CFrame.Angles(0, 0, swing))
		end
	end
end)
