--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local PieceSpecs = require(ReplicatedStorage.Shared.PieceSpecs)
local LanePath = require(ReplicatedStorage.Shared.LanePath)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

local player = Players.LocalPlayer
-- Touch-primary: hide [Key] hints; still enlarge hit targets whenever TouchEnabled
local IS_TOUCH = UserInputService.TouchEnabled
local TOUCH_ONLY = IS_TOUCH and not UserInputService.KeyboardEnabled
local TOUCH_MIN_PX = 44
local MOBILE_CONTROL_CLEARANCE = 148 -- keep dock above jump / thumbstick zones

local function keyLabel(key: string?, label: string): string
	if TOUCH_ONLY or type(key) ~= "string" or key == "" then
		return label
	end
	return ("[%s] %s"):format(key, label)
end
local placeFunc = Remotes.GetFunction("PlaceObbyPiece")
local clearFunc = Remotes.GetFunction("ClearObby")
local likeFunc = Remotes.GetFunction("LikeObby")
local claimOfflineFunc = Remotes.GetFunction("ClaimOfflineRewards")
local buyUpgradeFunc = Remotes.GetFunction("BuyUpgrade")
local equipTrailFunc = Remotes.GetFunction("EquipTrail")
local rebirthFunc = Remotes.GetFunction("Rebirth")
local applyTemplateFunc = Remotes.GetFunction("ApplyLaneTemplate")
local serverAnnounce = Remotes.GetEvent("ServerAnnounce")
local clientMetric = Remotes.GetEvent("ClientMetric")
local buyMerchantFunc = Remotes.GetFunction("BuyMerchantItem")
local giftPieceFunc = Remotes.GetFunction("GiftObbyPiece")
local claimWeeklyGiftFunc = Remotes.GetFunction("ClaimWeeklyUpdateGift")

local craftFunc = Remotes.GetFunction("CraftEquip")
local trainEvent = Remotes.GetEvent("TrainRep")
local abilityEvent = Remotes.GetEvent("AbilityUsed")
local feedbackEvent = Remotes.GetEvent("ObbyFeedback")

local lastAbilityUse: { [string]: number } = {}
local airDashUsedInJump = false
local activeRunStart: number? = nil
local lastVisitedOwnerId: number? = nil
local lastVisitedOwnerName: string? = nil
local destroyGhost: () -> ()
local updateGhostPreview: () -> ()
local selectedTurn: string = "Forward"

local ORE_SHORT: { [string]: string } = {
	Iron = "Fe",
	Titanium = "Ti",
	Obsidian = "Obs",
	Hardwood = "Wd",
	ScrapGears = "Gear",
	MagmaCore = "Mag",
	FrostCrystal = "Fr",
	AetherShard = "Ae",
}
local ORE_ORDER = {
	"Iron",
	"Titanium",
	"Obsidian",
	"Hardwood",
	"ScrapGears",
	"MagmaCore",
	"FrostCrystal",
	"AetherShard",
}

local function formatCost(costTable: { [string]: number }?): string
	if not costTable then
		return "?"
	end
	local parts = {}
	for _, oreName in ipairs(ORE_ORDER) do
		local qty = costTable[oreName]
		if qty and qty > 0 then
			table.insert(parts, ("%d %s"):format(qty, ORE_SHORT[oreName] or oreName))
		end
	end
	-- Catch any mats not in ORE_ORDER
	for oreName, qty in pairs(costTable) do
		local n = tonumber(qty) or 0
		if n > 0 and ORE_SHORT[oreName] == nil then
			table.insert(parts, ("%d %s"):format(n, tostring(oreName)))
		end
	end
	return if #parts > 0 then table.concat(parts, "+") else "Free"
end

local function formatPieceCost(pieceType: string): string
	local def = GameConfig.ObbyPieces[pieceType]
	return formatCost(if def then def.Cost else nil)
end

local function formatEquipCost(equipName: string): string
	local def = GameConfig.GymEquipment[equipName]
	return formatCost(if def then def.Cost else nil)
end

local playerGui = player:WaitForChild("PlayerGui")
for _, guiName in ipairs({ "ObbyPolishHud", "ForgeUnifiedHud" }) do
	local existingHud = playerGui:FindFirstChild(guiName)
	if existingHud then
		existingHud:Destroy()
	end
end

local toastBus = playerGui:FindFirstChild("ForgeToastBus") :: BindableEvent?
if not toastBus then
	toastBus = Instance.new("BindableEvent")
	toastBus.Name = "ForgeToastBus"
	toastBus.Parent = playerGui
end

local screenGui = Instance.new("ScreenGui")
screenGui.Name = "ForgeUnifiedHud"
screenGui.ResetOnSpawn = false
screenGui.IgnoreGuiInset = true
screenGui.DisplayOrder = 20
screenGui.Parent = playerGui

-- Stacked top chrome (IgnoreGuiInset): sit below Roblox core buttons
local HUD_TOP = 54
local TOP_STACK_H = 78
local HUD_BELOW_TOP = HUD_TOP + TOP_STACK_H + 8 -- ~140

local function styleCard(frame: GuiObject, strokeColor: Color3, radius: number?)
	frame.BackgroundColor3 = Color3.fromRGB(16, 20, 28)
	frame.BackgroundTransparency = 0.12
	frame.BorderSizePixel = 0
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius or 10)
	corner.Parent = frame
	local stroke = Instance.new("UIStroke")
	stroke.Color = strokeColor
	stroke.Thickness = 1.25
	stroke.Parent = frame
end

local function makeActionBtn(parent: Instance, size: UDim2, pos: UDim2, text: string, bg: Color3, textColor: Color3?): TextButton
	local btn = Instance.new("TextButton")
	local width = size.X.Offset
	local height = size.Y.Offset
	if IS_TOUCH and height > 0 and height < TOUCH_MIN_PX then
		height = TOUCH_MIN_PX
	end
	if IS_TOUCH and width > 0 and width < TOUCH_MIN_PX then
		width = TOUCH_MIN_PX
	end
	btn.Size = if size.X.Scale == 0 and size.Y.Scale == 0
		then UDim2.fromOffset(width, height)
		else size
	btn.Position = pos
	btn.BackgroundColor3 = bg
	btn.BorderSizePixel = 0
	btn.Font = Enum.Font.GothamBold
	btn.TextSize = if IS_TOUCH then 12 else 11
	btn.TextColor3 = textColor or Color3.fromRGB(240, 246, 255)
	btn.Text = text
	btn.TextWrapped = IS_TOUCH
	btn.AutoButtonColor = true
	btn.Active = true
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 6)
	c.Parent = btn
	btn.Parent = parent
	return btn
end

-- 1. Top Resource & Stat stack (2 rows — no single-line crush)
local topBar = Instance.new("Frame")
topBar.Name = "TopResourceBar"
topBar.Size = UDim2.new(0.94, 0, 0, TOP_STACK_H)
topBar.Position = UDim2.new(0.5, 0, 0, HUD_TOP)
topBar.AnchorPoint = Vector2.new(0.5, 0)
topBar.ClipsDescendants = true
styleCard(topBar, Color3.fromRGB(68, 82, 108), 10)
topBar.Parent = screenGui

local topPad = Instance.new("UIPadding")
topPad.PaddingLeft = UDim.new(0, 10)
topPad.PaddingRight = UDim.new(0, 10)
topPad.PaddingTop = UDim.new(0, 6)
topPad.PaddingBottom = UDim.new(0, 6)
topPad.Parent = topBar

local topCol = Instance.new("UIListLayout")
topCol.FillDirection = Enum.FillDirection.Vertical
topCol.HorizontalAlignment = Enum.HorizontalAlignment.Center
topCol.VerticalAlignment = Enum.VerticalAlignment.Center
topCol.Padding = UDim.new(0, 4)
topCol.Parent = topBar

local function makeTopRow(name: string): Frame
	local row = Instance.new("Frame")
	row.Name = name
	row.Size = UDim2.new(1, 0, 0, 30)
	row.BackgroundTransparency = 1
	row.Parent = topBar
	local lay = Instance.new("UIListLayout")
	lay.FillDirection = Enum.FillDirection.Horizontal
	lay.HorizontalAlignment = Enum.HorizontalAlignment.Center
	lay.VerticalAlignment = Enum.VerticalAlignment.Center
	lay.Padding = UDim.new(0, 12)
	lay.Parent = row
	return row
end

local topRowPrimary = makeTopRow("TopRowPrimary")
local topRowSecondary = makeTopRow("TopRowSecondary")

local function makeTopStat(parent: Instance, name: string, width: number, color: Color3, initialText: string?): TextLabel
	local lbl = Instance.new("TextLabel")
	lbl.Name = name
	lbl.Size = UDim2.fromOffset(width, 26)
	lbl.BackgroundTransparency = 1
	lbl.Font = Enum.Font.GothamBold
	lbl.TextSize = if IS_TOUCH then 12 else 13
	lbl.TextColor3 = color
	lbl.Text = initialText or ""
	lbl.TextTruncate = Enum.TextTruncate.AtEnd
	lbl.Parent = parent
	return lbl
end

local coursePill = makeTopStat(topRowPrimary, "CoursePill", 110, Color3.fromRGB(130, 235, 165), "OBBY: 0/20")
local trophiesPill = makeTopStat(topRowPrimary, "TrophiesPill", 150, Color3.fromRGB(255, 215, 70), "TROPHIES: 0 (R0)")
local statsPill = makeTopStat(topRowPrimary, "StatsPill", 210, Color3.fromRGB(255, 165, 95), "Up: 5 | Low: 5 | Cardio: 5")
local oresPill = makeTopStat(topRowSecondary, "OresPill", if IS_TOUCH then 520 else 620, Color3.fromRGB(175, 225, 255), "Loading mats…")
oresPill.TextXAlignment = Enum.TextXAlignment.Center

-- Mutated ore bag (server syncs Mutated_Molten / Prismatic / VoidTouched)
local MUTATED_ORDER = { "Molten", "Prismatic", "VoidTouched" }
local MUTATED_SHORT: { [string]: string } = {
	Molten = "Mo",
	Prismatic = "Pr",
	VoidTouched = "Vd",
}
local mutatedPill = Instance.new("TextLabel")
mutatedPill.Name = "MutatedOreBagPill"
mutatedPill.Size = UDim2.fromOffset(if IS_TOUCH then 340 else 300, 24)
mutatedPill.Position = UDim2.new(0.5, 0, 0, HUD_BELOW_TOP)
mutatedPill.AnchorPoint = Vector2.new(0.5, 0)
mutatedPill.BackgroundColor3 = Color3.fromRGB(28, 22, 40)
mutatedPill.BackgroundTransparency = 0.2
mutatedPill.Font = Enum.Font.GothamBold
mutatedPill.TextSize = 12
mutatedPill.TextColor3 = Color3.fromRGB(210, 170, 255)
mutatedPill.TextXAlignment = Enum.TextXAlignment.Center
mutatedPill.Text = "MUT BAG: Mo 0 · Pr 0 · Vd 0"
mutatedPill.Visible = true
local mutatedCorner = Instance.new("UICorner")
mutatedCorner.CornerRadius = UDim.new(0, 6)
mutatedCorner.Parent = mutatedPill
local mutatedPad = Instance.new("UIPadding")
mutatedPad.PaddingLeft = UDim.new(0, 10)
mutatedPad.PaddingRight = UDim.new(0, 10)
mutatedPad.Parent = mutatedPill
mutatedPill.Parent = screenGui

local hudAssets = if type(GameConfig.Assets) == "table" then GameConfig.Assets.Hud else nil
local function makeHudBadge(name: string, assetId: string?): ImageLabel
	local badge = Instance.new("ImageLabel")
	badge.Name = name
	badge.Size = UDim2.fromOffset(22, 22)
	badge.BackgroundTransparency = 1
	badge.Visible = false
	badge.ScaleType = Enum.ScaleType.Fit
	if GameConfig.IsLiveAssetId(assetId) then
		badge.Image = assetId :: string
	end
	badge.Parent = topRowPrimary
	return badge
end
local trophyBadge = makeHudBadge("TrophyBadge", if type(hudAssets) == "table" then hudAssets.TrophyBadge else nil)
local verifiedBadge = makeHudBadge("VerifiedArchitectBadge", if type(hudAssets) == "table" then hudAssets.VerifiedArchitectBadge else nil)

local shopToggleBtn = makeActionBtn(
	topRowPrimary,
	UDim2.fromOffset(if IS_TOUCH then 128 else 120, if IS_TOUCH then 32 else 28),
	UDim2.new(),
	keyLabel("B", "SHOP"),
	Color3.fromRGB(235, 165, 45),
	Color3.fromRGB(20, 24, 32)
)

-- 2. Live Speedrun Stopwatch & Arena Event Pill
local subStatusPill = Instance.new("TextLabel")
subStatusPill.Size = UDim2.fromOffset(300, 24)
subStatusPill.Position = UDim2.new(0.5, 0, 0, HUD_BELOW_TOP + 28)
subStatusPill.AnchorPoint = Vector2.new(0.5, 0)
subStatusPill.BackgroundColor3 = Color3.fromRGB(20, 26, 38)
subStatusPill.BackgroundTransparency = 0.28
subStatusPill.Font = Enum.Font.GothamBold
subStatusPill.TextSize = 12
subStatusPill.TextColor3 = Color3.fromRGB(255, 220, 95)
subStatusPill.Visible = false
local subCorner = Instance.new("UICorner")
subCorner.CornerRadius = UDim.new(0, 6)
subCorner.Parent = subStatusPill
subStatusPill.Parent = screenGui

-- 3. Toast Banner pool (Phase 14: reuse up to 3 stacked slots)
type ToastSlot = { Frame: Frame, Label: TextLabel, Token: number }
local toastPool: { ToastSlot } = {}
local toastCursor = 0
local TOAST_BASE_Y = HUD_BELOW_TOP + 56
for i = 1, 3 do
	local frame = Instance.new("Frame")
	frame.Name = "Toast_" .. i
	frame.Size = UDim2.fromOffset(520, 34)
	frame.Position = UDim2.new(0.5, -260, 0, TOAST_BASE_Y + (i - 1) * 38)
	frame.BackgroundColor3 = Color3.fromRGB(16, 20, 28)
	frame.BackgroundTransparency = 1
	frame.Visible = false
	frame.Parent = screenGui
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = frame
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBold
	label.TextSize = 13
	label.TextColor3 = Color3.fromRGB(255, 255, 255)
	label.TextTransparency = 1
	label.Parent = frame
	toastPool[i] = { Frame = frame, Label = label, Token = 0 }
end

