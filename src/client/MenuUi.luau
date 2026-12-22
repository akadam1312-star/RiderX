--!strict
-- Main menu: the glowing title and a stack of neon cards down the left, over the start of a level with the
-- bike parked. While it is open the in-game HUD is hidden and no run is going; the MENU
-- button (top left, during play) brings it back.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage.Shared.Config)
local DebugUi = require("./DebugUi")
local Hud = require("./Hud")
local Motion = require("./Motion")
local Theme = require("./Theme")
local UiMotion = require(ReplicatedStorage.Shared.UiMotion)

export type Callbacks = {
	play: () -> (),
	infinite: () -> (),
	menu: () -> (), -- the in-game MENU button
}

local MenuUi = {}

local FONT = Enum.Font.GothamBlack

-- Everything on the HUD that belongs to riding, hidden while the menu is up. Panels,
-- the duel invite and notices stay, and so do shards and player level.
local RIDE_HUD = {
	"Title",
	"LevelName",
	"Score",
	"Timer",
	"Best",
	"Flips",
	"Popup",
	"PhaseMeter",
	"PhaseLabel",
	"Message",
	"SubMessage",
	"Hint",
	"PhaseButton",
	"LevelsButton",
	"ShopButton",
	"RaceButton",
	"DebugButton",
	"MusicButton",
	"AchievementsButton",
	"InventoryButton",
	"MenuButton",
}
-- These sweep in one after another when a ride starts.
local TOP_BUTTONS = { "LevelsButton", "ShopButton", "RaceButton", "DebugButton", "MusicButton", "AchievementsButton", "InventoryButton" }
local ABOVE_SHADE = { "Shards", "PlayerLevel", "XpBar" }
-- Menu entries that just open an existing panel, by the panel's name.
local PANEL_BUTTONS = {
	{ text = "LEVELS", sub = "Pick any level you've reached", panel = "LevelPanel" },
	{ text = "RACE", sub = "Duel other riders on this server", panel = "RacePanel" },
	{ text = "SHOP", sub = "Rides and win animations", panel = "ShopPanel" },
	{ text = "INVENTORY", sub = "Everything you own, tap to equip", panel = "InventoryPanel" },
	{ text = "ACHIEVEMENTS", sub = "Unlock the secret rides", panel = "AchievementsPanel" },
}

-- Look of the menu cards: dark glass with a thin neon edge that lights up under the cursor.
local CARD = Color3.fromRGB(0, 26, 30)
local CARD_HOVER = Color3.fromRGB(0, 52, 60)
local HERO = Color3.fromRGB(0, 70, 80)
local HERO_HOVER = Color3.fromRGB(0, 100, 112)
local SUB_TEXT = Color3.fromRGB(150, 215, 222)
local INDEX_TEXT = Color3.fromRGB(0, 170, 190)
local EDGE_IDLE = 0.55 -- card border transparency at rest
local QUICK = TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

local TYPE_SPEED = 0.05 -- seconds per letter as the title writes itself
local FLICKER_EVERY = 9 -- seconds between flickers of the title's neon
local MOTES = 22 -- drifting diamonds behind the cards
local LEAN = 0.012 -- how far the menu leans away from the cursor, in screen widths

type Card = {
	button: TextButton,
	reset: () -> (), -- back to its unlit, resting look
}

type Mote = {
	frame: Frame,
	x: number,
	y: number,
	speed: number, -- screen heights per second
	sway: number,
	phase: number,
}

type Glow = { stroke: UIStroke, rest: number }

local hudRef: Hud.Hud
local root: Frame? = nil -- shade and buttons
local column: CanvasGroup? = nil -- title and buttons, hidden while a panel is open
local back: TextButton? = nil
local playSub: TextLabel? = nil
local cards: { Card } = {}
local loops: { Tween } = {} -- shimmer and pulse, only run while the menu is up
local opened = false
local columnShown = false
local shadeFrame: Frame? = nil
local dividerFrame: Frame? = nil
local titleHolder: Frame? = nil
local titleTexts: { TextLabel } = {} -- the title and its halo layers
local titleStroke: UIStroke? = nil
local glows: { Glow } = {}
local motes: { Mote } = {}
local animation: RBXScriptConnection? = nil
local lean = Vector2.zero

