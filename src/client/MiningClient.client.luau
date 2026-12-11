--!strict
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local camera = workspace.CurrentCamera
local mineEvent = Remotes.GetEvent("MineNode")
local feedbackEvent = Remotes.GetEvent("MiningFeedback")

local SWING_COOLDOWN = tonumber(GameConfig.Mining.SwingCooldown) or 0.35
local WEAK_SPOT_WINDOW = tonumber(GameConfig.Mining.WeakSpotWindow) or 1.4
local lastSwing = 0
local activeWeakSpot: {
	NodeId: string,
	Ring: BasePart,
	ExpiresAt: number,
	Token: number,
}? = nil
local weakSpotToken = 0
local activeDebris = 0
local feel = if type(GameConfig.FeedbackFeel) == "table" then GameConfig.FeedbackFeel else {}
local MAX_DEBRIS = math.max(4, math.floor(tonumber(feel.MaxClientFxParts) or 10))
local DEBRIS_LIFE = math.clamp(tonumber(feel.FxLifetimeSec) or 0.85, 0.35, 1.4)

local ORE_FX: { [string]: { Color: Color3, Kind: string } } = {
	Iron = { Color = Color3.fromRGB(180, 190, 200), Kind = "metal" },
	Titanium = { Color = Color3.fromRGB(200, 210, 230), Kind = "metal" },
	ScrapGears = { Color = Color3.fromRGB(160, 140, 90), Kind = "metal" },
	Obsidian = { Color = Color3.fromRGB(40, 30, 50), Kind = "stone" },
	MagmaCore = { Color = Color3.fromRGB(255, 110, 40), Kind = "stone" },
	Hardwood = { Color = Color3.fromRGB(120, 80, 40), Kind = "wood" },
	FrostCrystal = { Color = Color3.fromRGB(160, 220, 255), Kind = "crystal" },
	AetherShard = { Color = Color3.fromRGB(180, 140, 255), Kind = "crystal" },
}

local toastBus = playerGui:FindFirstChild("ForgeToastBus") :: BindableEvent?
if not toastBus then
	toastBus = Instance.new("BindableEvent")
	toastBus.Name = "ForgeToastBus"
	toastBus.Parent = playerGui
end

local juiceBus = playerGui:FindFirstChild("ForgeJuiceBus") :: BindableEvent?
if not juiceBus then
	juiceBus = Instance.new("BindableEvent")
	juiceBus.Name = "ForgeJuiceBus"
	juiceBus.Parent = playerGui
end

local function notify(message: string, color: Color3?)
	if toastBus then
		toastBus:Fire(message, color or Color3.fromRGB(255, 185, 95))
	end
end

local function playHitShake()
	if not camera then
		return
	end
	local original = camera.CFrame
	camera.CFrame = original * CFrame.new(math.random(-10, 10) * 0.015, math.random(-10, 10) * 0.015, 0)
end

local function pulsePart(part: BasePart)
	local origSize = part.Size
	local tweenUp = TweenService:Create(part, TweenInfo.new(0.06, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = origSize * 1.08,
	})
	tweenUp:Play()
	tweenUp.Completed:Once(function()
		TweenService:Create(part, TweenInfo.new(0.08, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
			Size = origSize,
		}):Play()
	end)
end

local function spawnOreDebris(at: Vector3, oreType: string, broke: boolean)
	if player:GetAttribute("ReducedEffects") == true then
		return
	end
	local budget = if broke then 4 else 2
	local fx = ORE_FX[oreType] or { Color = Color3.fromRGB(150, 150, 150), Kind = "stone" }
	for _ = 1, budget do
		if activeDebris >= MAX_DEBRIS then
			break
		end
		activeDebris += 1
		local chip = Instance.new("Part")
		chip.Name = "OreDebris"
		chip.Anchored = true
		chip.CanCollide = false
		chip.CanQuery = false
		chip.CanTouch = false
		chip.CastShadow = false
		chip.Material = if fx.Kind == "metal"
			then Enum.Material.Metal
			elseif fx.Kind == "crystal"
			then Enum.Material.Glass
			elseif fx.Kind == "wood"
			then Enum.Material.Wood
			else Enum.Material.Slate
		chip.Color = fx.Color
		chip.Size = Vector3.new(
			0.25 + math.random() * 0.25,
			0.2 + math.random() * 0.2,
			0.25 + math.random() * 0.25
		)
		local offset = Vector3.new((math.random() - 0.5) * 2.2, 0.4 + math.random() * 1.2, (math.random() - 0.5) * 2.2)
		chip.CFrame = CFrame.new(at + offset) * CFrame.Angles(math.random() * 2, math.random() * 2, math.random() * 2)
		chip.Transparency = 0.15
		chip.Parent = workspace
		-- Soft pulse ResourceDress if present on the node (Sprint 02A)
		local tween = TweenService:Create(chip, TweenInfo.new(DEBRIS_LIFE, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Position = chip.Position + Vector3.new((math.random() - 0.5) * 1.5, 1.2 + math.random(), (math.random() - 0.5) * 1.5),
			Transparency = 1,
			Size = chip.Size * 0.35,
		})
		tween:Play()
		tween.Completed:Once(function()
			activeDebris = math.max(0, activeDebris - 1)
			if chip.Parent then
				chip:Destroy()
			end
		end)
	end
