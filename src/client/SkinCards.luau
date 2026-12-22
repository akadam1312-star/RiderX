--!strict
-- The GUI SKINS tab, shared by the shop and the inventory: a scrolling grid with a card
-- per skin, two a row. Each card has a window with the skin's real phase bar in it; hover
-- the card (or tap the window on touch) to watch it charge, fill up and go off. The shop
-- shows every skin with its price, the inventory only the ones you own.
-- The server decides on buying and equipping; this only asks.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BarArt = require(ReplicatedStorage.Shared.BarArt)
local HudSkins = require(ReplicatedStorage.Shared.HudSkins)
local Motion = require("./Motion")
local PhaseBar = require("./PhaseBar")
local Remotes = require("./Remotes")
local Skin = require("./Skin")
local Theme = require("./Theme")

export type View = { shards: number, ownedSkins: { string }, equippedSkin: string }

type Card = {
	skin: HudSkins.Skin,
	colors: Skin.Colors,
	slot: Frame,
	frame: Frame,
	edge: UIStroke,
	bar: PhaseBar.PhaseBar,
	badge: TextLabel,
	action: TextButton,
	actionEdge: UIStroke,
	t: number,
	playing: "hover" | "tap" | nil,
}

export type SkinCards = {
	scroll: ScrollingFrame,
	cards: { Card },
	shop: boolean,
	view: View?,
}

local SkinCards = {}

local FONT = Enum.Font.GothamBlack
local SUB_TEXT = Color3.fromRGB(205, 215, 220)
local EQUIPPED = Color3.fromRGB(0, 60, 50)
local BLACK = Color3.new(0, 0, 0)
local BAR_WIDTH = 0.66 -- of the preview window
local BAR_ASPECT = 13

