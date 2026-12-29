--!strict
-- The shop's LEGENDARY tab. The three rides on sale this hour stand up front on
-- big cards, each with its price, how many were sold and what the next one will cost.
-- Once a day a mythic takes one of the three places, in red.
-- Around Christmas a Christmas ride may take one; those have a card only while they're in.
-- Any of the three can be in as a recolor for the hour: its card shows that instead.
-- The rest wait in a row underneath; ones you own can be ridden from either place.
-- The rules are in shared/Market. The server decides on buying; this only asks, and sends
-- along the price it was showing so nobody pays more than they clicked on.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BikeView = require("./BikeView")
local Hud = require("./Hud")
local Look = require("./Look")
local Market = require(ReplicatedStorage.Shared.Market)
local Motion = require("./Motion")
local Remotes = require("./Remotes")
local RideModels = require("./RideModels")
local Season = require(ReplicatedStorage.Shared.Season)
local ShardsUi = require("./ShardsUi")
local Theme = require("./Theme")
local Vehicles = require(ReplicatedStorage.Shared.Vehicles)

export type View = { shards: number, owned: { string }, equipped: string }

type Card = {
	base: Vehicles.Vehicle,
	vehicle: Vehicles.Vehicle, -- what it shows: `base`, or its recolor while that's in stock
	tag: Frame,
	order: number,
	slot: Frame, -- where the card belongs; the card moves inside it
	frame: TextButton,
	edge: UIStroke,
	light: Frame,
	halo: UIShadow,
	view: BikeView.BikeView?, -- built the first time the tab is looked at
	world: WorldModel,
	preview: ViewportFrame,
	pips: Frame,
	name: TextLabel,
	sold: TextLabel,
	next: TextLabel,
	action: TextButton,
	actionEdge: UIStroke,
	status: TextLabel, -- small cards: owned, or away
	big: boolean,
	hovered: boolean,
	shownSold: number,
}

local LegendaryUi = {}

local GOLD = Color3.fromRGB(255, 190, 40)
local GOLD_CARD = Color3.fromRGB(58, 42, 14)
local RED = Color3.fromRGB(255, 60, 70) -- mythics
local RED_CARD = Color3.fromRGB(64, 14, 20)
local PITCH = "3 LEGENDARIES EVERY HOUR. EACH ONE SOLD MAKES THE NEXT 10% DEARER."
local MYTHIC_PITCH = "A MYTHIC IS IN, FOR THIS HOUR ONLY!"
local RECOLOR_PITCH = "A RECOLORED LEGENDARY IS IN, FOR THIS HOUR ONLY!"
local MYTHIC_RECOLOR_PITCH = "A MYTHIC RECOLOR IS IN, FOR THIS HOUR ONLY!"
local CHRISTMAS_PITCH = "A CHRISTMAS NIGHTMARE IS IN, FOR THIS HOUR ONLY!"
local CHRISTMAS_TEASE = "CHRISTMAS NIGHTMARES TURN UP HERE UNTIL " .. Season.DATES[Market.CHRISTMAS].untilText
local FROST = Color3.fromRGB(190, 235, 255) -- anything about Christmas
local RISE = Color3.fromRGB(255, 120, 90) -- the price went up
local SUB_TEXT = Color3.fromRGB(225, 205, 165)
local DIM_TEXT = Color3.fromRGB(150, 140, 120)
local BIG_TOP, BIG_HEIGHT = 0.11, 0.6
local SMALL_TOP, SMALL_HEIGHT = 0.78, 0.22
local GAP = 0.018
local PREVIEW_FOV = 7.5 -- closer in than the RIDES tab: these windows are wider

local cards: { Card } = {}
local timer: TextLabel? = nil
local pitch: TextLabel? = nil
local tease: TextLabel? = nil -- shown while Christmas rides can turn up
local state: Market.State = { window = -1, sold = {} }
local lastView: View? = nil
local shownWindow = -1
local clock = 0