local function showToast(message: string, accentColor: Color3?)
	toastCursor = (toastCursor % #toastPool) + 1
	local slot = toastPool[toastCursor]
	slot.Token += 1
	local currentToken = slot.Token
	slot.Label.Text = message
	slot.Label.TextColor3 = accentColor or Color3.fromRGB(255, 255, 255)
	slot.Frame.Visible = true
	slot.Frame.BackgroundTransparency = 0.14
	slot.Label.TextTransparency = 0
	task.delay(2.8, function()
		if slot.Token ~= currentToken then
			return
		end
		local fadeBg = TweenService:Create(slot.Frame, TweenInfo.new(0.3), { BackgroundTransparency = 1 })
		local fadeTxt = TweenService:Create(slot.Label, TweenInfo.new(0.3), { TextTransparency = 1 })
		fadeBg:Play()
		fadeTxt:Play()
		fadeTxt.Completed:Connect(function()
			if slot.Token == currentToken then
				slot.Frame.Visible = false
			end
		end)
	end)
end

toastBus.Event:Connect(function(msg: any, col: any)
	showToast(tostring(msg), if typeof(col) == "Color3" then col else nil)
end)

-- 4. Welcome-Back Offline Progress Banner (hero when lane grew)
local offlineBanner = Instance.new("Frame")
offlineBanner.Name = "OfflineRewardBanner"
offlineBanner.Size = UDim2.fromOffset(500, 72)
offlineBanner.Position = UDim2.new(0.5, -250, 0, HUD_BELOW_TOP + 90)
styleCard(offlineBanner, Color3.fromRGB(255, 215, 70), 10)
offlineBanner.Visible = false
offlineBanner.Parent = screenGui

local offlineTitle = Instance.new("TextLabel")
offlineTitle.Name = "OfflineTitle"
offlineTitle.Size = UDim2.new(1, -140, 0, 20)
offlineTitle.Position = UDim2.fromOffset(12, 6)
offlineTitle.BackgroundTransparency = 1
offlineTitle.Font = Enum.Font.GothamBlack
offlineTitle.TextSize = 14
offlineTitle.TextXAlignment = Enum.TextXAlignment.Left
offlineTitle.TextColor3 = Color3.fromRGB(255, 230, 120)
offlineTitle.Text = "WELCOME BACK"
offlineTitle.Parent = offlineBanner

local offlineText = Instance.new("TextLabel")
offlineText.Size = UDim2.new(1, -140, 1, -28)
offlineText.Position = UDim2.fromOffset(12, 26)
offlineText.BackgroundTransparency = 1
offlineText.Font = Enum.Font.GothamBold
offlineText.TextSize = 12
offlineText.TextWrapped = true
offlineText.TextXAlignment = Enum.TextXAlignment.Left
offlineText.TextYAlignment = Enum.TextYAlignment.Top
offlineText.TextColor3 = Color3.fromRGB(245, 248, 255)
offlineText.Parent = offlineBanner

local claimOfflineBtn = makeActionBtn(offlineBanner, UDim2.fromOffset(118, 44), UDim2.new(1, -128, 0.5, -22), "CLAIM", Color3.fromRGB(70, 200, 115), Color3.fromRGB(16, 24, 18))
claimOfflineBtn.MouseButton1Click:Connect(function()
	local ok, msg = claimOfflineFunc:InvokeServer()
	showToast(tostring(msg), if ok then Color3.fromRGB(255, 220, 80) else Color3.fromRGB(255, 120, 120))
	if ok then
		offlineBanner.Visible = false
		-- Mutation claims also fire FirstLaneGrew / LaneGrewClaimed → teleport + juice
	end
end)

-- Warm-up rust: temporary sluggish mine/train after long absence (stats never deleted)
local rustBanner = Instance.new("Frame")
rustBanner.Name = "RustWarmupBanner"
rustBanner.Size = UDim2.fromOffset(500, 56)
rustBanner.Position = UDim2.new(0.5, -250, 0, HUD_BELOW_TOP + 186)
styleCard(rustBanner, Color3.fromRGB(160, 140, 100), 10)
rustBanner.Visible = false
rustBanner.Parent = screenGui

local rustText = Instance.new("TextLabel")
rustText.Size = UDim2.new(1, -16, 1, -8)
rustText.Position = UDim2.fromOffset(8, 4)
rustText.BackgroundTransparency = 1
rustText.Font = Enum.Font.GothamBold
rustText.TextSize = 12
rustText.TextWrapped = true
rustText.TextXAlignment = Enum.TextXAlignment.Left
rustText.TextColor3 = Color3.fromRGB(255, 240, 210)
rustText.Text = ""
rustText.Parent = rustBanner

local function refreshRustBanner()
	local stacks = math.max(0, math.floor(tonumber(player:GetAttribute("RustStacks")) or 0))
	local repsLeft = math.max(0, math.floor(tonumber(player:GetAttribute("RustRepsLeft")) or 0))
	if stacks <= 0 then
		rustBanner.Visible = false
		return
	end
	-- Sit under offline banner when both show
	local offlineUp = offlineBanner.Visible
	rustBanner.Position = UDim2.new(0.5, -250, 0, if offlineUp then HUD_BELOW_TOP + 186 else HUD_BELOW_TOP + 90)
	rustText.Text = ("You're rusty (x%d) — mining hits softer until you warm up.\nTrain %d gym rep%s or clear your own lane to shake it off."):format(
		stacks,
		math.max(1, repsLeft),
		if repsLeft == 1 then "" else "s"
	)
	rustBanner.Visible = true
end

player:GetAttributeChangedSignal("RustStacks"):Connect(refreshRustBanner)
player:GetAttributeChangedSignal("RustRepsLeft"):Connect(refreshRustBanner)
player:GetAttributeChangedSignal("PendingOfflineTrophies"):Connect(function()
	task.defer(refreshRustBanner)
end)

-- Soft-launch: Studio-only style publish reminder when catalog Ids are still placeholders
local publishBanner = Instance.new("Frame")
publishBanner.Name = "SoftLaunchPublishBanner"
publishBanner.Size = UDim2.fromOffset(520, 36)
publishBanner.Position = UDim2.new(0.5, -260, 0, HUD_BELOW_TOP + 58)
styleCard(publishBanner, Color3.fromRGB(255, 140, 70), 8)
publishBanner.Visible = false
publishBanner.Parent = screenGui

local publishText = Instance.new("TextLabel")
publishText.Size = UDim2.new(1, -16, 1, -4)
publishText.Position = UDim2.fromOffset(8, 2)
publishText.BackgroundTransparency = 1
publishText.Font = Enum.Font.GothamBold
publishText.TextSize = 12
publishText.TextXAlignment = Enum.TextXAlignment.Left
publishText.TextColor3 = Color3.fromRGB(255, 245, 230)
publishText.Text = "SOFT LAUNCH: paste live Creator Hub Ids for TrophyFrenzy / LowG products"
publishText.Parent = publishBanner

local function refreshPublishBanner()
	local missing = tostring(ReplicatedStorage:GetAttribute("SoftLaunchMissingProducts") or "")
	local soft = if type(GameConfig.SoftLaunch) == "table" then GameConfig.SoftLaunch else nil
	local show = soft ~= nil and soft.Enabled ~= false and missing ~= ""
	if show then
		publishText.Text = ("SOFT LAUNCH — set live product Ids: %s"):format(missing)
	end
	publishBanner.Visible = show
end
refreshPublishBanner()
ReplicatedStorage:GetAttributeChangedSignal("SoftLaunchMissingProducts"):Connect(refreshPublishBanner)

-- Saturday Update Gift banner (once / UTC week)
local weeklyGiftBanner = Instance.new("Frame")
weeklyGiftBanner.Name = "WeeklyUpdateGiftBanner"
weeklyGiftBanner.Size = UDim2.fromOffset(460, 48)
weeklyGiftBanner.Position = UDim2.new(0.5, -230, 0, 190)
styleCard(weeklyGiftBanner, Color3.fromRGB(120, 210, 255), 10)
weeklyGiftBanner.Visible = false
weeklyGiftBanner.Parent = screenGui

local weeklyGiftText = Instance.new("TextLabel")
weeklyGiftText.Size = UDim2.new(1, -130, 1, -8)
weeklyGiftText.Position = UDim2.fromOffset(12, 4)
weeklyGiftText.BackgroundTransparency = 1
weeklyGiftText.Font = Enum.Font.GothamBold
weeklyGiftText.TextSize = 12
weeklyGiftText.TextWrapped = true
weeklyGiftText.TextXAlignment = Enum.TextXAlignment.Left
weeklyGiftText.TextColor3 = Color3.fromRGB(245, 250, 255)
weeklyGiftText.Text = "SATURDAY UPDATE GIFT ready"
weeklyGiftText.Parent = weeklyGiftBanner

local claimWeeklyGiftBtn = makeActionBtn(
	weeklyGiftBanner,
	UDim2.fromOffset(110, 34),
	UDim2.new(1, -120, 0.5, -17),
	"CLAIM GIFT",
	Color3.fromRGB(70, 170, 220),
	Color3.fromRGB(16, 24, 28)
)
claimWeeklyGiftBtn.MouseButton1Click:Connect(function()
	local ok, msg = claimWeeklyGiftFunc:InvokeServer()
	showToast(tostring(msg), if ok then Color3.fromRGB(120, 230, 255) else Color3.fromRGB(255, 120, 120))
	if ok then
		weeklyGiftBanner.Visible = false
	end
end)

local function refreshWeeklyGiftBanner()
	local available = player:GetAttribute("WeeklyGiftAvailable") == true
	local label = tostring(player:GetAttribute("WeeklyGiftLabel") or "Weekly Gift")
	weeklyGiftText.Text = ("SATURDAY UPDATE GIFT — %s"):format(label)
	weeklyGiftBanner.Visible = available
end
refreshWeeklyGiftBanner()
player:GetAttributeChangedSignal("WeeklyGiftAvailable"):Connect(refreshWeeklyGiftBanner)
player:GetAttributeChangedSignal("WeeklyGiftLabel"):Connect(refreshWeeklyGiftBanner)

-- Phase 12: End-of-run card + featured lane browser
local lastRunOwnerId: number? = nil
local lastRunOwnerName: string? = nil
local lastRunPb: number? = nil

local runCard = Instance.new("Frame")
runCard.Name = "EndOfRunCard"
runCard.Size = UDim2.fromOffset(360, 188)
runCard.Position = UDim2.new(0.5, -180, 0.5, -94)
styleCard(runCard, Color3.fromRGB(255, 210, 80), 12)
runCard.Visible = false
runCard.Parent = screenGui

local runCardTitle = Instance.new("TextLabel")
runCardTitle.Size = UDim2.new(1, -24, 0, 28)
runCardTitle.Position = UDim2.fromOffset(12, 10)
runCardTitle.BackgroundTransparency = 1
runCardTitle.Font = Enum.Font.GothamBlack
runCardTitle.TextSize = 18
runCardTitle.TextXAlignment = Enum.TextXAlignment.Left
runCardTitle.TextColor3 = Color3.fromRGB(255, 230, 120)
runCardTitle.Text = "COURSE CLEAR"
runCardTitle.Parent = runCard

local runCardBody = Instance.new("TextLabel")
runCardBody.Size = UDim2.new(1, -24, 0, 84)
runCardBody.Position = UDim2.fromOffset(12, 42)
runCardBody.BackgroundTransparency = 1
runCardBody.Font = Enum.Font.GothamBold
runCardBody.TextSize = 13
runCardBody.TextWrapped = true
runCardBody.TextXAlignment = Enum.TextXAlignment.Left
runCardBody.TextYAlignment = Enum.TextYAlignment.Top
runCardBody.TextColor3 = Color3.fromRGB(230, 236, 248)
runCardBody.Text = ""
runCardBody.Parent = runCard

local runCardFirstClear = false
local runCardRetry = makeActionBtn(runCard, UDim2.fromOffset(160, 36), UDim2.new(0, 12, 1, -48), "RETRY", Color3.fromRGB(70, 200, 115), Color3.fromRGB(16, 24, 18))
local runCardClose = makeActionBtn(runCard, UDim2.fromOffset(160, 36), UDim2.new(1, -172, 1, -48), "CLOSE", Color3.fromRGB(60, 70, 90), Color3.fromRGB(230, 236, 248))
runCardClose.MouseButton1Click:Connect(function()
	if runCardFirstClear then
		runCard.Visible = false
		local quarry = GameConfig.ObbyLayout and GameConfig.ObbyLayout.QuarryCenter
		local char = player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root and typeof(quarry) == "Vector3" then
			root.CFrame = CFrame.new(quarry + Vector3.new(0, 8, 0))
			showToast("Ember Quarry — mine a glowing vein!", Color3.fromRGB(255, 170, 90))
		end
		return
	end
	runCard.Visible = false
end)

local browseModal = Instance.new("Frame")
browseModal.Name = "LaneBrowserModal"
browseModal.Size = UDim2.fromOffset(380, 320)
browseModal.Position = UDim2.new(0.5, -190, 0.5, -160)
styleCard(browseModal, Color3.fromRGB(90, 160, 220), 12)
browseModal.Visible = false
browseModal.Parent = screenGui

local browseTitle = Instance.new("TextLabel")
browseTitle.Size = UDim2.new(1, -24, 0, 28)
browseTitle.Position = UDim2.fromOffset(12, 10)
browseTitle.BackgroundTransparency = 1
browseTitle.Font = Enum.Font.GothamBlack
browseTitle.TextSize = 16
browseTitle.TextXAlignment = Enum.TextXAlignment.Left
browseTitle.TextColor3 = Color3.fromRGB(170, 220, 255)
browseTitle.Text = "VISIT A LANE"
browseTitle.Parent = browseModal

local browseClose = makeActionBtn(browseModal, UDim2.fromOffset(72, 28), UDim2.new(1, -84, 0, 10), "CLOSE", Color3.fromRGB(60, 70, 90), Color3.fromRGB(230, 236, 248))
browseClose.MouseButton1Click:Connect(function()
	browseModal.Visible = false
end)

local browseScroll = Instance.new("ScrollingFrame")
browseScroll.Size = UDim2.new(1, -24, 1, -56)
browseScroll.Position = UDim2.fromOffset(12, 44)
browseScroll.BackgroundTransparency = 1
browseScroll.BorderSizePixel = 0
browseScroll.ScrollBarThickness = 5
browseScroll.CanvasSize = UDim2.fromOffset(0, 0)
browseScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
browseScroll.Parent = browseModal

local browseLayout = Instance.new("UIListLayout")
browseLayout.Padding = UDim.new(0, 6)
browseLayout.SortOrder = Enum.SortOrder.LayoutOrder
browseLayout.Parent = browseScroll

local function findStartPadForUser(userId: number): BasePart?
	local root = workspace:FindFirstChild("PlayerObbies")
	local folder = root and root:FindFirstChild("Obby_" .. tostring(userId))
	local pad = folder and folder:FindFirstChild("StartPad")
	if pad and pad:IsA("BasePart") then
		return pad
	end
	return nil
end

local function teleportToStartPad(pad: BasePart)
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return
	end
	root.CFrame = pad.CFrame + Vector3.new(0, 4, 0)
end

local function retryLastRun()
	runCard.Visible = false
	local ownerId = lastRunOwnerId or player.UserId
	local pad = findStartPadForUser(ownerId)
	if not pad then
		showToast("Could not find that lane's Start Pad.", Color3.fromRGB(255, 140, 120))
		return
	end
	teleportToStartPad(pad)
	showToast("Retry — touch the Start Pad to begin!", Color3.fromRGB(110, 235, 145))
end

runCardRetry.MouseButton1Click:Connect(retryLastRun)

local function refreshLaneBrowser()
	for _, child in ipairs(browseScroll:GetChildren()) do
		if child:IsA("TextButton") then
			child:Destroy()
		end
	end
	local order = 0
	local function addRow(label: string, userId: number)
		order += 1
		local btn = Instance.new("TextButton")
		btn.Size = UDim2.new(1, -4, 0, 40)
		btn.BackgroundColor3 = Color3.fromRGB(36, 44, 58)
		btn.Font = Enum.Font.GothamBold
		btn.TextSize = 13
		btn.TextColor3 = Color3.fromRGB(230, 236, 248)
		btn.TextXAlignment = Enum.TextXAlignment.Left
		btn.Text = "  " .. label
		btn.LayoutOrder = order
		btn.Parent = browseScroll
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(0, 6)
		c.Parent = btn
		btn.MouseButton1Click:Connect(function()
			local pad = findStartPadForUser(userId)
			if not pad then
				showToast("Lane pad not ready yet.", Color3.fromRGB(255, 140, 120))
				return
			end
			browseModal.Visible = false
			teleportToStartPad(pad)
			showToast(("Visiting %s — touch Start Pad to run!"):format(label), Color3.fromRGB(135, 215, 255))
		end)
	end
	addRow(("Your Lane (%s)"):format(player.DisplayName), player.UserId)
	-- Phase 13 popular board: sort others by likes desc
	local others = {}
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr ~= player then
			table.insert(others, plr)
		end
	end
	table.sort(others, function(a, b)
		local la = tonumber(a:GetAttribute("ObbyLikes")) or 0
		local lb = tonumber(b:GetAttribute("ObbyLikes")) or 0
		if la == lb then
			return (tonumber(a:GetAttribute("ObbyCount")) or 0) > (tonumber(b:GetAttribute("ObbyCount")) or 0)
		end
		return la > lb
	end)
	for rank, plr in ipairs(others) do
		local likes = tonumber(plr:GetAttribute("ObbyLikes")) or 0
		local pieces = tonumber(plr:GetAttribute("ObbyCount")) or 0
		local verified = plr:GetAttribute("CourseVerified") == true
		local hot = if rank <= 3 and likes > 0 then "🔥 " else ""
		local tag = if verified then " ★" else ""
		addRow(("%s#%d %s · %d pcs · %d likes%s"):format(hot, rank, plr.DisplayName, pieces, likes, tag), plr.UserId)
	end
end

local function showEndOfRunCard(
	runTime: number,
	reward: number,
	totalTrophies: number,
	isRecord: boolean,
	ownerLabel: string?,
	firstClearBonus: number?
)
	local starter = math.max(0, math.floor(tonumber(firstClearBonus) or 0))
	runCardFirstClear = starter > 0
	local pbLine = ""
	local prevPb = lastRunPb
	if isRecord then
		pbLine = "\nNEW PERSONAL / VERIFIED RECORD!"
	elseif prevPb and prevPb > 0 and not runCardFirstClear then
		local delta = runTime - prevPb
		pbLine = ("\nPB delta: %+.2fs (best %.2fs)"):format(delta, prevPb)
	end
	local courseLine = if ownerLabel and ownerLabel ~= "" then ("\nCourse: %s"):format(ownerLabel) else ""
	if runCardFirstClear then
		runCardTitle.Text = "FIRST CLEAR!"
		runCardTitle.TextColor3 = Color3.fromRGB(255, 235, 120)
		runCardBody.Text = ("Time: %.2fs\nClear reward: +%d Trophies\nSTARTER BONUS: +%d Trophies\nBag: %d Trophies\nNext: mine ore at Ember Quarry!"):format(
			runTime,
			reward,
			starter,
			totalTrophies
		)
		runCardClose.Text = "GO MINE"
		runCardClose.BackgroundColor3 = Color3.fromRGB(255, 155, 70)
		runCardClose.TextColor3 = Color3.fromRGB(24, 18, 12)
		runCardRetry.Text = "RUN AGAIN"
	else
		runCardTitle.Text = if isRecord then "NEW RECORD!" else "COURSE CLEAR"
		runCardTitle.TextColor3 = Color3.fromRGB(255, 230, 120)
		runCardBody.Text = ("Time: %.2fs\nReward: +%d Trophies (bag %d)%s%s\nTap Retry to race again."):format(
			runTime,
			reward,
			totalTrophies,
			pbLine,
			courseLine
		)
		runCardClose.Text = "CLOSE"
		runCardClose.BackgroundColor3 = Color3.fromRGB(60, 70, 90)
		runCardClose.TextColor3 = Color3.fromRGB(230, 236, 248)
		runCardRetry.Text = "RETRY"
	end
	runCard.Visible = true
end

-- 5. Context-Aware Smart Dock + Ghost Snap-Grid (Phase 10B)
local CollectionService = game:GetService("CollectionService")

local dockCollapsed = false
local plazaTab = "Build" -- Build | Abilities | Lane
local currentZone = "Plaza" -- Quarry | Gym | Plaza
local previewPieceType: string? = nil
local buildPreviewMode = false
local ghostPart: BasePart? = nil
local ghostBillboard: BillboardGui? = nil
local ghostReqLabel: TextLabel? = nil

local GHOST_OK = Color3.fromRGB(60, 220, 120)
local GHOST_BAD = Color3.fromRGB(235, 85, 85)
-- Shared PieceSpecs (Size / YOffset) — keep ghost preview in lockstep with server place
local GHOST_SPECS = PieceSpecs

local layoutCfg = if type(GameConfig.ObbyLayout) == "table" then GameConfig.ObbyLayout else nil
local ZONE_HALF = if layoutCfg then (tonumber(layoutCfg.ZoneHalfExtent) or 30) else 30
local QUARRY_CENTER = if layoutCfg and typeof(layoutCfg.QuarryCenter) == "Vector3" then layoutCfg.QuarryCenter else Vector3.new(-110, 0, -40)
local GYM_CENTER = if layoutCfg and typeof(layoutCfg.GymCenter) == "Vector3" then layoutCfg.GymCenter else Vector3.new(110, 0, -40)

local dock = Instance.new("Frame")
dock.Name = "BottomActionDock"
local dockRowH = if IS_TOUCH then 56 else 48
local dockChromeH = if IS_TOUCH then 40 else 32
local dockActiveH = dockChromeH + dockRowH + 8
local dockBottomPad = if IS_TOUCH then MOBILE_CONTROL_CLEARANCE else 18
local function dockBottomOffset(height: number): number
	return height + dockBottomPad
end

dock.Size = if IS_TOUCH then UDim2.new(1, -24, 0, dockActiveH) else UDim2.fromOffset(860, dockActiveH)
dock.Position = if IS_TOUCH
	then UDim2.new(0.5, 0, 1, -dockBottomOffset(dockActiveH))
	else UDim2.new(0.5, -430, 1, -dockBottomOffset(dockActiveH))
dock.AnchorPoint = if IS_TOUCH then Vector2.new(0.5, 0) else Vector2.new(0, 0)
dock.BackgroundTransparency = 1
dock.Parent = screenGui

local dockCard = Instance.new("Frame")
dockCard.Name = "SmartDockCard"
dockCard.Size = UDim2.new(1, 0, 1, 0)
styleCard(dockCard, Color3.fromRGB(90, 160, 220), 10)
dockCard.Parent = dock

local chrome = Instance.new("Frame")
chrome.Name = "DockChrome"
chrome.Size = UDim2.new(1, -12, 0, dockChromeH)
chrome.Position = UDim2.fromOffset(6, 4)
chrome.BackgroundTransparency = 1
chrome.Parent = dockCard

local zoneLabel = Instance.new("TextLabel")
zoneLabel.Name = "ZoneLabel"
zoneLabel.Size = UDim2.new(0.42, 0, 1, 0)
zoneLabel.BackgroundTransparency = 1
zoneLabel.Font = Enum.Font.GothamBlack
zoneLabel.TextSize = if IS_TOUCH then 12 else 11
zoneLabel.TextXAlignment = Enum.TextXAlignment.Left
zoneLabel.TextColor3 = Color3.fromRGB(170, 220, 255)
zoneLabel.Text = "PLAZA"
zoneLabel.Parent = chrome

local tabStrip = Instance.new("Frame")
tabStrip.Name = "PlazaTabs"
tabStrip.Size = UDim2.new(0.42, 0, 1, 0)
tabStrip.Position = UDim2.new(0.42, 0, 0, 0)
tabStrip.BackgroundTransparency = 1
tabStrip.Parent = chrome

local tabBtnH = if IS_TOUCH then 44 else 26
local tabBtnW = if IS_TOUCH then 72 else 64
local btnTabBuild = makeActionBtn(tabStrip, UDim2.fromOffset(tabBtnW, tabBtnH), UDim2.fromOffset(0, math.floor((dockChromeH - tabBtnH) / 2)), "Build", Color3.fromRGB(55, 72, 98))
local btnTabAbilities = makeActionBtn(tabStrip, UDim2.fromOffset(tabBtnW, tabBtnH), UDim2.fromOffset(tabBtnW + 4, math.floor((dockChromeH - tabBtnH) / 2)), "Abilities", Color3.fromRGB(42, 52, 70))
local btnTabLane = makeActionBtn(tabStrip, UDim2.fromOffset(tabBtnW, tabBtnH), UDim2.fromOffset((tabBtnW + 4) * 2, math.floor((dockChromeH - tabBtnH) / 2)), "Lane", Color3.fromRGB(42, 52, 70))

local collapseBtn = makeActionBtn(
	chrome,
	UDim2.fromOffset(if IS_TOUCH then 110 else 92, tabBtnH),
	UDim2.new(1, if IS_TOUCH then -114 else -96, 0, math.floor((dockChromeH - tabBtnH) / 2)),
	"Hide Dock",
	Color3.fromRGB(58, 64, 78)
)

local showDockPill = makeActionBtn(
	screenGui,
	UDim2.fromOffset(if IS_TOUCH then 140 else 120, if IS_TOUCH then 44 else 32),
	if IS_TOUCH
		then UDim2.new(0.5, -70, 1, -(dockBottomPad + 44))
		else UDim2.new(0.5, -60, 1, -(dockBottomPad + 32)),
	"Show Controls",
	Color3.fromRGB(255, 176, 64),
	Color3.fromRGB(24, 28, 36)
)
showDockPill.Visible = false
showDockPill.ZIndex = 20

local content = Instance.new("ScrollingFrame")
content.Name = "DockContent"
content.Size = UDim2.new(1, -12, 0, dockRowH)
content.Position = UDim2.fromOffset(6, dockChromeH + 4)
content.BackgroundTransparency = 1
content.BorderSizePixel = 0
content.ScrollBarThickness = if IS_TOUCH then 4 else 3
content.ScrollingDirection = Enum.ScrollingDirection.X
content.CanvasSize = UDim2.fromOffset(0, 0)
content.AutomaticCanvasSize = Enum.AutomaticSize.X
content.Parent = dockCard

local contentLayout = Instance.new("UIListLayout")
contentLayout.FillDirection = Enum.FillDirection.Horizontal
contentLayout.VerticalAlignment = Enum.VerticalAlignment.Center
contentLayout.Padding = UDim.new(0, 6)
contentLayout.Parent = content

local padInset = Instance.new("UIPadding")
padInset.PaddingLeft = UDim.new(0, 2)
padInset.Parent = content

local btnH = if IS_TOUCH then 44 else 38
local btnW = if IS_TOUCH then 118 else 112

local function makeDockBtn(text: string, bg: Color3, textColor: Color3?): TextButton
	local btn = makeActionBtn(content, UDim2.fromOffset(btnW, btnH), UDim2.new(), text, bg, textColor)
	btn.TextTruncate = Enum.TextTruncate.AtEnd
	btn.TextSize = if IS_TOUCH then 11 else 11
	btn.LayoutOrder = #content:GetChildren()
	return btn
end

-- Quarry context
local quarryPickLbl = Instance.new("TextLabel")
quarryPickLbl.Name = "QuarryPick"
quarryPickLbl.Size = UDim2.fromOffset(if IS_TOUCH then 150 else 140, btnH)
quarryPickLbl.BackgroundColor3 = Color3.fromRGB(36, 44, 58)
quarryPickLbl.Font = Enum.Font.GothamBold
quarryPickLbl.TextSize = if IS_TOUCH then 12 else 11
quarryPickLbl.TextColor3 = Color3.fromRGB(255, 190, 120)
quarryPickLbl.Text = "Pickaxe T1 | Up 5"
quarryPickLbl.Visible = false
local qpCorner = Instance.new("UICorner")
qpCorner.CornerRadius = UDim.new(0, 6)
qpCorner.Parent = quarryPickLbl
quarryPickLbl.Parent = content

local quarryVeinLbl = Instance.new("TextLabel")
quarryVeinLbl.Name = "QuarryVein"
quarryVeinLbl.Size = UDim2.fromOffset(if IS_TOUCH then 160 else 150, btnH)
quarryVeinLbl.BackgroundColor3 = Color3.fromRGB(36, 44, 58)
quarryVeinLbl.Font = Enum.Font.GothamBold
quarryVeinLbl.TextSize = if IS_TOUCH then 12 else 11
quarryVeinLbl.TextColor3 = Color3.fromRGB(175, 225, 255)
quarryVeinLbl.Text = "Vein: —"
quarryVeinLbl.Visible = false
local qvCorner = Instance.new("UICorner")
qvCorner.CornerRadius = UDim.new(0, 6)
qvCorner.Parent = quarryVeinLbl
quarryVeinLbl.Parent = content

local btnForgeStock = makeDockBtn(keyLabel(nil, "Forge & Stock"), Color3.fromRGB(235, 165, 45), Color3.fromRGB(20, 24, 32))
btnForgeStock.Visible = false

-- Gym context
local btnTrainUpper = makeDockBtn("", Color3.fromRGB(42, 48, 62))
local btnTrainLower = makeDockBtn("", Color3.fromRGB(42, 48, 62))
local btnTrainCardio = makeDockBtn("", Color3.fromRGB(42, 48, 62))
local btnCraftSquat = makeDockBtn("", Color3.fromRGB(58, 42, 74))
local btnCraftTread = makeDockBtn("", Color3.fromRGB(58, 42, 74))
btnTrainUpper.Visible = false
btnTrainLower.Visible = false
btnTrainCardio.Visible = false
btnCraftSquat.Visible = false
btnCraftTread.Visible = false

-- Plaza / build / abilities / lane
local btnPush = makeDockBtn(keyLabel("E", "Push"), Color3.fromRGB(44, 52, 68))
local btnJump = makeDockBtn(keyLabel("F", "Jump"), Color3.fromRGB(44, 52, 68))
local btnDash = makeDockBtn(keyLabel("Q", "Dash"), Color3.fromRGB(44, 52, 68))
local btnLike = makeDockBtn(keyLabel("G", "Upvote"), Color3.fromRGB(68, 135, 95))
local btnBrowseLanes = makeDockBtn("Browse Lanes", Color3.fromRGB(55, 95, 140))
btnBrowseLanes.MouseButton1Click:Connect(function()
	refreshLaneBrowser()
	browseModal.Visible = true
	pcall(function()
		clientMetric:FireServer("LaneBrowseOpen")
	end)
end)
local btnTemplates = makeDockBtn("Templates", Color3.fromRGB(120, 90, 160))
local templateModal = Instance.new("Frame")
templateModal.Name = "TemplatePickerModal"
templateModal.Size = UDim2.fromOffset(320, 200)
templateModal.Position = UDim2.new(0.5, -160, 0.5, -100)
styleCard(templateModal, Color3.fromRGB(140, 110, 200), 12)
templateModal.Visible = false
templateModal.Parent = screenGui
local templateTitle = Instance.new("TextLabel")
templateTitle.Size = UDim2.new(1, -20, 0, 28)
templateTitle.Position = UDim2.fromOffset(10, 8)
templateTitle.BackgroundTransparency = 1
templateTitle.Font = Enum.Font.GothamBlack
templateTitle.TextSize = 15
templateTitle.TextXAlignment = Enum.TextXAlignment.Left
templateTitle.TextColor3 = Color3.fromRGB(235, 220, 255)
templateTitle.Text = "LANE TEMPLATES (empty lane)"
templateTitle.Parent = templateModal
local templateClose = makeActionBtn(templateModal, UDim2.fromOffset(70, 28), UDim2.new(1, -82, 0, 8), "CLOSE", Color3.fromRGB(60, 70, 90), Color3.fromRGB(230, 236, 248))
templateClose.MouseButton1Click:Connect(function()
	templateModal.Visible = false
end)
local TEMPLATE_CHOICES = {
	{ Idx = 1, Label = "1 · Bronze Starter (Easy)" },
	{ Idx = 2, Label = "2 · Ember Gauntlet (Medium)" },
	{ Idx = 3, Label = "3 · Verified Nightmare (Hard)" },
}
for i, choice in ipairs(TEMPLATE_CHOICES) do
	local btn = makeActionBtn(
		templateModal,
		UDim2.new(1, -24, 0, 36),
		UDim2.fromOffset(12, 44 + (i - 1) * 42),
		choice.Label,
		Color3.fromRGB(48, 40, 70),
		Color3.fromRGB(235, 220, 255)
	)
	btn.MouseButton1Click:Connect(function()
		templateModal.Visible = false
		local ok, msg = applyTemplateFunc:InvokeServer(choice.Idx)
		showToast(tostring(msg), if ok then Color3.fromRGB(125, 240, 165) else Color3.fromRGB(255, 140, 120))
	end)
end
btnTemplates.MouseButton1Click:Connect(function()
	templateModal.Visible = true
end)
local btnPreview = makeDockBtn("Preview Off", Color3.fromRGB(70, 88, 120))
local btnTurn = makeDockBtn(keyLabel("R", "Turn Fwd"), Color3.fromRGB(55, 78, 110))

local function refreshTurnButton()
	local short = if selectedTurn == "Forward"
		then "Fwd"
		elseif selectedTurn == "Left"
		then "Left"
		elseif selectedTurn == "Right"
		then "Right"
		elseif selectedTurn == "Up"
		then "Up"
		else "Down"
	btnTurn.Text = keyLabel("R", "Turn " .. short)
	btnTurn.BackgroundColor3 = if selectedTurn == "Forward"
		then Color3.fromRGB(55, 78, 110)
		elseif selectedTurn == "Up" or selectedTurn == "Down"
		then Color3.fromRGB(70, 95, 140)
		else Color3.fromRGB(85, 70, 120)
end

local function cycleTurn()
	selectedTurn = LanePath.NextTurnAfter(LanePath.NormalizeTurn(selectedTurn))
	refreshTurnButton()
	if updateGhostPreview then
		updateGhostPreview()
	end
	showToast(("Next piece: %s"):format(selectedTurn), Color3.fromRGB(170, 210, 255))
end
btnTurn.MouseButton1Click:Connect(cycleTurn)
refreshTurnButton()

local b1 = makeDockBtn(keyLabel("Z", "Stone"), Color3.fromRGB(42, 48, 62))
local b2 = makeDockBtn(keyLabel("X", "Gate"), Color3.fromRGB(42, 48, 62))
local b3 = makeDockBtn(keyLabel("C", "Ledge"), Color3.fromRGB(42, 48, 62))
local b4 = makeDockBtn(keyLabel("V", "DashGap"), Color3.fromRGB(42, 48, 62))
local b5 = makeDockBtn(keyLabel("N", "Bounce"), Color3.fromRGB(58, 42, 74))
local b6 = makeDockBtn(keyLabel("M", "Speed"), Color3.fromRGB(68, 56, 36))
local b7 = makeDockBtn("2x Ring", Color3.fromRGB(78, 66, 32))
local bClear = makeDockBtn(keyLabel("Bksp", "Clear"), Color3.fromRGB(115, 45, 45))

-- Phase 11: remaining catalog pieces in a compact horizontal scroll (full 17 with starters)
local ADVANCED_BUILD: { { Id: string, Short: string, Color: Color3 } } = {
	{ Id = "SweeperBeam", Short = "Sweep", Color = Color3.fromRGB(255, 120, 70) },
	{ Id = "ConveyorBridge", Short = "Convey", Color = Color3.fromRGB(90, 110, 130) },
	{ Id = "CollapsingMagma", Short = "Magma", Color = Color3.fromRGB(255, 70, 35) },
	{ Id = "WindUpdraft", Short = "Wind", Color = Color3.fromRGB(140, 230, 255) },
	{ Id = "BoulderPushGate", Short = "Boulder", Color = Color3.fromRGB(120, 95, 75) },
	{ Id = "GlacierSlalom", Short = "Glacier", Color = Color3.fromRGB(170, 230, 255) },
	{ Id = "GravityInverter", Short = "Gravity", Color = Color3.fromRGB(190, 100, 255) },
	{ Id = "WraparoundWall", Short = "Wrap", Color = Color3.fromRGB(80, 90, 110) },
	{ Id = "HeadhitterArch", Short = "Headhit", Color = Color3.fromRGB(210, 180, 120) },
	{ Id = "IllusionSplitBridge", Short = "Illusion", Color = Color3.fromRGB(180, 160, 255) },
}
local advancedScroll = Instance.new("ScrollingFrame")
advancedScroll.Name = "AdvancedBuildScroll"
advancedScroll.Size = UDim2.fromOffset(if IS_TOUCH then 200 else 220, btnH + 4)
advancedScroll.BackgroundColor3 = Color3.fromRGB(28, 34, 48)
advancedScroll.BackgroundTransparency = 0.25
advancedScroll.BorderSizePixel = 0
advancedScroll.ScrollBarThickness = 3
advancedScroll.ScrollingDirection = Enum.ScrollingDirection.X
advancedScroll.CanvasSize = UDim2.fromOffset(0, 0)
advancedScroll.AutomaticCanvasSize = Enum.AutomaticSize.X
advancedScroll.Visible = false
advancedScroll.Parent = content
local advScrollCorner = Instance.new("UICorner")
advScrollCorner.CornerRadius = UDim.new(0, 6)
advScrollCorner.Parent = advancedScroll
local advScrollLayout = Instance.new("UIListLayout")
advScrollLayout.FillDirection = Enum.FillDirection.Horizontal
advScrollLayout.VerticalAlignment = Enum.VerticalAlignment.Center
advScrollLayout.Padding = UDim.new(0, 4)
advScrollLayout.Parent = advancedScroll
local advScrollPad = Instance.new("UIPadding")
advScrollPad.PaddingLeft = UDim.new(0, 4)
advScrollPad.PaddingRight = UDim.new(0, 4)
advScrollPad.Parent = advancedScroll

local advancedBuildBtns: { TextButton } = {}
local advancedPieceByBtn: { [TextButton]: string } = {}
for _, info in ipairs(ADVANCED_BUILD) do
	local btn = Instance.new("TextButton")
	btn.Name = "Adv_" .. info.Id
	btn.Size = UDim2.fromOffset(if IS_TOUCH then 88 else 78, if IS_TOUCH then 40 else 32)
	btn.BackgroundColor3 = info.Color
	btn.Font = Enum.Font.GothamBold
	btn.TextSize = if IS_TOUCH then 11 else 10
	btn.TextColor3 = Color3.fromRGB(20, 24, 32)
	btn.Text = info.Short
	btn.AutoButtonColor = true
	btn.Parent = advancedScroll
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 6)
	c.Parent = btn
	table.insert(advancedBuildBtns, btn)
	advancedPieceByBtn[btn] = info.Id
