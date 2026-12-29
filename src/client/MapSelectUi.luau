--!strict
-- The map select before a race. Every map is a tile with a small drawing of it
-- (shared/MapSketch), and the one you point at or pick flies past behind the screen for
-- real (RunController does that, through onPreview). Everyone's picks show as they're made.
-- The server runs the clock and settles the map (RaceService, shared/MapVote).
--
-- It has its own ScreenGui, and hides the HUD while it's up.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local GlassFx = require("./GlassFx")
local Hud = require("./Hud")
local LevelRegistry = require(ReplicatedStorage.Shared.LevelRegistry)
local Look = require("./Look")
local MapSketch = require(ReplicatedStorage.Shared.MapSketch)
local MapVote = require(ReplicatedStorage.Shared.MapVote)
local Motion = require("./Motion")
local SafeTop = require(ReplicatedStorage.Shared.SafeTop)
local Skin = require("./Skin")
local Theme = require("./Theme")
local TopBar = require("./TopBar")
local Track = require(ReplicatedStorage.Shared.Track)

export type Rider = { id: number, name: string }
export type Options = {
	seconds: number,
	riders: { Rider },
	first: string, -- the map to show until you point at one
	onPick: (levelId: string) -> (),
	onPreview: (levelId: string) -> (),
	onLeave: () -> (),
}

local MapSelectUi = {}

local WHITE = Color3.new(1, 1, 1)
local BLACK = Color3.new(0, 0, 0)
local COLUMNS = 10
local ROW_NAMES = { "EASY", "MEDIUM", "HARD" }
local TITLE_TOP = 0.05 -- of the part above the tray
local TRAY_TOP = 0.575 -- the rest of the screen is the view of the map
local LEFT, RIGHT = 0.03, 0.97
local TILES_LEFT = 0.095 -- after the row names
local HOVER_DELAY = 0.12 -- sweeping across the tiles doesn't load every map on the way
local SKETCHES_A_FRAME = 4
local LINE = 2 -- pixels
local URGENT = 3 -- seconds left when the clock turns red

-- You are the skin's colour; the others get these in turn.
local RIDER_COLORS = {
	Theme.star,
	Theme.hazardMoving,
	Color3.fromRGB(140, 112, 255),
	Theme.giver,
	Color3.fromRGB(255, 140, 60),
	Color3.fromRGB(235, 110, 210),
	Color3.fromRGB(120, 190, 255),
}
local ROLE_COLORS: { [MapSketch.Role]: Color3 } = {
	mover = Theme.mover:Lerp(WHITE, 0.25),
	crumble = Theme.crumble:Lerp(WHITE, 0.15),
	hazard = Theme.hazardMoving,
	spike = Theme.spike:Lerp(WHITE, 0.3),
	bar = Theme.spinBar:Lerp(WHITE, 0.25),
	zone = Theme.zone,
}

type Tile = { id: string, button: TextButton, edge: UIStroke, halo: UIShadow }
type RiderView = {
	id: number,
	name: string,
	color: Color3,
	chip: Frame,
	choice: TextLabel,
	mark: TextLabel, -- their initial, on the tile they picked
	pick: string?,
}

local gui: ScreenGui? = nil
local hudRef: Hud.Hud? = nil
local top: Frame
local tray: Frame
local title: TextLabel
local sub: TextLabel
local clock: TextLabel
local bar: Frame
local mapName: TextLabel
local cover: Frame -- darkens the maps that weren't chosen
local leave: TextButton
local tiles: { Tile } = {}
local tileOf: { [string]: Tile } = {}
local groundParts: { Frame | UIStroke } = {} -- these wear the skin's colour

local riders: { RiderView } = {}
local options: Options? = nil
local open = false
local picking = false
local myPick: string? = nil
local shown: string? = nil -- the map in the view
local token = 0 -- goes up whenever something scheduled should be dropped
local hoverToken = 0
local ticking: RBXScriptConnection? = nil

local function titleOf(id: string): string
	local level = LevelRegistry.get(id)
	return if level then level.def.name else id
end

-- "Level 7: Saws" -> "7  Saws"
local function shortName(id: string): string
	local name = string.gsub(titleOf(id), "^Level (%d+): ", "%1  ")
	return name
