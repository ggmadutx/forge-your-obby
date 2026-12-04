--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera
local mineEvent = Remotes.GetEvent("MineNode")
local feedbackEvent = Remotes.GetEvent("MiningFeedback")

local lastSwing = 0

local function playHitShake()
	if not camera then return end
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

local function findNodeById(nodeId: string): BasePart?
	for _, inst in ipairs(workspace:GetDescendants()) do
		if inst:IsA("BasePart") and inst:GetAttribute("NodeId") == nodeId then
			return inst
		end
	end
	return nil
end

local function trySwingAtScreenPosition(screenPos: Vector2)
	local now = os.clock()
	if (now - lastSwing) < GameConfig.Mining.SwingCooldown then
		return
	end
	if not camera then return end

	local ray = camera:ViewportPointToRay(screenPos.X, screenPos.Y)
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
	if type(nodeId) == "string" and hitPart:GetAttribute("IsDepleted") ~= true then
		lastSwing = now
		playHitShake()
		pulsePart(hitPart)
		mineEvent:FireServer(nodeId)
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

feedbackEvent.OnClientEvent:Connect(function(kind: string, nodeId: string, arg1: any, arg2: any, arg3: any)
	if kind == "Hit" then
		local part = findNodeById(nodeId)
		if part then
			pulsePart(part)
		end
	elseif kind == "Broke" then
		print(("[Forge Your Obby] Mined +%d %s (%s)"):format(tonumber(arg2) or 1, tostring(arg1), tostring(arg3)))
	elseif kind == "TooWeak" then
		warn(("[Forge Your Obby] Need Upper stat %d to mine this vein!"):format(tonumber(arg1) or 0))
	end
end)
