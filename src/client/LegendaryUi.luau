--!strict
-- The shop's LEGENDARY tab. The three rides on sale this hour stand up front on
-- big cards, each with its price, how many were sold and what the next one will cost.
-- Once a day a mythic takes one of the three places, in red.
-- The rest wait in a row underneath; ones you own can be ridden from either place.
-- The rules are in shared/Market. The server decides on buying; this only asks, and sends
-- along the price it was showing so nobody pays more than they clicked on.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BikeView = require("./BikeView")
local Hud = require("./Hud")
local Market = require(ReplicatedStorage.Shared.Market)
local Motion = require("./Motion")
local Remotes = require("./Remotes")
local ShardsUi = require("./ShardsUi")
local Theme = require("./Theme")
local Vehicles = require(ReplicatedStorage.Shared.Vehicles)

export type View = { shards: number, owned: { string }, equipped: string }

type Card = {
	vehicle: Vehicles.Vehicle,
	order: number,
	slot: Frame, -- where the card belongs; the card moves inside it
	frame: TextButton,
	edge: UIStroke,
	view: BikeView.BikeView,
	preview: ViewportFrame,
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

local FONT = Enum.Font.GothamBlack
local GOLD = Color3.fromRGB(255, 190, 40)
local GOLD_CARD = Color3.fromRGB(34, 23, 3)
local GOLD_BUTTON = Color3.fromRGB(92, 62, 4)
local RED = Color3.fromRGB(255, 60, 70) -- mythics
local RED_CARD = Color3.fromRGB(38, 6, 10)
local RED_BUTTON = Color3.fromRGB(110, 14, 24)
local PITCH = "3 LEGENDARIES EVERY HOUR. EACH ONE SOLD MAKES THE NEXT 10% DEARER."
local MYTHIC_PITCH = "A MYTHIC IS IN, FOR THIS HOUR ONLY!"
local RISE = Color3.fromRGB(255, 120, 90) -- the price went up
local SUB_TEXT = Color3.fromRGB(225, 205, 165)
local DIM_TEXT = Color3.fromRGB(150, 140, 120)
local OWNED = Color3.fromRGB(0, 70, 80)
local RIDING = Color3.fromRGB(0, 60, 50)
local BLACK = Color3.new(0, 0, 0)
local BIG_TOP, BIG_HEIGHT = 0.11, 0.6
local SMALL_TOP, SMALL_HEIGHT = 0.78, 0.22
local GAP = 0.018
local PREVIEW_FOV = 7.5 -- closer in than the RIDES tab: these windows are wider

local cards: { Card } = {}
local timer: TextLabel? = nil
local pitch: TextLabel? = nil
local state: Market.State = { window = -1, sold = {} }
local lastView: View? = nil
local shownWindow = -1
local clock = 0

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

-- Text with its own thin dark stroke, so the bright global outline leaves it alone.
local function text(parent: Instance, name: string, value: string, size: UDim2, pos: UDim2, color: Color3): TextLabel
	local l = Instance.new("TextLabel")
	l.Name = name
	l.BackgroundTransparency = 1
	l.Size = size
	l.Position = pos
	l.Font = FONT
	l.TextScaled = true
	l.TextColor3 = color
	l.Text = value
	l.ZIndex = 9
	l.Parent = parent
	local s = Instance.new("UIStroke")
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	s.Color = BLACK
	s.Transparency = 0.5
	s.Thickness = 1
	s.Parent = l
	return l
end

local function isMythic(v: Vehicles.Vehicle): boolean
	return v.rarity == "Mythic"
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
	f.BackgroundTransparency = 0.1
	f.ZIndex = 7
	Motion.fill(f, slot)
	corner(f, 0.06)
	local stroke = edge(f, GOLD, 1.5, 0.35)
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
	local view = BikeView.new(false, v.id, world)
	BikeView.placeStatic(view, CFrame.new())

	local none = UDim2.new()
	local name = text(f, "Name", string.upper(v.name), none, none, Theme.text)
	local sold = text(f, "Sold", "", UDim2.fromScale(0.44, 0.06), UDim2.fromScale(0.06, 0.69), SUB_TEXT)
	sold.TextXAlignment = Enum.TextXAlignment.Left
	local next = text(f, "Next", "", UDim2.fromScale(0.44, 0.06), UDim2.fromScale(0.5, 0.69), DIM_TEXT)
	next.TextXAlignment = Enum.TextXAlignment.Right
	local status = text(f, "Status", "", UDim2.fromScale(0.9, 0.17), UDim2.fromScale(0.05, 0.79), DIM_TEXT)

	local action = Instance.new("TextButton")
	action.Name = "Action"
	action.Size = UDim2.fromScale(0.88, 0.16)
	action.Position = UDim2.fromScale(0.06, 0.79)
	action.BackgroundColor3 = GOLD_BUTTON
	action.AutoButtonColor = false
	action.Font = FONT
	action.TextScaled = true
	action.TextColor3 = Theme.text
	action.Text = ""
	action.ZIndex = 9
	action.Parent = f
	corner(action, 0.3)
	local actionEdge = edge(action, GOLD, 1.5, 0)
	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0.2, 0)
	pad.PaddingBottom = UDim.new(0.2, 0)
	pad.Parent = action
	Motion.centre(action)
	Motion.button(action)

	local card: Card = {
		vehicle = v,
		order = order,
		slot = slot,
		frame = f,
		edge = stroke,
		view = view,
		preview = preview,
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
	table.insert(cards, card)
	f.MouseEnter:Connect(function()
		card.hovered = true
	end)
	f.MouseLeave:Connect(function()
		card.hovered = false
	end)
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

-- Put this hour's three up front and the others in the row below.
local function arrange()
	local stock = Market.stock(shownWindow)
	local label = pitch
	if label then
		local mythic = Market.mythic(shownWindow) ~= nil
		label.Text = if mythic then MYTHIC_PITCH else PITCH
		label.TextColor3 = if mythic then RED else SUB_TEXT
	end
	local waiting = #cards - #stock
	local at = 0
	for _, c in cards do
		local place = table.find(stock, c.vehicle.id)
		c.big = place ~= nil
		c.shownSold = soldOf(c.vehicle.id)
		if place then
			local w = (1 - GAP * (Market.SLOTS - 1)) / Market.SLOTS
			c.slot.Size = UDim2.fromScale(w, BIG_HEIGHT)
			c.slot.Position = UDim2.fromScale((place - 1) * (w + GAP), BIG_TOP)
			c.preview.Size = UDim2.fromScale(0.94, 0.54)
			c.preview.Position = UDim2.fromScale(0.03, 0.03)
			c.name.Size = UDim2.fromScale(0.88, 0.1)
			c.name.Position = UDim2.fromScale(0.06, 0.57)
			c.name.Text = string.upper(c.vehicle.name)
		else
			local w = (1 - GAP * (waiting - 1)) / math.max(1, waiting)
			c.slot.Size = UDim2.fromScale(w, SMALL_HEIGHT)
			c.slot.Position = UDim2.fromScale(at * (w + GAP), SMALL_TOP)
			c.preview.Size = UDim2.fromScale(0.94, 0.54)
			c.preview.Position = UDim2.fromScale(0.03, 0.02)
			c.name.Size = UDim2.fromScale(0.92, 0.22)
			c.name.Position = UDim2.fromScale(0.04, 0.56)
			-- These cards are narrow: a long name goes on two lines.
			local name = string.upper(c.vehicle.name)
			c.name.Text = if #name > 12 then (string.gsub(name, " ", "\n")) else name
			at += 1
		end
		for _, part in { c.sold, c.next, c.action } :: { GuiObject } do
			part.Visible = c.big
		end
		c.status.Visible = not c.big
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
		local color = if mythic then RED else GOLD
		c.frame.BackgroundTransparency = if c.big or owned then 0.1 else 0.5
		c.edge.Color = if riding then Theme.giver else color
		c.edge.Thickness = if c.big then 2.5 else 1.5
		c.edge.Transparency = if c.big or riding then 0 elseif owned then 0.35 else 0.75
		c.preview.ImageTransparency = if c.big or owned then 0 else 0.45
		c.status.Text = if riding then "RIDING ✓" elseif owned then "RIDE" elseif mythic then "VERY RARE" else "NOT THIS HOUR"
		c.status.TextColor3 = if owned then Theme.text else DIM_TEXT

		local sold = soldOf(id)
		local price = Market.price(id, sold)
		local after = Market.price(id, sold + 1)
		c.sold.Text = if sold > 0 then `▲ {sold} SOLD` else "FRESH IN"
		c.next.Text = if after > price then `THEN {after}` else "TOP PRICE"
		local action = c.action
		if riding then
			action.Text = "RIDING ✓"
			action.BackgroundColor3 = RIDING
			c.actionEdge.Color = Theme.giver
			action.TextTransparency = 0
		elseif owned then
			action.Text = "RIDE"
			action.BackgroundColor3 = OWNED
			c.actionEdge.Color = Theme.outline
			action.TextTransparency = 0
		else
			action.Text = `{price} SHARDS`
			action.BackgroundColor3 = if mythic then RED_BUTTON else GOLD_BUTTON
			c.actionEdge.Color = color
			action.TextTransparency = if view.shards >= price then 0 else 0.35
		end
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
	local top = text(
		p,
		"Pitch",
		PITCH,
		UDim2.fromScale(0.68, 0.048),
		UDim2.fromScale(0, 0.028),
		SUB_TEXT
	)
	top.TextXAlignment = Enum.TextXAlignment.Left
	pitch = top
	local left = text(p, "Timer", "", UDim2.fromScale(0.3, 0.06), UDim2.fromScale(0.7, 0.022), GOLD)
	left.TextXAlignment = Enum.TextXAlignment.Right
	timer = left
	local rest = text(p, "Waiting", "BACK ANOTHER HOUR", UDim2.fromScale(0.4, 0.04), UDim2.fromScale(0, 0.73), DIM_TEXT)
	rest.TextXAlignment = Enum.TextXAlignment.Left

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
			if c.big == big then
				table.insert(list, c.frame)
			end
		end
	end
	Motion.cascade(list, UDim2.fromScale(0, 0.4))
end

-- Every frame while the tab is showing.
function LegendaryUi.step(dt: number)
	clock += dt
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
		if c.big or c.hovered then
			local t = clock + c.order * 1.7
			local turn = CFrame.Angles(0, math.sin(t * 0.9) * 0.75, 0)
			BikeView.placeStatic(c.view, CFrame.new(0, math.sin(t * 2.4) * 0.06, 0) * turn, 1, t)
		end
	end
end

return LegendaryUi
