--!strict
-- Guides new players through CoreOnboardingLoop steps 1–6 (Place → Lane → Mine → Craft → Ability).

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
banner.Size = UDim2.fromOffset(if TOUCH_ONLY then 520 else 560, if TOUCH_ONLY then 58 else 52)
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
label.TextSize = if TOUCH_ONLY then 14 else 15
label.TextWrapped = true
label.TextXAlignment = Enum.TextXAlignment.Left
label.TextColor3 = Color3.fromRGB(255, 255, 255)
label.Text = ""
label.Parent = banner

-- FtueStep mirrors progress after each CoreOnboardingLoop milestone:
-- 0 Place stone → 1 Complete lane → 2 Mine ore → 3 Craft gear → 4 Unlock ability → 5+ done
local function refreshFtue()
	local step = math.max(0, math.floor(tonumber(LocalPlayer:GetAttribute("FtueStep")) or 0))
	if step == 0 then
		banner.Visible = true
		label.Text = if TOUCH_ONLY
			then "1/5: Tap Stone on the dock to place a block on your lane!"
			else "1/5: Press [Z] to place a Stone block on your lane!"
	elseif step == 1 then
		banner.Visible = true
		label.Text = "2/5: Touch your Start Pad and clear your own lane for +10 Starter Trophies!"
	elseif step == 2 then
		banner.Visible = true
		label.Text = "3/5: Head to Ember Quarry (west) and mine a glowing ore vein!"
	elseif step == 3 then
		banner.Visible = true
		label.Text = if TOUCH_ONLY
			then "4/5: At Iron Forge Gym, craft Anvil Dumbbells from the dock!"
			else "4/5: At Iron Forge Gym, press [2] or craft Anvil Dumbbells!"
	elseif step == 4 then
		banner.Visible = true
		label.Text = "5/5: Keep training reps until you unlock your first ability!"
	else
		banner.Visible = false
	end
end

LocalPlayer:GetAttributeChangedSignal("FtueStep"):Connect(refreshFtue)
refreshFtue()
