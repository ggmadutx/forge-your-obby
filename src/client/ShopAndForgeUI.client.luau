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

local StartForgeFunc = Remotes.GetFunction("StartForge")
local ClaimForgeFunc = Remotes.GetFunction("ClaimForge")

local gui = Instance.new("ScreenGui")
gui.Name = "ShopAndForgeModalGui"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.Parent = PlayerGui

local modal = Instance.new("Frame")
modal.Name = "ModalFrame"
modal.Size = UDim2.fromOffset(640, 420)
modal.Position = UDim2.fromScale(0.5, 0.5)
modal.AnchorPoint = Vector2.new(0.5, 0.5)
modal.BackgroundColor3 = Color3.fromRGB(18, 22, 32)
modal.BackgroundTransparency = 0.06
modal.Visible = false
modal.Parent = gui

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
header.Text = "FORGE STORE & ANCIENT QUEUE"
header.Parent = modal

local closeBtn = Instance.new("TextButton")
closeBtn.Size = UDim2.fromOffset(64, 32)
closeBtn.Position = UDim2.new(1, -78, 0, 14)
closeBtn.BackgroundColor3 = Color3.fromRGB(215, 64, 82)
closeBtn.Font = Enum.Font.GothamBold
closeBtn.TextSize = 14
closeBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
closeBtn.Text = "CLOSE"
closeBtn.Parent = modal
local closeCorner = Instance.new("UICorner")
closeCorner.CornerRadius = UDim.new(0, 8)
closeCorner.Parent = closeBtn

closeBtn.MouseButton1Click:Connect(function()
	modal.Visible = false
end)

local statusLbl = Instance.new("TextLabel")
statusLbl.Name = "StatusLabel"
statusLbl.Size = UDim2.new(1, -32, 0, 18)
statusLbl.Position = UDim2.fromOffset(16, 48)
statusLbl.BackgroundTransparency = 1
statusLbl.Font = Enum.Font.Gotham
statusLbl.TextSize = 12
statusLbl.TextXAlignment = Enum.TextXAlignment.Left
statusLbl.TextColor3 = Color3.fromRGB(190, 202, 224)
statusLbl.Text = "Press H to toggle"
statusLbl.Parent = modal

local scroll = Instance.new("ScrollingFrame")
scroll.Size = UDim2.new(1, -32, 1, -82)
scroll.Position = UDim2.fromOffset(16, 70)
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
	row.Size = UDim2.new(1, -10, 0, 66)
	row.BackgroundColor3 = Color3.fromRGB(28, 34, 48)
	row.LayoutOrder = nextOrder()
	if type(rowAttrs) == "table" then
		for attrName, attrValue in pairs(rowAttrs) do
			row:SetAttribute(attrName, attrValue)
		end
	end
	row.Parent = scroll
	local rowCorner = Instance.new("UICorner")
	rowCorner.CornerRadius = UDim.new(0, 10)
	rowCorner.Parent = row

	local rowStroke = Instance.new("UIStroke")
	rowStroke.Color = accent
	rowStroke.Thickness = 1.5
	rowStroke.Parent = row

	local icon = Instance.new("ImageLabel")
	icon.Size = UDim2.fromOffset(48, 48)
	icon.Position = UDim2.fromOffset(10, 9)
	icon.BackgroundColor3 = Color3.fromRGB(16, 20, 28)
	icon.Image = if type(iconId) == "string" and iconId ~= "" then iconId else "rbxassetid://0"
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

	local buyBtn = Instance.new("TextButton")
	buyBtn.Size = UDim2.fromOffset(108, 38)
	buyBtn.Position = UDim2.new(1, -118, 0.5, -19)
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
end

