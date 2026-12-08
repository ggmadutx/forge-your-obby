--!strict
-- Soft-launch readiness: catalog Ids, PieceSpecs, remotes, lane/gym clearance, smoke checklist.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local PieceSpecs = require(ReplicatedStorage.Shared.PieceSpecs)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

-- Ensure remotes exist before other services race clients
local remotesFolder = Remotes.GetFolder()

local soft = if type(GameConfig.SoftLaunch) == "table" then GameConfig.SoftLaunch else {}
local enabled = soft.Enabled ~= false

local REQUIRED_FUNCTIONS = {
	"ClaimOfflineRewards",
	"ClaimWeeklyUpdateGift",
	"GiftObbyPiece",
	"BuyMerchantItem",
	"CraftEquip",
	"PlaceObbyPiece",
	"ClearObby",
	"VerifyCourse",
	"ApplyLaneTemplate",
	"ClaimFriendDailyQuest",
}

local REQUIRED_EVENTS = {
	"MineNode",
	"MiningFeedback",
	"TrainRep",
	"TrainingFeedback",
	"ObbyFeedback",
	"ServerAnnounce",
	"ClientMetric",
}

local function checkCatalog()
	local missing: { string } = {}
	local catalog = GameConfig.StoreCatalog
	if type(catalog) == "table" and type(catalog.DevProducts) == "table" then
		for _, prod in ipairs(catalog.DevProducts) do
			if type(prod) == "table" then
				local id = tonumber(prod.Id) or 0
				local key = tostring(prod.Key or prod.Title or "?")
				if not GameConfig.IsLiveCatalogId(id) then
					table.insert(missing, key)
				end
			end
		end
	end
	if type(catalog) == "table" and type(catalog.Gamepasses) == "table" then
		for _, pass in ipairs(catalog.Gamepasses) do
			if type(pass) == "table" then
				local id = tonumber(pass.Id) or 0
				local key = tostring(pass.Key or pass.Title or "?")
				if not GameConfig.IsLiveCatalogId(id) then
					table.insert(missing, "GP:" .. key)
				end
			end
		end
	end
	return missing
end

local function checkPieceSpecs(): { string }
	local missing: { string } = {}
	local pieces = GameConfig.ObbyPieces
	if type(pieces) ~= "table" then
		return missing
	end
	for pieceId, _ in pairs(pieces) do
		if type(pieceId) == "string" and type(PieceSpecs[pieceId]) ~= "table" then
			table.insert(missing, pieceId)
		end
	end
	table.sort(missing)
	return missing
end

local function checkRemotes(): { string }
	local missing: { string } = {}
	for _, name in ipairs(REQUIRED_FUNCTIONS) do
		local inst = remotesFolder:FindFirstChild(name)
		if not (inst and inst:IsA("RemoteFunction")) then
			table.insert(missing, "RF:" .. name)
		end
	end
	for _, name in ipairs(REQUIRED_EVENTS) do
		local inst = remotesFolder:FindFirstChild(name)
		if not (inst and inst:IsA("RemoteEvent")) then
			table.insert(missing, "RE:" .. name)
		end
	end
	return missing
end

local function checkChaosProductIcons(): { string }
	local missing: { string } = {}
	local catalog = GameConfig.StoreCatalog
	local products = if type(catalog) == "table" then catalog.DevProducts else nil
	if type(products) ~= "table" then
		return missing
	end
	for _, key in ipairs({ "TrophyFrenzyWindow", "LowGravityMeteorWindow" }) do
		for _, prod in ipairs(products) do
			if type(prod) == "table" and tostring(prod.Key) == key then
				if not GameConfig.IsLiveAssetId(prod.Icon) then
					table.insert(missing, key .. ".Icon")
				end
				break
			end
		end
	end
	return missing
end

local function checkLaneGymClearance(): { string }
	local bad: { string } = {}
	local spacing = if type(GameConfig.ObbyLayout) == "table" then (tonumber(GameConfig.ObbyLayout.PieceSpacingZ) or 16) else 16
	local plotLength = spacing * 42 -- expanded-cap style length sample
	for i = 0, 19 do
		local origin = GameConfig.GetLaneOrigin(i)
		if GameConfig.LaneOriginOverlapsGym(origin, plotLength) then
			table.insert(bad, ("lane%d@%.0f,%.0f"):format(i, origin.X, origin.Z))
		end
	end
	return bad
