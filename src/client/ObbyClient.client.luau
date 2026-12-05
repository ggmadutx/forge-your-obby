--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Remotes = require(ReplicatedStorage.Shared.Remotes)

local player = Players.LocalPlayer
local placeFunc = Remotes.GetFunction("PlaceObbyPiece")
local clearFunc = Remotes.GetFunction("ClearObby")
local abilityEvent = Remotes.GetEvent("AbilityUsed")
local feedbackEvent = Remotes.GetEvent("ObbyFeedback")

local lastAbilityUse: { [string]: number } = {}
local airDashUsedInJump = false

local function canUseAbility(abilityName: string, cooldown: number): boolean
	if player:GetAttribute("Ability_" .. abilityName) ~= true then
		return false
	end
	local now = os.clock()
	if (now - (lastAbilityUse[abilityName] or 0)) < cooldown then
		return false
	end
	lastAbilityUse[abilityName] = now
	return true
end

local function isGrounded(humanoid: Humanoid): boolean
	local state = humanoid:GetState()
	if state == Enum.HumanoidStateType.Freefall or state == Enum.HumanoidStateType.Jumping then
		return false
	end
	return humanoid.FloorMaterial ~= Enum.Material.Air
end

local function isAirborne(humanoid: Humanoid): boolean
	local state = humanoid:GetState()
	return (state == Enum.HumanoidStateType.Freefall or state == Enum.HumanoidStateType.Jumping)
		and humanoid.FloorMaterial == Enum.Material.Air
end

local function bindCharacter(character: Model)
	airDashUsedInJump = false
	local humanoid = character:WaitForChild("Humanoid") :: Humanoid
	humanoid.StateChanged:Connect(function(_, newState)
		if newState == Enum.HumanoidStateType.Landed or newState == Enum.HumanoidStateType.Running then
			airDashUsedInJump = false
		end
	end)
end


if player.Character then
	bindCharacter(player.Character)
end
player.CharacterAdded:Connect(bindCharacter)

local function triggerHighJump()
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not humanoid or not root then
		return
	end

	-- Must be standing on solid ground to launch a HighJump (prevents mid-air flight)
	if not isGrounded(humanoid) then
		return
	end

	if canUseAbility("HighJump", 1.5) then
		humanoid:ChangeState(Enum.HumanoidStateType.Jumping)
		local vel = root.AssemblyLinearVelocity
		root.AssemblyLinearVelocity = Vector3.new(vel.X, 78, vel.Z)
		abilityEvent:FireServer("HighJump")
		print("[Forge Your Obby] Used HighJump!")
	end
end

local function triggerAirDash()
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not humanoid or not root then
		return
	end

	-- Must be genuinely airborne and limited to once per jump
	if airDashUsedInJump or not isAirborne(humanoid) then
		return
	end

	if canUseAbility("AirDash", 1.5) then
		airDashUsedInJump = true
		local look = root.CFrame.LookVector
		local flatDir = Vector3.new(look.X, 0, look.Z)
		if flatDir.Magnitude > 0.01 then
			flatDir = flatDir.Unit
		else
			flatDir = Vector3.new(0, 0, -1)
		end
		root.AssemblyLinearVelocity = flatDir * 85 + Vector3.new(0, 18, 0)
		abilityEvent:FireServer("AirDash")
		print("[Forge Your Obby] Used AirDash!")
	end
end

local function triggerHeavyPush()
	if canUseAbility("HeavyPush", 1.5) then
		abilityEvent:FireServer("HeavyPush")
		print("[Forge Your Obby] Used HeavyPush near gate!")
	end
end

local function tryPlace(pieceType: string)
	local ok, msg = placeFunc:InvokeServer(pieceType)
	if ok then
		print("[Forge Your Obby]", msg)
	else
		warn("[Forge Your Obby]", msg)
	end
end

UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
	if gameProcessed then
		return
	end

	-- Obby piece placement hotkeys
	if input.KeyCode == Enum.KeyCode.Z then
		tryPlace("StoneBlock")
	elseif input.KeyCode == Enum.KeyCode.X then
		tryPlace("HeavyPushGate")
	elseif input.KeyCode == Enum.KeyCode.C then
		tryPlace("HighLedge")
	elseif input.KeyCode == Enum.KeyCode.V then
		tryPlace("DashGap")
	elseif input.KeyCode == Enum.KeyCode.Backspace then
		local ok, msg = clearFunc:InvokeServer()
		if ok then
			print("[Forge Your Obby]", msg)
		else
			warn("[Forge Your Obby]", msg)
		end
	-- Movement ability hotkeys
	elseif input.KeyCode == Enum.KeyCode.E then
		triggerHeavyPush()
	elseif input.KeyCode == Enum.KeyCode.F then
		triggerHighJump()
	elseif input.KeyCode == Enum.KeyCode.Q then
		triggerAirDash()
	end
end)

feedbackEvent.OnClientEvent:Connect(function(kind: string, arg1: any, arg2: any)
	if kind == "RunStarted" then
		print(("[Forge Your Obby] Run started (%d segments) — reach the gold Finish pad!"):format(tonumber(arg1) or 0))
	elseif kind == "CourseCompleted" then
		print(("[Forge Your Obby] COURSE COMPLETE! +%d Trophies (Total: %d)"):format(tonumber(arg1) or 1, tonumber(arg2) or 0))
	end
end)