end

local function pulseResourceDress(nodePart: BasePart)
	local parent = nodePart.Parent
	if not parent then
		return
	end
	local dress = parent:FindFirstChild("ResourceDress")
	if not dress then
		dress = nodePart:FindFirstChild("ResourceDress")
	end
	if not dress then
		return
	end
	for _, d in ipairs(dress:GetDescendants()) do
		if d:IsA("BasePart") then
			local orig = d.Transparency
			d.Transparency = math.max(0, orig - 0.15)
			task.delay(0.12, function()
				if d.Parent then
					d.Transparency = orig
				end
			end)
			break
		end
	end
end

local function findNodeById(nodeId: string): BasePart?
	for _, inst in ipairs(workspace:GetDescendants()) do
		if inst:IsA("BasePart") and inst:GetAttribute("NodeId") == nodeId then
			return inst
		end
	end
	return nil
end

local function clearWeakSpot()
	if activeWeakSpot and activeWeakSpot.Ring.Parent then
		activeWeakSpot.Ring:Destroy()
	end
	activeWeakSpot = nil
end

local function spawnWeakSpotRing(part: BasePart, nodeId: string)
	clearWeakSpot()
	weakSpotToken += 1
	local token = weakSpotToken

	local ring = Instance.new("Part")
	ring.Name = "OreWeakSpotRing"
	ring.Shape = Enum.PartType.Cylinder
	ring.Material = Enum.Material.Neon
	ring.Color = Color3.fromRGB(255, 220, 70)
	ring.Transparency = 0.25
	ring.Anchored = true
	ring.CanCollide = false
	ring.CanQuery = false
	ring.CanTouch = false
	ring.CastShadow = false
	local faceSize = math.max(part.Size.X, part.Size.Z)
	ring.Size = Vector3.new(0.35, faceSize * 0.72, faceSize * 0.72)
	ring.CFrame = CFrame.new(part.Position + Vector3.new(0, part.Size.Y * 0.55, 0)) * CFrame.Angles(0, 0, math.rad(90))
	ring.Parent = workspace

	local gui = Instance.new("BillboardGui")
	gui.Name = "WeakSpotPulse"
	gui.Size = UDim2.fromOffset(54, 54)
	gui.AlwaysOnTop = true
	gui.MaxDistance = 40
	gui.Parent = ring

	local disc = Instance.new("Frame")
	disc.Size = UDim2.fromScale(1, 1)
	disc.BackgroundColor3 = Color3.fromRGB(255, 230, 90)
	disc.BackgroundTransparency = 0.35
	disc.BorderSizePixel = 0
	disc.Parent = gui
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(1, 0)
	corner.Parent = disc
	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(255, 255, 180)
	stroke.Thickness = 2
	stroke.Parent = disc

	activeWeakSpot = {
		NodeId = nodeId,
		Ring = ring,
		ExpiresAt = os.clock() + WEAK_SPOT_WINDOW,
		Token = token,
	}

	TweenService:Create(ring, TweenInfo.new(WEAK_SPOT_WINDOW, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
		Transparency = 0.85,
		Size = Vector3.new(0.2, faceSize * 0.45, faceSize * 0.45),
	}):Play()
	TweenService:Create(disc, TweenInfo.new(WEAK_SPOT_WINDOW, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1.35, 1.35),
	}):Play()

	task.delay(WEAK_SPOT_WINDOW + 0.05, function()
		if activeWeakSpot and activeWeakSpot.Token == token then
			clearWeakSpot()
		elseif ring.Parent then
			ring:Destroy()
		end
	end)
end

