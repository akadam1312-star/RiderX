--!strict
-- Filming tools, for the owner of the game (and debug users). Their screen must look like
-- any other player's, so a viewer believes the video: nothing on it leads here. While
-- riding, F or three quick taps on the score open the panel, which has the debug menu,
-- spectating and the player lookup too (F in the main menu goes straight to that one). This also keeps the attempt counter that everyone sees (in the world:
-- client/AttemptView; small under the score: here), because its number is changed here.
--   ATTEMPT       tap the number to type any other, or - and +. The button beside it goes
--                 through OFF, COUNTS UP and STAYS (for retaking a shot).
--   START FROM    just before any tricky part, or a moment before your last crash
--   SLOW-MO       every crash plays again in slow motion
--   CLEAN SCREEN  client/Recording without a keyboard
-- Riding stops while the panel is open, and starts again when it closes. The server decides
-- who gets all this and where runs may start (server/FilmService).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AttemptView = require("./AttemptView")
local Attempts = require(ReplicatedStorage.Shared.Attempts)
local DebugUi = require("./DebugUi")
local FilmSpots = require(ReplicatedStorage.Shared.FilmSpots)
local Hud = require("./Hud")
local Infinite = require(ReplicatedStorage.Shared.Infinite)
local Look = require("./Look")
local LookupUi = require("./LookupUi")
local Motion = require("./Motion")
local Remotes = require("./Remotes")
local Skin = require("./Skin")
local Theme = require("./Theme")
local SpectateUi = require("./SpectateUi")
local Track = require(ReplicatedStorage.Shared.Track)
local UserInputService = game:GetService("UserInputService")
local Weekly = require(ReplicatedStorage.Shared.Weekly)

export type Callbacks = {
	isRiding: () -> boolean, -- not in the main menu
	canOpen: () -> string?, -- why not, or nil
	opened: () -> (),
	closed: () -> (), -- by hand or by picking a start
	toggleClean: () -> (), -- recording mode on or off
}

local FilmUi = {}

local OPEN_KEY = Enum.KeyCode.F
local TAPS, TAP_TIME = 3, 0.9 -- on the score, within so many seconds
local SCORE_WIDE, SCORE_LOW = 0.09, 0.14 -- its place: from the middle, and from the top

-- The counter sits under the score, inside a vertical crop from the middle of the screen
-- and clear of what TikTok puts over its edges. Infinite's score is bigger, with
-- the points for a section popping up under it.
local COUNTER_Y, COUNTER_Y_INFINITE = 0.108, 0.262

local MODE_TEXT: { [Attempts.Mode]: string } = { off = "OFF", up = "COUNTS UP", stay = "STAYS" }

local START, CRASH = "start", "crash" -- the places in the list that aren't a part

local allowed = false
local attempts = Attempts.new()
local slowMo = false
local spot = START -- which start is picked: START, CRASH, or a part's number as text
local hasCrash = false -- there's a crash on this level to go back to

local hudRef: Hud.Hud
local panel: Frame
local list: ScrollingFrame
local counter: TextLabel
local callbacks: Callbacks
local redraw: () -> () = function() end
local starts: { [string]: TextButton } = {}
local listed: Track.CompiledLevel? = nil -- the level the list is made for
local level: Track.CompiledLevel? = nil

function FilmUi.isAllowed(): boolean
	return allowed
end

function FilmUi.setAllowed()
	allowed = true
end

function FilmUi.isOpen(): boolean
	return panel ~= nil and Hud.isPanelOpen(panel)
end

function FilmUi.isSlowMo(): boolean
	return allowed and slowMo
end

-- A number was set for filming: keep help and readouts out of the picture.
function FilmUi.isFilming(): boolean
	return attempts.byHand
end

-- A run of your own started, at (x, y). `halfway`: further along, for filming. No words
-- there: a clip cut in at that point should look like the middle of a normal run.
function FilmUi.runStarted(current: Track.CompiledLevel, x: number, y: number, halfway: boolean)
	Attempts.started(attempts, current.def.id)
	-- The tutorial can't be lost, so there are no tries to count.
	counter.Text = if current.def.checkpoints then "" else Attempts.text(attempts)
	AttemptView.show(current, x, y, if halfway then "" else counter.Text)
	redraw()
end

-- `current` is on screen now, or a run started that isn't an attempt.
function FilmUi.showing(current: Track.CompiledLevel)
	level = current
	counter.Text = ""
	AttemptView.clear()
end

