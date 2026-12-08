--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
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
local buyMerchantFunc = Remotes.GetFunction("BuyMerchantItem")
local giftPieceFunc = Remotes.GetFunction("GiftObbyPiece")

local craftFunc = Remotes.GetFunction("CraftEquip")
local trainEvent = Remotes.GetEvent("TrainRep")
local abilityEvent = Remotes.GetEvent("AbilityUsed")
local feedbackEvent = Remotes.GetEvent("ObbyFeedback")

local lastAbilityUse: { [string]: number } = {}
local airDashUsedInJump = false
local activeRunStart: number? = nil
local lastVisitedOwnerId: number? = nil
local lastVisitedOwnerName: string? = nil

local ORE_SHORT: { [string]: string } = { Iron = "Fe", Titanium = "Ti", Obsidian = "Obs" }
local ORE_ORDER = { "Iron", "Titanium", "Obsidian" }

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
screenGui.Parent = playerGui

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

-- 1. Top Resource & Stat Pill Bar
local topBar = Instance.new("Frame")
topBar.Name = "TopResourceBar"
topBar.Size = UDim2.fromOffset(880, 38)
topBar.Position = UDim2.new(0.5, -440, 0, 10)
styleCard(topBar, Color3.fromRGB(68, 82, 108), 10)
topBar.Parent = screenGui

local topLayout = Instance.new("UIListLayout")
topLayout.FillDirection = Enum.FillDirection.Horizontal
topLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
topLayout.VerticalAlignment = Enum.VerticalAlignment.Center
topLayout.Padding = UDim.new(0, 10)
topLayout.Parent = topBar

local function makeTopStat(name: string, width: number, color: Color3): TextLabel
	local lbl = Instance.new("TextLabel")
	lbl.Name = name
	lbl.Size = UDim2.fromOffset(width, 28)
	lbl.BackgroundTransparency = 1
	lbl.Font = Enum.Font.GothamBold
	lbl.TextSize = 12
	lbl.TextColor3 = color
	lbl.Parent = topBar
	return lbl
end

local oresPill = makeTopStat("OresPill", 205, Color3.fromRGB(175, 225, 255))
local statsPill = makeTopStat("StatsPill", 235, Color3.fromRGB(255, 165, 95))
local coursePill = makeTopStat("CoursePill", 125, Color3.fromRGB(130, 235, 165))
local trophiesPill = makeTopStat("TrophiesPill", 145, Color3.fromRGB(255, 215, 70))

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
	badge.Parent = topBar
	return badge
end
local trophyBadge = makeHudBadge("TrophyBadge", if type(hudAssets) == "table" then hudAssets.TrophyBadge else nil)
local verifiedBadge = makeHudBadge("VerifiedArchitectBadge", if type(hudAssets) == "table" then hudAssets.VerifiedArchitectBadge else nil)

local shopToggleBtn = makeActionBtn(topBar, UDim2.fromOffset(if IS_TOUCH then 128 else 115, if IS_TOUCH then 44 else 26), UDim2.new(), keyLabel("B", "SHOP & STOCK"), Color3.fromRGB(235, 165, 45), Color3.fromRGB(20, 24, 32))

-- 2. Live Speedrun Stopwatch & Arena Event Pill
local subStatusPill = Instance.new("TextLabel")
subStatusPill.Size = UDim2.fromOffset(280, 22)
subStatusPill.Position = UDim2.new(0.5, -140, 0, 52)
subStatusPill.BackgroundColor3 = Color3.fromRGB(20, 26, 38)
subStatusPill.BackgroundTransparency = 0.28
subStatusPill.Font = Enum.Font.GothamBold
subStatusPill.TextSize = 11
subStatusPill.TextColor3 = Color3.fromRGB(255, 220, 95)
subStatusPill.Visible = false
local subCorner = Instance.new("UICorner")
subCorner.CornerRadius = UDim.new(0, 6)
subCorner.Parent = subStatusPill
subStatusPill.Parent = screenGui

-- 3. Toast Banner
local toastFrame = Instance.new("Frame")
toastFrame.Size = UDim2.fromOffset(520, 34)
toastFrame.Position = UDim2.new(0.5, -260, 0, 80)
toastFrame.BackgroundColor3 = Color3.fromRGB(16, 20, 28)
toastFrame.BackgroundTransparency = 1
toastFrame.Visible = false
toastFrame.Parent = screenGui
local toastCorner = Instance.new("UICorner")
toastCorner.CornerRadius = UDim.new(0, 8)
toastCorner.Parent = toastFrame