local function spawnWorldPrompt(worldPos: Vector3, text: string, color: Color3)
	local anchor = Instance.new("Part")
	anchor.Name = "MineWorldPrompt"
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Transparency = 1
	anchor.Size = Vector3.new(0.2, 0.2, 0.2)
	anchor.Position = worldPos + Vector3.new(0, 2.4, 0)
	anchor.Parent = workspace

	local gui = Instance.new("BillboardGui")
	gui.Name = "PromptGui"
	gui.Size = UDim2.fromOffset(180, 36)
	gui.StudsOffset = Vector3.new(0, 0, 0)
	gui.AlwaysOnTop = true
	gui.MaxDistance = 40
	gui.Parent = anchor

	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundColor3 = Color3.fromRGB(18, 22, 30)
	label.BackgroundTransparency = 0.25
	label.BorderSizePixel = 0
	label.Font = Enum.Font.GothamBlack
	label.TextSize = 16
	label.TextColor3 = color
	label.Text = text
	label.Parent = gui

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = label

	local stroke = Instance.new("UIStroke")
	stroke.Color = color
	stroke.Thickness = 1.4
	stroke.Parent = label

	local rise = TweenService:Create(anchor, TweenInfo.new(0.85, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Position = anchor.Position + Vector3.new(0, 2.2, 0),
	})
	local fade = TweenService:Create(label, TweenInfo.new(0.85, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
		TextTransparency = 1,
		BackgroundTransparency = 1,
	})
	rise:Play()
	fade:Play()
	task.delay(0.9, function()
		if anchor.Parent then
			anchor:Destroy()
		end
	end)
end

local function trySwingAtScreenPosition(screenPos: Vector2)
	local now = os.clock()
	if (now - lastSwing) < SWING_COOLDOWN then
		return
	end
	if not camera then
		return
	end

	local ray = camera:ScreenPointToRay(screenPos.X, screenPos.Y)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	if player.Character then
		params.FilterDescendantsInstances = { player.Character }
	end

	local result = workspace:Raycast(ray.Origin, ray.Direction * 40, params)
	if not result or not result.Instance then
		return
	end

	local hitPart = result.Instance
	local nodeId = hitPart:GetAttribute("NodeId")

	-- Match server cadence: consume local cooldown on any material strike attempt
	lastSwing = now
	playHitShake()

	if type(nodeId) == "string" and hitPart:GetAttribute("IsDepleted") ~= true then
		pulsePart(hitPart)
		mineEvent:FireServer(nodeId)
		return
	end

	-- Only nag about misses near mineable content (quarry / explore), not gym/plaza/lanes
	local nearMine = CollectionService:HasTag(hitPart, "MineNode")
		or (hitPart.Parent ~= nil and CollectionService:HasTag(hitPart.Parent, "MineNode"))
	local depleted = hitPart:GetAttribute("IsDepleted") == true
	if not nearMine and not depleted then
		-- Still spent swing cooldown + light shake; skip toast spam outside veins
		return
	end
	if juiceBus then
		juiceBus:Fire("MineMiss")
	end
	if depleted then
		notify("Vein regenerating…", Color3.fromRGB(180, 200, 220))
	else
		notify("No ore here — aim at glowing veins", Color3.fromRGB(255, 175, 105))
	end
end

UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
	if gameProcessed then
		return
	end
	if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
		trySwingAtScreenPosition(Vector2.new(input.Position.X, input.Position.Y))
	end
end)

