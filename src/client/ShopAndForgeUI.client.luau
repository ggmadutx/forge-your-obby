--!strict
-- Renders the Robux Store (Gamepasses & Dev Products) and Ancient Forge Queue modal.

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

local LocalPlayer = Players.LocalPlayer
local PlayerGui = LocalPlayer:WaitForChild("PlayerGui")
local IS_TOUCH = UserInputService.TouchEnabled
local TOUCH_ONLY = IS_TOUCH and not UserInputService.KeyboardEnabled
local TOUCH_MIN_PX = 44
local MOBILE_CONTROL_CLEARANCE = 148

local StartForgeFunc = Remotes.GetFunction("StartForge")
local ClaimForgeFunc = Remotes.GetFunction("ClaimForge")

local gui = Instance.new("ScreenGui")
gui.Name = "ShopAndForgeModalGui"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 40 -- Above ForgeUnifiedHud (20) and FtueGuideGui (25) so close/header stay hittable
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.Parent = PlayerGui

local scrim = Instance.new("TextButton")
scrim.Name = "StoreScrim"
scrim.Size = UDim2.fromScale(1, 1)
scrim.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
scrim.BackgroundTransparency = 0.45
scrim.BorderSizePixel = 0
scrim.Text = ""
scrim.AutoButtonColor = false
scrim.Visible = false
scrim.ZIndex = 15
scrim.Modal = false
scrim.Parent = gui

local modal = Instance.new("Frame")
modal.Name = "ModalFrame"
local function layoutStoreModal()
	local cam = workspace.CurrentCamera
	local vw = if cam then cam.ViewportSize.X else 1280
	local vh = if cam then cam.ViewportSize.Y else 720
	if IS_TOUCH then
		modal.Size = UDim2.new(1, -24, 1, -(MOBILE_CONTROL_CLEARANCE + 72))
		modal.Position = UDim2.new(0.5, 0, 0, 56)
		modal.AnchorPoint = Vector2.new(0.5, 0)
	else
		local w = math.max(360, math.min(640, math.floor(vw - 48)))
		local h = math.max(300, math.min(420, math.floor(vh - 80)))
		modal.Size = UDim2.fromOffset(w, h)
		modal.Position = UDim2.fromScale(0.5, 0.5)
		modal.AnchorPoint = Vector2.new(0.5, 0.5)
	end
end
layoutStoreModal()
modal.BackgroundColor3 = Color3.fromRGB(18, 22, 32)
modal.BackgroundTransparency = 0.06
modal.Visible = false
modal.Active = true
modal.ZIndex = 20
modal.Parent = gui
do
	local cam = workspace.CurrentCamera
	if cam then
		cam:GetPropertyChangedSignal("ViewportSize"):Connect(layoutStoreModal)
	end
	workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
		local c = workspace.CurrentCamera
		if c then
			c:GetPropertyChangedSignal("ViewportSize"):Connect(layoutStoreModal)
			layoutStoreModal()
		end
	end)
end

local function setStoreOpen(open: boolean)
	modal.Visible = open
	scrim.Visible = open
	-- Modal=true frees mouse from LockCenter / shift-lock while shopping
	scrim.Modal = open
	modal.Modal = open
	UserInputService.MouseIconEnabled = true
	if open then
		-- Ensure camera scripts don't keep a locked mouse after the click that opened the shop
		pcall(function()
			UserInputService.MouseBehavior = Enum.MouseBehavior.Default
		end)
	end
end

local corner = Instance.new("UICorner")
corner.CornerRadius = UDim.new(0, 14)
corner.Parent = modal

local stroke = Instance.new("UIStroke")
stroke.Color = Color3.fromRGB(255, 196, 54)
stroke.Thickness = 2
stroke.Parent = modal

local header = Instance.new("TextLabel")
header.Size = UDim2.new(1, -90, 0, 42)
header.Position = UDim2.fromOffset(16, 10)
header.BackgroundTransparency = 1
header.Font = Enum.Font.GothamBold
header.TextSize = 20
header.TextXAlignment = Enum.TextXAlignment.Left
header.TextColor3 = Color3.fromRGB(255, 255, 255)
	header.Text = "LOOP STORE — passes · chaos · forge"
header.Parent = modal

