--!strict
-- Handles Gamepasses, Dev Products, and strict unbuyable prestige protection.
-- Phase 14 guardrail: NEVER sell ability unlocks / skill-gate clears via Robux.
-- Sell cosmetics, forge skips, plot expansion, and timed chaos windows only.

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local DataManager = require(script.Parent:WaitForChild("DataManager"))

local feedbackEvent = Remotes.GetEvent("ObbyFeedback")
local serverAnnounce = Remotes.GetEvent("ServerAnnounce")

local function fireChaos(eventName: string, triggeredBy: string): boolean
	local chaos = GameConfig.ChaosEvents[eventName]
	local duration = if type(chaos) == "table" then (tonumber(chaos.DurationSeconds) or 90) else 90
	local bindable = ServerScriptService:FindFirstChild("TriggerChaosBindable") :: BindableEvent?
	if not bindable then
		local ok, waited = pcall(function()
			return ServerScriptService:WaitForChild("TriggerChaosBindable", 5)
		end)
		if ok and waited and waited:IsA("BindableEvent") then
			bindable = waited
		end
	end
	if not bindable then
		warn("[Monetization] TriggerChaosBindable missing — chaos product could not start:", eventName)
		return false
	end
	bindable:Fire(eventName, duration, triggeredBy)
	return true
end

-- Phase 5: chaos products are social moments — shout the whole server
local function shoutChaosMoment(buyerName: string, eventName: string)
	local chaos = GameConfig.ChaosEvents[eventName]
	local label = if type(chaos) == "table" and type(chaos.Name) == "string" then chaos.Name else eventName
	local line = if eventName == "TrophyFrenzy"
		then ("%s ignited TROPHY FRENZY — 2x clears for everyone!"):format(buyerName)
		elseif eventName == "LowGravityMeteor"
		then ("%s dropped LOW-G METEORS — float and scramble!"):format(buyerName)
		else ("%s started %s!"):format(buyerName, label)
	serverAnnounce:FireAllClients("ChaosShout", line)
end

-- Session dedupe so a crash after fireChaos but before PendingPaidChaos prune cannot double-fire
local deliveredPaidChaosKeys: { [string]: boolean } = {}

local function paidChaosKey(userId: number, entry: any): string
	local purchaseId = if type(entry) == "table" and type(entry.PurchaseId) == "string" then entry.PurchaseId else ""
	local eventName = if type(entry) == "table" and type(entry.EventName) == "string" then entry.EventName else "?"
	if purchaseId ~= "" then
		return tostring(userId) .. ":" .. purchaseId
	end
	return tostring(userId) .. ":" .. eventName
end

-- Paid chaos persisted on profile.PendingPaidChaos so crash after receipt still delivers.
-- Fulfilled entries = already fired; retained until prune SaveProfileNow succeeds (Bugbot HIGH).
-- Never drop unfulfilled paid windows after N failures (Bugbot MEDIUM) — keep retrying.
local function flushPendingPaidChaosForPlayer(player: Player)
	local profile = DataManager.GetProfile(player)
	if not profile or type(profile.PendingPaidChaos) ~= "table" or #profile.PendingPaidChaos == 0 then
		return
	end
	if DataManager.IsProfileBusy(player) then
		return
	end
	local remaining: { any } = {}
	local changed = false
	local needsPrunePersist = false
	for _, entry in ipairs(profile.PendingPaidChaos) do
		if type(entry) == "table" and type(entry.EventName) == "string" then
			local by = if type(entry.TriggeredBy) == "string" and entry.TriggeredBy ~= "" then entry.TriggeredBy else player.Name
			local display = if type(entry.DisplayName) == "string" and entry.DisplayName ~= "" then entry.DisplayName else player.DisplayName
			local key = paidChaosKey(player.UserId, entry)
			local alreadyFulfilled = entry.Fulfilled == true or deliveredPaidChaosKeys[key] == true
			if alreadyFulfilled then
				-- Fired earlier — only drop from pending after a successful prune save
				entry.Fulfilled = true
				deliveredPaidChaosKeys[key] = true
				needsPrunePersist = true
				changed = true
			elseif fireChaos(entry.EventName, by) then
				deliveredPaidChaosKeys[key] = true
				entry.Fulfilled = true
				shoutChaosMoment(display, entry.EventName)
				needsPrunePersist = true
				changed = true
			else
				entry.Attempts = math.max(0, math.floor(tonumber(entry.Attempts) or 0)) + 1
				-- Durable recovery: never discard a paid unfulfilled window
				table.insert(remaining, entry)
				if entry.Attempts == 1 or entry.Attempts % 40 == 0 then
					warn(
						("[Monetization] Paid chaos %s for %s still waiting on TriggerChaosBindable (attempt %d)"):format(
							entry.EventName,
							by,
							entry.Attempts
						)
					)
					changed = true -- persist attempt milestones only
				end
			end
		else
			changed = true
		end
	end

	if not changed and not needsPrunePersist then
		return
	end

	if needsPrunePersist then
		-- Optimistic prune; on save failure re-queue Fulfilled stubs so rejoin will not re-fire
		local fulfilledStubs: { any } = {}
		for _, entry in ipairs(profile.PendingPaidChaos) do
			if type(entry) == "table" and entry.Fulfilled == true then
				table.insert(fulfilledStubs, entry)
			end
		end
		profile.PendingPaidChaos = remaining
		local saved = false
		if not DataManager.IsProfileBusy(player) then
			saved = DataManager.SaveProfileNow(player)
		end
		if not saved then
			for _, stub in ipairs(fulfilledStubs) do
				table.insert(profile.PendingPaidChaos, stub)
			end
			DataManager.RequestSaveSoon(player, 0.5)
		end
	elseif changed then
		profile.PendingPaidChaos = remaining
		if not DataManager.IsProfileBusy(player) then
			DataManager.SaveProfileNow(player)
		else
			DataManager.RequestSaveSoon(player, 0.75)
		end
	end
