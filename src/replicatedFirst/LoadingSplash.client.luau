--!strict
-- Custom splash: GameLogo on forge gates that swing open into the world.

local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

ReplicatedFirst:RemoveDefaultLoadingScreen()

local player = Players.LocalPlayer or Players.PlayerAdded:Wait()
local playerGui = player:WaitForChild("PlayerGui")

local FALLBACK_LOGO = "rbxassetid://128001715643016"

local gui = Instance.new("ScreenGui")
gui.Name = "ForgeLoadingSplash"
gui.IgnoreGuiInset = true
gui.DisplayOrder = 1000
gui.ResetOnSpawn = false
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.Parent = playerGui

local root = Instance.new("Frame")
root.Name = "SplashRoot"
root.Size = UDim2.fromScale(1, 1)
root.BackgroundColor3 = Color3.fromRGB(8, 10, 14)
root.BorderSizePixel = 0
root.ClipsDescendants = true
root.Parent = gui

local function styleDoor(door: Frame, accent: Color3)
	door.BorderSizePixel = 0
	door.BackgroundColor3 = Color3.fromRGB(22, 26, 36)
	local stroke = Instance.new("UIStroke")
	stroke.Color = accent
	stroke.Thickness = 3
	stroke.Transparency = 0.15
	stroke.Parent = door

	-- Rivet / plate accents (procedural forge gate feel)
	for i = 1, 4 do
		local rivet = Instance.new("Frame")
		rivet.Name = "Rivet_" .. i
		rivet.Size = UDim2.fromOffset(10, 10)
		rivet.AnchorPoint = Vector2.new(0.5, 0.5)
		rivet.Position = UDim2.new(if door.Name == "LeftGate" then 0.88 else 0.12, 0, 0.18 + (i - 1) * 0.2, 0)
		rivet.BackgroundColor3 = accent
		rivet.BorderSizePixel = 0
		rivet.Parent = door
		local rc = Instance.new("UICorner")
		rc.CornerRadius = UDim.new(1, 0)
		rc.Parent = rivet
	end

	local brace = Instance.new("Frame")
	brace.Name = "Brace"
	brace.Size = UDim2.new(0.7, 0, 0, 6)
	brace.AnchorPoint = Vector2.new(0.5, 0.5)
	brace.Position = UDim2.new(0.5, 0, 0.5, 0)
	brace.BackgroundColor3 = accent
	brace.BackgroundTransparency = 0.35
	brace.BorderSizePixel = 0
	brace.Parent = door
end

local leftGate = Instance.new("Frame")
leftGate.Name = "LeftGate"
leftGate.Size = UDim2.new(0.52, 0, 1, 0)
leftGate.Position = UDim2.fromScale(0, 0)
leftGate.ZIndex = 2
leftGate.Parent = root
styleDoor(leftGate, Color3.fromRGB(255, 186, 70))

local rightGate = Instance.new("Frame")
rightGate.Name = "RightGate"
rightGate.Size = UDim2.new(0.52, 0, 1, 0)
rightGate.Position = UDim2.fromScale(0.48, 0)
rightGate.ZIndex = 2
rightGate.Parent = root
styleDoor(rightGate, Color3.fromRGB(255, 186, 70))

-- Center seam / latch glow
local seam = Instance.new("Frame")
seam.Name = "Seam"
seam.AnchorPoint = Vector2.new(0.5, 0.5)
seam.Position = UDim2.fromScale(0.5, 0.5)
seam.Size = UDim2.new(0, 6, 1.1, 0)
seam.BackgroundColor3 = Color3.fromRGB(255, 220, 120)
seam.BorderSizePixel = 0
seam.ZIndex = 3
seam.Parent = root
local seamGrad = Instance.new("UIGradient")
seamGrad.Transparency = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 0.85),
	NumberSequenceKeypoint.new(0.5, 0.05),
	NumberSequenceKeypoint.new(1, 0.85),
})
seamGrad.Parent = seam