local closeBtn = Instance.new("TextButton")
closeBtn.Size = UDim2.fromOffset(if IS_TOUCH then 88 else 64, if IS_TOUCH then TOUCH_MIN_PX else 32)
closeBtn.Position = UDim2.new(1, if IS_TOUCH then -102 else -78, 0, 14)
closeBtn.BackgroundColor3 = Color3.fromRGB(215, 64, 82)
closeBtn.Font = Enum.Font.GothamBold
closeBtn.TextSize = 14
closeBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
closeBtn.Text = "CLOSE"
closeBtn.Parent = modal
local closeCorner = Instance.new("UICorner")
closeCorner.CornerRadius = UDim.new(0, 8)
closeCorner.Parent = closeBtn

modal.ZIndex = 20

closeBtn.MouseButton1Click:Connect(function()
	setStoreOpen(false)
end)
scrim.MouseButton1Click:Connect(function()
	setStoreOpen(false)
end)

-- Touch open affordance (keyboard users still use H)
if IS_TOUCH then
	local openStoreBtn = Instance.new("TextButton")
	openStoreBtn.Name = "OpenStoreBtn"
	openStoreBtn.Size = UDim2.fromOffset(128, TOUCH_MIN_PX)
	openStoreBtn.Position = UDim2.new(0, 12, 0, 16)
	openStoreBtn.BackgroundColor3 = Color3.fromRGB(255, 196, 54)
	openStoreBtn.Font = Enum.Font.GothamBold
	openStoreBtn.TextSize = 13
	openStoreBtn.TextColor3 = Color3.fromRGB(18, 22, 32)
	openStoreBtn.Text = "FORGE STORE"
	openStoreBtn.Parent = gui
	local openCorner = Instance.new("UICorner")
	openCorner.CornerRadius = UDim.new(0, 8)
	openCorner.Parent = openStoreBtn
	openStoreBtn.MouseButton1Click:Connect(function()
		setStoreOpen(not modal.Visible)
	end)
end

local statusLbl = Instance.new("TextLabel")
statusLbl.Name = "StatusLabel"
statusLbl.Size = UDim2.new(1, -32, 0, 18)
statusLbl.Position = UDim2.fromOffset(16, 48)
statusLbl.BackgroundTransparency = 1
statusLbl.Font = Enum.Font.Gotham
statusLbl.TextSize = 12
statusLbl.TextXAlignment = Enum.TextXAlignment.Left
statusLbl.TextColor3 = Color3.fromRGB(190, 202, 224)
statusLbl.Text = if TOUCH_ONLY then "Tap FORGE STORE to toggle" else "Press H to toggle"
statusLbl.Parent = modal


local filterBar = Instance.new("Frame")
filterBar.Name = "FilterBar"
filterBar.Size = UDim2.new(1, -32, 0, if IS_TOUCH then TOUCH_MIN_PX else 28)
filterBar.Position = UDim2.fromOffset(16, 68)
filterBar.BackgroundTransparency = 1
filterBar.Parent = modal

local filterLayout = Instance.new("UIListLayout")
filterLayout.FillDirection = Enum.FillDirection.Horizontal
filterLayout.Padding = UDim.new(0, 8)
filterLayout.Parent = filterBar

local activeSection: string? = nil
local sectionEntries: { { header: TextLabel, rows: { GuiObject } } } = {}
local currentGroup: { header: TextLabel, rows: { GuiObject } }? = nil

local function applySectionFilter(targetTitle: string?)
	activeSection = targetTitle
	for _, grp in ipairs(sectionEntries) do
		local show = (targetTitle == nil) or (grp.header.Text == targetTitle)
		grp.header.Visible = show
		for _, r in ipairs(grp.rows) do
			r.Visible = show
		end
	end
end

local tabButtons: { { btn: TextButton, target: string? } } = {}

local function refreshTabStyles()
	for _, item in ipairs(tabButtons) do
		local isSelected = (item.target == activeSection)
		item.btn.BackgroundColor3 = if isSelected then Color3.fromRGB(72, 148, 255) else Color3.fromRGB(36, 44, 62)
		item.btn.TextColor3 = if isSelected then Color3.fromRGB(16, 20, 30) else Color3.fromRGB(220, 230, 248)
	end
end

