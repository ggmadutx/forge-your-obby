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

type WeakSpotState = {
	NodeId: string,
	ExpiresAt: number,
	Combo: number,
}
local weakSpotByUserId: { [number]: WeakSpotState } = {}

local mineEvent = Remotes.GetEvent("MineNode")
local feedbackEvent = Remotes.GetEvent("MiningFeedback")

local SWING_COOLDOWN = tonumber(GameConfig.Mining.SwingCooldown) or 0.35
local WEAK_SPOT_WINDOW = tonumber(GameConfig.Mining.WeakSpotWindow) or 1.4
local MAX_COMBO = math.max(1, math.floor(tonumber(GameConfig.Mining.MaxCombo) or 5))
local COMBO_MUT_BONUS = tonumber(GameConfig.Mining.ComboMutationBonusPerStack) or 0.03

local function rollMutation(comboBonusChance: number?): string
	local isSolarFlare = workspace:GetAttribute("ActiveArenaEvent") == "SolarFlare"
	-- SolarFlare ≈ 3x quarry mutation chance
	local bonus = math.clamp(tonumber(comboBonusChance) or 0, 0, COMBO_MUT_BONUS * MAX_COMBO)
	local superchargedChance = (if isSolarFlare then 0.15 else 0.05) + bonus * 0.4
	local goldChance = (if isSolarFlare then 0.60 else 0.20) + bonus
	local roll = math.random()
	if roll <= superchargedChance then
		return "Supercharged"
	elseif roll <= goldChance then
		return "Gold"
	end
	return "Normal"
end

local function resolveCombo(playerId: number, nodeId: string, now: number): number
	local spot = weakSpotByUserId[playerId]
	local combo = 1
	if spot and spot.NodeId == nodeId and now <= spot.ExpiresAt then
		combo = math.min(MAX_COMBO, spot.Combo + 1)
	end
	weakSpotByUserId[playerId] = {
		NodeId = nodeId,
		ExpiresAt = now + WEAK_SPOT_WINDOW,
		Combo = combo,
	}
	return combo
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
	weakSpotByUserId[player.UserId] = nil
end)

