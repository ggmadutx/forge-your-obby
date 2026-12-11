--!strict
-- Guides new players through FTUE beats (run starter → mine → craft → Heavy Push).
-- Analytics funnel ActivationLoop_v2 is server-authoritative; this UI is coach-only.
-- CoreOnboardingLoop (V1) remains for historical analytics continuity only.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)

local LocalPlayer = Players.LocalPlayer
local PlayerGui = LocalPlayer:WaitForChild("PlayerGui")
local TOUCH_ONLY = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled

local pushReq = 26
do
	local abilities = GameConfig.Abilities
	local heavy = if type(abilities) == "table" then abilities.HeavyPush else nil
	if type(heavy) == "table" then
		pushReq = math.max(1, math.floor(tonumber(heavy.Required) or 26))
	end
end

local gui = Instance.new("ScreenGui")
gui.Name = "FtueGuideGui"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 25
-- Sibling: parent Frame ZIndex must not bury the label (Global paints empty cyan box)
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.Parent = PlayerGui

local function viewportSize(): Vector2
	local cam = Workspace.CurrentCamera
	if cam then
		return cam.ViewportSize
	end
	return Vector2.new(1280, 720)
end

local function bannerWidth(): number
	local desired = if TOUCH_ONLY then 520 else 560
	local vw = math.max(320, math.floor(viewportSize().X))
	return math.max(220, math.min(desired, vw - 24))
end

-- Align with ForgeUnifiedHud STACK_GUIDE_Y (~144): below top pills, above status/toasts
local banner = Instance.new("Frame")
banner.Name = "FtueBanner"
local bw = bannerWidth()
banner.Size = UDim2.fromOffset(bw, if TOUCH_ONLY then 58 else 52)
banner.Position = UDim2.new(0.5, 0, 0, 126)
banner.AnchorPoint = Vector2.new(0.5, 0)
banner.BackgroundColor3 = Color3.fromRGB(20, 26, 40)
banner.BackgroundTransparency = 0.08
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
label.Name = "FtueLabel"
label.Size = UDim2.new(1, -20, 1, 0)
label.Position = UDim2.fromOffset(10, 0)
label.BackgroundTransparency = 1
label.Font = Enum.Font.GothamBold
label.TextSize = if TOUCH_ONLY then 14 else 15
label.TextWrapped = true
label.TextXAlignment = Enum.TextXAlignment.Left
label.TextColor3 = Color3.fromRGB(255, 255, 255)
label.TextTransparency = 0
label.Text = ""
label.Parent = banner

local function refreshLayout()
	local w = bannerWidth()
	local h = if TOUCH_ONLY then 58 else 52
	-- Extra height on very narrow viewports so wrapped copy stays readable (keep ≥14pt)
	if TOUCH_ONLY and w < 360 then
		h = 72
	end
	banner.Size = UDim2.fromOffset(w, h)
end

-- FtueStep: 0 rare (pre-seed usually lands on 1) → 1 run starter → 2 mine → 3 Anvil → 4 Heavy Push → 5+ done
local function refreshFtue()
	refreshLayout()
	local step = math.max(0, math.floor(tonumber(LocalPlayer:GetAttribute("FtueStep")) or 0))
	-- Client-side catch-up while server reconcile/sync catches soft-launch out-of-order craft
	if step < 4 and LocalPlayer:GetAttribute("Equip_AnvilDumbbells") == true then
		step = 4
	end
	if step < 5 and LocalPlayer:GetAttribute("Ability_HeavyPush") == true then
		step = 5
	end
	if step == 0 then
		banner.Visible = true
		label.Text = if TOUCH_ONLY
			then "1/5: Touch the green Start Pad and run your starter path to the gold Finish!"
			else "1/5: Touch the green Start Pad — run your starter path to the gold Finish!"
	elseif step == 1 then
		banner.Visible = true
		label.Text = if TOUCH_ONLY
			then "2/5: Run your lane to the gold Finish for +10 starter trophies!"
			else "2/5: Touch green Start Pad → run to gold Finish for +10 starter trophies!"
	elseif step == 2 then
		banner.Visible = true
		label.Text = "3/5: Want a nastier lane? Mine Iron west at Ember Quarry, then forge/train east!"
	elseif step == 3 then
		banner.Visible = true
		label.Text = if TOUCH_ONLY
			then "4/5: Go east to Iron Forge Gym and craft Anvil Dumbbells on the dock!"
			else "4/5: Go east to Iron Forge Gym — press [1] to craft Anvil Dumbbells!"
	elseif step == 4 then
		banner.Visible = true
		label.Text = if TOUCH_ONLY
			then ("5/5: Hold Train Upper at the dumbbells until Heavy Push unlocks (Upper %d)!"):format(pushReq)
			else ("5/5: Hold [2] at the dumbbells — Heavy Push unlocks at Upper %d!"):format(pushReq)
	else
		banner.Visible = false
	end
end

LocalPlayer:GetAttributeChangedSignal("FtueStep"):Connect(refreshFtue)
LocalPlayer:GetAttributeChangedSignal("Equip_AnvilDumbbells"):Connect(refreshFtue)
LocalPlayer:GetAttributeChangedSignal("Ability_HeavyPush"):Connect(refreshFtue)
refreshFtue()

local function bindViewport(cam: Camera?)
	if not cam then
		return
	end
	cam:GetPropertyChangedSignal("ViewportSize"):Connect(refreshFtue)
end
bindViewport(Workspace.CurrentCamera)
Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
	bindViewport(Workspace.CurrentCamera)
	refreshFtue()
end)
