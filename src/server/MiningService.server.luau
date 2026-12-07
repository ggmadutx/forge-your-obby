--!strict
local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local DataManager = require(ServerScriptService.Server.DataManager)
local AnalyticsTracker = require(ServerScriptService.Server.AnalyticsTracker)

type NodeState = {
	Id: string,
	Instance: BasePart,
	OreType: string,
	Mutation: string,
	HP: number,
	MaxHP: number,
	IsActive: boolean,
	RespawnAt: number,
}

local MINE_TAG = "MineNode"
local nodesById: { [string]: NodeState } = {}
local idByInstance: { [Instance]: string } = {}
local lastSwingByUserId: { [number]: number } = {}

local mineEvent = Remotes.GetEvent("MineNode")
local feedbackEvent = Remotes.GetEvent("MiningFeedback")

local function rollMutation(): string
	local isSolarFlare = workspace:GetAttribute("ActiveArenaEvent") == "SolarFlare"
	-- SolarFlare ≈ 3x quarry mutation chance
	local superchargedChance = if isSolarFlare then 0.15 else 0.05
	local goldChance = if isSolarFlare then 0.60 else 0.20
	local roll = math.random()
	if roll <= superchargedChance then
		return "Supercharged"
	elseif roll <= goldChance then
		return "Gold"
	end
	return "Normal"
end

local function applyNodeVisualState(node: NodeState, active: boolean)
	node.IsActive = active

	local part = node.Instance
	part:SetAttribute("NodeId", node.Id)
	part:SetAttribute("HP", node.HP)
	part:SetAttribute("MaxHP", node.MaxHP)
	part:SetAttribute("Mutation", node.Mutation)
	part:SetAttribute("IsDepleted", not active)

	part.Transparency = if active then 0 else 0.8
	part.CanCollide = active
end

local function registerMineNode(inst: Instance)
	if not inst:IsA("BasePart") or idByInstance[inst] then
		return
	end

	local oreTypeAttr = inst:GetAttribute("OreType")
	local oreType = if type(oreTypeAttr) == "string" and GameConfig.Ores[oreTypeAttr] then oreTypeAttr else "Iron"
	local oreDef = GameConfig.Ores[oreType]

	local attrMutation = inst:GetAttribute("Mutation")
	local mutation = if type(attrMutation) == "string" and GameConfig.NodeMutations[attrMutation]
		then attrMutation
		else rollMutation()

	local nodeId = HttpService:GenerateGUID(false)
	local state: NodeState = {
		Id = nodeId,
		Instance = inst,
		OreType = oreType,
		Mutation = mutation,
		HP = oreDef.MaxHP,
		MaxHP = oreDef.MaxHP,
		IsActive = true,
		RespawnAt = 0,
	}

	nodesById[nodeId] = state
	idByInstance[inst] = nodeId
	applyNodeVisualState(state, true)
end

local function unregisterMineNode(inst: Instance)
	local nodeId = idByInstance[inst]
	if nodeId then
		nodesById[nodeId] = nil
		idByInstance[inst] = nil
	end
end

for _, inst in ipairs(CollectionService:GetTagged(MINE_TAG)) do
	registerMineNode(inst)
end
CollectionService:GetInstanceAddedSignal(MINE_TAG):Connect(registerMineNode)
CollectionService:GetInstanceRemovedSignal(MINE_TAG):Connect(unregisterMineNode)

Players.PlayerRemoving:Connect(function(player)
	lastSwingByUserId[player.UserId] = nil
end)

mineEvent.OnServerEvent:Connect(function(player: Player, nodeId: any)
	if type(nodeId) ~= "string" then
		return
	end

	local node = nodesById[nodeId]
	if not node or not node.Instance:IsDescendantOf(workspace) then
		return
	end

	local now = os.clock()
	if not node.IsActive or node.HP <= 0 or now < node.RespawnAt then
		return
	end

	local lastSwing = lastSwingByUserId[player.UserId] or 0
	if (now - lastSwing) < GameConfig.Mining.SwingCooldown then
		return
	end

	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return
	end

	if (root.Position - node.Instance.Position).Magnitude > GameConfig.Mining.MaxReach then
		return
	end

	local profile = DataManager.GetProfile(player)
	if not profile then
		return
	end

	if DataManager.IsProfileBusy(player) then
		return
	end

	local oreDef = GameConfig.Ores[node.OreType]
	if profile.Stats.Upper < oreDef.MinUpperStat then
		feedbackEvent:FireClient(player, "TooWeak", node.Id, oreDef.MinUpperStat)
		return
	end

	lastSwingByUserId[player.UserId] = now

	local damage = math.floor(GameConfig.Mining.BaseDamage + profile.Stats.Upper * GameConfig.Mining.UpperDamageScale)
	node.HP = math.max(0, node.HP - damage)
	node.Instance:SetAttribute("HP", node.HP)

	if node.HP == 0 then
		-- Immediately deactivate before granting rewards to eliminate any respawn race window
		node.IsActive = false
		node.RespawnAt = now + oreDef.RespawnSeconds
		applyNodeVisualState(node, false)

		local mutDef = GameConfig.NodeMutations[node.Mutation] or GameConfig.NodeMutations.Normal
		local yieldMult = mutDef.YieldMultiplier or 1
		local awardedYield = math.max(1, math.floor(oreDef.BaseYield * yieldMult))
		local pickaxeTier = if type(profile.Upgrades) == "table" then (tonumber(profile.Upgrades.PickaxeTier) or 1) else 1
		local pickaxeBonus = GameConfig.GetPickaxeBonus(pickaxeTier)
		local eventMult = if workspace:GetAttribute("ActiveArenaEvent") == "DoubleOreStorm" then 2 else 1
		local timedDouble = (tonumber(player:GetAttribute("DoubleOreUntil")) or 0) > os.time()
		local passMult = if player:GetAttribute("Gamepass_DoubleOres") == true or timedDouble
			then (tonumber(GameConfig.Monetization.DoubleOreMultiplier) or 2)
			else 1
		local finalYield = math.max(1, math.floor((awardedYield + pickaxeBonus) * eventMult * passMult + 0.5))

		DataManager.AddMaterial(profile, node.OreType, finalYield)
		DataManager.SyncAttributes(player)
		AnalyticsTracker.LogStep(player, 4, "Mined_First_Ore")

		feedbackEvent:FireClient(player, "Broke", node.Id, node.OreType, finalYield, node.Mutation)

		task.delay(oreDef.RespawnSeconds, function()
			if nodesById[node.Id] == node then
				node.Mutation = rollMutation()
				node.HP = node.MaxHP
				node.RespawnAt = 0
				applyNodeVisualState(node, true)
			end
		end)
	else
		feedbackEvent:FireClient(player, "Hit", node.Id, node.HP, node.MaxHP)
	end
end)