end

-- Draw a map into `frame`, which has the drawing's proportions.
local function drawSketch(frame: Frame, id: string)
	local level = LevelRegistry.get(id) :: Track.CompiledLevel
	local sketch = MapSketch.draw(level)
	local function part(name: string, role: MapSketch.Role): Frame
		local f = Instance.new("Frame")
		f.Name = name
		f.AnchorPoint = Vector2.new(0.5, 0.5)
		f.BorderSizePixel = 0
		f.BackgroundColor3 = ROLE_COLORS[role] or Skin.colors().outline
		f.ZIndex = 3
		return f
	end
	for _, l in sketch.lines do
		local f = part("Line", l.role)
		f.Position = UDim2.fromScale(l.x, l.y)
		f.Size = UDim2.new(l.length, 1, 0, LINE) -- a pixel longer, so corners have no gap
		f.Rotation = l.angle
		if l.role == "ground" then
			table.insert(groundParts, f)
		end
		f.Parent = frame
	end
	for _, c in sketch.circles do
		local f = part("Circle", c.role)
		f.Position = UDim2.fromScale(c.x, c.y)
		f.Size = UDim2.fromScale(2 * c.r, 2 * c.r * MapSketch.ASPECT)
		f.BackgroundTransparency = 1
		local round = Instance.new("UICorner")
		round.CornerRadius = UDim.new(0.5, 0)
		round.Parent = f
		local ring = Instance.new("UIStroke")
		ring.Thickness = LINE
		ring.Color = f.BackgroundColor3
		ring.Parent = f
		if c.role == "ground" then
			table.insert(groundParts, ring)
		end
		f.Parent = frame
	end
end

local function preview(id: string)
	local o = options
	if not open or shown == id or not o then
		return
	end
	shown = id
	mapName.Text = string.upper(titleOf(id))
	Motion.slideIn(mapName, UDim2.fromScale(-0.04, 0))
	o.onPreview(id)
end

-- Show `id` in a moment, unless something else is pointed at first.
local function previewSoon(id: string, delay: number)
	hoverToken += 1
	local mine = hoverToken
	task.delay(delay, function()
		if mine == hoverToken and picking then
			preview(id)
		end
	end)
end

-- How a tile looks: lit when it's yours (or the one the draw is on).
local function light(t: Tile, on: boolean)
	local color = Skin.colors().outline
	Motion.tween(t.button, Motion.QUICK, {
		BackgroundColor3 = if on then Look.CARD_HOVER:Lerp(color, 0.35) else Look.CARD,
	})
	t.halo.Color = color
	t.halo.Transparency = if on then 0.35 else 1
	t.edge.Color = if on then Skin.colors().bright else color
	t.edge.Transparency = if on then 0 else 0.45
end