-- Catalog rows (IDs <= 1000 are placeholders and won't prompt)
addSectionHeader("ROBUX STORE")
local catalog = GameConfig.StoreCatalog
if type(catalog) == "table" then
	local gamepasses = catalog.Gamepasses
	if type(gamepasses) == "table" then
		for _, gp in ipairs(gamepasses) do
			if type(gp) == "table" then
				local id = tonumber(gp.Id) or 0
				addStoreRow(
					tostring(gp.Title or "Gamepass"),
					tostring(gp.Subtitle or ""),
					tostring(gp.PriceLabel or "BUY"),
					tostring(gp.Icon or "rbxassetid://0"),
					if typeof(gp.Accent) == "Color3" then gp.Accent else Color3.fromRGB(255, 204, 64),
					function()
						if id > 1000 then
							MarketplaceService:PromptGamePassPurchase(LocalPlayer, id)
						else
							setStatus("Replace placeholder Gamepass Id before publish.", false)
						end
					end
				)
			end
		end
	end

	local products = catalog.DevProducts
	if type(products) == "table" then
		for _, prod in ipairs(products) do
			if type(prod) == "table" then
				local eligibleFor24hPack = true
				if prod.First24HoursOnly == true then
					local firstJoinAt = (LocalPlayer:GetAttribute("FirstJoinAt") :: number?) or os.time()
					eligibleFor24hPack = (os.time() - firstJoinAt) <= 86400
						and LocalPlayer:GetAttribute("StarterPackClaimed") ~= true
				end
				if eligibleFor24hPack then
					local id = tonumber(prod.Id) or 0
					local isFirst24 = prod.First24HoursOnly == true
					addStoreRow(
						tostring(prod.Title or "Product"),
						tostring(prod.Subtitle or ""),
						tostring(prod.PriceLabel or "BUY"),
						tostring(prod.Icon or "rbxassetid://0"),
						if typeof(prod.Accent) == "Color3" then prod.Accent else Color3.fromRGB(255, 188, 52),
						function()
							if isFirst24 and LocalPlayer:GetAttribute("StarterPackClaimed") == true then
								setStatus("Starter Architect Pack already claimed.", false)
								return
							end
							if isFirst24 then
								local firstJoinAt = (LocalPlayer:GetAttribute("FirstJoinAt") :: number?) or os.time()
								if (os.time() - firstJoinAt) > 86400 then
									setStatus("Starter Architect Pack expired (first 24 hours only).", false)
									return
								end
							end
							if id > 1000 then
								MarketplaceService:PromptProductPurchase(LocalPlayer, id)
							else
								setStatus("Replace placeholder DevProduct Id before publish.", false)
							end
						end,
						if isFirst24 then { First24HoursOnly = true } else nil
					)
				end
			end
		end
	end
end

local function purgeFirst24PackRowsIfNeeded()
	local firstJoinAt = (LocalPlayer:GetAttribute("FirstJoinAt") :: number?) or os.time()
	local stillEligible = (os.time() - firstJoinAt) <= 86400
		and LocalPlayer:GetAttribute("StarterPackClaimed") ~= true
	if stillEligible then
		return
	end
	for _, child in ipairs(scroll:GetChildren()) do
		if child:IsA("Frame") and child:GetAttribute("First24HoursOnly") == true then
			child:Destroy()
		end
	end
end

LocalPlayer:GetAttributeChangedSignal("StarterPackClaimed"):Connect(purgeFirst24PackRowsIfNeeded)
LocalPlayer:GetAttributeChangedSignal("FirstJoinAt"):Connect(purgeFirst24PackRowsIfNeeded)

addSectionHeader("ANCIENT FORGE")

local queueStatusRow = Instance.new("Frame")
queueStatusRow.Name = "ForgeQueueStatus"
queueStatusRow.Size = UDim2.new(1, -10, 0, 66)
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

local claimBtn = Instance.new("TextButton")
claimBtn.Size = UDim2.fromOffset(108, 38)
claimBtn.Position = UDim2.new(1, -118, 0.5, -19)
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

for _, recipeId in ipairs(recipeIds) do
	local recipe = GameConfig.ForgeRecipes[recipeId]
	local durationSec = math.max(0, math.floor(tonumber(recipe.DurationSeconds) or 0))
	local mins = math.max(1, math.floor(durationSec / 60))
	local isRelic = recipe.Unbuyable == true
	addStoreRow(
		(if isRelic then "Relic: " else "Forge: ") .. tostring(recipe.Label or recipeId),
		(if isRelic then "Unbuyable time-gate · %dm" else "Craft Time: %dm"):format(mins),
		if isRelic then "RELIC" else "START",
		"rbxassetid://0",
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
		modal.Visible = not modal.Visible
		if modal.Visible then
			refreshQueueStatus()
		end
	end
end)