local function isMythic(v: Vehicles.Vehicle): boolean
	return v.rarity == "Mythic"
end

-- A recolor's card is lit in its own colours.
local function colorOf(v: Vehicles.Vehicle): Color3
	local rims = v.rims
	if rims then
		return Color3.fromRGB(rims[1], rims[2], rims[3])
	end
	return if isMythic(v) then RED else GOLD
end

-- The flag on a card: that it's a recolor, or a Christmas ride.
local function paintTag(c: Card)
	local v = c.vehicle
	local words = c.tag:FindFirstChild("Text") :: TextLabel
	words.Text = if v.recolorOf then "RECOLOR" else "CHRISTMAS"
	Look.paintRecolorTag(c.tag, if v.recolorOf then colorOf(v) else FROST, Color3.fromRGB(v.accent[1], v.accent[2], v.accent[3]))
end

-- Have a card show `v`, its own ride or that one's recolor.
local function show(c: Card, v: Vehicles.Vehicle)
	if c.vehicle == v then
		return
	end
	c.vehicle = v
	local old = c.view
	if old then
		BikeView.destroy(old) -- `fillPreviews` puts the new one in
		c.view = nil
	end
	c.light.BackgroundColor3 = colorOf(v)
	paintTag(c)
end

local function currentWindow(): number
	return Market.window(workspace:GetServerTimeNow())
end

