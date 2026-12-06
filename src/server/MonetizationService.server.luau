--!strict
-- Handles Gamepasses, Dev Products, and strict unbuyable prestige protection.

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local DataManager = require(script.Parent:WaitForChild("DataManager"))

local feedbackEvent = Remotes.GetEvent("ObbyFeedback")

local function getTriggerChaosBindable(): BindableEvent
	local existing = ServerScriptService:FindFirstChild("TriggerChaosBindable") :: BindableEvent?
	if existing then
		return existing
	end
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

local triggerChaosBindable = getTriggerChaosBindable()

local GAMEPASSES = GameConfig.Monetization.Gamepasses
local DEV_PRODUCTS = GameConfig.Monetization.DevProducts

local function triggerChaosEvent(eventName: string, durationSeconds: number, buyerName: string)
	triggerChaosBindable:Fire(eventName, durationSeconds, buyerName)
end

local function persistVipForgeSlots(player: Player)
	local profile = DataManager.GetProfile(player)
	if not profile or player:GetAttribute("Gamepass_ArchitectVip") ~= true then
		return
	end
	local slots = math.max(2, math.floor(tonumber(profile.MaxForgeSlots) or 2))
	if slots >= 3 then
		return
	end

	local deadline = os.clock() + 8
	while player.Parent and DataManager.IsProfileBusy(player) and os.clock() < deadline do
		task.wait(0.15)
	end
	if not player.Parent then
		return
	end
	profile = DataManager.GetProfile(player)
	if not profile or DataManager.IsProfileBusy(player) then
		-- Still busy — apply in-memory and retry once more shortly
		if profile then
			profile.MaxForgeSlots = 3
			DataManager.SyncAttributes(player)
		end
		task.delay(2, function()
			if player.Parent then
				persistVipForgeSlots(player)
			end
		end)
		return
	end

	slots = math.max(2, math.floor(tonumber(profile.MaxForgeSlots) or 2))
	if slots >= 3 then
		return
	end

	DataManager.SetProfileBusy(player, true)
	local prevSlots = profile.MaxForgeSlots
	profile.MaxForgeSlots = 3
	local saved = DataManager.SaveProfileNow(player)
	if not saved then
		-- Keep the VIP bump in memory and retry shortly — never leave paid perk at 2 for the session
		DataManager.SetProfileBusy(player, false)
		DataManager.SyncAttributes(player)
		task.delay(2.5, function()
			if player.Parent and player:GetAttribute("Gamepass_ArchitectVip") == true then
				persistVipForgeSlots(player)
			end
		end)
		return
	end
	DataManager.SetProfileBusy(player, false)
	DataManager.SyncAttributes(player)
end

local function refreshGamepassAttributes(player: Player)
	local hasVip = false
	local hasDoubleOre = false

	local vipId = tonumber(GAMEPASSES.ArchitectVip)
	local doubleId = tonumber(GAMEPASSES.DoubleOre)
	if GameConfig.IsLiveCatalogId(vipId) then
		pcall(function()
			hasVip = MarketplaceService:UserOwnsGamePassAsync(player.UserId, vipId :: number)
		end)
	end
	if GameConfig.IsLiveCatalogId(doubleId) then
		pcall(function()
			hasDoubleOre = MarketplaceService:UserOwnsGamePassAsync(player.UserId, doubleId :: number)
		end)
	end

	player:SetAttribute("Gamepass_ArchitectVip", hasVip)
	player:SetAttribute("Gamepass_DoubleOre", hasDoubleOre)

	if hasVip then
		task.spawn(persistVipForgeSlots, player)
	else
		DataManager.SyncAttributes(player)
	end
end

local function bindPlayer(player: Player)
	task.spawn(function()
		-- Wait briefly for DataManager profile hydrate
		local deadline = os.clock() + 15
		while player.Parent and not DataManager.GetProfile(player) and os.clock() < deadline do
			task.wait(0.25)
		end
		if player.Parent then
			refreshGamepassAttributes(player)
		end
	end)
