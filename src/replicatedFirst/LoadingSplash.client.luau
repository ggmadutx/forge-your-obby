--!strict
-- Custom splash: GameLogo from GameConfig.Branding. ReplicatedFirst so it beats default loader.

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
root.BackgroundColor3 = Color3.fromRGB(12, 14, 20)
root.BorderSizePixel = 0
root.Parent = gui

-- Soft atmosphere wash (not a card stack)
local wash = Instance.new("Frame")
wash.Name = "Wash"
wash.Size = UDim2.fromScale(1, 1)
wash.BackgroundColor3 = Color3.fromRGB(28, 22, 40)
wash.BackgroundTransparency = 0.55
wash.BorderSizePixel = 0
wash.Parent = root

local logo = Instance.new("ImageLabel")
logo.Name = "GameLogo"
logo.AnchorPoint = Vector2.new(0.5, 0.5)
logo.Position = UDim2.new(0.5, 0, 0.42, 0)
logo.Size = UDim2.fromOffset(220, 220)
logo.BackgroundTransparency = 1
logo.ScaleType = Enum.ScaleType.Fit
logo.Image = FALLBACK_LOGO
logo.Parent = root

local title = Instance.new("TextLabel")
title.Name = "BrandTitle"
title.AnchorPoint = Vector2.new(0.5, 0)
title.Position = UDim2.new(0.5, 0, 0.42, 120)
title.Size = UDim2.fromOffset(420, 36)
title.BackgroundTransparency = 1
title.Font = Enum.Font.GothamBlack
title.TextSize = 28
title.TextColor3 = Color3.fromRGB(255, 230, 140)
title.Text = "FORGE YOUR OBBY"
title.Parent = root

local status = Instance.new("TextLabel")
status.Name = "Status"
status.AnchorPoint = Vector2.new(0.5, 0)
status.Position = UDim2.new(0.5, 0, 0.42, 162)
status.Size = UDim2.fromOffset(360, 24)
status.BackgroundTransparency = 1
status.Font = Enum.Font.GothamBold
status.TextSize = 14
status.TextColor3 = Color3.fromRGB(190, 200, 220)
status.Text = "Loading…"
status.Parent = root

local barBg = Instance.new("Frame")
barBg.Name = "BarBg"
barBg.AnchorPoint = Vector2.new(0.5, 0)
barBg.Position = UDim2.new(0.5, 0, 0.42, 198)
barBg.Size = UDim2.fromOffset(280, 8)
barBg.BackgroundColor3 = Color3.fromRGB(40, 46, 60)
barBg.BorderSizePixel = 0
barBg.Parent = root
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

local function resolveLogo(): string
	local shared = ReplicatedStorage:FindFirstChild("Shared")
	local mod = shared and shared:FindFirstChild("GameConfig")
	if mod and mod:IsA("ModuleScript") then
		local ok, cfg = pcall(require, mod)
		if ok and type(cfg) == "table" and type(cfg.Branding) == "table" then
			local logoId = cfg.Branding.GameLogo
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
	return FALLBACK_LOGO
end

local function setProgress(alpha: number, label: string?)
	local a = math.clamp(alpha, 0, 1)
	barFill.Size = UDim2.new(a, 0, 1, 0)
	if label then
		status.Text = label
	end
end

local function fadeAndDestroy()
	local tween = TweenService:Create(
		root,
		TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ BackgroundTransparency = 1 }
	)
	local washTween = TweenService:Create(wash, TweenInfo.new(0.45), { BackgroundTransparency = 1 })
	local logoTween = TweenService:Create(logo, TweenInfo.new(0.45), { ImageTransparency = 1 })
	local titleTween = TweenService:Create(title, TweenInfo.new(0.45), { TextTransparency = 1 })
	local statusTween = TweenService:Create(status, TweenInfo.new(0.45), { TextTransparency = 1 })
	local barTween = TweenService:Create(barBg, TweenInfo.new(0.45), { BackgroundTransparency = 1 })
	local fillTween = TweenService:Create(barFill, TweenInfo.new(0.45), { BackgroundTransparency = 1 })
	tween:Play()
	washTween:Play()
	logoTween:Play()
	titleTween:Play()
	statusTween:Play()
	barTween:Play()
	fillTween:Play()
	tween.Completed:Wait()
	if gui.Parent then
		gui:Destroy()
	end
end

task.spawn(function()
	setProgress(0.12, "Forging the plaza…")
	local logoId = resolveLogo()
	logo.Image = logoId
	pcall(function()
		ContentProvider:PreloadAsync({ logo })
	end)
	setProgress(0.35, "Loading world…")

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
			local t = math.clamp((12 - (deadline - os.clock())) / 12, 0.35, 0.85)
			setProgress(t, "Loading world…")
			task.wait(0.08)
		end
		if conn then
			conn:Disconnect()
		end
	end

	setProgress(0.92, "Almost ready…")
	-- Brief hold so the logo reads; don't block forever on Character
	task.wait(0.35)
	setProgress(1, "Welcome in")
	task.wait(0.2)
	fadeAndDestroy()
end)
