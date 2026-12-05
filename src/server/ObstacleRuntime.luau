--!strict
-- Drives interactive obstacle mechanics for placed obby pieces.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Remotes = require(ReplicatedStorage.Shared.Remotes)

local ObstacleRuntime = {}

local feedbackEvent = Remotes.GetEvent("ObbyFeedback")

local function getToucherPlayer(hit: BasePart): Player?
	local model = hit.Parent
	if not model or not model:IsA("Model") then
		return nil
	end
	local hum = model:FindFirstChildOfClass("Humanoid")
	if not hum then
		return nil
	end
	return Players:GetPlayerFromCharacter(model)
end

local function bindLifetime(part: BasePart, onStep: (number) -> ())
	local conn: RBXScriptConnection
	conn = RunService.Heartbeat:Connect(function(dt: number)
		if not part.Parent then
			conn:Disconnect()
			return
		end
		onStep(dt)
	end)
	part.Destroying:Connect(function()
		conn:Disconnect()
	end)
	return conn
end

function ObstacleRuntime.AttachBehavior(part: BasePart, pieceType: string, laneOrigin: CFrame)
	if pieceType == "SweeperBeam" then
		local bar = Instance.new("Part")
		bar.Name = "SweeperBar"
		bar.Size = Vector3.new(14, 1.2, 1.2)
		bar.Color = Color3.fromRGB(255, 72, 92)
		bar.Material = Enum.Material.Neon
		bar.Anchored = true
		bar.CanCollide = true
		bar.CanQuery = false
		bar.Parent = part

		local angle = 0
		bindLifetime(part, function(dt: number)
			angle += dt * 2.4
			bar.CFrame = part.CFrame * CFrame.new(0, 2.2, 0) * CFrame.Angles(0, angle, 0)
		end)

	elseif pieceType == "ConveyorBridge" then
		part.Color = Color3.fromRGB(255, 178, 48)
		part.Material = Enum.Material.DiamondPlate
		local pushDir = part.CFrame.LookVector
		local debounceByUser: { [number]: number } = {}
		part.Touched:Connect(function(hit: BasePart)
			local player = getToucherPlayer(hit)
			if not player then
				return
			end
			local now = os.clock()
			if (debounceByUser[player.UserId] or 0) > now then
				return
			end
			debounceByUser[player.UserId] = now + 0.12
			-- Client-owned HRP: apply conveyor impulse locally
			feedbackEvent:FireClient(player, "ConveyorBoost", pushDir.X, pushDir.Y, pushDir.Z)
		end)

	elseif pieceType == "CollapsingMagma" then
		part.Color = Color3.fromRGB(255, 94, 34)
		part.Material = Enum.Material.CrackedLava
		local cooling = false
		part.Touched:Connect(function(hit: BasePart)
			if cooling then
				return
			end
			if not getToucherPlayer(hit) then
				return
			end
			cooling = true
			task.delay(1.1, function()
				if not part.Parent then
					cooling = false
					return
				end
				part.Transparency = 0.85
				part.CanCollide = false
				task.wait(2.8)
				if part.Parent then
					part.Transparency = 0
					part.CanCollide = true
				end
				cooling = false
			end)
		end)

	elseif pieceType == "WindUpdraft" then
		part.Color = Color3.fromRGB(80, 235, 255)
		part.Material = Enum.Material.ForceField
		local debounceByUser: { [number]: number } = {}
		part.Touched:Connect(function(hit: BasePart)
			local player = getToucherPlayer(hit)
			if not player then
				return
			end
			local now = os.clock()
			if (debounceByUser[player.UserId] or 0) > now then
				return
			end
			debounceByUser[player.UserId] = now + 0.45
			feedbackEvent:FireClient(player, "WindUpdraft")
		end)

	elseif pieceType == "GlacierSlalom" then
		part.Color = Color3.fromRGB(145, 232, 255)
		part.Material = Enum.Material.Ice
		part.CustomPhysicalProperties = PhysicalProperties.new(0.05, 0.01, 0.1, 1, 1)

	elseif pieceType == "GravityInverter" then
		-- Never mutate Workspace.Gravity (global). Invert locally on the client for a short window.
		part.Color = Color3.fromRGB(178, 82, 255)
		part.Material = Enum.Material.Neon
		local debounceByUser: { [number]: number } = {}
		part.Touched:Connect(function(hit: BasePart)
			local player = getToucherPlayer(hit)
			if not player then
				return
			end
			local now = os.clock()
			if (debounceByUser[player.UserId] or 0) > now then
				return
			end
			debounceByUser[player.UserId] = now + 3.6
			feedbackEvent:FireClient(player, "GravityInvert", 3.5)
		end)

	elseif pieceType == "IllusionSplitBridge" then
		part.Transparency = 0.7
		part.CanCollide = false

		local leftPlank = Instance.new("Part")
		leftPlank.Name = "SplitLeft"
		leftPlank.Size = Vector3.new(4.5, 1, 10)
		leftPlank.CFrame = part.CFrame * CFrame.new(-3.2, 0, 0)
		leftPlank.Color = Color3.fromRGB(92, 224, 188)
		leftPlank.Material = Enum.Material.SmoothPlastic
		leftPlank.Anchored = true
		leftPlank.Parent = part

		local rightPlank = Instance.new("Part")
		rightPlank.Name = "SplitRight"
		rightPlank.Size = Vector3.new(4.5, 1, 10)
		rightPlank.CFrame = part.CFrame * CFrame.new(3.2, 0, 0)
		rightPlank.Color = Color3.fromRGB(92, 224, 188)
		rightPlank.Material = Enum.Material.SmoothPlastic
		rightPlank.Anchored = true
		rightPlank.Parent = part

		local trapRight = (math.floor(laneOrigin.Position.X + part.Position.Z) % 2) == 0
		local trapPart = if trapRight then rightPlank else leftPlank
		local collapsing = false
		trapPart.Touched:Connect(function(hit: BasePart)
			if collapsing or not getToucherPlayer(hit) then
				return
			end
			collapsing = true
			trapPart.Transparency = 0.85
			trapPart.CanCollide = false
			task.delay(2.5, function()
				if trapPart.Parent then
					trapPart.Transparency = 0
					trapPart.CanCollide = true
				end
				collapsing = false
			end)
		end)

	elseif pieceType == "WraparoundWall" then
		part.Color = Color3.fromRGB(80, 90, 110)
		part.Material = Enum.Material.Slate

	elseif pieceType == "HeadhitterArch" then
		part.Color = Color3.fromRGB(210, 180, 120)
		part.Material = Enum.Material.Wood
		-- Low clearance arch: shrink vertical gap via a top beam
		local lintel = Instance.new("Part")
		lintel.Name = "ArchLintel"
		lintel.Size = Vector3.new(part.Size.X, 1.2, part.Size.Z)
		lintel.CFrame = part.CFrame * CFrame.new(0, part.Size.Y * 0.35, 0)
		lintel.Color = part.Color
		lintel.Material = part.Material
		lintel.Anchored = true
		lintel.CanCollide = true
		lintel.Parent = part
	end
end

return ObstacleRuntime
