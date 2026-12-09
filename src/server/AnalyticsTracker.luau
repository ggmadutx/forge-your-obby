--!strict
-- Logs onboarding funnel + Phase 14 custom retention/economy events to Creator Analytics.

local AnalyticsService = game:GetService("AnalyticsService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage.Shared.Remotes)

local AnalyticsTracker = {}

local FUNNEL_NAME = "CoreOnboardingLoop"
local sessionIdsByUserId: { [number]: string } = {}
local loggedStepsByUserId: { [number]: { [number]: boolean } } = {}
local sessionStartedAtByUserId: { [number]: number } = {}
local customOnceByUserId: { [number]: { [string]: boolean } } = {}

function AnalyticsTracker.StartPlayerSession(player: Player)
	sessionIdsByUserId[player.UserId] = HttpService:GenerateGUID(false)
	loggedStepsByUserId[player.UserId] = {}
	customOnceByUserId[player.UserId] = {}
	sessionStartedAtByUserId[player.UserId] = os.clock()
	AnalyticsTracker.LogStep(player, 1, "Spawned_In_Plaza")
	AnalyticsTracker.LogCustom(player, "SessionStart")
end

function AnalyticsTracker.LogStep(player: Player, stepNumber: number, stepName: string)
	local step = math.floor(tonumber(stepNumber) or 0)
	if step < 1 or type(stepName) ~= "string" or stepName == "" then
		return
	end

	if not loggedStepsByUserId[player.UserId] then
		AnalyticsTracker.StartPlayerSession(player)
		if step == 1 then
			return
		end
	end

	local userSteps = loggedStepsByUserId[player.UserId]
	if not userSteps or userSteps[step] then
		return
	end
	userSteps[step] = true

	local sessionId = sessionIdsByUserId[player.UserId] or HttpService:GenerateGUID(false)
	sessionIdsByUserId[player.UserId] = sessionId
	pcall(function()
		AnalyticsService:LogFunnelStepEvent(player, FUNNEL_NAME, sessionId, step, stepName)
	end)
end

-- Fire-and-forget custom events (economy / UX). onceKey dedupes per session when set.
-- Roblox LogCustomEvent(player, eventName, value?) — value is optional number.
function AnalyticsTracker.LogCustom(player: Player, eventName: string, value: number?, onceKey: string?)
	if type(eventName) ~= "string" or eventName == "" then
		return
	end
	if onceKey then
		local bag = customOnceByUserId[player.UserId]
		if not bag then
			bag = {}
			customOnceByUserId[player.UserId] = bag
		end
		if bag[onceKey] then
			return
		end
		bag[onceKey] = true
	end
	pcall(function()
		local num = tonumber(value)
		if num then
			AnalyticsService:LogCustomEvent(player, eventName, num)
		else
			AnalyticsService:LogCustomEvent(player, eventName)
		end
	end)
end

function AnalyticsTracker.LogSessionEnd(player: Player)
	local started = sessionStartedAtByUserId[player.UserId]
	if not started then
		return
	end
	local seconds = math.max(0, math.floor(os.clock() - started))
	AnalyticsTracker.LogCustom(player, "SessionEnd", seconds)
end

function AnalyticsTracker.ClearPlayerSession(player: Player)
	AnalyticsTracker.LogSessionEnd(player)
	sessionIdsByUserId[player.UserId] = nil
	loggedStepsByUserId[player.UserId] = nil
	sessionStartedAtByUserId[player.UserId] = nil
	customOnceByUserId[player.UserId] = nil
end

Players.PlayerRemoving:Connect(function(player: Player)
	AnalyticsTracker.ClearPlayerSession(player)
end)

-- Client UX metrics (dock zone transitions, etc.)
local clientMetric = Remotes.GetEvent("ClientMetric")
clientMetric.OnServerEvent:Connect(function(player: Player, metricName: any, value: any)
	if typeof(player) ~= "Instance" or not player:IsA("Player") then
		return
	end
	if type(metricName) ~= "string" or metricName == "" then
		return
	end
	-- Allowlist to avoid arbitrary event spam
	if metricName == "DockZone" and type(value) == "string" then
		local zone = value
		if zone == "Quarry" or zone == "Gym" or zone == "Plaza" then
			AnalyticsTracker.LogCustom(player, "DockZone_" .. zone, nil, "dock_" .. zone)
		end
	elseif metricName == "LaneBrowseOpen" then
		AnalyticsTracker.LogCustom(player, "LaneBrowseOpen", nil, "browse_once")
	end
end)

return AnalyticsTracker
