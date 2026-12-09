--!strict
-- Extracted from ObbyClient to stay under Luau's 200-local register limit.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local CollectionService = game:GetService("CollectionService")
local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local PieceSpecs = require(ReplicatedStorage.Shared.PieceSpecs)
local LanePath = require(ReplicatedStorage.Shared.LanePath)

local function createObbySmartDockUi(ctx: any): any
	local player = ctx.player
	local playerGui = ctx.playerGui
	local IS_TOUCH = ctx.IS_TOUCH
	local TOUCH_ONLY = ctx.TOUCH_ONLY
	local TOUCH_MIN_PX = ctx.TOUCH_MIN_PX
	local MOBILE_CONTROL_CLEARANCE = ctx.MOBILE_CONTROL_CLEARANCE
	local keyLabel = ctx.keyLabel
	local formatCost = ctx.formatCost
	local formatPieceCost = ctx.formatPieceCost
	local formatEquipCost = ctx.formatEquipCost
	local placeFunc = ctx.placeFunc
	local clearFunc = ctx.clearFunc
	local likeFunc = ctx.likeFunc
	local craftFunc = ctx.craftFunc
	local trainEvent = ctx.trainEvent
	local selectedTurn = ctx.selectedTurn
	local ORE_SHORT = ctx.ORE_SHORT
	local ORE_ORDER = ctx.ORE_ORDER
	local screenGui = ctx.screenGui
	local HUD_BELOW_TOP = ctx.HUD_BELOW_TOP
	local styleCard = ctx.styleCard
	local makeActionBtn = ctx.makeActionBtn
	local showToast = ctx.showToast
	local shopToggleBtn = ctx.shopToggleBtn

	local destroyGhost: () -> ()
	local updateGhostPreview: () -> ()
	-- 5. Context-Aware Smart Dock + Ghost Snap-Grid (Phase 10B)
	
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
	local btnTrainCore = makeDockBtn("", Color3.fromRGB(42, 48, 62))
	local btnCraftSquat = makeDockBtn("", Color3.fromRGB(58, 42, 74))
	local btnCraftTread = makeDockBtn("", Color3.fromRGB(58, 42, 74))
	local btnCraftCore = makeDockBtn("", Color3.fromRGB(58, 42, 74))
	btnTrainUpper.Visible = false
	btnTrainLower.Visible = false
	btnTrainCardio.Visible = false
	btnTrainCore.Visible = false
	btnCraftSquat.Visible = false
	btnCraftTread.Visible = false
	btnCraftCore.Visible = false
	
	-- Plaza / build / abilities / lane
	local btnPush = makeDockBtn(keyLabel("E", "Push"), Color3.fromRGB(44, 52, 68))
	local btnJump = makeDockBtn(keyLabel("F", "Jump"), Color3.fromRGB(44, 52, 68))
	local btnDash = makeDockBtn(keyLabel("Q", "Dash"), Color3.fromRGB(44, 52, 68))
	local btnBrace = makeDockBtn(keyLabel("T", "Brace"), Color3.fromRGB(44, 52, 68))
	local btnPound = makeDockBtn(keyLabel("Ctrl", "Pound"), Color3.fromRGB(44, 52, 68))
	local btnCling = makeDockBtn(keyLabel("Space", "Cling"), Color3.fromRGB(44, 52, 68))
	btnBrace.Visible = false
	btnPound.Visible = false
	btnCling.Visible = false
	local btnLike = makeDockBtn(keyLabel("G", "Upvote"), Color3.fromRGB(68, 135, 95))
	local btnBrowseLanes = makeDockBtn("Browse Lanes", Color3.fromRGB(55, 95, 140))
	btnBrowseLanes.MouseButton1Click:Connect(function()
		refreshLaneBrowser()
		browseModal.Visible = true
		pcall(function()
			ctx.clientMetric:FireServer("LaneBrowseOpen")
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
			local ok, msg = ctx.applyTemplateFunc:InvokeServer(choice.Idx)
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
	
	-- Advanced catalog from GameConfig.BuildPalette (SSOT lane ladder)
	local ADVANCED_BUILD: { { Id: string, Short: string, Color: Color3 } } = {}
	do
		local palette = if type(GameConfig.BuildPalette) == "table" then GameConfig.BuildPalette.Advanced else nil
		if type(palette) == "table" then
			for _, entry in ipairs(palette) do
				if type(entry) == "table" and type(entry.Id) == "string" then
					table.insert(ADVANCED_BUILD, {
						Id = entry.Id,
						Short = if type(entry.Short) == "string" then entry.Short else entry.Id,
						Color = if typeof(entry.Color) == "Color3" then entry.Color else Color3.fromRGB(90, 100, 120),
					})
				end
			end
		end
	end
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
	
	local function canPreviewPlace(pieceType: string): (boolean, string)
		local reason = GameConfig.GetPlaceLockReason(pieceType, {
			ObbyCount = tonumber(player:GetAttribute("ObbyCount")) or 0,
			MaxObbyPieces = tonumber(player:GetAttribute("MaxObbyPieces")) or 20,
			ObbyCapTier = tonumber(player:GetAttribute("Upgrade_ObbyCapTier")) or 1,
			Rebirths = tonumber(player:GetAttribute("Rebirths")) or 0,
			HasAbility = function(abilityName: string): boolean
				return player:GetAttribute("Ability_" .. abilityName) == true
			end,
			HasMastery = function(pieceId: string): boolean
				return player:GetAttribute("Mastery_" .. pieceId) == true
			end,
			BlueprintCount = function(pieceId: string): number
				return math.max(0, math.floor(tonumber(player:GetAttribute("Blueprint_" .. pieceId)) or 0))
			end,
			MaterialCount = function(oreName: string): number
				return math.max(0, math.floor(tonumber(player:GetAttribute("Ore_" .. oreName)) or 0))
			end,
		})
		if reason then
			return false, reason
		end
		return true, ""
	end
	
	local function tryPlace(pieceType: string)
		previewPieceType = pieceType
		buildPreviewMode = true
		btnPreview.Text = "Preview On"
		btnPreview.BackgroundColor3 = Color3.fromRGB(60, 140, 95)
		local canPlace, lockReason = canPreviewPlace(pieceType)
		if not canPlace then
			showToast(lockReason, Color3.fromRGB(255, 185, 95))
			updateGhostPreview()
			return
		end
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
	
	updateGhostPreview = function()
		if dockCollapsed or ctx.activeRunStart ~= nil or (not buildPreviewMode and previewPieceType == nil) then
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
	local gymWidgets: { GuiObject } = {
		btnTrainUpper,
		btnTrainLower,
		btnTrainCardio,
		btnTrainCore,
		btnCraftSquat,
		btnCraftTread,
		btnCraftCore,
	}
	local buildWidgets: { GuiObject } = { b1, b2, b3, b4, b5, b6, advancedScroll, bClear, btnPreview, btnTurn }
	local abilityWidgets: { GuiObject } = { btnPush, btnJump, btnDash, btnBrace, btnPound, btnCling }
	local laneWidgets: { GuiObject } = { btnLike, btnBrowseLanes, btnTemplates, b7 }
	
	-- Client-owned Like billboards (Workspace BillboardGui buttons don't receive input)
	local holoLikeFolder = Instance.new("Folder")
	holoLikeFolder.Name = "LaneHoloLikeOverlays"
	holoLikeFolder.Parent = playerGui
	local clientHoloLikes: { [BasePart]: BillboardGui } = {}

	local function destroyClientHoloLike(anchor: BasePart)
		local existing = clientHoloLikes[anchor]
		if existing then
			existing:Destroy()
			clientHoloLikes[anchor] = nil
		end
	end

	local function bindClientHoloLike(holo: BillboardGui)
		local anchor = holo.Parent
		if not anchor or not anchor:IsA("BasePart") then
			return
		end
		local ownerId = math.max(0, math.floor(tonumber(holo:GetAttribute("OwnerUserId")) or 0))
		if ownerId <= 0 or ownerId == player.UserId then
			destroyClientHoloLike(anchor)
			return
		end
		local existing = clientHoloLikes[anchor]
		if existing and existing.Parent then
			existing:SetAttribute("OwnerUserId", ownerId)
			return
		end
		local bb = Instance.new("BillboardGui")
		bb.Name = "ClientLaneLike"
		bb.Adornee = anchor
		bb.Size = UDim2.fromOffset(96, 30)
		bb.StudsOffset = Vector3.new(0, 3.9, 0)
		bb.AlwaysOnTop = true
		bb.MaxDistance = 70
		bb.Active = true
		bb:SetAttribute("OwnerUserId", ownerId)
		bb.Parent = holoLikeFolder
		local btn = makeActionBtn(bb, UDim2.fromScale(1, 1), UDim2.fromOffset(0, 0), "♥ LIKE", Color3.fromRGB(55, 120, 85), Color3.fromRGB(230, 255, 240))
		btn.Name = "HoloLikeBtn"
		btn:SetAttribute("OwnerUserId", ownerId)
		btn.Activated:Connect(function()
			local targetId = math.max(0, math.floor(tonumber(bb:GetAttribute("OwnerUserId")) or 0))
			if targetId <= 0 or targetId == player.UserId then
				showToast("Finish another player's lane first, then like!", Color3.fromRGB(255, 185, 95))
				return
			end
			local ok, msg = likeFunc:InvokeServer(targetId)
			showToast(tostring(msg), if ok then Color3.fromRGB(125, 240, 165) else Color3.fromRGB(255, 120, 120))
		end)
		clientHoloLikes[anchor] = bb
		anchor.Destroying:Connect(function()
			destroyClientHoloLike(anchor)
		end)
	end

	local function scanHoloLikes(root: Instance)
		for _, d in ipairs(root:GetDescendants()) do
			if d:IsA("BillboardGui") and d.Name == "LaneStatsHolo" then
				bindClientHoloLike(d)
			end
		end
	end
	task.defer(function()
		scanHoloLikes(workspace)
	end)
	workspace.DescendantAdded:Connect(function(inst)
		if inst:IsA("BillboardGui") and inst.Name == "LaneStatsHolo" then
			task.defer(bindClientHoloLike, inst)
		end
	end)
	

	ctx.destroyGhost = destroyGhost
	ctx.updateGhostPreview = updateGhostPreview
	ctx.selectedTurn = selectedTurn

	local function getSelectedTurn(): string
		return selectedTurn
	end
	local function setSelectedTurn(nextTurn: string)
		selectedTurn = nextTurn
		ctx.selectedTurn = nextTurn
	end

	return {
		getSelectedTurn = getSelectedTurn,
		setSelectedTurn = setSelectedTurn,
		player = player,
		playerGui = playerGui,
		IS_TOUCH = IS_TOUCH,
		TOUCH_ONLY = TOUCH_ONLY,
		TOUCH_MIN_PX = TOUCH_MIN_PX,
		MOBILE_CONTROL_CLEARANCE = MOBILE_CONTROL_CLEARANCE,
		keyLabel = keyLabel,
		formatCost = formatCost,
		formatPieceCost = formatPieceCost,
		formatEquipCost = formatEquipCost,
		placeFunc = placeFunc,
		clearFunc = clearFunc,
		likeFunc = likeFunc,
		craftFunc = craftFunc,
		trainEvent = trainEvent,
		selectedTurn = selectedTurn,
		ORE_SHORT = ORE_SHORT,
		ORE_ORDER = ORE_ORDER,
		screenGui = screenGui,
		HUD_BELOW_TOP = HUD_BELOW_TOP,
		styleCard = styleCard,
		makeActionBtn = makeActionBtn,
		showToast = showToast,
		shopToggleBtn = shopToggleBtn,
		destroyGhost = destroyGhost,
		updateGhostPreview = updateGhostPreview,
		dockCollapsed = dockCollapsed,
		plazaTab = plazaTab,
		currentZone = currentZone,
		previewPieceType = previewPieceType,
		buildPreviewMode = buildPreviewMode,
		ghostPart = ghostPart,
		ghostBillboard = ghostBillboard,
		ghostReqLabel = ghostReqLabel,
		GHOST_OK = GHOST_OK,
		GHOST_BAD = GHOST_BAD,
		GHOST_SPECS = GHOST_SPECS,
		layoutCfg = layoutCfg,
		ZONE_HALF = ZONE_HALF,
		QUARRY_CENTER = QUARRY_CENTER,
		GYM_CENTER = GYM_CENTER,
		dock = dock,
		dockRowH = dockRowH,
		dockChromeH = dockChromeH,
		dockActiveH = dockActiveH,
		dockBottomPad = dockBottomPad,
		dockBottomOffset = dockBottomOffset,
		dockCard = dockCard,
		chrome = chrome,
		zoneLabel = zoneLabel,
		tabStrip = tabStrip,
		tabBtnH = tabBtnH,
		tabBtnW = tabBtnW,
		btnTabBuild = btnTabBuild,
		btnTabAbilities = btnTabAbilities,
		btnTabLane = btnTabLane,
		collapseBtn = collapseBtn,
		showDockPill = showDockPill,
		content = content,
		contentLayout = contentLayout,
		padInset = padInset,
		btnH = btnH,
		btnW = btnW,
		makeDockBtn = makeDockBtn,
		quarryPickLbl = quarryPickLbl,
		qpCorner = qpCorner,
		quarryVeinLbl = quarryVeinLbl,
		qvCorner = qvCorner,
		btnForgeStock = btnForgeStock,
		btnTrainUpper = btnTrainUpper,
		btnTrainLower = btnTrainLower,
		btnTrainCardio = btnTrainCardio,
		btnTrainCore = btnTrainCore,
		btnCraftSquat = btnCraftSquat,
		btnCraftTread = btnCraftTread,
		btnCraftCore = btnCraftCore,
		btnPush = btnPush,
		btnJump = btnJump,
		btnDash = btnDash,
		btnBrace = btnBrace,
		btnPound = btnPound,
		btnCling = btnCling,
		btnLike = btnLike,
		btnBrowseLanes = btnBrowseLanes,
		btnTemplates = btnTemplates,
		templateModal = templateModal,
		templateTitle = templateTitle,
		templateClose = templateClose,
		TEMPLATE_CHOICES = TEMPLATE_CHOICES,
		btnPreview = btnPreview,
		btnTurn = btnTurn,
		refreshTurnButton = refreshTurnButton,
		cycleTurn = cycleTurn,
		b1 = b1,
		b2 = b2,
		b3 = b3,
		b4 = b4,
		b5 = b5,
		b6 = b6,
		b7 = b7,
		bClear = bClear,
		ADVANCED_BUILD = ADVANCED_BUILD,
		advancedScroll = advancedScroll,
		advScrollCorner = advScrollCorner,
		advScrollLayout = advScrollLayout,
		advScrollPad = advScrollPad,
		advancedBuildBtns = advancedBuildBtns,
		advancedPieceByBtn = advancedPieceByBtn,
		btnUpper = btnUpper,
		btnLower = btnLower,
		btnCardio = btnCardio,
		setTrophyShopOpen = setTrophyShopOpen,
		openForgeStock = openForgeStock,
		canPreviewPlace = canPreviewPlace,
		tryPlace = tryPlace,
		getOwnStartPad = getOwnStartPad,
		isNearOwnLane = isNearOwnLane,
		setPreviewPiece = setPreviewPiece,
		getPlayerZone = getPlayerZone,
		nearestVeinRequirement = nearestVeinRequirement,
		setDockCollapsed = setDockCollapsed,
		paintTab = paintTab,
		setVisibleMany = setVisibleMany,
		quarryWidgets = quarryWidgets,
		gymWidgets = gymWidgets,
		buildWidgets = buildWidgets,
		abilityWidgets = abilityWidgets,
		laneWidgets = laneWidgets,
		clientHoloLikes = clientHoloLikes,
		bindClientHoloLike = bindClientHoloLike,
		scanHoloLikes = scanHoloLikes,
	}
end

return createObbySmartDockUi
