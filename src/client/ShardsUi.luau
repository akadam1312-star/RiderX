--!strict
-- The GET SHARDS panel: one card per shard pack, sold for Robux. Clicking a card asks the
-- server, which opens Roblox's own purchase window. Opened from the shop or from the +
-- next to the shard count.

local MarketplaceService = game:GetService("MarketplaceService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Hud = require("./Hud")
local Motion = require("./Motion")
local Remotes = require("./Remotes")
local ShardPacks = require(ReplicatedStorage.Shared.ShardPacks)
local Theme = require("./Theme")

local ShardsUi = {}

local FONT = Enum.Font.GothamBlack
local ROBUX = utf8.char(0xE002) -- Roblox's Robux symbol
local CARD_COLOR = Color3.fromRGB(0, 18, 22)
local DIM = Color3.fromRGB(110, 110, 120)
local GOLD = Color3.fromRGB(255, 190, 40)
local PITCH = "Spend them on legendaries, win animations and GUI skins."

local panel: Frame? = nil
local help: TextLabel? = nil
local edges: { [string]: UIStroke } = {}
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

-- `missing`: how many shards short the player is of what they just tried to buy. The
-- smallest pack that covers it lights up.
function ShardsUi.open(hud: Hud.Hud, missing: number?)
	local p = panel
	if not p then
		return
	end
	local label = help
	if label then
		label.Text = if missing then `You need {missing} more for that one.` else PITCH
	end
	local fits = if missing then ShardPacks.covering(missing).id else nil
	for id, stroke in edges do
		stroke.Color = if id == fits then GOLD else Theme.track
		stroke.Thickness = if id == fits then 3 else 1.5
	end
	Hud.openPanel(hud, p)
	loadPrices()
end

function ShardsUi.build(hud: Hud.Hud)
	local p = Hud.panel(hud, "ShardsPanel")
	p.Size = UDim2.fromScale(0.5, 0.5)
	panel = p
	text(p, "Header", "GET SHARDS", UDim2.fromScale(0.6, 0.09), UDim2.fromScale(0.2, 0.03))
	help = text(p, "Help", PITCH, UDim2.fromScale(0.8, 0.045), UDim2.fromScale(0.1, 0.13))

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

	local packCards: { GuiObject } = {}
	for i, pack in ShardPacks.LIST do
		local onSale = pack.productId ~= 0
		local card = Instance.new("TextButton")
		card.Name = "Pack"
		card.Text = ""
		card.AutoButtonColor = false
		card.BackgroundColor3 = CARD_COLOR
		card.ZIndex = 6
		local slot = Motion.slot(cards, pack.id, i)
		slot.ZIndex = 6
		Motion.fill(card, slot)
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0.08, 0)
		corner.Parent = card
		if onSale then
			Motion.button(card, { hover = 1.04 })
		end
		table.insert(packCards, card)
		local stroke = Instance.new("UIStroke")
		stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		stroke.Color = Theme.track
		stroke.Thickness = 1.5
		stroke.Parent = card
		edges[pack.id] = stroke
		text(card, "Name", string.upper(pack.name), UDim2.fromScale(0.9, 0.15), UDim2.fromScale(0.05, 0.07))
		text(card, "Shards", `{pack.shards} SHARDS`, UDim2.fromScale(0.9, 0.27), UDim2.fromScale(0.05, 0.24), Theme.shard)
		-- What makes this one worth it: how much further each Robux goes.
		local bonus = ShardPacks.bonus(pack)
		local perks: { string } = {}
		if bonus > 0 then
			table.insert(perks, `+{bonus}% VALUE`)
		end
		if pack.tag then
			table.insert(perks, pack.tag)
		end
		local perk = text(card, "Perk", table.concat(perks, "  ·  "), UDim2.fromScale(0.9, 0.11), UDim2.fromScale(0.05, 0.55), GOLD)
		perk.Font = Enum.Font.GothamBold
		local perkStroke = Instance.new("UIStroke") -- its own, so the bright outline leaves it alone
		perkStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
		perkStroke.Color = Color3.new(0, 0, 0)
		perkStroke.Transparency = 0.5
		perkStroke.Parent = perk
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

	Hud.onPanelOpen(p, function()
		Motion.cascade(packCards, UDim2.fromScale(0, 0.6))
	end)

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
	plus.AnchorPoint = Vector2.new(0.5, 0.5)
	plus.Parent = hud.shards
	local plusStroke = Instance.new("UIStroke")
	plusStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	plusStroke.Color = Theme.track
	plusStroke.Parent = plus
	local function place()
		plus.Position = UDim2.new(0, hud.shards.TextBounds.X + 10 + hud.shards.AbsoluteSize.Y / 2, 0.5, 0)
	end
	hud.shards:GetPropertyChangedSignal("TextBounds"):Connect(place)
	hud.shards:GetPropertyChangedSignal("AbsoluteSize"):Connect(place)
	place()
	Motion.button(plus, { hover = 1.2 })
	plus.Activated:Connect(function()
		if Hud.isPanelOpen(p) then
			Hud.closePanels(hud)
		else
			ShardsUi.open(hud)
		end
	end)
end

return ShardsUi