local function corner(parent: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(radius, 0)
	c.Parent = parent
end

local function edge(parent: Instance, color: Color3, thickness: number, transparency: number): UIStroke
	local s = Instance.new("UIStroke")
	s.Name = "Edge"
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Color = color
	s.Thickness = thickness
	s.Transparency = transparency
	s.Parent = parent
	return s
end

-- Text with its own stroke, so it keeps this card's colours whatever skin is on.
local function text(parent: Instance, name: string, value: string, size: UDim2, pos: UDim2, stroke: Color3, thickness: number): TextLabel
	local l = Instance.new("TextLabel")
	l.Name = name
	l.BackgroundTransparency = 1
	l.Size = size
	l.Position = pos
	l.Font = FONT
	l.TextScaled = true
	l.TextColor3 = Theme.text
	l.Text = value
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.ZIndex = 8
	l.Parent = parent
	local s = Instance.new("UIStroke")
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	s.Color = stroke
	s.Thickness = thickness
	s.Parent = l
	return l
end

local function rest(card: Card)
	card.playing = nil
	card.t = 0
	card.badge.Visible = true
	PhaseBar.pose(card.bar, 0.62, false)
	Motion.tween(Motion.scaleOf(card.frame), Motion.QUICK, { Scale = 1 })
end

local function play(list: SkinCards, card: Card, how: "hover" | "tap")
	for _, other in list.cards do
		if other ~= card and other.playing then
			rest(other)
		end
	end
	if not card.playing then
		card.t = 0
		card.bar.state = BarArt.newState()
	end
	card.playing = how
	card.badge.Visible = false
	Motion.tween(Motion.scaleOf(card.frame), Motion.BOUNCE, { Scale = 1.02 })
end

local function buildCard(list: SkinCards, skin: HudSkins.Skin, order: number)
	local colors = Skin.colorsOf(skin)
	local f = Instance.new("Frame")
	f.Name = "Card"
	f.BackgroundColor3 = colors.panel:Lerp(colors.button, 0.5)
	f.BackgroundTransparency = 0.1
	f.Active = true
	f.ZIndex = 7
	local slot = Motion.slot(list.scroll, "Skin_" .. (if skin.id == "" then "classic" else skin.id), order)
	slot.ZIndex = 7
	Motion.fill(f, slot)
	corner(f, 0.06)
	local stroke = edge(f, colors.outline, 1.5, 0.4)

	-- A CanvasGroup, because Roblox doesn't clip turned shapes inside an ordinary frame:
	-- they would show outside the scrolling list.
	local window = Instance.new("CanvasGroup")
	window.Name = "PreviewBox"
	window.Size = UDim2.fromScale(0.94, 0.58)
	window.Position = UDim2.fromScale(0.03, 0.05)
	window.BackgroundColor3 = BLACK
	window.BackgroundTransparency = 0.25
	window.BorderSizePixel = 0
	window.ZIndex = 8
	window.Parent = f
	corner(window, 0.08)
	local label = text(window, "Label", "PHASE", UDim2.fromScale(0.5, 0.13), UDim2.fromScale(0.25, 0.1), colors.outline, 1.5)
	label.TextXAlignment = Enum.TextXAlignment.Center
	local holder = Instance.new("Frame")
	holder.Name = "Bar"
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	holder.Position = UDim2.fromScale(0.5, 0.56)
	holder.BackgroundTransparency = 1
	holder.ZIndex = 8
	holder.Parent = window
	local bar = PhaseBar.new(holder, skin.id)

	local badge = text(window, "Badge", "▶  HOVER TO PREVIEW", UDim2.fromScale(0.5, 0.1), UDim2.fromScale(0.03, 0.87), BLACK, 1)
	badge.Font = Enum.Font.GothamBold
	badge.TextColor3 = colors.bright
	badge.ZIndex = 12
	local tap = Instance.new("TextButton")
	tap.Name = "Tap"
	tap.Size = UDim2.fromScale(1, 1)
	tap.BackgroundTransparency = 1
	tap.Text = ""
	tap.ZIndex = 13
	tap.Parent = window

	text(f, "Name", string.upper(skin.name), UDim2.fromScale(0.58, 0.12), UDim2.fromScale(0.05, 0.675), colors.outline, 1.5)
	local blurb = text(f, "Blurb", skin.blurb, UDim2.fromScale(0.58, 0.15), UDim2.fromScale(0.05, 0.815), BLACK, 1)
	blurb.Font = Enum.Font.GothamBold
	blurb.TextColor3 = SUB_TEXT
	blurb.TextWrapped = true
	blurb.TextYAlignment = Enum.TextYAlignment.Top

	local action = Instance.new("TextButton")
	action.Name = "Action"
	action.Size = UDim2.fromScale(0.31, 0.17)
	action.Position = UDim2.fromScale(0.66, 0.73)
	action.BackgroundColor3 = colors.button
	action.AutoButtonColor = false
	action.Font = FONT
	action.TextScaled = true
	action.TextColor3 = Theme.text
	action.Text = ""
	action.ZIndex = 8
	action.Parent = f
	corner(action, 0.3)
	local actionEdge = edge(action, colors.outline, 1.5, 0)
	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0.2, 0)
	pad.PaddingBottom = UDim.new(0.2, 0)
	pad.PaddingLeft = UDim.new(0.06, 0)
	pad.PaddingRight = UDim.new(0.06, 0)
	pad.Parent = action
	Motion.centre(action)
	Motion.button(action)

	local card: Card = {
		skin = skin,
		colors = colors,
		slot = slot,
		frame = f,
		edge = stroke,
		bar = bar,
		badge = badge,
		action = action,
		actionEdge = actionEdge,
		t = 0,
		playing = nil,
	}
	table.insert(list.cards, card)

	local function fit()
		local width = window.AbsoluteSize.X * BAR_WIDTH
		if width > 0 then
			holder.Size = UDim2.fromOffset(math.floor(width), math.max(6, math.floor(width / BAR_ASPECT)))
			if not card.playing then
				PhaseBar.pose(bar, 0.62, false)
			end
		end
	end
	window:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	fit()

	f.MouseEnter:Connect(function()
		play(list, card, "hover")
	end)
	f.MouseLeave:Connect(function()
		if card.playing == "hover" then
			rest(card)
		end
	end)
	tap.Activated:Connect(function()
		if card.playing == "tap" then
			rest(card)
		else
			play(list, card, "tap")
		end
	end)
	action.Activated:Connect(function()
		local view = list.view
		if not view then
			return
		end
		local owned = skin.id == HudSkins.CLASSIC or table.find(view.ownedSkins, skin.id) ~= nil
		if not owned then
			Remotes.Shop:FireServer("buySkin", skin.id)
		elseif view.equippedSkin ~= skin.id then
			Remotes.Shop:FireServer("equipSkin", skin.id)
		elseif list.shop then
			Remotes.Shop:FireServer("equipSkin", HudSkins.CLASSIC) -- press again to take it off
		end
	end)