-- A label that brings its own faint stroke, so the global bright outline leaves it alone
-- (small grey text with a thick cyan outline turns to mush).
local function quietLabel(parent: Instance, name: string, text: string, color: Color3): TextLabel
	local l = Instance.new("TextLabel")
	l.Name = name
	l.BackgroundTransparency = 1
	l.Font = Enum.Font.GothamBold
	l.Text = text
	l.TextColor3 = color
	l.TextScaled = true
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.ZIndex = 4
	l.Parent = parent
	local stroke = Instance.new("UIStroke")
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	stroke.Color = Color3.new(0, 0, 0)
	stroke.Transparency = 0.6
	stroke.Thickness = 1
	stroke.Parent = l
	return l
end

-- A menu card: neon accent bar on the left, a small index number, the name in big white
-- letters and a line under it saying what it does. Hover slides the contents right,
-- lights the edge and widens the bar.
local function card(
	parent: Instance,
	name: string,
	text: string,
	sub: string?,
	index: string?,
	size: UDim2,
	pos: UDim2,
	hero: boolean
): TextButton
	local idle = if hero then HERO else CARD
	local lit = if hero then HERO_HOVER else CARD_HOVER

	local b = Instance.new("TextButton")
	b.Name = name
	b.Size = size
	b.Position = pos
	b.BackgroundColor3 = idle
	b.BackgroundTransparency = if hero then 0.1 else 0.2
	b.AutoButtonColor = false
	b.Text = ""
	b.ClipsDescendants = true
	b.ZIndex = 3
	b.Parent = parent
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.14, 0)
	corner.Parent = b
	local edge = Instance.new("UIStroke")
	edge.Name = "Edge"
	edge.Color = if hero then Theme.outline else Theme.track
	edge.Thickness = if hero then 2 else 1.5
	edge.Transparency = if hero then 0 else EDGE_IDLE
	edge.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	edge.Parent = b
	-- Glass: lighter on the left, fading out to the right.
	local glass = Instance.new("UIGradient")
	glass.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(1, 0.55),
	})
	glass.Parent = b

	local bar = Instance.new("Frame")
	bar.Name = "Bar"
	bar.Size = UDim2.new(0, if hero then 6 else 4, 1, 0)
	bar.BackgroundColor3 = Theme.outline
	bar.BackgroundTransparency = if hero then 0 else 0.35
	bar.BorderSizePixel = 0
	bar.ZIndex = 4
	bar.Parent = b

	-- Everything that slides on hover.
	local content = Instance.new("Frame")
	content.Name = "Content"
	content.Size = UDim2.fromScale(1, 1)
	content.BackgroundTransparency = 1
	content.ZIndex = 4
	content.Parent = b

	local left = 0.06
	if index then
		local n = quietLabel(content, "Index", index, INDEX_TEXT)
		n.Font = Enum.Font.GothamBlack
		n.Size = UDim2.fromScale(0.09, 0.32)
		n.Position = UDim2.fromScale(0.05, 0.34)
		left = 0.15
	end
	local label = Instance.new("TextLabel")
	label.Name = "Label"
	label.BackgroundTransparency = 1
	label.Font = FONT
	label.Text = text
	label.TextColor3 = Theme.text
	label.TextScaled = true
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.Size = if sub then UDim2.fromScale(0.78, 0.44) else UDim2.fromScale(0.8, 0.56)
	label.Position = if sub then UDim2.fromScale(left, if hero then 0.14 else 0.13) else UDim2.fromScale(left, 0.22)
	label.ZIndex = 4
	label.Parent = content
	if sub then
		local s = quietLabel(content, "Sub", sub, SUB_TEXT)
		s.Size = UDim2.fromScale(0.78, if hero then 0.22 else 0.24)
		s.Position = UDim2.fromScale(left, if hero then 0.64 else 0.62)
	end

	local arrow = Instance.new("TextLabel")
	arrow.Name = "Arrow"
	arrow.BackgroundTransparency = 1
	arrow.Font = FONT
	arrow.Text = ">"
	arrow.TextColor3 = Theme.outline
	arrow.TextTransparency = if hero then 0.2 else 1
	arrow.TextScaled = true
	arrow.Size = UDim2.fromScale(0.08, 0.5)
	arrow.Position = UDim2.fromScale(0.9, 0.25)
	arrow.ZIndex = 4
	arrow.Parent = b
	local arrowStroke = Instance.new("UIStroke")
	arrowStroke.Color = Theme.outline
	arrowStroke.Transparency = 1
	arrowStroke.Parent = arrow

	local function hover(on: boolean)
		TweenService:Create(b, QUICK, { BackgroundColor3 = if on then lit else idle }):Play()
		TweenService:Create(content, QUICK, { Position = UDim2.fromScale(if on then 0.025 else 0, 0) }):Play()
		TweenService:Create(bar, QUICK, {
			Size = UDim2.new(0, if on then 9 else (if hero then 6 else 4), 1, 0),
			BackgroundTransparency = if on or hero then 0 else 0.35,
		}):Play()
		if not hero then
			TweenService:Create(edge, QUICK, { Transparency = if on then 0 else EDGE_IDLE }):Play()
		end
		TweenService:Create(arrow, QUICK, {
			TextTransparency = if on then 0 else (if hero then 0.2 else 1),
			Position = UDim2.fromScale(if on then 0.91 else 0.89, 0.25),
		}):Play()
	end
	Motion.centre(b)
	-- PLAY has its own repeating light sweep, which a hover sweep would stop.
	local settle = Motion.button(b, { hover = 1.03, sheen = not hero })
	b.MouseEnter:Connect(function()
		hover(true)
	end)
	b.MouseLeave:Connect(function()
		hover(false)
	end)
	b.SelectionGained:Connect(function()
		hover(true)
	end)
	b.SelectionLost:Connect(function()
		hover(false)
	end)
	b.Activated:Connect(function()
		-- A quick flash of the edge so a tap feels like it landed.
		edge.Transparency = 0
		edge.Thickness = (if hero then 2 else 1.5) + 2
		TweenService:Create(edge, QUICK, { Thickness = if hero then 2 else 1.5 }):Play()
	end)

	table.insert(cards, {
		button = b,
		reset = function()
			settle()
			hover(false)
		end,
	})
	return b