-- Once a frame. `x`: where the ride is, or nil when the riding screen isn't up.
function FilmUi.update(x: number?)
	local lv = level
	counter.Visible = x ~= nil and counter.Text ~= "" and not AttemptView.isNear(x)
	counter.Position = UDim2.fromScale(0.5, if lv and Weekly.isEndless(lv.def.id) then COUNTER_Y_INFINITE else COUNTER_Y)
end

function FilmUi.finished()
	Attempts.finished(attempts)
end

-- The run was broken off by opening the panel.
function FilmUi.brokenOff()
	Attempts.forget(attempts)
end

function FilmUi.moved()
	Attempts.moved(attempts)
end

function FilmUi.crashed()
	hasCrash = true
end

-- Another level (or the menu): runs start at the start again.
function FilmUi.levelChanged()
	AttemptView.clear()
	hasCrash = false
	if spot ~= START then
		spot = START
		Remotes.Film:FireServer("off")
	end
end

local function pick(id: string)
	local lv = level
	if not lv or (id == CRASH and not hasCrash) then
		return
	end
	if id == START then
		Remotes.Film:FireServer("off")
	elseif id == CRASH then
		Remotes.Film:FireServer("crash")
	else
		Remotes.Film:FireServer("part", lv.def.id, tonumber(id))
	end
	spot = id
	redraw()
	Hud.closePanels(hudRef) -- and ride
end

-- One button per place to start.
local function fillList()
	local lv = level
	if not lv or listed == lv then
		return
	end
	-- An infinite road is new every run, but its sections stay the same.
	local was = listed
	listed = lv
	if was and was.def.id == lv.def.id then
		return
	end
	for _, b in starts do
		(b.Parent :: Instance):Destroy() -- its slot
	end
	table.clear(starts)
	local order = 0
	local function add(id: string, text: string)
		order += 1
		local slot = Motion.slot(list, id, order)
		slot.ZIndex = 7
		local b = Look.newButton(slot, "Start", text, UDim2.fromScale(1, 1), UDim2.new(), Skin.colors().outline, false)
		b.TextXAlignment = Enum.TextXAlignment.Left
		b.Activated:Connect(function()
			if FilmUi.isOpen() then -- not while it slides away
				pick(id)
			end
		end)
		starts[id] = b
	end
	add(START, "THE START")
	add(CRASH, "JUST BEFORE MY LAST CRASH")
	if lv.def.id == Infinite.ID then
		for _, i in FilmSpots.sections() do
			add(tostring(i), string.upper(Infinite.CHUNKS[i].name))
		end
	else
		for i, part in FilmSpots.parts(lv) do
			local percent = math.floor(100 * (part.x0 - lv.def.startX) / (lv.def.finishX - lv.def.startX))
			add(tostring(i), `{part.name}   {percent}%`)
		end
	end
	list.CanvasPosition = Vector2.zero
end

local function card(name: string, y: number, height: number): Frame
	local f = Instance.new("Frame")
	f.Name = name
	f.Size = UDim2.fromScale(0.45, height)
	f.Position = UDim2.fromScale(0.03, y)
	f.BackgroundColor3 = Look.CARD
	f.ZIndex = 6
	f.Parent = panel
	local edge, light = Look.card(f, Skin.colors().outline, 0.2)
	light.BackgroundTransparency = 0.85
	Skin.bind(function(colors)
		edge.Color = colors.outline
		light.BackgroundColor3 = colors.outline
	end)
	return f
end

local function paint(b: TextButton, lit: boolean)
	Look.paint(b, if lit then Skin.colors().outline else Look.SUB, lit)
	local edge = b:FindFirstChildOfClass("UIStroke") :: UIStroke?
	if edge then
		edge.Color = if lit then Skin.colors().bright else Look.SUB
	end
end

