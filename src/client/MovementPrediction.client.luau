--!strict
-- Client-side WalkSpeed / Jump prediction from Stat_* attributes (GymService remains authoritative).
-- Sprint 02C: subtle Jump / Land juice only — no physics changes.

local Players = game:GetService("Players")

local player = Players.LocalPlayer

local function fireJuice(category: string)
	local pg = player:FindFirstChildOfClass("PlayerGui")
	local bus = pg and pg:FindFirstChild("ForgeJuiceBus") :: BindableEvent?
	if bus then
		bus:Fire(category)
	end
end

local function applyMovementFromAttributes(character: Model)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return
	end
	local lower = math.max(1, math.floor(tonumber(player:GetAttribute("Stat_Lower")) or tonumber(player:GetAttribute("Lower")) or 5))
	local cardio = math.max(1, math.floor(tonumber(player:GetAttribute("Stat_Cardio")) or tonumber(player:GetAttribute("Cardio")) or 5))
	local speedBonus = math.clamp((cardio - 5) * 0.12, 0, 14)
	local jumpHeight = math.clamp(7.2 + (lower - 5) * 0.085, 7.2, 14.5)
	humanoid.WalkSpeed = 16 + speedBonus
	pcall(function()
		humanoid.JumpHeight = jumpHeight
	end)
	pcall(function()
		humanoid.JumpPower = math.clamp(50 + (lower - 5) * 0.65, 50, 95)
	end)
end

local function bindCharacter(character: Model)
	task.defer(applyMovementFromAttributes, character)
	local humanoid = character:WaitForChild("Humanoid", 5)
	if not humanoid or not humanoid:IsA("Humanoid") then
		return
	end
	local lastState = humanoid:GetState()
	local wasAirborne = false
	humanoid.StateChanged:Connect(function(_old, newState)
		if newState == Enum.HumanoidStateType.Jumping then
			wasAirborne = true
			fireJuice("Jump")
		elseif newState == Enum.HumanoidStateType.Freefall then
			wasAirborne = true
		elseif newState == Enum.HumanoidStateType.Landed and wasAirborne then
			wasAirborne = false
			fireJuice("Land")
		elseif newState == Enum.HumanoidStateType.Running or newState == Enum.HumanoidStateType.RunningNoPhysics then
			if wasAirborne and lastState == Enum.HumanoidStateType.Freefall then
				wasAirborne = false
				fireJuice("Land")
			end
		end
		lastState = newState
	end)
end

if player.Character then
	bindCharacter(player.Character)
end
player.CharacterAdded:Connect(bindCharacter)

for _, attrName in ipairs({ "Stat_Lower", "Stat_Cardio", "Lower", "Cardio" }) do
	player:GetAttributeChangedSignal(attrName):Connect(function()
		local character = player.Character
		if character then
			applyMovementFromAttributes(character)
		end
	end)
end
