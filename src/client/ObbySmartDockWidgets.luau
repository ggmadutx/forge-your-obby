--!strict
-- Dock chrome + context buttons (split for Luau 200-local limit)
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local PieceSpecs = require(ReplicatedStorage.Shared.PieceSpecs)
local LanePath = require(ReplicatedStorage.Shared.LanePath)

local function createObbySmartDockWidgets(ctx: any): any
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
	local ORE_SHORT = ctx.ORE_SHORT
	local ORE_ORDER = ctx.ORE_ORDER
	local screenGui = ctx.screenGui
	local HUD_BELOW_TOP = ctx.HUD_BELOW_TOP
	local styleCard = ctx.styleCard
	local makeActionBtn = ctx.makeActionBtn
	local showToast = ctx.showToast
	local shopToggleBtn = ctx.shopToggleBtn

	-- Shared mutable state so behavior module can replace ghost hooks / turn without stale closures
	local state: any = {
		selectedTurn = if type(ctx.selectedTurn) == "string" then ctx.selectedTurn else "Forward",
		dockCollapsed = false,
		plazaTab = "Build",
		currentZone = "Plaza",
		previewPieceType = nil :: string?,
		buildPreviewMode = false,
		ghostPart = nil :: BasePart?,
		ghostBillboard = nil :: BillboardGui?,
		ghostReqLabel = nil :: TextLabel?,
		destroyGhost = function() end,
		updateGhostPreview = function() end,
	}
	-- 5. Context-Aware Smart Dock + Ghost Snap-Grid (Phase 10B)
	
	-- Sprint 02C: higher-contrast ghost colors for valid/invalid reads at distance
	local GHOST_OK = Color3.fromRGB(70, 255, 160)
	local GHOST_BAD = Color3.fromRGB(255, 70, 90)
	-- Shared PieceSpecs (Size / YOffset) — keep ghost preview in lockstep with server place
	local GHOST_SPECS = PieceSpecs
	
	local layoutCfg = if type(GameConfig.ObbyLayout) == "table" then GameConfig.ObbyLayout else nil
	local ZONE_HALF = if layoutCfg then (tonumber(layoutCfg.ZoneHalfExtent) or 30) else 30
	local QUARRY_CENTER = if layoutCfg and typeof(layoutCfg.QuarryCenter) == "Vector3" then layoutCfg.QuarryCenter else Vector3.new(-110, 0, -40)
	local GYM_CENTER = if layoutCfg and typeof(layoutCfg.GymCenter) == "Vector3" then layoutCfg.GymCenter else Vector3.new(110, 0, -40)
	
	local dock = Instance.new("Frame")
	dock.Name = "BottomActionDock"
	-- Phase 4: chrome tall enough for ≥44px tabs; row tall enough for ≥44px actions
	local dockRowH = if IS_TOUCH then math.max(52, TOUCH_MIN_PX + 8) else 42
	local dockChromeH = if IS_TOUCH then math.max(48, TOUCH_MIN_PX + 4) else 28
	local dockActiveH = dockChromeH + dockRowH + 6
	local dockBottomPad = if IS_TOUCH then MOBILE_CONTROL_CLEARANCE else 14
	local function dockBottomOffset(height: number): number
		return height + dockBottomPad
	end
	
	local function desktopDockWidth(): number
		local cam = workspace.CurrentCamera
		local vw = if cam then cam.ViewportSize.X else 1280
		return math.max(480, math.min(860, math.floor(vw - 48)))
	end
	dock.Size = if IS_TOUCH
		then UDim2.new(1, -24, 0, dockActiveH)
		else UDim2.fromOffset(desktopDockWidth(), dockActiveH)
	dock.Position = if IS_TOUCH
		then UDim2.new(0.5, 0, 1, -dockBottomOffset(dockActiveH))
		else UDim2.new(0.5, -math.floor(desktopDockWidth() / 2), 1, -dockBottomOffset(dockActiveH))
	dock.AnchorPoint = if IS_TOUCH then Vector2.new(0.5, 0) else Vector2.new(0, 0)
	dock.BackgroundTransparency = 1
	dock.Parent = screenGui
	local function refreshDockLayout()
		if IS_TOUCH then
			dock.Size = UDim2.new(1, -24, 0, dockActiveH)
			dock.Position = UDim2.new(0.5, 0, 1, -dockBottomOffset(dockActiveH))
			dock.AnchorPoint = Vector2.new(0.5, 0)
		else
			local w = desktopDockWidth()
			dock.Size = UDim2.fromOffset(w, dockActiveH)
			dock.Position = UDim2.new(0.5, -math.floor(w / 2), 1, -dockBottomOffset(dockActiveH))
			dock.AnchorPoint = Vector2.new(0, 0)
		end
	end
	local cam0 = workspace.CurrentCamera
	if cam0 then
		cam0:GetPropertyChangedSignal("ViewportSize"):Connect(refreshDockLayout)
	end
	workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
		local c = workspace.CurrentCamera
		if c then
			c:GetPropertyChangedSignal("ViewportSize"):Connect(refreshDockLayout)
			refreshDockLayout()
		end
	end)
	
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
		local refresh = ctx.refreshLaneBrowser
		local modal = ctx.browseModal
		if type(refresh) == "function" then
			refresh()
		end
		if modal and typeof(modal) == "Instance" and modal:IsA("GuiObject") then
			modal.Visible = true
		end
		pcall(function()
			ctx.clientMetric:FireServer("LaneBrowseOpen")
		end)
	end)
	local btnTemplates = makeDockBtn("Templates", Color3.fromRGB(120, 90, 160))
	local templateScrim = Instance.new("TextButton")
	templateScrim.Name = "TemplatePickerScrim"
	templateScrim.Size = UDim2.fromScale(1, 1)
	templateScrim.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	templateScrim.BackgroundTransparency = 0.4
	templateScrim.BorderSizePixel = 0
	templateScrim.Text = ""
	templateScrim.AutoButtonColor = false
	templateScrim.Visible = false
	templateScrim.ZIndex = 60
	templateScrim.Parent = screenGui

	local templateModal = Instance.new("Frame")
	templateModal.Name = "TemplatePickerModal"
	templateModal.Size = UDim2.fromOffset(360, 260)
	templateModal.Position = UDim2.new(0.5, -180, 0.5, -130)
	styleCard(templateModal, Color3.fromRGB(180, 140, 255), 12)
	templateModal.BackgroundColor3 = Color3.fromRGB(28, 24, 48)
	templateModal.BackgroundTransparency = 0.02
	templateModal.Visible = false
	templateModal.ZIndex = 61
	templateModal.Parent = screenGui
	local templateTitle = Instance.new("TextLabel")
	templateTitle.Size = UDim2.new(1, -20, 0, 28)
	templateTitle.Position = UDim2.fromOffset(10, 8)
	templateTitle.BackgroundTransparency = 1
	templateTitle.Font = Enum.Font.GothamBlack
	templateTitle.TextSize = 15
	templateTitle.TextXAlignment = Enum.TextXAlignment.Left
	templateTitle.TextColor3 = Color3.fromRGB(235, 220, 255)
	templateTitle.Text = "LANE TEMPLATES"
	templateTitle.ZIndex = 62
	templateTitle.Parent = templateModal
	local templateHint = Instance.new("TextLabel")
	templateHint.Size = UDim2.new(1, -20, 0, 20)
	templateHint.Position = UDim2.fromOffset(10, 34)
	templateHint.BackgroundTransparency = 1
	templateHint.Font = Enum.Font.GothamMedium
	templateHint.TextSize = 12
	templateHint.TextXAlignment = Enum.TextXAlignment.Left
	templateHint.TextColor3 = Color3.fromRGB(190, 175, 230)
	templateHint.Text = "Requires an empty lane (Clear first)."
	templateHint.ZIndex = 62
	templateHint.Parent = templateModal
	local templateClose = makeActionBtn(templateModal, UDim2.fromOffset(70, 28), UDim2.new(1, -82, 0, 8), "CLOSE", Color3.fromRGB(80, 70, 110), Color3.fromRGB(240, 235, 255))
	templateClose.ZIndex = 62
	local function setTemplateOpen(open: boolean)
		templateModal.Visible = open
		templateScrim.Visible = open
		local pieces = math.max(0, math.floor(tonumber(player:GetAttribute("ObbyCount")) or 0))
		templateHint.Text = if pieces > 0
			then ("Lane has %d pieces — Clear first, then pick a template."):format(pieces)
			else "Empty lane ready — pick a starter course."
		templateHint.TextColor3 = if pieces > 0 then Color3.fromRGB(255, 190, 140) else Color3.fromRGB(170, 230, 190)
	end
	templateClose.MouseButton1Click:Connect(function()
		setTemplateOpen(false)
	end)
	templateScrim.MouseButton1Click:Connect(function()
		setTemplateOpen(false)
	end)
	local TEMPLATE_CHOICES = {
		{ Idx = 1, Label = "1 · Bronze Starter (Easy)" },
		{ Idx = 2, Label = "2 · Ember Gauntlet (Medium)" },
		{ Idx = 3, Label = "3 · Verified Nightmare (Hard)" },
	}
	for i, choice in ipairs(TEMPLATE_CHOICES) do
		local btn = makeActionBtn(
			templateModal,
			UDim2.new(1, -24, 0, 40),
			UDim2.fromOffset(12, 60 + (i - 1) * 48),
			choice.Label,
			Color3.fromRGB(70, 55, 110),
			Color3.fromRGB(245, 235, 255)
		)
		btn.ZIndex = 62
		btn.MouseButton1Click:Connect(function()
			local ok, msg = ctx.applyTemplateFunc:InvokeServer(choice.Idx)
			showToast(tostring(msg), if ok then Color3.fromRGB(125, 240, 165) else Color3.fromRGB(255, 140, 120))
			if ok then
				setTemplateOpen(false)
			end
		end)
	end
	btnTemplates.MouseButton1Click:Connect(function()
		setTemplateOpen(true)
	end)
	local btnPreview = makeDockBtn("Preview Off", Color3.fromRGB(70, 88, 120))
	local btnTurn = makeDockBtn(keyLabel("R", "Turn Fwd"), Color3.fromRGB(55, 78, 110))
	
	local function refreshTurnButton()
		local turn = tostring(state.selectedTurn or "Forward")
		local short = if turn == "Forward"
			then "Fwd"
			elseif turn == "Left"
			then "Left"
			elseif turn == "Right"
			then "Right"
			elseif turn == "Up"
			then "Up"
			else "Down"
		btnTurn.Text = keyLabel("R", "Turn " .. short)
		btnTurn.BackgroundColor3 = if turn == "Forward"
			then Color3.fromRGB(55, 78, 110)
			elseif turn == "Up" or turn == "Down"
			then Color3.fromRGB(70, 95, 140)
			else Color3.fromRGB(85, 70, 120)
	end
	
	local function cycleTurn()
		state.selectedTurn = LanePath.NextTurnAfter(LanePath.NormalizeTurn(tostring(state.selectedTurn or "Forward")))
		ctx.selectedTurn = state.selectedTurn
		refreshTurnButton()
		state.updateGhostPreview()
		local t = tostring(state.selectedTurn)
		local arrow = if t == "Left"
			then "←"
			elseif t == "Right"
			then "→"
			elseif t == "Up"
			then "↑"
			elseif t == "Down"
			then "↓"
			else "↑"
		showToast(("Orientation %s %s — ghost arrow shows facing"):format(arrow, t), Color3.fromRGB(170, 210, 255))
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
		-- Phase 4: keep advanced piece chips ≥44px on touch
		btn.Size = UDim2.fromOffset(if IS_TOUCH then 96 else 78, if IS_TOUCH then math.max(44, TOUCH_MIN_PX) else 32)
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
		forgeShop.ZIndex = 51
		local scrim = screenGui:FindFirstChild("ForgeShopScrim")
		if scrim and scrim:IsA("GuiObject") then
			scrim.Visible = open
			scrim.ZIndex = 50
			if scrim:IsA("GuiButton") then
				(scrim :: GuiButton).Modal = open
			end
		end
		if open then
			for _, child in ipairs(forgeShop:GetDescendants()) do
				if child:IsA("GuiObject") then
					child.ZIndex = math.max(child.ZIndex, 52)
				end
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

	return {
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
		state = state,
		selectedTurn = state.selectedTurn,
		ORE_SHORT = ORE_SHORT,
		ORE_ORDER = ORE_ORDER,
		screenGui = screenGui,
		HUD_BELOW_TOP = HUD_BELOW_TOP,
		styleCard = styleCard,
		makeActionBtn = makeActionBtn,
		showToast = showToast,
		shopToggleBtn = shopToggleBtn,
		dockCollapsed = state.dockCollapsed,
		plazaTab = state.plazaTab,
		currentZone = state.currentZone,
		previewPieceType = state.previewPieceType,
		buildPreviewMode = state.buildPreviewMode,
		ghostPart = state.ghostPart,
		ghostBillboard = state.ghostBillboard,
		ghostReqLabel = state.ghostReqLabel,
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
		destroyGhost = state.destroyGhost,
		updateGhostPreview = state.updateGhostPreview,
	}
end

return createObbySmartDockWidgets
