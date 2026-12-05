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

local function refreshGamepassAttributes(player: Player)
	local hasVip = false
	local hasDoubleOre = false

	pcall(function()
		hasVip = MarketplaceService:UserOwnsGamePassAsync(player.UserId, GAMEPASSES.ArchitectVip)
	end)
	pcall(function()
		hasDoubleOre = MarketplaceService:UserOwnsGamePassAsync(player.UserId, GAMEPASSES.DoubleOre)
	end)

	player:SetAttribute("Gamepass_ArchitectVip", hasVip)
	player:SetAttribute("Gamepass_DoubleOre", hasDoubleOre)

	local profile = DataManager.GetProfile(player)
	if profile and hasVip then
		local slots = math.max(2, math.floor(tonumber(profile.MaxForgeSlots) or 2))
		if slots < 3 then
			if not DataManager.IsProfileBusy(player) then
				DataManager.SetProfileBusy(player, true)
				local prevSlots = profile.MaxForgeSlots
				profile.MaxForgeSlots = 3
				local saved = DataManager.SaveProfileNow(player)
				if not saved then
					profile.MaxForgeSlots = prevSlots
				end
				DataManager.SetProfileBusy(player, false)
			else
				profile.MaxForgeSlots = 3
			end
		end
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
	if gamePassId == GAMEPASSES.ArchitectVip or gamePassId == GAMEPASSES.DoubleOre then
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

	if productId == DEV_PRODUCTS.TrophyBundleSmall then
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

	elseif productId == DEV_PRODUCTS.ChaosLowGravity then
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

	elseif productId == DEV_PRODUCTS.ChaosTrophyFrenzy then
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

	elseif productId == DEV_PRODUCTS.InstantForgeFinish then
		local grantedAsPending = false
		local ok = DataManager.ApplyDevProductGrant(player, purchaseId, function(profile)
			if type(profile.ForgeQueue) ~= "table" then
				profile.ForgeQueue = {}
			end
			for _, entry in ipairs(profile.ForgeQueue) do
				-- Never skip unbuyable Mastery/Relic timers via Robux
				if type(entry) == "table" and entry.Unbuyable ~= true then
					local readyAt = tonumber(entry.ReadyAt) or 0
					if os.time() < readyAt then
						entry.ReadyAt = os.time()
						grantedAsPending = false
						return true
					end
				end
			end
			-- Persist a pending skip so empty/unready queues never leave receipts stuck on NotProcessedYet
			profile.PendingForgeSkips = math.max(0, math.floor(tonumber(profile.PendingForgeSkips) or 0)) + 1
			grantedAsPending = true
			return true
		end)
		if ok then
			if grantedAsPending then
				feedbackEvent:FireClient(player, "Info", 0, "Instant Forge saved — applies to your next standard forge job.")
			else
				feedbackEvent:FireClient(player, "Info", 0, "Forge job finished instantly!")
			end
			return Enum.ProductPurchaseDecision.PurchaseGranted
		end
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end

	return Enum.ProductPurchaseDecision.NotProcessedYet
end