end

local function checkWeeklyGift(): string?
	local reward = GameConfig.GetWeeklyUpdateGiftReward(GameConfig.GetUtcWeekIndex())
	if type(reward) ~= "table" then
		return "WeeklyUpdateGift.Rewards empty"
	end
	return nil
end

local function checkOreMutations(): string?
	local muts = GameConfig.OreMutations
	if type(muts) ~= "table" then
		return "OreMutations missing"
	end
	for _, key in ipairs({ "Molten", "Prismatic", "VoidTouched" }) do
		if type(muts[key]) ~= "table" then
			return "OreMutations." .. key .. " missing"
		end
	end
	return nil
end

task.defer(function()
	if not enabled then
		ReplicatedStorage:SetAttribute("SoftLaunchReady", true)
		return
	end

	local missing = checkCatalog()
	local missingSpecs = checkPieceSpecs()
	local missingRemotes = checkRemotes()
	local missingIcons = checkChaosProductIcons()
	local overlappingLanes = checkLaneGymClearance()
	local weeklyErr = checkWeeklyGift()
	local mutErr = checkOreMutations()

	local requireLive = soft.RequireLiveProducts == true
	local catalogOk = (#missing == 0) or not requireLive
	local ready = catalogOk
		and (#missingSpecs == 0)
		and (#missingRemotes == 0)
		and (#overlappingLanes == 0)
		and weeklyErr == nil
		and mutErr == nil

	ReplicatedStorage:SetAttribute("SoftLaunchReady", ready)
	ReplicatedStorage:SetAttribute("SoftLaunchMissingProducts", table.concat(missing, ","))
	ReplicatedStorage:SetAttribute("SoftLaunchMissingPieceSpecs", table.concat(missingSpecs, ","))
	ReplicatedStorage:SetAttribute("SoftLaunchSmokeFailed", table.concat({
		table.concat(missingRemotes, ","),
		table.concat(overlappingLanes, ","),
		weeklyErr or "",
		mutErr or "",
	}, ";"))

	if #missing > 0 then
		warn(("[SoftLaunch] Placeholder catalog keys: %s"):format(table.concat(missing, ", ")))
	else
		print("[SoftLaunch] Store catalog Ids look live.")
	end
	if #missingSpecs > 0 then
		warn(("[SoftLaunch] PieceSpecs missing: %s"):format(table.concat(missingSpecs, ", ")))
	else
		print("[SoftLaunch] PieceSpecs cover all ObbyPieces.")
	end
	if #missingRemotes > 0 then
		warn(("[SoftLaunch] Missing remotes: %s"):format(table.concat(missingRemotes, ", ")))
	else
		print("[SoftLaunch] Required remotes present.")
	end
	if #missingIcons > 0 then
		warn(("[SoftLaunch] Chaos product icons blank: %s"):format(table.concat(missingIcons, ", ")))
	else
		print("[SoftLaunch] Trophy Frenzy / Low-G shop icons live.")
	end
	if #overlappingLanes > 0 then
		warn(("[SoftLaunch] Lane/gym overlap: %s"):format(table.concat(overlappingLanes, ", ")))
	else
		print("[SoftLaunch] Lane origins clear gym AABB (sampled 0–19).")
	end
	if weeklyErr then
		warn("[SoftLaunch] " .. weeklyErr)
	else
		print("[SoftLaunch] Weekly Update Gift reward configured.")
	end
	if mutErr then
		warn("[SoftLaunch] " .. mutErr)
	else
		print("[SoftLaunch] OreMutations bag keys present.")
	end

	print("[SoftLaunch] Manual Studio smoke:")
	print("  1) FTUE 1–5: place → clear → mine → craft → ability")
	print("  2) Offline banner + overnight mutation rebuild")
	print("  3) Weekly merchant ★ + Saturday Update Gift claim")
	print("  4) Gift picker (target + owned blueprint)")
	print("  5) GymStation train / MineNode swing + MUT BAG toast")
	print("  6) Shop: Trophy Frenzy + Low-G Meteor purchase prompts")
	print(("  SoftLaunchReady=%s"):format(tostring(ready)))
end)