end

local function flushAllPendingPaidChaos()
	for _, plr in ipairs(Players:GetPlayers()) do
		flushPendingPaidChaosForPlayer(plr)
	end
end

task.spawn(function()
	while true do
		task.wait(1.5)
		flushAllPendingPaidChaos()
	end
end)

local GAMEPASSES = GameConfig.Monetization.Gamepasses
local DEV_PRODUCTS = GameConfig.Monetization.DevProducts

local function persistVipForgeSlots(player: Player)
	local profile = DataManager.GetProfile(player)
	if not profile or player:GetAttribute("Gamepass_VIPArchitect") ~= true then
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
			if player.Parent and player:GetAttribute("Gamepass_VIPArchitect") == true then
				persistVipForgeSlots(player)
			end
		end)
		return
	end
	DataManager.SetProfileBusy(player, false)
	DataManager.SyncAttributes(player)
end

local function refreshGamepassAttributes(player: Player)
	local passAttributes = {
		{ Key = "VIPArchitect", Attribute = "Gamepass_VIPArchitect" },
		{ Key = "DoubleOres", Attribute = "Gamepass_DoubleOres" },
		{ Key = "ExpandedPlot", Attribute = "Gamepass_ExpandedPlot" },
	}
	local hasVip = player:GetAttribute("Gamepass_VIPArchitect") == true
	for _, entry in ipairs(passAttributes) do
		local passId = tonumber(GAMEPASSES[entry.Key])
		if GameConfig.IsLiveCatalogId(passId) then
			local ok, ownsPass = pcall(MarketplaceService.UserOwnsGamePassAsync, MarketplaceService, player.UserId, passId :: number)
			if ok then
				player:SetAttribute(entry.Attribute, ownsPass)
				if entry.Key == "VIPArchitect" then
					hasVip = ownsPass
				end
			else
				warn(("[MonetizationService] Could not verify %s for %s"):format(entry.Key, player.Name))
			end
		end
	end

	DataManager.SyncAttributes(player)
	if hasVip then
		task.spawn(persistVipForgeSlots, player)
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
			-- Deliver any paid chaos that survived a prior server hop / bindable race
			flushPendingPaidChaosForPlayer(player)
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
	-- Phase 5: pitch unlocked pass as loop fuel on lanes you build
	local passPitch: { [string]: string } = {
		ExpandedPlot = "Expanded Plot unlocked — build a longer course!",
		DoubleOres = "2x Ores unlocked — mine once, place twice on your lane!",
		VIPArchitect = "VIP Architect unlocked — gold theme + royalties on YOUR clears!",
	}
	for _, passKey in ipairs({ "ExpandedPlot", "DoubleOres", "VIPArchitect" }) do
		local passId = tonumber(GAMEPASSES[passKey])
		if GameConfig.IsLiveCatalogId(passId) and gamePassId == passId then
			refreshGamepassAttributes(player)
			feedbackEvent:FireClient(player, "Info", 0, passPitch[passKey] or "Gamepass perk unlocked!")
			return
		end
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

	if matchesProduct("StarterOrePack") then
		local pack = if type(mono.StarterOrePack) == "table" then mono.StarterOrePack else {}
		local ores = if type(pack.Ores) == "table" then pack.Ores else {}
		local profile = DataManager.GetProfile(player)
		if profile and profile.StarterPackClaimed == true then
			-- Already claimed: grant receipt so Roblox does not retry, but do not double-fill ores
			local okDup = DataManager.ApplyDevProductGrant(player, purchaseId, function(_profile)
				return true
			end)
			if okDup then
				feedbackEvent:FireClient(player, "Info", 0, "Starter Ore Pack already claimed.")
				return Enum.ProductPurchaseDecision.PurchaseGranted
			end
			return Enum.ProductPurchaseDecision.NotProcessedYet
		end
		local ok = DataManager.ApplyDevProductGrant(player, purchaseId, function(prof)
			for oreName, configuredAmount in pairs(ores) do
				local amount = math.max(0, math.floor(tonumber(configuredAmount) or 0))
				if amount > 0 then
					DataManager.AddMaterial(prof, oreName, amount)
				end
			end
			prof.StarterPackClaimed = true
			return true
		end)
		if ok then
			feedbackEvent:FireClient(player, "Info", 0, "Starter Ore Pack granted!")
			return Enum.ProductPurchaseDecision.PurchaseGranted
		end
		return Enum.ProductPurchaseDecision.NotProcessedYet

	elseif matchesProduct("InstantForge") then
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

	elseif matchesProduct("TrophyFrenzyWindow") then
		-- Receipt + durable pending chaos in one grant (retries cannot re-buy; crash still delivers)
		local ok = DataManager.ApplyDevProductGrant(player, purchaseId, function(profile)
			if type(profile.PendingPaidChaos) ~= "table" then
				profile.PendingPaidChaos = {}
			end
			table.insert(profile.PendingPaidChaos, {
				EventName = "TrophyFrenzy",
				TriggeredBy = player.Name,
				DisplayName = player.DisplayName,
				PurchaseId = purchaseId,
				Attempts = 0,
			})
			return true
		end)
		if not ok then
			return Enum.ProductPurchaseDecision.NotProcessedYet
		end
		flushPendingPaidChaosForPlayer(player)
		local stillPending = false
		local profile = DataManager.GetProfile(player)
		if profile and type(profile.PendingPaidChaos) == "table" then
			for _, entry in ipairs(profile.PendingPaidChaos) do
				if type(entry) == "table" and entry.EventName == "TrophyFrenzy" and entry.Fulfilled ~= true then
					stillPending = true
					break
				end
			end
		end
		if stillPending then
			feedbackEvent:FireClient(player, "Info", 0, "Trophy Frenzy purchased — starting momentarily…")
		else
			feedbackEvent:FireClient(player, "Info", 0, "You ignited Trophy Frenzy — the whole server races!")
		end
		return Enum.ProductPurchaseDecision.PurchaseGranted

	elseif matchesProduct("LowGravityMeteorWindow") then
		local ok = DataManager.ApplyDevProductGrant(player, purchaseId, function(profile)
			if type(profile.PendingPaidChaos) ~= "table" then
				profile.PendingPaidChaos = {}
			end
			table.insert(profile.PendingPaidChaos, {
				EventName = "LowGravityMeteor",
				TriggeredBy = player.Name,
				DisplayName = player.DisplayName,
				PurchaseId = purchaseId,
				Attempts = 0,
			})
			return true
		end)
		if not ok then
			return Enum.ProductPurchaseDecision.NotProcessedYet
		end
		flushPendingPaidChaosForPlayer(player)
		local stillPending = false
		local profile = DataManager.GetProfile(player)
		if profile and type(profile.PendingPaidChaos) == "table" then
			for _, entry in ipairs(profile.PendingPaidChaos) do
				if type(entry) == "table" and entry.EventName == "LowGravityMeteor" and entry.Fulfilled ~= true then
					stillPending = true
					break
				end
			end
		end
		if stillPending then
			feedbackEvent:FireClient(player, "Info", 0, "Low-G Meteors purchased — starting momentarily…")
		else
			feedbackEvent:FireClient(player, "Info", 0, "You dropped Low-G Meteors — everyone feels it!")
		end
		return Enum.ProductPurchaseDecision.PurchaseGranted
	end

	return Enum.ProductPurchaseDecision.NotProcessedYet
end
