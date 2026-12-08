--!strict
-- Provides fallback showcase lanes for empty slots and live Fail/Clear holograms.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameConfig = require(ReplicatedStorage.Shared.GameConfig)

local FeaturedLanes = {}

local function verifiedBadgeImage(): string
	local assets = GameConfig.Assets
	local hud = if type(assets) == "table" then assets.Hud else nil
	local id = if type(hud) == "table" then hud.VerifiedArchitectBadge else nil
	if GameConfig.IsLiveAssetId(id) then
		return id :: string
	end
	return ""
end

FeaturedLanes.Presets = {
	{
		Name = "Bronze Starter Run",
		Difficulty = "Easy",
		Segments = {
			{ Type = "Stone" },
			{ Type = "Bounce" },
			{ Type = "ConveyorBridge" },
			{ Type = "DashGap" },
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
}

local function ensureVerifiedBadge(bg: Instance, visible: boolean)
	local badge = bg:FindFirstChild("VerifiedBadge") :: ImageLabel?
	if visible then
		if not badge then
			badge = Instance.new("ImageLabel")
			badge.Name = "VerifiedBadge"
			badge.Size = UDim2.fromOffset(22, 22)
			badge.Position = UDim2.new(1, -26, 0, 4)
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

local function ensureLikeButton(bg: Instance, ownerUserId: number?)
	local btn = bg:FindFirstChild("HoloLikeBtn") :: TextButton?
	if not btn then
		btn = Instance.new("TextButton")
		btn.Name = "HoloLikeBtn"
		btn.Size = UDim2.fromOffset(56, 22)
		btn.Position = UDim2.new(0, 5, 1, -26)
		btn.BackgroundColor3 = Color3.fromRGB(68, 135, 95)
		btn.Font = Enum.Font.GothamBold
		btn.TextSize = 11
		btn.TextColor3 = Color3.fromRGB(255, 255, 255)
		btn.Text = "♥ LIKE"
		btn.AutoButtonColor = true
		btn.Parent = bg
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(0, 6)
		c.Parent = btn
	end
	if ownerUserId then
		btn:SetAttribute("OwnerUserId", ownerUserId)
	end
	btn.Visible = ownerUserId ~= nil and ownerUserId > 0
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
	local statsText = ("%d Fails  |  %d Clears (%d%%)  |  %d♥"):format(safeFails, safeClears, rate, likes)
	local vbt = tonumber(verifiedBestTime)
	local pbText = if vbt and vbt > 0 then ("Verified PB: %.2fs"):format(vbt) else ""
	local hasPb = pbText ~= ""
	local courseVerified = if opts then opts.CourseVerified == true else false
	local difficulty = if opts and type(opts.Difficulty) == "string" and opts.Difficulty ~= "" then opts.Difficulty else nil
	local displayTitle = if difficulty then ("[%s] %s"):format(difficulty, titleText) else titleText
	local ownerUserId = if opts then tonumber(opts.OwnerUserId) else nil
	local showLike = ownerUserId ~= nil and ownerUserId > 0
	local guiHeight = 48
	if hasPb then
		guiHeight += 18
	end
	if showLike then
		guiHeight += 26
	end

	local existingGui = anchorPart:FindFirstChild("LaneStatsHolo") :: BillboardGui?
	if existingGui then
		existingGui.Size = UDim2.fromOffset(240, guiHeight)
		local titleLbl = existingGui:FindFirstChild("TitleLabel", true) :: TextLabel?
		if titleLbl then
			titleLbl.Text = displayTitle
			titleLbl.Size = UDim2.new(1, -34, 0, 16)
		end
		local lbl = existingGui:FindFirstChild("StatsLabel", true) :: TextLabel?
		if lbl then
			lbl.Text = statsText
			lbl.Position = UDim2.fromOffset(5, 22)
			lbl.Size = UDim2.new(1, -10, 0, 16)
		end
		local pbLbl = existingGui:FindFirstChild("VerifiedPbLabel", true) :: TextLabel?
		local bgFrame = existingGui:FindFirstChild("Frame") or existingGui
		if hasPb then
			if not pbLbl then
				pbLbl = Instance.new("TextLabel")
				pbLbl.Name = "VerifiedPbLabel"
				pbLbl.BackgroundTransparency = 1
				pbLbl.Font = Enum.Font.GothamBold
				pbLbl.TextScaled = true
				pbLbl.TextColor3 = Color3.fromRGB(130, 235, 165)
				pbLbl.Parent = bgFrame
			end
			pbLbl.Size = UDim2.new(1, -10, 0, 16)
			pbLbl.Position = UDim2.fromOffset(5, 40)
			pbLbl.Text = pbText
			pbLbl.Visible = true
		elseif pbLbl then
			pbLbl.Visible = false
		end
		ensureVerifiedBadge(bgFrame, courseVerified)
		ensureLikeButton(bgFrame, if showLike then ownerUserId else nil)
		if lbl then
			return lbl
		end
	end

	local gui = Instance.new("BillboardGui")
	gui.Name = "LaneStatsHolo"
	gui.Size = UDim2.fromOffset(240, guiHeight)
	gui.StudsOffset = Vector3.new(0, 4.2, 0)
	gui.AlwaysOnTop = false
	gui.MaxDistance = 55
	gui.Active = true
	gui.Parent = anchorPart

	local bg = Instance.new("Frame")
	bg.Name = "Frame"
	bg.Size = UDim2.fromScale(1, 1)
	bg.BackgroundColor3 = Color3.fromRGB(16, 20, 30)
	bg.BackgroundTransparency = 0.15
	bg.BorderSizePixel = 0
	bg.Parent = gui

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 10)
	corner.Parent = bg

	local stroke = Instance.new("UIStroke")
	stroke.Color = if courseVerified then Color3.fromRGB(130, 235, 165) else Color3.fromRGB(255, 196, 54)
	stroke.Thickness = if courseVerified then 2 else 1.5
	stroke.Parent = bg

	local title = Instance.new("TextLabel")
	title.Name = "TitleLabel"
	title.Size = UDim2.new(1, -34, 0, 16)
	title.Position = UDim2.fromOffset(5, 3)
	title.BackgroundTransparency = 1
	title.Font = Enum.Font.GothamBold
	title.TextScaled = true
	title.TextColor3 = Color3.fromRGB(255, 255, 255)
	title.Text = displayTitle
	title.Parent = bg

	local stats = Instance.new("TextLabel")
	stats.Name = "StatsLabel"
	stats.Size = UDim2.new(1, -10, 0, 16)
	stats.Position = UDim2.fromOffset(5, 22)
	stats.BackgroundTransparency = 1
	stats.Font = Enum.Font.GothamMedium
	stats.TextScaled = true
	stats.TextColor3 = Color3.fromRGB(255, 138, 120)
	stats.Text = statsText
	stats.Parent = bg

	local pb = Instance.new("TextLabel")
	pb.Name = "VerifiedPbLabel"
	pb.Size = UDim2.new(1, -10, 0, 16)
	pb.Position = UDim2.fromOffset(5, 40)
	pb.BackgroundTransparency = 1
	pb.Font = Enum.Font.GothamBold
	pb.TextScaled = true
	pb.TextColor3 = Color3.fromRGB(130, 235, 165)
	pb.Text = pbText
	pb.Visible = hasPb
	pb.Parent = bg

	ensureVerifiedBadge(bg, courseVerified)
	ensureLikeButton(bg, if showLike then ownerUserId else nil)

	return stats
end

return FeaturedLanes