mineEvent.OnServerEvent:Connect(function(player: Player, nodeId: any)
	if type(nodeId) ~= "string" then
		return
	end

	local now = os.clock()
	local lastSwing = lastSwingByUserId[player.UserId] or 0
	if (now - lastSwing) < SWING_COOLDOWN then
		return
	end

	-- Consume swing cadence before outcome so TooWeak / TooFar still feel tactile
	lastSwingByUserId[player.UserId] = now

	local node = nodesById[nodeId]
	if not node or not node.Instance:IsDescendantOf(workspace) then
		feedbackEvent:FireClient(player, "Miss", "rock")
		return
	end

	if not node.IsActive or node.HP <= 0 or now < node.RespawnAt then
		feedbackEvent:FireClient(player, "Miss", "depleted")
		return
	end

	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return
	end

	if (root.Position - node.Instance.Position).Magnitude > GameConfig.Mining.MaxReach then
		feedbackEvent:FireClient(player, "TooFar")
		return
	end

	local profile = DataManager.GetProfile(player)
	if not profile then
		return
	end

	if DataManager.IsProfileBusy(player) then
		feedbackEvent:FireClient(player, "Miss", "busy")
		return
	end

	local oreDef = GameConfig.Ores[node.OreType]
	if not oreDef then
		feedbackEvent:FireClient(player, "Miss", "rock")
		return
	end

	if profile.Stats.Upper < oreDef.MinUpperStat then
		feedbackEvent:FireClient(player, "TooWeak", node.Id, oreDef.MinUpperStat)
		return
	end

	local rustMult = DataManager.GetMineDamageMultiplier(player)
	local relicDamageMult = 1
	local oreBonus = 0
	local moltenProcBonus = 0
	local voidProcBonus = 0
	local extraYieldChance = 0
	local frostYieldBonus = 0
	local function applyRelicMine(relicId: string)
		if not GameConfig.HasRelic(profile, relicId) then
			return
		end
		local effects = GameConfig.GetRelicEffects(relicId)
		if not effects then
			return
		end
		relicDamageMult *= math.max(1, tonumber(effects.MineDamageMult) or 1)
		local oreTable = effects.OreDamageBonus
		if type(oreTable) == "table" then
			oreBonus += math.max(0, tonumber(oreTable[node.OreType]) or 0)
		end
		moltenProcBonus += math.max(0, tonumber(effects.MoltenProcBonus) or 0)
		voidProcBonus += math.max(0, tonumber(effects.VoidProcBonus) or 0)
		extraYieldChance += math.max(0, tonumber(effects.ExtraYieldChance) or 0)
		frostYieldBonus += math.max(0, math.floor(tonumber(effects.FrostYieldBonus) or 0))
	end
	applyRelicMine("EmbercorePickaxe")
	applyRelicMine("VoidMaul")
	applyRelicMine("GlacierChisel")
	local damage = math.max(
		1,
		math.floor(
			(GameConfig.Mining.BaseDamage + profile.Stats.Upper * GameConfig.Mining.UpperDamageScale)
				* rustMult
				* relicDamageMult
				* (1 + oreBonus)
		)
	)
	node.HP = math.max(0, node.HP - damage)
	node.Instance:SetAttribute("HP", node.HP)

	-- Server-validated weak-spot window: only timed hits on this node raise the streak
	local combo = resolveCombo(player.UserId, node.Id, now)

	if node.HP == 0 then
		-- Immediately deactivate before granting rewards to eliminate any respawn race window
		node.IsActive = false
		node.RespawnAt = now + oreDef.RespawnSeconds
		applyNodeVisualState(node, false)

		-- Breaking hit re-rolls mutation with combo-boosted lucky chance (+3% per stack, max +15%)
		local comboBonus = (combo - 1) * COMBO_MUT_BONUS
		node.Mutation = rollMutation(comboBonus)
		node.Instance:SetAttribute("Mutation", node.Mutation)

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
		local yieldBonus = 0
		if extraYieldChance > 0 and math.random() < math.clamp(extraYieldChance, 0, 0.75) then
			yieldBonus += 1
		end
		if node.OreType == "FrostCrystal" and frostYieldBonus > 0 then
			yieldBonus += frostYieldBonus
		end
		local finalYield = math.max(1, math.floor((awardedYield + pickaxeBonus + yieldBonus) * eventMult * passMult + 0.5))

		DataManager.AddMaterial(profile, node.OreType, finalYield)

		-- Phase 12: rare MutatedOres bag awards (catalog OreMutations)
		local awardedMut: string? = nil
		if type(profile.MutatedOres) ~= "table" then
			profile.MutatedOres = { Molten = 0, Prismatic = 0, VoidTouched = 0 }
		end
		local oreMuts = GameConfig.OreMutations
		if type(oreMuts) == "table" then
			local isSuper = node.Mutation == "Overcharged" or node.Mutation == "Supercharged"
			local voidChance = (tonumber(oreMuts.VoidTouched and oreMuts.VoidTouched.Chance) or 0.01) + voidProcBonus
			local prisChance = tonumber(oreMuts.Prismatic and oreMuts.Prismatic.Chance) or 0.025
			local moltenChance = (tonumber(oreMuts.Molten and oreMuts.Molten.Chance) or 0.06) + moltenProcBonus
			if isSuper then
				voidChance *= 3
			end
			local roll = math.random()
			if roll < voidChance then
				awardedMut = "VoidTouched"
			elseif roll < voidChance + prisChance then
				awardedMut = "Prismatic"
			elseif roll < voidChance + prisChance + moltenChance then
				awardedMut = "Molten"
			end
			if awardedMut then
				profile.MutatedOres[awardedMut] = math.max(0, math.floor(tonumber(profile.MutatedOres[awardedMut]) or 0)) + 1
			end
		end

		DataManager.SyncAttributes(player)
		AnalyticsTracker.LogStep(player, 4, "Mined_First_Ore")
		AnalyticsTracker.LogV2Step(player, profile, 4)
		-- Phase 11 FTUE: after first lane (step 2), mining advances toward craft
		DataManager.AdvanceFtueStep(player, 3)
		-- Coalesce ore awards so abrupt server death loses less quarry progress
		DataManager.RequestSaveSoon(player, 2.5)
		weakSpotByUserId[player.UserId] = nil

		feedbackEvent:FireClient(player, "Broke", node.Id, node.OreType, finalYield, node.Mutation, combo)
		if awardedMut then
			feedbackEvent:FireClient(player, "MutatedOre", awardedMut, node.OreType)
		end

		task.delay(oreDef.RespawnSeconds, function()
			if nodesById[node.Id] == node then
				node.Mutation = rollMutation(nil)
				node.HP = node.MaxHP
				node.RespawnAt = 0
				applyNodeVisualState(node, true)
			end
		end)
	else
		feedbackEvent:FireClient(player, "Hit", node.Id, node.HP, node.MaxHP, combo)
	end
end)
