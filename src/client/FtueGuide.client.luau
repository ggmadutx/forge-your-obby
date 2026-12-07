--!strict
-- Guides new players through their first build & run in under 60 seconds.

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local LocalPlayer = Players.LocalPlayer
local PlayerGui = LocalPlayer:WaitForChild("PlayerGui")
local TOUCH_ONLY = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled

local gui = Instance.new("ScreenGui")
gui.Name = "FtueGuideGui"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.Parent = PlayerGui

local banner = Instance.new("Frame")
banner.Name = "FtueBanner"
banner.Size = UDim2.fromOffset(480, 52)
banner.Position = UDim2.new(0.5, 0, 0, 74)
banner.AnchorPoint = Vector2.new(0.5, 0)
banner.BackgroundColor3 = Color3.fromRGB(20, 26, 40)
banner.BackgroundTransparency = 0.1
banner.Visible = false
banner.Parent = gui

local corner = Instance.new("UICorner")
corner.CornerRadius = UDim.new(0, 12)
corner.Parent = banner

local stroke = Instance.new("UIStroke")
stroke.Color = Color3.fromRGB(64, 214, 255)
stroke.Thickness = 2
stroke.Parent = banner

local label = Instance.new("TextLabel")
label.Size = UDim2.new(1, -20, 1, 0)
label.Position = UDim2.fromOffset(10, 0)
label.BackgroundTransparency = 1
label.Font = Enum.Font.GothamBold
label.TextSize = 15
label.TextXAlignment = Enum.TextXAlignment.Left
label.TextColor3 = Color3.fromRGB(255, 255, 255)
label.Text = ""
label.Parent = banner

local function refreshFtue()
	local step = math.max(0, math.floor(tonumber(LocalPlayer:GetAttribute("FtueStep")) or 0))
	if step == 0 then
		banner.Visible = true
		label.Text = if TOUCH_ONLY
			then "1/2: Tap Stone on the bottom dock to place a block on your lane!"
			else "1/2: Press [Z] to place a Stone block on your lane!"
	elseif step == 1 then
		banner.Visible = true
		label.Text = "2/2: Complete an obby lane to claim +10 Starter Trophies!"
	else
		banner.Visible = false
	end
end

LocalPlayer:GetAttributeChangedSignal("FtueStep"):Connect(refreshFtue)
refreshFtue()