end

-- aliases used by older gym refresh paths
local btnUpper = btnTrainUpper
local btnLower = btnTrainLower
local btnCardio = btnTrainCardio

local function setTrophyShopOpen(open: boolean)
	local forgeShop = screenGui:FindFirstChild("ForgeShopModal")
	if not (forgeShop and forgeShop:IsA("GuiObject")) then
		return
	end
	forgeShop.Visible = open
	local scrim = screenGui:FindFirstChild("ForgeShopScrim")
	if scrim and scrim:IsA("GuiObject") then
		scrim.Visible = open
		if scrim:IsA("GuiButton") then
			(scrim :: GuiButton).Modal = open
		end
	end
	forgeShop.Modal = open
	UserInputService.MouseIconEnabled = true
	if open then
		pcall(function()
			UserInputService.MouseBehavior = Enum.MouseBehavior.Default
		end)
	end
end

local function openForgeStock()
	local shopGui = playerGui:FindFirstChild("ShopAndForgeModalGui")
	local modal = shopGui and shopGui:FindFirstChild("ModalFrame")
	if modal and modal:IsA("GuiObject") then
		-- Prefer the dedicated store UI's open path (sets Modal / frees mouse)
		modal.Visible = true
		local scrim = shopGui:FindFirstChild("StoreScrim")
		if scrim and scrim:IsA("GuiButton") then
			scrim.Visible = true
			scrim.Modal = true
		end
		modal.Modal = true
		UserInputService.MouseIconEnabled = true
		pcall(function()
			UserInputService.MouseBehavior = Enum.MouseBehavior.Default
		end)
		return
	end
	setTrophyShopOpen(true)
