--!strict
-- Dock wiring / merchant / shout (split for Luau 200-local limit)
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local CollectionService = game:GetService("CollectionService")
local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local PieceSpecs = require(ReplicatedStorage.Shared.PieceSpecs)
local LanePath = require(ReplicatedStorage.Shared.LanePath)

local function wireObbySmartDock(ctx: any, W: any): any
	local player = ctx.player
	local playerGui = ctx.playerGui
	local IS_TOUCH = ctx.IS_TOUCH
	local TOUCH_ONLY = ctx.TOUCH_ONLY
	local keyLabel = ctx.keyLabel
	local formatCost = ctx.formatCost
	local formatPieceCost = ctx.formatPieceCost
	local formatEquipCost = ctx.formatEquipCost
	local placeFunc = ctx.placeFunc
	local clearFunc = ctx.clearFunc
	local likeFunc = ctx.likeFunc
	local buyUpgradeFunc = ctx.buyUpgradeFunc
	local rebirthFunc = ctx.rebirthFunc
	local applyTemplateFunc = ctx.applyTemplateFunc
	local buyMerchantFunc = ctx.buyMerchantFunc
	local giftPieceFunc = ctx.giftPieceFunc
	local craftFunc = ctx.craftFunc
	local trainEvent = ctx.trainEvent
	local equipTrailFunc = ctx.equipTrailFunc
	local serverAnnounce = ctx.serverAnnounce
	local clientMetric = ctx.clientMetric
	local ORE_SHORT = ctx.ORE_SHORT
	local ORE_ORDER = ctx.ORE_ORDER
	local screenGui = ctx.screenGui
	local HUD_BELOW_TOP = ctx.HUD_BELOW_TOP
	local styleCard = ctx.styleCard
	local makeActionBtn = ctx.makeActionBtn
	local showToast = ctx.showToast
	local shopToggleBtn = ctx.shopToggleBtn
	local selectedTurn = ctx.selectedTurn
	local makeTopStat = ctx.makeTopStat
	local topRowSecondary = ctx.topRowSecondary

	-- Remotes / HUD helpers live on ctx; copy onto W so dock action handlers can use W.*
	W.buyUpgradeFunc = buyUpgradeFunc
	W.rebirthFunc = rebirthFunc
	W.applyTemplateFunc = applyTemplateFunc
	W.buyMerchantFunc = buyMerchantFunc
	W.giftPieceFunc = giftPieceFunc
	W.equipTrailFunc = equipTrailFunc
	W.serverAnnounce = serverAnnounce
	W.clientMetric = clientMetric
	W.makeTopStat = makeTopStat
	W.topRowSecondary = topRowSecondary

	local shoutBanner = Instance.new("Frame")
	shoutBanner.Name = "ServerShoutBanner"
	-- Align with Hud STACK_STATUS_Y (~202) so FTUE/guide stays clear above
	local shoutY = (tonumber(ctx.HUD_BELOW_TOP) or 140) + 62
	shoutBanner.Size = UDim2.fromOffset(560, 44)
	shoutBanner.Position = UDim2.new(0.5, -280, 0, shoutY)
	W.styleCard(shoutBanner, Color3.fromRGB(255, 120, 80), 10)
	shoutBanner.Visible = false
	shoutBanner.Parent = W.screenGui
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
	if serverAnnounce then
		serverAnnounce.OnClientEvent:Connect(function(kind: any, message: any)
			-- Phase 5: chaos buys are social moments (same banner as bounty shouts)
			if kind ~= "BountyShout" and kind ~= "ChaosShout" then
				return
			end
			shoutToken += 1
			local myTok = shoutToken
			local text = tostring(message or if kind == "ChaosShout" then "CHAOS!" else "BOUNTY BEAT!")
			shoutLabel.Text = text
			shoutBanner.Visible = true
			local toastColor = if kind == "ChaosShout"
				then Color3.fromRGB(195, 130, 255)
				else Color3.fromRGB(255, 220, 75)
			W.showToast(text, toastColor)
			task.delay(5.5, function()
				if myTok == shoutToken then
					shoutBanner.Visible = false
				end
			end)
		end)
	end

	local weeklyPill: TextLabel? = nil
	if typeof(makeTopStat) == "function" and topRowSecondary then
		weeklyPill = makeTopStat(topRowSecondary, "WeeklyPill", 180, Color3.fromRGB(210, 180, 255), "WEEKLY OPS")
		weeklyPill.Visible = false
	end
	local function refreshWeeklyPill()
		if not weeklyPill then
			return
		end
		local ftueStep = math.max(0, math.floor(tonumber(W.player:GetAttribute("FtueStep")) or 0))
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
		Quarry = "QUARRY — mine Fe/Ti/Obs for gym + early pieces",
		Gym = "GYM — craft, train, unlock abilities (not free at spawn)",
		Plaza = "LANE — build what you earned, race visitors' courses",
	}
	local lastZoneBannerAt = 0
	
	local function merchantUnlocked(): boolean
		local moments = if type(GameConfig.FirstMoments) == "table" then GameConfig.FirstMoments else nil
		local minFtue = if moments then math.max(0, math.floor(tonumber(moments.MerchantMinFtueStep) or 5)) else 5
		local ftueStep = math.max(0, math.floor(tonumber(W.player:GetAttribute("FtueStep")) or 0))
		return ftueStep >= minFtue
	end

	local function applyDockContext(zone: string, announce: boolean?)
		local prevZone = W.currentZone
		W.currentZone = zone
		W.setVisibleMany(W.quarryWidgets, false)
		W.setVisibleMany(W.gymWidgets, false)
		W.setVisibleMany(W.buildWidgets, false)
		W.setVisibleMany(W.abilityWidgets, false)
		W.setVisibleMany(W.laneWidgets, false)
		W.tabStrip.Visible = zone == "Plaza"
		-- Phase 3: Lane tab (2x Ring / merchant flex) stays mid-game
		local midGame = merchantUnlocked()
		W.btnTabLane.Visible = midGame
		if not midGame and W.plazaTab == "Lane" then
			W.paintTab("Build")
		end
	
		if zone == "Quarry" then
			W.zoneLabel.Text = "EMBER QUARRY"
			W.zoneLabel.TextColor3 = Color3.fromRGB(255, 170, 95)
			W.setVisibleMany(W.quarryWidgets, true)
		elseif zone == "Gym" then
			W.zoneLabel.Text = "IRON FORGE GYM"
			W.zoneLabel.TextColor3 = Color3.fromRGB(255, 145, 110)
			W.setVisibleMany(W.gymWidgets, true)
		else
			W.zoneLabel.Text = "OBBY LANE / PLAZA"
			W.zoneLabel.TextColor3 = Color3.fromRGB(150, 215, 255)
			if W.plazaTab == "Abilities" then
				W.setVisibleMany(W.abilityWidgets, true)
			elseif W.plazaTab == "Lane" and midGame then
				W.setVisibleMany(W.laneWidgets, true)
			else
				W.setVisibleMany(W.buildWidgets, true)
				-- First session: keep advanced catalog tucked away until FTUE finishes
				if not midGame then
					W.advancedScroll.Visible = false
				end
			end
		end
	
		if announce == true and zone ~= prevZone then
			-- Phase 4: zone swap peels the dock open so quarry/gym/lane actions are one tap away
			if W.dockCollapsed == true and typeof(W.setDockCollapsed) == "function" then
				W.setDockCollapsed(false)
			end
			local now = os.clock()
			if (now - lastZoneBannerAt) >= 1.25 then
				lastZoneBannerAt = now
				local msg = ZONE_BANNER[zone]
				if msg then
					W.showToast(msg, Color3.fromRGB(170, 220, 255))
				end
			end
			pcall(function()
				W.clientMetric:FireServer("DockZone", zone)
			end)
		end
	end
	
	W.btnTabBuild.MouseButton1Click:Connect(function()
		W.paintTab("Build")
		applyDockContext(W.currentZone)
	end)
	W.btnTabAbilities.MouseButton1Click:Connect(function()
		W.paintTab("Abilities")
		applyDockContext(W.currentZone)
	end)
	W.btnTabLane.MouseButton1Click:Connect(function()
		W.paintTab("Lane")
		applyDockContext(W.currentZone)
	end)
	W.paintTab("Build")
	applyDockContext("Plaza")
	W.player:GetAttributeChangedSignal("FtueStep"):Connect(function()
		refreshWeeklyPill()
		applyDockContext(W.currentZone)
		-- refreshMerchantDisplay is assigned later; defer so mid-game unlock paints stock
		task.defer(function()
			local refresh = (W :: any).refreshMerchantDisplay
			if typeof(refresh) == "function" then
				refresh()
			end
		end)
	end)
	
	local gymTrainCfg = if type(GameConfig.GymTraining) == "table" then GameConfig.GymTraining else nil
	local HOLD_TRAIN_DOCK = gymTrainCfg == nil or gymTrainCfg.HoldRepeatEnabled ~= false
	local dockHoldEquip: string? = nil
	local dockHoldLast = 0
	local DOCK_HOLD_INTERVAL = if gymTrainCfg then (tonumber(gymTrainCfg.RepCooldown) or 0.4) else 0.4
	
	local function fireTrainIfOwned(equipName: string, missingMsg: string)
		local attr = "Equip_" .. equipName
		if W.player:GetAttribute(attr) == true then
			W.trainEvent:FireServer(equipName)
			return true
		end
		W.showToast(missingMsg, Color3.fromRGB(255, 185, 95))
		return false
	end
	
	local function doTrainUpper()
		if W.player:GetAttribute("Equip_AnvilDumbbells") == true then
			W.trainEvent:FireServer("AnvilDumbbells")
		else
			local ok, msg = W.craftFunc:InvokeServer("AnvilDumbbells")
			W.showToast(tostring(msg), if ok then Color3.fromRGB(125, 240, 165) else Color3.fromRGB(255, 120, 120))
		end
	end
	local function doTrainLower()
		fireTrainIfOwned("PistonSquatRack", "Craft the Squat Rack first!")
	end
	local function doTrainCardio()
		fireTrainIfOwned("TurbineTreadmill", "Craft the Treadmill first!")
	end
	local function doCraftSquat()
		local ok, msg = W.craftFunc:InvokeServer("PistonSquatRack")
		W.showToast(tostring(msg), if ok then Color3.fromRGB(125, 240, 165) else Color3.fromRGB(255, 120, 120))
	end
	local function doCraftTread()
		local ok, msg = W.craftFunc:InvokeServer("TurbineTreadmill")
		W.showToast(tostring(msg), if ok then Color3.fromRGB(125, 240, 165) else Color3.fromRGB(255, 120, 120))
	end
	
	local function bindHoldTrain(btn: GuiButton, equipName: string, onTapMissingCraft: (() -> ())?)
		if not HOLD_TRAIN_DOCK then
			btn.MouseButton1Click:Connect(function()
				if W.player:GetAttribute("Equip_" .. equipName) == true then
					W.trainEvent:FireServer(equipName)
				elseif onTapMissingCraft then
					onTapMissingCraft()
				end
			end)
			return
		end
		btn.MouseButton1Down:Connect(function()
			if W.player:GetAttribute("Equip_" .. equipName) ~= true then
				if onTapMissingCraft then
					onTapMissingCraft()
				end
				return
			end
			dockHoldEquip = equipName
			dockHoldLast = os.clock()
			W.trainEvent:FireServer(equipName)
		end)
		btn.MouseButton1Up:Connect(function()
			if dockHoldEquip == equipName then
				dockHoldEquip = nil
			end
		end)
		btn.MouseLeave:Connect(function()
			if dockHoldEquip == equipName then
				dockHoldEquip = nil
			end
		end)
	end
	
	local function doCraftCore()
		local ok, msg = W.craftFunc:InvokeServer("CoreCrucible")
		W.showToast(tostring(msg), if ok then Color3.fromRGB(125, 240, 165) else Color3.fromRGB(255, 120, 120))
	end
	
	bindHoldTrain(W.btnTrainUpper, "AnvilDumbbells", doTrainUpper)
	bindHoldTrain(W.btnTrainLower, "PistonSquatRack", function()
		W.showToast("Craft the Squat Rack first!", Color3.fromRGB(255, 185, 95))
	end)
	bindHoldTrain(W.btnTrainCardio, "TurbineTreadmill", function()
		W.showToast("Craft the Treadmill first!", Color3.fromRGB(255, 185, 95))
	end)
	bindHoldTrain(W.btnTrainCore, "CoreCrucible", function()
		W.showToast("Craft the Core Crucible first!", Color3.fromRGB(255, 185, 95))
	end)
	W.btnCraftSquat.MouseButton1Click:Connect(doCraftSquat)
	W.btnCraftTread.MouseButton1Click:Connect(doCraftTread)
	W.btnCraftCore.MouseButton1Click:Connect(doCraftCore)
	
	if HOLD_TRAIN_DOCK then
		RunService.Heartbeat:Connect(function()
			if not dockHoldEquip then
				return
			end
			local now = os.clock()
			if (now - dockHoldLast) >= DOCK_HOLD_INTERVAL then
				dockHoldLast = now
				W.trainEvent:FireServer(dockHoldEquip)
			end
		end)
	end
	
	W.btnPreview.MouseButton1Click:Connect(function()
		W.buildPreviewMode = not W.buildPreviewMode
		if not W.buildPreviewMode then
			W.btnPreview.Text = "Preview Off"
			W.btnPreview.BackgroundColor3 = Color3.fromRGB(70, 88, 120)
			if not W.previewPieceType then
				W.destroyGhost()
			else
				-- keep last piece selected but only show when hovering; still update if selected
				W.updateGhostPreview()
			end
		else
			W.btnPreview.Text = "Preview On"
			W.btnPreview.BackgroundColor3 = Color3.fromRGB(60, 140, 95)
			if not W.previewPieceType then
				W.previewPieceType = "StoneBlock"
			end
			W.updateGhostPreview()
		end
	end)
	
	local function bindBuildHover(btn: TextButton, pieceType: string)
		btn.MouseEnter:Connect(function()
			W.setPreviewPiece(pieceType)
		end)
		btn.MouseButton1Click:Connect(function()
			W.setPreviewPiece(pieceType)
			W.tryPlace(pieceType)
		end)
	end
	
	bindBuildHover(W.b1, "StoneBlock")
	bindBuildHover(W.b2, "HeavyPushGate")
	bindBuildHover(W.b3, "HighLedge")
	bindBuildHover(W.b4, "DashGap")
	bindBuildHover(W.b5, "BouncePad")
	bindBuildHover(W.b6, "SpeedStrip")
	bindBuildHover(W.b7, "GoldenTrophyRing")
	for _, advBtn in ipairs(W.advancedBuildBtns) do
		local pieceId = W.advancedPieceByBtn[advBtn]
		if pieceId then
			bindBuildHover(advBtn, pieceId)
		end
	end
	
	W.bClear.MouseButton1Click:Connect(function()
		local ok, msg = W.clearFunc:InvokeServer()
		W.showToast(tostring(msg), if ok then Color3.fromRGB(255, 210, 120) else Color3.fromRGB(255, 120, 120))
		W.previewPieceType = nil
		W.buildPreviewMode = false
		W.btnPreview.Text = "Preview Off"
		W.btnPreview.BackgroundColor3 = Color3.fromRGB(70, 88, 120)
		W.destroyGhost()
	end)
	
	W.btnLike.MouseButton1Click:Connect(function()
		local visitOwnerId = ctx.lastVisitedOwnerId
		if not visitOwnerId then
			W.showToast("Run another player's obby first to upvote it!", Color3.fromRGB(255, 185, 95))
			return
		end
		local ok, msg = W.likeFunc:InvokeServer(visitOwnerId)
		W.showToast(tostring(msg), if ok then Color3.fromRGB(125, 240, 165) else Color3.fromRGB(255, 120, 120))
	end)
	
	local function refreshSmartDockLabels()
		local pTier = tonumber(W.player:GetAttribute("Upgrade_PickaxeTier")) or 1
		local upper = tonumber(W.player:GetAttribute("Stat_Upper")) or 5
		W.quarryPickLbl.Text = ("Pickaxe T%d | Up %d"):format(pTier, upper)
		W.quarryVeinLbl.Text = W.nearestVeinRequirement()
	
		local hasSq = W.player:GetAttribute("Equip_PistonSquatRack") == true
		local hasTm = W.player:GetAttribute("Equip_TurbineTreadmill") == true
		local hasDb = W.player:GetAttribute("Equip_AnvilDumbbells") == true
		local hasCore = W.player:GetAttribute("Equip_CoreCrucible") == true
	
		W.btnTrainUpper.Text = if hasDb then W.keyLabel("2", "Hold Upper") else W.keyLabel("2", ("Craft U (%s)"):format(W.formatEquipCost("AnvilDumbbells")))
		W.btnTrainLower.Text = W.keyLabel("4", "Hold Lower")
		W.btnTrainCardio.Text = W.keyLabel("6", "Hold Cardio")
		W.btnTrainCore.Text = W.keyLabel("8", "Hold Core")
		W.btnCraftSquat.Text = if hasSq
			then W.keyLabel("3", "Squat ✓")
			else W.keyLabel("3", ("Squat (%s)"):format(W.formatEquipCost("PistonSquatRack")))
		W.btnCraftTread.Text = if hasTm
			then W.keyLabel("5", "Tread ✓")
			else W.keyLabel("5", ("Tread (%s)"):format(W.formatEquipCost("TurbineTreadmill")))
		W.btnCraftCore.Text = if hasCore
			then W.keyLabel("7", "Core ✓")
			else W.keyLabel("7", ("Core (%s)"):format(W.formatEquipCost("CoreCrucible")))
	
		local function paintStarter(btn: TextButton, hotkey: string, short: string, pieceId: string, readyColor: Color3)
			local ok, reason = W.canPreviewPlace(pieceId)
			if ok then
				btn.Text = W.keyLabel(hotkey, ("%s (%s)"):format(short, W.formatPieceCost(pieceId)))
				btn.BackgroundColor3 = readyColor
				btn.TextColor3 = Color3.fromRGB(235, 240, 250)
			else
				-- Phase 3: star soft-gates so mat/ability locks read at a glance
				local lock = tostring(reason or "Locked")
				btn.Text = W.keyLabel(hotkey, if string.sub(lock, 1, 1) == "★" then ("%s · %s"):format(short, lock) else ("★ %s · %s"):format(short, lock))
				btn.BackgroundColor3 = Color3.fromRGB(42, 46, 56)
				btn.TextColor3 = Color3.fromRGB(190, 195, 210)
			end
		end
		paintStarter(W.b1, "Z", "Stone", "StoneBlock", Color3.fromRGB(42, 48, 62))
		-- Sprint 02B: highlight Iron Gate when Heavy Push unlock makes it the next construction beat
		local gateReadyColor = if W.player:GetAttribute("Ability_HeavyPush") == true
			then Color3.fromRGB(55, 120, 170)
			else Color3.fromRGB(42, 48, 62)
		paintStarter(W.b2, "X", "IronGate", "HeavyPushGate", gateReadyColor)
		paintStarter(W.b3, "C", "Ledge", "HighLedge", Color3.fromRGB(42, 48, 62))
		paintStarter(W.b4, "V", "DashGap", "DashGap", Color3.fromRGB(42, 48, 62))
		paintStarter(W.b5, "N", "Bounce", "BouncePad", Color3.fromRGB(58, 42, 74))
		paintStarter(W.b6, "M", "Speed", "SpeedStrip", Color3.fromRGB(68, 56, 36))
		local ringOk, ringReason = W.canPreviewPlace("GoldenTrophyRing")
		if ringOk then
			W.b7.Text = ("2x Ring (%s)"):format(W.formatPieceCost("GoldenTrophyRing"))
		else
			local lock = tostring(ringReason or "Locked")
			W.b7.Text = if string.sub(lock, 1, 1) == "★" then ("2x Ring · %s"):format(lock) else ("★ 2x Ring · %s"):format(lock)
		end
		W.b7.BackgroundColor3 = if ringOk then Color3.fromRGB(78, 66, 32) else Color3.fromRGB(48, 44, 40)
		W.b7.TextColor3 = if ringOk then Color3.fromRGB(235, 240, 250) else Color3.fromRGB(190, 195, 210)
	
		for _, advBtn in ipairs(W.advancedBuildBtns) do
			local pieceId = W.advancedPieceByBtn[advBtn]
			if pieceId then
				local short = pieceId
				local baseColor = Color3.fromRGB(90, 100, 120)
				for _, info in ipairs(W.ADVANCED_BUILD) do
					if info.Id == pieceId then
						short = info.Short
						baseColor = info.Color
						break
					end
				end
				local ok, reason = W.canPreviewPlace(pieceId)
				if ok then
					advBtn.Text = ("%s (%s)"):format(short, W.formatPieceCost(pieceId))
					advBtn.BackgroundColor3 = baseColor
					advBtn.TextColor3 = Color3.fromRGB(20, 24, 32)
				else
					local lock = tostring(reason or "Locked")
					advBtn.Text = if string.sub(lock, 1, 1) == "★"
						then ("%s · %s"):format(short, lock)
						else ("★ %s · %s"):format(short, lock)
					advBtn.BackgroundColor3 = Color3.fromRGB(42, 46, 56)
					advBtn.TextColor3 = Color3.fromRGB(190, 195, 210)
				end
			end
		end
	
		W.updateGhostPreview()
	end
	
	-- Zone polling + ghost refresh
	local zonePollAccum = 0
	RunService.Heartbeat:Connect(function(dt)
		zonePollAccum += dt
		if zonePollAccum < 0.2 then
			if W.buildPreviewMode or W.previewPieceType then
				W.updateGhostPreview()
			end
			return
		end
		zonePollAccum = 0
		if W.dockCollapsed then
			return
		end
		local zone = W.getPlayerZone()
		if zone ~= W.currentZone then
			applyDockContext(zone, true)
		elseif zone == "Quarry" then
			W.quarryVeinLbl.Text = W.nearestVeinRequirement()
		end
		if zone ~= "Plaza" or W.plazaTab ~= "Build" then
			-- leaving build context cleans ghost unless preview mode + still near lane
			if zone ~= "Plaza" then
				W.destroyGhost()
			else
				W.updateGhostPreview()
			end
		else
			W.updateGhostPreview()
		end
	end)
	
	-- 6. Toggleable Trophy Shop, 5-Min Merchant, Trails, Rebirth & Gift Modal ([B])
	local shopScrim = Instance.new("TextButton")
	shopScrim.Name = "ForgeShopScrim"
	shopScrim.Size = UDim2.fromScale(1, 1)
	shopScrim.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	shopScrim.BackgroundTransparency = 0.35
	shopScrim.BorderSizePixel = 0
	shopScrim.Text = ""
	shopScrim.AutoButtonColor = false
	shopScrim.Visible = false
	shopScrim.ZIndex = 50
	shopScrim.Modal = false
	shopScrim.Parent = W.screenGui
	
	local shopModal = Instance.new("Frame")
	shopModal.Name = "ForgeShopModal"
	local function shopModalSize(): (number, number)
		local cam = workspace.CurrentCamera
		local vw = if cam then cam.ViewportSize.X else 1280
		local vh = if cam then cam.ViewportSize.Y else 720
		local w = math.max(300, math.min(680, math.floor(vw - 24)))
		local h = math.max(280, math.min(420, math.floor(vh - (if W.IS_TOUCH then 160 else 80))))
		return w, h
	end
	local function layoutShopModal()
		local sw, sh = shopModalSize()
		shopModal.Size = UDim2.fromOffset(sw, sh)
		shopModal.Position = UDim2.new(0.5, -math.floor(sw / 2), 0.5, -math.floor(sh / 2))
	end
	layoutShopModal()
	W.styleCard(shopModal, Color3.fromRGB(255, 200, 65), 12)
	shopModal.BackgroundColor3 = Color3.fromRGB(22, 28, 40)
	shopModal.BackgroundTransparency = 0.02
	shopModal.Visible = false
	shopModal.Active = true
	shopModal.ZIndex = 51
	shopModal.Parent = W.screenGui
	do
		local cam = workspace.CurrentCamera
		if cam then
			cam:GetPropertyChangedSignal("ViewportSize"):Connect(layoutShopModal)
		end
		workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
			local c = workspace.CurrentCamera
			if c then
				c:GetPropertyChangedSignal("ViewportSize"):Connect(layoutShopModal)
				layoutShopModal()
			end
		end)
	end

	local function raiseShopChild(gui: GuiObject)
		gui.ZIndex = 52
	end

	local shopScroll = Instance.new("ScrollingFrame")
	shopScroll.Name = "ShopScroll"
	shopScroll.Size = UDim2.new(1, -8, 1, -48)
	shopScroll.Position = UDim2.fromOffset(4, 44)
	shopScroll.BackgroundTransparency = 1
	shopScroll.BorderSizePixel = 0
	shopScroll.ScrollBarThickness = if W.IS_TOUCH then 8 else 6
	shopScroll.ScrollingDirection = Enum.ScrollingDirection.Y
	shopScroll.CanvasSize = UDim2.fromOffset(0, 420)
	shopScroll.ZIndex = 52
	shopScroll.Parent = shopModal
	
	local shopHeader = Instance.new("TextLabel")
	shopHeader.Size = UDim2.new(1, -24, 0, 32)
	shopHeader.Position = UDim2.fromOffset(12, 8)
	shopHeader.BackgroundTransparency = 1
	shopHeader.Font = Enum.Font.GothamBlack
	shopHeader.TextSize = if W.IS_TOUCH then 13 else 15
	shopHeader.TextWrapped = true
	shopHeader.TextColor3 = Color3.fromRGB(255, 215, 70)
	shopHeader.TextXAlignment = Enum.TextXAlignment.Left
	shopHeader.Text = "FORGE UPGRADES, 5-MIN MERCHANT, TRAILS & REBIRTH"
	shopHeader.ZIndex = 52
	shopHeader.Parent = shopModal
	
	local closeShopBtn = W.makeActionBtn(shopModal, UDim2.fromOffset(if W.IS_TOUCH then 88 else 70, if W.IS_TOUCH then 44 else 26), UDim2.new(1, if W.IS_TOUCH then -100 else -82, 0, 10), W.keyLabel("B", "CLOSE"), Color3.fromRGB(160, 55, 55), Color3.fromRGB(255, 240, 240))
	raiseShopChild(closeShopBtn)
	closeShopBtn.MouseButton1Click:Connect(function()
		W.setTrophyShopOpen(false)
	end)
	shopScrim.MouseButton1Click:Connect(function()
		W.setTrophyShopOpen(false)
	end)
	W.shopToggleBtn.MouseButton1Click:Connect(function()
		W.setTrophyShopOpen(not shopModal.Visible)
	end)
	
	-- Left Column: Permanent Trophy Upgrades + Rebirth (brighter than modal so labels read)
	local shopBtnBg = Color3.fromRGB(58, 78, 112)
	local shopBtnText = Color3.fromRGB(245, 250, 255)
	local touchBtnH = if W.IS_TOUCH then 44 else 34
	local upgPickaxeBtn = W.makeActionBtn(shopScroll, UDim2.fromOffset(310, touchBtnH), UDim2.fromOffset(10, 8), "Upgrade Pickaxe", shopBtnBg, shopBtnText)
	local upgGymBtn = W.makeActionBtn(shopScroll, UDim2.fromOffset(310, touchBtnH), UDim2.fromOffset(10, 8 + (touchBtnH + 6)), "Upgrade Gym Amplifier", shopBtnBg, shopBtnText)
	local upgCapBtn = W.makeActionBtn(shopScroll, UDim2.fromOffset(310, touchBtnH), UDim2.fromOffset(10, 8 + (touchBtnH + 6) * 2), "Upgrade Architect Max Pieces", shopBtnBg, shopBtnText)
	raiseShopChild(upgPickaxeBtn)
	raiseShopChild(upgGymBtn)
	raiseShopChild(upgCapBtn)
	local rebirthReq = math.max(1, math.floor(tonumber(GameConfig.Rebirth.RequiredTotalStats) or 180))
	local rebirthBtn = W.makeActionBtn(
		shopScroll,
		UDim2.fromOffset(310, math.max(38, touchBtnH)),
		UDim2.fromOffset(10, 8 + (touchBtnH + 6) * 3),
		("REBIRTH (Req: %d Total Stats)"):format(rebirthReq),
		Color3.fromRGB(145, 65, 195),
		Color3.fromRGB(250, 240, 255)
	)
	raiseShopChild(rebirthBtn)
	
	upgPickaxeBtn.MouseButton1Click:Connect(function()
		local ok, msg = W.buyUpgradeFunc:InvokeServer("PickaxeTier")
		W.showToast(tostring(msg), if ok then Color3.fromRGB(125, 240, 165) else Color3.fromRGB(255, 120, 120))
	end)
	upgGymBtn.MouseButton1Click:Connect(function()
		local ok, msg = W.buyUpgradeFunc:InvokeServer("GymTier")
		W.showToast(tostring(msg), if ok then Color3.fromRGB(125, 240, 165) else Color3.fromRGB(255, 120, 120))
	end)
	upgCapBtn.MouseButton1Click:Connect(function()
		local ok, msg = W.buyUpgradeFunc:InvokeServer("ObbyCapTier")
		W.showToast(tostring(msg), if ok then Color3.fromRGB(125, 240, 165) else Color3.fromRGB(255, 120, 120))
	end)
	rebirthBtn.MouseButton1Click:Connect(function()
		local ok, msg = W.rebirthFunc:InvokeServer()
		W.showToast(tostring(msg), if ok then Color3.fromRGB(220, 145, 255) else Color3.fromRGB(255, 120, 120))
	end)
	
	-- Trails Row
	local trailEmberBtn = W.makeActionBtn(shopScroll, UDim2.fromOffset(100, touchBtnH), UDim2.fromOffset(10, 200), "Ember (5 T)", Color3.fromRGB(160, 78, 42), shopBtnText)
	local trailBlueBtn = W.makeActionBtn(shopScroll, UDim2.fromOffset(100, touchBtnH), UDim2.fromOffset(115, 200), "Cyber (12 T)", Color3.fromRGB(42, 110, 160), shopBtnText)
	local trailGoldBtn = W.makeActionBtn(shopScroll, UDim2.fromOffset(100, touchBtnH), UDim2.fromOffset(220, 200), "Gold (30 T)", Color3.fromRGB(160, 130, 40), shopBtnText)
	raiseShopChild(trailEmberBtn)
	raiseShopChild(trailBlueBtn)
	raiseShopChild(trailGoldBtn)
	
	trailEmberBtn.MouseButton1Click:Connect(function()
		local ok, msg = W.equipTrailFunc:InvokeServer("Ember")
		W.showToast(tostring(msg), if ok then Color3.fromRGB(255, 165, 85) else Color3.fromRGB(255, 120, 120))
	end)
	trailBlueBtn.MouseButton1Click:Connect(function()
		local ok, msg = W.equipTrailFunc:InvokeServer("CyberBlue")
		W.showToast(tostring(msg), if ok then Color3.fromRGB(95, 215, 255) else Color3.fromRGB(255, 120, 120))
	end)
	trailGoldBtn.MouseButton1Click:Connect(function()
		local ok, msg = W.equipTrailFunc:InvokeServer("ChampionGold")
		W.showToast(tostring(msg), if ok then Color3.fromRGB(255, 220, 75) else Color3.fromRGB(255, 120, 120))
	end)
	
	-- Gift Blueprint picker (cycle target + owned blueprint, then send)
	local giftTargetIdx = 1
	local giftPieceIdx = 1
	local giftTargetBtn = W.makeActionBtn(shopScroll, UDim2.fromOffset(150, touchBtnH), UDim2.fromOffset(10, 254), "Target: —", Color3.fromRGB(48, 95, 78), shopBtnText)
	local giftPieceBtn = W.makeActionBtn(shopScroll, UDim2.fromOffset(150, touchBtnH), UDim2.fromOffset(166, 254), "Piece: —", Color3.fromRGB(48, 95, 78), shopBtnText)
	local giftSendBtn = W.makeActionBtn(shopScroll, UDim2.fromOffset(310, touchBtnH), UDim2.fromOffset(10, 254 + touchBtnH + 6), "Send Gift Blueprint", Color3.fromRGB(55, 140, 100), shopBtnText)
	raiseShopChild(giftTargetBtn)
	raiseShopChild(giftPieceBtn)
	raiseShopChild(giftSendBtn)
	
	local function listGiftTargets(): { Player }
		local list: { Player } = {}
		for _, p in ipairs(Players:GetPlayers()) do
			if p ~= W.player then
				table.insert(list, p)
			end
		end
		return list
	end
	
	local function listGiftablePieces(): { string }
		local list: { string } = {}
		for pieceId, def in pairs(GameConfig.ObbyPieces) do
			if type(pieceId) == "string" and type(def) == "table" and def.Unbuyable ~= true then
				local qty = math.max(0, math.floor(tonumber(W.player:GetAttribute("Blueprint_" .. pieceId)) or 0))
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
			local qty = math.max(0, math.floor(tonumber(W.player:GetAttribute("Blueprint_" .. pieceId)) or 0))
			giftPieceBtn.Text = ("Piece: %s x%d"):format(pieceId, qty)
		end
	end
	
	giftTargetBtn.MouseButton1Click:Connect(function()
		local targets = listGiftTargets()
		if #targets == 0 then
			W.showToast("No other players in server to gift!", Color3.fromRGB(255, 140, 140))
			refreshGiftPickerLabels()
			return
		end
		giftTargetIdx = (giftTargetIdx % #targets) + 1
		refreshGiftPickerLabels()
	end)
	
	giftPieceBtn.MouseButton1Click:Connect(function()
		local pieces = listGiftablePieces()
		if #pieces == 0 then
			W.showToast("Buy a merchant blueprint first to gift.", Color3.fromRGB(255, 140, 140))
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
			W.showToast("No other players in server to gift!", Color3.fromRGB(255, 140, 140))
			return
		end
		if #pieces == 0 then
			W.showToast("No owned blueprints to gift.", Color3.fromRGB(255, 140, 140))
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
		local ok, msg = W.giftPieceFunc:InvokeServer(targetPlr.UserId, pieceId)
		W.showToast(tostring(msg), if ok then Color3.fromRGB(125, 240, 165) else Color3.fromRGB(255, 120, 120))
		refreshGiftPickerLabels()
	end)
	
	refreshGiftPickerLabels()
	Players.PlayerAdded:Connect(function()
		task.defer(refreshGiftPickerLabels)
	end)
	Players.PlayerRemoving:Connect(function()
		task.defer(refreshGiftPickerLabels)
	end)
	W.player.AttributeChanged:Connect(function(attrName: string)
		if string.sub(attrName, 1, 10) == "Blueprint_" then
			refreshGiftPickerLabels()
			refreshSmartDockLabels()
		elseif string.sub(attrName, 1, 8) == "Mastery_" then
			refreshSmartDockLabels()
		end
	end)
	
	-- Right Column (or stacked below on narrow): 5-Minute Rotating Forge Merchant Stock
	local merchantHeader = Instance.new("TextLabel")
	merchantHeader.Size = UDim2.fromOffset(326, 26)
	merchantHeader.Position = UDim2.fromOffset(340, 8)
	merchantHeader.BackgroundTransparency = 1
	merchantHeader.Font = Enum.Font.GothamBlack
	merchantHeader.TextSize = 12
	merchantHeader.TextWrapped = true
	merchantHeader.TextColor3 = Color3.fromRGB(115, 225, 255)
	merchantHeader.TextXAlignment = Enum.TextXAlignment.Left
	merchantHeader.ZIndex = 52
	merchantHeader.Parent = shopScroll
	
	local merchBtns: { TextButton } = {}
	local merchBtnH = if W.IS_TOUCH then 44 else 42
	for idx = 1, 3 do
		local mBtn = W.makeActionBtn(
			shopScroll,
			UDim2.fromOffset(326, merchBtnH),
			UDim2.fromOffset(340, 40 + (idx - 1) * (merchBtnH + 8)),
			"Merchant Slot " .. idx,
			shopBtnBg,
			shopBtnText
		)
		mBtn.TextWrapped = true
		raiseShopChild(mBtn)
		table.insert(merchBtns, mBtn)
	end

	local function layoutShopColumns()
		local sw = math.max(280, math.floor(shopModal.AbsoluteSize.X))
		if sw < 8 then
			local sizedW, _ = shopModalSize()
			sw = sizedW
		end
		local stacked = sw < 640
		local colW = if stacked then math.max(260, sw - 36) else 310
		local merchW = if stacked then colW else 326
		local merchX = if stacked then 10 else 340
		local leftBottom = 254 + touchBtnH + 6 + touchBtnH + 12
		local merchY = if stacked then leftBottom else 8

		upgPickaxeBtn.Size = UDim2.fromOffset(colW, touchBtnH)
		upgGymBtn.Size = UDim2.fromOffset(colW, touchBtnH)
		upgCapBtn.Size = UDim2.fromOffset(colW, touchBtnH)
		rebirthBtn.Size = UDim2.fromOffset(colW, math.max(38, touchBtnH))
		giftTargetBtn.Size = UDim2.fromOffset(math.floor(colW / 2) - 4, touchBtnH)
		giftPieceBtn.Size = UDim2.fromOffset(math.floor(colW / 2) - 4, touchBtnH)
		giftPieceBtn.Position = UDim2.fromOffset(10 + math.floor(colW / 2) + 4, 254)
		giftSendBtn.Size = UDim2.fromOffset(colW, touchBtnH)

		merchantHeader.Size = UDim2.fromOffset(merchW, 26)
		merchantHeader.Position = UDim2.fromOffset(merchX, merchY)
		for idx, mBtn in ipairs(merchBtns) do
			mBtn.Size = UDim2.fromOffset(merchW, merchBtnH)
			mBtn.Position = UDim2.fromOffset(merchX, merchY + 32 + (idx - 1) * (merchBtnH + 8))
		end
		local canvasH = merchY + 32 + 3 * (merchBtnH + 8) + 24
		shopScroll.CanvasSize = UDim2.fromOffset(0, canvasH)
	end
	layoutShopColumns()
	shopModal:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		layoutShopColumns()
	end)

	for _, child in ipairs(shopModal:GetDescendants()) do
		if child:IsA("GuiObject") then
			child.ZIndex = math.max(child.ZIndex, 52)
		end
	end
	
	local activeMerchIds: { string } = {}
	for idx, mBtn in ipairs(merchBtns) do
		mBtn.MouseButton1Click:Connect(function()
			local id = activeMerchIds[idx]
			if not id then
				return
			end
			local ok, msg = W.buyMerchantFunc:InvokeServer(id)
			W.showToast(tostring(msg), if ok then Color3.fromRGB(115, 235, 255) else Color3.fromRGB(255, 120, 120))
		end)
	end
	
	local function refreshMerchantDisplay()
		-- Phase 3: merchant is mid-game flex — no FTUE noise
		if not merchantUnlocked() then
			merchantHeader.Text = "FORGE MERCHANT — unlocks after Heavy Push"
			for idx = 1, 3 do
				activeMerchIds[idx] = nil
				merchBtns[idx].Text = if idx == 1 then "Train Anvil → unlock Iron Gate first" else "—"
				merchBtns[idx].BackgroundColor3 = Color3.fromRGB(48, 44, 40)
				merchBtns[idx].TextColor3 = Color3.fromRGB(190, 195, 210)
			end
			return
		end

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
					merchBtns[idx].BackgroundColor3 = shopBtnBg
					merchBtns[idx].TextColor3 = shopBtnText
				end
			end
		end
	end
	
	-- HUD Refresh Loop
	
	ctx.destroyGhost = W.destroyGhost
	ctx.updateGhostPreview = W.updateGhostPreview
	if type(W.getSelectedTurn) == "function" then
		ctx.getSelectedTurn = W.getSelectedTurn
		ctx.setSelectedTurn = W.setSelectedTurn
	end

	-- Preserve DockUi metatable so preview/zone mutables stay live
	local out: any = W
	out.shoutBanner = shoutBanner
	out.refreshSmartDockLabels = refreshSmartDockLabels
	out.applyDockContext = applyDockContext
	out.shopModal = shopModal
	out.upgPickaxeBtn = upgPickaxeBtn
	out.upgGymBtn = upgGymBtn
	out.upgCapBtn = upgCapBtn
	out.rebirthBtn = rebirthBtn
	out.refreshMerchantDisplay = refreshMerchantDisplay
	out.destroyGhost = W.destroyGhost
	out.updateGhostPreview = W.updateGhostPreview
	out.getSelectedTurn = W.getSelectedTurn
	out.cycleTurn = W.cycleTurn
	return out
end

return wireObbySmartDock
