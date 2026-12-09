--!strict
-- Drives interactive obstacle mechanics plus visual skins, prints & VFX.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

local ObstacleRuntime = {}

local feedbackEvent = Remotes.GetEvent("ObbyFeedback")

local function getToucherPlayer(hit: BasePart): Player?
	local model = hit:FindFirstAncestorOfClass("Model")
	if not model then
		return nil
	end
	local hum = model:FindFirstChildOfClass("Humanoid")
	if not hum then
		return nil
	end
	return Players:GetPlayerFromCharacter(model)
end

local function bindHeartbeat(part: BasePart, onStep: (number) -> ())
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

local function hasActiveMutation(mutation: string?): boolean
	return type(mutation) == "string" and mutation ~= "" and mutation ~= "Standard"
end

local function normalizeMutationKey(mutation: string?): string?
	if not hasActiveMutation(mutation) then
		return nil
	end
	local key = mutation :: string
	if key == "Crystal" or key == "Prismatic" then
		return "Prismatic"
	end
	if key == "Void" or key == "VoidTouched" then
		return "VoidTouched"
	end
	return key
end

local function addNeonEdgeTrim(part: BasePart, trimColor: Color3)
	local existing = part:FindFirstChild("EdgeHighlight")
	if existing then
		existing:Destroy()
	end
	local selection = Instance.new("SelectionBox")
	selection.Name = "EdgeHighlight"
	selection.Adornee = part
	selection.Color3 = trimColor
	selection.LineThickness = 0.035
	selection.SurfaceTransparency = 1
	selection.Parent = part
end

local function clearNamedChild(part: BasePart, childName: string)
	local existing = part:FindFirstChild(childName)
	if existing then
		existing:Destroy()
	end
end

function ObstacleRuntime.ApplyVisualSkin(part: BasePart, mutation: string?, isVip: boolean?)
	local mutationKey = normalizeMutationKey(mutation)

	if isVip then
		local vipTheme = GameConfig.GetBlockTheme("VIPArchitect")
		part.Material = vipTheme.Material or Enum.Material.Marble
		part.Color = Color3.fromRGB(248, 242, 226)
		local trimColor = if vipTheme.TrimColor then vipTheme.TrimColor else Color3.fromRGB(255, 204, 64)
		addNeonEdgeTrim(part, trimColor)
	end

	if mutationKey == "Molten" then
		clearNamedChild(part, "MoltenEmbers")
		part.Material = Enum.Material.CrackedLava
		part.Color = Color3.fromRGB(255, 96, 32)
		addNeonEdgeTrim(part, Color3.fromRGB(255, 145, 48))

		local embers = Instance.new("ParticleEmitter")
		embers.Name = "MoltenEmbers"
		embers.Color = ColorSequence.new(Color3.fromRGB(255, 170, 48), Color3.fromRGB(255, 64, 24))
		embers.Size = NumberSequence.new(0.25, 0)
		embers.Lifetime = NumberRange.new(0.8, 1.5)
		embers.Rate = 14
		embers.Speed = NumberRange.new(2, 5)
		embers.Parent = part

	elseif mutationKey == "Prismatic" then
		clearNamedChild(part, "PrismaticSparkles")
		part.Material = Enum.Material.Glass
		part.Reflectance = 0.25
		local sparkles = Instance.new("Sparkles")
		sparkles.Name = "PrismaticSparkles"
		sparkles.SparkleColor = Color3.fromRGB(140, 245, 255)
		sparkles.Parent = part

		local hue = 0
		bindHeartbeat(part, function(dt: number)
			hue = (hue + dt * 0.25) % 1
			part.Color = Color3.fromHSV(hue, 0.72, 1)
		end)

	elseif mutationKey == "VoidTouched" then
		clearNamedChild(part, "VoidAura")
		part.Material = Enum.Material.Neon
		part.Color = Color3.fromRGB(26, 14, 48)
		addNeonEdgeTrim(part, Color3.fromRGB(186, 82, 255))

		local aura = Instance.new("ParticleEmitter")
		aura.Name = "VoidAura"
		aura.Color = ColorSequence.new(Color3.fromRGB(178, 72, 255), Color3.fromRGB(48, 16, 88))
		aura.Size = NumberSequence.new(0.4, 0)
		aura.Lifetime = NumberRange.new(0.9, 1.6)
		aura.Rate = 16
		aura.Speed = NumberRange.new(1, 3)
		aura.Parent = part
	end
