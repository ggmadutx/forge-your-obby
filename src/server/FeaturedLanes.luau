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

function FeaturedLanes.EnsureHologram(
	anchorPart: BasePart,
	titleText: string,
	fails: number,
	clears: number,
	verifiedBestTime: number?
): TextLabel
	local safeFails = math.max(0, math.floor(tonumber(fails) or 0))
	local safeClears = math.max(0, math.floor(tonumber(clears) or 0))
	local rate = if (safeFails + safeClears) > 0 then math.floor((safeClears / (safeFails + safeClears)) * 100) else 0
	local statsText = ("%d Fails  |  %d Clears (%d%%)"):format(safeFails, safeClears, rate)
	local vbt = tonumber(verifiedBestTime)
	local pbText = if vbt and vbt > 0 then ("Verified PB: %.2fs"):format(vbt) else ""
	local hasPb = pbText ~= ""
	local guiHeight = if hasPb then 66 else 48

	local existingGui = anchorPart:FindFirstChild("LaneStatsHolo") :: BillboardGui?
	if existingGui then
		existingGui.Size = UDim2.fromOffset(220, guiHeight)
		local titleLbl = existingGui:FindFirstChild("TitleLabel", true) :: TextLabel?
		if titleLbl then
			titleLbl.Text = titleText
			titleLbl.Size = UDim2.new(1, -10, if hasPb then 0.3 else 0.45, 0)
		end
		local lbl = existingGui:FindFirstChild("StatsLabel", true) :: TextLabel?
		if lbl then
			lbl.Text = statsText
			lbl.Position = UDim2.fromOffset(5, if hasPb then 22 else 27)
			lbl.Size = UDim2.new(1, -10, if hasPb then 0.3 else 0.45, 0)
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
			pbLbl.Size = UDim2.new(1, -10, 0.28, 0)
			pbLbl.Position = UDim2.fromOffset(5, 42)
			pbLbl.Text = pbText
			pbLbl.Visible = true
		elseif pbLbl then
			pbLbl.Visible = false
		end
		if lbl then
			return lbl
		end
	end

	local gui = Instance.new("BillboardGui")
	gui.Name = "LaneStatsHolo"
	gui.Size = UDim2.fromOffset(220, guiHeight)
	gui.StudsOffset = Vector3.new(0, 4.2, 0)
	gui.AlwaysOnTop = false
	gui.MaxDistance = 55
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
	stroke.Color = Color3.fromRGB(255, 196, 54)
	stroke.Thickness = 1.5
	stroke.Parent = bg

	local title = Instance.new("TextLabel")
	title.Name = "TitleLabel"
	title.Size = UDim2.new(1, -10, if hasPb then 0.3 else 0.45, 0)
	title.Position = UDim2.fromOffset(5, 3)
	title.BackgroundTransparency = 1
	title.Font = Enum.Font.GothamBold
	title.TextScaled = true
	title.TextColor3 = Color3.fromRGB(255, 255, 255)
	title.Text = titleText
	title.Parent = bg

	local stats = Instance.new("TextLabel")
	stats.Name = "StatsLabel"
	stats.Size = UDim2.new(1, -10, if hasPb then 0.3 else 0.45, 0)
	stats.Position = UDim2.fromOffset(5, if hasPb then 22 else 27)
	stats.BackgroundTransparency = 1
	stats.Font = Enum.Font.GothamMedium
	stats.TextScaled = true
	stats.TextColor3 = Color3.fromRGB(255, 138, 120)
	stats.Text = statsText
	stats.Parent = bg

	local pb = Instance.new("TextLabel")
	pb.Name = "VerifiedPbLabel"
	pb.Size = UDim2.new(1, -10, 0.28, 0)
	pb.Position = UDim2.fromOffset(5, 42)
	pb.BackgroundTransparency = 1
	pb.Font = Enum.Font.GothamBold
	pb.TextScaled = true
	pb.TextColor3 = Color3.fromRGB(130, 235, 165)
	pb.Text = pbText
	pb.Visible = hasPb
	pb.Parent = bg

	return stats
end

return FeaturedLanes
