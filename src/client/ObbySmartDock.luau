--!strict
-- Smart dock assembly: widgets module + ghost/zone/holo behavior (200-local safe).
local CollectionService = game:GetService("CollectionService")
local GameConfig = require(game:GetService("ReplicatedStorage").Shared.GameConfig)
local LanePath = require(game:GetService("ReplicatedStorage").Shared.LanePath)
local createObbySmartDockWidgets = require(script.Parent.ObbySmartDockWidgets)

local function createObbySmartDockUi(ctx: any): any
	local W = createObbySmartDockWidgets(ctx)
	local S = W.state

	local function canPreviewPlace(pieceType: string): (boolean, string)
		local reason = GameConfig.GetPlaceLockReason(pieceType, {
			ObbyCount = tonumber(W.player:GetAttribute("ObbyCount")) or 0,
			MaxObbyPieces = tonumber(W.player:GetAttribute("MaxObbyPieces")) or 20,
			ObbyCapTier = tonumber(W.player:GetAttribute("Upgrade_ObbyCapTier")) or 1,
			Rebirths = tonumber(W.player:GetAttribute("Rebirths")) or 0,
			HasAbility = function(abilityName: string): boolean
				return W.player:GetAttribute("Ability_" .. abilityName) == true
			end,
			HasMastery = function(pieceId: string): boolean
				return W.player:GetAttribute("Mastery_" .. pieceId) == true
			end,
			BlueprintCount = function(pieceId: string): number
				return math.max(0, math.floor(tonumber(W.player:GetAttribute("Blueprint_" .. pieceId)) or 0))
			end,
			MaterialCount = function(oreName: string): number
				return math.max(0, math.floor(tonumber(W.player:GetAttribute("Ore_" .. oreName)) or 0))
			end,
		})
		if reason then
			return false, reason
		end
		return true, ""
	end

	local function tryPlace(pieceType: string)
		S.previewPieceType = pieceType
		S.buildPreviewMode = true
		W.btnPreview.Text = "Preview On"
		W.btnPreview.BackgroundColor3 = Color3.fromRGB(60, 140, 95)
		local canPlace, lockReason = canPreviewPlace(pieceType)
		if not canPlace then
			W.showToast(lockReason, Color3.fromRGB(255, 185, 95))
			S.updateGhostPreview()
			return
		end
		local t0 = os.clock()
		local ok, msg = W.placeFunc:InvokeServer(pieceType, S.selectedTurn)
		local rttMs = math.max(0, math.floor((os.clock() - t0) * 1000))
		if W.clientMetric then
			pcall(function()
				W.clientMetric:FireServer("PlacementRoundTripMs", rttMs)
			end)
		end
		W.showToast(tostring(msg), if ok then Color3.fromRGB(130, 240, 165) else Color3.fromRGB(255, 120, 120))
		S.updateGhostPreview()
	end

	S.destroyGhost = function()
		if S.ghostBillboard then
			S.ghostBillboard:Destroy()
			S.ghostBillboard = nil
			S.ghostReqLabel = nil
		end
		if S.ghostPart then
			S.ghostPart:Destroy()
			S.ghostPart = nil
		end
	end

	local function getOwnStartPad(): BasePart?
		local root = workspace:FindFirstChild("PlayerObbies")
		local folder = root and root:FindFirstChild("Obby_" .. tostring(W.player.UserId))
		local pad = folder and folder:FindFirstChild("StartPad")
		if pad and pad:IsA("BasePart") then
			return pad
		end
		return nil
	end

	local function isNearOwnLane(): boolean
		local pad = getOwnStartPad()
		local char = W.player.Character
		local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not pad or not hrp then
			return false
		end
		return (hrp.Position - pad.Position).Magnitude <= 90
	end

	S.updateGhostPreview = function()
		if S.dockCollapsed or ctx.activeRunStart ~= nil or (not S.buildPreviewMode and S.previewPieceType == nil) then
			S.destroyGhost()
			return
		end
		local pieceType = S.previewPieceType
		if not pieceType or not isNearOwnLane() then
			S.destroyGhost()
			return
		end
		local spec = W.GHOST_SPECS[pieceType]
		local pad = getOwnStartPad()
		if not spec or not pad then
			S.destroyGhost()
			return
		end
		local tipX = tonumber(W.player:GetAttribute("LaneTipX"))
		local tipY = tonumber(W.player:GetAttribute("LaneTipY"))
		local tipZ = tonumber(W.player:GetAttribute("LaneTipZ"))
		local facingAttr = tostring(W.player:GetAttribute("LaneFacing") or "")
		local tip = if tipX and tipY and tipZ then Vector3.new(tipX, tipY, tipZ) else pad.Position
		local facing = if facingAttr == "N" or facingAttr == "E" or facingAttr == "S" or facingAttr == "W"
			then facingAttr
			else LanePath.DefaultFacing()
		local turn = LanePath.NormalizeTurn(tostring(S.selectedTurn or "Forward"))
		local nextTip, nextFacing = LanePath.Step(tip, facing :: any, turn)
		local inPlot = LanePath.IsTipInPlot(pad.Position, nextTip)
		local ok, missing = canPreviewPlace(pieceType)
		if not inPlot then
			ok = false
			missing = "Outside plot"
		end
		local color = if ok then W.GHOST_OK else W.GHOST_BAD

		if not S.ghostPart then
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
			S.ghostPart = part

			local bb = Instance.new("BillboardGui")
			bb.Name = "GhostReq"
			bb.Size = UDim2.fromOffset(180, 40)
			bb.StudsOffset = Vector3.new(0, spec.Size.Y * 0.5 + 2, 0)
			bb.AlwaysOnTop = true
			bb.MaxDistance = 55
			bb.Parent = part
			S.ghostBillboard = bb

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
			S.ghostReqLabel = lbl
		end

		local part = S.ghostPart :: BasePart
		part.Size = spec.Size
		part.CFrame = LanePath.PieceWorldCFrame(nextTip, nextFacing :: any, pieceType)
		part.Color = color
		part.Transparency = 0.55

		if S.ghostBillboard then
			S.ghostBillboard.StudsOffset = Vector3.new(0, spec.Size.Y * 0.5 + 2, 0)
		end
		if S.ghostReqLabel then
			local def = GameConfig.ObbyPieces[pieceType]
			local label = if def and type(def.Label) == "string" then def.Label else pieceType
			if ok then
				S.ghostReqLabel.Text = ("%s · %s · Ready"):format(label, turn)
				S.ghostReqLabel.TextColor3 = Color3.fromRGB(180, 255, 210)
				S.ghostReqLabel.Visible = S.buildPreviewMode
			else
				S.ghostReqLabel.Text = ("%s · %s · %s"):format(label, turn, missing)
				S.ghostReqLabel.TextColor3 = Color3.fromRGB(255, 200, 200)
				S.ghostReqLabel.Visible = true
			end
		end
	end

	W.destroyGhost = S.destroyGhost
	W.updateGhostPreview = S.updateGhostPreview

	local function setPreviewPiece(pieceType: string)
		S.previewPieceType = pieceType
		S.buildPreviewMode = true
		W.btnPreview.Text = "Preview On"
		W.btnPreview.BackgroundColor3 = Color3.fromRGB(60, 140, 95)
		S.updateGhostPreview()
	end

	local function getPlayerZone(): string
		local char = W.player.Character
		local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not hrp then
			return "Plaza"
		end
		local p = hrp.Position
		if math.abs(p.X - W.QUARRY_CENTER.X) <= W.ZONE_HALF and math.abs(p.Z - W.QUARRY_CENTER.Z) <= W.ZONE_HALF then
			return "Quarry"
		end
		if math.abs(p.X - W.GYM_CENTER.X) <= W.ZONE_HALF and math.abs(p.Z - W.GYM_CENTER.Z) <= W.ZONE_HALF then
			return "Gym"
		end
		return "Plaza"
	end

	local function nearestVeinRequirement(): string
		local char = W.player.Character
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
					local upper = tonumber(W.player:GetAttribute("Stat_Upper")) or 5
					local tag = if upper >= minUpper then "OK" else "LOCKED"
					bestText = ("Vein %s · Up≥%d [%s]"):format(if oreType ~= "" then oreType else "?", minUpper, tag)
				end
			end
		end
		return bestText
	end

	local function setDockCollapsed(collapsed: boolean)
		S.dockCollapsed = collapsed
		W.dock.Visible = not collapsed
		W.showDockPill.Visible = collapsed
		W.collapseBtn.Text = if collapsed then "Show Controls" else "Hide Dock"
		if collapsed then
			S.destroyGhost()
		else
			S.updateGhostPreview()
		end
	end

	W.collapseBtn.MouseButton1Click:Connect(function()
		setDockCollapsed(true)
	end)
	W.showDockPill.MouseButton1Click:Connect(function()
		setDockCollapsed(false)
	end)

	-- Start collapsed so the world is the hero; Show Controls pill restores the dock
	task.defer(function()
		setDockCollapsed(true)
		if typeof(W.showToast) == "function" then
			W.showToast("Controls hidden — tap Show Controls when you need the dock", Color3.fromRGB(170, 210, 255))
		end
	end)

	local function paintTab(active: string)
		S.plazaTab = active
		W.btnTabBuild.BackgroundColor3 = if active == "Build" then Color3.fromRGB(55, 72, 98) else Color3.fromRGB(42, 52, 70)
		W.btnTabAbilities.BackgroundColor3 = if active == "Abilities" then Color3.fromRGB(55, 72, 98) else Color3.fromRGB(42, 52, 70)
		W.btnTabLane.BackgroundColor3 = if active == "Lane" then Color3.fromRGB(55, 72, 98) else Color3.fromRGB(42, 52, 70)
	end

	local function setVisibleMany(list: { GuiObject }, visible: boolean)
		for _, g in ipairs(list) do
			g.Visible = visible
		end
	end

	W.quarryWidgets = { W.quarryPickLbl, W.quarryVeinLbl, W.btnForgeStock }
	W.gymWidgets = {
		W.btnTrainUpper,
		W.btnTrainLower,
		W.btnTrainCardio,
		W.btnTrainCore,
		W.btnCraftSquat,
		W.btnCraftTread,
		W.btnCraftCore,
	}
	W.buildWidgets = { W.b1, W.b2, W.b3, W.b4, W.b5, W.b6, W.advancedScroll, W.bClear, W.btnPreview, W.btnTurn }
	W.abilityWidgets = { W.btnPush, W.btnJump, W.btnDash, W.btnBrace, W.btnPound, W.btnCling }
	W.laneWidgets = { W.btnLike, W.btnBrowseLanes, W.btnTemplates, W.b7 }

	local holoLikeFolder = Instance.new("Folder")
	holoLikeFolder.Name = "LaneHoloLikeOverlays"
	holoLikeFolder.Parent = W.playerGui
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
		if ownerId <= 0 or ownerId == W.player.UserId then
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
		local btn = W.makeActionBtn(bb, UDim2.fromScale(1, 1), UDim2.fromOffset(0, 0), "♥ LIKE", Color3.fromRGB(55, 120, 85), Color3.fromRGB(230, 255, 240))
		btn.Name = "HoloLikeBtn"
		btn:SetAttribute("OwnerUserId", ownerId)
		btn.Activated:Connect(function()
			local targetId = math.max(0, math.floor(tonumber(bb:GetAttribute("OwnerUserId")) or 0))
			if targetId <= 0 or targetId == W.player.UserId then
				W.showToast("Finish another player's lane first, then like!", Color3.fromRGB(255, 185, 95))
				return
			end
			local ok, msg = W.likeFunc:InvokeServer(targetId)
			W.showToast(tostring(msg), if ok then Color3.fromRGB(125, 240, 165) else Color3.fromRGB(255, 120, 120))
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

	W.canPreviewPlace = canPreviewPlace
	W.tryPlace = tryPlace
	W.getOwnStartPad = getOwnStartPad
	W.isNearOwnLane = isNearOwnLane
	W.setPreviewPiece = setPreviewPiece
	W.getPlayerZone = getPlayerZone
	W.nearestVeinRequirement = nearestVeinRequirement
	W.setDockCollapsed = setDockCollapsed
	W.paintTab = paintTab
	W.setVisibleMany = setVisibleMany
	W.bindClientHoloLike = bindClientHoloLike
	W.scanHoloLikes = scanHoloLikes
	W.clientHoloLikes = clientHoloLikes

	W.getSelectedTurn = function(): string
		return tostring(S.selectedTurn or "Forward")
	end
	W.setSelectedTurn = function(nextTurn: string)
		S.selectedTurn = nextTurn
		ctx.selectedTurn = nextTurn
	end

	-- Clear snapshot fields from widgets return so metamethods own mutable state
	rawset(W, "previewPieceType", nil)
	rawset(W, "buildPreviewMode", nil)
	rawset(W, "dockCollapsed", nil)
	rawset(W, "currentZone", nil)
	rawset(W, "plazaTab", nil)
	rawset(W, "selectedTurn", nil)
	rawset(W, "ghostPart", nil)
	rawset(W, "ghostBillboard", nil)
	rawset(W, "ghostReqLabel", nil)

	setmetatable(W, {
		__index = function(_, key: string): any
			if key == "previewPieceType" then
				return S.previewPieceType
			elseif key == "buildPreviewMode" then
				return S.buildPreviewMode
			elseif key == "dockCollapsed" then
				return S.dockCollapsed
			elseif key == "currentZone" then
				return S.currentZone
			elseif key == "plazaTab" then
				return S.plazaTab
			elseif key == "selectedTurn" then
				return S.selectedTurn
			elseif key == "ghostPart" then
				return S.ghostPart
			elseif key == "ghostBillboard" then
				return S.ghostBillboard
			elseif key == "ghostReqLabel" then
				return S.ghostReqLabel
			end
			return nil
		end,
		__newindex = function(t, key: string, value: any)
			if key == "previewPieceType" then
				S.previewPieceType = value
			elseif key == "buildPreviewMode" then
				S.buildPreviewMode = value
			elseif key == "dockCollapsed" then
				S.dockCollapsed = value
			elseif key == "currentZone" then
				S.currentZone = value
			elseif key == "plazaTab" then
				S.plazaTab = value
			elseif key == "selectedTurn" then
				S.selectedTurn = value
				ctx.selectedTurn = value
			elseif key == "ghostPart" then
				S.ghostPart = value
			elseif key == "ghostBillboard" then
				S.ghostBillboard = value
			elseif key == "ghostReqLabel" then
				S.ghostReqLabel = value
			else
				rawset(t, key, value)
			end
		end,
	})

	ctx.destroyGhost = S.destroyGhost
	ctx.updateGhostPreview = S.updateGhostPreview
	ctx.selectedTurn = S.selectedTurn
	ctx.getSelectedTurn = W.getSelectedTurn
	ctx.setSelectedTurn = W.setSelectedTurn

	return W
end

return createObbySmartDockUi