end

function ObstacleRuntime.AttachBehavior(
	part: BasePart,
	pieceType: string,
	laneOrigin: CFrame,
	mutation: string?,
	isVip: boolean?,
	onCheckpointTouched: ((Player) -> ())?
)
	ObstacleRuntime.ApplyVisualSkin(part, mutation, isVip)
	local mutated = hasActiveMutation(mutation)

	if pieceType == "SweeperBeam" then
		local bar = Instance.new("Part")
		bar.Name = "SweeperBar"
		bar.Size = Vector3.new(14, 1.2, 1.2)
		bar.Color = Color3.fromRGB(255, 72, 92)
		bar.Material = Enum.Material.Neon
		bar.Anchored = true
		-- Touch knockback (not physics fling) so Iron Brace can negate it
		bar.CanCollide = false
		bar.CanTouch = true
		bar.CanQuery = false
		bar.Parent = part

		local a0 = Instance.new("Attachment")
		a0.Position = Vector3.new(6.8, 0.5, 0)
		a0.Parent = bar
		local a1 = Instance.new("Attachment")
		a1.Position = Vector3.new(6.8, -0.5, 0)
		a1.Parent = bar

		local trail = Instance.new("Trail")
		trail.Attachment0 = a0
		trail.Attachment1 = a1
		trail.Color = ColorSequence.new(Color3.fromRGB(255, 88, 112), Color3.fromRGB(255, 200, 92))
		trail.Lifetime = 0.35
		trail.Transparency = NumberSequence.new(0.2, 1)
		trail.Parent = bar

		local angle = 0
		local knockDebounce: { [number]: number } = {}
		bindHeartbeat(part, function(dt: number)
			angle += dt * 2.4
			bar.CFrame = part.CFrame * CFrame.new(0, 2.2, 0) * CFrame.Angles(0, angle, 0)
		end)
		bar.Touched:Connect(function(hit: BasePart)
			local player = getToucherPlayer(hit)
			if not player then
				return
			end
			local now = os.clock()
			if (knockDebounce[player.UserId] or 0) > now then
				return
			end
			knockDebounce[player.UserId] = now + 0.35
			local braceUntil = tonumber(player:GetAttribute("BraceUntil")) or 0
			if workspace:GetServerTimeNow() < braceUntil then
				feedbackEvent:FireClient(player, "BraceHold")
				return
			end
			local push = bar.CFrame.RightVector
			feedbackEvent:FireClient(player, "SweeperKnock", push.X, push.Y, push.Z)
		end)

	elseif pieceType == "ConveyorBridge" then
		if not mutated then
			part.Color = Color3.fromRGB(255, 178, 48)
			part.Material = Enum.Material.DiamondPlate
		end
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
		if not mutated then
			part.Color = Color3.fromRGB(255, 94, 34)
			part.Material = Enum.Material.CrackedLava
		end
		local cooling = false
		part.Touched:Connect(function(hit: BasePart)
			if cooling or not getToucherPlayer(hit) then
				return
			end
			-- Ground Pound temper window: plate stays solid
			local temperedUntil = tonumber(part:GetAttribute("TemperedUntil")) or 0
			if workspace:GetServerTimeNow() < temperedUntil then
				return
			end
			cooling = true
			TweenService:Create(part, TweenInfo.new(1.0), { Transparency = 0.65 }):Play()
			task.delay(1.1, function()
				if not part.Parent then
					cooling = false
					return
				end
				-- Ground Pound may temper mid-fade; abort collapse while tempered
				local temperedNow = tonumber(part:GetAttribute("TemperedUntil")) or 0
				if workspace:GetServerTimeNow() < temperedNow then
					part.Transparency = 0
					part.CanCollide = true
					cooling = false
					return
				end
				part.Transparency = 0.9
				part.CanCollide = false
				task.wait(2.8)
				if part.Parent then
					-- Always restore solid; TemperedUntil still blocks the next collapse start
					part.Transparency = 0
					part.CanCollide = true
				end
				cooling = false
			end)
		end)

	elseif pieceType == "WindUpdraft" then
		if not mutated then
			part.Color = Color3.fromRGB(80, 235, 255)
			part.Material = Enum.Material.ForceField
		end
		clearNamedChild(part, "WindVfx")
		local windVfx = Instance.new("ParticleEmitter")
		windVfx.Name = "WindVfx"
		windVfx.Color = ColorSequence.new(Color3.fromRGB(160, 248, 255))
		windVfx.Size = NumberSequence.new(0.3, 0.05)
		windVfx.Lifetime = NumberRange.new(0.6, 1.1)
		windVfx.Rate = 24
		windVfx.Speed = NumberRange.new(18, 28)
		windVfx.Parent = part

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
		if not mutated then
			part.Color = Color3.fromRGB(145, 232, 255)
			part.Material = Enum.Material.Ice
		end
		-- Ultra-slick by default; Ice Grip runners apply local traction on the client
		part.CustomPhysicalProperties = PhysicalProperties.new(0.05, 0.01, 0.1, 1, 1)
		part:SetAttribute("ObstacleType", "GlacierSlalom")
		part:SetAttribute("RequiresIceGrip", true)

	elseif pieceType == "GravityInverter" then
		-- Never mutate Workspace.Gravity. Invert locally on the client for a short window.
		if not mutated then
			part.Color = Color3.fromRGB(178, 82, 255)
			part.Material = Enum.Material.Neon
		end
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
			local braceUntil = tonumber(player:GetAttribute("BraceUntil")) or 0
			if workspace:GetServerTimeNow() < braceUntil then
				feedbackEvent:FireClient(player, "BraceHold")
				return
			end
			feedbackEvent:FireClient(player, "GravityInvert", 3.5)
		end)

	elseif pieceType == "IllusionSplitBridge" then
		part.Transparency = 0.75
		part.CanCollide = false
		part.CanTouch = false

		local function makePlank(name: string, xOffset: number): Part
			local plank = Instance.new("Part")
			plank.Name = name
			plank.Size = Vector3.new(4.5, 1, 10)
			plank.CFrame = part.CFrame * CFrame.new(xOffset, 0, 0)
			plank.Color = Color3.fromRGB(92, 224, 188)
			plank.Material = Enum.Material.SmoothPlastic
			plank.Anchored = true
			plank.Parent = part
			ObstacleRuntime.ApplyVisualSkin(plank, mutation, isVip)
			plank.Touched:Connect(function(hit: BasePart)
				local player = getToucherPlayer(hit)
				if player and onCheckpointTouched then
					onCheckpointTouched(player)
				end
			end)
			return plank
		end

		local leftPlank = makePlank("SplitLeft", -3.2)
		local rightPlank = makePlank("SplitRight", 3.2)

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
		if not mutated then
			part.Color = Color3.fromRGB(80, 90, 110)
			part.Material = Enum.Material.Slate
		end
		-- Client WallCling prefers ClingSurface hits (ObbyClient raycast)
		part:SetAttribute("ClingSurface", true)
		part:SetAttribute("RequiredAbility", "WallCling")
		part:SetAttribute("RequiresAbility", "WallCling")

	elseif pieceType == "HeadhitterArch" then
		if not mutated then
			part.Color = Color3.fromRGB(210, 180, 120)
			part.Material = Enum.Material.Wood
		end
		local lintel = Instance.new("Part")
		lintel.Name = "ArchLintel"
		lintel.Size = Vector3.new(part.Size.X, 1.2, part.Size.Z)
		lintel.CFrame = part.CFrame * CFrame.new(0, part.Size.Y * 0.35, 0)
		lintel.Color = part.Color
		lintel.Material = part.Material
		lintel.Anchored = true
		lintel.CanCollide = true
		lintel.Parent = part
		ObstacleRuntime.ApplyVisualSkin(lintel, mutation, isVip)
	end
end

return ObstacleRuntime