end

-- Build the tab's page inside a shop-sized panel.
function SkinCards.new(panel: Frame, shop: boolean): SkinCards
	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = "GuiSkins"
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.ScrollBarThickness = 4
	scroll.ScrollingDirection = Enum.ScrollingDirection.Y
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.CanvasSize = UDim2.new()
	scroll.Size = UDim2.fromScale(0.96, 0.76)
	scroll.Position = UDim2.fromScale(0.02, 0.225)
	scroll.ZIndex = 6
	scroll.Parent = panel
	Skin.bind(function(colors)
		scroll.ScrollBarImageColor3 = colors.edge
	end)
	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0, 6)
	pad.PaddingLeft = UDim.new(0, 6) -- room for a card to swell without being cut off
	pad.PaddingRight = UDim.new(0.02, 0)
	pad.PaddingBottom = UDim.new(0, 8)
	pad.Parent = scroll
	local grid = Instance.new("UIGridLayout")
	grid.CellSize = UDim2.new(0.485, 0, 0, 160)
	grid.CellPadding = UDim2.new(0.02, 0, 0, 10)
	grid.SortOrder = Enum.SortOrder.LayoutOrder
	grid.Parent = scroll
	-- Cell height in pixels (a 0 height would collapse the cards): two rows fill the view.
	local function sizeCells()
		local h = scroll.AbsoluteSize.Y
		if h > 0 then
			grid.CellSize = UDim2.new(0.485, 0, 0, math.floor((h - 6 - 8 - 10) / 2))
		end
	end
	scroll:GetPropertyChangedSignal("AbsoluteSize"):Connect(sizeCells)
	sizeCells()

	local list: SkinCards = { scroll = scroll, cards = {}, shop = shop, view = nil }
	for i, skin in HudSkins.LIST do
		buildCard(list, skin, i)
	end
	return list
end

-- Stop every preview (the tab or the panel closed).
function SkinCards.stop(list: SkinCards)
	for _, card in list.cards do
		if card.playing then
			rest(card)
		end
	end
end

-- Cards rise into place one after another.
function SkinCards.cascade(list: SkinCards)
	list.scroll.CanvasPosition = Vector2.zero
	local shown: { GuiObject } = {}
	for _, card in list.cards do
		if card.slot.Visible then
			table.insert(shown, card.frame)
		end
	end
	Motion.cascade(shown, UDim2.fromScale(0, 0.3))
end

-- Run the previews that are on. Call every frame while the tab is open.
function SkinCards.step(list: SkinCards, dt: number)
	for _, card in list.cards do
		if card.playing then
			card.t += dt
			local meter, full, phasing = BarArt.demo(card.t)
			PhaseBar.update(card.bar, meter, full, phasing, dt, Motion.reduced())
		end
	end
end

function SkinCards.refresh(list: SkinCards, view: View)
	local before = list.view
	list.view = view
	for _, card in list.cards do
		local id = card.skin.id
		local owned = id == HudSkins.CLASSIC or table.find(view.ownedSkins, id) ~= nil
		local equipped = view.equippedSkin == id
		card.slot.Visible = list.shop or owned
		if before and equipped and before.equippedSkin ~= id then
			Motion.pop(card.action, 0.8)
			Motion.sheen(card.frame)
		end
		local action = card.action
		action.TextTransparency = 0
		card.actionEdge.Color = card.colors.outline
		action.BackgroundColor3 = card.colors.button
		if equipped then
			action.Text = "EQUIPPED ✓"
			action.BackgroundColor3 = EQUIPPED
			card.actionEdge.Color = Theme.giver
		elseif owned then
			action.Text = "EQUIP"
		else
			action.Text = `{card.skin.price} SHARDS`
			action.TextTransparency = if view.shards >= card.skin.price then 0 else 0.45
		end
		card.edge.Transparency = if equipped then 0 else 0.4
		card.edge.Thickness = if equipped then 2.5 else 1.5
	end
end

return SkinCards
