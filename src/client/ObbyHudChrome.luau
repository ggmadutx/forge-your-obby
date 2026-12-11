--!strict
-- Extracted from ObbyClient to stay under Luau's 200-local register limit.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

local function createObbyHud(ctx: any): any
	local player = ctx.player
	local playerGui = ctx.playerGui
	local IS_TOUCH = ctx.IS_TOUCH
	local TOUCH_ONLY = ctx.TOUCH_ONLY
	local TOUCH_MIN_PX = math.max(36, math.floor(tonumber(ctx.TOUCH_MIN_PX) or 44))
	local keyLabel = ctx.keyLabel
	local likeFunc = ctx.likeFunc
	local toastBus = ctx.toastBus
	local claimOfflineFunc = ctx.claimOfflineFunc
	local claimWeeklyGiftFunc = ctx.claimWeeklyGiftFunc
	local clientMetric = ctx.clientMetric

	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = "ForgeUnifiedHud"
	screenGui.ResetOnSpawn = false
	screenGui.IgnoreGuiInset = true
	screenGui.DisplayOrder = 20
	-- Sibling: modal children aren't buried under a full-screen scrim (Global ZIndex bug)
	screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	screenGui.Parent = playerGui

	local function viewportSize(): Vector2
		local cam = workspace.CurrentCamera
		if cam then
			return cam.ViewportSize
		end
		return Vector2.new(1280, 720)
	end
	local function clampBannerWidth(desired: number, margin: number?): number
		local m = math.max(16, math.floor(tonumber(margin) or 24))
		local vw = math.max(320, math.floor(viewportSize().X))
		return math.max(200, math.min(desired, vw - m))
	end
	
	-- Stacked top chrome (IgnoreGuiInset): sit below Roblox core buttons
	local HUD_TOP = 52
	-- Slimmer top chrome so the world stays visible (tester: HUD blocked view)
	local TOP_STACK_H = 64
	local HUD_BELOW_TOP = HUD_TOP + TOP_STACK_H + 6 -- ~122
	-- Mid-screen stack (shared with FtueGuide / Spectate / ServerShout): one band per job
	local STACK_GUIDE_Y = HUD_BELOW_TOP + 4 -- FTUE / clutch spectate (~144)
	local STACK_STATUS_Y = HUD_BELOW_TOP + 62 -- run timer / chaos / shout (~202)
	-- Keep toasts below FTUE + status so gym billboards + ability hints don't crush together
	local STACK_TOAST_Y = HUD_BELOW_TOP + 118 -- toast pool (~258)
	local STACK_PROMO_Y = HUD_BELOW_TOP + 232 -- weekly gift / soft-launch publish (~372)
	local STACK_OFFLINE_Y = HUD_BELOW_TOP + 288 -- welcome-back / rust (~428)
	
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
		row.Size = UDim2.new(1, 0, 0, 24)
		row.BackgroundTransparency = 1
		row.Parent = topBar
		local lay = Instance.new("UIListLayout")
		lay.FillDirection = Enum.FillDirection.Horizontal
		lay.HorizontalAlignment = Enum.HorizontalAlignment.Center
		lay.VerticalAlignment = Enum.VerticalAlignment.Center
		lay.Padding = UDim.new(0, 10)
		lay.Parent = row
		return row
	end
	
	local topRowPrimary = makeTopRow("TopRowPrimary")
	local topRowSecondary = makeTopRow("TopRowSecondary")
	
	local function makeTopStat(parent: Instance, name: string, width: number, color: Color3, initialText: string?): TextLabel
		local lbl = Instance.new("TextLabel")
		lbl.Name = name
		lbl.Size = UDim2.fromOffset(width, 22)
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
	local oresPillDesired = if IS_TOUCH then 520 else 620
	local oresPill = makeTopStat(topRowSecondary, "OresPill", clampBannerWidth(oresPillDesired), Color3.fromRGB(175, 225, 255), "Loading mats…")
	oresPill.TextXAlignment = Enum.TextXAlignment.Center
	oresPill.TextWrapped = IS_TOUCH
	
	-- Mutated ore bag (server syncs Mutated_Molten / Prismatic / VoidTouched)
	local MUTATED_ORDER = { "Molten", "Prismatic", "VoidTouched" }
	local MUTATED_SHORT: { [string]: string } = {
		Molten = "Mo",
		Prismatic = "Pr",
		VoidTouched = "Vd",
	}
	local mutatedPill = Instance.new("TextLabel")
	mutatedPill.Name = "MutatedOreBagPill"
	mutatedPill.Size = UDim2.fromOffset(clampBannerWidth(if IS_TOUCH then 340 else 300), 24)
	mutatedPill.Position = UDim2.new(0.5, 0, 0, HUD_BELOW_TOP)
	mutatedPill.AnchorPoint = Vector2.new(0.5, 0)
	mutatedPill.BackgroundColor3 = Color3.fromRGB(28, 22, 40)
	mutatedPill.BackgroundTransparency = 0.2
	mutatedPill.Font = Enum.Font.GothamBold
	mutatedPill.TextSize = 12
	mutatedPill.TextColor3 = Color3.fromRGB(210, 170, 255)
	mutatedPill.TextXAlignment = Enum.TextXAlignment.Center
	mutatedPill.Text = "MUT BAG: Mo 0 · Pr 0 · Vd 0"
	mutatedPill.Visible = false -- only show when bag has drops (ObbyClient refresh)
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
	subStatusPill.Position = UDim2.new(0.5, 0, 0, STACK_STATUS_Y)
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
	local TOAST_BASE_Y = STACK_TOAST_Y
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
	
	-- Sprint 03 rematch + Sprint 04 return summary (hoisted for Welcome Back closure)
	local lastRunOwnerId: number? = nil
	local lastRunOwnerName: string? = nil
	local lastRunPb: number? = nil
	local returnBannerDismissed = false
	local returnSummaryLogged = false

	-- 4. Welcome-Back Offline Progress Banner (hero when lane grew)
	local offlineBanner = Instance.new("Frame")
	offlineBanner.Name = "OfflineRewardBanner"
	local offlineW = clampBannerWidth(500)
	offlineBanner.Size = UDim2.fromOffset(offlineW, 72)
	offlineBanner.Position = UDim2.new(0.5, -math.floor(offlineW / 2), 0, STACK_OFFLINE_Y)
	offlineBanner.AnchorPoint = Vector2.new(0, 0)
	styleCard(offlineBanner, Color3.fromRGB(255, 215, 70), 10)
	offlineBanner.Visible = false
	offlineBanner.Parent = screenGui
	
	local offlineTitle = Instance.new("TextLabel")
	offlineTitle.Name = "OfflineTitle"
	offlineTitle.Size = UDim2.new(1, -168, 0, 20)
	offlineTitle.Position = UDim2.fromOffset(12, 6)
	offlineTitle.BackgroundTransparency = 1
	offlineTitle.Font = Enum.Font.GothamBlack
	offlineTitle.TextSize = 14
	offlineTitle.TextXAlignment = Enum.TextXAlignment.Left
	offlineTitle.TextColor3 = Color3.fromRGB(255, 230, 120)
	offlineTitle.Text = "WHILE YOU WERE AWAY"
	offlineTitle.Parent = offlineBanner
	
	local offlineText = Instance.new("TextLabel")
	offlineText.Size = UDim2.new(1, -168, 1, -28)
	offlineText.Position = UDim2.fromOffset(12, 26)
	offlineText.BackgroundTransparency = 1
	offlineText.Font = Enum.Font.GothamBold
	offlineText.TextSize = 12
	offlineText.TextWrapped = true
	offlineText.TextXAlignment = Enum.TextXAlignment.Left
	offlineText.TextYAlignment = Enum.TextYAlignment.Top
	offlineText.TextColor3 = Color3.fromRGB(245, 248, 255)
	offlineText.Parent = offlineBanner

	local dismissAwayBtn = Instance.new("TextButton")
	dismissAwayBtn.Name = "DismissAway"
	dismissAwayBtn.Size = UDim2.fromOffset(28, 28)
	dismissAwayBtn.Position = UDim2.new(1, -34, 0, 4)
	dismissAwayBtn.BackgroundColor3 = Color3.fromRGB(50, 48, 40)
	dismissAwayBtn.Font = Enum.Font.GothamBold
	dismissAwayBtn.TextSize = 14
	dismissAwayBtn.TextColor3 = Color3.fromRGB(220, 220, 220)
	dismissAwayBtn.Text = "✕"
	dismissAwayBtn.Parent = offlineBanner
	local dismissCorner = Instance.new("UICorner")
	dismissCorner.CornerRadius = UDim.new(0, 6)
	dismissCorner.Parent = dismissAwayBtn
	dismissAwayBtn.MouseButton1Click:Connect(function()
		returnBannerDismissed = true
		offlineBanner.Visible = false
		if claimGiftOnAwayBtn then
			claimGiftOnAwayBtn.Visible = false
		end
		if clientMetric then
			pcall(function()
				clientMetric:FireServer("ReturnSummaryDismiss", 1)
			end)
		end
	end)
	
	local claimOfflineBtn = makeActionBtn(offlineBanner, UDim2.fromOffset(118, 44), UDim2.new(1, -158, 0, 10), "CLAIM", Color3.fromRGB(70, 200, 115), Color3.fromRGB(16, 24, 18))
	local claimGiftOnAwayBtn = makeActionBtn(
		offlineBanner,
		UDim2.fromOffset(118, 36),
		UDim2.new(1, -158, 1, -46),
		"CLAIM GIFT",
		Color3.fromRGB(70, 170, 220),
		Color3.fromRGB(16, 24, 28)
	)
	claimGiftOnAwayBtn.Visible = false
	claimOfflineBtn.MouseButton1Click:Connect(function()
		local ok, msg = claimOfflineFunc:InvokeServer()
		showToast(tostring(msg), if ok then Color3.fromRGB(255, 220, 80) else Color3.fromRGB(255, 120, 120))
		if ok then
			-- Mutation claims also fire FirstLaneGrew / LaneGrewClaimed → teleport + juice
			task.defer(function()
				local refresh = (ctx :: any)._refreshWhileAway
				if typeof(refresh) == "function" then
					refresh()
				end
			end)
		end
	end)
	claimGiftOnAwayBtn.MouseButton1Click:Connect(function()
		local ok, msg = claimWeeklyGiftFunc:InvokeServer()
		showToast(tostring(msg), if ok then Color3.fromRGB(120, 230, 255) else Color3.fromRGB(255, 120, 120))
		task.defer(function()
			local refresh = (ctx :: any)._refreshWhileAway
			if typeof(refresh) == "function" then
				refresh()
			end
		end)
	end)
	
	-- Legacy rust banner kept hidden — Phase 4 folds rust into WHILE YOU WERE AWAY
	local rustBanner = Instance.new("Frame")
	rustBanner.Name = "RustWarmupBanner"
	rustBanner.Size = UDim2.fromOffset(500, 56)
	rustBanner.Position = UDim2.new(0.5, -250, 0, STACK_OFFLINE_Y + 82)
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
	
	local function refreshWhileAway()
		-- Sprint 04: FTUE players keep the world clear — no stacked return modal during early coach
		local ftue = math.max(0, math.floor(tonumber(player:GetAttribute("FtueStep")) or 0))
		if ftue < 5 then
			offlineBanner.Visible = false
			claimGiftOnAwayBtn.Visible = false
			rustBanner.Visible = false
			return
		end
		if returnBannerDismissed then
			offlineBanner.Visible = false
			claimGiftOnAwayBtn.Visible = false
			rustBanner.Visible = false
			return
		end

		local pendingT = math.max(0, math.floor(tonumber(player:GetAttribute("PendingOfflineTrophies")) or 0))
		local pendingI = math.max(0, math.floor(tonumber(player:GetAttribute("PendingOfflineIron")) or 0))
		local pendingR = math.max(0, math.floor(tonumber(player:GetAttribute("PendingOfflineRuns")) or 0))
		local pendingM = math.max(0, math.floor(tonumber(player:GetAttribute("PendingOfflineMutations")) or 0))
		local rustFeatureOn = player:GetAttribute("RustFeatureEnabled") == true
			or (type(GameConfig.Rust) == "table" and GameConfig.Rust.Enabled == true)
		local stacks = if rustFeatureOn then math.max(0, math.floor(tonumber(player:GetAttribute("RustStacks")) or 0)) else 0
		local repsLeft = math.max(0, math.floor(tonumber(player:GetAttribute("RustRepsLeft")) or 0))
		local giftUp = player:GetAttribute("WeeklyGiftAvailable") == true
		local giftLabel = tostring(player:GetAttribute("WeeklyGiftLabel") or "Weekly Gift")
		local hasOffline = pendingT > 0 or pendingI > 0 or pendingR > 0 or pendingM > 0
		local hasRust = rustFeatureOn and stacks > 0
		local verified = player:GetAttribute("CourseVerified") == true
		local title = tostring(player:GetAttribute("ArchitectTitle") or "")
		local weeklyLine = tostring(player:GetAttribute("WeeklyObjLine") or "")
		local weeklyDone = math.max(0, math.floor(tonumber(player:GetAttribute("WeeklyObjDone")) or 0))
		local weeklyTotal = math.max(0, math.floor(tonumber(player:GetAttribute("WeeklyObjTotal")) or 0))
		local revAtt = math.max(0, math.floor(tonumber(player:GetAttribute("CompRevAttempts")) or 0))
		local revClear = math.max(0, math.floor(tonumber(player:GetAttribute("CompRevClears")) or 0))
		local revWipe = math.max(0, math.floor(tonumber(player:GetAttribute("CompRevWipes")) or 0))
		local insight = tostring(player:GetAttribute("CompInsight") or "")
		local hasComp = revAtt > 0 or insight ~= ""
		-- Weekly attrs are always synced (total=6) — do NOT open the banner for empty week alone
		local hasWeeklyProgress = weeklyDone > 0 and weeklyTotal > 0
		local hasRematch = lastRunOwnerId ~= nil and lastRunOwnerId ~= player.UserId
			and Players:GetPlayerByUserId(lastRunOwnerId :: number) ~= nil
		-- Prefer actionable return signals; title alone only for ranks above Apprentice
		local showRank = title ~= "" and title ~= "Apprentice"
		local hasAny = hasOffline or hasRust or giftUp or hasComp or hasRematch or showRank

		rustBanner.Visible = false
		if not hasAny then
			offlineBanner.Visible = false
			claimGiftOnAwayBtn.Visible = false
			return
		end

		local lines: { string } = {}
		if showRank or (title ~= "" and (hasOffline or hasComp or hasRematch)) then
			table.insert(lines, ("You are %s%s"):format(
				if title ~= "" then title else "Architect",
				if verified then " · course verified" else " · course unverified"
			))
		elseif verified and (hasOffline or hasComp) then
			table.insert(lines, "Your course is verified")
		end
		if hasOffline then
			-- Simulated / offline accrual — never labeled as real guests
			if pendingM > 0 then
				table.insert(
					lines,
					("SIM/OFFLINE: %d mutations · +%d Trophies & +%d Iron (%d sim runs) — not live players"):format(
						pendingM,
						pendingT,
						pendingI,
						pendingR
					)
				)
			else
				table.insert(
					lines,
					("SIM/OFFLINE visitors: +%d Trophies & +%d Iron (%d runs) — not live rivals"):format(
						pendingT,
						pendingI,
						pendingR
					)
				)
			end
		end
		if hasComp then
			table.insert(
				lines,
				("REAL guests (this revision): %d att · %d clear · %d wipe"):format(revAtt, revClear, revWipe)
			)
			if insight ~= "" then
				table.insert(lines, insight)
			end
		end
		if hasRematch then
			local rival = Players:GetPlayerByUserId(lastRunOwnerId :: number)
			if rival then
				table.insert(lines, ("Rematch available: %s is on this server"):format(rival.DisplayName))
			end
		end
		if weeklyTotal > 0 and weeklyLine ~= "" then
			-- Progress line only when banner already open for a real return signal
			table.insert(
				lines,
				if hasWeeklyProgress
					then ("Weekly architect objectives: %d/%d"):format(weeklyDone, weeklyTotal)
					else ("Weekly objectives available: 0/%d"):format(weeklyTotal)
			)
		end
		if hasRust then
			table.insert(
				lines,
				("Rust x%d — train %d gym rep%s or clear your lane"):format(
					stacks,
					math.max(1, repsLeft),
					if repsLeft == 1 then "" else "s"
				)
			)
		end
		if giftUp then
			table.insert(lines, ("Gift ready: %s"):format(giftLabel))
		end

		offlineTitle.Text = "WELCOME BACK"
		offlineTitle.TextColor3 = if pendingM > 0
			then Color3.fromRGB(230, 180, 255)
			elseif hasComp then Color3.fromRGB(170, 230, 200)
			else Color3.fromRGB(255, 230, 120)
		offlineText.Text = table.concat(lines, "\n")
		offlineText.TextWrapped = true
		local lineCount = math.max(1, #lines)
		local bannerH = math.clamp(56 + lineCount * 16, 72, 168)
		local bw = clampBannerWidth(520)
		offlineBanner.Size = UDim2.fromOffset(bw, bannerH)
		offlineBanner.Position = UDim2.new(0.5, -math.floor(bw / 2), 0, STACK_OFFLINE_Y)
		local stroke = offlineBanner:FindFirstChildOfClass("UIStroke")
		if stroke then
			stroke.Color = if pendingM > 0 then Color3.fromRGB(195, 120, 255) else Color3.fromRGB(255, 215, 70)
			stroke.Thickness = if pendingM > 0 then 2.5 else 2
		end
		claimOfflineBtn.Visible = hasOffline
		claimOfflineBtn.Text = if pendingM > 0 then "CLAIM & SEE" else "CLAIM"
		claimOfflineBtn.Position = if giftUp
			then UDim2.new(1, -158, 0, 8)
			else UDim2.new(1, -158, 0.5, -22)
		claimGiftOnAwayBtn.Visible = giftUp
		claimGiftOnAwayBtn.Position = if hasOffline
			then UDim2.new(1, -158, 1, -46)
			else UDim2.new(1, -158, 0.5, -18)
		offlineBanner.Visible = true
		if not returnSummaryLogged and clientMetric then
			returnSummaryLogged = true
			pcall(function()
				clientMetric:FireServer("ReturnSummaryShown", 1)
			end)
		end
	end
	;(ctx :: any)._refreshWhileAway = refreshWhileAway

	local function refreshRustBanner()
		refreshWhileAway()
	end
	
	player:GetAttributeChangedSignal("RustStacks"):Connect(refreshWhileAway)
	player:GetAttributeChangedSignal("RustRepsLeft"):Connect(refreshWhileAway)
	player:GetAttributeChangedSignal("PendingOfflineTrophies"):Connect(function()
		task.defer(refreshWhileAway)
	end)
	player:GetAttributeChangedSignal("PendingOfflineIron"):Connect(refreshWhileAway)
	player:GetAttributeChangedSignal("PendingOfflineRuns"):Connect(refreshWhileAway)
	player:GetAttributeChangedSignal("PendingOfflineMutations"):Connect(refreshWhileAway)
	player:GetAttributeChangedSignal("ArchitectTitle"):Connect(refreshWhileAway)
	player:GetAttributeChangedSignal("WeeklyObjDone"):Connect(refreshWhileAway)
	player:GetAttributeChangedSignal("WeeklyObjLine"):Connect(refreshWhileAway)
	player:GetAttributeChangedSignal("CompRevAttempts"):Connect(refreshWhileAway)
	player:GetAttributeChangedSignal("CompInsight"):Connect(refreshWhileAway)
	player:GetAttributeChangedSignal("CourseVerified"):Connect(refreshWhileAway)
	player:GetAttributeChangedSignal("RustFeatureEnabled"):Connect(refreshWhileAway)
	
	-- Soft-launch: Studio-only style publish reminder when catalog Ids are still placeholders
	local publishBanner = Instance.new("Frame")
	publishBanner.Name = "SoftLaunchPublishBanner"
	local publishW = clampBannerWidth(520)
	publishBanner.Size = UDim2.fromOffset(publishW, 36)
	publishBanner.Position = UDim2.new(0.5, -math.floor(publishW / 2), 0, STACK_PROMO_Y)
	styleCard(publishBanner, Color3.fromRGB(255, 140, 70), 8)
	publishBanner.Visible = false
	publishBanner.Parent = screenGui
	
	local publishText = Instance.new("TextLabel")
	publishText.Size = UDim2.new(1, -16, 1, -4)
	publishText.Position = UDim2.fromOffset(8, 2)
	publishText.BackgroundTransparency = 1
	publishText.Font = Enum.Font.GothamBold
	publishText.TextSize = 12
	publishText.TextWrapped = true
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
	
	-- Saturday gift folds into WHILE YOU WERE AWAY (Phase 4) — keep stub for Hud exports
	local weeklyGiftBanner = Instance.new("Frame")
	weeklyGiftBanner.Name = "WeeklyUpdateGiftBanner"
	weeklyGiftBanner.Size = UDim2.fromOffset(460, 48)
	weeklyGiftBanner.Position = UDim2.new(0.5, -230, 0, STACK_PROMO_Y + 42)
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
		task.defer(refreshWhileAway)
	end)
	
	local function refreshWeeklyGiftBanner()
		-- Phase 4: one while-away line — do not stack a second gift banner
		weeklyGiftBanner.Visible = false
		refreshWhileAway()
	end
	refreshWeeklyGiftBanner()
	player:GetAttributeChangedSignal("WeeklyGiftAvailable"):Connect(refreshWeeklyGiftBanner)
	player:GetAttributeChangedSignal("WeeklyGiftLabel"):Connect(refreshWeeklyGiftBanner)
	
	-- Phase 12: End-of-run card + featured lane browser (lastRun* hoisted above Welcome Back)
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
				showToast("Mine Iron here, then head east to forge Anvil Dumbbells!", Color3.fromRGB(255, 170, 90))
			end
			return
		end
		runCard.Visible = false
	end)
	
	local browseModal = Instance.new("Frame")
	browseModal.Name = "LaneBrowserModal"
	local browseW = clampBannerWidth(420, 24)
	local browseH = math.min(420, math.max(280, math.floor(viewportSize().Y * 0.62)))
	browseModal.Size = UDim2.fromOffset(browseW, browseH)
	browseModal.Position = UDim2.new(0.5, -math.floor(browseW / 2), 0.5, -math.floor(browseH / 2))
	styleCard(browseModal, Color3.fromRGB(90, 160, 220), 12)
	browseModal.Visible = false
	browseModal.Parent = screenGui

	local browseTitle = Instance.new("TextLabel")
	browseTitle.Size = UDim2.new(1, -24, 0, 26)
	browseTitle.Position = UDim2.fromOffset(12, 8)
	browseTitle.BackgroundTransparency = 1
	browseTitle.Font = Enum.Font.GothamBlack
	browseTitle.TextSize = 16
	browseTitle.TextXAlignment = Enum.TextXAlignment.Left
	browseTitle.TextColor3 = Color3.fromRGB(170, 220, 255)
	browseTitle.Text = "COURSE DISCOVERY"
	browseTitle.Parent = browseModal

	local browseClose = makeActionBtn(browseModal, UDim2.fromOffset(72, 28), UDim2.new(1, -84, 0, 8), "CLOSE", Color3.fromRGB(60, 70, 90), Color3.fromRGB(230, 236, 248))
	browseClose.MouseButton1Click:Connect(function()
		browseModal.Visible = false
	end)

	local browseFilter = "All"
	local filterRow = Instance.new("Frame")
	filterRow.Name = "BrowseFilters"
	filterRow.Size = UDim2.new(1, -24, 0, 28)
	filterRow.Position = UDim2.fromOffset(12, 38)
	filterRow.BackgroundTransparency = 1
	filterRow.Parent = browseModal
	local filterLayout = Instance.new("UIListLayout")
	filterLayout.FillDirection = Enum.FillDirection.Horizontal
	filterLayout.Padding = UDim.new(0, 4)
	filterLayout.Parent = filterRow

	local browseScroll = Instance.new("ScrollingFrame")
	browseScroll.Size = UDim2.new(1, -24, 1, -78)
	browseScroll.Position = UDim2.fromOffset(12, 70)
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

	local sendChallengeFunc = Remotes.GetFunction("SendCourseChallenge")
	local attemptedOwners: { [number]: boolean } = {}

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
		if ownerId ~= player.UserId then
			attemptedOwners[ownerId] = true
			if clientMetric then
				pcall(function()
					clientMetric:FireServer("RematchInitiate", 1)
				end)
			end
		end
		showToast("Rematch — touch the Start Pad to begin!", Color3.fromRGB(110, 235, 145))
	end

	runCardRetry.MouseButton1Click:Connect(retryLastRun)

	local function refreshLaneBrowser()
		for _, child in ipairs(browseScroll:GetChildren()) do
			if child:IsA("TextButton") or child:IsA("TextLabel") or child:IsA("Frame") then
				child:Destroy()
			end
		end
		local order = 0
		local function addSection(title: string)
			order += 1
			local lbl = Instance.new("TextLabel")
			lbl.Size = UDim2.new(1, -4, 0, 18)
			lbl.BackgroundTransparency = 1
			lbl.Font = Enum.Font.GothamBold
			lbl.TextSize = 11
			lbl.TextXAlignment = Enum.TextXAlignment.Left
			lbl.TextColor3 = Color3.fromRGB(140, 190, 230)
			lbl.Text = title
			lbl.LayoutOrder = order
			lbl.Parent = browseScroll
		end

		local function addCourseRow(opts: {
			Title: string,
			Sub: string,
			UserId: number?,
			Bg: Color3?,
			Showcase: boolean?,
			CanChallenge: boolean?,
		})
			order += 1
			local row = Instance.new("Frame")
			row.Size = UDim2.new(1, -4, 0, if opts.CanChallenge then 56 else 48)
			row.BackgroundColor3 = opts.Bg or Color3.fromRGB(36, 44, 58)
			row.LayoutOrder = order
			row.Parent = browseScroll
			local rc = Instance.new("UICorner")
			rc.CornerRadius = UDim.new(0, 6)
			rc.Parent = row

			local go = Instance.new("TextButton")
			go.Size = UDim2.new(1, if opts.CanChallenge then -78 else -4, 1, -4)
			go.Position = UDim2.fromOffset(2, 2)
			go.BackgroundTransparency = 1
			go.Font = Enum.Font.GothamBold
			go.TextSize = 12
			go.TextColor3 = Color3.fromRGB(230, 236, 248)
			go.TextXAlignment = Enum.TextXAlignment.Left
			go.TextYAlignment = Enum.TextYAlignment.Top
			go.TextWrapped = true
			go.Text = ("  %s\n  %s"):format(opts.Title, opts.Sub)
			go.Parent = row
			go.MouseButton1Click:Connect(function()
				if opts.Showcase then
					showToast("SHOWCASE / PRACTICE — not a live player course. Empty lanes show these holograms.", Color3.fromRGB(200, 210, 230))
					return
				end
				local uid = opts.UserId
				if not uid then
					return
				end
				local pad = findStartPadForUser(uid)
				if not pad then
					showToast("Lane pad not ready yet.", Color3.fromRGB(255, 140, 120))
					return
				end
				browseModal.Visible = false
				if clientMetric then
					pcall(function()
						clientMetric:FireServer("LaneBrowserSelect", 1)
					end)
				end
				teleportToStartPad(pad)
				if uid ~= player.UserId then
					attemptedOwners[uid] = true
				end
				showToast(("Visiting %s — touch Start Pad to run!"):format(opts.Title), Color3.fromRGB(135, 215, 255))
			end)

			if opts.CanChallenge and opts.UserId and opts.UserId ~= player.UserId then
				local ch = Instance.new("TextButton")
				ch.Size = UDim2.fromOffset(70, 28)
				ch.Position = UDim2.new(1, -74, 0.5, -14)
				ch.BackgroundColor3 = Color3.fromRGB(255, 140, 70)
				ch.Font = Enum.Font.GothamBold
				ch.TextSize = 11
				ch.TextColor3 = Color3.fromRGB(20, 16, 12)
				ch.Text = "CHALLENGE"
				ch.Parent = row
				local cc = Instance.new("UICorner")
				cc.CornerRadius = UDim.new(0, 6)
				cc.Parent = ch
				local targetId = opts.UserId
				ch.MouseButton1Click:Connect(function()
					local ok, msg = sendChallengeFunc:InvokeServer(targetId)
					showToast(tostring(msg), if ok then Color3.fromRGB(125, 240, 165) else Color3.fromRGB(255, 140, 120))
				end)
			end
		end

		-- Own architect performance
		addSection("YOUR ARENA (real guests this revision)")
		do
			local pieces = tonumber(player:GetAttribute("ObbyCount")) or 0
			local verified = player:GetAttribute("CourseVerified") == true
			local diff = tostring(player:GetAttribute("CompDiff") or "—")
			local src = tostring(player:GetAttribute("CompDiffSource") or "")
			local att = tonumber(player:GetAttribute("CompRevAttempts")) or 0
			local clears = tonumber(player:GetAttribute("CompRevClears")) or 0
			local wipes = tonumber(player:GetAttribute("CompRevWipes")) or 0
			local abandons = tonumber(player:GetAttribute("CompRevAbandons")) or 0
			local lifeA = tonumber(player:GetAttribute("CompLifeAttempts")) or 0
			local fastest = tonumber(player:GetAttribute("CompFastestGuest")) or 0
			local insight = tostring(player:GetAttribute("CompInsight") or "")
			local archTitle = tostring(player:GetAttribute("ArchitectTitle") or "Architect")
			local weeklyDone = tonumber(player:GetAttribute("WeeklyObjDone")) or 0
			local weeklyTotal = tonumber(player:GetAttribute("WeeklyObjTotal")) or 0
			local vbt = tonumber(player:GetAttribute("VerifiedBestTime"))
			local sub = ("Rev %d att · %d clear · %d wipe · %d abandon · Life att %d"):format(att, clears, wipes, abandons, lifeA)
			if fastest > 0 then
				sub ..= (" · Fast guest %.2fs"):format(fastest)
			end
			if vbt and vbt > 0 then
				sub ..= (" · Your PB %.2fs"):format(vbt)
			end
			if weeklyTotal > 0 then
				sub ..= (" · Week %d/%d"):format(weeklyDone, weeklyTotal)
			end
			if insight ~= "" then
				sub ..= "\n  " .. insight
			end
			addCourseRow({
				Title = ("%s · %d pcs · %s%s · %s"):format(
					archTitle,
					pieces,
					diff,
					if src ~= "" then ("/" .. src) else "",
					if verified then "Verified" else "Unverified"
				),
				Sub = sub,
				UserId = player.UserId,
				Bg = Color3.fromRGB(40, 58, 48),
			})
		end

		-- Solo-server / showcase fallback (clearly labeled — not live players)
		if #Players:GetPlayers() <= 1 then
			addSection("SOLO SERVER — showcase / practice (not live rivals)")
			addCourseRow({
				Title = "SHOWCASE: Forge Masterwork / Featured presets",
				Sub = "Empty player lanes show practice holograms. Invite a friend for real wipes.",
				Showcase = true,
				Bg = Color3.fromRGB(48, 42, 58),
			})
			addCourseRow({
				Title = "Improve YOUR course",
				Sub = "Place gates, verify, then Invite Friend — simulated NPC clears stay separate.",
				UserId = player.UserId,
				Bg = Color3.fromRGB(48, 42, 58),
			})
		end

		-- Rematch / rivalry
		if lastRunOwnerId and lastRunOwnerId ~= player.UserId then
			local rival = Players:GetPlayerByUserId(lastRunOwnerId)
			if rival then
				addSection("REMATCH / RIVAL")
				local pieces = tonumber(rival:GetAttribute("ObbyCount")) or 0
				local vbt = tonumber(rival:GetAttribute("VerifiedBestTime"))
				local bounty = if vbt and vbt > 0 then (" · Bounty PB %.2fs"):format(vbt) else ""
				addCourseRow({
					Title = ("Rematch %s"):format(rival.DisplayName),
					Sub = ("%d pcs%s — race again for the wipe"):format(pieces, bounty),
					UserId = rival.UserId,
					CanChallenge = true,
					Bg = Color3.fromRGB(58, 44, 36),
				})
			end
		end

		local others = {}
		for _, plr in ipairs(Players:GetPlayers()) do
			if plr ~= player then
				table.insert(others, plr)
			end
		end

		local function matchesFilter(plr: Player): boolean
			local diff = tostring(plr:GetAttribute("CompDiff") or "Empty")
			local att = tonumber(plr:GetAttribute("CompRevAttempts")) or 0
			local pieces = tonumber(plr:GetAttribute("ObbyCount")) or 0
			if browseFilter == "Beginner" then
				return diff == "Easy" or (diff == "Empty" and pieces <= 4)
			elseif browseFilter == "Challenging" then
				return diff == "Hard" or diff == "Medium"
			elseif browseFilter == "Active" then
				return att > 0
			elseif browseFilter == "New" then
				return attemptedOwners[plr.UserId] ~= true
			elseif browseFilter == "Rival" then
				return lastRunOwnerId == plr.UserId or attemptedOwners[plr.UserId] == true
			end
			return true
		end

		table.sort(others, function(a, b)
			local la = tonumber(a:GetAttribute("ObbyLikes")) or 0
			local lb = tonumber(b:GetAttribute("ObbyLikes")) or 0
			if la == lb then
				local aa = tonumber(a:GetAttribute("CompRevAttempts")) or 0
				local ba = tonumber(b:GetAttribute("CompRevAttempts")) or 0
				if aa == ba then
					return (tonumber(a:GetAttribute("ObbyCount")) or 0) > (tonumber(b:GetAttribute("ObbyCount")) or 0)
				end
				return aa > ba
			end
			return la > lb
		end)

		addSection(if #others > 0 then ("LIVE ARCHITECTS · filter: %s"):format(browseFilter) else "NO OTHER PLAYERS ON SERVER")
		local shown = 0
		for _, plr in ipairs(others) do
			if matchesFilter(plr) then
				shown += 1
				local likes = tonumber(plr:GetAttribute("ObbyLikes")) or 0
				local pieces = tonumber(plr:GetAttribute("ObbyCount")) or 0
				local verified = plr:GetAttribute("CourseVerified") == true
				local diff = tostring(plr:GetAttribute("CompDiff") or "—")
				local att = tonumber(plr:GetAttribute("CompRevAttempts")) or 0
				local clears = tonumber(plr:GetAttribute("CompRevClears")) or 0
				local wipes = tonumber(plr:GetAttribute("CompRevWipes")) or 0
				local fastest = tonumber(plr:GetAttribute("CompFastestGuest")) or 0
				local vbt = tonumber(plr:GetAttribute("VerifiedBestTime"))
				local active = att > 0
				local archTitle = tostring(plr:GetAttribute("ArchitectTitle") or "")
				local title = ("%s%s · %d pcs · %s%s"):format(
					if archTitle ~= "" then (archTitle .. " ") else "",
					plr.DisplayName,
					pieces,
					diff,
					if verified then " ★" else ""
				)
				local sub = ("%d likes · Rev guests %d att / %d clear / %d wipe%s%s"):format(
					likes,
					att,
					clears,
					wipes,
					if active then " · Active" else "",
					if fastest > 0 then (" · Fast %.2fs"):format(fastest) else ""
				)
				if vbt and vbt > 0 then
					sub ..= (" · Bounty PB %.2fs"):format(vbt)
				end
				addCourseRow({
					Title = title,
					Sub = sub,
					UserId = plr.UserId,
					CanChallenge = pieces > 0,
				})
			end
		end
		if #others > 0 and shown == 0 then
			addCourseRow({
				Title = "No courses match this filter",
				Sub = "Try All / Active / Beginner",
				Showcase = true,
				Bg = Color3.fromRGB(42, 46, 54),
			})
		end
	end

	for _, name in ipairs({ "All", "Beginner", "Challenging", "Active", "New", "Rival" }) do
		local fb = Instance.new("TextButton")
		fb.Size = UDim2.fromOffset(if name == "Challenging" then 78 else 58, 26)
		fb.BackgroundColor3 = Color3.fromRGB(42, 52, 70)
		fb.Font = Enum.Font.GothamBold
		fb.TextSize = 10
		fb.TextColor3 = Color3.fromRGB(210, 220, 235)
		fb.Text = name
		fb.Parent = filterRow
		local fc = Instance.new("UICorner")
		fc.CornerRadius = UDim.new(0, 6)
		fc.Parent = fb
		fb.MouseButton1Click:Connect(function()
			browseFilter = name
			refreshLaneBrowser()
		end)
	end
	
	local function setLastRunMeta(ownerId: number?, ownerName: string?, pb: number?)
		lastRunOwnerId = ownerId
		if ownerName ~= nil then
			lastRunOwnerName = ownerName
		end
		lastRunPb = pb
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
			runCardTitle.Text = "ARENA CLEARED!"
			runCardTitle.TextColor3 = Color3.fromRGB(255, 235, 120)
			runCardBody.Text = ("Time: %.2fs\nClear: +%d · Starter: +%d · Bag: %d\nNext: forge gear → unlock Heavy Push\n→ place an Iron Gate and make them wipe!"):format(
				runTime,
				reward,
				starter,
				totalTrophies
			)
			runCardClose.Text = "UPGRADE LANE"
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
	

	return {
		screenGui = screenGui,
		HUD_TOP = HUD_TOP,
		TOP_STACK_H = TOP_STACK_H,
		HUD_BELOW_TOP = HUD_BELOW_TOP,
		styleCard = styleCard,
		makeActionBtn = makeActionBtn,
		topBar = topBar,
		topPad = topPad,
		topCol = topCol,
		makeTopRow = makeTopRow,
		topRowPrimary = topRowPrimary,
		topRowSecondary = topRowSecondary,
		makeTopStat = makeTopStat,
		coursePill = coursePill,
		trophiesPill = trophiesPill,
		statsPill = statsPill,
		oresPill = oresPill,
		MUTATED_ORDER = MUTATED_ORDER,
		MUTATED_SHORT = MUTATED_SHORT,
		mutatedPill = mutatedPill,
		mutatedCorner = mutatedCorner,
		mutatedPad = mutatedPad,
		hudAssets = hudAssets,
		makeHudBadge = makeHudBadge,
		trophyBadge = trophyBadge,
		verifiedBadge = verifiedBadge,
		shopToggleBtn = shopToggleBtn,
		subStatusPill = subStatusPill,
		subCorner = subCorner,
		toastPool = toastPool,
		toastCursor = toastCursor,
		TOAST_BASE_Y = TOAST_BASE_Y,
		showToast = showToast,
		offlineBanner = offlineBanner,
		offlineTitle = offlineTitle,
		offlineText = offlineText,
		claimOfflineBtn = claimOfflineBtn,
		rustBanner = rustBanner,
		rustText = rustText,
		refreshRustBanner = refreshRustBanner,
		refreshWhileAway = refreshWhileAway,
		publishBanner = publishBanner,
		publishText = publishText,
		refreshPublishBanner = refreshPublishBanner,
		weeklyGiftBanner = weeklyGiftBanner,
		weeklyGiftText = weeklyGiftText,
		claimWeeklyGiftBtn = claimWeeklyGiftBtn,
		refreshWeeklyGiftBanner = refreshWeeklyGiftBanner,
		lastRunOwnerId = lastRunOwnerId,
		lastRunOwnerName = lastRunOwnerName,
		lastRunPb = lastRunPb,
		setLastRunMeta = setLastRunMeta,
		runCard = runCard,
		runCardTitle = runCardTitle,
		runCardBody = runCardBody,
		runCardFirstClear = runCardFirstClear,
		runCardRetry = runCardRetry,
		runCardClose = runCardClose,
		browseModal = browseModal,
		browseTitle = browseTitle,
		browseClose = browseClose,
		browseScroll = browseScroll,
		browseLayout = browseLayout,
		findStartPadForUser = findStartPadForUser,
		teleportToStartPad = teleportToStartPad,
		retryLastRun = retryLastRun,
		refreshLaneBrowser = refreshLaneBrowser,
		showEndOfRunCard = showEndOfRunCard,
	}

	local function refreshHudLayout()
		local ow = clampBannerWidth(oresPillDesired)
		oresPill.Size = UDim2.fromOffset(ow, 22)
		mutatedPill.Size = UDim2.fromOffset(clampBannerWidth(if IS_TOUCH then 340 else 300), 24)
		local pw = clampBannerWidth(520)
		publishBanner.Size = UDim2.fromOffset(pw, publishBanner.Size.Y.Offset)
		publishBanner.Position = UDim2.new(0.5, -math.floor(pw / 2), 0, STACK_PROMO_Y)
		local bw = clampBannerWidth(520)
		offlineBanner.Size = UDim2.fromOffset(bw, offlineBanner.Size.Y.Offset)
		offlineBanner.Position = UDim2.new(0.5, -math.floor(bw / 2), 0, STACK_OFFLINE_Y)
		local brW = clampBannerWidth(420, 24)
		local brH = math.min(420, math.max(280, math.floor(viewportSize().Y * 0.62)))
		browseModal.Size = UDim2.fromOffset(brW, brH)
		browseModal.Position = UDim2.new(0.5, -math.floor(brW / 2), 0.5, -math.floor(brH / 2))
	end
	local cam = workspace.CurrentCamera
	if cam then
		cam:GetPropertyChangedSignal("ViewportSize"):Connect(refreshHudLayout)
	end
	workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
		local c = workspace.CurrentCamera
		if c then
			c:GetPropertyChangedSignal("ViewportSize"):Connect(refreshHudLayout)
			refreshHudLayout()
		end
	end)
end

return createObbyHud
