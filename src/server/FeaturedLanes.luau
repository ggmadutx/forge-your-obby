--!strict
-- Featured / daily showcase presets + lane hologram billboards (title, stats, PB, like).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameConfig = require(ReplicatedStorage.Shared.GameConfig)

local FeaturedLanes = {}

FeaturedLanes.Presets = {
	{
		Name = "Bronze Starter",
		Difficulty = "Easy",
		Segments = {
			{ Type = "Stone" },
			{ Type = "Bounce" },
			{ Type = "SpeedStrip" },
			{ Type = "Ledge" }, -- tier-1 only — safe FTUE template
		},
	},
	{
		Name = "Ember Gauntlet",
		Difficulty = "Medium",
		Segments = {
			{ Type = "SweeperBeam" },
			{ Type = "CollapsingMagma" },
			{ Type = "WindUpdraft" },
			{ Type = "GlacierSlalom" },
			{ Type = "Gate" },
			{ Type = "Ledge" },
		},
	},
	{
		Name = "Verified Nightmare",
		Difficulty = "Hard",
		Segments = {
			{ Type = "SweeperBeam" },
			{ Type = "CollapsingMagma" },
			{ Type = "IllusionSplitBridge" },
			{ Type = "GravityInverter" },
			{ Type = "WindUpdraft" },
		},
	},
	-- Sprint 02A showcase aspiration (display-only on empty lanes)
	{
		Name = "Forge Masterwork",
		Difficulty = "Showcase",
		Segments = {
			{ Type = "StoneBlock" },
			{ Type = "HeavyPushGate" },
			{ Type = "SpeedStrip" },
			{ Type = "BouncePad" },
			{ Type = "HighLedge" },
			{ Type = "DashGap" },
			{ Type = "SweeperBeam" },
			{ Type = "WindUpdraft" },
			{ Type = "CollapsingMagma" },
			{ Type = "GlacierSlalom" },
		},
	},
}

local function verifiedBadgeImage(): string
	local hud = if type(GameConfig.Assets) == "table" then GameConfig.Assets.Hud else nil
	local id = if type(hud) == "table" then hud.VerifiedArchitectBadge else nil
	if type(GameConfig.IsLiveAssetId) == "function" and GameConfig.IsLiveAssetId(id) then
		return id :: string
	end
	return ""
end

local function ensureVerifiedBadge(bg: Instance, visible: boolean)
	local badge = bg:FindFirstChild("VerifiedBadge") :: ImageLabel?
	if visible then
		if not badge then
			badge = Instance.new("ImageLabel")
			badge.Name = "VerifiedBadge"
			badge.Size = UDim2.fromOffset(24, 24)
			badge.Position = UDim2.new(1, -30, 0, 8)
			badge.BackgroundTransparency = 1
			badge.ScaleType = Enum.ScaleType.Fit
			badge.Image = verifiedBadgeImage()
			badge.Parent = bg
		end
		local img = verifiedBadgeImage()
		if img ~= "" then
			badge.Image = img
		end
		badge.Visible = img ~= ""
	elseif badge then
		badge.Visible = false
	end
end