local toastLabel = Instance.new("TextLabel")
toastLabel.Size = UDim2.fromScale(1, 1)
toastLabel.BackgroundTransparency = 1
toastLabel.Font = Enum.Font.GothamBold
toastLabel.TextSize = 13
toastLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
toastLabel.TextTransparency = 1
toastLabel.Parent = toastFrame

local toastToken = 0
local function showToast(message: string, accentColor: Color3?)
	toastToken += 1
	local currentToken = toastToken
	toastLabel.Text = message
	toastLabel.TextColor3 = accentColor or Color3.fromRGB(255, 255, 255)
	toastFrame.Visible = true
	toastFrame.BackgroundTransparency = 0.14
	toastLabel.TextTransparency = 0

	task.delay(2.8, function()
		if toastToken ~= currentToken then
			return
		end
		local fadeBg = TweenService:Create(toastFrame, TweenInfo.new(0.3), { BackgroundTransparency = 1 })
		local fadeTxt = TweenService:Create(toastLabel, TweenInfo.new(0.3), { TextTransparency = 1 })
		fadeBg:Play()
		fadeTxt:Play()
		fadeTxt.Completed:Connect(function()
			if toastToken == currentToken then
				toastFrame.Visible = false
			end
		end)
	end)
end

toastBus.Event:Connect(function(msg: any, col: any)
	showToast(tostring(msg), if typeof(col) == "Color3" then col else nil)
end)

-- 4. Welcome-Back Offline Progress Banner
local offlineBanner = Instance.new("Frame")
offlineBanner.Name = "OfflineRewardBanner"
offlineBanner.Size = UDim2.fromOffset(460, 64)
offlineBanner.Position = UDim2.new(0.5, -230, 0, 120)
styleCard(offlineBanner, Color3.fromRGB(255, 215, 70), 10)
offlineBanner.Visible = false
offlineBanner.Parent = screenGui

local offlineText = Instance.new("TextLabel")
offlineText.Size = UDim2.new(1, -135, 1, -8)
offlineText.Position = UDim2.fromOffset(12, 4)
offlineText.BackgroundTransparency = 1
offlineText.Font = Enum.Font.GothamBold
offlineText.TextSize = 12
offlineText.TextWrapped = true
offlineText.TextXAlignment = Enum.TextXAlignment.Left
offlineText.TextColor3 = Color3.fromRGB(245, 248, 255)
offlineText.Parent = offlineBanner

local claimOfflineBtn = makeActionBtn(offlineBanner, UDim2.fromOffset(110, 40), UDim2.new(1, -120, 0.5, -20), "CLAIM REWARD", Color3.fromRGB(70, 200, 115), Color3.fromRGB(16, 24, 18))
claimOfflineBtn.MouseButton1Click:Connect(function()
	local ok, msg = claimOfflineFunc:InvokeServer()
	showToast(tostring(msg), if ok then Color3.fromRGB(255, 220, 80) else Color3.fromRGB(255, 120, 120))
	if ok then
		offlineBanner.Visible = false
	end
end)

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
local GHOST_SPECS: { [string]: { Size: Vector3, YOffset: number } } = {
	StoneBlock = { Size = Vector3.new(10, 1, 10), YOffset = 0.6 },
	HeavyPushGate = { Size = Vector3.new(10, 10, 3), YOffset = 6 },
	HighLedge = { Size = Vector3.new(10, 2, 10), YOffset = 10 },
	DashGap = { Size = Vector3.new(10, 2, 8), YOffset = 6 },
	BouncePad = { Size = Vector3.new(10, 1.2, 10), YOffset = 0.7 },
	SpeedStrip = { Size = Vector3.new(10, 0.8, 14), YOffset = 0.5 },
	GoldenTrophyRing = { Size = Vector3.new(10, 4, 2), YOffset = 3 },
}

local layoutCfg = if type(GameConfig.ObbyLayout) == "table" then GameConfig.ObbyLayout else nil
local PIECE_SPACING_Z = if layoutCfg then (tonumber(layoutCfg.PieceSpacingZ) or 16) else 16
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

dock.Size = if IS_TOUCH then UDim2.new(1, -24, 0, dockActiveH) else UDim2.fromOffset(720, dockActiveH)
dock.Position = if IS_TOUCH
	then UDim2.new(0.5, 0, 1, -dockBottomOffset(dockActiveH))
	else UDim2.new(0.5, -360, 1, -dockBottomOffset(dockActiveH))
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

local btnH = if IS_TOUCH then 44 else 36
local btnW = if IS_TOUCH then 108 else 100

local function makeDockBtn(text: string, bg: Color3, textColor: Color3?): TextButton
	local btn = makeActionBtn(content, UDim2.fromOffset(btnW, btnH), UDim2.new(), text, bg, textColor)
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
local btnPreview = makeDockBtn("Preview Off", Color3.fromRGB(70, 88, 120))

