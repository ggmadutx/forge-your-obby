--!strict
-- Soft-launch readiness: catalog Ids, PieceSpecs coverage, remotes warm-up, smoke checklist.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local PieceSpecs = require(ReplicatedStorage.Shared.PieceSpecs)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

-- Ensure remotes exist before other services race clients
Remotes.GetFolder()

local soft = if type(GameConfig.SoftLaunch) == "table" then GameConfig.SoftLaunch else {}
local enabled = soft.Enabled ~= false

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

task.defer(function()
	if not enabled then
		ReplicatedStorage:SetAttribute("SoftLaunchReady", true)
		return
	end
	local missing = checkCatalog()
	local missingSpecs = checkPieceSpecs()
	local requireLive = soft.RequireLiveProducts == true
	local ready = ((#missing == 0) or not requireLive) and (#missingSpecs == 0)
	ReplicatedStorage:SetAttribute("SoftLaunchReady", ready)
	ReplicatedStorage:SetAttribute("SoftLaunchMissingProducts", table.concat(missing, ","))
	ReplicatedStorage:SetAttribute("SoftLaunchMissingPieceSpecs", table.concat(missingSpecs, ","))
	if #missing > 0 then
		warn(
			("[SoftLaunch] Unpublished / placeholder catalog keys: %s — paste live Creator Hub Ids before monetized soft launch."):format(
				table.concat(missing, ", ")
			)
		)
	else
		print("[SoftLaunch] Store catalog Ids look live.")
	end
	if #missingSpecs > 0 then
		warn(("[SoftLaunch] PieceSpecs missing for: %s"):format(table.concat(missingSpecs, ", ")))
	else
		print("[SoftLaunch] PieceSpecs cover all ObbyPieces.")
	end

	print("[SoftLaunch] Smoke checklist:")
	print("  1) FTUE 1–5: mine → forge → train → place → clear")
	print("  2) Offline banner + overnight mutation rebuild")
	print("  3) Weekly merchant ★ slot + Saturday Update Gift claim")
	print("  4) Gift picker (target + owned blueprint)")
	print("  5) GymStation proximity train / MineNode swing")
	print("  6) Paste TrophyFrenzyWindow + LowGravityMeteorWindow Ids when monetizing chaos")
end)