local brand = Instance.new("Frame")
brand.Name = "BrandLayer"
brand.Size = UDim2.fromScale(1, 1)
brand.BackgroundTransparency = 1
brand.ZIndex = 5
brand.Parent = root

local logo = Instance.new("ImageLabel")
logo.Name = "GameLogo"
logo.AnchorPoint = Vector2.new(0.5, 0.5)
logo.Position = UDim2.new(0.5, 0, 0.40, 0)
logo.Size = UDim2.fromOffset(280, 280)
logo.BackgroundTransparency = 1
logo.ScaleType = Enum.ScaleType.Fit
logo.Image = FALLBACK_LOGO
logo.ZIndex = 6
logo.Parent = brand

local title = Instance.new("TextLabel")
title.Name = "BrandTitle"
title.AnchorPoint = Vector2.new(0.5, 0)
title.Position = UDim2.new(0.5, 0, 0.40, 148)
title.Size = UDim2.fromOffset(520, 40)
title.BackgroundTransparency = 1
title.Font = Enum.Font.GothamBlack
title.TextSize = 30
title.TextColor3 = Color3.fromRGB(255, 230, 140)
title.Text = "FORGE YOUR OBBY"
title.ZIndex = 6
title.Parent = brand

local status = Instance.new("TextLabel")
status.Name = "Status"
status.AnchorPoint = Vector2.new(0.5, 0)
status.Position = UDim2.new(0.5, 0, 0.40, 192)
status.Size = UDim2.fromOffset(400, 24)
status.BackgroundTransparency = 1
status.Font = Enum.Font.GothamBold
status.TextSize = 15
status.TextColor3 = Color3.fromRGB(200, 210, 230)
status.Text = "Loading…"
status.ZIndex = 6
status.Parent = brand

local barBg = Instance.new("Frame")
barBg.Name = "BarBg"
barBg.AnchorPoint = Vector2.new(0.5, 0)
barBg.Position = UDim2.new(0.5, 0, 0.40, 230)
barBg.Size = UDim2.fromOffset(300, 10)
barBg.BackgroundColor3 = Color3.fromRGB(36, 42, 56)
barBg.BorderSizePixel = 0
barBg.ZIndex = 6
barBg.Parent = brand
local barCorner = Instance.new("UICorner")
barCorner.CornerRadius = UDim.new(1, 0)
barCorner.Parent = barBg

local barFill = Instance.new("Frame")
barFill.Name = "BarFill"
barFill.Size = UDim2.new(0.08, 0, 1, 0)
barFill.BackgroundColor3 = Color3.fromRGB(255, 196, 70)
barFill.BorderSizePixel = 0
barFill.Parent = barBg
local fillCorner = Instance.new("UICorner")
fillCorner.CornerRadius = UDim.new(1, 0)
fillCorner.Parent = barFill

local latch = Instance.new("TextLabel")
latch.Name = "LatchHint"
latch.AnchorPoint = Vector2.new(0.5, 1)
latch.Position = UDim2.new(0.5, 0, 1, -28)
latch.Size = UDim2.fromOffset(280, 22)
latch.BackgroundTransparency = 1
latch.Font = Enum.Font.GothamBold
latch.TextSize = 13
latch.TextColor3 = Color3.fromRGB(160, 170, 190)
latch.Text = "Forge gates sealed"
latch.ZIndex = 6
latch.Parent = brand

local function resolveLogo(): string
	local shared = ReplicatedStorage:FindFirstChild("Shared")
	local mod = shared and shared:FindFirstChild("GameConfig")
	if mod and mod:IsA("ModuleScript") then
		local ok, cfg = pcall(require, mod)
		if ok and type(cfg) == "table" then
			local branding = if type(cfg.Assets) == "table" then cfg.Assets.Branding else cfg.Branding
			if type(branding) == "table" then
				local logoId = branding.GameLogo
				if type(cfg.IsLiveAssetId) == "function" and cfg.IsLiveAssetId(logoId) then
					return logoId :: string
				end
				if type(logoId) == "string" and string.find(logoId, "rbxassetid://", 1, true) == 1 then
					local num = tonumber(string.match(logoId, "%d+"))
					if num and num > 1000 then
						return logoId
					end
				end
			end
		end
	end
	return FALLBACK_LOGO