local function buildAttempts()
	local f = card("Attempts", 0.17, 0.4)
	Look.text(f, "Name", "ATTEMPT", UDim2.fromScale(0.42, 0.2), UDim2.fromScale(0.05, 0.1))
	local mode = Look.newButton(f, "Mode", "", UDim2.fromScale(0.42, 0.27), UDim2.fromScale(0.54, 0.075), Look.SUB, false)
	local less = Look.newButton(f, "Less", "-", UDim2.fromScale(0.2, 0.46), UDim2.fromScale(0.04, 0.45), Look.SUB, false)
	local more = Look.newButton(f, "More", "+", UDim2.fromScale(0.2, 0.46), UDim2.fromScale(0.76, 0.45), Look.SUB, false)
	local box = Instance.new("TextBox")
	box.Name = "Number"
	box.Size = UDim2.fromScale(0.46, 0.46)
	box.Position = UDim2.fromScale(0.27, 0.45)
	box.BackgroundColor3 = Look.STEEL
	box.BorderSizePixel = 0
	box.FontFace = Look.NAME
	box.TextScaled = true
	box.TextColor3 = Theme.text
	box.ClearTextOnFocus = true
	box.PlaceholderText = "NUMBER"
	box.ZIndex = 8
	box.Parent = f
	Look.corner(box, 0.3)
	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0.1, 0)
	pad.PaddingBottom = UDim.new(0.1, 0)
	pad.Parent = box

	local function set(n: number)
		if attempts.mode == "off" then
			Attempts.nextMode(attempts) -- whoever sets a number wants to see it
		end
		Attempts.set(attempts, n)
		redraw()
	end
	mode.Activated:Connect(function()
		Attempts.nextMode(attempts)
		redraw()
	end)
	less.Activated:Connect(function()
		set(attempts.n - 1)
	end)
	more.Activated:Connect(function()
		set(attempts.n + 1)
	end)
	box.FocusLost:Connect(function()
		local n = Attempts.parse(box.Text)
		if n then
			set(n)
		else
			redraw()
		end
	end)
	return function()
		box.Text = tostring(attempts.n)
		mode.Text = MODE_TEXT[attempts.mode]
		paint(mode, attempts.mode ~= "off")
	end
end

local function switch(name: string, about: string, y: number, onTap: () -> ()): (boolean) -> ()
	local f = card(name, y, 0.17)
	Look.text(f, "Name", name, UDim2.fromScale(0.6, 0.4), UDim2.fromScale(0.05, 0.12))
	Look.quiet(f, "About", about, UDim2.fromScale(0.62, 0.27), UDim2.fromScale(0.05, 0.59), Look.SUB)
	local b = Look.newButton(f, "Switch", "", UDim2.fromScale(0.24, 0.66), UDim2.fromScale(0.72, 0.17), Look.SUB, false)
	b.Activated:Connect(function()
		onTap()
	end)
	return function(on: boolean)
		b.Text = if on then "ON" else "OFF"
		paint(b, on)
	end
end

local function buildList()
	Look.text(panel, "StartFrom", "START FROM", UDim2.fromScale(0.44, 0.05), UDim2.fromScale(0.52, 0.145))
	Look.quiet(panel, "About", "It waits there until you hold. Those runs don't count", UDim2.fromScale(0.45, 0.034), UDim2.fromScale(0.52, 0.202), Look.SUB)
	list = Instance.new("ScrollingFrame")
	list.Name = "Starts"
	list.Size = UDim2.fromScale(0.46, 0.7)
	list.Position = UDim2.fromScale(0.515, 0.25)
	list.BackgroundTransparency = 1
	list.BorderSizePixel = 0
	list.ScrollBarThickness = 5
	list.ScrollBarImageColor3 = Theme.track
	list.AutomaticCanvasSize = Enum.AutomaticSize.Y
	list.CanvasSize = UDim2.new()
	list.ZIndex = 6
	list.Parent = panel
	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0, 4)
	pad.PaddingBottom = UDim.new(0, 8)
	pad.PaddingLeft = UDim.new(0, 5)
	pad.PaddingRight = UDim.new(0, 12)
	pad.Parent = list
	local grid = Instance.new("UIGridLayout")
	grid.CellPadding = UDim2.fromOffset(0, 7)
	grid.SortOrder = Enum.SortOrder.LayoutOrder
	grid.Parent = list
	local function sizeCells()
		grid.CellSize = UDim2.new(1, 0, 0, math.max(32, math.floor(list.AbsoluteSize.Y * 0.13)))
	end
	list:GetPropertyChangedSignal("AbsoluteSize"):Connect(sizeCells)
	sizeCells()
end

local function open()
	local why = callbacks.canOpen()
	if why then
		Hud.showNotice(hudRef, why)
	else
		fillList()
		redraw()
		Hud.openPanel(hudRef, panel)
	end
end