-- Sales this hour (none yet, if the server's news is still about the last one).
local function soldOf(id: string): number
	return if state.window == shownWindow then state.sold[id] or 0 else 0
end

local function owns(id: string): boolean
	local view = lastView
	return view ~= nil and table.find(view.owned, id) ~= nil
end

local function press(hud: Hud.Hud, c: Card)
	local view = lastView
	if not view then
		return
	end
	local id = c.vehicle.id
	if owns(id) then
		if view.equipped ~= id then
			Remotes.Shop:FireServer("equip", id)
		end
	elseif not c.big then
		Motion.wobble(c.frame, 3) -- not in stock
	else
		local price = Market.price(id, soldOf(id))
		if view.shards < price then
			ShardsUi.open(hud, price - view.shards)
		else
			Remotes.Shop:FireServer("buyLegendary", id, price)
		end
	end
end

local function buildCard(hud: Hud.Hud, parent: Frame, v: Vehicles.Vehicle, order: number)
	local slot = Motion.slot(parent, v.id, order)
	slot.ZIndex = 7
	local f = Instance.new("TextButton")
	f.Name = "Card"
	f.Text = ""
	f.AutoButtonColor = false
	f.BackgroundColor3 = if isMythic(v) then RED_CARD else GOLD_CARD
	f.ZIndex = 7
	Motion.fill(f, slot)
	local color = if isMythic(v) then RED else GOLD
	local stroke, light = Look.card(f, color, 0.1)
	local halo = Look.halo(f, color, 22)
	local pips = Look.pips(f, Vehicles.RARITY_PIPS[v.rarity], color, 9, 9)
	Motion.button(f, { hover = 1.02 })

	local preview = Instance.new("ViewportFrame")
	preview.Name = "Preview"
	preview.BackgroundTransparency = 1
	preview.Ambient = Color3.fromRGB(150, 150, 160)
	preview.LightColor = Color3.new(1, 1, 1)
	preview.ZIndex = 8
	preview.Parent = f
	local world = Instance.new("WorldModel")
	world.Parent = preview
	BikeView.previewCamera(preview).FieldOfView = PREVIEW_FOV

	local none = UDim2.new()
	local name = Look.text(f, "Name", string.upper(v.name), none, none, Theme.text)
	name.TextXAlignment = Enum.TextXAlignment.Center
	local sold = Look.quiet(f, "Sold", "", UDim2.fromScale(0.44, 0.06), UDim2.fromScale(0.06, 0.69), SUB_TEXT)
	local next = Look.quiet(f, "Next", "", UDim2.fromScale(0.44, 0.06), UDim2.fromScale(0.5, 0.69), DIM_TEXT)
	next.TextXAlignment = Enum.TextXAlignment.Right
	local status = Look.quiet(f, "Status", "", UDim2.fromScale(0.9, 0.17), UDim2.fromScale(0.05, 0.79), DIM_TEXT)
	status.TextXAlignment = Enum.TextXAlignment.Center

	local action, actionEdge = Look.newButton(f, "Action", "", UDim2.fromScale(0.88, 0.16), UDim2.fromScale(0.06, 0.79), color, true)
	action.ZIndex = 9

	local tag = Look.recolorTag(f, 9)
	tag.Visible = false
	local card: Card = {
		base = v,
		vehicle = v,
		tag = tag,
		order = order,
		slot = slot,
		frame = f,
		edge = stroke,
		light = light,
		halo = halo,
		view = nil,
		world = world,
		preview = preview,
		pips = pips,
		name = name,
		sold = sold,
		next = next,
		action = action,
		actionEdge = actionEdge,
		status = status,
		big = false,
		hovered = false,
		shownSold = 0,
	}
	paintTag(card)
	table.insert(cards, card)
	Motion.pointed(f, function()
		card.hovered = true
	end, function()
		card.hovered = false
	end, action)
	-- Big cards buy through their button only, so a stray click never spends shards.
	f.Activated:Connect(function()
		if not card.big then
			press(hud, card)
		end
	end)
	action.Activated:Connect(function()
		press(hud, card)
	end)
end

-- The place a ride has in the stock, in its own paint or its recolor.
local function inStock(rideId: string, stock: { string }): number?
	for i, id in stock do
		if Vehicles.baseId(id) == rideId then
			return i
		end
	end
	return nil
end

-- Put this hour's three up front and the others in the row below.
local function arrange()
	local stock = Market.stock(shownWindow)
	local label = pitch
	if label then
		local christmas = Market.christmas(shownWindow) ~= nil
		local mythic = Market.mythic(shownWindow) ~= nil
		label.Text = if christmas then CHRISTMAS_PITCH elseif mythic then MYTHIC_PITCH else PITCH
		label.TextColor3 = if christmas then FROST elseif mythic then RED else SUB_TEXT
		for _, id in stock do
			local v = Vehicles.get(id)
			if v and v.recolorOf and not christmas and (isMythic(v) or not mythic) then
				label.Text = if mythic then MYTHIC_RECOLOR_PITCH else RECOLOR_PITCH
				label.TextColor3 = colorOf(v):Lerp(Theme.text, 0.35)
			end
		end
	end
	local hint = tease
	if hint then
		hint.Visible = Season.isOn(Market.CHRISTMAS, shownWindow * Market.ROTATE_SECONDS)
	end
	local waiting = -#stock
	for _, c in cards do
		if not c.base.season or inStock(c.base.id, stock) then
			waiting += 1
		end
	end
	local at = 0
	for _, c in cards do
		local place = inStock(c.base.id, stock)
		local shown = if place then Vehicles.get(stock[place]) or c.base else c.base
		show(c, shown)
		c.tag.Visible = shown.recolorOf ~= nil or shown.season ~= nil
		c.slot.Visible = place ~= nil or not c.base.season
		if not c.slot.Visible then
			c.big = false
			continue
		end
		c.big = place ~= nil
		c.shownSold = soldOf(c.vehicle.id)
		if place then
			local w = (1 - GAP * (Market.SLOTS - 1)) / Market.SLOTS
			c.slot.Size = UDim2.fromScale(w, BIG_HEIGHT)
			c.slot.Position = UDim2.fromScale((place - 1) * (w + GAP), BIG_TOP)
			c.preview.Size = UDim2.fromScale(0.94, 0.54)
			c.preview.Position = UDim2.fromScale(0.03, 0.03)
			c.name.Size = UDim2.fromScale(0.88, 0.125)
			c.name.Position = UDim2.fromScale(0.06, 0.56)
			c.name.Text = string.upper(c.vehicle.name)
		else
			local w = (1 - GAP * (waiting - 1)) / math.max(1, waiting)
			c.slot.Size = UDim2.fromScale(w, SMALL_HEIGHT)
			c.slot.Position = UDim2.fromScale(at * (w + GAP), SMALL_TOP)
			c.preview.Size = UDim2.fromScale(0.94, 0.54)
			c.preview.Position = UDim2.fromScale(0.03, 0.02)
			c.name.Size = UDim2.fromScale(0.92, 0.25)
			c.name.Position = UDim2.fromScale(0.04, 0.56)
			-- These cards are narrow: a long name goes on two lines.
			local name = string.upper(c.vehicle.name)
			c.name.Text = if #name > 12 then (string.gsub(name, " ", "\n")) else name
			at += 1
		end
		for _, part in { c.sold, c.next, c.action, c.pips } :: { GuiObject } do
			part.Visible = c.big
		end
		c.status.Visible = not c.big
		c.frame.Selectable = not c.big -- a controller goes to the button on a big card
	end
end

local function draw()
	local view = lastView
	if not view then
		return
	end
	for _, c in cards do
		local id = c.vehicle.id
		local owned, riding = owns(id), view.equipped == id
		local mythic = isMythic(c.vehicle)
		local color = colorOf(c.vehicle)
		-- What's on sale stands in the light; the rest wait in the dark.
		c.frame.BackgroundTransparency = if c.big or owned then 0 else 0.45
		c.light.BackgroundTransparency = if c.big then 0.1 elseif owned then 0.45 else 0.85
		c.edge.Color = if riding then Theme.giver else color
		c.edge.Transparency = if c.big or owned then 0.1 else 0.6
		c.halo.Color = c.edge.Color
		c.halo.Transparency = if riding then 0.5 elseif c.big then 0.72 else 1
		c.preview.ImageTransparency = if c.big or owned then 0 else 0.45
		c.status.Text = if riding then "RIDING ✓" elseif owned then "RIDE" elseif mythic then "VERY RARE" else "NOT THIS HOUR"
		c.status.TextColor3 = if owned then Theme.text else DIM_TEXT

		local sold = soldOf(id)
		local price = Market.price(id, sold)
		local after = Market.price(id, sold + 1)
		c.sold.Text = if sold > 0 then `▲ {sold} SOLD` else "FRESH IN"
		c.next.Text = if after > price then `THEN {after}` else "TOP PRICE"
		local action = c.action
		local paint, loud = color, false
		action.TextTransparency = 0
		if riding then
			action.Text = "RIDING ✓"
			paint = Theme.giver
		elseif owned then
			action.Text = "RIDE"
			paint = Theme.text
		else
			-- Bright once you can afford it.
			loud = view.shards >= price
			action.Text = `{price} SHARDS`
		end
		Look.paint(action, paint, loud)
		c.actionEdge.Color = paint
		if c.big and sold > c.shownSold and not owned then
			-- Somebody just bought one: the price jumps.
			Motion.pop(action, 1.15)
			c.sold.TextColor3 = RISE
			Motion.tween(c.sold, TweenInfo.new(1.6), { TextColor3 = SUB_TEXT })
		end
		c.shownSold = sold
	end
end

-- Build the tab's page inside the shop panel.
function LegendaryUi.build(hud: Hud.Hud, panel: Frame): Frame
	local p = Instance.new("Frame")
	p.Name = "Legendaries"
	p.BackgroundTransparency = 1
	p.Size = UDim2.fromScale(0.94, 0.745)
	p.Position = UDim2.fromScale(0.03, 0.225)
	p.ZIndex = 6
	p.Parent = panel
	local top = Look.quiet(
		p,
		"Pitch",
		PITCH,
		UDim2.fromScale(0.68, 0.048),
		UDim2.fromScale(0, 0.028),
		SUB_TEXT
	)
	pitch = top
	local left = Look.text(p, "Timer", "", UDim2.fromScale(0.3, 0.06), UDim2.fromScale(0.7, 0.022), GOLD)
	left.TextXAlignment = Enum.TextXAlignment.Right
	timer = left
	Look.quiet(p, "Waiting", "BACK ANOTHER HOUR", UDim2.fromScale(0.4, 0.04), UDim2.fromScale(0, 0.73), DIM_TEXT)
	local hint = Look.quiet(p, "Christmas", CHRISTMAS_TEASE, UDim2.fromScale(0.58, 0.04), UDim2.fromScale(0.42, 0.73), FROST)
	hint.TextXAlignment = Enum.TextXAlignment.Right
	tease = hint

	for _, v in Vehicles.LIST do
		if Market.isTraded(v) then
			buildCard(hud, p, v, #cards + 1)
		end
	end
	shownWindow = currentWindow()
	arrange()
	Remotes.Market.OnClientEvent:Connect(function(news: Market.State)
		state = news
		draw()
	end)
	return p
end

function LegendaryUi.refresh(view: View)
	local before = lastView
	lastView = view
	draw()
	for _, c in cards do
		if before and owns(c.vehicle.id) and not table.find(before.owned, c.vehicle.id) then
			Motion.pop(c.frame, 0.85) -- just got it
			Motion.sheen(c.frame)
		end
	end
end

-- The cards rise into place, the three on sale first.
function LegendaryUi.cascade()
	local list: { GuiObject } = {}
	for _, big in { true, false } do
		for _, c in cards do
			if c.big == big and c.slot.Visible then
				table.insert(list, c.frame)
			end
		end
	end
	Motion.cascade(list, UDim2.fromScale(0, 0.4))
end

-- Put the next missing ride in its window, one a frame, the ones on sale first.
local function fillPreviews()
	for _, big in { true, false } do
		for _, c in cards do
			if c.big == big and c.slot.Visible and not c.view then
				local view = BikeView.new(false, c.vehicle.id, c.world)
				BikeView.placeStatic(view, CFrame.new())
				c.view = view
				return
			end
		end
	end
	-- Swap in the real models as they are made (see ShopUi).
	local ids: { string } = {}
	for _, big in { true, false } do
		for _, c in cards do
			if c.view and BikeView.refreshStatic(c.view) then
				return
			elseif c.big == big and c.slot.Visible then
				table.insert(ids, c.vehicle.id)
			end
		end
	end
	RideModels.show(ids)
end

-- Every frame while the tab is showing.
function LegendaryUi.step(dt: number)
	clock += dt
	fillPreviews()
	local now = workspace:GetServerTimeNow()
	local label = timer
	if label then
		local left = math.ceil(Market.secondsLeft(now))
		local value = string.format("NEW CARS IN %d:%02d", left // 60, left % 60)
		if label.Text ~= value then
			label.Text = value
		end
	end
	if Market.window(now) ~= shownWindow then
		shownWindow = Market.window(now)
		arrange()
		draw()
		LegendaryUi.cascade()
	end
	if Motion.reduced() then
		return
	end
	-- The three on sale turn slowly on show, each at its own moment; the others only
	-- under the cursor, which keeps them cheap to draw.
	for _, c in cards do
		local view = c.view
		if view and (c.big or c.hovered) then
			local t = clock + c.order * 1.7
			local turn = CFrame.Angles(0, math.sin(t * 0.9) * 0.75, 0)
			local at = CFrame.new(0, math.sin(t * 2.4) * 0.06, 0) * turn
			BikeView.placeStatic(view, at, 1, t)
			BikeView.showWorn(view, at, dt)
		elseif view then
			BikeView.hideWorn(view)
		end
	end
end

return LegendaryUi