local b1 = makeDockBtn(keyLabel("Z", "Stone"), Color3.fromRGB(42, 48, 62))
local b2 = makeDockBtn(keyLabel("X", "Gate"), Color3.fromRGB(42, 48, 62))
local b3 = makeDockBtn(keyLabel("C", "Ledge"), Color3.fromRGB(42, 48, 62))
local b4 = makeDockBtn(keyLabel("V", "DashGap"), Color3.fromRGB(42, 48, 62))
local b5 = makeDockBtn(keyLabel("N", "Bounce"), Color3.fromRGB(58, 42, 74))
local b6 = makeDockBtn(keyLabel("M", "Speed"), Color3.fromRGB(68, 56, 36))
local b7 = makeDockBtn("2x Ring", Color3.fromRGB(78, 66, 32))
local bClear = makeDockBtn(keyLabel("Bksp", "Clear"), Color3.fromRGB(115, 45, 45))

-- aliases used by older gym refresh paths
local btnUpper = btnTrainUpper
local btnLower = btnTrainLower
local btnCardio = btnTrainCardio

local function openForgeStock()
	local shopGui = playerGui:FindFirstChild("ShopAndForgeModalGui")
	local modal = shopGui and shopGui:FindFirstChild("ModalFrame")
	if modal and modal:IsA("GuiObject") then
		modal.Visible = true
		return
	end
	-- fallback: unified trophy shop
	local forgeShop = screenGui:FindFirstChild("ForgeShopModal")
	if forgeShop and forgeShop:IsA("GuiObject") then
		forgeShop.Visible = true
	end
end

btnForgeStock.MouseButton1Click:Connect(openForgeStock)

local destroyGhost: () -> ()
local updateGhostPreview: () -> ()

local function tryPlace(pieceType: string)
	previewPieceType = pieceType
	buildPreviewMode = true
	btnPreview.Text = "Preview On"
	btnPreview.BackgroundColor3 = Color3.fromRGB(60, 140, 95)
	local ok, msg = placeFunc:InvokeServer(pieceType)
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
	if def.RequiresBlueprint == true then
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
	local nextIndex = (tonumber(player:GetAttribute("ObbyCount")) or 0) + 1
	local pos = pad.Position + Vector3.new(0, spec.YOffset, -(nextIndex * PIECE_SPACING_Z))
	local ok, missing = canPreviewPlace(pieceType)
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
		bb.Size = UDim2.fromOffset(160, 36)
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
	part.Position = pos
	part.Color = color
	part.Transparency = 0.55

	if ghostBillboard then
		ghostBillboard.StudsOffset = Vector3.new(0, spec.Size.Y * 0.5 + 2, 0)
	end
	if ghostReqLabel then
		local def = GameConfig.ObbyPieces[pieceType]
		local label = if def and type(def.Label) == "string" then def.Label else pieceType
		if ok then
			ghostReqLabel.Text = ("%s · Ready"):format(label)
			ghostReqLabel.TextColor3 = Color3.fromRGB(180, 255, 210)
			ghostReqLabel.Visible = buildPreviewMode
		else
			ghostReqLabel.Text = ("%s · %s"):format(label, missing)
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
local buildWidgets: { GuiObject } = { b1, b2, b3, b4, b5, b6, bClear, btnPreview }
local abilityWidgets: { GuiObject } = { btnPush, btnJump, btnDash }
local laneWidgets: { GuiObject } = { btnLike, b7 }

local function applyDockContext(zone: string)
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
		end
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
		applyDockContext(zone)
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
local shopModal = Instance.new("Frame")
shopModal.Name = "ForgeShopModal"
shopModal.Size = UDim2.fromOffset(680, 360)
shopModal.Position = UDim2.new(0.5, -340, 0.5, -180)
styleCard(shopModal, Color3.fromRGB(255, 200, 65), 12)
shopModal.Visible = false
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
	shopModal.Visible = false