end

btnForgeStock.MouseButton1Click:Connect(openForgeStock)

local function tryPlace(pieceType: string)
	previewPieceType = pieceType
	buildPreviewMode = true
	btnPreview.Text = "Preview On"
	btnPreview.BackgroundColor3 = Color3.fromRGB(60, 140, 95)
	local ok, msg = placeFunc:InvokeServer(pieceType, selectedTurn)
	showToast(tostring(msg), if ok then Color3.fromRGB(130, 240, 165) else Color3.fromRGB(255, 120, 120))
	updateGhostPreview()
end

destroyGhost = function()
	if ghostBillboard then
		ghostBillboard:Destroy()
		ghostBillboard = nil
		ghostReqLabel = nil
	end
	if ghostPart then
		ghostPart:Destroy()
		ghostPart = nil
	end
end

local function getOwnStartPad(): BasePart?
	local root = workspace:FindFirstChild("PlayerObbies")
	local folder = root and root:FindFirstChild("Obby_" .. tostring(player.UserId))
	local pad = folder and folder:FindFirstChild("StartPad")
	if pad and pad:IsA("BasePart") then
		return pad
	end
	return nil
end

local function isNearOwnLane(): boolean
	local pad = getOwnStartPad()
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not pad or not hrp then
		return false
	end
	return (hrp.Position - pad.Position).Magnitude <= 90
end

local function canPreviewPlace(pieceType: string): (boolean, string)
	local def = GameConfig.ObbyPieces[pieceType]
	if not def then
		return false, "Unknown piece"
	end
	local count = tonumber(player:GetAttribute("ObbyCount")) or 0
	local maxPieces = tonumber(player:GetAttribute("MaxObbyPieces")) or 20
	local hardCap = math.min(maxPieces, 40)
	if count >= hardCap then
		return false, ("Lane full (%d)"):format(hardCap)
	end
	local reqAbility = def.RequiredAbility
	if type(reqAbility) == "string" and player:GetAttribute("Ability_" .. reqAbility) ~= true then
		return false, ("Need %s"):format(reqAbility)
	end
	local reqCap = tonumber(def.RequiredObbyCapTier) or 1
	local haveCap = tonumber(player:GetAttribute("Upgrade_ObbyCapTier")) or 1
	if haveCap < reqCap then
		return false, ("Need Cap T%d"):format(reqCap)
	end
	if def.Unbuyable == true and player:GetAttribute("Mastery_" .. pieceType) ~= true then
		return false, "Need mastery"
	end
	if def.RequiresBlueprint == true or def.MerchantExclusive == true then
		local bp = tonumber(player:GetAttribute("Blueprint_" .. pieceType)) or 0
		if bp <= 0 then
			return false, "Need blueprint"
		end
	end
	local costTable = def.Cost
	if type(costTable) == "table" then
		for oreName, qty in pairs(costTable) do
			local need = tonumber(qty) or 0
			local have = tonumber(player:GetAttribute("Ore_" .. tostring(oreName))) or 0
			if have < need then
				return false, ("Need %d %s"):format(need, tostring(oreName))
			end
		end
	end
	return true, ""
end

