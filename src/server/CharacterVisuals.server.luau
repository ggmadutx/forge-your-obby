--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)

local PICKAXE_STYLES: { [number]: { Color: Color3, Material: Enum.Material } } = {
	[1] = { Color = Color3.fromRGB(145, 150, 160), Material = Enum.Material.Metal },
	[2] = { Color = Color3.fromRGB(195, 210, 225), Material = Enum.Material.Metal },
	[3] = { Color = Color3.fromRGB(85, 205, 255), Material = Enum.Material.Neon },
	[4] = { Color = Color3.fromRGB(185, 95, 255), Material = Enum.Material.Neon },
	[5] = { Color = Color3.fromRGB(255, 215, 65), Material = Enum.Material.Neon },
}

local function applyCharacterVisuals(player: Player, character: Model)
	local root = character:WaitForChild("HumanoidRootPart", 5) :: BasePart?
	if not root then
		return
	end

	-- 1. Equipped Movement Trail
	local oldTrail = root:FindFirstChild("ForgeCharacterTrail")
	if oldTrail then
		oldTrail:Destroy()
	end
	local oldAtt0 = root:FindFirstChild("TrailAtt0")
	if oldAtt0 then
		oldAtt0:Destroy()
	end
	local oldAtt1 = root:FindFirstChild("TrailAtt1")
	if oldAtt1 then
		oldAtt1:Destroy()
	end

	local trailId = tostring(player:GetAttribute("EquippedTrail") or "None")
	local trailDef = GameConfig.Trails[trailId]
	local isVip = player:GetAttribute("Gamepass_VIPArchitect") == true
	local trailColor = if isVip
		then Color3.fromRGB(255, 215, 65)
		elseif trailDef then trailDef.Color
		else Color3.fromRGB(255, 255, 255)
	if isVip or (trailId ~= "None" and trailDef) then
		local att0 = Instance.new("Attachment")
		att0.Name = "TrailAtt0"
		att0.Position = Vector3.new(0, 1.4, 0)
		att0.Parent = root

		local att1 = Instance.new("Attachment")
		att1.Name = "TrailAtt1"
		att1.Position = Vector3.new(0, -1.4, 0)
		att1.Parent = root

		local trail = Instance.new("Trail")
		trail.Name = "ForgeCharacterTrail"
		trail.Attachment0 = att0
		trail.Attachment1 = att1
		trail.Color = ColorSequence.new(trailColor)
		trail.Lifetime = 0.45
		trail.MinLength = 0.1
		trail.LightEmission = 0.6
		trail.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.15),
			NumberSequenceKeypoint.new(1, 1),
		})
		trail.Parent = root
	end

	local oldVipTag = character:FindFirstChild("VIPArchitectTag")
	if oldVipTag then
		oldVipTag:Destroy()
	end
	if isVip then
		local head = character:FindFirstChild("Head") :: BasePart?
		if head then
			local tag = Instance.new("BillboardGui")
			tag.Name = "VIPArchitectTag"
			tag.Size = UDim2.fromOffset(150, 28)
			tag.StudsOffset = Vector3.new(0, 2.8, 0)
			tag.AlwaysOnTop = true
			tag.Parent = head

			local label = Instance.new("TextLabel")
			label.Size = UDim2.fromScale(1, 1)
			label.BackgroundTransparency = 1
			label.Font = Enum.Font.GothamBold
			label.Text = "VIP ARCHITECT"
			label.TextColor3 = Color3.fromRGB(255, 215, 65)
			label.TextStrokeTransparency = 0.3
			label.TextScaled = true
			label.Parent = tag
		end
	end

	-- 2. Welded Pickaxe Visual on Right Hand / Arm
	local oldPick = character:FindFirstChild("ForgePickaxeProp")
	if oldPick then
		oldPick:Destroy()
	end

	local hand = (character:FindFirstChild("RightHand") or character:FindFirstChild("Right Arm")) :: BasePart?
	if hand then
		local tier = math.clamp(tonumber(player:GetAttribute("Upgrade_PickaxeTier")) or 1, 1, 5)
		local style = PICKAXE_STYLES[tier] or PICKAXE_STYLES[1]

		local model = Instance.new("Model")
		model.Name = "ForgePickaxeProp"

		local shaft = Instance.new("Part")
		shaft.Name = "Shaft"
		shaft.Size = Vector3.new(0.22, 0.22, 3.2)
		shaft.Color = Color3.fromRGB(115, 78, 48)
		shaft.Material = Enum.Material.Wood
		shaft.CanCollide = false
		shaft.Massless = true
		shaft.CFrame = hand.CFrame * CFrame.new(0, -0.2, -1.1)
		shaft.Parent = model

		local head = Instance.new("Part")
		head.Name = "Head"
		head.Size = Vector3.new(2.2, 0.28, 0.32)
		head.Color = if isVip then Color3.fromRGB(255, 215, 65) else style.Color
		head.Material = if isVip then Enum.Material.Neon else style.Material
		head.CanCollide = false
		head.Massless = true
		head.CFrame = shaft.CFrame * CFrame.new(0, 0, -1.35)
		head.Parent = model

		local w1 = Instance.new("WeldConstraint")
		w1.Part0 = hand
		w1.Part1 = shaft
		w1.Parent = shaft

		local w2 = Instance.new("WeldConstraint")
		w2.Part0 = shaft
		w2.Part1 = head
		w2.Parent = head

		model.Parent = character
	end
end

local function bindPlayer(player: Player)
	player.CharacterAdded:Connect(function(char)
		task.defer(applyCharacterVisuals, player, char)
	end)

	for _, attr in ipairs({ "EquippedTrail", "Upgrade_PickaxeTier", "Gamepass_VIPArchitect" }) do
		player:GetAttributeChangedSignal(attr):Connect(function()
			if player.Character then
				applyCharacterVisuals(player, player.Character)
			end
		end)
	end

	if player.Character then
		task.defer(applyCharacterVisuals, player, player.Character)
	end
end

for _, plr in ipairs(Players:GetPlayers()) do
	bindPlayer(plr)
end
Players.PlayerAdded:Connect(bindPlayer)
