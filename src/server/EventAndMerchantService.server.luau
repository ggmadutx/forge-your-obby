--!strict
local PhysicsService = game:GetService("PhysicsService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local DataManager = require(ServerScriptService.Server.DataManager)
local AnalyticsTracker = require(ServerScriptService.Server.AnalyticsTracker)
local SkyController = require(ServerScriptService.Server.SkyController)

local NPC_COLLISION_GROUP = "NpcVisitor"
local PLAYER_COLLISION_GROUP = "Players"
do
	pcall(function()
		PhysicsService:RegisterCollisionGroup(NPC_COLLISION_GROUP)
	end)
	pcall(function()
		PhysicsService:RegisterCollisionGroup(PLAYER_COLLISION_GROUP)
	end)
	pcall(function()
		PhysicsService:CollisionGroupSetCollidable(NPC_COLLISION_GROUP, PLAYER_COLLISION_GROUP, false)
		PhysicsService:CollisionGroupSetCollidable(NPC_COLLISION_GROUP, NPC_COLLISION_GROUP, false)
	end)
end

local function assignPlayerCollisionGroup(character: Model)
	for _, desc in ipairs(character:GetDescendants()) do
		if desc:IsA("BasePart") then
			desc.CollisionGroup = PLAYER_COLLISION_GROUP
		end
	end
	character.DescendantAdded:Connect(function(desc)
		if desc:IsA("BasePart") then
			desc.CollisionGroup = PLAYER_COLLISION_GROUP
		end
	end)
end

local function bindPlayerCollision(player: Player)
	if player.Character then
		assignPlayerCollisionGroup(player.Character)
	end
	player.CharacterAdded:Connect(assignPlayerCollisionGroup)
end

for _, plr in ipairs(Players:GetPlayers()) do
	bindPlayerCollision(plr)
end
Players.PlayerAdded:Connect(bindPlayerCollision)

-- Shared server-side BindableEvent helpers
local rebirthBindable = ServerScriptService:FindFirstChild("PlayerRebirthedEvent") :: BindableEvent?
if not rebirthBindable then
	rebirthBindable = Instance.new("BindableEvent")
	rebirthBindable.Name = "PlayerRebirthedEvent"
	rebirthBindable.Parent = ServerScriptService
end

local runEngagedBindable = ServerScriptService:FindFirstChild("ObbyRunEngaged") :: BindableEvent?
if not runEngagedBindable then
	runEngagedBindable = Instance.new("BindableEvent")
	runEngagedBindable.Name = "ObbyRunEngaged"
	runEngagedBindable.Parent = ServerScriptService
end

-- [ownerUserId][runnerUserId] = true after guest finishes that owner's course.
-- Cleared only when the owner (or runner) leaves — not on ClearObby/Rebirth —
-- so earned LikeObby eligibility survives course wipe until LikedOwnerIds claims it.
local engagedRunnersByOwnerId: { [number]: { [number]: boolean } } = {}

runEngagedBindable.Event:Connect(function(runnerUserId: any, ownerUserId: any)
	local runnerId = tonumber(runnerUserId)
	local ownerId = tonumber(ownerUserId)
	if not runnerId or not ownerId or runnerId == ownerId then
		return
	end
	engagedRunnersByOwnerId[ownerId] = engagedRunnersByOwnerId[ownerId] or {}
	engagedRunnersByOwnerId[ownerId][runnerId] = true
end)

Players.PlayerRemoving:Connect(function(player)
	local userId = player.UserId
	for ownerId, runners in pairs(engagedRunnersByOwnerId) do
		runners[userId] = nil
		if ownerId == userId then
			engagedRunnersByOwnerId[ownerId] = nil
		end
	end
end)

local claimOfflineFunc = Remotes.GetFunction("ClaimOfflineRewards")
local claimWeeklyGiftFunc = Remotes.GetFunction("ClaimWeeklyUpdateGift")
local buyMerchantFunc = Remotes.GetFunction("BuyMerchantItem")
local giftPieceFunc = Remotes.GetFunction("GiftObbyPiece")
local likeFunc = Remotes.GetFunction("LikeObby")
local buyUpgradeFunc = Remotes.GetFunction("BuyUpgrade")
local equipTrailFunc = Remotes.GetFunction("EquipTrail")
local rebirthFunc = Remotes.GetFunction("Rebirth")
local startForgeFunc = Remotes.GetFunction("StartForge")
local claimForgeFunc = Remotes.GetFunction("ClaimForge")
local startForgeAliasFunc = Remotes.GetFunction("StartForgeRecipe")
local claimForgeAliasFunc = Remotes.GetFunction("ClaimCompletedForge")
local verifyCourseFunc = Remotes.GetFunction("VerifyCourse")
local feedbackEvent = Remotes.GetEvent("ObbyFeedback")

local function getCurrentRotationIndex(): number
	return math.floor(workspace:GetServerTimeNow() / GameConfig.Merchant.RotationSeconds)
end

local function getActiveMerchantCatalog(rotationIdx: number)
	local weekly = tostring(ReplicatedStorage:GetAttribute("WeeklyFeaturedPiece") or "")
	return GameConfig.GetActiveMerchantCatalog(rotationIdx, weekly)
end

-- 1. Offline Reward Claim
claimOfflineFunc.OnServerInvoke = function(player: Player): (boolean, string)
	local claimed = DataManager.ClaimOfflineRewards(player)
	if not claimed then
		return false, "No offline rewards waiting.", 0, false
	end
	local muts = math.max(0, math.floor(tonumber(claimed.Mutations) or 0))
	local firstGrew = claimed.FirstLaneGrew == true
	local mutSuffix = if muts > 0 then (" · %d pieces mutated overnight"):format(muts) else ""
	local msg = if firstGrew
		then ("Overnight: your lane mutated (%d pieces) and visitors left +%d Trophies & +%d Iron. Walk the glow!"):format(
			math.max(1, muts),
			claimed.Trophies,
			claimed.Iron
		)
		else ("Claimed overnight rewards: +%d Trophies & +%d Iron from %d visitor runs%s."):format(
			claimed.Trophies,
			claimed.Iron,
			claimed.Runs,
			mutSuffix
		)
	if firstGrew then
		feedbackEvent:FireClient(player, "FirstLaneGrew", muts, claimed.Trophies, claimed.Iron, claimed.Runs)
	elseif muts > 0 then
		feedbackEvent:FireClient(player, "LaneGrewClaimed", muts, claimed.Trophies, claimed.Iron, claimed.Runs)
	end
	return true, msg, muts, firstGrew
end

-- 1c. Saturday Update Gift (once per UTC week)
claimWeeklyGiftFunc.OnServerInvoke = function(player: Player): (boolean, string)
	return DataManager.ClaimWeeklyUpdateGift(player)
end

-- 1b. Ancient Forge queue (time-gated recipes)
local function onStartForge(player: Player, recipeId: any): (boolean, string)
	if type(recipeId) ~= "string" then
		return false, "Invalid forge recipe."
	end
	return DataManager.StartForgeRecipe(player, recipeId)
end

local function onClaimForge(player: Player, slotIndex: any): (boolean, string)
	local idx = tonumber(slotIndex)
	if not idx or idx ~= idx or idx == math.huge or idx == -math.huge then
		return false, "Invalid forge slot."
	end
	return DataManager.ClaimCompletedForge(player, idx)
end

startForgeFunc.OnServerInvoke = onStartForge
claimForgeFunc.OnServerInvoke = onClaimForge
startForgeAliasFunc.OnServerInvoke = onStartForge
claimForgeAliasFunc.OnServerInvoke = onClaimForge

-- 2. 5-Minute Rotating Forge Merchant Purchase
buyMerchantFunc.OnServerInvoke = function(player: Player, itemId: any): (boolean, string)
	if type(itemId) ~= "string" then
		return false, "Invalid merchant item."
	end

	if DataManager.IsClaimingOffline(player) then
		return false, "Offline rewards still settling. Try again in a moment."
	end

	local profile = DataManager.GetProfile(player)
	if not profile then
		return false, "Profile still loading."
	end

	-- Phase 3: merchant / blueprints are mid-game flex — finish Heavy Push FTUE first
	local moments = if type(GameConfig.FirstMoments) == "table" then GameConfig.FirstMoments else nil
	local minFtue = if moments then math.max(0, math.floor(tonumber(moments.MerchantMinFtueStep) or 5)) else 5
	local ftueStep = math.max(0, math.floor(tonumber(profile.FtueStep) or 0))
	if ftueStep < minFtue then
		return false, "Finish Heavy Push training first — merchant unlocks after your first ability."
	end

	local rotIdx = getCurrentRotationIndex()
	local activeItems = getActiveMerchantCatalog(rotIdx)
	local selectedItem = nil
	for _, entry in ipairs(activeItems) do
		if entry.Id == itemId then
			selectedItem = entry
			break
		end
	end

	if not selectedItem then
		return false, "Item is not in the current 5-minute stock!"
	end

	profile.MerchantPurchases = profile.MerchantPurchases or { Rotation = rotIdx, Counts = {} }
	if profile.MerchantPurchases.Rotation ~= rotIdx then
		profile.MerchantPurchases.Rotation = rotIdx
		profile.MerchantPurchases.Counts = {}
	end

	local bought = profile.MerchantPurchases.Counts[itemId] or 0
	if bought >= selectedItem.BaseStock then
		return false, "Sold out for this rotation! Wait for next stock drop."
	end

	if profile.Currency.Trophies < selectedItem.TrophyCost then
		return false, ("Need %d Trophies (have %d)."):format(selectedItem.TrophyCost, profile.Currency.Trophies)
	end

	local pieceDef = GameConfig.ObbyPieces[itemId]
	if pieceDef and pieceDef.Unbuyable == true then
		return false, "That mastery piece cannot be bought."
	end

	if DataManager.IsProfileBusy(player) then
		return false, "Please wait for current save to finish."
	end
	DataManager.SetProfileBusy(player, true)

	local prevTrophies = profile.Currency.Trophies
	local prevBought = bought
	local prevObs = DataManager.GetMaterial(profile, "Obsidian")
	local prevTi = DataManager.GetMaterial(profile, "Titanium")
	local prevAether = DataManager.GetMaterial(profile, "AetherShard")
	local prevBp = profile.BlueprintInventory[itemId] or 0

	profile.Currency.Trophies -= selectedItem.TrophyCost
	profile.MerchantPurchases.Counts[itemId] = bought + 1

	if itemId == "VoidCrystalPack" then
		DataManager.SetMaterial(profile, "Obsidian", prevObs + 5)
		DataManager.SetMaterial(profile, "Titanium", prevTi + 10)
	elseif itemId == "AetherShardPack" then
		DataManager.SetMaterial(profile, "AetherShard", prevAether + 1)
	else
		profile.BlueprintInventory[itemId] = prevBp + 1
	end

	local saved = DataManager.SaveProfileNow(player)
	if not saved then
		profile.Currency.Trophies = prevTrophies
		profile.MerchantPurchases.Counts[itemId] = prevBought
		if itemId == "VoidCrystalPack" then
			DataManager.SetMaterial(profile, "Obsidian", prevObs)
			DataManager.SetMaterial(profile, "Titanium", prevTi)
		elseif itemId == "AetherShardPack" then
			DataManager.SetMaterial(profile, "AetherShard", prevAether)
		else
			local curBp = profile.BlueprintInventory[itemId] or 0
			profile.BlueprintInventory[itemId] = if curBp > 1 then curBp - 1 else nil
		end
		DataManager.SetProfileBusy(player, false)
		DataManager.SyncAttributes(player)
		return false, "Purchase failed to save. Please try again."
	end

	DataManager.SetProfileBusy(player, false)
	DataManager.SyncAttributes(player)
	return true, ("Purchased %s from Forge Merchant!"):format(selectedItem.Label)
end

-- 3. Blueprint Gifting Between Online Players
local giftingByUserId: { [number]: boolean } = {}

giftPieceFunc.OnServerInvoke = function(player: Player, targetUserId: any, pieceType: any): (boolean, string)
	local recipientId = tonumber(targetUserId)
	if not recipientId or recipientId == player.UserId or type(pieceType) ~= "string" then
		return false, "Select another player and a valid blueprint."
	end

	local giftPieceDef = GameConfig.ObbyPieces[pieceType]
	if not giftPieceDef then
		return false, "Invalid obby piece blueprint."
	end
	if giftPieceDef.Unbuyable == true then
		return false, "Mastery pieces cannot be gifted."
	end

	local senderProfile = DataManager.GetProfile(player)
	local recipient = Players:GetPlayerByUserId(recipientId)
	local recipientProfile = if recipient then DataManager.GetProfile(recipient) else nil
	if not senderProfile or not recipient or not recipientProfile then
		return false, "Recipient must be in your server."
	end

	local held = senderProfile.BlueprintInventory[pieceType] or 0
	if held <= 0 then
		return false, ("You don't have a stored %s blueprint to gift!"):format(pieceType)
	end

	if giftingByUserId[player.UserId] or giftingByUserId[recipientId] then
		return false, "Blueprint transfer already in progress."
	end

	if DataManager.IsProfileBusy(player) or DataManager.IsProfileBusy(recipient) then
		return false, "A save or transfer is already in progress. Please wait."
	end

	giftingByUserId[player.UserId] = true
	giftingByUserId[recipientId] = true
	DataManager.SetProfileBusy(player, true)
	DataManager.SetProfileBusy(recipient, true)

	-- Debit sender first so a leave mid-transfer cannot duplicate the blueprint
	senderProfile.BlueprintInventory[pieceType] = math.max(0, held - 1)
	local senderSaved = DataManager.SaveProfileNow(player)
	if not senderSaved then
		senderProfile.BlueprintInventory[pieceType] = held
		DataManager.SetProfileBusy(player, false)
		DataManager.SetProfileBusy(recipient, false)
		giftingByUserId[player.UserId] = nil
		giftingByUserId[recipientId] = nil
		DataManager.SyncAttributes(player)
		return false, "Gift failed to save on your profile. Transfer cancelled."
	end

	local prevRecipientHeld = recipientProfile.BlueprintInventory[pieceType] or 0
	recipientProfile.BlueprintInventory[pieceType] = prevRecipientHeld + 1
	local recipientSaved = DataManager.SaveProfileNow(recipient)
	if not recipientSaved then
		recipientProfile.BlueprintInventory[pieceType] = prevRecipientHeld
		senderProfile.BlueprintInventory[pieceType] = held
		local refundedSaved = DataManager.SaveProfileNow(player)
		DataManager.SetProfileBusy(recipient, false)
		giftingByUserId[recipientId] = nil
		DataManager.SyncAttributes(recipient)
		if refundedSaved then
			DataManager.SetProfileBusy(player, false)
			giftingByUserId[player.UserId] = nil
			DataManager.SyncAttributes(player)
			return false, "Recipient save failed. Blueprint restored."
		end
		-- Keep memory at disk debit so Place cannot spend a phantom blueprint; retry refund in background
		senderProfile.BlueprintInventory[pieceType] = math.max(0, held - 1)
		DataManager.SyncAttributes(player)
		task.spawn(function()
			local deadline = os.clock() + 12.0
			while player.Parent and os.clock() < deadline do
				senderProfile.BlueprintInventory[pieceType] = held
				if DataManager.SaveProfileNow(player) then
					DataManager.SetProfileBusy(player, false)
					giftingByUserId[player.UserId] = nil
					DataManager.SyncAttributes(player)
					return
				end
				senderProfile.BlueprintInventory[pieceType] = math.max(0, held - 1)
				task.wait(0.4)
			end
			DataManager.SetProfileBusy(player, false)
			giftingByUserId[player.UserId] = nil
		end)
		return false, "Recipient save failed; refund still flushing. Stay in-server—do not rejoin."
	end

	DataManager.SetProfileBusy(player, false)
	DataManager.SetProfileBusy(recipient, false)
	giftingByUserId[player.UserId] = nil
	giftingByUserId[recipientId] = nil
	DataManager.SyncAttributes(player)
	DataManager.SyncAttributes(recipient)
	feedbackEvent:FireClient(recipient, "GiftReceived", player.Name, pieceType)
	AnalyticsTracker.LogCustom(player, "BlueprintGiftSent")
	AnalyticsTracker.LogCustom(recipient, "BlueprintGiftReceived")
	return true, ("Gifted %s blueprint to %s!"):format(pieceType, recipient.Name)
end

-- 4. Upvote another player's obby (once per owner)
likeFunc.OnServerInvoke = function(player: Player, targetOwnerId: any): (boolean, string)
	local ownerId = tonumber(targetOwnerId)
	if not ownerId or ownerId == player.UserId then
		return false, "You can only upvote another player's obby!"
	end

	local runnerProfile = DataManager.GetProfile(player)
	local ownerPlayer = Players:GetPlayerByUserId(ownerId)
	local ownerProfile = if ownerPlayer then DataManager.GetProfile(ownerPlayer) else nil
	if not runnerProfile or not ownerProfile or not ownerPlayer then
		return false, "Course owner is not in this server."
	end

	-- Engagement survives ClearObby/Rebirth; allow claim even if the course was wiped after the finish
	local engaged = engagedRunnersByOwnerId[ownerId]
	if not engaged or not engaged[player.UserId] then
		return false, "Finish running this player's obby before upvoting it!"
	end

	local key = tostring(ownerId)
	if runnerProfile.LikedOwnerIds[key] then
		return false, ("Already upvoted %s's obby!"):format(ownerPlayer.Name)
	end

	if DataManager.IsProfileBusy(player) or DataManager.IsProfileBusy(ownerPlayer) then
		return false, "Please wait a moment and try upvoting again."
	end

	DataManager.SetProfileBusy(player, true)
	DataManager.SetProfileBusy(ownerPlayer, true)

	local prevLikes = ownerProfile.ObbyLikes
	local prevOwnerTrophies = ownerProfile.Currency.Trophies
	ownerProfile.ObbyLikes = prevLikes + 1
	ownerProfile.Currency.Trophies = prevOwnerTrophies + 1

	local ownerSaved = DataManager.SaveProfileNow(ownerPlayer)
	if not ownerSaved then
		ownerProfile.ObbyLikes = prevLikes
		ownerProfile.Currency.Trophies = prevOwnerTrophies
		DataManager.SetProfileBusy(player, false)
		DataManager.SetProfileBusy(ownerPlayer, false)
		DataManager.SyncAttributes(ownerPlayer)
		return false, "Could not save upvote royalty. Please try again."
	end

	runnerProfile.LikedOwnerIds[key] = true
	local likerSaved = DataManager.SaveProfileNow(player)
	if not likerSaved then
		runnerProfile.LikedOwnerIds[key] = nil
		ownerProfile.ObbyLikes = prevLikes
		ownerProfile.Currency.Trophies = prevOwnerTrophies
		local ownerRefunded = DataManager.SaveProfileNow(ownerPlayer)
		if not ownerRefunded then
			-- Disk still has the royalty; keep memory aligned and persist the like before releasing busy
			ownerProfile.ObbyLikes = prevLikes + 1
			ownerProfile.Currency.Trophies = prevOwnerTrophies + 1
			runnerProfile.LikedOwnerIds[key] = true
			local likeDeadline = os.clock() + 12.0
			local likePersisted = false
			while player.Parent and os.clock() < likeDeadline do
				if DataManager.SaveProfileNow(player) then
					likePersisted = true
					break
				end
				task.wait(0.35)
			end
			DataManager.SetProfileBusy(ownerPlayer, false)
			DataManager.SyncAttributes(player)
			DataManager.SyncAttributes(ownerPlayer)
			feedbackEvent:FireClient(ownerPlayer, "CreatorRoyalty", 1, player.Name .. " (Upvote)")
			if likePersisted then
				DataManager.SetProfileBusy(player, false)
				return true, ("Upvoted %s's obby! (%d Likes)"):format(ownerPlayer.Name, ownerProfile.ObbyLikes)
			end
			-- Keep liker busy while background retries so leave waits; LikedOwnerIds blocks in-session re-upvote
			task.spawn(function()
				local retryDeadline = os.clock() + 15.0
				while player.Parent and os.clock() < retryDeadline do
					if DataManager.SaveProfileNow(player) then
						break
					end
					task.wait(0.5)
				end
				DataManager.SetProfileBusy(player, false)
			end)
			return false, "Royalty saved, but like record is still flushing. Stay in-server—do not rejoin yet."
		end
		DataManager.SetProfileBusy(player, false)
		DataManager.SetProfileBusy(ownerPlayer, false)
		DataManager.SyncAttributes(player)
		DataManager.SyncAttributes(ownerPlayer)
		return false, "Could not finalize upvote record. Please try again."
	end

	DataManager.SetProfileBusy(player, false)
	DataManager.SetProfileBusy(ownerPlayer, false)
	DataManager.SyncAttributes(player)
	DataManager.SyncAttributes(ownerPlayer)
	feedbackEvent:FireClient(ownerPlayer, "CreatorRoyalty", 1, player.Name .. " (Upvote)")
	return true, ("Upvoted %s's obby! (%d Likes)"):format(ownerPlayer.Name, ownerProfile.ObbyLikes)
end

-- 5. Permanent trophy upgrades
buyUpgradeFunc.OnServerInvoke = function(player: Player, upgradeId: any): (boolean, string)
	if type(upgradeId) ~= "string" then
		return false, "Invalid upgrade."
	end

	if DataManager.IsClaimingOffline(player) then
		return false, "Offline rewards still settling. Try again in a moment."
	end

	local def = GameConfig.Upgrades[upgradeId]
	if type(def) ~= "table" then
		return false, "Unknown upgrade."
	end

	local profile = DataManager.GetProfile(player)
	if not profile then
		return false, "Profile still loading."
	end

	local currentTier = tonumber(profile.Upgrades[upgradeId]) or 1
	if currentTier >= def.MaxTier then
		return false, "Already at max tier."
	end

	local nextTier = currentTier + 1
	local cost = def.Costs[nextTier]
	if type(cost) ~= "number" or cost ~= cost or cost < 0 then
		return false, "Upgrade unavailable."
	end

	if profile.Currency.Trophies < cost then
		return false, ("Need %d Trophies (have %d)."):format(cost, profile.Currency.Trophies)
	end

	if DataManager.IsProfileBusy(player) then
		return false, "Please wait for current save to finish."
	end
	DataManager.SetProfileBusy(player, true)

	local prevTrophies = profile.Currency.Trophies
	local prevTier = currentTier
	profile.Currency.Trophies -= cost
	profile.Upgrades[upgradeId] = currentTier + 1

	local saved = DataManager.SaveProfileNow(player)
	if not saved then
		profile.Currency.Trophies = prevTrophies
		profile.Upgrades[upgradeId] = prevTier
		DataManager.SetProfileBusy(player, false)
		DataManager.SyncAttributes(player)
		return false, "Upgrade failed to save. Please try again."
	end

	DataManager.SetProfileBusy(player, false)
	DataManager.SyncAttributes(player)
	return true, ("%s upgraded to Tier %d!"):format(def.Name, currentTier + 1)
end

-- 6. Buy / equip cosmetic trails
equipTrailFunc.OnServerInvoke = function(player: Player, trailId: any): (boolean, string)
	if type(trailId) ~= "string" then
		return false, "Invalid trail."
	end

	if DataManager.IsClaimingOffline(player) then
		return false, "Offline rewards still settling. Try again in a moment."
	end

	local trailDef = GameConfig.Trails[trailId]
	if type(trailDef) ~= "table" then
		return false, "Unknown trail."
	end

	local profile = DataManager.GetProfile(player)
	if not profile then
		return false, "Profile still loading."
	end

	if trailId == "None" then
		if DataManager.IsProfileBusy(player) then
			return false, "Please wait for current save to finish."
		end
		DataManager.SetProfileBusy(player, true)
		local prevEquipped = profile.EquippedTrail
		profile.EquippedTrail = "None"
		local saved = DataManager.SaveProfileNow(player)
		if not saved then
			profile.EquippedTrail = prevEquipped
			DataManager.SetProfileBusy(player, false)
			DataManager.SyncAttributes(player)
			return false, "Trail update failed to save. Please try again."
		end
		DataManager.SetProfileBusy(player, false)
		DataManager.SyncAttributes(player)
		return true, "Trail unequipped."
	end

	if profile.OwnedTrails[trailId] ~= true then
		local cost = tonumber(trailDef.Cost) or 0
		if profile.Currency.Trophies < cost then
			return false, ("Need %d Trophies for %s."):format(cost, trailDef.Name)
		end
	end

	if DataManager.IsProfileBusy(player) then
		return false, "Please wait for current save to finish."
	end
	DataManager.SetProfileBusy(player, true)

	local prevTrophies = profile.Currency.Trophies
	local prevOwned = profile.OwnedTrails[trailId] == true
	local prevEquipped = profile.EquippedTrail

	if not prevOwned then
		profile.Currency.Trophies -= trailDef.Cost
		profile.OwnedTrails[trailId] = true
	end
	profile.EquippedTrail = trailId

	local saved = DataManager.SaveProfileNow(player)
	if not saved then
		profile.Currency.Trophies = prevTrophies
		profile.OwnedTrails[trailId] = if prevOwned then true else nil
		profile.EquippedTrail = prevEquipped
		DataManager.SetProfileBusy(player, false)
		DataManager.SyncAttributes(player)
		return false, "Trail update failed to save. Please try again."
	end

	DataManager.SetProfileBusy(player, false)
	DataManager.SyncAttributes(player)
	return true, ("Equipped %s!"):format(trailDef.Name)
end

-- 7. Soft rebirth: keep trophies/upgrades/trails/likes, reset grind loop
rebirthFunc.OnServerInvoke = function(player: Player): (boolean, string)
	local profile = DataManager.GetProfile(player)
	if not profile then
		return false, "Profile still loading."
	end

	local totalStats = (tonumber(profile.Stats.Upper) or 0)
		+ (tonumber(profile.Stats.Lower) or 0)
		+ (tonumber(profile.Stats.Cardio) or 0)
		+ (tonumber(profile.Stats.Core) or 0)
	local required = GameConfig.Rebirth.RequiredTotalStats
	if totalStats < required then
		return false, ("Need %d total stats (have %d)."):format(required, totalStats)
	end

	if DataManager.IsProfileBusy(player) then
		return false, "Please wait for current save to finish."
	end
	DataManager.SetProfileBusy(player, true)

	local prevRebirths = profile.Rebirths
	local prevStats = table.clone(profile.Stats)
	local prevMaterials = table.clone(if type(profile.Materials) == "table" then profile.Materials else {})
	local prevOres = table.clone(if type(profile.Ores) == "table" then profile.Ores else {})
	local prevMutated = table.clone(if type(profile.MutatedOres) == "table" then profile.MutatedOres else {})
	local prevOwnedEquip = table.clone(profile.OwnedEquipment)
	local prevGymEquip = table.clone(profile.GymEquipment)
	local prevAbilities = table.clone(profile.UnlockedAbilities)
	local prevSegments = table.clone(profile.ObbySegments)
	local prevBestTime = profile.BestTime
	local prevBestRunner = profile.BestRunner
	local prevCourseVerified = profile.CourseVerified == true
	local prevVerifiedBest = profile.VerifiedBestTime
	local prevBountyClaimed = if type(profile.BountyClaimedBy) == "table" then table.clone(profile.BountyClaimedBy) else {}

	profile.Rebirths += 1
	profile.Stats.Upper = 5
	profile.Stats.Lower = 5
	profile.Stats.Cardio = 5
	profile.Stats.Core = 5
	if type(profile.StatProgress) == "table" then
		profile.StatProgress.Upper = 0
		profile.StatProgress.Lower = 0
		profile.StatProgress.Cardio = 0
		profile.StatProgress.Core = 0
	end
	profile.StatProgress = { Upper = 0, Lower = 0, Cardio = 0, Core = 0 }
	for matKey, _ in pairs(GameConfig.Materials) do
		DataManager.SetMaterial(profile, matKey, 0)
	end
	if type(profile.MutatedOres) == "table" then
		profile.MutatedOres.Molten = 0
		profile.MutatedOres.Prismatic = 0
		profile.MutatedOres.VoidTouched = 0
	end
	table.clear(profile.OwnedEquipment)
	table.clear(profile.GymEquipment)
	table.clear(profile.UnlockedAbilities)
	-- Phase 12: keep first N pieces so lane identity survives soft rebirth.
	-- Ability-gated pieces softlock after abilities clear — downgrade those to StoneBlock.
	local keepN = math.max(0, math.floor(tonumber(GameConfig.Rebirth.KeepFirstPieces) or 5))
	local keptSegments = {}
	for i = 1, math.min(keepN, #prevSegments) do
		local seg = prevSegments[i]
		if type(seg) == "table" then
			local cloned = table.clone(seg)
			local rawType = tostring(cloned.Type or "")
			local resolved = GameConfig.ResolveObstacleId(rawType) or rawType
			local pieceDef = GameConfig.ObbyPieces[resolved]
			if type(pieceDef) == "table" and type(pieceDef.RequiredAbility) == "string" and pieceDef.RequiredAbility ~= "" then
				cloned.Type = "StoneBlock"
				cloned.Mutation = if type(cloned.Mutation) == "string" then cloned.Mutation else "Standard"
			end
			table.insert(keptSegments, cloned)
		elseif type(seg) == "string" then
			local resolved = GameConfig.ResolveObstacleId(seg) or seg
			local pieceDef = GameConfig.ObbyPieces[resolved]
			if type(pieceDef) == "table" and type(pieceDef.RequiredAbility) == "string" and pieceDef.RequiredAbility ~= "" then
				table.insert(keptSegments, "StoneBlock")
			else
				table.insert(keptSegments, seg)
			end
		end
	end
	profile.ObbySegments = keptSegments
	profile.BestTime = 0
	profile.BestRunner = ""
	-- Lane length changed — drop verified / bounty state
	profile.CourseVerified = false
	profile.VerifiedBestTime = nil
	profile.BountyClaimedBy = {}

	local saved = DataManager.SaveProfileNow(player)
	if not saved then
		profile.Rebirths = prevRebirths
		profile.Stats = prevStats
		profile.Materials = prevMaterials
		profile.Ores = prevOres
		profile.MutatedOres = prevMutated
		profile.OwnedEquipment = prevOwnedEquip
		profile.GymEquipment = prevGymEquip
		profile.UnlockedAbilities = prevAbilities
		profile.ObbySegments = prevSegments
		profile.BestTime = prevBestTime
		profile.BestRunner = prevBestRunner
		profile.CourseVerified = prevCourseVerified
		profile.VerifiedBestTime = prevVerifiedBest
		profile.BountyClaimedBy = prevBountyClaimed
		DataManager.SetProfileBusy(player, false)
		DataManager.SyncAttributes(player)
		return false, "Failed to save Rebirth. Please try again."
	end

	DataManager.SetProfileBusy(player, false)
	DataManager.SyncAttributes(player)
	rebirthBindable:Fire(player)
	local keptMsg = if #keptSegments > 0 then (" Kept first %d pieces."):format(#keptSegments) else ""
	return true, ("Rebirth complete! Now R%d — trophy payouts boosted.%s"):format(profile.Rebirths, keptMsg)
end

-- Arena Surge Weather Events (Replicated via Workspace Attributes)
workspace:SetAttribute("ActiveArenaEvent", "None")
workspace:SetAttribute("ActiveArenaEventDesc", "")
workspace:SetAttribute("ArenaEventEndsAt", 0)

-- Milestone 3 Chaos Event flags (ReplicatedStorage — never mutate Workspace.Gravity globally)
ReplicatedStorage:SetAttribute("ChaosEvent", "")
ReplicatedStorage:SetAttribute("ChaosEventSource", "")
ReplicatedStorage:SetAttribute("ChaosEventEndsAt", 0)
ReplicatedStorage:SetAttribute("ChaosTrophyFrenzyEndsAt", 0)
ReplicatedStorage:SetAttribute("ChaosLowGravityEndsAt", 0)

local activeChaosUntil = 0
local chaosGeneration = 0
local activeChaosName = ""
local chaosEndsByName: { [string]: number } = {} -- os.clock deadlines per event (do not clobber longer waves)
local chaosForceConn: RBXScriptConnection? = nil
local chaosForces: { [number]: { Force: VectorForce, Att: Attachment } } = {}
local chaosLiftFactor = 0.55
local arenaZeroGActive = false -- true while ZeroGravity arena surge loop is running
local isInObbyArena: (Vector3) -> boolean

local function clearChaosForce(userId: number)
	local entry = chaosForces[userId]
	if entry then
		entry.Force:Destroy()
		entry.Att:Destroy()
		chaosForces[userId] = nil
	end
end

local function clearAllChaosForces()
	for userId in pairs(chaosForces) do
		clearChaosForce(userId)
	end
end

local function isChaosLowGActive(): boolean
	return (chaosEndsByName.LowGravityMeteor or 0) > os.clock()
end

local function syncChaosAttributes(triggeredBy: string?)
	local now = os.clock()
	local bestUntil = 0
	local bestName = ""
	local lowGUntil = chaosEndsByName.LowGravityMeteor or 0
	local frenzyUntil = chaosEndsByName.TrophyFrenzy or 0

	for name, untilT in pairs(chaosEndsByName) do
		if untilT <= now then
			chaosEndsByName[name] = nil
		elseif untilT > bestUntil then
			bestUntil = untilT
			bestName = name
		end
	end

	-- Prefer TrophyFrenzy as the display/payout identity while it is still active
	if frenzyUntil > now then
		bestName = "TrophyFrenzy"
	elseif lowGUntil > now then
		bestName = "LowGravityMeteor"
	end

	activeChaosUntil = bestUntil
	activeChaosName = bestName

	local serverNow = workspace:GetServerTimeNow()
	ReplicatedStorage:SetAttribute("ChaosEvent", bestName)
	if triggeredBy then
		ReplicatedStorage:SetAttribute("ChaosEventSource", triggeredBy)
	elseif bestName == "" then
		ReplicatedStorage:SetAttribute("ChaosEventSource", "")
	end
	ReplicatedStorage:SetAttribute("ChaosEventEndsAt", if bestUntil > now then serverNow + (bestUntil - now) else 0)
	ReplicatedStorage:SetAttribute("ChaosTrophyFrenzyEndsAt", if frenzyUntil > now then serverNow + (frenzyUntil - now) else 0)
	ReplicatedStorage:SetAttribute("ChaosLowGravityEndsAt", if lowGUntil > now then serverNow + (lowGUntil - now) else 0)
	ReplicatedStorage:SetAttribute("ChaosGeneration", chaosGeneration)
end

local function ensureChaosLowG(player: Player)
	if arenaZeroGActive then
		clearChaosForce(player.UserId)
		return
	end

	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		clearChaosForce(player.UserId)
		return
	end

	local entry = chaosForces[player.UserId]
	if not entry or entry.Att.Parent ~= root then
		clearChaosForce(player.UserId)
		local att = Instance.new("Attachment")
		att.Name = "ChaosLowGAtt"
		att.Parent = root

		local force = Instance.new("VectorForce")
		force.Name = "ChaosLowGForce"
		force.Attachment0 = att
		force.RelativeTo = Enum.ActuatorRelativeTo.World
		force.ApplyAtCenterOfMass = true
		force.Parent = root

		entry = { Force = force, Att = att }
		chaosForces[player.UserId] = entry
	end

	entry.Force.Force = Vector3.new(0, root.AssemblyMass * workspace.Gravity * chaosLiftFactor, 0)
end

local function refreshChaosLowGLoop()
	if isChaosLowGActive() then
		if chaosForceConn then
			return
		end
		local chaosDef = GameConfig.ChaosEvents.LowGravityMeteor
		chaosLiftFactor = if chaosDef then (tonumber(chaosDef.LiftFactor) or 0.55) else 0.55
		chaosForceConn = RunService.Heartbeat:Connect(function()
			if not isChaosLowGActive() then
				clearAllChaosForces()
				return
			end
			for _, plr in ipairs(Players:GetPlayers()) do
				local character = plr.Character
				local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
				-- Gate vs arena ZeroGravity so lift forces never stack (~1.07g upward)
				if root and isInObbyArena(root.Position) and not arenaZeroGActive then
					ensureChaosLowG(plr)
				else
					clearChaosForce(plr.UserId)
				end
			end
		end)
	else
		if chaosForceConn then
			chaosForceConn:Disconnect()
			chaosForceConn = nil
		end
		clearAllChaosForces()
	end
end

local function pruneExpiredChaosEvents()
	local now = os.clock()
	for name, untilT in pairs(chaosEndsByName) do
		if untilT <= now + 0.05 then
			chaosEndsByName[name] = nil
		end
	end
	syncChaosAttributes(nil)
	refreshChaosLowGLoop()
	if activeChaosName == "" then
		ReplicatedStorage:SetAttribute("ChaosEventSource", "")
	end
end

local meteorRainGeneration = 0

local function startMeteorRainForWave(eventUntil: number)
	local chaosDef = GameConfig.ChaosEvents.LowGravityMeteor
	local rain = if chaosDef and type(chaosDef.MeteorRain) == "table" then chaosDef.MeteorRain else nil
	if not rain then
		return
	end

	meteorRainGeneration += 1
	local myRain = meteorRainGeneration
	local interval = math.max(2, tonumber(rain.IntervalSeconds) or 7)
	local matId = if type(rain.Material) == "string" then rain.Material else "AetherShard"
	local amount = math.max(1, math.floor(tonumber(rain.Amount) or 1))
	local chance = math.clamp(tonumber(rain.Chance) or 0.55, 0, 1)

	task.spawn(function()
		while myRain == meteorRainGeneration and os.clock() < eventUntil do
			task.wait(interval)
			if myRain ~= meteorRainGeneration or os.clock() >= eventUntil then
				break
			end
			if (chaosEndsByName.LowGravityMeteor or 0) <= os.clock() then
				break
			end
			for _, plr in ipairs(Players:GetPlayers()) do
				local character = plr.Character
				local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
				if root and isInObbyArena(root.Position) and math.random() <= chance then
					local profile = DataManager.GetProfile(plr)
					if profile and not DataManager.IsProfileBusy(plr) then
						local timedDouble = (tonumber(plr:GetAttribute("DoubleOreUntil")) or 0) > os.time()
						local passMult = if plr:GetAttribute("Gamepass_DoubleOres") == true or timedDouble
							then (tonumber(GameConfig.Monetization.DoubleOreMultiplier) or 2)
							else 1
						local grant = math.max(1, math.floor(amount * passMult + 0.5))
						DataManager.AddMaterial(profile, matId, grant)
						DataManager.SyncAttributes(plr)
						DataManager.RequestSaveSoon(plr, 3)
						feedbackEvent:FireClient(plr, "Info", 0, ("Meteor shard! +%d %s"):format(grant, matId))
					end
				end
			end
		end
	end)
end

local function grantChaosParticipationRewards(eventName: string)
	local loot = if type(GameConfig.ChaosParticipation) == "table" then GameConfig.ChaosParticipation else nil
	if not loot then
		return
	end
	local trophyGrant = math.max(0, math.floor(tonumber(loot.Trophies) or 0))
	local chargeGrant = math.max(0, math.floor(tonumber(loot.PrestigeCharges) or 0))
	local progress = if type(GameConfig.PrestigeProgress) == "table" then GameConfig.PrestigeProgress else nil
	if chargeGrant <= 0 and progress then
		chargeGrant = math.max(0, math.floor(tonumber(progress.ChargesOnChaosWindow) or 0))
	end
	local mats = if type(loot.Materials) == "table" then loot.Materials else nil
	local chaosDef = GameConfig.ChaosEvents[eventName]
	local eventLabel = if chaosDef then tostring(chaosDef.Name or eventName) else eventName

	for _, plr in ipairs(Players:GetPlayers()) do
		task.spawn(function()
			local deadline = os.clock() + 8
			while os.clock() < deadline do
				local profile = DataManager.GetProfile(plr)
				if profile and not DataManager.IsProfileBusy(plr) then
					DataManager.SetProfileBusy(plr, true)
					local prevTrophies = profile.Currency.Trophies or 0
					local prevMats = if mats then DataManager.SnapshotMaterials(profile, mats) else nil
					if trophyGrant > 0 then
						profile.Currency.Trophies = prevTrophies + trophyGrant
					end
					if mats then
						for matId, qty in pairs(mats) do
							DataManager.AddMaterial(profile, tostring(matId), math.max(0, math.floor(tonumber(qty) or 0)))
						end
					end
					local saved = DataManager.SaveProfileNow(plr)
					if not saved then
						profile.Currency.Trophies = prevTrophies
						if prevMats then
							DataManager.RestoreMaterials(profile, prevMats)
						end
						DataManager.SetProfileBusy(plr, false)
						DataManager.SyncAttributes(plr)
						return
					end
					DataManager.SetProfileBusy(plr, false)
					DataManager.SyncAttributes(plr)
					local bits = { eventLabel }
					if trophyGrant > 0 then
						table.insert(bits, ("+%d Trophies"):format(trophyGrant))
					end
					feedbackEvent:FireClient(plr, "Info", 0, ("Chaos loot: %s"):format(table.concat(bits, " · ")))
					if chargeGrant > 0 then
						local ok, msg, grantedRelic = DataManager.AddPrestigeCharges(plr, chargeGrant, "Chaos window")
						if ok and type(msg) == "string" then
							feedbackEvent:FireClient(plr, "Info", 0, msg)
							if type(grantedRelic) == "string" and grantedRelic ~= "" then
								local relicDef = if type(GameConfig.PrestigeRelics) == "table" then GameConfig.PrestigeRelics[grantedRelic] else nil
								local rLabel = if type(relicDef) == "table" and type(relicDef.Label) == "string" then relicDef.Label else grantedRelic
								feedbackEvent:FireClient(plr, "Info", 0, ("Relic forged: %s"):format(rLabel))
							end
						end
					end
					return
				end
				task.wait(0.2)
			end
		end)
	end
end

local function activateChaosEvent(eventName: string, durationSeconds: number, triggeredBy: string)
	local duration = math.max(1, math.floor(tonumber(durationSeconds) or 1))
	chaosGeneration += 1

	local newUntil = os.clock() + duration
	local prevUntil = chaosEndsByName[eventName] or 0
	local wasFresh = prevUntil <= os.clock()
	-- Extend this event's own deadline; never shorten an already-longer wave of the same type
	if newUntil > prevUntil then
		chaosEndsByName[eventName] = newUntil
	end
	local eventUntil = chaosEndsByName[eventName] or newUntil

	syncChaosAttributes(triggeredBy)
	refreshChaosLowGLoop()

	if eventName == "LowGravityMeteor" then
		startMeteorRainForWave(eventUntil)
	end

	-- Visual mood for every chaos type (day cycle pauses while hold is active)
	SkyController.BeginChaosMood(eventName)

	for _, plr in ipairs(Players:GetPlayers()) do
		local chaosDef = GameConfig.ChaosEvents[eventName]
		local label = if chaosDef then tostring(chaosDef.Name or eventName) else eventName
		local desc = if chaosDef then tostring(chaosDef.Desc or "") else ""
		local sourceBit = if triggeredBy ~= "" then (" · " .. triggeredBy) else ""
		feedbackEvent:FireClient(plr, "ArenaEventStarted", label, (desc ~= "" and desc or "Chaos window") .. sourceBit)
	end

	-- Participation loot only on a fresh open (not paid re-extend mid-wave)
	if wasFresh then
		grantChaosParticipationRewards(eventName)
	end

	-- Per-event expiry so a short LowGravity cannot ride a longer TrophyFrenzy timer
	local eventClearDelay = math.max(0.05, eventUntil - os.clock())
	task.delay(eventClearDelay, function()
		local untilT = chaosEndsByName[eventName]
		if untilT and untilT <= os.clock() + 0.05 then
			chaosEndsByName[eventName] = nil
		end
		pruneExpiredChaosEvents()
		-- Restore day/night cycle mood only when no chaos remains
		if activeChaosName == "" then
			SkyController.EndChaosMood()
		else
			SkyController.BeginChaosMood(activeChaosName)
		end
	end)
end

-- Single authoritative chaos bus (MonetizationService / WorldBuilder / arena surge)
local function ensureTriggerChaosBindable(): BindableEvent
	local existing = ServerScriptService:FindFirstChild("TriggerChaosBindable") :: BindableEvent?
	if existing then
		return existing
	end
	-- Migrate legacy name if present
	local legacy = ServerScriptService:FindFirstChild("ActivateChaosEvent") :: BindableEvent?
	if legacy then
		legacy.Name = "TriggerChaosBindable"
		return legacy
	end
	local bindable = Instance.new("BindableEvent")
	bindable.Name = "TriggerChaosBindable"
	bindable.Parent = ServerScriptService
	return bindable
end

local triggerChaosBindable = ensureTriggerChaosBindable()
triggerChaosBindable.Event:Connect(function(eventName: any, durationSeconds: any, triggeredBy: any)
	if type(eventName) ~= "string" or eventName == "" then
		return
	end
	local duration = tonumber(durationSeconds) or 60
	local source = if type(triggeredBy) == "string" and triggeredBy ~= "" then triggeredBy else "Unknown"
	activateChaosEvent(eventName, duration, source)
end)

-- ZeroGravity is arena-scoped via VectorForce (not workspace.Gravity)
local arenaZeroGForces: { [number]: { Force: VectorForce, Att: Attachment } } = {}
local ZERO_G_LIFT = 0.52 -- counteract 52% of gravity → ~48% effective weight

local function clearArenaZeroG(userId: number)
	local entry = arenaZeroGForces[userId]
	if entry then
		entry.Force:Destroy()
		entry.Att:Destroy()
		arenaZeroGForces[userId] = nil
	end
end

local function clearAllArenaZeroG()
	for userId in pairs(arenaZeroGForces) do
		clearArenaZeroG(userId)
	end
end

isInObbyArena = function(pos: Vector3): boolean
	local root = workspace:FindFirstChild("PlayerObbies")
	if not root then
		return false
	end

	for _, folder in ipairs(root:GetChildren()) do
		if folder:IsA("Folder") then
			local startPad = folder:FindFirstChild("StartPad") :: BasePart?
			if startPad then
				local origin = startPad.Position
				local pieceCount = 0
				for _, child in ipairs(folder:GetChildren()) do
					if child:IsA("BasePart") and child:GetAttribute("SegmentIndex") ~= nil then
						pieceCount += 1
					end
				end

				local minX = origin.X - 10
				local maxX = origin.X + 10
				local minY = origin.Y - 4
				local maxY = origin.Y + 24
				local minZ = origin.Z - (pieceCount + 2) * 12 - 8
				local maxZ = origin.Z + 8

				if pos.X >= minX and pos.X <= maxX
					and pos.Y >= minY and pos.Y <= maxY
					and pos.Z >= minZ and pos.Z <= maxZ
				then
					return true
				end
			end
		end
	end

	return false
end

local function ensureArenaZeroG(player: Player)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		clearArenaZeroG(player.UserId)
		return
	end

	local entry = arenaZeroGForces[player.UserId]
	if not entry or entry.Att.Parent ~= root then
		clearArenaZeroG(player.UserId)
		local att = Instance.new("Attachment")
		att.Name = "ArenaZeroGAtt"
		att.Parent = root

		local force = Instance.new("VectorForce")
		force.Name = "ArenaZeroGForce"
		force.Attachment0 = att
		force.RelativeTo = Enum.ActuatorRelativeTo.World
		force.ApplyAtCenterOfMass = true
		force.Parent = root

		entry = { Force = force, Att = att }
		arenaZeroGForces[player.UserId] = entry
	end

	entry.Force.Force = Vector3.new(0, root.AssemblyMass * workspace.Gravity * ZERO_G_LIFT, 0)
end

Players.PlayerRemoving:Connect(function(player)
	clearArenaZeroG(player.UserId)
	clearChaosForce(player.UserId)
end)

-- Phase 13: publish weekly theme attributes for HUD / merchant highlight
local function publishWeeklyOps()
	local theme = GameConfig.GetWeeklyOpsTheme()
	if theme then
		ReplicatedStorage:SetAttribute("WeeklyThemeId", tostring(theme.Id or ""))
		ReplicatedStorage:SetAttribute("WeeklyThemeLabel", tostring(theme.Label or ""))
		ReplicatedStorage:SetAttribute("WeeklyFeaturedPiece", tostring(theme.FeaturedPiece or ""))
		ReplicatedStorage:SetAttribute("WeeklyArenaPrefer", tostring(theme.ArenaPrefer or ""))
	end
end
publishWeeklyOps()
task.spawn(function()
	while true do
		task.wait(3600)
		publishWeeklyOps()
	end
end)

task.spawn(function()
	while true do
		task.wait(GameConfig.ArenaEvents.IntervalSeconds)
		local pool = GameConfig.ArenaEvents.Pool
		local chosen = pool[math.random(1, #pool)]
		-- Prefer weekly themed arena ~50% of surges
		local preferId = tostring(ReplicatedStorage:GetAttribute("WeeklyArenaPrefer") or "")
		if preferId ~= "" and math.random() < 0.5 then
			for _, entry in ipairs(pool) do
				if entry.Id == preferId then
					chosen = entry
					break
				end
			end
		end
		local endsAt = workspace:GetServerTimeNow() + GameConfig.ArenaEvents.DurationSeconds

		workspace:SetAttribute("ActiveArenaEvent", chosen.Id)
		workspace:SetAttribute("ActiveArenaEventDesc", chosen.Desc)
		workspace:SetAttribute("ArenaEventEndsAt", endsAt)

		local zeroGConn: RBXScriptConnection? = nil
		local arenaHeldSky = false
		if chosen.Id == "ZeroGravity" then
			arenaZeroGActive = true
			clearAllChaosForces() -- never stack arena ZeroG with chaos LowGravity lifts
			zeroGConn = RunService.Heartbeat:Connect(function()
				for _, plr in ipairs(Players:GetPlayers()) do
					local character = plr.Character
					local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
					-- Prefer arena ZeroG while surge is active; chaos low-g loop self-gates via arenaZeroGActive
					if root and isInObbyArena(root.Position) then
						ensureArenaZeroG(plr)
					else
						clearArenaZeroG(plr.UserId)
					end
				end
			end)
		elseif chosen.Id == "SolarFlare" and activeChaosName == "" then
			-- Warm flare look without starting a chaos payout window
			SkyController.BeginChaosMood("SolarFlare")
			arenaHeldSky = true
		end

		for _, plr in ipairs(Players:GetPlayers()) do
			feedbackEvent:FireClient(plr, "ArenaEventStarted", chosen.Name, chosen.Desc)
		end

		task.wait(GameConfig.ArenaEvents.DurationSeconds)

		if zeroGConn then
			zeroGConn:Disconnect()
			zeroGConn = nil
		end
		arenaZeroGActive = false
		clearAllArenaZeroG()
		refreshChaosLowGLoop() -- resume chaos low-g if a paid LowGravityMeteor is still active

		if arenaHeldSky and activeChaosName == "" then
			SkyController.EndChaosMood()
		end

		workspace:SetAttribute("ActiveArenaEvent", "None")
		workspace:SetAttribute("ActiveArenaEventDesc", "")
		workspace:SetAttribute("ArenaEventEndsAt", 0)
	end
end)

-- Free server chaos windows (see GameConfig.ChaosSchedule). Paid shop still fires immediately.
task.spawn(function()
	local schedule = if type(GameConfig.ChaosSchedule) == "table" then GameConfig.ChaosSchedule else nil
	if not schedule or schedule.Enabled ~= true then
		return
	end
	local firstDelay = math.max(30, tonumber(schedule.FirstDelaySeconds) or 180)
	local interval = math.max(60, tonumber(schedule.IntervalSeconds) or 540)
	local minPlayers = math.max(1, math.floor(tonumber(schedule.MinPlayers) or 1))
	local nightMeteorChance = math.clamp(tonumber(schedule.NightMeteorChance) or 0.7, 0, 1)
	local dayFrenzyChance = math.clamp(tonumber(schedule.DayFrenzyChance) or 0.75, 0, 1)

	task.wait(firstDelay)
	while true do
		if #Players:GetPlayers() >= minPlayers and activeChaosName == "" then
			local phase = SkyController.GetCyclePhase()
			local eventName = "TrophyFrenzy"
			if phase == "Night" then
				eventName = if math.random() < nightMeteorChance then "LowGravityMeteor" else "TrophyFrenzy"
			else
				eventName = if math.random() < dayFrenzyChance then "TrophyFrenzy" else "LowGravityMeteor"
			end

			local chaosDef = GameConfig.ChaosEvents[eventName]
			local duration = if chaosDef then (tonumber(chaosDef.DurationSeconds) or 90) else 90
			if eventName == "TrophyFrenzy" and chaosDef then
				duration = tonumber(chaosDef.ScheduleDurationSeconds) or duration
			end
			activateChaosEvent(eventName, duration, "ServerSchedule")
		end
		task.wait(interval)
	end
end)

-- Course Verification (marks a lane as skill-checked; cannot be bought)
verifyCourseFunc.OnServerInvoke = function(player: Player): (boolean, string)
	local profile = DataManager.GetProfile(player)
	if not profile then
		return false, "Profile still loading."
	end

	if DataManager.IsProfileBusy(player) then
		return false, "Please wait for current save to finish."
	end

	local segments = if type(profile.ObbySegments) == "table" then profile.ObbySegments else {}
	local minPieces = tonumber(GameConfig.CourseVerification.MinPieces) or 5
	if #segments < minPieces then
		return false, ("Need at least %d pieces to verify (have %d)."):format(minPieces, #segments)
	end

	if profile.CourseVerified == true then
		return true, "Course already verified."
	end

	-- Must have cleared this course yourself (BestTime set on own-lane clear) — blocks remote exploit grants
	local best = tonumber(profile.BestTime) or 0
	if best <= 0 then
		return false, "Clear your own lane once before verifying."
	end

	-- Own-lane clear already auto-verifies in ObbyService; this path is a manual re-check only
	return true, "Course already qualifies — finish your lane to lock verification."
end

-- Live NPC Visitor Runners (Keep player lanes alive even in small servers)
local NPC_COOLDOWN_SECONDS = 180
local MIN_NPC_COURSE_PIECES = 2
local FINISH_REACH = 10

local lastNpcPayoutByOwnerId: { [number]: number } = {}
local lastNpcAttemptByOwnerId: { [number]: number } = {}
local activeNpcRunByOwnerId: { [number]: boolean } = {}

local npcFolder = workspace:FindFirstChild("NpcVisitors") :: Folder?
if not npcFolder then
	npcFolder = Instance.new("Folder")
	npcFolder.Name = "NpcVisitors"
	npcFolder.Parent = workspace
end

local NPC_NAMES = { "BuilderBot", "ObbyPro_99", "GemHunter", "SpeedRunnerX", "ForgeNovice" }

local function getOrderedLanePieces(laneFolder: Folder, segmentCount: number): { BasePart }?
	local byIndex: { [number]: BasePart } = {}
	for _, child in ipairs(laneFolder:GetChildren()) do
		if child:IsA("BasePart") then
			local idx = tonumber(child:GetAttribute("SegmentIndex"))
			if idx and idx >= 1 and idx <= segmentCount then
				byIndex[idx] = child
			end
		end
	end

	local ordered: { BasePart } = {}
	for i = 1, segmentCount do
		local piece = byIndex[i]
		if not piece then
			return nil
		end
		table.insert(ordered, piece)
	end
	return ordered
end

-- NPCs have no abilities — any RequiredAbility piece blocks visitor runs
local function laneHasUnclearedAbilityGate(_ownerPlayer: Player, profile: any): boolean
	for _, segment in ipairs(profile.ObbySegments) do
		local pType = if type(segment) == "table" then tostring(segment.Type) else tostring(segment)
		local pieceDef = GameConfig.ObbyPieces[pType]
		if pieceDef and type(pieceDef.RequiredAbility) == "string" and pieceDef.RequiredAbility ~= "" then
			return true
		end
	end
	return false
end

local function moveNpcToPoint(hum: Humanoid, root: BasePart, targetPos: Vector3, maxSeconds: number): boolean
	local reached = false
	local conn = hum.MoveToFinished:Connect(function(ok: boolean)
		if ok then
			reached = true
		end
	end)

	hum:MoveTo(targetPos)
	local deadline = os.clock() + maxSeconds
	while not reached and os.clock() < deadline and root.Parent and hum.Parent do
		if (root.Position - targetPos).Magnitude <= 4.5 then
			reached = true
			break
		end
		task.wait(0.1)
	end

	conn:Disconnect()
	return reached or (root.Parent ~= nil and (root.Position - targetPos).Magnitude <= 6.0)
end

local function spawnNpcRunOnLane(ownerPlayer: Player)
	local ownerId = ownerPlayer.UserId
	local previousAttempt = lastNpcAttemptByOwnerId[ownerId]
	local previousPayout = lastNpcPayoutByOwnerId[ownerId]

	local profile = DataManager.GetProfile(ownerPlayer)
	if not profile or #profile.ObbySegments < MIN_NPC_COURSE_PIECES then
		return
	end

	-- Skip gated lanes before stamping cooldown so they don't starve valid courses
	if laneHasUnclearedAbilityGate(ownerPlayer, profile) then
		return
	end

	local now = os.clock()
	if activeNpcRunByOwnerId[ownerId] then
		return
	end
	if (previousPayout and (now - previousPayout) < NPC_COOLDOWN_SECONDS)
		or (previousAttempt and (now - previousAttempt) < NPC_COOLDOWN_SECONDS)
	then
		return
	end

	local obbyRoot = workspace:FindFirstChild("PlayerObbies")
	local laneFolder = obbyRoot and obbyRoot:FindFirstChild("Obby_" .. tostring(ownerId))
	local startPad = laneFolder and laneFolder:FindFirstChild("StartPad") :: BasePart?
	local finishPad = laneFolder and laneFolder:FindFirstChild("FinishTrophyPad") :: BasePart?
	if not laneFolder or not startPad or not finishPad then
		return
	end

	-- Phase 14: skip NPC spawn if no real player is near the lane (cull far traffic)
	local NPC_VIEW_DISTANCE = 180
	local someoneNearby = false
	for _, plr in ipairs(Players:GetPlayers()) do
		local root = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root and (root.Position - startPad.Position).Magnitude <= NPC_VIEW_DISTANCE then
			someoneNearby = true
			break
		end
	end
	if not someoneNearby then
		return
	end

	if not getOrderedLanePieces(laneFolder, #profile.ObbySegments) then
		return
	end

	activeNpcRunByOwnerId[ownerId] = true
	-- Stamp attempt at spawn so fails still cool down (prevents 45s respawn spam on blocked lanes)
	lastNpcAttemptByOwnerId[ownerId] = os.clock()

	local npc = Instance.new("Model")
	npc.Name = NPC_NAMES[math.random(1, #NPC_NAMES)]

	local torso = Instance.new("Part")
	torso.Name = "HumanoidRootPart"
	torso.Size = Vector3.new(2, 2.5, 1.2)
	torso.Position = startPad.Position + Vector3.new(0, 3, 0)
	torso.Color = Color3.fromHSV(math.random(), 0.75, 0.95)
	torso.Material = Enum.Material.SmoothPlastic
	torso.CanCollide = true
	torso.Anchored = false
	torso.CollisionGroup = NPC_COLLISION_GROUP
	torso.Parent = npc

	local head = Instance.new("Part")
	head.Name = "Head"
	head.Shape = Enum.PartType.Ball
	head.Size = Vector3.new(1.5, 1.5, 1.5)
	head.Position = torso.Position + Vector3.new(0, 2, 0)
	head.Color = Color3.fromRGB(255, 225, 185)
	head.CanCollide = false
	head.Massless = true
	head.CollisionGroup = NPC_COLLISION_GROUP
	head.Parent = npc

	local weld = Instance.new("WeldConstraint")
	weld.Part0 = torso
	weld.Part1 = head
	weld.Parent = torso

	local hum = Instance.new("Humanoid")
	hum.WalkSpeed = 16
	hum.HipHeight = 1.25
	hum.Parent = npc
	npc.PrimaryPart = torso
	npc.Parent = npcFolder

	task.spawn(function()
		local completedAll = true
		local segmentsCount = #profile.ObbySegments

		for i = 1, segmentsCount do
			if not npc.Parent or not ownerPlayer.Parent then
				completedAll = false
				break
			end
			local segType = if type(profile.ObbySegments[i]) == "table"
				then tostring(profile.ObbySegments[i].Type)
				else tostring(profile.ObbySegments[i])
			local segPart = laneFolder:FindFirstChild(("Piece_%d_%s"):format(i, segType)) :: BasePart?
			local targetPos = if segPart
				then segPart.Position + Vector3.new(0, (segPart.Size.Y * 0.5) + 2.5, 0)
				else Vector3.new(startPad.Position.X, startPad.Position.Y + 3, startPad.Position.Z - (i * 12))

			if not moveNpcToPoint(hum, torso, targetPos, 2.5) then
				completedAll = false
				break
			end
		end

		if completedAll and npc.Parent and ownerPlayer.Parent then
			local finishTarget = finishPad.Position + Vector3.new(0, 2.5, 0)
			if moveNpcToPoint(hum, torso, finishTarget, 2.5) and (torso.Position - finishPad.Position).Magnitude <= 10 then
				local npcName = npc.Name
				local targetOwnerId = ownerPlayer.UserId
				if npc.Parent then
					npc:Destroy()
				end
				task.spawn(function()
					local retryDeadline = os.clock() + 30.0
					while os.clock() < retryDeadline do
						local currentOwner = Players:GetPlayerByUserId(targetOwnerId)
						if not currentOwner or not currentOwner.Parent then
							activeNpcRunByOwnerId[targetOwnerId] = nil
							return
						end
						local currentProfile = DataManager.GetProfile(currentOwner)
						if currentProfile
							and not DataManager.IsProfileBusy(currentOwner)
							and #currentProfile.ObbySegments >= 2
							and not laneHasUnclearedAbilityGate(currentOwner, currentProfile)
						then
							DataManager.SetProfileBusy(currentOwner, true)
							local royalty, prevRoyaltyRemainder = DataManager.CalculateCreatorRoyalty(currentOwner, currentProfile)
							currentProfile.Currency.Trophies += royalty
							local saved = DataManager.SaveProfileNow(currentOwner)

							if saved then
								lastNpcAttemptByOwnerId[targetOwnerId] = os.clock()
								lastNpcPayoutByOwnerId[targetOwnerId] = os.clock()
								activeNpcRunByOwnerId[targetOwnerId] = nil
								DataManager.SetProfileBusy(currentOwner, false)
								DataManager.SyncAttributes(currentOwner)
								feedbackEvent:FireClient(currentOwner, "NpcRoyalty", royalty, npcName)
								-- Explicit NPC metric — never alias as Guest*
								AnalyticsTracker.LogCustom(currentOwner, "NpcLaneCleared", royalty)
								return
							end

							currentProfile.Currency.Trophies = math.max(0, (currentProfile.Currency.Trophies or 0) - royalty)
							currentProfile.VIPRoyaltyRemainder = prevRoyaltyRemainder
							DataManager.SetProfileBusy(currentOwner, false)
							DataManager.SyncAttributes(currentOwner)
						end
						task.wait(0.5)
					end
					lastNpcAttemptByOwnerId[targetOwnerId] = nil
					activeNpcRunByOwnerId[targetOwnerId] = nil
				end)
				return
			end
		end

		lastNpcAttemptByOwnerId[ownerPlayer.UserId] = os.clock()
		activeNpcRunByOwnerId[ownerPlayer.UserId] = nil
		if npc.Parent then
			npc:Destroy()
		end
	end)
end

task.spawn(function()
	while true do
		task.wait(45)
		local eligible = {}
		for _, plr in ipairs(Players:GetPlayers()) do
			local prof = DataManager.GetProfile(plr)
			local lastAttempt = lastNpcAttemptByOwnerId[plr.UserId]
			local lastPayout = lastNpcPayoutByOwnerId[plr.UserId]
			local now = os.clock()
			local cooldownClear = (not lastAttempt or (now - lastAttempt) >= NPC_COOLDOWN_SECONDS)
				and (not lastPayout or (now - lastPayout) >= NPC_COOLDOWN_SECONDS)
			if prof
				and #prof.ObbySegments >= 2
				and not laneHasUnclearedAbilityGate(plr, prof)
				and not activeNpcRunByOwnerId[plr.UserId]
				and cooldownClear
			then
				table.insert(eligible, plr)
			end
		end
		if #eligible > 0 then
			local targetOwner = eligible[math.random(1, #eligible)]
			spawnNpcRunOnLane(targetOwner)
		end
	end
end)