updateGhostPreview = function()
	if dockCollapsed or activeRunStart ~= nil or (not buildPreviewMode and previewPieceType == nil) then
		destroyGhost()
		return
	end
	local pieceType = previewPieceType
	if not pieceType or not isNearOwnLane() then
		destroyGhost()
		return
	end
	local spec = GHOST_SPECS[pieceType]
	local pad = getOwnStartPad()
	if not spec or not pad then
		destroyGhost()
		return
	end
	local tipX = tonumber(player:GetAttribute("LaneTipX"))
	local tipY = tonumber(player:GetAttribute("LaneTipY"))
	local tipZ = tonumber(player:GetAttribute("LaneTipZ"))
	local facingAttr = tostring(player:GetAttribute("LaneFacing") or "")
	local tip = if tipX and tipY and tipZ
		then Vector3.new(tipX, tipY, tipZ)
		else pad.Position
	local facing = if facingAttr == "N" or facingAttr == "E" or facingAttr == "S" or facingAttr == "W"
		then facingAttr
		else LanePath.DefaultFacing()
	local turn = LanePath.NormalizeTurn(selectedTurn)
	local nextTip, nextFacing = LanePath.Step(tip, facing :: any, turn)
	local inPlot = LanePath.IsTipInPlot(pad.Position, nextTip)
	local ok, missing = canPreviewPlace(pieceType)
	if not inPlot then
		ok = false
		missing = "Outside plot"
	end
	local color = if ok then GHOST_OK else GHOST_BAD

	if not ghostPart then
		local part = Instance.new("Part")
		part.Name = "ObbyGhostPreview"
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false
		part.Material = Enum.Material.SmoothPlastic
		part.Transparency = 0.55
		part.Parent = workspace
		ghostPart = part

		local bb = Instance.new("BillboardGui")
		bb.Name = "GhostReq"
		bb.Size = UDim2.fromOffset(180, 40)
		bb.StudsOffset = Vector3.new(0, spec.Size.Y * 0.5 + 2, 0)
		bb.AlwaysOnTop = true
		bb.MaxDistance = 55
		bb.Parent = part
		ghostBillboard = bb

		local lbl = Instance.new("TextLabel")
		lbl.Size = UDim2.fromScale(1, 1)
		lbl.BackgroundColor3 = Color3.fromRGB(16, 20, 28)
		lbl.BackgroundTransparency = 0.25
		lbl.Font = Enum.Font.GothamBold
		lbl.TextSize = 12
		lbl.TextColor3 = Color3.fromRGB(255, 230, 230)
		lbl.Parent = bb
		local lc = Instance.new("UICorner")
		lc.CornerRadius = UDim.new(0, 6)
		lc.Parent = lbl
		ghostReqLabel = lbl
	end

	local part = ghostPart :: BasePart
	part.Size = spec.Size
	part.CFrame = LanePath.PieceWorldCFrame(nextTip, nextFacing :: any, pieceType)
	part.Color = color
	part.Transparency = 0.55

	if ghostBillboard then
		ghostBillboard.StudsOffset = Vector3.new(0, spec.Size.Y * 0.5 + 2, 0)
	end
	if ghostReqLabel then
		local def = GameConfig.ObbyPieces[pieceType]
		local label = if def and type(def.Label) == "string" then def.Label else pieceType
		if ok then
			ghostReqLabel.Text = ("%s · %s · Ready"):format(label, turn)
			ghostReqLabel.TextColor3 = Color3.fromRGB(180, 255, 210)
			ghostReqLabel.Visible = buildPreviewMode
		else
			ghostReqLabel.Text = ("%s · %s · %s"):format(label, turn, missing)
			ghostReqLabel.TextColor3 = Color3.fromRGB(255, 200, 200)
			ghostReqLabel.Visible = true
		end
	end
end

local function setPreviewPiece(pieceType: string)
	previewPieceType = pieceType
	buildPreviewMode = true
	btnPreview.Text = "Preview On"
	btnPreview.BackgroundColor3 = Color3.fromRGB(60, 140, 95)
	updateGhostPreview()
end

local function getPlayerZone(): string
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not hrp then
		return "Plaza"
	end
	local p = hrp.Position
	if math.abs(p.X - QUARRY_CENTER.X) <= ZONE_HALF and math.abs(p.Z - QUARRY_CENTER.Z) <= ZONE_HALF then
		return "Quarry"
	end
	if math.abs(p.X - GYM_CENTER.X) <= ZONE_HALF and math.abs(p.Z - GYM_CENTER.Z) <= ZONE_HALF then
		return "Gym"
	end
	return "Plaza"
end

local function nearestVeinRequirement(): string
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not hrp then
		return "Vein: —"
	end
	local bestDist = 28
	local bestText = "Vein: none nearby"
	for _, inst in ipairs(CollectionService:GetTagged("MineNode")) do
		if inst:IsA("BasePart") then
			local d = (inst.Position - hrp.Position).Magnitude
			if d < bestDist then
				bestDist = d
				local oreType = tostring(inst:GetAttribute("OreType") or "")
				local oreDef = if oreType ~= "" then GameConfig.Ores[oreType] else nil
				local minUpper = if type(oreDef) == "table" then (tonumber(oreDef.MinUpperStat) or 0) else 0
				local upper = tonumber(player:GetAttribute("Stat_Upper")) or 5
				local tag = if upper >= minUpper then "OK" else "LOCKED"
				bestText = ("Vein %s · Up≥%d [%s]"):format(if oreType ~= "" then oreType else "?", minUpper, tag)
			end
		end
	end
	return bestText
end

local function setDockCollapsed(collapsed: boolean)
	dockCollapsed = collapsed
	dock.Visible = not collapsed
	showDockPill.Visible = collapsed
	collapseBtn.Text = if collapsed then "Show Controls" else "Hide Dock"
	if collapsed then
		destroyGhost()
	else
		updateGhostPreview()
	end
end

collapseBtn.MouseButton1Click:Connect(function()
	setDockCollapsed(true)
end)
showDockPill.MouseButton1Click:Connect(function()
	setDockCollapsed(false)
end)

local function paintTab(active: string)
	plazaTab = active
	btnTabBuild.BackgroundColor3 = if active == "Build" then Color3.fromRGB(55, 72, 98) else Color3.fromRGB(42, 52, 70)
	btnTabAbilities.BackgroundColor3 = if active == "Abilities" then Color3.fromRGB(55, 72, 98) else Color3.fromRGB(42, 52, 70)
	btnTabLane.BackgroundColor3 = if active == "Lane" then Color3.fromRGB(55, 72, 98) else Color3.fromRGB(42, 52, 70)
end

local function setVisibleMany(list: { GuiObject }, visible: boolean)
	for _, g in ipairs(list) do
		g.Visible = visible
	end
end

local quarryWidgets: { GuiObject } = { quarryPickLbl, quarryVeinLbl, btnForgeStock }
local gymWidgets: { GuiObject } = { btnTrainUpper, btnTrainLower, btnTrainCardio, btnCraftSquat, btnCraftTread }
local buildWidgets: { GuiObject } = { b1, b2, b3, b4, b5, b6, advancedScroll, bClear, btnPreview, btnTurn }
local abilityWidgets: { GuiObject } = { btnPush, btnJump, btnDash }
local laneWidgets: { GuiObject } = { btnLike, btnBrowseLanes, btnTemplates, b7 }

-- Phase 13: bind hologram LIKE buttons + server bounty shouts
local boundHoloLikes: { [TextButton]: boolean } = {}
local function bindHoloLike(btn: TextButton)
	if boundHoloLikes[btn] then
		return
	end
	boundHoloLikes[btn] = true
	btn.Activated:Connect(function()
		local ownerId = tonumber(btn:GetAttribute("OwnerUserId"))
		if not ownerId or ownerId == player.UserId then
			showToast("Finish another player's lane first, then like!", Color3.fromRGB(255, 185, 95))
			return
		end
		local ok, msg = likeFunc:InvokeServer(ownerId)
		showToast(tostring(msg), if ok then Color3.fromRGB(125, 240, 165) else Color3.fromRGB(255, 120, 120))
	end)
end
local function scanHoloLikes(root: Instance)
	for _, d in ipairs(root:GetDescendants()) do
		if d:IsA("TextButton") and d.Name == "HoloLikeBtn" then
			bindHoloLike(d)
		end
	end
end
task.defer(function()
	scanHoloLikes(workspace)
end)
workspace.DescendantAdded:Connect(function(inst)
	if inst:IsA("TextButton") and inst.Name == "HoloLikeBtn" then
		bindHoloLike(inst)
	elseif inst:IsA("BillboardGui") and inst.Name == "LaneStatsHolo" then
		task.defer(scanHoloLikes, inst)
	end
end)

local shoutBanner = Instance.new("Frame")
shoutBanner.Name = "ServerShoutBanner"
shoutBanner.Size = UDim2.fromOffset(560, 44)
shoutBanner.Position = UDim2.new(0.5, -280, 0, 168)
styleCard(shoutBanner, Color3.fromRGB(255, 120, 80), 10)
shoutBanner.Visible = false
shoutBanner.Parent = screenGui
local shoutLabel = Instance.new("TextLabel")
shoutLabel.Size = UDim2.new(1, -16, 1, 0)
shoutLabel.Position = UDim2.fromOffset(8, 0)
shoutLabel.BackgroundTransparency = 1
shoutLabel.Font = Enum.Font.GothamBlack
shoutLabel.TextSize = 14
shoutLabel.TextColor3 = Color3.fromRGB(255, 245, 220)
shoutLabel.Text = ""
shoutLabel.Parent = shoutBanner
local shoutToken = 0
serverAnnounce.OnClientEvent:Connect(function(kind: any, message: any)
	if kind ~= "BountyShout" then
		return
	end
	shoutToken += 1
	local myTok = shoutToken
	shoutLabel.Text = tostring(message or "BOUNTY BEAT!")
	shoutBanner.Visible = true
	showToast(tostring(message or "Bounty beat!"), Color3.fromRGB(255, 220, 75))
	task.delay(5.5, function()
		if myTok == shoutToken then
			shoutBanner.Visible = false
		end
	end)
end)

-- Was makeTopStat("WeeklyPill", ...) — wrong arity; aborted the script and left top pills stuck on "Label".
local weeklyPill = makeTopStat(topRowSecondary, "WeeklyPill", 180, Color3.fromRGB(210, 180, 255), "WEEKLY OPS")
weeklyPill.Visible = false
local function refreshWeeklyPill()
	local ftueStep = math.max(0, math.floor(tonumber(player:GetAttribute("FtueStep")) or 0))
	-- Hide live-ops chrome until the first-session teach path is done
	if ftueStep < 5 then
		weeklyPill.Visible = false
		return
	end
	weeklyPill.Visible = true
	local label = tostring(ReplicatedStorage:GetAttribute("WeeklyThemeLabel") or "")
	local piece = tostring(ReplicatedStorage:GetAttribute("WeeklyFeaturedPiece") or "")
	if label ~= "" then
		weeklyPill.Text = if piece ~= "" then ("%s · %s"):format(label, piece) else label
	else
		weeklyPill.Text = "WEEKLY OPS"
	end
end
refreshWeeklyPill()
ReplicatedStorage:GetAttributeChangedSignal("WeeklyThemeLabel"):Connect(refreshWeeklyPill)
ReplicatedStorage:GetAttributeChangedSignal("WeeklyFeaturedPiece"):Connect(refreshWeeklyPill)

local ZONE_BANNER: { [string]: string } = {
	Quarry = "EMBER QUARRY — Mine ores. Swing near glowing veins.",
	Gym = "IRON FORGE GYM — Craft gear, then train reps here.",
	Plaza = "OBBY LANE — Build pieces, run lanes, clear for trophies.",
}
local lastZoneBannerAt = 0

local function applyDockContext(zone: string, announce: boolean?)
	local prevZone = currentZone
	currentZone = zone
	setVisibleMany(quarryWidgets, false)
	setVisibleMany(gymWidgets, false)
	setVisibleMany(buildWidgets, false)
	setVisibleMany(abilityWidgets, false)
	setVisibleMany(laneWidgets, false)
	tabStrip.Visible = zone == "Plaza"

	if zone == "Quarry" then
		zoneLabel.Text = "EMBER QUARRY"
		zoneLabel.TextColor3 = Color3.fromRGB(255, 170, 95)
		setVisibleMany(quarryWidgets, true)
	elseif zone == "Gym" then
		zoneLabel.Text = "IRON FORGE GYM"
		zoneLabel.TextColor3 = Color3.fromRGB(255, 145, 110)
		setVisibleMany(gymWidgets, true)
	else
		zoneLabel.Text = "OBBY LANE / PLAZA"
		zoneLabel.TextColor3 = Color3.fromRGB(150, 215, 255)
		if plazaTab == "Abilities" then
			setVisibleMany(abilityWidgets, true)
		elseif plazaTab == "Lane" then
			setVisibleMany(laneWidgets, true)
		else
			setVisibleMany(buildWidgets, true)
			-- First session: keep advanced catalog tucked away until FTUE finishes
			local ftueStep = math.max(0, math.floor(tonumber(player:GetAttribute("FtueStep")) or 0))
			if ftueStep < 5 then
				advancedScroll.Visible = false
			end
		end
	end

	if announce == true and zone ~= prevZone then
		local now = os.clock()
		if (now - lastZoneBannerAt) >= 1.25 then
			lastZoneBannerAt = now
			local msg = ZONE_BANNER[zone]
			if msg then
				showToast(msg, Color3.fromRGB(170, 220, 255))
			end
		end
		pcall(function()
			clientMetric:FireServer("DockZone", zone)
		end)
	end
end

btnTabBuild.MouseButton1Click:Connect(function()
	paintTab("Build")
	applyDockContext(currentZone)
end)
btnTabAbilities.MouseButton1Click:Connect(function()
	paintTab("Abilities")
	applyDockContext(currentZone)
end)
btnTabLane.MouseButton1Click:Connect(function()
	paintTab("Lane")
	applyDockContext(currentZone)
end)
paintTab("Build")
applyDockContext("Plaza")
player:GetAttributeChangedSignal("FtueStep"):Connect(function()
	refreshWeeklyPill()
	applyDockContext(currentZone)
end)

local function doTrainUpper()
	if player:GetAttribute("Equip_AnvilDumbbells") == true then
		trainEvent:FireServer("AnvilDumbbells")
	else
		local ok, msg = craftFunc:InvokeServer("AnvilDumbbells")
		showToast(tostring(msg), if ok then Color3.fromRGB(125, 240, 165) else Color3.fromRGB(255, 120, 120))
	end
end
local function doTrainLower()
	if player:GetAttribute("Equip_PistonSquatRack") == true then
		trainEvent:FireServer("PistonSquatRack")
	else
		showToast("Craft the Squat Rack first!", Color3.fromRGB(255, 185, 95))
	end
end
local function doTrainCardio()
	if player:GetAttribute("Equip_TurbineTreadmill") == true then
		trainEvent:FireServer("TurbineTreadmill")
	else
		showToast("Craft the Treadmill first!", Color3.fromRGB(255, 185, 95))
	end
end
local function doCraftSquat()
	local ok, msg = craftFunc:InvokeServer("PistonSquatRack")
	showToast(tostring(msg), if ok then Color3.fromRGB(125, 240, 165) else Color3.fromRGB(255, 120, 120))
end
local function doCraftTread()
	local ok, msg = craftFunc:InvokeServer("TurbineTreadmill")
	showToast(tostring(msg), if ok then Color3.fromRGB(125, 240, 165) else Color3.fromRGB(255, 120, 120))
end

btnTrainUpper.MouseButton1Click:Connect(doTrainUpper)
btnTrainLower.MouseButton1Click:Connect(doTrainLower)
btnTrainCardio.MouseButton1Click:Connect(doTrainCardio)
btnCraftSquat.MouseButton1Click:Connect(doCraftSquat)
btnCraftTread.MouseButton1Click:Connect(doCraftTread)