local function setStatus(text: string, ok: boolean?)
	statusLbl.Text = text
	if ok == true then
		statusLbl.TextColor3 = Color3.fromRGB(120, 230, 170)
	elseif ok == false then
		statusLbl.TextColor3 = Color3.fromRGB(255, 140, 140)
	else
		statusLbl.TextColor3 = Color3.fromRGB(190, 202, 224)
	end
end

local function makeTabBtn(label: string, targetTitle: string?, orderIndex: number)
	local btn = Instance.new("TextButton")
	btn.Size = UDim2.new(0, if IS_TOUCH then 148 else 136, 1, 0)
	btn.LayoutOrder = orderIndex
	btn.BackgroundColor3 = Color3.fromRGB(36, 44, 62)
	btn.Font = Enum.Font.GothamBold
	btn.TextSize = if IS_TOUCH then 11 else 10
	btn.TextColor3 = Color3.fromRGB(220, 230, 248)
	btn.Text = label
	btn.Parent = filterBar
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 6)
	c.Parent = btn
	table.insert(tabButtons, { btn = btn, target = targetTitle })
	btn.MouseButton1Click:Connect(function()
		applySectionFilter(targetTitle)
		refreshTabStyles()
		setStatus(targetTitle and ("Showing " .. targetTitle) or "Showing all sections", nil)
	end)
end

makeTabBtn("ALL SECTIONS", nil, 1)
refreshTabStyles()
-- Phase 5: store is loop fuel — passes / chaos moments / boosts, then forge
makeTabBtn("PASSES", "PASSES — LANES YOU BUILD", 2)
makeTabBtn("CHAOS", "CHAOS MOMENTS", 3)
makeTabBtn("BOOSTS", "LOOP BOOSTS", 4)
makeTabBtn("FORGE", "ANCIENT FORGE", 5)

local scrollTop = if IS_TOUCH then 118 else 102
local scroll = Instance.new("ScrollingFrame")
scroll.Size = UDim2.new(1, -32, 1, -(scrollTop + 12))
scroll.Position = UDim2.fromOffset(16, scrollTop)
scroll.BackgroundTransparency = 1
scroll.CanvasSize = UDim2.fromOffset(0, 0)
scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
scroll.ScrollBarThickness = 6
scroll.BorderSizePixel = 0
scroll.Parent = modal

local layout = Instance.new("UIListLayout")
layout.Padding = UDim.new(0, 10)
layout.SortOrder = Enum.SortOrder.LayoutOrder
layout.Parent = scroll

local nextLayoutOrder = 0
local function nextOrder(): number
	nextLayoutOrder += 1
	return nextLayoutOrder
end

local function addSectionHeader(title: string)
	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.new(1, -10, 0, 24)
	lbl.BackgroundTransparency = 1
	lbl.Font = Enum.Font.GothamBold
	lbl.TextSize = 14
	lbl.TextXAlignment = Enum.TextXAlignment.Left
	lbl.TextColor3 = Color3.fromRGB(255, 206, 96)
	lbl.Text = title
	lbl.LayoutOrder = nextOrder()
	lbl.Parent = scroll
	local grp = { header = lbl, rows = {} }
	table.insert(sectionEntries, grp)
	currentGroup = grp
end

