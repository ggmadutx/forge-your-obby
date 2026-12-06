--!strict
-- Tracks friend co-op bonus in-server and broadcasts clutch spectate alerts.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Remotes = require(ReplicatedStorage.Shared.Remotes)

local clutchAlertEvent = Remotes.GetEvent("ClutchAlertEvent")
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