btnPreview.MouseButton1Click:Connect(function()
	buildPreviewMode = not buildPreviewMode
	if not buildPreviewMode then
		btnPreview.Text = "Preview Off"
		btnPreview.BackgroundColor3 = Color3.fromRGB(70, 88, 120)
		if not previewPieceType then
			destroyGhost()
		else
			-- keep last piece selected but only show when hovering; still update if selected
			updateGhostPreview()
		end
	else
		btnPreview.Text = "Preview On"
		btnPreview.BackgroundColor3 = Color3.fromRGB(60, 140, 95)
		if not previewPieceType then
			previewPieceType = "StoneBlock"
		end
		updateGhostPreview()
	end
end)

local function bindBuildHover(btn: TextButton, pieceType: string)
	btn.MouseEnter:Connect(function()
		setPreviewPiece(pieceType)
	end)
	btn.MouseButton1Click:Connect(function()
		setPreviewPiece(pieceType)
		tryPlace(pieceType)
	end)
end

bindBuildHover(b1, "StoneBlock")
bindBuildHover(b2, "HeavyPushGate")
bindBuildHover(b3, "HighLedge")
bindBuildHover(b4, "DashGap")
bindBuildHover(b5, "BouncePad")
bindBuildHover(b6, "SpeedStrip")
bindBuildHover(b7, "GoldenTrophyRing")
for _, advBtn in ipairs(advancedBuildBtns) do
	local pieceId = advancedPieceByBtn[advBtn]
	if pieceId then
		bindBuildHover(advBtn, pieceId)
	end
end

bClear.MouseButton1Click:Connect(function()
	local ok, msg = clearFunc:InvokeServer()
	showToast(tostring(msg), if ok then Color3.fromRGB(255, 210, 120) else Color3.fromRGB(255, 120, 120))
	previewPieceType = nil
	buildPreviewMode = false
	btnPreview.Text = "Preview Off"
	btnPreview.BackgroundColor3 = Color3.fromRGB(70, 88, 120)
	destroyGhost()
end)

btnLike.MouseButton1Click:Connect(function()
	if not lastVisitedOwnerId then
		showToast("Run another player's obby first to upvote it!", Color3.fromRGB(255, 185, 95))
		return
	end
	local ok, msg = likeFunc:InvokeServer(lastVisitedOwnerId)
	showToast(tostring(msg), if ok then Color3.fromRGB(125, 240, 165) else Color3.fromRGB(255, 120, 120))
end)

local function refreshSmartDockLabels()
	local pTier = tonumber(player:GetAttribute("Upgrade_PickaxeTier")) or 1
	local upper = tonumber(player:GetAttribute("Stat_Upper")) or 5
	quarryPickLbl.Text = ("Pickaxe T%d | Up %d"):format(pTier, upper)
	quarryVeinLbl.Text = nearestVeinRequirement()

	local hasSq = player:GetAttribute("Equip_PistonSquatRack") == true
	local hasTm = player:GetAttribute("Equip_TurbineTreadmill") == true
	local hasDb = player:GetAttribute("Equip_AnvilDumbbells") == true

	btnTrainUpper.Text = if hasDb then keyLabel("2", "Upper") else keyLabel("2", ("Craft U (%s)"):format(formatEquipCost("AnvilDumbbells")))
	btnTrainLower.Text = keyLabel("4", "Lower")
	btnTrainCardio.Text = keyLabel("6", "Cardio")
	btnCraftSquat.Text = if hasSq
		then keyLabel("3", "Squat ✓")
		else keyLabel("3", ("Squat (%s)"):format(formatEquipCost("PistonSquatRack")))
	btnCraftTread.Text = if hasTm
		then keyLabel("5", "Tread ✓")
		else keyLabel("5", ("Tread (%s)"):format(formatEquipCost("TurbineTreadmill")))

	b1.Text = keyLabel("Z", ("Stone (%s)"):format(formatPieceCost("StoneBlock")))
	b2.Text = keyLabel("X", ("Gate (%s)"):format(formatPieceCost("HeavyPushGate")))
	b3.Text = keyLabel("C", ("Ledge (%s)"):format(formatPieceCost("HighLedge")))
	b4.Text = keyLabel("V", ("DashGap (%s)"):format(formatPieceCost("DashGap")))
	b5.Text = keyLabel("N", ("Bounce (%s)"):format(formatPieceCost("BouncePad")))
	b6.Text = keyLabel("M", ("Speed (%s)"):format(formatPieceCost("SpeedStrip")))
	b7.Text = ("2x Ring (%s)"):format(formatPieceCost("GoldenTrophyRing"))
	for _, advBtn in ipairs(advancedBuildBtns) do
		local pieceId = advancedPieceByBtn[advBtn]
		if pieceId then
			local short = pieceId
			for _, info in ipairs(ADVANCED_BUILD) do
				if info.Id == pieceId then
					short = info.Short
					break
				end
			end
			advBtn.Text = ("%s (%s)"):format(short, formatPieceCost(pieceId))
		end
	end

	updateGhostPreview()
end

-- Zone polling + ghost refresh
local zonePollAccum = 0
RunService.Heartbeat:Connect(function(dt)
	zonePollAccum += dt
	if zonePollAccum < 0.2 then
		if buildPreviewMode or previewPieceType then
			updateGhostPreview()
		end
		return
	end
	zonePollAccum = 0
	if dockCollapsed then
		return
	end
	local zone = getPlayerZone()
	if zone ~= currentZone then
		applyDockContext(zone, true)
	elseif zone == "Quarry" then
		quarryVeinLbl.Text = nearestVeinRequirement()
	end
	if zone ~= "Plaza" or plazaTab ~= "Build" then
		-- leaving build context cleans ghost unless preview mode + still near lane
		if zone ~= "Plaza" then
			destroyGhost()
		else
			updateGhostPreview()
		end
	else
		updateGhostPreview()
	end
end)

-- 6. Toggleable Trophy Shop, 5-Min Merchant, Trails, Rebirth & Gift Modal ([B])
local shopScrim = Instance.new("TextButton")
shopScrim.Name = "ForgeShopScrim"
shopScrim.Size = UDim2.fromScale(1, 1)
shopScrim.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
shopScrim.BackgroundTransparency = 0.45
shopScrim.BorderSizePixel = 0
shopScrim.Text = ""
shopScrim.AutoButtonColor = false
shopScrim.Visible = false
shopScrim.ZIndex = 8
shopScrim.Modal = false
shopScrim.Parent = screenGui

local shopModal = Instance.new("Frame")
shopModal.Name = "ForgeShopModal"
shopModal.Size = UDim2.fromOffset(680, 390)
shopModal.Position = UDim2.new(0.5, -340, 0.5, -195)
styleCard(shopModal, Color3.fromRGB(255, 200, 65), 12)
shopModal.Visible = false
shopModal.Active = true
shopModal.ZIndex = 10
shopModal.Parent = screenGui

local shopHeader = Instance.new("TextLabel")
shopHeader.Size = UDim2.new(1, -24, 0, 32)
shopHeader.Position = UDim2.fromOffset(12, 8)
shopHeader.BackgroundTransparency = 1
shopHeader.Font = Enum.Font.GothamBlack
shopHeader.TextSize = 15
shopHeader.TextColor3 = Color3.fromRGB(255, 215, 70)
shopHeader.TextXAlignment = Enum.TextXAlignment.Left
shopHeader.Text = "FORGE UPGRADES, 5-MIN MERCHANT, TRAILS & REBIRTH"
shopHeader.Parent = shopModal

local closeShopBtn = makeActionBtn(shopModal, UDim2.fromOffset(if IS_TOUCH then 88 else 70, if IS_TOUCH then 44 else 26), UDim2.new(1, if IS_TOUCH then -100 else -82, 0, 10), keyLabel("B", "CLOSE"), Color3.fromRGB(130, 48, 48))
closeShopBtn.MouseButton1Click:Connect(function()
	setTrophyShopOpen(false)
end)
shopScrim.MouseButton1Click:Connect(function()
	setTrophyShopOpen(false)
end)
shopToggleBtn.MouseButton1Click:Connect(function()
	setTrophyShopOpen(not shopModal.Visible)
end)

-- Left Column: Permanent Trophy Upgrades + Rebirth
local upgPickaxeBtn = makeActionBtn(shopModal, UDim2.fromOffset(310, 34), UDim2.fromOffset(14, 48), "Upgrade Pickaxe", Color3.fromRGB(45, 58, 82))
local upgGymBtn = makeActionBtn(shopModal, UDim2.fromOffset(310, 34), UDim2.fromOffset(14, 88), "Upgrade Gym Amplifier", Color3.fromRGB(45, 58, 82))
local upgCapBtn = makeActionBtn(shopModal, UDim2.fromOffset(310, 34), UDim2.fromOffset(14, 128), "Upgrade Architect Max Pieces", Color3.fromRGB(45, 58, 82))
local rebirthBtn = makeActionBtn(shopModal, UDim2.fromOffset(310, 38), UDim2.fromOffset(14, 170), "REBIRTH (Req: 150 Total Stats)", Color3.fromRGB(145, 65, 195))

upgPickaxeBtn.MouseButton1Click:Connect(function()
	local ok, msg = buyUpgradeFunc:InvokeServer("PickaxeTier")
	showToast(tostring(msg), if ok then Color3.fromRGB(125, 240, 165) else Color3.fromRGB(255, 120, 120))
end)
upgGymBtn.MouseButton1Click:Connect(function()
	local ok, msg = buyUpgradeFunc:InvokeServer("GymTier")
	showToast(tostring(msg), if ok then Color3.fromRGB(125, 240, 165) else Color3.fromRGB(255, 120, 120))
end)
upgCapBtn.MouseButton1Click:Connect(function()
	local ok, msg = buyUpgradeFunc:InvokeServer("ObbyCapTier")
	showToast(tostring(msg), if ok then Color3.fromRGB(125, 240, 165) else Color3.fromRGB(255, 120, 120))
end)
rebirthBtn.MouseButton1Click:Connect(function()
	local ok, msg = rebirthFunc:InvokeServer()
	showToast(tostring(msg), if ok then Color3.fromRGB(220, 145, 255) else Color3.fromRGB(255, 120, 120))
end)

-- Trails Row
local trailEmberBtn = makeActionBtn(shopModal, UDim2.fromOffset(100, 32), UDim2.fromOffset(14, 220), "Ember (5 T)", Color3.fromRGB(120, 58, 35))
local trailBlueBtn = makeActionBtn(shopModal, UDim2.fromOffset(100, 32), UDim2.fromOffset(119, 220), "Cyber (12 T)", Color3.fromRGB(35, 85, 125))
local trailGoldBtn = makeActionBtn(shopModal, UDim2.fromOffset(100, 32), UDim2.fromOffset(224, 220), "Gold (30 T)", Color3.fromRGB(125, 102, 32))

trailEmberBtn.MouseButton1Click:Connect(function()
	local ok, msg = equipTrailFunc:InvokeServer("Ember")
	showToast(tostring(msg), if ok then Color3.fromRGB(255, 165, 85) else Color3.fromRGB(255, 120, 120))
end)
trailBlueBtn.MouseButton1Click:Connect(function()
	local ok, msg = equipTrailFunc:InvokeServer("CyberBlue")
	showToast(tostring(msg), if ok then Color3.fromRGB(95, 215, 255) else Color3.fromRGB(255, 120, 120))
end)
trailGoldBtn.MouseButton1Click:Connect(function()
	local ok, msg = equipTrailFunc:InvokeServer("ChampionGold")
	showToast(tostring(msg), if ok then Color3.fromRGB(255, 220, 75) else Color3.fromRGB(255, 120, 120))
end)

-- Gift Blueprint picker (cycle target + owned blueprint, then send)
local giftTargetIdx = 1
local giftPieceIdx = 1
local giftTargetBtn = makeActionBtn(shopModal, UDim2.fromOffset(150, 30), UDim2.fromOffset(14, 264), "Target: —", Color3.fromRGB(42, 68, 58))
local giftPieceBtn = makeActionBtn(shopModal, UDim2.fromOffset(150, 30), UDim2.fromOffset(174, 264), "Piece: —", Color3.fromRGB(42, 68, 58))
local giftSendBtn = makeActionBtn(shopModal, UDim2.fromOffset(310, 30), UDim2.fromOffset(14, 298), "Send Gift Blueprint", Color3.fromRGB(48, 110, 85))

local function listGiftTargets(): { Player }
	local list: { Player } = {}
	for _, p in ipairs(Players:GetPlayers()) do
		if p ~= player then
			table.insert(list, p)
		end
	end
	return list
end

local function listGiftablePieces(): { string }
	local list: { string } = {}
	for pieceId, def in pairs(GameConfig.ObbyPieces) do
		if type(pieceId) == "string" and type(def) == "table" and def.Unbuyable ~= true then
			local qty = math.max(0, math.floor(tonumber(player:GetAttribute("Blueprint_" .. pieceId)) or 0))
			if qty > 0 then
				table.insert(list, pieceId)
			end
		end
	end
	table.sort(list)
	return list
end

local function refreshGiftPickerLabels()
	local targets = listGiftTargets()
	if #targets == 0 then
		giftTargetIdx = 1
		giftTargetBtn.Text = "Target: (none)"
	else
		if giftTargetIdx > #targets then
			giftTargetIdx = 1
		end
		local t = targets[giftTargetIdx]
		giftTargetBtn.Text = ("Target: %s"):format(t.DisplayName)
	end

	local pieces = listGiftablePieces()
	if #pieces == 0 then
		giftPieceIdx = 1
		giftPieceBtn.Text = "Piece: (none owned)"
	else
		if giftPieceIdx > #pieces then
			giftPieceIdx = 1
		end
		local pieceId = pieces[giftPieceIdx]
		local qty = math.max(0, math.floor(tonumber(player:GetAttribute("Blueprint_" .. pieceId)) or 0))
		giftPieceBtn.Text = ("Piece: %s x%d"):format(pieceId, qty)
	end
end