end

-- Big title with a soft cyan halo behind it and a slow light sweep across its outline.
local function buildTitle(parent: Instance)
	local size = UDim2.fromScale(0.42, 0.12)
	local pos = UDim2.fromScale(0.045, 0.075)
	local text = string.upper(Config.GAME_NAME)

	-- Halo: invisible letters whose wide faint strokes add up to a glow.
	for i, layer in { { 9, 0.88 }, { 5, 0.75 } } do
		local glow = Instance.new("TextLabel")
		glow.Name = `Glow{i}`
		glow.Size = size
		glow.Position = pos
		glow.BackgroundTransparency = 1
		glow.Font = FONT
		glow.Text = text
		glow.TextScaled = true
		glow.TextTransparency = 1
		glow.TextXAlignment = Enum.TextXAlignment.Left
		glow.ZIndex = 3
		glow.Parent = parent
		local stroke = Instance.new("UIStroke")
		stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
		stroke.Color = Theme.outline
		stroke.Thickness = layer[1]
		stroke.Transparency = layer[2]
		stroke.LineJoinMode = Enum.LineJoinMode.Round
		stroke.Parent = glow
		table.insert(titleTexts, glow)
		table.insert(glows, { stroke = stroke, rest = layer[2] })
	end

	local title = Instance.new("TextLabel")
	title.Name = "GameName"
	title.Size = size
	title.Position = pos
	title.BackgroundTransparency = 1
	title.Font = FONT
	title.Text = text
	title.TextScaled = true
	title.TextColor3 = Theme.text
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.ZIndex = 4
	title.Parent = parent
	local stroke = Instance.new("UIStroke")
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	stroke.Color = Color3.new(1, 1, 1)
	stroke.Thickness = 2.5
	stroke.LineJoinMode = Enum.LineJoinMode.Round
	stroke.Parent = title
	table.insert(titleTexts, title)
	titleStroke = stroke
	-- Cyan outline with a narrow white band that sweeps across it now and then.
	local sweep = Instance.new("UIGradient")
	sweep.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Theme.outline),
		ColorSequenceKeypoint.new(0.44, Theme.outline),
		ColorSequenceKeypoint.new(0.5, Color3.fromRGB(235, 255, 255)),
		ColorSequenceKeypoint.new(0.56, Theme.outline),
		ColorSequenceKeypoint.new(1, Theme.outline),
	})
	sweep.Rotation = 20
	sweep.Offset = Vector2.new(-1, 0)
	sweep.Parent = stroke
	table.insert(
		loops,
		TweenService:Create(
			sweep,
			TweenInfo.new(1.6, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, false, 3),
			{ Offset = Vector2.new(1, 0) }
		)
	)

	-- Neon rule under the title, fading out to the right.
	local rule = Instance.new("Frame")
	rule.Name = "Rule"
	rule.Size = UDim2.new(0.3, 0, 0, 2)
	rule.Position = UDim2.fromScale(0.047, 0.205)
	rule.BackgroundColor3 = Theme.outline
	rule.BorderSizePixel = 0
	rule.ZIndex = 3
	rule.Parent = parent
	local fade = Instance.new("UIGradient")
	fade.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.6, 0.5),
		NumberSequenceKeypoint.new(1, 1),
	})
	fade.Parent = rule

	local tagline = quietLabel(parent, "Tagline", "FLIP   ·   PHASE   ·   LAND", SUB_TEXT)
	tagline.Font = Enum.Font.GothamBlack
	tagline.Size = UDim2.fromScale(0.25, 0.026)
	tagline.Position = UDim2.fromScale(0.047, 0.218)