end

local function setProgress(alpha: number, label: string?)
	local a = math.clamp(alpha, 0, 1)
	barFill.Size = UDim2.new(a, 0, 1, 0)
	if label then
		status.Text = label
	end
end

local function tween(obj: Instance, info: TweenInfo, props: { [string]: any })
	local t = TweenService:Create(obj, info, props)
	t:Play()
	return t
end

local function openGatesAndDestroy()
	latch.Text = "Gates opening…"
	status.Text = "Welcome in"

	-- Flash the seam latch
	tween(seam, TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = UDim2.new(0, 18, 1.2, 0),
		BackgroundColor3 = Color3.fromRGB(255, 245, 200),
	})
	task.wait(0.12)

	local openInfo = TweenInfo.new(0.85, Enum.EasingStyle.Back, Enum.EasingDirection.In)
	local brandInfo = TweenInfo.new(0.55, Enum.EasingStyle.Quad, Enum.EasingDirection.In)

	local leftDone = tween(leftGate, openInfo, {
		Position = UDim2.fromScale(-0.58, 0),
	})
	tween(rightGate, openInfo, {
		Position = UDim2.fromScale(1.06, 0),
	})
	tween(seam, TweenInfo.new(0.4, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
		BackgroundTransparency = 1,
		Size = UDim2.new(0, 2, 1.4, 0),
	})

	-- Brand lifts and dissolves as the forge opens
	tween(logo, brandInfo, {
		Size = UDim2.fromOffset(360, 360),
		ImageTransparency = 1,
	})
	tween(title, brandInfo, { TextTransparency = 1 })
	tween(status, brandInfo, { TextTransparency = 1 })
	tween(latch, brandInfo, { TextTransparency = 1 })
	tween(barBg, brandInfo, { BackgroundTransparency = 1 })
	tween(barFill, brandInfo, { BackgroundTransparency = 1 })
	tween(root, TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
		BackgroundTransparency = 1,
	})

	leftDone.Completed:Wait()
	task.wait(0.05)
	if gui.Parent then
		gui:Destroy()
	end
end

task.spawn(function()
	-- Entrance: gates already closed; brand punches in
	logo.ImageTransparency = 1
	title.TextTransparency = 1
	logo.Size = UDim2.fromOffset(200, 200)
	tween(logo, TweenInfo.new(0.5, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
		ImageTransparency = 0,
		Size = UDim2.fromOffset(280, 280),
	})
	tween(title, TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		TextTransparency = 0,
	})

	setProgress(0.12, "Forging the plaza…")
	local logoId = resolveLogo()
	logo.Image = logoId
	pcall(function()
		ContentProvider:PreloadAsync({ logo })
	end)
	setProgress(0.35, "Sealing the gates…")

	if not game:IsLoaded() then
		local loaded = false
		local conn: RBXScriptConnection? = nil
		conn = game.Loaded:Connect(function()
			loaded = true
			if conn then
				conn:Disconnect()
			end
		end)
		local deadline = os.clock() + 12
		while not loaded and os.clock() < deadline do
			local t = math.clamp((12 - (deadline - os.clock())) / 12, 0.35, 0.88)
			setProgress(t, "Loading world…")
			task.wait(0.08)
		end
		if conn then
			conn:Disconnect()
		end
	end

	setProgress(0.95, "Unlocking…")
	latch.Text = "Latch released"
	task.wait(0.28)
	setProgress(1, "Welcome in")
	task.wait(0.12)
	openGatesAndDestroy()
end)
