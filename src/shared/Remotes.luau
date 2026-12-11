--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Remotes = {}

local REMOTE_EVENTS = {
	"MineNode",
	"MiningFeedback",
	"TrainRep",
	"TrainingFeedback",
	"AbilityUsed",
	"ObbyFeedback",
	"ClutchAlertEvent",
	"ServerAnnounce", -- Phase 13: bounty / live-ops shouts
	"ClientMetric", -- Phase 14: dock zone / UX telemetry
	"ChallengeInvite", -- Sprint 03: course challenge notification to recipient
}

local REMOTE_FUNCTIONS = {
	"CraftEquip",
	"PlaceObbyPiece",
	"ClearObby",
	"ClaimOfflineRewards",
	"BuyMerchantItem",
	"GiftObbyPiece",
	"LikeObby",
	"BuyUpgrade",
	"EquipTrail",
	"Rebirth",
	"StartForge",
	"ClaimForge",
	"StartForgeRecipe", -- alias
	"ClaimCompletedForge", -- alias
	"VerifyCourse",
	"ApplyLaneTemplate", -- Phase 13 builder presets
	"ClaimFriendDailyQuest",
	"ClaimWeeklyUpdateGift", -- Soft launch: Saturday Update Gift pattern
	"SendCourseChallenge", -- Sprint 03: architect → runner invite
	"RespondCourseChallenge", -- Sprint 03: accept / decline
}

function Remotes.GetFolder(): Folder
	if RunService:IsServer() then
		local folder = ReplicatedStorage:FindFirstChild("Remotes") :: Folder?
		if not folder then
			folder = Instance.new("Folder")
			folder.Name = "Remotes"
			folder.Parent = ReplicatedStorage
		end

		for _, name in ipairs(REMOTE_EVENTS) do
			if not folder:FindFirstChild(name) then
				local ev = Instance.new("RemoteEvent")
				ev.Name = name
				ev.Parent = folder
			end
		end

		for _, name in ipairs(REMOTE_FUNCTIONS) do
			if not folder:FindFirstChild(name) then
				local fn = Instance.new("RemoteFunction")
				fn.Name = name
				fn.Parent = folder
			end
		end

		return folder
	else
		return ReplicatedStorage:WaitForChild("Remotes") :: Folder
	end
end

function Remotes.GetEvent(name: string): RemoteEvent
	return Remotes.GetFolder():WaitForChild(name) :: RemoteEvent
end

function Remotes.GetFunction(name: string): RemoteFunction
	return Remotes.GetFolder():WaitForChild(name) :: RemoteFunction
end

return Remotes
