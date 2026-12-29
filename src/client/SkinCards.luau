--!strict
-- The GUI SKINS tab, shared by the shop and the inventory: a scrolling grid with a card
-- per skin, two a row. Each card has a window with the skin's real phase bar in it; hover
-- the card (or tap the window on touch) to watch it charge, fill up and go off. The shop
-- shows every skin that's on sale with its price, the inventory only the ones you own.
-- The server decides on buying and equipping; this only asks.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BarArt = require(ReplicatedStorage.Shared.BarArt)
local HudSkins = require(ReplicatedStorage.Shared.HudSkins)
local Season = require(ReplicatedStorage.Shared.Season)
local Look = require("./Look")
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
	light: Frame,
	halo: UIShadow,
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

local LIGHT = 0.6 -- transparency of a card's light at rest
local BLACK = Color3.new(0, 0, 0)
local BAR_WIDTH = 0.66 -- of the preview window
local BAR_ASPECT = 13

-- Text lit in this card's colours, whatever skin is on.
local function text(parent: Instance, name: string, value: string, size: UDim2, pos: UDim2, tint: Color3): TextLabel
	local l = Look.text(parent, name, value, size, pos)
	local g = Instance.new("UIGradient")
	g.Rotation = 90
	g.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
		ColorSequenceKeypoint.new(0.4, Color3.new(1, 1, 1)),
		ColorSequenceKeypoint.new(1, tint:Lerp(Color3.new(1, 1, 1), 0.35)),
	})
	g.Parent = l
	return l
end

local function rest(card: Card)
	card.playing = nil
	card.t = 0
	card.badge.Visible = true
	PhaseBar.pose(card.bar, 0.62, false)
	Motion.tween(card.light, Motion.QUICK, { BackgroundTransparency = LIGHT })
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
	Motion.tween(card.light, Motion.QUICK, { BackgroundTransparency = 0.1 })
	Motion.tween(Motion.scaleOf(card.frame), Motion.BOUNCE, { Scale = 1.02 })
end

local function buildCard(list: SkinCards, skin: HudSkins.Skin, order: number)
	local colors = Skin.colorsOf(skin)
	local f = Instance.new("Frame")
	f.Name = "Card"
	f.BackgroundColor3 = colors.panel:Lerp(colors.button, 0.9)
	f.Active = true
	f.ZIndex = 7
	local slot = Motion.slot(list.scroll, "Skin_" .. (if skin.id == "" then "classic" else skin.id), order)
	slot.ZIndex = 7
	Motion.fill(f, slot)
	local stroke, light = Look.card(f, colors.outline, 0.1)
	light.BackgroundTransparency = LIGHT
	local halo = Look.halo(f, Theme.giver, 16)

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
	Look.corner(window, 0.1)
	local label = text(window, "Label", "PHASE", UDim2.fromScale(0.5, 0.13), UDim2.fromScale(0.25, 0.1), colors.outline)
	label.TextXAlignment = Enum.TextXAlignment.Center
	local holder = Instance.new("Frame")
	holder.Name = "Bar"
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	holder.Position = UDim2.fromScale(0.5, 0.56)
	holder.BackgroundTransparency = 1
	holder.ZIndex = 8
	holder.Parent = window
	local bar = PhaseBar.new(holder, skin.id)

	local badge =
		Look.quiet(window, "Badge", "▶  HOVER TO PREVIEW", UDim2.fromScale(0.5, 0.1), UDim2.fromScale(0.03, 0.87), colors.bright)
	badge.ZIndex = 12
	local tap = Instance.new("TextButton")
	tap.Name = "Tap"
	tap.Selectable = false -- a controller plays it by being on the button below
	tap.Size = UDim2.fromScale(1, 1)
	tap.BackgroundTransparency = 1
	tap.Text = ""
	tap.ZIndex = 13
	tap.Parent = window

	if skin.season then
		local tag = text(
			window,
			"Limited",
			"LIMITED TIME  ·  UNTIL " .. Season.DATES[skin.season].untilText,
			UDim2.fromScale(0.94, 0.115),
			UDim2.fromScale(0.03, 0.03),
			colors.outline
		)
		tag.TextXAlignment = Enum.TextXAlignment.Center
		tag.ZIndex = 12
		label.Visible = false
	end

	text(f, "Name", string.upper(skin.name), UDim2.fromScale(0.58, 0.12), UDim2.fromScale(0.05, 0.675), colors.outline)
	local blurb = Look.quiet(f, "Blurb", skin.blurb, UDim2.fromScale(0.58, 0.15), UDim2.fromScale(0.05, 0.815), Look.SUB)
	blurb.TextWrapped = true
	blurb.TextYAlignment = Enum.TextYAlignment.Top

	local action, actionEdge =
		Look.newButton(f, "Action", "", UDim2.fromScale(0.31, 0.17), UDim2.fromScale(0.66, 0.73), colors.outline, false)

	local card: Card = {
		skin = skin,
		colors = colors,
		slot = slot,
		frame = f,
		edge = stroke,
		light = light,
		halo = halo,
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

	Motion.pointed(f, function()
		play(list, card, "hover")
	end, function()
		if card.playing == "hover" then
			rest(card)
		end
	end, action)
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
		-- What won't be here for long comes first.
		buildCard(list, skin, if skin.season then i - #HudSkins.LIST else i)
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
		-- Out of season the shop only shows a seasonal skin to those who have it.
		card.slot.Visible = owned or (list.shop and HudSkins.onSale(card.skin, workspace:GetServerTimeNow()))
		if before and equipped and before.equippedSkin ~= id then
			Motion.pop(card.action, 0.8)
			Motion.sheen(card.frame)
		end
		local action = card.action
		action.TextTransparency = 0
		local color, loud = card.colors.outline, false
		if equipped then
			action.Text = "EQUIPPED ✓"
			color = Theme.giver
		elseif owned then
			action.Text = "EQUIP"
		else
			-- Bright once you can afford it.
			loud = view.shards >= card.skin.price
			action.Text = `{card.skin.price} SHARDS`
			action.TextTransparency = if loud then 0 else 0.1
		end
		Look.paint(action, color, loud)
		card.actionEdge.Color = color
		card.edge.Color = if equipped then Theme.giver else card.colors.outline
		card.halo.Transparency = if equipped then 0.55 else 1
	end
end

return SkinCards
