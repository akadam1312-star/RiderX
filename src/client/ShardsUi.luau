--!strict
-- The GET SHARDS panel: one card per shard pack, sold for Robux. Clicking a card asks the
-- server, which opens Roblox's own purchase window. Opened from the shop or from the +
-- next to the shard count.

local MarketplaceService = game:GetService("MarketplaceService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Hud = require("./Hud")
local Remotes = require("./Remotes")
local ShardPacks = require(ReplicatedStorage.Shared.ShardPacks)
local Theme = require("./Theme")

local ShardsUi = {}

local FONT = Enum.Font.GothamBlack
local ROBUX = utf8.char(0xE002) -- Roblox's Robux symbol
local CARD_COLOR = Color3.fromRGB(0, 18, 22)
local DIM = Color3.fromRGB(110, 110, 120)

local panel: Frame? = nil
local priceLabels: { [string]: TextLabel } = {}
local pricesLoaded: { [string]: boolean } = {}

local function text(parent: Instance, name: string, value: string, size: UDim2, pos: UDim2, color: Color3?): TextLabel
	local l = Instance.new("TextLabel")
	l.Name = name
	l.BackgroundTransparency = 1
	l.Size = size
	l.Position = pos
	l.Font = FONT
	l.TextScaled = true
	l.TextColor3 = color or Theme.text
	l.Text = value
	l.ZIndex = 7
	l.Parent = parent
	return l
end

-- Show the real price from Roblox: it can differ per player (regional pricing).
local function loadPrices()
	for _, pack in ShardPacks.LIST do
		if pack.productId == 0 or pricesLoaded[pack.id] then
			continue
		end
		pricesLoaded[pack.id] = true
		task.spawn(function()
			local ok, info = pcall(function()
				return MarketplaceService:GetProductInfoAsync(pack.productId, Enum.InfoType.Product)
			end)
			local price = if ok and typeof(info) == "table" then info.PriceInRobux else nil
			if typeof(price) == "number" then
				priceLabels[pack.id].Text = `{ROBUX} {price}`
			else
				pricesLoaded[pack.id] = nil -- try again next time it's opened
			end
		end)
	end
end

function ShardsUi.open(hud: Hud.Hud)
	local p = panel
	if not p then
		return
	end
	Hud.closePanels(hud)
	p.Visible = true
	loadPrices()
end

function ShardsUi.build(hud: Hud.Hud)
	local p = Hud.panel(hud, "ShardsPanel")
	p.Size = UDim2.fromScale(0.5, 0.5)
	panel = p
	text(p, "Header", "GET SHARDS", UDim2.fromScale(0.6, 0.09), UDim2.fromScale(0.2, 0.03))
	text(p, "Help", "Spend them on rides and win animations.", UDim2.fromScale(0.8, 0.045), UDim2.fromScale(0.1, 0.13))

	local cards = Instance.new("Frame")
	cards.Name = "Packs"
	cards.BackgroundTransparency = 1
	cards.Size = UDim2.fromScale(0.94, 0.74)
	cards.Position = UDim2.fromScale(0.03, 0.21)
	cards.ZIndex = 6
	cards.Parent = p
	local grid = Instance.new("UIGridLayout")
	grid.CellSize = UDim2.fromScale(0.48, 0.47)
	grid.CellPadding = UDim2.fromScale(0.04, 0.06)
	grid.SortOrder = Enum.SortOrder.LayoutOrder
	grid.Parent = cards

	for i, pack in ShardPacks.LIST do
		local onSale = pack.productId ~= 0
		local card = Instance.new("TextButton")
		card.Name = pack.id
		card.LayoutOrder = i
		card.Text = ""
		card.AutoButtonColor = onSale
		card.BackgroundColor3 = CARD_COLOR
		card.ZIndex = 6
		card.Parent = cards
		local stroke = Instance.new("UIStroke")
		stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		stroke.Color = Theme.track
		stroke.Thickness = 1.5
		stroke.Parent = card
		text(card, "Name", string.upper(pack.name), UDim2.fromScale(0.9, 0.16), UDim2.fromScale(0.05, 0.08))
		text(card, "Shards", `{pack.shards} SHARDS`, UDim2.fromScale(0.9, 0.3), UDim2.fromScale(0.05, 0.3), Theme.shard)
		priceLabels[pack.id] = text(
			card,
			"Price",
			if onSale then `{ROBUX} {pack.robux}` else "COMING SOON",
			UDim2.fromScale(0.9, 0.2),
			UDim2.fromScale(0.05, 0.71),
			if onSale then Theme.text else DIM
		)
		if onSale then
			card.Activated:Connect(function()
				Remotes.Shop:FireServer("buyShards", pack.id)
			end)
		end
	end

	-- A small + right after the shard count, wherever the text ends.
	local plus = Instance.new("TextButton")
	plus.Name = "GetShards"
	plus.Size = UDim2.fromScale(1, 1)
	plus.SizeConstraint = Enum.SizeConstraint.RelativeYY
	plus.BackgroundColor3 = Color3.fromRGB(0, 30, 34)
	plus.Text = "+"
	plus.TextColor3 = Theme.text
	plus.Font = FONT
	plus.TextScaled = true
	plus.Parent = hud.shards
	local plusStroke = Instance.new("UIStroke")
	plusStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	plusStroke.Color = Theme.track
	plusStroke.Parent = plus
	local function place()
		plus.Position = UDim2.fromOffset(hud.shards.TextBounds.X + 10, 0)
	end
	hud.shards:GetPropertyChangedSignal("TextBounds"):Connect(place)
	place()
	plus.Activated:Connect(function()
		if p.Visible then
			p.Visible = false
		else
			ShardsUi.open(hud)
		end
	end)
end

return ShardsUi