feedbackEvent.OnClientEvent:Connect(function(kind: string, arg1: any, arg2: any, arg3: any, arg4: any, arg5: any)
	if kind == "Hit" then
		local nodeId = tostring(arg1)
		local combo = math.max(1, math.floor(tonumber(arg4) or 1))
		local part = findNodeById(nodeId)
		local oreType = if part then tostring(part:GetAttribute("OreType") or "") else ""
		if part then
			pulsePart(part)
			pulseResourceDress(part)
			spawnWeakSpotRing(part, nodeId)
			spawnOreDebris(part.Position, oreType, false)
			-- HP progress readout (arg2/arg3 when present)
			local hp = tonumber(arg2)
			local maxHp = tonumber(arg3)
			if hp and maxHp and maxHp > 0 and combo < 2 then
				local pct = math.clamp(1 - (hp / maxHp), 0, 1)
				if pct >= 0.65 then
					spawnWorldPrompt(part.Position, "Almost!", Color3.fromRGB(200, 220, 255))
				end
			end
			if combo >= 2 then
				spawnWorldPrompt(part.Position, ("+CRIT x%d!"):format(combo), Color3.fromRGB(255, 230, 90))
			end
		end
		if juiceBus then
			juiceBus:Fire("Mine", combo, oreType)
		end
	elseif kind == "Broke" then
		-- Broke, nodeId, oreType, finalYield, mutation, combo
		local combo = math.max(1, math.floor(tonumber(arg5) or 1))
		clearWeakSpot()
		local part = findNodeById(tostring(arg1))
		local oreType = tostring(arg2)
		if part then
			spawnOreDebris(part.Position, oreType, true)
			pulseResourceDress(part)
			if combo >= 2 then
				spawnWorldPrompt(part.Position, ("+CRIT x%d!"):format(combo), Color3.fromRGB(255, 210, 70))
			else
				spawnWorldPrompt(part.Position, "BROKE!", Color3.fromRGB(140, 255, 180))
			end
		end
		local yield = math.max(1, math.floor(tonumber(arg3) or 1))
		local step = math.max(0, math.floor(tonumber(player:GetAttribute("FtueStep")) or 0))
		notify(("Mined +%d %s"):format(yield, oreType), Color3.fromRGB(125, 240, 165))
		if juiceBus then
			juiceBus:Fire("MineBreak", combo, oreType)
		end
		-- After SyncAttributes, surface craft/place readiness without inventing new thresholds
		if oreType == "Iron" and ((step >= 2 and step <= 3) or (step >= 5 and player:GetAttribute("Ability_HeavyPush") == true and player:GetAttribute("CourseVerified") ~= true)) then
			task.defer(function()
				local have = math.max(0, math.floor(tonumber(player:GetAttribute("Mat_Iron") or player:GetAttribute("Ore_Iron")) or 0))
				if step >= 2 and step <= 3 then
					local anvil = if type(GameConfig.GymEquipment) == "table" then GameConfig.GymEquipment.AnvilDumbbells else nil
					local need = if type(anvil) == "table" and type(anvil.Cost) == "table" then math.floor(tonumber(anvil.Cost.Iron) or 8) else 8
					if have >= need then
						notify("Iron ready — forge Anvil Dumbbells at the gym", Color3.fromRGB(255, 210, 120))
					else
						notify(("Anvil needs Iron %d/%d"):format(math.min(have, need), need), Color3.fromRGB(200, 215, 230))
					end
				else
					local gate = if type(GameConfig.ObbyPieces) == "table" then GameConfig.ObbyPieces.HeavyPushGate else nil
					local cost = if type(gate) == "table" then gate.Cost else nil
					if type(cost) == "table" and type(cost.Iron) == "number" then
						local need = math.floor(tonumber(cost.Iron) or 6)
						if have >= need then
							notify("Materials ready — place Iron Gate on your lane", Color3.fromRGB(255, 210, 120))
						else
							notify(("Gate needs Iron %d/%d"):format(math.min(have, need), need), Color3.fromRGB(200, 215, 230))
						end
					end
				end
			end)
		end
	elseif kind == "TooWeak" then
		local nodeId = tostring(arg1)
		local req = math.max(0, math.floor(tonumber(arg2) or 0))
		local part = findNodeById(nodeId)
		local promptPos = if part then part.Position else nil
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not promptPos and root then
			promptPos = root.Position
		end
		if promptPos then
			spawnWorldPrompt(promptPos, ("Need Upper %d"):format(req), Color3.fromRGB(255, 140, 120))
		end
		notify(("Need Upper %d to mine this vein"):format(req), Color3.fromRGB(255, 140, 120))
	elseif kind == "TooFar" then
		notify("Move closer to strike", Color3.fromRGB(255, 185, 95))
	elseif kind == "Miss" then
		local reason = tostring(arg1)
		if reason == "depleted" then
			notify("Vein regenerating…", Color3.fromRGB(180, 200, 220))
		elseif reason == "busy" then
			notify("Wait for save…", Color3.fromRGB(200, 200, 210))
		end
	elseif kind == "MutatedOre" then
		local mutKey = tostring(arg1 or "Mutated")
		local oreName = tostring(arg2 or "Ore")
		local mutDef = if type(GameConfig.OreMutations) == "table" then GameConfig.OreMutations[mutKey] else nil
		local mutLabel = if type(mutDef) == "table" and type(mutDef.Label) == "string" then mutDef.Label else mutKey
		if juiceBus then
			if mutKey == "VoidTouched" then
				juiceBus:Fire("VoidMutation", 1)
			else
				juiceBus:Fire("Mutation", 1)
			end
		end
		-- Defer so Mutated_* attributes from SyncAttributes usually arrive first
		task.defer(function()
			local bagQty = math.max(1, math.floor(tonumber(player:GetAttribute("Mutated_" .. mutKey)) or 1))
			notify(("RARE %s → MUT BAG (%d) from %s!"):format(mutLabel, bagQty, oreName), Color3.fromRGB(195, 130, 255))
		end)
	end
end)