giftTargetBtn.MouseButton1Click:Connect(function()
	local targets = listGiftTargets()
	if #targets == 0 then
		showToast("No other players in server to gift!", Color3.fromRGB(255, 140, 140))
		refreshGiftPickerLabels()
		return
	end
	giftTargetIdx = (giftTargetIdx % #targets) + 1
	refreshGiftPickerLabels()
end)

giftPieceBtn.MouseButton1Click:Connect(function()
	local pieces = listGiftablePieces()
	if #pieces == 0 then
		showToast("Buy a merchant blueprint first to gift.", Color3.fromRGB(255, 140, 140))
		refreshGiftPickerLabels()
		return
	end
	giftPieceIdx = (giftPieceIdx % #pieces) + 1
	refreshGiftPickerLabels()
end)

giftSendBtn.MouseButton1Click:Connect(function()
	local targets = listGiftTargets()
	local pieces = listGiftablePieces()
	if #targets == 0 then
		showToast("No other players in server to gift!", Color3.fromRGB(255, 140, 140))
		return
	end
	if #pieces == 0 then
		showToast("No owned blueprints to gift.", Color3.fromRGB(255, 140, 140))
		return
	end
	if giftTargetIdx > #targets then
		giftTargetIdx = 1
	end
	if giftPieceIdx > #pieces then
		giftPieceIdx = 1
	end
	local targetPlr = targets[giftTargetIdx]
	local pieceId = pieces[giftPieceIdx]
	local ok, msg = giftPieceFunc:InvokeServer(targetPlr.UserId, pieceId)
	showToast(tostring(msg), if ok then Color3.fromRGB(125, 240, 165) else Color3.fromRGB(255, 120, 120))
	refreshGiftPickerLabels()
end)

refreshGiftPickerLabels()
Players.PlayerAdded:Connect(function()
	task.defer(refreshGiftPickerLabels)
end)
Players.PlayerRemoving:Connect(function()
	task.defer(refreshGiftPickerLabels)
end)
player.AttributeChanged:Connect(function(attrName: string)
	if string.sub(attrName, 1, 10) == "Blueprint_" then
		refreshGiftPickerLabels()
	end
end)

-- Right Column: 5-Minute Rotating Forge Merchant Stock
local merchantHeader = Instance.new("TextLabel")
merchantHeader.Size = UDim2.fromOffset(326, 26)
merchantHeader.Position = UDim2.fromOffset(340, 46)
merchantHeader.BackgroundTransparency = 1
merchantHeader.Font = Enum.Font.GothamBlack
merchantHeader.TextSize = 12
merchantHeader.TextColor3 = Color3.fromRGB(115, 225, 255)
merchantHeader.TextXAlignment = Enum.TextXAlignment.Left
merchantHeader.Parent = shopModal

local merchBtns: { TextButton } = {}
for idx = 1, 3 do
	local mBtn = makeActionBtn(shopModal, UDim2.fromOffset(326, 42), UDim2.fromOffset(340, 76 + (idx - 1) * 50), "Merchant Slot " .. idx, Color3.fromRGB(38, 52, 72))
	table.insert(merchBtns, mBtn)
end

local activeMerchIds: { string } = {}
for idx, mBtn in ipairs(merchBtns) do
	mBtn.MouseButton1Click:Connect(function()
		local id = activeMerchIds[idx]
		if not id then
			return
		end
		local ok, msg = buyMerchantFunc:InvokeServer(id)
		showToast(tostring(msg), if ok then Color3.fromRGB(115, 235, 255) else Color3.fromRGB(255, 120, 120))
	end)
end

local function refreshMerchantDisplay()
	local serverTime = workspace:GetServerTimeNow()
	local rotSec = GameConfig.Merchant.RotationSeconds
	local rotIdx = math.floor(serverTime / rotSec)
	local remaining = math.max(0, math.ceil((rotIdx + 1) * rotSec - serverTime))
	local mins = math.floor(remaining / 60)
	local secs = remaining % 60
	merchantHeader.Text = ("5-MIN MERCHANT STOCK (Restocks in %d:%02d)"):format(mins, secs)

	local soft = if type(GameConfig.SoftLaunch) == "table" then GameConfig.SoftLaunch else nil
	local showWeeklyStar = soft == nil or soft.ShowWeeklyMerchantStar ~= false
	local weeklyPiece = tostring(ReplicatedStorage:GetAttribute("WeeklyFeaturedPiece") or "")
	local pool = GameConfig.GetActiveMerchantCatalog(rotIdx, weeklyPiece)

	for idx = 1, 3 do
		local item = pool[idx]
		if type(item) ~= "table" then
			activeMerchIds[idx] = nil
			merchBtns[idx].Text = "—"
		else
			activeMerchIds[idx] = item.Id
			local isWeekly = showWeeklyStar and weeklyPiece ~= "" and tostring(item.Id) == weeklyPiece
			if isWeekly then
				merchBtns[idx].Text = ("★ WEEKLY · %s — %d Trophies (Stock: %d)"):format(item.Label, item.TrophyCost, item.BaseStock)
				merchBtns[idx].BackgroundColor3 = Color3.fromRGB(72, 58, 28)
				merchBtns[idx].TextColor3 = Color3.fromRGB(255, 220, 120)
			else
				merchBtns[idx].Text = ("%s — %d Trophies (Stock: %d)"):format(item.Label, item.TrophyCost, item.BaseStock)
				merchBtns[idx].BackgroundColor3 = Color3.fromRGB(38, 52, 72)
				merchBtns[idx].TextColor3 = Color3.fromRGB(235, 245, 255)
			end
		end
	end
end

-- HUD Refresh Loop
local function refreshUnifiedHud()
	local matParts = {}
	for _, matId in ipairs(ORE_ORDER) do
		local qty = tonumber(player:GetAttribute("Ore_" .. matId)) or 0
		table.insert(matParts, ("%s %d"):format(ORE_SHORT[matId] or matId, qty))
	end
	oresPill.Text = table.concat(matParts, " · ")

	local mutParts = {}
	local mutTotal = 0
	for _, mutId in ipairs(MUTATED_ORDER) do
		local qty = math.max(0, math.floor(tonumber(player:GetAttribute("Mutated_" .. mutId)) or 0))
		mutTotal += qty
		local def = if type(GameConfig.OreMutations) == "table" then GameConfig.OreMutations[mutId] else nil
		local short = MUTATED_SHORT[mutId] or mutId
		local label = if type(def) == "table" and type(def.Label) == "string" then def.Label else short
		table.insert(mutParts, ("%s %d"):format(if qty > 0 then label else short, qty))
	end
	mutatedPill.Text = ("MUT BAG: %s"):format(table.concat(mutParts, " · "))
	mutatedPill.Visible = mutTotal > 0
	mutatedPill.TextColor3 = Color3.fromRGB(230, 190, 255)
	mutatedPill.BackgroundColor3 = Color3.fromRGB(42, 28, 62)

	local upper = tonumber(player:GetAttribute("Stat_Upper")) or 5
	local lower = tonumber(player:GetAttribute("Stat_Lower")) or 5
	local cardio = tonumber(player:GetAttribute("Stat_Cardio")) or 5
	statsPill.Text = ("Up: %d | Low: %d | Cardio: %d"):format(upper, lower, cardio)

	local segments = tonumber(player:GetAttribute("ObbyCount")) or 0
	local maxPieces = tonumber(player:GetAttribute("MaxObbyPieces")) or 20
	coursePill.Text = ("OBBY: %d/%d"):format(segments, maxPieces)

	local trophies = tonumber(player:GetAttribute("Trophies")) or 0
	local rebirths = tonumber(player:GetAttribute("Rebirths")) or 0
	trophiesPill.Text = ("TROPHIES: %d (R%d)"):format(trophies, rebirths)
	trophyBadge.Visible = GameConfig.IsLiveAssetId(trophyBadge.Image) and trophies > 0
	verifiedBadge.Visible = GameConfig.IsLiveAssetId(verifiedBadge.Image) and player:GetAttribute("CourseVerified") == true

	local pushReady = player:GetAttribute("Ability_HeavyPush") == true
	local jumpReady = player:GetAttribute("Ability_HighJump") == true
	local dashReady = player:GetAttribute("Ability_AirDash") == true
	btnPush.Text = keyLabel("E", if pushReady then "Push ✓" else "Push")
	btnJump.Text = keyLabel("F", if jumpReady then "Jump ✓" else "Jump")
	btnDash.Text = keyLabel("Q", if dashReady then "Dash ✓" else "Dash")
	btnPush.BackgroundColor3 = if pushReady then Color3.fromRGB(48, 92, 72) else Color3.fromRGB(44, 52, 68)
	btnJump.BackgroundColor3 = if jumpReady then Color3.fromRGB(48, 92, 72) else Color3.fromRGB(44, 52, 68)
	btnDash.BackgroundColor3 = if dashReady then Color3.fromRGB(48, 92, 72) else Color3.fromRGB(44, 52, 68)

	refreshSmartDockLabels()

	local pTier = tonumber(player:GetAttribute("Upgrade_PickaxeTier")) or 1
	local gTier = tonumber(player:GetAttribute("Upgrade_GymTier")) or 1
	local cTier = tonumber(player:GetAttribute("Upgrade_ObbyCapTier")) or 1

	local pNext = GameConfig.Upgrades.PickaxeTier.Costs[pTier + 1]
	local gNext = GameConfig.Upgrades.GymTier.Costs[gTier + 1]
	local cNext = GameConfig.Upgrades.ObbyCapTier.Costs[cTier + 1]

	upgPickaxeBtn.Text = if pNext then ("Pickaxe Tier %d -> %d (%d T)"):format(pTier, pTier + 1, pNext) else "Pickaxe Tier MAX"
	upgGymBtn.Text = if gNext then ("Gym Mult Tier %d -> %d (%d T)"):format(gTier, gTier + 1, gNext) else "Gym Mult Tier MAX"
	upgCapBtn.Text = if cNext then ("Max Obby Tier %d -> %d (%d T)"):format(cTier, cTier + 1, cNext) else "Max Obby Tier MAX"

	local totalStats = upper + lower + cardio
	rebirthBtn.Text = ("REBIRTH R%d -> R%d (%d / %d Total Stats)"):format(
		rebirths,
		rebirths + 1,
		totalStats,
		GameConfig.Rebirth.RequiredTotalStats
	)

	local pendingT = tonumber(player:GetAttribute("PendingOfflineTrophies")) or 0
	local pendingI = tonumber(player:GetAttribute("PendingOfflineIron")) or 0
	local pendingR = tonumber(player:GetAttribute("PendingOfflineRuns")) or 0
	local pendingM = tonumber(player:GetAttribute("PendingOfflineMutations")) or 0
	if pendingT > 0 then
		if pendingM > 0 then
			offlineBanner.Size = UDim2.fromOffset(520, 92)
			offlineBanner.Position = UDim2.new(0.5, -260, 0, HUD_BELOW_TOP + 90)
			local stroke = offlineBanner:FindFirstChildOfClass("UIStroke")
			if stroke then
				stroke.Color = Color3.fromRGB(195, 120, 255)
				stroke.Thickness = 2.5
			end
			offlineTitle.Text = "OVERNIGHT: YOUR LANE MUTATED"
			offlineTitle.TextColor3 = Color3.fromRGB(230, 180, 255)
			offlineText.Text = ("%d pieces glowed up while you were gone.\nVisitors left +%d Trophies & +%d Iron (%d runs). Claim, then walk the glow!"):format(
				pendingM,
				pendingT,
				pendingI,
				pendingR
			)
			claimOfflineBtn.Text = "CLAIM & SEE"
		else
			offlineBanner.Size = UDim2.fromOffset(500, 76)
			offlineBanner.Position = UDim2.new(0.5, -250, 0, HUD_BELOW_TOP + 90)
			local stroke = offlineBanner:FindFirstChildOfClass("UIStroke")
			if stroke then
				stroke.Color = Color3.fromRGB(255, 215, 70)
				stroke.Thickness = 2
			end
			offlineTitle.Text = "OVERNIGHT REWARDS"
			offlineTitle.TextColor3 = Color3.fromRGB(255, 230, 120)
			offlineText.Text = ("While you were away, visitors left +%d Trophies & +%d Iron (%d runs)."):format(
				pendingT,
				pendingI,
				pendingR
			)
			claimOfflineBtn.Text = "CLAIM"
		end
		offlineBanner.Visible = true
	else
		offlineBanner.Visible = false
	end
	refreshRustBanner()
end

for _, attr in ipairs({
	"Ore_Iron", "Ore_Titanium", "Ore_Obsidian",
	"Ore_Hardwood", "Ore_ScrapGears", "Ore_MagmaCore", "Ore_FrostCrystal", "Ore_AetherShard",
	"Mutated_Molten", "Mutated_Prismatic", "Mutated_VoidTouched",
	"Stat_Upper", "Stat_Lower", "Stat_Cardio",
	"Trophies", "ObbyCount", "MaxObbyPieces", "Rebirths",
	"CourseVerified",
	"Equip_AnvilDumbbells", "Equip_PistonSquatRack", "Equip_TurbineTreadmill",
	"Ability_HeavyPush", "Ability_HighJump", "Ability_AirDash",
	"Upgrade_PickaxeTier", "Upgrade_GymTier", "Upgrade_ObbyCapTier",
	"PendingOfflineTrophies", "PendingOfflineIron", "PendingOfflineRuns", "PendingOfflineMutations",
}) do
	player:GetAttributeChangedSignal(attr):Connect(refreshUnifiedHud)
end
refreshUnifiedHud()
refreshRustBanner()

for _, tipAttr in ipairs({ "LaneTipX", "LaneTipY", "LaneTipZ", "LaneFacing", "ObbyCount" }) do
	player:GetAttributeChangedSignal(tipAttr):Connect(function()
		if updateGhostPreview then
			updateGhostPreview()
		end
	end)
end
refreshMerchantDisplay()

RunService.RenderStepped:Connect(function()
	refreshMerchantDisplay()
	local activeEvent = tostring(workspace:GetAttribute("ActiveArenaEvent") or "None")
	if activeRunStart then
		local dt = os.clock() - activeRunStart
		subStatusPill.Text = ("RUN TIMER: %.2fs"):format(dt)
		subStatusPill.Visible = true
	elseif activeEvent ~= "None" then
		subStatusPill.Text = ("EVENT ACTIVE: %s — %s"):format(activeEvent, tostring(workspace:GetAttribute("ActiveArenaEventDesc") or ""))
		subStatusPill.Visible = true
	else
		subStatusPill.Visible = false
	end
end)

-- Abilities & Keyboard Shortcuts
local function isLocalPushGate(pieceType: any): boolean
	return pieceType == "HeavyPushGate" or pieceType == "BoulderPushGate"
end

local function setLocalGateState(ownerUserId: number, targetSegmentIndex: number?, isOpen: boolean)
	local obbyRoot = workspace:FindFirstChild("PlayerObbies")
	local folder = obbyRoot and obbyRoot:FindFirstChild("Obby_" .. tostring(ownerUserId))
	if not folder then
		return
	end
	for _, child in ipairs(folder:GetChildren()) do
		if child:IsA("BasePart") and isLocalPushGate(child:GetAttribute("PieceType")) then
			local segIdx = child:GetAttribute("SegmentIndex")
			if targetSegmentIndex == nil or segIdx == targetSegmentIndex then
				child.CanCollide = not isOpen
				child.Transparency = if isOpen then 0.75 else 0
			end
		end
	end
end

local function canUseAbility(abilityName: string, cooldown: number): boolean
	if player:GetAttribute("Ability_" .. abilityName) ~= true then
		return false
	end
	local now = os.clock()
	if (now - (lastAbilityUse[abilityName] or 0)) < cooldown then
		return false
	end
	lastAbilityUse[abilityName] = now
	return true
end

local function triggerHighJump()
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not hum or not root or hum.FloorMaterial == Enum.Material.Air then
		return
	end
	if canUseAbility("HighJump", 1.5) then
		hum:ChangeState(Enum.HumanoidStateType.Jumping)
		local v = root.AssemblyLinearVelocity
		root.AssemblyLinearVelocity = Vector3.new(v.X, 78, v.Z)
		abilityEvent:FireServer("HighJump")
	end
end

local function triggerAirDash()
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not hum or not root or airDashUsedInJump or hum.FloorMaterial ~= Enum.Material.Air then
		return
	end
	if canUseAbility("AirDash", 1.5) then
		airDashUsedInJump = true
		local look = root.CFrame.LookVector
		local dir = Vector3.new(look.X, 0, look.Z)
		dir = if dir.Magnitude > 0.01 then dir.Unit else Vector3.new(0, 0, -1)
		local hasChrono = player:GetAttribute("Relic_ChronoBoots") == true
		local dashSpeed = if hasChrono then 112 else 85
		local dashLift = if hasChrono then 26 else 18
		root.AssemblyLinearVelocity = dir * dashSpeed + Vector3.new(0, dashLift, 0)
		if hasChrono then
			local trail = root:FindFirstChild("ChronoDashTrail") :: Trail?
			if trail then
				trail.Enabled = true
				task.delay(0.45, function()
					if trail.Parent then
						trail.Enabled = false
					end
				end)
			end
		end
		abilityEvent:FireServer("AirDash")
	end
end

local function triggerHeavyPush()
	if player:GetAttribute("Ability_HeavyPush") == true and (os.clock() - (lastAbilityUse["HeavyPush"] or 0)) >= 1.5 then
		abilityEvent:FireServer("HeavyPush")
	end
end

btnPush.MouseButton1Click:Connect(triggerHeavyPush)
btnJump.MouseButton1Click:Connect(triggerHighJump)
btnDash.MouseButton1Click:Connect(triggerAirDash)

local function ensureChronoTrail(character: Model)
	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return
	end
	local existing = root:FindFirstChild("ChronoDashTrail")
	if existing then
		existing:Destroy()
	end
	if player:GetAttribute("Relic_ChronoBoots") ~= true then
		return
	end
	local a0 = root:FindFirstChild("ChronoAtt0") :: Attachment?
	local a1 = root:FindFirstChild("ChronoAtt1") :: Attachment?
	if not a0 then
		a0 = Instance.new("Attachment")
		a0.Name = "ChronoAtt0"
		a0.Position = Vector3.new(-0.6, -1, 0)
		a0.Parent = root
	end
	if not a1 then
		a1 = Instance.new("Attachment")
		a1.Name = "ChronoAtt1"
		a1.Position = Vector3.new(0.6, -1, 0)
		a1.Parent = root
	end
	local trail = Instance.new("Trail")
	trail.Name = "ChronoDashTrail"
	trail.Attachment0 = a0
	trail.Attachment1 = a1
	trail.Color = ColorSequence.new(Color3.fromRGB(90, 220, 255), Color3.fromRGB(180, 120, 255))
	trail.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.15),
		NumberSequenceKeypoint.new(1, 1),
	})
	trail.Lifetime = 0.35
	trail.MinLength = 0.1
	trail.FaceCamera = true
	trail.Enabled = false
	trail.Parent = root