-- Put everyone's initial on the tile they picked, from the top right corner.
local function placeMarks()
	local count: { [string]: number } = {}
	for _, r in riders do
		local pick = r.pick
		local tile = if pick then tileOf[pick] else nil
		r.choice.Text = if pick and tile then shortName(pick) elseif picking then "picking..." else "no pick"
		r.choice.TextColor3 = if tile then WHITE else Look.SUB
		if pick and tile then
			local n = count[pick] or 0
			count[pick] = n + 1
			local moved = r.mark.Parent ~= tile.button
			r.mark.Position = UDim2.new(1, -3 - 17 * (n % 3), 0, 3 + 17 * (n // 3))
			r.mark.Parent = tile.button
			if moved then
				Motion.pop(r.mark, 1.8)
			end
		else
			r.mark.Parent = nil
		end
	end
end

local function myView(): RiderView?
	local me = Players.LocalPlayer
	for _, r in riders do
		if me and r.id == me.UserId then
			return r
		end
	end
	return nil
end

local function pick(id: string)
	local o = options
	if not picking or not o or myPick == id then
		return
	end
	local before = if myPick then tileOf[myPick] else nil
	if before then
		light(before, false)
	end
	myPick = id
	light(tileOf[id], true)
	local mine = myView()
	if mine then
		mine.pick = id
	end
	placeMarks()
	hoverToken += 1
	preview(id)
	o.onPick(id)
end

local function buildTile(id: string, index: number, rows: number)
	local column, row = (index - 1) % COLUMNS, (index - 1) // COLUMNS
	local width = (RIGHT - TILES_LEFT) / COLUMNS
	local height = 1 / rows
	local b = Instance.new("TextButton")
	b.Name = id
	b.Text = ""
	b.AutoButtonColor = false
	b.BackgroundColor3 = Look.CARD
	b.BackgroundTransparency = 0.12
	b.BorderSizePixel = 0
	b.AnchorPoint = Vector2.new(0.5, 0.5)
	b.Position = UDim2.fromScale(TILES_LEFT + (column + 0.5) * width, (row + 0.5) * height)
	b.Size = UDim2.new(width, -6, height, -6)
	b.ZIndex = 2
	Look.corner(b, 0.2)
	local edge = Look.edge(b, Skin.colors().outline, 0.45)
	local halo = Look.halo(b, Skin.colors().outline, 16)
	local number = Look.text(b, "Number", tostring(index), UDim2.fromScale(0.3, 0.27), UDim2.fromScale(0.05, 0.05))
	number.ZIndex = 4
	b.Parent = tray
	Motion.button(b, { hover = 1.08, sheen = false })
	local tile: Tile = { id = id, button = b, edge = edge, halo = halo }
	local function point()
		if picking then
			previewSoon(id, HOVER_DELAY)
		end
	end
	b.MouseEnter:Connect(point)
	b.SelectionGained:Connect(point)
	b.MouseLeave:Connect(function()
		-- Back to your own pick when you're done looking around.
		local mine = myPick
		if picking and mine then
			previewSoon(mine, HOVER_DELAY * 3)
		end
	end)
	b:SetAttribute(Hud.PAD_FIRST, index == 1)
	b.Activated:Connect(function()
		pick(id)
	end)
	table.insert(tiles, tile)
	tileOf[id] = tile
end

-- The drawings are a few hundred small frames, so they're made a few tiles at a time.
local function drawFrom(i: number)
	for n = i, math.min(i + SKETCHES_A_FRAME - 1, #tiles) do
		local frame = Instance.new("Frame")
		frame.Name = "Sketch"
		frame.AnchorPoint = Vector2.new(0.5, 0.5)
		frame.Position = UDim2.fromScale(0.5, 0.55)
		frame.Size = UDim2.fromScale(0.92, 0.84)
		frame.BackgroundTransparency = 1
		frame.ZIndex = 3
		local shape = Instance.new("UIAspectRatioConstraint")
		shape.AspectRatio = MapSketch.ASPECT
		shape.Parent = frame
		drawSketch(frame, tiles[n].id)
		frame.Parent = tiles[n].button
	end
	if i + SKETCHES_A_FRAME <= #tiles then
		task.delay(0, drawFrom, i + SKETCHES_A_FRAME)
	end
end

-- A dark fade behind the text at the top and the tiles at the bottom.
local function shade(parent: Instance, name: string, size: UDim2, pos: UDim2, up: boolean)
	local f = Instance.new("Frame")
	f.Name = name
	f.Size = size
	f.Position = pos
	f.BackgroundColor3 = BLACK
	f.BorderSizePixel = 0
	f.ZIndex = 0
	local g = Instance.new("UIGradient")
	g.Rotation = if up then 270 else 90
	g.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.1),
		NumberSequenceKeypoint.new(0.6, 0.35),
		NumberSequenceKeypoint.new(1, 1),
	})
	g.Parent = f
	f.Parent = parent
end

local function layer(name: string, size: UDim2, pos: UDim2, parent: Instance): Frame
	local f = Instance.new("Frame")
	f.Name = name
	f.Size = size
	f.Position = pos
	f.BackgroundTransparency = 1
	f.Parent = parent
	return f
end

