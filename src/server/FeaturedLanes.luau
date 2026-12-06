--!strict
-- Provides fallback showcase lanes for empty slots and live Fail/Clear holograms.

local FeaturedLanes = {}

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

function FeaturedLanes.EnsureHologram(anchorPart: BasePart, titleText: string, fails: number, clears: number): TextLabel
	local safeFails = math.max(0, math.floor(tonumber(fails) or 0))
	local safeClears = math.max(0, math.floor(tonumber(clears) or 0))
	local rate = if (safeFails + safeClears) > 0 then math.floor((safeClears / (safeFails + safeClears)) * 100) else 0
	local statsText = ("%d Fails  |  %d Clears (%d%%)"):format(safeFails, safeClears, rate)

	local existingGui = anchorPart:FindFirstChild("LaneStatsHolo") :: BillboardGui?
	if existingGui then
		local titleLbl = existingGui:FindFirstChild("TitleLabel") :: TextLabel?
		if titleLbl then
			titleLbl.Text = titleText
		end
		local lbl = existingGui:FindFirstChild("StatsLabel") :: TextLabel?
		if lbl then
			lbl.Text = statsText
			return lbl
		end
	end

	local gui = Instance.new("BillboardGui")
	gui.Name = "LaneStatsHolo"
	gui.Size = UDim2.fromOffset(260, 56)
	gui.StudsOffset = Vector3.new(0, 6.5, 0)
	gui.MaxDistance = 130
	gui.Parent = anchorPart

	local bg = Instance.new("Frame")
	bg.Size = UDim2.fromScale(1, 1)
	bg.BackgroundColor3 = Color3.fromRGB(16, 20, 30)
	bg.BackgroundTransparency = 0.15
	bg.BorderSizePixel = 0
	bg.Parent = gui

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 10)
	corner.Parent = bg

	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(255, 196, 54)
	stroke.Thickness = 1.5
	stroke.Parent = bg

	local title = Instance.new("TextLabel")
	title.Name = "TitleLabel"
	title.Size = UDim2.new(1, -10, 0.45, 0)
	title.Position = UDim2.fromOffset(5, 3)
	title.BackgroundTransparency = 1
	title.Font = Enum.Font.GothamBold
	title.TextScaled = true
	title.TextColor3 = Color3.fromRGB(255, 255, 255)
	title.Text = titleText
	title.Parent = bg

	local stats = Instance.new("TextLabel")
	stats.Name = "StatsLabel"
	stats.Size = UDim2.new(1, -10, 0.45, 0)
	stats.Position = UDim2.fromOffset(5, 27)
	stats.BackgroundTransparency = 1
	stats.Font = Enum.Font.GothamMedium
	stats.TextScaled = true
	stats.TextColor3 = Color3.fromRGB(255, 138, 120)
	stats.Text = statsText
	stats.Parent = bg

	return stats
end

return FeaturedLanes