-- Hint only — clickable Like is a client PlayerGui Billboard (Workspace BillboardGui buttons don't get input).
local function ensureLikeHint(bg: Instance, ownerUserId: number?, layoutOrder: number)
	local existing = bg:FindFirstChild("HoloLikeBtn")
	if existing then
		existing:Destroy()
	end
	local hint = bg:FindFirstChild("HoloLikeHint") :: TextLabel?
	if not hint then
		hint = Instance.new("TextLabel")
		hint.Name = "HoloLikeHint"
		hint.Size = UDim2.new(1, 0, 0, 18)
		hint.BackgroundTransparency = 1
		hint.Font = Enum.Font.GothamMedium
		hint.TextSize = 12
		hint.TextColor3 = Color3.fromRGB(160, 200, 170)
		hint.TextXAlignment = Enum.TextXAlignment.Left
		hint.Parent = bg
	end
	hint.LayoutOrder = layoutOrder
	hint.Text = if ownerUserId and ownerUserId > 0 then "Visit · race their pad · ♥ Like / [G]" else ""
	hint.Visible = ownerUserId ~= nil and ownerUserId > 0
end

function FeaturedLanes.EnsureHologram(
	anchorPart: BasePart,
	titleText: string,
	fails: number,
	clears: number,
	verifiedBestTime: number?,
	opts: {
		CourseVerified: boolean?,
		OwnerUserId: number?,
		Difficulty: string?,
		Likes: number?,
	}?
): TextLabel
	local safeFails = math.max(0, math.floor(tonumber(fails) or 0))
	local safeClears = math.max(0, math.floor(tonumber(clears) or 0))
	local rate = if (safeFails + safeClears) > 0 then math.floor((safeClears / (safeFails + safeClears)) * 100) else 0
	local likes = if opts then math.max(0, math.floor(tonumber(opts.Likes) or 0)) else 0
	local statsText = ("%d Fails  ·  %d Clears (%d%%)\n%d♥ likes"):format(safeFails, safeClears, rate, likes)
	local vbt = tonumber(verifiedBestTime)
	local pbText = if vbt and vbt > 0 then ("BEAT THIS PB: %.2fs — touch green pad"):format(vbt) else "No Verified PB yet — set one!"
	local hasPb = true -- always show challenge line so lanes feel runnable
	local courseVerified = if opts then opts.CourseVerified == true else false
	local difficulty = if opts and type(opts.Difficulty) == "string" and opts.Difficulty ~= "" then opts.Difficulty else nil
	local displayTitle = if difficulty then ("[%s] %s"):format(difficulty, titleText) else titleText
	local ownerUserId = if opts then tonumber(opts.OwnerUserId) else nil
	local showLike = ownerUserId ~= nil and ownerUserId > 0

	local guiHeight = 96
	if hasPb then
		guiHeight += 22
	end
	if showLike then
		guiHeight += 22
	end

	-- Kill WorldBuilder ZoneBanner if any leftover clones still sit on this pad
	local zoneBanner = anchorPart:FindFirstChild("ZoneBanner")
	if zoneBanner then
		zoneBanner:Destroy()
	end

	local existingGui = anchorPart:FindFirstChild("LaneStatsHolo") :: BillboardGui?
	if existingGui then
		existingGui.Size = UDim2.fromOffset(260, guiHeight)
		existingGui.StudsOffset = Vector3.new(0, 5.6, 0)
		local titleLbl = existingGui:FindFirstChild("TitleLabel", true) :: TextLabel?
		if titleLbl then
			titleLbl.Text = displayTitle
		end
		local lbl = existingGui:FindFirstChild("StatsLabel", true) :: TextLabel?
		if lbl then
			lbl.Text = statsText
		end
		local pbLbl = existingGui:FindFirstChild("VerifiedPbLabel", true) :: TextLabel?
		local bgFrame = existingGui:FindFirstChild("Frame") or existingGui
		if hasPb then
			if not pbLbl then
				pbLbl = Instance.new("TextLabel")
				pbLbl.Name = "VerifiedPbLabel"
				pbLbl.BackgroundTransparency = 1
				pbLbl.Font = Enum.Font.GothamBold
				pbLbl.TextSize = 13
				pbLbl.TextColor3 = Color3.fromRGB(130, 235, 165)
				pbLbl.TextXAlignment = Enum.TextXAlignment.Left
				pbLbl.Size = UDim2.new(1, 0, 0, 18)
				pbLbl.Parent = bgFrame
			end
			pbLbl.Text = pbText
			pbLbl.TextColor3 = Color3.fromRGB(110, 245, 170)
			pbLbl.Visible = true
			pbLbl.LayoutOrder = 3
		elseif pbLbl then
			pbLbl.Visible = false
		end
		ensureVerifiedBadge(bgFrame, courseVerified)
		ensureLikeHint(bgFrame, if showLike then ownerUserId else nil, 4)
		existingGui:SetAttribute("OwnerUserId", if showLike then ownerUserId else 0)
		if lbl then
			return lbl
		end
	end

	local gui = Instance.new("BillboardGui")
	gui.Name = "LaneStatsHolo"
	gui.Size = UDim2.fromOffset(260, guiHeight)
	gui.StudsOffset = Vector3.new(0, 5.6, 0)
	gui.AlwaysOnTop = false
	gui.MaxDistance = 70
	gui.Active = true
	gui:SetAttribute("OwnerUserId", if showLike then ownerUserId else 0)
	gui.Parent = anchorPart

	local bg = Instance.new("Frame")
	bg.Name = "Frame"
	bg.Size = UDim2.fromScale(1, 1)
	bg.BackgroundColor3 = Color3.fromRGB(16, 20, 30)
	bg.BackgroundTransparency = 0.08
	bg.BorderSizePixel = 0
	bg.Parent = gui

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 10)
	corner.Parent = bg

	local stroke = Instance.new("UIStroke")
	stroke.Color = if courseVerified then Color3.fromRGB(130, 235, 165) else Color3.fromRGB(255, 196, 54)
	stroke.Thickness = if courseVerified then 2 else 1.5
	stroke.Parent = bg

	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0, 8)
	pad.PaddingBottom = UDim.new(0, 8)
	pad.PaddingLeft = UDim.new(0, 10)
	pad.PaddingRight = UDim.new(0, 10)
	pad.Parent = bg

	local list = Instance.new("UIListLayout")
	list.FillDirection = Enum.FillDirection.Vertical
	list.HorizontalAlignment = Enum.HorizontalAlignment.Left
	list.VerticalAlignment = Enum.VerticalAlignment.Top
	list.Padding = UDim.new(0, 4)
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Parent = bg

	local title = Instance.new("TextLabel")
	title.Name = "TitleLabel"
	title.Size = UDim2.new(1, -28, 0, 20)
	title.BackgroundTransparency = 1
	title.Font = Enum.Font.GothamBlack
	title.TextSize = 15
	title.TextTruncate = Enum.TextTruncate.AtEnd
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.TextColor3 = Color3.fromRGB(255, 255, 255)
	title.Text = displayTitle
	title.LayoutOrder = 1
	title.Parent = bg

	local stats = Instance.new("TextLabel")
	stats.Name = "StatsLabel"
	stats.Size = UDim2.new(1, 0, 0, 34)
	stats.BackgroundTransparency = 1
	stats.Font = Enum.Font.GothamMedium
	stats.TextSize = 12
	stats.TextWrapped = true
	stats.TextXAlignment = Enum.TextXAlignment.Left
	stats.TextYAlignment = Enum.TextYAlignment.Top
	stats.TextColor3 = Color3.fromRGB(255, 170, 150)
	stats.Text = statsText
	stats.LayoutOrder = 2
	stats.Parent = bg

	local pb = Instance.new("TextLabel")
	pb.Name = "VerifiedPbLabel"
	pb.Size = UDim2.new(1, 0, 0, 18)
	pb.BackgroundTransparency = 1
	pb.Font = Enum.Font.GothamBold
	pb.TextSize = 13
	pb.TextXAlignment = Enum.TextXAlignment.Left
	pb.TextColor3 = Color3.fromRGB(110, 245, 170)
	pb.Text = pbText
	pb.Visible = hasPb
	pb.LayoutOrder = 3
	pb.Parent = bg

	ensureVerifiedBadge(bg, courseVerified)
	ensureLikeHint(bg, if showLike then ownerUserId else nil, 4)

	return stats
end

return FeaturedLanes