end

local function bindCharacter(character: Model)
	airDashUsedInJump = false
	task.defer(ensureChronoTrail, character)
	local hum = character:WaitForChild("Humanoid") :: Humanoid
	hum.StateChanged:Connect(function(_, newState)
		if newState == Enum.HumanoidStateType.Landed or newState == Enum.HumanoidStateType.Running then
			airDashUsedInJump = false
		end
	end)
end
if player.Character then
	bindCharacter(player.Character)
end
player.CharacterAdded:Connect(bindCharacter)
player:GetAttributeChangedSignal("Relic_ChronoBoots"):Connect(function()
	if player.Character then
		ensureChronoTrail(player.Character)
	end
end)

UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
	if gameProcessed then
		return
	end
	if input.KeyCode == Enum.KeyCode.B then
		setTrophyShopOpen(not shopModal.Visible)
	elseif input.KeyCode == Enum.KeyCode.R then
		cycleTurn()
	elseif input.KeyCode == Enum.KeyCode.Z then
		tryPlace("StoneBlock")
	elseif input.KeyCode == Enum.KeyCode.X then
		tryPlace("HeavyPushGate")
	elseif input.KeyCode == Enum.KeyCode.C then
		tryPlace("HighLedge")
	elseif input.KeyCode == Enum.KeyCode.V then
		tryPlace("DashGap")
	elseif input.KeyCode == Enum.KeyCode.N then
		tryPlace("BouncePad")
	elseif input.KeyCode == Enum.KeyCode.M then
		tryPlace("SpeedStrip")
	elseif input.KeyCode == Enum.KeyCode.Backspace then
		local ok, msg = clearFunc:InvokeServer()
		showToast(tostring(msg), if ok then Color3.fromRGB(255, 210, 120) else Color3.fromRGB(255, 120, 120))
		previewPieceType = nil
		buildPreviewMode = false
		btnPreview.Text = "Preview Off"
		btnPreview.BackgroundColor3 = Color3.fromRGB(70, 88, 120)
		destroyGhost()
	elseif input.KeyCode == Enum.KeyCode.E then
		triggerHeavyPush()
	elseif input.KeyCode == Enum.KeyCode.F then
		triggerHighJump()
	elseif input.KeyCode == Enum.KeyCode.Q then
		triggerAirDash()
	elseif input.KeyCode == Enum.KeyCode.G and lastVisitedOwnerId then
		local ok, msg = likeFunc:InvokeServer(lastVisitedOwnerId)
		showToast(tostring(msg), if ok then Color3.fromRGB(125, 240, 165) else Color3.fromRGB(255, 120, 120))
	end
	-- Gym hotkeys 1–6 owned solely by GymClient (avoid double craft/train fires)
end)

feedbackEvent.OnClientEvent:Connect(function(kind: string, arg1: any, arg2: any, arg3: any, arg4: any, arg5: any, arg6: any)
	if kind == "RunStarted" then
		activeRunStart = os.clock()
		runCard.Visible = false
		destroyGhost()
		local ownerId = tonumber(arg3)
		lastRunOwnerId = ownerId or player.UserId
		lastRunOwnerName = tostring(arg2 or player.DisplayName)
		if ownerId and ownerId ~= player.UserId then
			lastVisitedOwnerId = ownerId
			lastVisitedOwnerName = tostring(arg2 or "Player")
			btnLike.Text = keyLabel("G", ("Upvote %s"):format(lastVisitedOwnerName))
			local ownerPlr = Players:GetPlayerByUserId(ownerId)
			lastRunPb = if ownerPlr then tonumber(ownerPlr:GetAttribute("VerifiedBestTime")) else nil
		else
			lastRunPb = tonumber(player:GetAttribute("VerifiedBestTime")) or tonumber(player:GetAttribute("BestTime"))
		end
		showToast(("Run Started on %s's Obby (%d pieces)!"):format(tostring(arg2 or "Your"), tonumber(arg1) or 0), Color3.fromRGB(110, 235, 145))
	elseif kind == "CheckpointCleared" then
		showToast(("Checkpoint %d / %d Cleared!"):format(tonumber(arg1) or 0, tonumber(arg2) or 0), Color3.fromRGB(135, 215, 255))
	elseif kind == "CourseCompleted" then
		activeRunStart = nil
		updateGhostPreview()
		local reward = tonumber(arg1) or 1
		local totalTrophies = tonumber(arg2) or 0
		local visitedOwner = arg3
		local runTime = tonumber(arg4) or 0
		local isRecord = arg5 == true
		local firstClearBonus = math.max(0, math.floor(tonumber(arg6) or 0))
		local ownerLabel = if type(visitedOwner) == "string" then visitedOwner else lastRunOwnerName
		showEndOfRunCard(runTime, reward, totalTrophies, isRecord, ownerLabel, firstClearBonus)
		if firstClearBonus > 0 then
			showToast(
				("FIRST CLEAR! +%d clear · +%d starter — next: Ember Quarry"):format(reward, firstClearBonus),
				Color3.fromRGB(255, 230, 110)
			)
		else
			showToast(("COMPLETE in %.2fs! +%d Trophies"):format(runTime, reward), Color3.fromRGB(255, 220, 75))
		end
	elseif kind == "FirstLaneGrew" or kind == "LaneGrewClaimed" then
		local muts = math.max(0, math.floor(tonumber(arg1) or 0))
		local pad = findStartPadForUser(player.UserId)
		if pad then
			teleportToStartPad(pad)
		end
		if kind == "FirstLaneGrew" then
			showToast(
				("Overnight growth! %d pieces mutated — rewards claimed, walk the glow."):format(math.max(1, muts)),
				Color3.fromRGB(210, 150, 255)
			)
		elseif muts > 0 then
			showToast(("Overnight mutations live — %d glowing pieces on your lane."):format(muts), Color3.fromRGB(195, 140, 255))
		end
	elseif kind == "RustCleared" then
		refreshRustBanner()
		local how = tostring(arg1 or "Warmup")
		showToast(
			if how == "LaneClear" then "Rust shaken off — lane clear warmed you up!" else "Rust shaken off — you're sharp again!",
			Color3.fromRGB(140, 230, 160)
		)
	elseif kind == "CreatorRoyalty" then
		showToast(("+%d Creator Trophy! %s beat your obby!"):format(tonumber(arg1) or 1, tostring(arg2 or "A player")), Color3.fromRGB(255, 200, 95))
	elseif kind == "NpcRoyalty" then
		showToast(("+%d Visitor Trophy! %s cleared your obby!"):format(tonumber(arg1) or 1, tostring(arg2 or "A visitor")), Color3.fromRGB(255, 200, 95))
	elseif kind == "BountyBeat" then
		showToast(
			("BOUNTY! Beat Verified PB (%.2fs → %.2fs) — +%d Trophies"):format(
				tonumber(arg3) or 0,
				tonumber(arg4) or 0,
				tonumber(arg1) or 5
			),
			Color3.fromRGB(255, 220, 75)
		)
	elseif kind == "BountyPaid" then
		showToast(
			("%s beat your Verified PB! +%d Bounty Trophies"):format(tostring(arg2 or "A challenger"), tonumber(arg1) or 3),
			Color3.fromRGB(130, 235, 165)
		)
	elseif kind == "ArenaEventStarted" then
		showToast(("EVENT: %s — %s"):format(tostring(arg1 or "SURGE"), tostring(arg2 or "")), Color3.fromRGB(195, 130, 255))
	elseif kind == "GiftReceived" then
		showToast(("GIFT from %s: +1 %s Blueprint!"):format(tostring(arg1 or "A player"), tostring(arg2 or "Blueprint")), Color3.fromRGB(115, 240, 175))
	elseif kind == "GateOpened" then
		local ownerUserId = tonumber(arg1)
		local segIdx = tonumber(arg2)
		if ownerUserId and segIdx then
			lastAbilityUse["HeavyPush"] = os.clock()
			setLocalGateState(ownerUserId, segIdx, true)
		end
	elseif kind == "GateRestored" then
		-- Mid-run rebuild reopen — do not burn HeavyPush cooldown
		local ownerUserId = tonumber(arg1)
		local segIdx = tonumber(arg2)
		if ownerUserId and segIdx then
			setLocalGateState(ownerUserId, segIdx, true)
		end
	elseif kind == "ResetGates" then
		local ownerUserId = tonumber(arg1)
		if ownerUserId then
			setLocalGateState(ownerUserId, nil, false)
		end
		activeRunStart = nil
		updateGhostPreview()
	elseif kind == "BouncePad" then
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		local hum = character and character:FindFirstChildOfClass("Humanoid")
		if root and hum then
			hum:ChangeState(Enum.HumanoidStateType.Jumping)
			local v = root.AssemblyLinearVelocity
			root.AssemblyLinearVelocity = Vector3.new(v.X, 85, v.Z)
		end
	elseif kind == "WindUpdraft" then
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		local hum = character and character:FindFirstChildOfClass("Humanoid")
		if root and hum then
			hum:ChangeState(Enum.HumanoidStateType.Jumping)
			local v = root.AssemblyLinearVelocity
			root.AssemblyLinearVelocity = Vector3.new(v.X, 78, v.Z)
		end
	elseif kind == "ConveyorBoost" then
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root then
			local dx = tonumber(arg1) or 0
			local dy = tonumber(arg2) or 0
			local dz = tonumber(arg3) or 0
			local dir = Vector3.new(dx, dy, dz)
			if dir.Magnitude > 0.05 then
				dir = dir.Unit
				local v = root.AssemblyLinearVelocity
				root.AssemblyLinearVelocity = v + dir * 22
			end
		end
	elseif kind == "GravityInvert" then
		local duration = math.clamp(tonumber(arg1) or 3.5, 0.5, 8)
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		local hum = character and character:FindFirstChildOfClass("Humanoid")
		if root and hum then
			-- Do not stack obstacle invert with server chaos/arena lift forces
			local nowServer = workspace:GetServerTimeNow()
			local chaosLowG = (tonumber(ReplicatedStorage:GetAttribute("ChaosLowGravityEndsAt")) or 0) > nowServer
			local arenaZero = workspace:GetAttribute("ActiveArenaEvent") == "ZeroGravity"
			if chaosLowG or arenaZero then
				showToast("Gravity already warped — invert skipped", Color3.fromRGB(180, 200, 230))
				return
			end

			local oldForce = root:FindFirstChild("GravityInvertForce")
			if oldForce then
				oldForce:Destroy()
			end
			local attachment = root:FindFirstChild("GravityInvertAtt") :: Attachment?
			if not attachment then
				attachment = Instance.new("Attachment")
				attachment.Name = "GravityInvertAtt"
				attachment.Parent = root
			end
			local force = Instance.new("VectorForce")
			force.Name = "GravityInvertForce"
			force.Attachment0 = attachment
			force.RelativeTo = Enum.ActuatorRelativeTo.World
			-- Cancel default gravity and push upward lightly for the invert window
			local mass = root.AssemblyMass
			force.Force = Vector3.new(0, workspace.Gravity * mass * 1.65, 0)
			force.Parent = root
			task.delay(duration, function()
				if force.Parent then
					force:Destroy()
				end
			end)
		end
	elseif kind == "EasterEgg" then
		local reward = tonumber(arg1) or 0
		local label = tostring(arg2 or "Secret Relic")
		showToast(("SECRET: %s (+%d Trophies)"):format(label, reward), Color3.fromRGB(255, 170, 255))
	elseif kind == "Info" then
		showToast(tostring(arg2 or arg1 or ""), Color3.fromRGB(180, 200, 230))
	end
end)