local function addStoreRow(
	title: string,
	subtitle: string,
	priceText: string,
	iconId: string,
	accent: Color3,
	onClick: () -> (),
	rowAttrs: { [string]: any }?
)
	local row = Instance.new("Frame")
	row.Size = UDim2.new(1, -10, 0, if IS_TOUCH then 72 else 66)
	row.BackgroundColor3 = Color3.fromRGB(28, 34, 48)
	row.LayoutOrder = nextOrder()
	if type(rowAttrs) == "table" then
		for attrName, attrValue in pairs(rowAttrs) do
			row:SetAttribute(attrName, attrValue)
		end
	end
	row.Parent = scroll
	if currentGroup then table.insert(currentGroup.rows, row) end
	local rowCorner = Instance.new("UICorner")
	rowCorner.CornerRadius = UDim.new(0, 10)
	rowCorner.Parent = row

	local rowStroke = Instance.new("UIStroke")
	rowStroke.Color = accent
	rowStroke.Thickness = 1.5
	rowStroke.Parent = row

	local hasLiveIcon = GameConfig.IsLiveAssetId(iconId)
	local icon = Instance.new("ImageLabel")
	icon.Size = UDim2.fromOffset(48, 48)
	icon.Position = UDim2.fromOffset(10, 9)
	icon.BackgroundColor3 = Color3.fromRGB(16, 20, 28)
	icon.BackgroundTransparency = if hasLiveIcon then 0 else 0.35
	icon.Image = if hasLiveIcon then (iconId :: string) else ""
	icon.Visible = true -- keep slot for layout; blank image (never rbxassetid://0)
	icon.Parent = row
	local iconCorner = Instance.new("UICorner")
	iconCorner.CornerRadius = UDim.new(0, 8)
	iconCorner.Parent = icon

	local titleLbl = Instance.new("TextLabel")
	titleLbl.Size = UDim2.new(1, -195, 0, 26)
	titleLbl.Position = UDim2.fromOffset(68, 8)
	titleLbl.BackgroundTransparency = 1
	titleLbl.Font = Enum.Font.GothamBold
	titleLbl.TextSize = 15
	titleLbl.TextXAlignment = Enum.TextXAlignment.Left
	titleLbl.TextColor3 = Color3.fromRGB(255, 255, 255)
	titleLbl.Text = title
	titleLbl.TextTruncate = Enum.TextTruncate.AtEnd
	titleLbl.Parent = row

	local subLbl = Instance.new("TextLabel")
	subLbl.Size = UDim2.new(1, -195, 0, 22)
	subLbl.Position = UDim2.fromOffset(68, 34)
	subLbl.BackgroundTransparency = 1
	subLbl.Font = Enum.Font.Gotham
	subLbl.TextSize = 12
	subLbl.TextXAlignment = Enum.TextXAlignment.Left
	subLbl.TextColor3 = Color3.fromRGB(190, 202, 224)
	subLbl.Text = subtitle
	subLbl.TextTruncate = Enum.TextTruncate.AtEnd
	subLbl.Parent = row

	local buyH = if IS_TOUCH then TOUCH_MIN_PX else 38
	local buyBtn = Instance.new("TextButton")
	buyBtn.Size = UDim2.fromOffset(108, buyH)
	buyBtn.Position = UDim2.new(1, -118, 0.5, -math.floor(buyH / 2))
	buyBtn.BackgroundColor3 = accent
	buyBtn.Font = Enum.Font.GothamBold
	buyBtn.TextSize = 14
	buyBtn.TextColor3 = Color3.fromRGB(18, 22, 32)
	buyBtn.Text = priceText
	buyBtn.Parent = row
	local buyCorner = Instance.new("UICorner")
	buyCorner.CornerRadius = UDim.new(0, 8)
	buyCorner.Parent = buyBtn

	buyBtn.MouseButton1Click:Connect(onClick)
	return { Row = row, BuyBtn = buyBtn, SubLbl = subLbl, Accent = accent }
end

-- Phase 5: catalog grouped by loop role (passes → chaos social → boosts)
local catalog = GameConfig.StoreCatalog
local soft = if type(GameConfig.SoftLaunch) == "table" then GameConfig.SoftLaunch else nil
local hideUnpublished = soft ~= nil and soft.HideUnpublishedProducts ~= false
local starterOrePackWidgets: { BuyBtn: TextButton, SubLbl: TextLabel, Accent: Color3, BaseSubtitle: string, BasePrice: string }? =
	nil

local function refreshStarterOrePackRow()
	local widgets = starterOrePackWidgets
	if not widgets then
		return
	end
	local claimed = LocalPlayer:GetAttribute("StarterPackClaimed") == true
	if claimed then
		widgets.SubLbl.Text = "Already claimed — one per account"
		widgets.BuyBtn.Text = "OWNED"
		widgets.BuyBtn.BackgroundColor3 = Color3.fromRGB(70, 78, 92)
		widgets.BuyBtn.TextColor3 = Color3.fromRGB(210, 216, 230)
	else
		widgets.SubLbl.Text = widgets.BaseSubtitle
		widgets.BuyBtn.Text = widgets.BasePrice
		widgets.BuyBtn.BackgroundColor3 = widgets.Accent
		widgets.BuyBtn.TextColor3 = Color3.fromRGB(18, 22, 32)
	end
end

local function addCatalogRows(entries: { any }, sectionTitle: string)
	if type(entries) ~= "table" or #entries == 0 then
		return
	end
	addSectionHeader(sectionTitle)
	for _, entry in ipairs(entries) do
		if type(entry) == "table" then
			local id = tonumber(entry.Id) or 0
			local live = GameConfig.IsLiveCatalogId(id)
			local isPass = sectionTitle:find("PASSES", 1, true) ~= nil
			local key = tostring(entry.Key or "")
			if live or not hideUnpublished or isPass then
				local baseSubtitle = if live or isPass
					then tostring(entry.Subtitle or "")
					else "Coming soon — paste Creator Hub Id"
				local basePrice = if live or isPass then tostring(entry.PriceLabel or "BUY") else "SOON"
				local accent = if typeof(entry.Accent) == "Color3" then entry.Accent else Color3.fromRGB(255, 188, 52)
				local widgets = addStoreRow(
					tostring(entry.Title or if isPass then "Gamepass" else "Product"),
					baseSubtitle,
					basePrice,
					tostring(entry.Icon or "rbxassetid://0"),
					accent,
					function()
						if key == "StarterOrePack" and LocalPlayer:GetAttribute("StarterPackClaimed") == true then
							setStatus("Starter Ore Pack already claimed.", false)
							return
						end
						if id > 1000 then
							if isPass then
								MarketplaceService:PromptGamePassPurchase(LocalPlayer, id)
							else
								MarketplaceService:PromptProductPurchase(LocalPlayer, id)
							end
						else
							setStatus(
								("Paste live Creator Hub Id for %s before soft launch."):format(
									tostring(entry.Key or entry.Title or "product")
								),
								false
							)
						end
					end,
					{ CatalogKey = key }
				)
				if key == "StarterOrePack" and widgets then
					starterOrePackWidgets = {
						BuyBtn = widgets.BuyBtn,
						SubLbl = widgets.SubLbl,
						Accent = accent,
						BaseSubtitle = baseSubtitle,
						BasePrice = basePrice,
					}
					refreshStarterOrePackRow()
				end
			end
		end
	end
end

if type(catalog) == "table" then
	addCatalogRows(if type(catalog.Gamepasses) == "table" then catalog.Gamepasses else {}, "PASSES — LANES YOU BUILD")

	local chaosProducts: { any } = {}
	local boostProducts: { any } = {}
	local products = catalog.DevProducts
	if type(products) == "table" then
		for _, prod in ipairs(products) do
			if type(prod) == "table" then
				local section = tostring(prod.Section or "")
				if section == "Chaos" then
					table.insert(chaosProducts, prod)
				else
					table.insert(boostProducts, prod)
				end
			end
		end
	end
	addCatalogRows(chaosProducts, "CHAOS MOMENTS")
	addCatalogRows(boostProducts, "LOOP BOOSTS")
end
LocalPlayer:GetAttributeChangedSignal("StarterPackClaimed"):Connect(refreshStarterOrePackRow)
refreshStarterOrePackRow()

addSectionHeader("ANCIENT FORGE")

local queueStatusRow = Instance.new("Frame")
queueStatusRow.Name = "ForgeQueueStatus"
queueStatusRow.Size = UDim2.new(1, -10, 0, if IS_TOUCH then 72 else 66)
queueStatusRow.BackgroundColor3 = Color3.fromRGB(28, 34, 48)
queueStatusRow.LayoutOrder = nextOrder()
queueStatusRow.Parent = scroll
local queueCorner = Instance.new("UICorner")
queueCorner.CornerRadius = UDim.new(0, 10)
queueCorner.Parent = queueStatusRow
local queueStroke = Instance.new("UIStroke")
queueStroke.Color = Color3.fromRGB(82, 235, 168)
queueStroke.Thickness = 1.5
queueStroke.Parent = queueStatusRow

local queueTitle = Instance.new("TextLabel")
queueTitle.Size = UDim2.new(1, -195, 0, 26)
queueTitle.Position = UDim2.fromOffset(14, 8)
queueTitle.BackgroundTransparency = 1
queueTitle.Font = Enum.Font.GothamBold
queueTitle.TextSize = 15
queueTitle.TextXAlignment = Enum.TextXAlignment.Left
queueTitle.TextColor3 = Color3.fromRGB(255, 255, 255)
queueTitle.Text = "Forge Queue"
queueTitle.Parent = queueStatusRow

local queueSub = Instance.new("TextLabel")
queueSub.Size = UDim2.new(1, -195, 0, 22)
queueSub.Position = UDim2.fromOffset(14, 34)
queueSub.BackgroundTransparency = 1
queueSub.Font = Enum.Font.Gotham
queueSub.TextSize = 12
queueSub.TextXAlignment = Enum.TextXAlignment.Left
queueSub.TextColor3 = Color3.fromRGB(190, 202, 224)
queueSub.Text = "Empty"
queueSub.Parent = queueStatusRow

local claimH = if IS_TOUCH then TOUCH_MIN_PX else 38
local claimBtn = Instance.new("TextButton")
claimBtn.Size = UDim2.fromOffset(108, claimH)
claimBtn.Position = UDim2.new(1, -118, 0.5, -math.floor(claimH / 2))
claimBtn.BackgroundColor3 = Color3.fromRGB(82, 235, 168)
claimBtn.Font = Enum.Font.GothamBold
claimBtn.TextSize = 14
claimBtn.TextColor3 = Color3.fromRGB(18, 22, 32)
claimBtn.Text = "CLAIM"
claimBtn.Parent = queueStatusRow
local claimCorner = Instance.new("UICorner")
claimCorner.CornerRadius = UDim.new(0, 8)
claimCorner.Parent = claimBtn

local function refreshQueueStatus()
	local count = math.max(0, math.floor(tonumber(LocalPlayer:GetAttribute("ForgeQueueCount")) or 0))
	local maxSlots = math.max(1, math.floor(tonumber(LocalPlayer:GetAttribute("MaxForgeSlots")) or 2))
	local nextAt = tonumber(LocalPlayer:GetAttribute("ForgeQueueNextAt")) or 0
	local claimSlot = math.max(0, math.floor(tonumber(LocalPlayer:GetAttribute("ForgeQueueClaimSlot")) or 0))
	local pendingSkips = math.max(0, math.floor(tonumber(LocalPlayer:GetAttribute("PendingForgeSkips")) or 0))
	local now = os.time()
	local skipSuffix = if pendingSkips > 0 then (" · %d instant skip"):format(pendingSkips) else ""
	if count <= 0 then
		queueSub.Text = ("0/%d slots · idle%s"):format(maxSlots, skipSuffix)
		claimBtn.Text = "CLAIM"
		claimBtn.AutoButtonColor = false
		claimBtn.BackgroundColor3 = Color3.fromRGB(70, 84, 100)
	elseif claimSlot >= 1 or (nextAt > 0 and now >= nextAt) then
		queueSub.Text = ("%d/%d slots · ready to claim%s"):format(count, maxSlots, skipSuffix)
		claimBtn.Text = "CLAIM"
		claimBtn.AutoButtonColor = true
		claimBtn.BackgroundColor3 = Color3.fromRGB(82, 235, 168)
	else
		local remain = math.max(0, math.floor(nextAt - now))
		local mins = math.floor(remain / 60)
		local secs = remain % 60
		queueSub.Text = ("%d/%d slots · ready in %dm %02ds%s"):format(count, maxSlots, mins, secs, skipSuffix)
		claimBtn.Text = "WAIT"
		claimBtn.AutoButtonColor = false
		claimBtn.BackgroundColor3 = Color3.fromRGB(70, 84, 100)
	end
end

claimBtn.MouseButton1Click:Connect(function()
	local count = math.max(0, math.floor(tonumber(LocalPlayer:GetAttribute("ForgeQueueCount")) or 0))
	if count <= 0 then
		setStatus("Forge queue is empty.", false)
		return
	end
	local claimSlot = math.max(0, math.floor(tonumber(LocalPlayer:GetAttribute("ForgeQueueClaimSlot")) or 0))
	-- 0 = server picks earliest ready slot (covers VIP multi-slot behind a cooking first job)
	local ok, msg = ClaimForgeFunc:InvokeServer(if claimSlot >= 1 then claimSlot else 0)
	if ok then
		setStatus(if type(msg) == "string" and msg ~= "" then msg else "Forge claimed!", true)
	else
		setStatus(if type(msg) == "string" and msg ~= "" then msg else "Cannot claim yet.", false)
	end
	refreshQueueStatus()
end)

LocalPlayer:GetAttributeChangedSignal("ForgeQueueCount"):Connect(refreshQueueStatus)
LocalPlayer:GetAttributeChangedSignal("ForgeQueueNextAt"):Connect(refreshQueueStatus)
LocalPlayer:GetAttributeChangedSignal("ForgeQueueClaimSlot"):Connect(refreshQueueStatus)
LocalPlayer:GetAttributeChangedSignal("MaxForgeSlots"):Connect(refreshQueueStatus)
LocalPlayer:GetAttributeChangedSignal("PendingForgeSkips"):Connect(refreshQueueStatus)
task.spawn(function()
	while gui.Parent do
		if modal.Visible then
			refreshQueueStatus()
		end
		task.wait(1)
	end
end)
refreshQueueStatus()

local recipeIds: { string } = {}
for recipeId, recipe in pairs(GameConfig.ForgeRecipes) do
	if type(recipe) == "table" then
		table.insert(recipeIds, recipeId)
	end
end
table.sort(recipeIds)

local ORE_SHORT: { [string]: string } = {
	Iron = "Iron",
	Titanium = "Ti",
	Obsidian = "Obs",
	MagmaCore = "Magma",
	AetherShard = "Aether",
	FrostCrystal = "Frost",
}

local function formatRecipeInputs(inputs: any): string
	if type(inputs) ~= "table" then
		return ""
	end
	local parts: { string } = {}
	for oreName, qtyRaw in pairs(inputs) do
		local qty = math.max(0, math.floor(tonumber(qtyRaw) or 0))
		if type(oreName) == "string" and qty > 0 then
			table.insert(parts, ("%d %s"):format(qty, ORE_SHORT[oreName] or oreName))
		end
	end
	table.sort(parts)
	return table.concat(parts, " · ")
end

for _, recipeId in ipairs(recipeIds) do
	local recipe = GameConfig.ForgeRecipes[recipeId]
	local durationSec = math.max(0, math.floor(tonumber(recipe.DurationSeconds) or 0))
	local mins = math.max(1, math.floor(durationSec / 60))
	local isRelic = recipe.Unbuyable == true
	local costLine = formatRecipeInputs(recipe.Inputs)
	local subtitle = if isRelic
		then (if costLine ~= "" then ("Unbuyable · %dm · %s"):format(mins, costLine) else ("Unbuyable time-gate · %dm"):format(mins))
		else (if costLine ~= "" then ("Craft %dm · %s"):format(mins, costLine) else ("Craft Time: %dm"):format(mins))
	local recipeIcon: string? = if type(recipe.Icon) == "string" then recipe.Icon else nil
	local assetsIcons = if type(GameConfig.Assets) == "table" then GameConfig.Assets.ForgeRecipeIcons else nil
	if type(assetsIcons) == "table" and type(assetsIcons[recipeId]) == "string" then
		recipeIcon = assetsIcons[recipeId]
	end
	if not GameConfig.IsLiveAssetId(recipeIcon) then
		recipeIcon = nil
	end
	addStoreRow(
		(if isRelic then "Relic: " else "Forge: ") .. tostring(recipe.Label or recipeId),
		subtitle,
		if isRelic then "RELIC" else "START",
		recipeIcon,
		if isRelic then Color3.fromRGB(186, 120, 255) else Color3.fromRGB(255, 166, 64),
		function()
			local ok, msg = StartForgeFunc:InvokeServer(recipeId)
			if ok then
				setStatus(if type(msg) == "string" and msg ~= "" then msg else "Forge started.", true)
			else
				setStatus(if type(msg) == "string" and msg ~= "" then msg else "Forge failed.", false)
			end
			refreshQueueStatus()
		end
	)
end

UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
	if gameProcessed then
		return
	end
	if input.KeyCode == Enum.KeyCode.H then
		local open = not modal.Visible
		setStoreOpen(open)
		if open then
			refreshQueueStatus()
		end
	end
end)


for _, inst in ipairs(modal:GetDescendants()) do
	if inst:IsA("GuiObject") and inst.ZIndex < 21 then
		inst.ZIndex = 21
	end
end