end

for _, player in ipairs(Players:GetPlayers()) do
	bindPlayer(player)
end
Players.PlayerAdded:Connect(bindPlayer)

MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player: Player, gamePassId: number, purchased: boolean)
	if not purchased or not player.Parent then
		return
	end
	local vipId = tonumber(GAMEPASSES.ArchitectVip)
	local doubleId = tonumber(GAMEPASSES.DoubleOre)
	if (GameConfig.IsLiveCatalogId(vipId) and gamePassId == vipId)
		or (GameConfig.IsLiveCatalogId(doubleId) and gamePassId == doubleId)
	then
		refreshGamepassAttributes(player)
		feedbackEvent:FireClient(player, "Info", 0, "Gamepass perk unlocked!")
	end
end)

MarketplaceService.ProcessReceipt = function(receiptInfo)
	local player = Players:GetPlayerByUserId(receiptInfo.PlayerId)
	if not player or not player.Parent then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end

	local purchaseId = tostring(receiptInfo.PurchaseId)
	if DataManager.HasProcessedReceipt(player, purchaseId) then
		return Enum.ProductPurchaseDecision.PurchaseGranted
	end

	local productId = receiptInfo.ProductId
	local mono = GameConfig.Monetization

	local function matchesProduct(key: string): boolean
		local id = tonumber(DEV_PRODUCTS[key])
		return GameConfig.IsLiveCatalogId(id) and productId == id
	end

	if matchesProduct("TrophyBundleSmall") then
		local amount = math.max(1, math.floor(tonumber(mono.TrophyBundleAmount) or 50))
		local ok = DataManager.ApplyDevProductGrant(player, purchaseId, function(profile)
			profile.Currency.Trophies = (profile.Currency.Trophies or 0) + amount
			return true
		end)
		if ok then
			feedbackEvent:FireClient(player, "Info", 0, ("+%d Trophies granted!"):format(amount))
			return Enum.ProductPurchaseDecision.PurchaseGranted
		end
		return Enum.ProductPurchaseDecision.NotProcessedYet

	elseif matchesProduct("ChaosLowGravity") then
		local duration = math.max(1, math.floor(tonumber(mono.ChaosLowGravitySeconds) or 180))
		-- Persist receipt first; only fire chaos after durable save so retries cannot restack events
		local ok = DataManager.ApplyDevProductGrant(player, purchaseId, function(_profile)
			return true
		end)
		if ok then
			triggerChaosEvent("LowGravityMeteor", duration, player.Name)
			feedbackEvent:FireClient(player, "Info", 0, "Low-Gravity Meteor chaos unleashed!")
			return Enum.ProductPurchaseDecision.PurchaseGranted
		end
		return Enum.ProductPurchaseDecision.NotProcessedYet

	elseif matchesProduct("ChaosTrophyFrenzy") then
		local duration = math.max(1, math.floor(tonumber(mono.ChaosTrophyFrenzySeconds) or 300))
		local ok = DataManager.ApplyDevProductGrant(player, purchaseId, function(_profile)
			return true
		end)
		if ok then
			triggerChaosEvent("TrophyFrenzy", duration, player.Name)
			feedbackEvent:FireClient(player, "Info", 0, "Trophy Frenzy chaos unleashed!")
			return Enum.ProductPurchaseDecision.PurchaseGranted
		end
		return Enum.ProductPurchaseDecision.NotProcessedYet

	elseif matchesProduct("InstantForgeFinish") then
		local grantKind = "pending" -- pending | finished | already_ready
		local ok = DataManager.ApplyDevProductGrant(player, purchaseId, function(profile)
			if type(profile.ForgeQueue) ~= "table" then
				profile.ForgeQueue = {}
			end
			local hadReadySkippable = false
			for _, entry in ipairs(profile.ForgeQueue) do
				-- Never skip unbuyable Mastery/Relic timers via Robux
				if type(entry) == "table" and entry.Unbuyable ~= true then
					local readyAt = tonumber(entry.ReadyAt) or 0
					if os.time() < readyAt then
						entry.ReadyAt = os.time()
						grantKind = "finished"
						return true
					else
						hadReadySkippable = true
					end
				end
			end
			if hadReadySkippable then
				-- Queue already finished — grant receipt with no extra pending skip
				grantKind = "already_ready"
				return true
			end
			-- Empty / only unbuyable cooking — bank a pending skip so receipt never stalls
			profile.PendingForgeSkips = math.max(0, math.floor(tonumber(profile.PendingForgeSkips) or 0)) + 1
			grantKind = "pending"
			return true
		end)
		if ok then
			if grantKind == "pending" then
				feedbackEvent:FireClient(player, "Info", 0, "Instant Forge saved — applies to your next standard forge job.")
			elseif grantKind == "already_ready" then
				feedbackEvent:FireClient(player, "Info", 0, "Forge already ready — claim it from the queue.")
			else
				feedbackEvent:FireClient(player, "Info", 0, "Forge job finished instantly!")
			end
			return Enum.ProductPurchaseDecision.PurchaseGranted
		end
		return Enum.ProductPurchaseDecision.NotProcessedYet

	elseif matchesProduct("StarterArchitectPack") then
		local pack = if type(mono.StarterArchitectPack) == "table" then mono.StarterArchitectPack else {}
		local trophyAmount = math.max(1, math.floor(tonumber(pack.TrophyAmount) or 250))
		local blueprintPiece = if type(pack.BlueprintPiece) == "string" then pack.BlueprintPiece else "SweeperBeam"
		local blueprintAmount = math.max(1, math.floor(tonumber(pack.BlueprintAmount) or 1))
		local doubleOreSeconds = math.max(60, math.floor(tonumber(pack.DoubleOreSeconds) or 3600))
		local first24Only = pack.First24HoursOnly ~= false

		local grantKind = "granted" -- granted | already_claimed | expired
		local ok = DataManager.ApplyDevProductGrant(player, purchaseId, function(profile)
			if type(profile.BlueprintInventory) ~= "table" then
				profile.BlueprintInventory = {}
			end
			if type(profile.Currency) ~= "table" then
				profile.Currency = { Trophies = 0 }
			end

			-- Already claimed: consume receipt idempotently (no double grant)
			if profile.StarterPackClaimed == true then
				grantKind = "already_claimed"
				return true
			end

			local firstJoinAt = math.max(0, math.floor(tonumber(profile.FirstJoinAt) or 0))
			if first24Only and firstJoinAt > 0 and (os.time() - firstJoinAt) > 86400 then
				-- Outside window — clear receipt without rewards so ProcessReceipt never stalls
				grantKind = "expired"
				profile.StarterPackClaimed = true
				return true
			end

			profile.StarterPackClaimed = true
			profile.Currency.Trophies = (profile.Currency.Trophies or 0) + trophyAmount
			profile.BlueprintInventory[blueprintPiece] = math.max(0, math.floor(tonumber(profile.BlueprintInventory[blueprintPiece]) or 0))
				+ blueprintAmount
			profile.DoubleOreUntil = math.max(
				math.max(0, math.floor(tonumber(profile.DoubleOreUntil) or 0)),
				os.time() + doubleOreSeconds
			)
			grantKind = "granted"
			return true
		end)
		if ok then
			if grantKind == "granted" then
				feedbackEvent:FireClient(
					player,
					"Info",
					0,
					("Starter Architect Pack claimed! +%d Trophies, Sweeper BP, 60m 2x Ore"):format(trophyAmount)
				)
			elseif grantKind == "already_claimed" then
				feedbackEvent:FireClient(player, "Info", 0, "Starter Architect Pack already claimed.")
			else
				feedbackEvent:FireClient(player, "Info", 0, "Starter Architect Pack is only available in your first 24 hours.")
			end
			return Enum.ProductPurchaseDecision.PurchaseGranted
		end
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end

	return Enum.ProductPurchaseDecision.NotProcessedYet
end
