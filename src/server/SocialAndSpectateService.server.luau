--!strict
-- Tracks friend co-op bonus, clutch spectate alerts, and Sprint 03 course challenges.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local DataManager = require(ServerScriptService.Server.DataManager)
local AnalyticsTracker = require(script.Parent:WaitForChild("AnalyticsTracker"))

local clutchAlertEvent = Remotes.GetEvent("ClutchAlertEvent")
local friendQuestFunc = Remotes.GetFunction("ClaimFriendDailyQuest")
local feedbackEvent = Remotes.GetEvent("ObbyFeedback")
local challengeInviteEvent = Remotes.GetEvent("ChallengeInvite")
local sendChallengeFunc = Remotes.GetFunction("SendCourseChallenge")
local respondChallengeFunc = Remotes.GetFunction("RespondCourseChallenge")
local alertCooldownByUser: { [number]: number } = {}
local lastChallengeSendAt: { [number]: number } = {}
local pendingChallenges: {
	[string]: {
		FromUserId: number,
		ToUserId: number,
		ExpiresAt: number,
	},
} = {}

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
	lastChallengeSendAt[player.UserId] = nil
	for id, pending in pairs(pendingChallenges) do
		if pending.FromUserId == player.UserId or pending.ToUserId == player.UserId then
			pendingChallenges[id] = nil
		end
	end
	task.defer(recomputeFriendCoOp)
end)

-- Initial compute for players already in server (Studio / soft restarts)
task.defer(recomputeFriendCoOp)

-- Phase 13: once/day trophy when a friend is present (claimable after co-op activates)
friendQuestFunc.OnServerInvoke = function(player: Player): (boolean, string)
	if player:GetAttribute("FriendCoOpActive") ~= true then
		return false, "Invite a friend into this server to unlock the daily presence quest."
	end
	local profile = DataManager.GetProfile(player)
	if not profile then
		return false, "Profile still loading."
	end
	local utcDay = math.floor(os.time() / 86400)
	local last = math.max(0, math.floor(tonumber(profile.LastFriendQuestDayUtc) or 0))
	if last >= utcDay then
		return false, "Friend presence quest already claimed today. Come back tomorrow!"
	end
	if DataManager.IsProfileBusy(player) then
		return false, "Please wait for current save to finish."
	end
	-- PRESENCE reward contract (unchanged): friend on same server — not course clear / rematch.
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
	feedbackEvent:FireClient(player, "Info", 0, ("Friend presence quest! +%d Trophies"):format(reward))
	return true, ("Claimed +%d Trophies for friend presence (not a clear reward)."):format(reward)
end

-- Sprint 03: same-server course challenge (no rewards; StartPad remains authoritative)
local function challengeCfg(): any
	local cfg = if type(GameConfig.CourseCompetition) == "table" then GameConfig.CourseCompetition else nil
	return cfg or {}
end

sendChallengeFunc.OnServerInvoke = function(player: Player, targetUserIdAny: any): (boolean, string)
	local targetUserId = math.floor(tonumber(targetUserIdAny) or 0)
	if targetUserId <= 0 or targetUserId == player.UserId then
		return false, "Pick another player to challenge."
	end
	local target = Players:GetPlayerByUserId(targetUserId)
	if not target then
		return false, "That player left this server."
	end
	local profile = DataManager.GetProfile(player)
	if not profile or type(profile.ObbySegments) ~= "table" or #profile.ObbySegments <= 0 then
		return false, "Build a course before challenging someone."
	end
	local cfg = challengeCfg()
	local cooldown = math.max(15, math.floor(tonumber(cfg.ChallengeCooldownSec) or 45))
	local now = os.clock()
	if (lastChallengeSendAt[player.UserId] or 0) + cooldown > now then
		return false, ("Challenge cooldown — wait %ds."):format(
			math.ceil((lastChallengeSendAt[player.UserId] or 0) + cooldown - now)
		)
	end
	-- Duplicate pending invite protection
	for _, pending in pairs(pendingChallenges) do
		if pending.FromUserId == player.UserId and pending.ToUserId == targetUserId and pending.ExpiresAt > now then
			return false, "Challenge already pending with that player."
		end
	end
	local ttl = math.max(20, math.floor(tonumber(cfg.ChallengeInviteTtlSec) or 75))
	local inviteId = HttpService:GenerateGUID(false)
	pendingChallenges[inviteId] = {
		FromUserId = player.UserId,
		ToUserId = targetUserId,
		ExpiresAt = now + ttl,
	}
	lastChallengeSendAt[player.UserId] = now
	local pieces = #profile.ObbySegments
	local verified = profile.CourseVerified == true
	local diff = tostring(player:GetAttribute("CompDiff") or "—")
	challengeInviteEvent:FireClient(
		target,
		inviteId,
		player.UserId,
		player.DisplayName,
		pieces,
		verified,
		diff,
		ttl
	)
	AnalyticsTracker.LogCustom(player, "ChallengeSent", 1)
	feedbackEvent:FireClient(player, "Info", 0, ("Challenge sent to %s — waiting…"):format(target.DisplayName))
	return true, ("Challenged %s!"):format(target.DisplayName)
end

respondChallengeFunc.OnServerInvoke = function(player: Player, inviteIdAny: any, acceptAny: any): (boolean, string, number?)
	if type(inviteIdAny) ~= "string" or inviteIdAny == "" then
		return false, "Invalid challenge.", nil
	end
	local pending = pendingChallenges[inviteIdAny]
	if not pending then
		return false, "Challenge expired or already answered.", nil
	end
	-- Auth before consume — non-recipients must not burn invites (05A)
	if pending.ToUserId ~= player.UserId then
		return false, "That challenge is not for you.", nil
	end
	if os.clock() > pending.ExpiresAt then
		pendingChallenges[inviteIdAny] = nil
		return false, "Challenge expired.", nil
	end
	pendingChallenges[inviteIdAny] = nil
	local from = Players:GetPlayerByUserId(pending.FromUserId)
	local accept = acceptAny == true
	if not accept then
		if from then
			feedbackEvent:FireClient(from, "Info", 0, ("%s declined your challenge."):format(player.DisplayName))
		end
		return true, "Declined.", nil
	end
	if not from then
		return false, "Challenger left the server.", nil
	end
	AnalyticsTracker.LogCustom(player, "ChallengeAccepted", 1)
	feedbackEvent:FireClient(from, "Info", 0, ("%s accepted — watch their wipe!"):format(player.DisplayName))
	-- Client teleports to FromUserId StartPad; guest-run lifecycle stays authoritative
	return true, ("Accepted — touch %s's Start Pad to race."):format(from.DisplayName), from.UserId
end