end)
shopToggleBtn.MouseButton1Click:Connect(function()
	shopModal.Visible = not shopModal.Visible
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

-- Gift Blueprint Button (Gifts BouncePad to another player in server)
local giftBtn = makeActionBtn(shopModal, UDim2.fromOffset(310, 34), UDim2.fromOffset(14, 264), "Gift Blueprint to Server Player", Color3.fromRGB(48, 110, 85))
giftBtn.MouseButton1Click:Connect(function()
	local targetPlr: Player? = nil
	for _, p in ipairs(Players:GetPlayers()) do
		if p ~= player then
			targetPlr = p
			break
		end
	end
	if not targetPlr then
		showToast("No other players in server to gift!", Color3.fromRGB(255, 140, 140))
		return
	end
	local ok, msg = giftPieceFunc:InvokeServer(targetPlr.UserId, "BouncePad")
	showToast(tostring(msg), if ok then Color3.fromRGB(125, 240, 165) else Color3.fromRGB(255, 120, 120))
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

	local rng = Random.new(rotIdx * 7919 + 101)
	local pool = table.clone(GameConfig.Merchant.Items)
	for i = #pool, 2, -1 do
		local j = rng:NextInteger(1, i)
		pool[i], pool[j] = pool[j], pool[i]
	end

	for idx = 1, 3 do
		local item = pool[idx]
		activeMerchIds[idx] = item.Id
		merchBtns[idx].Text = ("%s — %d Trophies (Stock: %d)"):format(item.Label, item.TrophyCost, item.BaseStock)
	end
end

-- HUD Refresh Loop
local function refreshUnifiedHud()
	local iron = tonumber(player:GetAttribute("Ore_Iron")) or 0
	local ti = tonumber(player:GetAttribute("Ore_Titanium")) or 0
	local obs = tonumber(player:GetAttribute("Ore_Obsidian")) or 0
	oresPill.Text = ("Fe: %d | Ti: %d | Obs: %d"):format(iron, ti, obs)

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
	if pendingT > 0 then
		offlineText.Text = ("WELCOME BACK! While offline, %d visitors ran your obby: +%d Trophies & +%d Iron!"):format(pendingR, pendingT, pendingI)
		offlineBanner.Visible = true
	else
		offlineBanner.Visible = false
	end
end

for _, attr in ipairs({
	"Ore_Iron", "Ore_Titanium", "Ore_Obsidian",
	"Stat_Upper", "Stat_Lower", "Stat_Cardio",
	"Trophies", "ObbyCount", "MaxObbyPieces", "Rebirths",
	"CourseVerified",
	"Equip_AnvilDumbbells", "Equip_PistonSquatRack", "Equip_TurbineTreadmill",
	"Ability_HeavyPush", "Ability_HighJump", "Ability_AirDash",
	"Upgrade_PickaxeTier", "Upgrade_GymTier", "Upgrade_ObbyCapTier",
	"PendingOfflineTrophies", "PendingOfflineIron", "PendingOfflineRuns",
}) do
	player:GetAttributeChangedSignal(attr):Connect(refreshUnifiedHud)
end
refreshUnifiedHud()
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
local function setLocalGateState(ownerUserId: number, targetSegmentIndex: number?, isOpen: boolean)
	local obbyRoot = workspace:FindFirstChild("PlayerObbies")
	local folder = obbyRoot and obbyRoot:FindFirstChild("Obby_" .. tostring(ownerUserId))
	if not folder then
		return
	end
	for _, child in ipairs(folder:GetChildren()) do
		if child:IsA("BasePart") and child:GetAttribute("PieceType") == "HeavyPushGate" then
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
		root.AssemblyLinearVelocity = dir * 85 + Vector3.new(0, 18, 0)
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

local function bindCharacter(character: Model)
	airDashUsedInJump = false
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

UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
	if gameProcessed then
		return
	end
	if input.KeyCode == Enum.KeyCode.B then
		shopModal.Visible = not shopModal.Visible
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
	elseif input.KeyCode == Enum.KeyCode.Two then
		doTrainUpper()
	elseif input.KeyCode == Enum.KeyCode.Four then
		doTrainLower()
	elseif input.KeyCode == Enum.KeyCode.Six then
		doTrainCardio()
	elseif input.KeyCode == Enum.KeyCode.Three then
		doCraftSquat()
	elseif input.KeyCode == Enum.KeyCode.Five then
		doCraftTread()
	end
end)

feedbackEvent.OnClientEvent:Connect(function(kind: string, arg1: any, arg2: any, arg3: any, arg4: any, arg5: any)
	if kind == "RunStarted" then
		activeRunStart = os.clock()
		destroyGhost()
		local ownerId = tonumber(arg3)
		if ownerId and ownerId ~= player.UserId then
			lastVisitedOwnerId = ownerId
			lastVisitedOwnerName = tostring(arg2 or "Player")
			btnLike.Text = keyLabel("G", ("Upvote %s"):format(lastVisitedOwnerName))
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
		local recordTag = if isRecord then " [NEW RECORD +2!]" else ""
		local suffix = if type(visitedOwner) == "string" then (" (%s's Course)"):format(visitedOwner) else ""
		showToast(("COMPLETE in %.2fs%s! +%d Trophies (Total: %d)"):format(runTime, recordTag, reward, totalTrophies), Color3.fromRGB(255, 220, 75))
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
