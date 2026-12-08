--!strict
-- Tracks friend co-op bonus in-server and broadcasts clutch spectate alerts.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local DataManager = require(ServerScriptService.Server.DataManager)

local clutchAlertEvent = Remotes.GetEvent("ClutchAlertEvent")
local friendQuestFunc = Remotes.GetFunction("ClaimFriendDailyQuest")
local feedbackEvent = Remotes.GetEvent("ObbyFeedback")
local alertCooldownByUser: { [number]: number } = {}

local function ensureClutchBroadcastBindable(): BindableEvent
	local existing = ServerScriptService:FindFirstChild("BroadcastClutchRunner") :: BindableEvent?
	if existing then
		return existing
	end
	local bindable = Instance.new("BindableEvent")
	bindable.Name = "BroadcastClutchRunner"
	bindable.Parent = ServerScriptService
	return bindable
end

local clutchBroadcastBindable = ensureClutchBroadcastBindable()

local function recomputeFriendCoOp()
	local currentPlayers = Players:GetPlayers()
	for _, p1 in ipairs(currentPlayers) do
		local hasFriendInServer = false
		for _, p2 in ipairs(currentPlayers) do
			if p1 ~= p2 then
				local ok, isFriend = pcall(function()
					return p1:IsFriendsWith(p2.UserId)
				end)
				if ok and isFriend then
					hasFriendInServer = true
					break
				end
			end
		end
		p1:SetAttribute("FriendCoOpActive", hasFriendInServer)
	end
end

-- Call from ObbyService / Trial logic via ServerScriptService.BroadcastClutchRunner
local function broadcastClutchRunner(runner: Player, courseLabel: string)
	if typeof(runner) ~= "Instance" or not runner:IsA("Player") then
		return
	end
	local label = if type(courseLabel) == "string" and courseLabel ~= "" then courseLabel else "Verified Run"
	local now = os.clock()
	if (alertCooldownByUser[runner.UserId] or 0) > now then
		return
	end
	alertCooldownByUser[runner.UserId] = now + 20

	clutchAlertEvent:FireAllClients(runner.UserId, runner.Name, label)
end

clutchBroadcastBindable.Event:Connect(function(runner: any, courseLabel: any)
	if typeof(runner) == "Instance" and runner:IsA("Player") then
		broadcastClutchRunner(runner, tostring(courseLabel or "Verified Run"))
	end
end)

Players.PlayerAdded:Connect(function(_player: Player)
	task.defer(recomputeFriendCoOp)
end)

Players.PlayerRemoving:Connect(function(player: Player)
	alertCooldownByUser[player.UserId] = nil
	task.defer(recomputeFriendCoOp)
end)

-- Initial compute for players already in server (Studio / soft restarts)
task.defer(recomputeFriendCoOp)

-- Phase 13: once/day trophy when a friend is present (claimable after co-op activates)
friendQuestFunc.OnServerInvoke = function(player: Player): (boolean, string)
	if player:GetAttribute("FriendCoOpActive") ~= true then
		return false, "Invite a friend into this server to unlock the daily co-op quest."
	end
	local profile = DataManager.GetProfile(player)
	if not profile then
		return false, "Profile still loading."
	end
	local utcDay = math.floor(os.time() / 86400)
	local last = math.max(0, math.floor(tonumber(profile.LastFriendQuestDayUtc) or 0))
	if last >= utcDay then
		return false, "Friend co-op quest already claimed today. Come back tomorrow!"
	end
	if DataManager.IsProfileBusy(player) then
		return false, "Please wait for current save to finish."
	end
	local reward = math.max(1, math.floor(tonumber(GameConfig.FriendDailyQuest and GameConfig.FriendDailyQuest.TrophyReward) or 5))
	DataManager.SetProfileBusy(player, true)
	local prevDay = profile.LastFriendQuestDayUtc
	local prevT = profile.Currency.Trophies
	profile.LastFriendQuestDayUtc = utcDay
	profile.Currency.Trophies = prevT + reward
	local saved = DataManager.SaveProfileNow(player)
	if not saved then
		profile.LastFriendQuestDayUtc = prevDay
		profile.Currency.Trophies = prevT
		DataManager.SetProfileBusy(player, false)
		DataManager.SyncAttributes(player)
		return false, "Quest claim failed to save."
	end
	DataManager.SetProfileBusy(player, false)
	DataManager.SyncAttributes(player)
	feedbackEvent:FireClient(player, "Info", 0, ("Friend Co-Op quest! +%d Trophies"):format(reward))
	return true, ("Claimed +%d Trophies for playing with a friend!"):format(reward)
end