end

local function setRideHud(visible: boolean)
	for _, name in RIDE_HUD do
		local child = hudRef.gui:FindFirstChild(name)
		if child then
			local show = visible
			if name == "PhaseButton" then
				show = visible and hudRef.isTouch
			elseif name == "DebugButton" then
				show = visible and DebugUi.isAllowed()
			end
			(child :: GuiObject).Visible = show
		end
	end
end

-- Small neon diamonds that drift up behind the cards.
local function buildMotes(parent: Instance)
	local rng = Random.new(7)
	for i = 1, MOTES do
		local px = rng:NextInteger(3, 9)
		local f = Instance.new("Frame")
		f.Name = `Mote{i}`
		f.AnchorPoint = Vector2.new(0.5, 0.5)
		f.Size = UDim2.fromOffset(px, px)
		f.Rotation = 45
		f.BackgroundColor3 = if i % 4 == 0 then Theme.spinBar else Theme.outline
		f.BackgroundTransparency = 1
		f.BorderSizePixel = 0
		f.ZIndex = 2
		f.Parent = parent
		table.insert(motes, {
			frame = f,
			x = rng:NextNumber(0, 0.62),
			y = rng:NextNumber(0, 1),
			speed = 0.012 + px * 0.004, -- bigger ones look closer, so they pass faster
			sway = rng:NextNumber(0.004, 0.016),
			phase = rng:NextNumber(0, 6),
		})
	end
end

