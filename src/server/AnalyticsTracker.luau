--!strict
-- Logs onboarding and retention funnel milestones to Roblox Creator Analytics.

local AnalyticsService = game:GetService("AnalyticsService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")

local AnalyticsTracker = {}

local FUNNEL_NAME = "CoreOnboardingLoop"
local sessionIdsByUserId: { [number]: string } = {}
local loggedStepsByUserId: { [number]: { [number]: boolean } } = {}

function AnalyticsTracker.StartPlayerSession(player: Player)
	sessionIdsByUserId[player.UserId] = HttpService:GenerateGUID(false)
	loggedStepsByUserId[player.UserId] = {}
	AnalyticsTracker.LogStep(player, 1, "Spawned_In_Plaza")
end

function AnalyticsTracker.LogStep(player: Player, stepNumber: number, stepName: string)
	local step = math.floor(tonumber(stepNumber) or 0)
	if step < 1 or type(stepName) ~= "string" or stepName == "" then
		return
	end

	if not loggedStepsByUserId[player.UserId] then
		-- Lazy-start (StartPlayerSession logs step 1)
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

function AnalyticsTracker.ClearPlayerSession(player: Player)
	sessionIdsByUserId[player.UserId] = nil
	loggedStepsByUserId[player.UserId] = nil
end

Players.PlayerRemoving:Connect(function(player: Player)
	AnalyticsTracker.ClearPlayerSession(player)
end)

return AnalyticsTracker