function FilmUi.build(hud: Hud.Hud, cb: Callbacks)
	hudRef = hud
	callbacks = cb

	counter = Instance.new("TextLabel")
	counter.Name = "Attempt"
	counter.AnchorPoint = Vector2.new(0.5, 0)
	counter.Size = UDim2.fromScale(0.24, 0.036)
	counter.BackgroundTransparency = 1
	counter.FontFace = Look.NAME
	counter.TextScaled = true
	counter.TextColor3 = Theme.text
	counter.Text = ""
	counter.Visible = false
	counter.Parent = hud.gui

	local function toggle()
		if Hud.isAnyPanelOpen(hud) then
			Hud.closePanels(hud)
		elseif cb.isRiding() then
			open()
		end
	end
	local taps, firstTap = 0, 0
	UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
		if not allowed then
			return
		elseif input.KeyCode == OPEN_KEY then
			if processed then
				return
			elseif cb.isRiding() or Hud.isAnyPanelOpen(hud) then
				toggle()
			else
				LookupUi.open()
			end
		elseif input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			local screen = hud.gui.AbsoluteSize
			if math.abs(input.Position.X / screen.X - 0.5) > SCORE_WIDE or input.Position.Y / screen.Y > SCORE_LOW then
				taps = 0
				return
			end
			local now = os.clock()
			if taps == 0 or now - firstTap > TAP_TIME then
				taps, firstTap = 0, now
			end
			taps += 1
			if taps >= TAPS then
				taps = 0
				toggle()
			end
		end
	end)
	-- With a clean screen there's nothing to see in the corner, but it still opens the panel.
	local corner = Instance.new("TextButton")
	corner.Name = "FilmCorner"
	corner.AnchorPoint = Vector2.new(1, 0)
	corner.Position = UDim2.fromScale(1, 0)
	corner.Size = UDim2.fromScale(0.14, 0.24)
	corner.BackgroundTransparency = 1
	corner.Text = ""
	corner.Visible = false
	corner.Parent = hud.gui
	corner.Activated:Connect(function()
		open()
	end)
	hud.gui:GetAttributeChangedSignal("Recording"):Connect(function()
		corner.Visible = allowed and Hud.isRecording(hud)
		redraw()
	end)

	panel = Hud.panel(hud, "FilmPanel")
	panel.Size = UDim2.fromScale(0.66, 0.78)
	Look.text(panel, "Title", "FILM", UDim2.fromScale(0.5, 0.07), UDim2.fromScale(0.03, 0.035)).FontFace = Look.TITLE
	Look.header(panel, 0.2, 0.13)
	local debugButton = Look.newButton(panel, "Debug", "DEBUG", UDim2.fromScale(0.17, 0.08), UDim2.fromScale(0.58, 0.03), Look.SUB, false)
	debugButton.Activated:Connect(function()
		if FilmUi.isOpen() then
			DebugUi.open()
		end
	end)
	local lookup = Look.newButton(panel, "Players", "PLAYERS", UDim2.fromScale(0.18, 0.08), UDim2.fromScale(0.38, 0.03), Look.SUB, false)
	lookup.Activated:Connect(function()
		if FilmUi.isOpen() then
			LookupUi.open()
		end
	end)
	local spectate = Look.newButton(panel, "Spectate", "SPECTATE", UDim2.fromScale(0.2, 0.08), UDim2.fromScale(0.77, 0.03), Look.SUB, false)
	spectate.Activated:Connect(function()
		if FilmUi.isOpen() then
			SpectateUi.begin()
		end
	end)
	local drawAttempts = buildAttempts()
	local drawSlow = switch("SLOW-MO FAILS", "Every crash plays again, slowly", 0.59, function()
		slowMo = not slowMo
		redraw()
	end)
	local drawClean = switch("CLEAN SCREEN", "Tap the top right corner to get back here", 0.78, function()
		cb.toggleClean()
		if Hud.isRecording(hud) then
			Hud.closePanels(hud)
		end
	end)
	buildList()

	redraw = function()
		debugButton.Visible = DebugUi.isAllowed()
		lookup.Visible = LookupUi.isAllowed()
		spectate.Visible = SpectateUi.isAllowed()
		drawAttempts()
		drawSlow(slowMo)
		drawClean(Hud.isRecording(hud))
		for id, b in starts do
			paint(b, id == spot)
			b.TextTransparency = if id == CRASH and not hasCrash then 0.6 else 0
		end
	end
	Skin.bind(redraw)

	local wasOpen = false
	panel:GetAttributeChangedSignal("Open"):Connect(function()
		local isOpen = Hud.isPanelOpen(panel)
		if isOpen == wasOpen then
			return
		end
		wasOpen = isOpen
		if isOpen then
			cb.opened()
		else
			cb.closed()
		end
	end)
end

return FilmUi