-- Everything on the menu that never stands still, `t` seconds after it opened.
local function animate(t: number, dt: number)
	-- The title writes itself, then its halo breathes and now and then the tube flickers.
	local letters = math.floor(t / TYPE_SPEED)
	local typed = letters >= #Config.GAME_NAME
	for _, l in titleTexts do
		l.MaxVisibleGraphemes = if typed then -1 else letters
	end
	local flicker = UiMotion.flicker((t - #Config.GAME_NAME * TYPE_SPEED) % FLICKER_EVERY)
	if titleStroke then
		titleStroke.Transparency = 1 - flicker
	end
	local breath = 0.05 * math.sin(t * 1.7)
	for _, g in glows do
		g.stroke.Transparency = 1 - (1 - g.rest + breath) * flicker
	end

	-- Lean away from the cursor, the title a little further than the cards. With no
	-- cursor it sways slowly by itself.
	local target = Vector2.new(math.sin(t * 0.5), math.sin(t * 0.37)) * 0.25
	if UserInputService.MouseEnabled then
		local view = workspace.CurrentCamera.ViewportSize
		local mouse = UserInputService:GetMouseLocation()
		if view.X > 0 and view.Y > 0 then
			target = Vector2.new(0.5 - mouse.X / view.X, 0.5 - mouse.Y / view.Y)
		end
	end
	lean = lean:Lerp(target, 1 - math.exp(-5 * dt))
	if column then
		column.Position = UDim2.fromScale(lean.X * LEAN, lean.Y * LEAN)
	end
	if titleHolder then
		titleHolder.Position = UDim2.fromScale(lean.X * LEAN * 0.8, lean.Y * LEAN * 0.8)
	end

	for _, m in motes do
		local y = (m.y - t * m.speed) % 1
		m.frame.Position = UDim2.fromScale(m.x + math.sin(t * 0.6 + m.phase) * m.sway - lean.X * LEAN * 1.5, y)
		-- Fade in from the bottom and out at the top.
		local glow = math.sin(y * math.pi) * (0.3 + 0.15 * math.sin(t * 1.4 + m.phase))
		m.frame.BackgroundTransparency = 1 - (if opened then glow else 0)
		m.frame.Rotation = 45 + t * 25 * m.speed / 0.03
	end
end

local function startAnimation()
	if animation then
		animation:Disconnect()
		animation = nil
	end
	if Motion.reduced() then
		for _, l in titleTexts do
			l.MaxVisibleGraphemes = -1
		end
		return
	end
	local t = 0
	animate(0, 0)
	animation = RunService.RenderStepped:Connect(function(dt)
		t += dt
		animate(t, dt)
	end)
end

-- Fade the title and cards out while a panel has the screen, and back in after.
local function showColumn(show: boolean)
	local col = column
	if not col or show == columnShown then
		return
	end
	columnShown = show
	if show then
		col.Visible = true
	end
	local fade = Motion.tween(col, Motion.QUICK, { GroupTransparency = if show then 0 else 1 })
	fade.Completed:Once(function()
		if not columnShown then
			col.Visible = false
		end
	end)
end

-- While a panel is open it takes the screen, with a BACK button under it.
local function refreshPanels()
	if not opened then
		return
	end
	local anyOpen = false
	for _, p in Hud.panels(hudRef) do
		anyOpen = anyOpen or Hud.isPanelOpen(p)
	end
	showColumn(not anyOpen)
	local b = back
	if b and b.Visible ~= anyOpen then
		b.Visible = anyOpen
		if anyOpen then
			Motion.slideIn(b, UDim2.fromScale(0, 0.15), 0.12)
		end
	end
end

-- Call after every other UI module has built, so their buttons and panels exist.
function MenuUi.build(hud: Hud.Hud, cb: Callbacks)
	hudRef = hud

	local frame = Instance.new("Frame")
	frame.Name = "MainMenu"
	frame.Size = UDim2.fromScale(1, 1)
	frame.BackgroundTransparency = 1
	frame.Visible = false
	frame.ZIndex = 2
	frame.Parent = hud.gui
	root = frame

	-- Darkest behind the buttons, fading out so the level shows on the right.
	local shade = Instance.new("Frame")
	shade.Name = "Shade"
	shade.Size = UDim2.fromScale(1, 1)
	shade.BackgroundColor3 = Theme.background
	shade.BorderSizePixel = 0
	shade.Parent = frame
	local gradient = Instance.new("UIGradient")
	gradient.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.15),
		NumberSequenceKeypoint.new(0.35, 0.5),
		NumberSequenceKeypoint.new(1, 0.9),
	})
	gradient.Parent = shade
	shadeFrame = shade
	buildMotes(frame)

	-- A thin neon line down the edge of the menu column, fading out at both ends.
	local divider = Instance.new("Frame")
	divider.Name = "Divider"
	divider.Size = UDim2.new(0, 2, 0.84, 0)
	divider.Position = UDim2.fromScale(0.375, 0.08)
	divider.BackgroundColor3 = Theme.track
	divider.BorderSizePixel = 0
	divider.ZIndex = 2
	divider.Parent = frame
	local dividerFade = Instance.new("UIGradient")
	dividerFade.Rotation = 90
	dividerFade.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.5, 0.45),
		NumberSequenceKeypoint.new(1, 1),
	})
	dividerFade.Parent = divider
	dividerFrame = divider

	local col = Instance.new("CanvasGroup")
	col.Name = "Column"
	col.Size = UDim2.fromScale(1, 1)
	col.BackgroundTransparency = 1
	col.ZIndex = 2
	col.Parent = frame
	column = col

	local holder = Instance.new("Frame")
	holder.Name = "TitleHolder"
	holder.Size = UDim2.fromScale(1, 1)
	holder.BackgroundTransparency = 1
	holder.ZIndex = 3
	holder.Parent = col
	titleHolder = holder
	buildTitle(holder)

	-- PLAY is the big one; the rest are a stack of slimmer cards under it.
	local x = 0.045
	local width = 0.3
	local play = card(
		col,
		"Play",
		"PLAY",
		"",
		nil,
		UDim2.fromScale(width, 0.115),
		UDim2.fromScale(x, 0.275),
		true
	)
	-- `opened` is checked because the cards can still be hit while the menu fades out.
	play.Activated:Connect(function()
		if opened then
			cb.play()
		end
	end)
	table.insert(loops, Motion.sheenLoop(play, 2.6))
	playSub = play:FindFirstChild("Sub", true) :: TextLabel?
	table.insert(
		loops,
		TweenService:Create(
			play:FindFirstChild("Edge") :: UIStroke,
			TweenInfo.new(1.1, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
			{ Transparency = 0.45 }
		)
	)

	local size = UDim2.fromScale(width, 0.074)
	local function row(i: number): UDim2
		return UDim2.fromScale(x, 0.41 + (i - 1) * 0.088)
	end
	card(col, "Infinite", "INFINITE", "Endless run, beat your best", "01", size, row(1), false).Activated:Connect(
		function()
			if opened then
				cb.infinite()
			end
		end
	)
	for i, entry in PANEL_BUTTONS do
		card(col, entry.panel, entry.text, entry.sub, string.format("%02d", i + 1), size, row(i + 1), false).Activated:Connect(
			function()
				local panel = hud.gui:FindFirstChild(entry.panel)
				if panel and opened then
					Hud.openPanel(hud, panel :: Frame)
				end
			end
		)
	end

	local build = quietLabel(col, "Build", Config.BUILD, INDEX_TEXT)
	build.Size = UDim2.fromScale(0.2, 0.024)
	build.Position = UDim2.fromScale(x, 0.94)

	local b = card(frame, "Back", "BACK", nil, nil, UDim2.fromScale(0.16, 0.06), UDim2.fromScale(0.42, 0.9), false)
	b.Visible = false
	b.Activated:Connect(function()
		Hud.closePanels(hud)
	end)
	back = b
	local label = b:FindFirstChild("Label", true) :: TextLabel?
	if label then
		label.TextXAlignment = Enum.TextXAlignment.Center
		label.Size = UDim2.fromScale(0.8, 0.56)
		label.Position = UDim2.fromScale(0.1, 0.22)
	end

	for _, p in Hud.panels(hud) do
		p:GetAttributeChangedSignal("Open"):Connect(refreshPanels)
	end

	for _, name in ABOVE_SHADE do
		local child = hud.gui:FindFirstChild(name)
		if child then
			(child :: GuiObject).ZIndex = 3
		end
	end
	local notice = hud.notice
	notice.ZIndex = 9 -- "not enough shards" and the like must show over the menu and panels

	local menuButton = hud.levelsButton:Clone() :: TextButton
	menuButton.Name = "MenuButton"
	menuButton.Text = "MENU"
	menuButton.AnchorPoint = Vector2.zero
	menuButton.Position = UDim2.fromScale(0.02, 0.065)
	Motion.centre(menuButton)
	menuButton.Parent = hud.gui
	Motion.button(menuButton)
	menuButton.Activated:Connect(function()
		cb.menu()
	end)
end

local function setOpen(value: boolean)
	opened = value
	if root then
		root:SetAttribute("Open", value)
	end
end

-- `levelName` is what PLAY will ride.
function MenuUi.open(levelName: string)
	setOpen(true)
	Hud.closePanels(hudRef)
	setRideHud(false)
	if playSub then
		playSub.Text = string.upper(levelName)
	end
	if root then
		root.Visible = true
	end
	if shadeFrame then
		Motion.tween(shadeFrame, Motion.SLIDE, { BackgroundTransparency = 0 })
	end
	if dividerFrame then
		Motion.tween(dividerFrame, Motion.SLIDE, { BackgroundTransparency = 0 })
	end
	-- Fade the column in and slide the cards to their places one after another.
	local col = column
	if col then
		col.GroupTransparency = 1
	end
	columnShown = false
	showColumn(true)
	refreshPanels()
	local sliding: { GuiObject } = {}
	for _, c in cards do
		c.reset()
		if c.button.Name ~= "Back" then
			table.insert(sliding, c.button)
		end
	end
	for i, b in sliding do
		Motion.slideIn(b, UDim2.fromScale(-0.1, 0), 0.06 * i)
	end
	if not Motion.reduced() then
		for _, t in loops do
			t:Play()
		end
	end
	startAnimation()
end

function MenuUi.close()
	if not opened then
		return
	end
	setOpen(false)
	Hud.closePanels(hudRef)
	if back then
		back.Visible = false
	end
	-- The cards shoot off to the left while the shade lifts off the track.
	for i, c in cards do
		if c.button.Name ~= "Back" then
			Motion.slideOut(c.button, UDim2.fromScale(-0.2, 0), 0.015 * (i - 1))
		end
	end
	if column then
		Motion.tween(column, TweenInfo.new(0.24), { GroupTransparency = 1 })
	end
	for _, f in { shadeFrame, dividerFrame } do
		if f then
			Motion.tween(f, TweenInfo.new(0.24), { BackgroundTransparency = 1 })
		end
	end
	task.delay(0.28, function()
		if opened then
			return
		end
		if root then
			root.Visible = false
		end
		if animation then
			animation:Disconnect()
			animation = nil
		end
		for _, t in loops do
			t:Pause() -- not Cancel: that would restart the loop from halfway next time
		end
	end)
	setRideHud(true)
	-- The riding HUD comes in from the edges.
	for i, name in TOP_BUTTONS do
		local b = hudRef.gui:FindFirstChild(name)
		if b then
			Motion.slideIn(b :: GuiObject, UDim2.fromScale(0.15, 0), UiMotion.stagger(i, 0.05, 0.3))
		end
	end
	local menuButton = hudRef.gui:FindFirstChild("MenuButton")
	if menuButton then
		Motion.slideIn(menuButton :: GuiObject, UDim2.fromScale(-0.15, 0))
	end
	Motion.slideIn(hudRef.timer, UDim2.fromScale(0, -0.12))
	Motion.slideIn(hudRef.best, UDim2.fromScale(0, -0.16))
end

function MenuUi.isOpen(): boolean
	return opened
end

return MenuUi