-- Built the first time it's needed.
local function build(): ScreenGui
	local g = Instance.new("ScreenGui")
	g.Name = "MapSelect"
	g.ResetOnSpawn = false
	g.IgnoreGuiInset = true
	g.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	g.DisplayOrder = 4 -- over the HUD, under the glass effects
	g.Enabled = false

	top = layer("Top", UDim2.fromScale(1, TRAY_TOP), UDim2.new(), g)
	-- Starts above the layer, which may be pushed down (below).
	shade(top, "Shade", UDim2.new(1, 0, 0.55, 100), UDim2.fromOffset(0, -100), false)
	title = Look.text(top, "Title", "PICK A MAP", UDim2.fromScale(0.36, 0.13), UDim2.fromScale(LEFT, TITLE_TOP))
	title.FontFace = Look.TITLE
	sub = Look.quiet(top, "Sub", "", UDim2.fromScale(0.4, 0.056), UDim2.fromScale(LEFT, 0.205), Look.SUB)
	clock = Look.text(top, "Clock", "", UDim2.fromScale(0.16, 0.2), UDim2.fromScale(0.42, 0.045))
	clock.FontFace = Look.TITLE
	clock.TextXAlignment = Enum.TextXAlignment.Center
	Motion.centre(clock)
	mapName = Look.text(top, "MapName", "", UDim2.fromScale(0.62, 0.115), UDim2.fromScale(LEFT, 0.84))
	mapName.FontFace = Look.TITLE
	leave = Look.newButton(
		top,
		"Leave",
		"LEAVE",
		UDim2.fromScale(0.1, 0.09),
		UDim2.fromScale(RIGHT - 0.1, 0.06),
		Theme.hazardMoving,
		false
	)
	-- The title starts under Roblox's own buttons.
	TopBar.bind(function(bar, screen)
		local push = SafeTop.push(bar, screen * TRAY_TOP, TITLE_TOP)
		top.Size = UDim2.new(1, 0, TRAY_TOP, -push)
		Motion.setHome(top, UDim2.fromOffset(0, push))
	end)
	leave.Activated:Connect(function()
		local o = options
		if picking and o then
			o.onLeave()
		end
	end)

	tray = layer("Tray", UDim2.fromScale(1, 0.98 - TRAY_TOP), UDim2.fromScale(0, TRAY_TOP), g)
	shade(tray, "Shade", UDim2.fromScale(1, 1.4), UDim2.fromScale(0, -0.35), true)
	bar = Instance.new("Frame")
	bar.Name = "Time"
	bar.BorderSizePixel = 0
	bar.Position = UDim2.new(LEFT, 0, 0, -8)
	bar.Size = UDim2.new(RIGHT - LEFT, 0, 0, 3)
	bar.ZIndex = 2
	bar.Parent = tray
	Look.halo(bar, WHITE, 10).Transparency = 0.4

	local rows = math.ceil(#MapVote.MAPS / COLUMNS)
	for row = 1, rows do
		local name = Look.quiet(
			tray,
			"Row",
			ROW_NAMES[row] or "",
			UDim2.fromScale(TILES_LEFT - LEFT - 0.008, 0.075),
			UDim2.fromScale(LEFT, (row - 0.5) / rows - 0.0375),
			Look.SUB
		)
		name.ZIndex = 2
	end
	for i, id in MapVote.MAPS do
		buildTile(id, i, rows)
	end
	cover = layer("Cover", UDim2.fromScale(1, 1.1), UDim2.fromScale(0, -0.03), tray)
	cover.BackgroundColor3 = BLACK
	cover.BorderSizePixel = 0
	cover.ZIndex = 10

	Skin.bind(function(colors)
		bar.BackgroundColor3 = colors.outline
		local halo = bar:FindFirstChild("Halo") :: UIShadow
		halo.Color = colors.outline
		for _, part in groundParts do
			if part:IsA("UIStroke") then
				(part :: UIStroke).Color = colors.outline
			else
				(part :: Frame).BackgroundColor3 = colors.outline
			end
		end
	end)
	g.Parent = (Players.LocalPlayer :: Player):WaitForChild("PlayerGui")
	drawFrom(1)
	return g
end

-- One chip per rider along the top: their name and what they've picked so far.
local function buildRiders(list: { Rider })
	for _, r in riders do
		r.chip:Destroy()
		r.mark:Destroy()
	end
	table.clear(riders)
	local me = Players.LocalPlayer
	local width = math.min(0.2, (RIGHT - LEFT) / math.max(#list, 1))
	local others = 0
	for i, rider in list do
		local mine = me ~= nil and rider.id == me.UserId
		if not mine then
			others += 1
		end
		local color = if mine then Skin.colors().bright else RIDER_COLORS[(others - 1) % #RIDER_COLORS + 1]
		local chip = Instance.new("Frame")
		chip.Name = "Rider"
		chip.BackgroundColor3 = Look.CARD
		chip.BackgroundTransparency = 0.15
		chip.BorderSizePixel = 0
		chip.Size = UDim2.new(width, -8, 0.15, 0)
		chip.Position = UDim2.fromScale(LEFT + (i - 1) * width, 0.32)
		chip.ZIndex = 2
		Look.corner(chip, 0.3)
		Look.edge(chip, color, 0.3)
		local stripe = Instance.new("Frame")
		stripe.Name = "Stripe"
		stripe.BackgroundColor3 = color
		stripe.BorderSizePixel = 0
		stripe.Size = UDim2.new(0, 3, 1, 0)
		stripe.ZIndex = 3
		stripe.Parent = chip
		local name = if mine then "YOU" else rider.name
		Look.text(chip, "Name", name, UDim2.fromScale(0.86, 0.34), UDim2.fromScale(0.08, 0.08), color:Lerp(WHITE, 0.45))
		local choice = Look.quiet(chip, "Choice", "", UDim2.fromScale(0.86, 0.34), UDim2.fromScale(0.08, 0.53), Look.SUB)
		chip.Parent = top
		Motion.slideIn(chip, UDim2.fromScale(-0.08, 0), 0.05 * i)

		local mark = Instance.new("TextLabel")
		mark.Name = "Mark"
		mark.AnchorPoint = Vector2.new(1, 0)
		mark.Size = UDim2.fromOffset(16, 16)
		mark.BackgroundColor3 = Look.bright(color)
		mark.BorderSizePixel = 0
		mark.FontFace = Look.LOUD
		mark.TextScaled = true
		mark.TextColor3 = Look.INK
		mark.Text = string.upper(utf8.char((utf8.codepoint(name, 1))))
		mark.ZIndex = 5
		Look.corner(mark, 0.3)
		table.insert(riders, { id = rider.id, name = rider.name, color = color, chip = chip, choice = choice, mark = mark })
	end
end

local function stopClock()
	local c = ticking
	if c then
		c:Disconnect()
		ticking = nil
	end
end

function MapSelectUi.isOpen(): boolean
	return open
end

-- The screen while there is something to pick on it.
function MapSelectUi.screen(): ScreenGui?
	return if picking then gui else nil
end

function MapSelectUi.open(hud: Hud.Hud, o: Options)
	local g = gui or build()
	gui = g
	hudRef = hud
	options = o
	token += 1
	hoverToken += 1
	open, picking = true, true
	myPick, shown = nil, nil
	for _, t in tiles do
		light(t, false)
		t.button.ZIndex = 2
	end
	cover.BackgroundTransparency = 1
	buildRiders(o.riders)
	placeMarks()
	title.Text = "PICK A MAP"
	sub.Text = if #o.riders == 1
		then "You race the ghosts of other players here"
		elseif #o.riders > 2
		then "Most votes wins. A tie is drawn."
		else "Different picks? One of the two is drawn."
	leave.Visible = true
	clock.Visible = true
	clock.TextColor3 = WHITE
	bar.Visible = true
	bar.Size = UDim2.new(RIGHT - LEFT, 0, 0, 3)
	Motion.tween(bar, TweenInfo.new(o.seconds, Enum.EasingStyle.Linear), { Size = UDim2.new(0, 0, 0, 3) })
	hud.gui.Enabled = false
	g.Enabled = true
	Motion.slideIn(top, UDim2.fromScale(0, -0.3))
	Motion.slideIn(tray, UDim2.fromScale(0, 0.5))
	preview(o.first)

	local ends = os.clock() + o.seconds
	local last = -1
	stopClock()
	ticking = RunService.Heartbeat:Connect(function()
		local left = math.max(0, math.ceil(ends - os.clock()))
		if left ~= last then
			last = left
			clock.Text = tostring(left)
			if left <= URGENT then
				clock.TextColor3 = Theme.hazardMoving:Lerp(WHITE, 0.25)
				Motion.pop(clock, 1.35)
			end
		end
	end)
end

-- What everyone has picked so far, by user id. Yours is already on the screen.
function MapSelectUi.setPicks(picks: { [number]: string })
	if not open then
		return
	end
	local me = Players.LocalPlayer
	for _, r in riders do
		if not picking or not me or r.id ~= me.UserId then
			local id = picks[r.id]
			r.pick = if id and tileOf[id] then id else nil
		end
	end
	placeMarks()
end

local function possessive(name: string): string
	return if name == "" then "Your" else `{name}'s`
end

local function reason(levelId: string, why: MapVote.Why): string
	if why == "agreed" then
		return if #riders == 1 then "Your pick" elseif #riders == 2 then "You both picked it" else "Everyone picked it"
	elseif why == "voted" then
		return "It got the most votes"
	elseif why == "only" then
		return "The only map anyone picked"
	elseif why == "random" then
		return "Nobody picked, so it's a random map"
	end
	local me = Players.LocalPlayer
	for _, r in riders do
		if r.pick == levelId then
			return `{possessive(if me and r.id == me.UserId then "" else r.name)} pick won the draw`
		end
	end
	return "Drawn from the picks"
end

-- Time's up: run through the picks if they differ, and land on the map that was drawn.
function MapSelectUi.reveal(levelId: string, why: MapVote.Why, seconds: number)
	local chosen = tileOf[levelId]
	if not open or not chosen then
		return
	end
	picking = false
	token += 1
	hoverToken += 1
	local mine = token
	stopClock()
	placeMarks()
	clock.Visible = false
	bar.Visible = false
	leave.Visible = false
	for _, t in tiles do
		light(t, false)
	end

	local function land()
		if mine ~= token then
			return
		end
		for _, t in tiles do
			light(t, t == chosen)
		end
		chosen.button.ZIndex = 11 -- above the cover
		Motion.tween(cover, Motion.SLIDE, { BackgroundTransparency = 0.35 })
		title.Text = "MAP CHOSEN"
		sub.Text = reason(levelId, why)
		Motion.slideIn(title, UDim2.fromScale(-0.04, 0))
		preview(levelId)
		Motion.pop(chosen.button, 1.3)
		GlassFx.celebrate(chosen.button)
	end

	-- What the light jumps between: the picks, or any tiles if there were none.
	local stops: { Tile } = {}
	if why == "drawn" then
		local picks: { string } = {}
		for _, r in riders do
			if r.pick then
				table.insert(picks, r.pick)
			end
		end
		for _, id in MapVote.leaders(picks) do
			local t = tileOf[id]
			if t then
				table.insert(stops, t)
			end
		end
	elseif why == "random" then
		for i = 0, 6 do
			table.insert(stops, tiles[(i * 11) % #tiles + 1])
		end
	end
	if #stops < 2 or Motion.reduced() then
		land()
		return
	end
	title.Text = "PICKING ONE..."
	sub.Text = ""
	-- Quick at first, slower towards the end, done with half of the time still to go.
	local hops = 7
	local lit: Tile? = nil
	for i = 1, hops do
		task.delay(seconds * 0.5 * ((i - 1) / hops) ^ 1.6, function()
			if mine ~= token then
				return
			end
			if lit then
				light(lit, false)
			end
			local t = stops[(i - 1) % #stops + 1]
			lit = t
			light(t, true)
		end)
	end
	task.delay(seconds * 0.5, land)
end

function MapSelectUi.close()
	if not open then
		return
	end
	open, picking = false, false
	token += 1
	hoverToken += 1
	options = nil
	stopClock()
	if hudRef then
		hudRef.gui.Enabled = true
	end
	local g = gui :: ScreenGui
	if Motion.reduced() then
		g.Enabled = false
		return
	end
	Motion.slideOut(top, UDim2.fromScale(0, -0.6))
	Motion.slideOut(tray, UDim2.fromScale(0, 0.6))
	local mine = token
	task.delay(0.2, function()
		if mine == token then
			g.Enabled = false
		end
	end)
end

return MapSelectUi
