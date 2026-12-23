--!strict
-- Main menu: the glowing title and a stack of neon cards down the left, over the start of a level with the
-- bike parked. While it is open the in-game HUD is hidden and no run is going; the MENU
-- button (top left, during play) brings it back.
-- The whole screen is alive: it pulses with the music, light on the cards follows the
-- cursor, title letters backflip when you touch them, and the card you pick shatters and
-- blows the rest of the menu away. None of that holds up the run, which starts at once.

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TextService = game:GetService("TextService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage.Shared.Config)
local DailyLevels = require(ReplicatedStorage.Shared.DailyLevels)
local DebugUi = require("./DebugUi")
local EasterEggs = require(ReplicatedStorage.Shared.EasterEggs)
local GlassFx = require("./GlassFx")
local Hud = require("./Hud")
local Motion = require("./Motion")
local Music = require("./Music")
local Remotes = require("./Remotes")
local Sfx = require("./Sfx")
local Skin = require("./Skin")
local Stars = require(ReplicatedStorage.Shared.Stars)
local Theme = require("./Theme")
local UiMotion = require(ReplicatedStorage.Shared.UiMotion)
local World = require("./World")

export type Callbacks = {
	play: () -> (),
	infinite: () -> (),
	menu: () -> (), -- the in-game MENU button
	daily: (string) -> (), -- ride a daily level, by id
	dailyStars: (string) -> number, -- your best stars on one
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
	"ChallengesButton",
	"MenuButton",
}
-- These sweep in one after another when a ride starts.
local TOP_BUTTONS = {
	"LevelsButton",
	"ShopButton",
	"RaceButton",
	"DebugButton",
	"MusicButton",
	"AchievementsButton",
	"InventoryButton",
	"ChallengesButton",
}
local ABOVE_SHADE = { "Shards", "PlayerLevel", "XpBar" }
-- Menu entries that just open an existing panel, by the panel's name.
local PANEL_BUTTONS = {
	{ text = "LEVELS", sub = "Pick any level you've reached", panel = "LevelPanel" },
	{ text = "CHALLENGES", sub = "New tasks every day and week", panel = "ChallengesPanel" },
	{ text = "RACE", sub = "Duel other riders on this server", panel = "RacePanel" },
	{ text = "SHOP", sub = "Rides, win animations, GUI skins", panel = "ShopPanel" },
	{ text = "INVENTORY", sub = "Everything you own, tap to equip", panel = "InventoryPanel" },
	{ text = "ACHIEVEMENTS", sub = "Secret rides and shards", panel = "AchievementsPanel" },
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

local HALO = 0.84 -- transparency of the title's halo at rest
local TYPE_SPEED = 0.05 -- seconds per letter as the title flips into place
local FLIP_TIME = 0.55 -- seconds for a title letter's backflip
local SWEEP_EVERY = 4.6 -- seconds between light sweeps over the title
local SWEEP_TIME = 1.6
local WAVE_TICKS = 30 -- bars of the live sound wave down the divider
local SPOT = 0.3 -- brightness of the light under the cursor on a card
local BLAST = 0.35 -- how far a launch throws the other cards, in screen sizes
local FLICKER_EVERY = 9 -- seconds between flickers of the title's neon
local MOTES = 22 -- drifting diamonds behind the cards
local LEAN = 0.012 -- how far the menu leans away from the cursor, in screen widths

type Card = {
	button: TextButton,
	spot: Frame, -- light that follows the cursor
	spotShape: UIGradient,
	reset: () -> (), -- back to its unlit, resting look
}

type Mote = {
	frame: Frame,
	x: number,
	y: number,
	speed: number, -- screen heights per second
	sway: number,
	phase: number,
	px: number, -- size in pixels
	caughtAt: number?, -- when it was tapped (it pops, then comes back at the bottom)
}

type Letter = {
	frame: Frame,
	labels: { TextLabel },
	glow: UIStroke,
	stroke: UIStroke,
	sweep: UIGradient,
	x: number, -- place on the title line, in pixels
	width: number,
	flipAt: number, -- when its last backflip began
}

local hudRef: Hud.Hud
local root: Frame? = nil -- shade and buttons
local column: CanvasGroup? = nil -- title and buttons, hidden while a panel is open
local back: TextButton? = nil
local playSub: TextLabel? = nil
local cards: { Card } = {}
local callbacks: Callbacks
local dailyCards: { TextButton } = {} -- today's easier and harder level, on the right
local dailyIds: { string } = {}
local dailyTimer: TextLabel? = nil
local dailyMinute = -1 -- what the countdown shows, in minutes
local loops: { Tween } = {} -- shimmer and pulse, only run while the menu is up
local opened = false
local columnShown = false
local shadeFrame: Frame? = nil
local dividerFrame: Frame? = nil
local titleHolder: Frame? = nil
local titleArea: Frame? = nil
local titleSize = 0 -- text size of the title, in pixels
local letters: { Letter } = {}
local letterUnder: Letter? = nil -- the one the pointer is on
local waveTicks: { Frame } = {}
local beat = UiMotion.newBeat()
local touchPoint: Vector2? = nil -- where a finger is down
local impact: Vector2? = nil -- where the card that launches a run broke, as a share of the screen
local blastAt: number? = nil -- when the menu was blown away
local motes: { Mote } = {}
local animation: RBXScriptConnection? = nil
local lean = Vector2.zero

-- Easter eggs (shared/EasterEggs). Times are in seconds since the menu opened.
local OVERCHARGE_TIME = 6 -- how long the title burns after the tapping egg
local RAINBOW_TIME = 5 -- how long the title stays rainbow after the wave egg
local DEV_TIME = 3.5
local EGG_PINK = Color3.fromRGB(255, 110, 220) -- the secret rarity's colour
local GOLD = Color3.fromRGB(255, 200, 60)
local menuTime = 0
local lastInputAt = 0 -- for the sleepy egg
local asleep = 0 -- how far the title has drooped, 0..1
local titleTaps = EasterEggs.newTaps()
local buildTaps = EasterEggs.newTaps()
local sweepState = EasterEggs.newSweep()
local typedState = EasterEggs.newTyped()
local caught = 0 -- diamonds caught since the menu opened
local pinkMotes = false -- the diamonds turn pink once enough are caught
local overchargeAt = -math.huge
local rainbowAt = -math.huge
local devAt = -math.huge
local buildLabel: TextLabel? = nil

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

	-- A soft patch of light that slides to wherever the cursor is (see animate).
	local spot = Instance.new("Frame")
	spot.Name = "Spot"
	spot.Size = UDim2.fromScale(1, 1)
	spot.BackgroundTransparency = 1
	spot.BorderSizePixel = 0
	spot.ZIndex = 3
	spot.Parent = b
	corner:Clone().Parent = spot
	local spotShape = Instance.new("UIGradient")
	spotShape.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.22, 1),
		NumberSequenceKeypoint.new(0.5, 0),
		NumberSequenceKeypoint.new(0.78, 1),
		NumberSequenceKeypoint.new(1, 1),
	})
	spotShape.Parent = spot

	local bar = Instance.new("Frame")
	bar.Name = "Bar"
	bar.Size = UDim2.new(0, if hero then 6 else 4, 1, 0)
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
	arrow.TextTransparency = if hero then 0.2 else 1
	arrow.TextScaled = true
	arrow.Size = UDim2.fromScale(0.08, 0.5)
	arrow.Position = UDim2.fromScale(0.9, 0.25)
	arrow.ZIndex = 4
	arrow.Parent = b
	local arrowStroke = Instance.new("UIStroke")
	arrowStroke.Transparency = 1
	arrowStroke.Parent = arrow

	Skin.bind(function(colors)
		edge.Color = if hero then colors.outline else colors.edge
		spot.BackgroundColor3 = colors.outline
		bar.BackgroundColor3 = colors.outline
		arrow.TextColor3 = colors.outline
		arrowStroke.Color = colors.outline
	end)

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
	local note = #cards + 1 -- each card down the list plays the next note up
	b.MouseEnter:Connect(function()
		hover(true)
		if opened then
			Sfx.note(note)
		end
	end)
	b.MouseLeave:Connect(function()
		hover(false)
	end)
	b.SelectionGained:Connect(function()
		hover(true)
		Sfx.note(note)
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
		spot = spot,
		spotShape = spotShape,
		reset = function()
			settle()
			hover(false)
		end,
	})
	return b
end

-- Fit the title in its area and give each letter its place on the line.
local function layoutTitle()
	local area = titleArea
	if not area or #letters == 0 then
		return
	end
	local total = 0
	local widths: { number } = {}
	for i, l in letters do
		widths[i] = TextService:GetTextSize(l.labels[1].Text, 100, FONT, Vector2.new(1000, 1000)).X / 100
		total += widths[i]
	end
	local size = area.AbsoluteSize
	titleSize = math.floor(math.min(size.Y * 0.95, size.X / total))
	local x = 0
	for i, l in letters do
		l.width = widths[i] * titleSize
		l.x = x + l.width / 2
		x += l.width
		-- Roomier than the letter, so its glow isn't cut.
		l.frame.Size = UDim2.fromOffset(titleSize * 1.4, titleSize * 1.4)
		l.frame.Position = UDim2.new(0, l.x, 0.5, 0)
		for _, label in l.labels do
			label.TextSize = titleSize
		end
	end
end

-- Big title, one element per letter so each can backflip by itself: white with a cyan
-- outline that light sweeps across, over a soft wide halo.
local function buildTitle(parent: Instance)
	local area = Instance.new("Frame")
	area.Name = "GameName"
	area.Size = UDim2.fromScale(0.42, 0.12)
	area.Position = UDim2.fromScale(0.045, 0.075)
	area.BackgroundTransparency = 1
	area.ZIndex = 4
	area.Parent = parent
	titleArea = area

	for i, char in string.split(string.upper(Config.GAME_NAME), "") do
		local frame = Instance.new("Frame")
		frame.Name = `Letter{i}`
		frame.AnchorPoint = Vector2.new(0.5, 0.5)
		frame.BackgroundTransparency = 1
		frame.ZIndex = 4
		frame.Parent = area
		local function layer(name: string, thickness: number, transparency: number, z: number): (TextLabel, UIStroke)
			local l = Instance.new("TextLabel")
			l.Name = name
			l.Size = UDim2.fromScale(1, 1)
			l.BackgroundTransparency = 1
			l.Font = FONT
			l.Text = char
			l.TextColor3 = Theme.text
			l.ZIndex = z
			local stroke = Instance.new("UIStroke")
			stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
			stroke.Thickness = thickness
			stroke.Transparency = transparency
			stroke.LineJoinMode = Enum.LineJoinMode.Round
			stroke.Parent = l
			l.Parent = frame
			return l, stroke
		end
		local halo, glow = layer("Glow", 7, HALO, 3)
		halo.TextTransparency = 1
		local face, stroke = layer("Face", 2.5, 0, 4)
		stroke.Color = Color3.new(1, 1, 1)
		-- The skin's colour with a white band; animate() moves the band along the word.
		local sweep = Instance.new("UIGradient")
		sweep.Rotation = 20
		sweep.Offset = Vector2.new(-1, 0)
		sweep.Parent = stroke
		table.insert(letters, {
			frame = frame,
			labels = { face, halo },
			glow = glow,
			stroke = stroke,
			sweep = sweep,
			x = 0,
			width = 0,
			flipAt = -math.huge,
		})
	end
	area:GetPropertyChangedSignal("AbsoluteSize"):Connect(layoutTitle)
	layoutTitle()

	-- Neon rule under the title, fading out to the right.
	local rule = Instance.new("Frame")
	rule.Name = "Rule"
	rule.Size = UDim2.new(0.3, 0, 0, 2)
	rule.Position = UDim2.fromScale(0.047, 0.205)
	rule.BorderSizePixel = 0
	rule.ZIndex = 3
	rule.Parent = parent
	Skin.bind(function(colors)
		local c = colors.outline
		rule.BackgroundColor3 = c
		for _, l in letters do
			l.glow.Color = c
			l.sweep.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, c),
				ColorSequenceKeypoint.new(0.3, c),
				ColorSequenceKeypoint.new(0.5, c:Lerp(Color3.new(1, 1, 1), 0.92)),
				ColorSequenceKeypoint.new(0.7, c),
				ColorSequenceKeypoint.new(1, c),
			})
		end
	end)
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
			px = px,
		})
	end
	Skin.bind(function(colors)
		for i, m in motes do
			m.frame.BackgroundColor3 = if i % 4 == 0 then World.colors.spinBar else colors.outline
		end
	end)
end

-- Where the cursor or finger is, in the same pixels as AbsolutePosition.
local function pointer(): Vector2?
	if touchPoint then
		return touchPoint
	end
	if UserInputService.MouseEnabled then
		return UserInputService:GetMouseLocation() - GuiService:GetGuiInset()
	end
	return nil
end

-- A secret was found: a chime and a burst over the title, and the server is told (only
-- the first find of each counts; it says so and unlocks the achievements).
local function foundEgg(id: string)
	Sfx.play("chime", 1, 0.5)
	if titleArea then
		GlassFx.celebrate(titleArea)
	end
	Remotes.Shop:FireServer("egg", id)
end

-- Every letter backflips, one after another `step` seconds apart (0 = all at once).
local function flipAll(t: number, step: number)
	for i, l in letters do
		l.flipAt = t + (i - 1) * step
	end
end

local function over(obj: GuiObject?, at: Vector2): boolean
	if not obj or not obj.Visible then
		return false
	end
	local p, size = obj.AbsolutePosition, obj.AbsoluteSize
	return at.X >= p.X and at.X <= p.X + size.X and at.Y >= p.Y and at.Y <= p.Y + size.Y
end

local function overCard(at: Vector2): boolean
	for _, c in cards do
		if over(c.button, at) then
			return true
		end
	end
	return false
end

-- A click or tap on the menu, outside any button: the title, the build number and the
-- drifting diamonds all hide something.
local function onMenuTap(at: Vector2)
	local t = menuTime
	if over(titleArea, at) then
		if EasterEggs.tap(titleTaps, t, EasterEggs.TITLE_TAPS, EasterEggs.TITLE_WINDOW) then
			overchargeAt = t
			flipAll(t, 0.03)
			foundEgg("overcharge")
		end
		return
	end
	if over(buildLabel, at) then
		if EasterEggs.tap(buildTaps, t, EasterEggs.BUILD_TAPS, EasterEggs.BUILD_WINDOW) then
			devAt = t
			foundEgg("dev")
		else
			Sfx.note(#buildTaps.times, 0.2)
		end
		return
	end
	if overCard(at) then
		return
	end
	-- Diamonds are tiny, so a tap anywhere near one catches it.
	local reach = math.max(22, workspace.CurrentCamera.ViewportSize.Y * 0.03)
	for _, m in motes do
		local f = m.frame
		local centre = f.AbsolutePosition + f.AbsoluteSize / 2
		if m.caughtAt == nil and f.BackgroundTransparency < 0.9 and (centre - at).Magnitude < reach then
			m.caughtAt = t
			caught += 1
			Sfx.note(caught + 2, 0.3)
			if caught == EasterEggs.MOTES then
				pinkMotes = true
				foundEgg("motes")
			end
			return
		end
	end
end

local function onMenuKey(key: Enum.KeyCode)
	local name = key.Name
	if #name == 1 and string.match(name, "%u") then
		if EasterEggs.type(typedState, name, EasterEggs.CODE) then
			flipAll(menuTime, 0)
			foundEgg("flip")
		end
	end
end

local function animateTitle(t: number, at: Vector2?)
	local area = titleArea
	if not area then
		return
	end
	-- Touching a letter makes it do a backflip and play its note.
	local under: Letter? = nil
	if at and opened and columnShown then
		local p = at - area.AbsolutePosition
		if math.abs(p.Y - area.AbsoluteSize.Y / 2) < titleSize * 0.45 then
			for _, l in letters do
				if math.abs(p.X - l.x) < l.width / 2 then
					under = l
				end
			end
		end
	end
	if under and under ~= letterUnder then
		local index = table.find(letters, under) or 1
		if t - under.flipAt > FLIP_TIME then
			under.flipAt = t
			Sfx.note(index, 0.3)
		end
		if EasterEggs.sweep(sweepState, index, t, #letters, EasterEggs.WAVE_TIME) then
			rainbowAt = t
			flipAll(t + FLIP_TIME * 0.5, 0.07)
			foundEgg("wave")
		end
	end
	letterUnder = under

	-- Left alone long enough, the title nods off, a letter at a time; anything wakes it.
	local idle = t - lastInputAt
	if idle > EasterEggs.SLEEP_AFTER and columnShown then
		local was = asleep
		asleep = math.clamp((idle - EasterEggs.SLEEP_AFTER) / 2.5, 0, 1)
		if was < 1 and asleep >= 1 then
			foundEgg("sleepy")
		end
	elseif asleep > 0 then
		asleep = 0
		flipAll(t, 0.02) -- jolts awake
	end
	-- Tapping the title builds up its glow, before the overcharge itself.
	local charge = EasterEggs.tapLevel(titleTaps, t, EasterEggs.TITLE_TAPS, EasterEggs.TITLE_WINDOW)
	local burn = math.clamp(1 - (t - overchargeAt) / OVERCHARGE_TIME, 0, 1)
	local rainbow = t - rainbowAt < RAINBOW_TIME

	local typing = #letters * TYPE_SPEED
	local flicker = UiMotion.flicker((t - typing) % FLICKER_EVERY)
	-- The sweep's place on the line, in letters; it waits off the end between sweeps.
	local band = math.min((t % SWEEP_EVERY) / SWEEP_TIME, 1) * (#letters + 4) - 2
	local breath = 0.04 * math.sin(t * 1.7) + 0.22 * beat.glow
	local blast = blastAt
	for i, l in letters do
		-- They flip into place one after another when the menu opens.
		local arrive = math.clamp((t - i * TYPE_SPEED) / 0.35, 0, 1)
		l.frame.Visible = arrive > 0
		local turn, hop = UiMotion.letterFlip((t - l.flipAt) / FLIP_TIME)
		local left = (1 - arrive) ^ 3
		local x, y = l.x, -0.45 * titleSize * hop - 0.6 * titleSize * left
		local rotation = turn - 180 * left
		if blast then
			-- Launching: scattered away from the card that broke.
			local age = t - blast
			local side = if i % 2 == 0 then 1 else -1
			x += (i - #letters * 0.35) * titleSize * 2.2 * age
			y -= titleSize * (9 + 3 * (i % 3)) * age
			rotation += side * (300 + 120 * (i % 3)) * age
		end
		if asleep > 0 then
			-- Each letter droops a moment after the one before.
			local droop = math.clamp(asleep * 1.6 - (i - 1) / #letters * 0.6, 0, 1)
			droop = droop * droop * (3 - 2 * droop)
			rotation += droop * (if i % 2 == 0 then 24 else -18)
			y += droop * titleSize * (0.18 + 0.06 * (i % 3))
		end
		if burn > 0 then
			-- Overcharged: it shakes and burns white-hot.
			x += math.sin(t * 61 + i * 2.3) * titleSize * 0.03 * burn
			y += math.cos(t * 53 + i * 1.7) * titleSize * 0.03 * burn
		end
		l.frame.Position = UDim2.new(0, x, 0.5, y)
		l.frame.Rotation = rotation
		l.sweep.Offset = Vector2.new(math.clamp(band - i, -1, 1), 0)
		l.stroke.Transparency = 1 - flicker
		local lit = 1 - HALO + breath + 0.2 * hop + 0.5 * charge + 0.6 * burn - 0.12 * asleep
		l.glow.Transparency = 1 - math.clamp(lit, 0, 1) * flicker
		l.glow.Thickness = 7 + 4 * charge + 8 * burn
		if rainbow then
			l.glow.Color = Color3.fromHSV((t * 0.6 + i / #letters) % 1, 0.75, 1)
		elseif burn > 0 then
			l.glow.Color = Skin.colors().outline:Lerp(GOLD, burn)
		else
			l.glow.Color = Skin.colors().outline:Lerp(EGG_PINK, charge)
		end
		l.labels[1].TextColor3 = Theme.text:Lerp(Color3.fromRGB(255, 235, 170), burn)
	end
end

-- Light on the cards near the cursor, brightest right under it.
local function animateCards(at: Vector2?)
	for _, c in cards do
		local light = 0
		if at and opened then
			local pos, size = c.button.AbsolutePosition, c.button.AbsoluteSize
			local dx = math.max(pos.X - at.X, at.X - pos.X - size.X, 0)
			local dy = math.max(pos.Y - at.Y, at.Y - pos.Y - size.Y, 0)
			light = math.clamp(1 - math.sqrt(dx * dx + dy * dy) / (size.Y * 2), 0, 1)
			if light > 0 and size.X > 0 then
				c.spotShape.Offset = Vector2.new(math.clamp((at.X - pos.X) / size.X, 0, 1) - 0.5, 0)
			end
		end
		c.spot.BackgroundTransparency = 1 - SPOT * light * light
	end
end

-- The divider is a live sound wave: it swells with the music and bulges near the cursor.
local function animateWave(t: number, at: Vector2?)
	for i, f in waveTicks do
		local place = (i - 0.5) / WAVE_TICKS
		local ends = math.sin(place * math.pi) -- thin at the top and bottom
		local wobble = 0.5 + 0.5 * math.sin(i * 1.9 + t * 5) * math.sin(i * 0.7 - t * 3.1)
		local width = 4 + 30 * wobble * (0.15 + 0.55 * beat.level + 0.5 * beat.glow)
		if at then
			local off = (f.AbsolutePosition + f.AbsoluteSize / 2 - at) / 90
			width += 24 * math.exp(-off:Dot(off))
		end
		f.Size = UDim2.fromOffset(width * ends, 2)
	end
end

-- Everything on the menu that never stands still, `t` seconds after it opened.
local function animate(t: number, dt: number)
	menuTime = t
	local at = pointer()
	UiMotion.hear(beat, Music.loudness(), dt)
	animateTitle(t, at)
	animateCards(at)
	animateWave(t, at)

	-- Lean away from the cursor, the title a little further than the cards. With no
	-- cursor it sways slowly by itself.
	local target = Vector2.new(math.sin(t * 0.5), math.sin(t * 0.37)) * 0.25
	local view = workspace.CurrentCamera.ViewportSize
	if at and view.X > 0 and view.Y > 0 then
		target = Vector2.new(0.5 - at.X / view.X, 0.5 - at.Y / view.Y)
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
		local x = m.x + math.sin(t * 0.6 + m.phase) * m.sway - lean.X * LEAN * 1.5
		-- Fade in from the bottom and out at the top.
		local glow = math.sin(y * math.pi) * (0.3 + 0.15 * math.sin(t * 1.4 + m.phase) + 0.25 * beat.glow)
		local pushX, pushY = 0, 0
		if at and view.Y > 0 then
			-- The cursor parts them like dust.
			local away = Vector2.new(x * view.X, y * view.Y) - at
			local near = math.exp(-away:Dot(away) / (view.Y * view.Y * 0.012))
			local far = math.max(away.Magnitude, 1)
			pushX, pushY = away.X / far * near * view.Y * 0.06, away.Y / far * near * view.Y * 0.06
			glow += 0.35 * near
		end
		local caughtAt = m.caughtAt
		local size = m.px
		if caughtAt then
			-- Pops, then comes back up from the bottom like a new one.
			local age = (t - caughtAt) / 0.35
			if age >= 1 then
				m.caughtAt = nil
				m.y = (1 + t * m.speed) % 1
				glow = 0
			else
				size = m.px * (1 + 4 * age)
				glow = 1 - age
			end
		end
		m.frame.Size = UDim2.fromOffset(size, size)
		m.frame.Position = UDim2.new(x, pushX, y, pushY)
		m.frame.BackgroundTransparency = 1 - (if opened then math.clamp(glow, 0, 1) else 0)
		m.frame.Rotation = 45 + t * 25 * m.speed / 0.03
		if pinkMotes then
			m.frame.BackgroundColor3 = EGG_PINK
		end
	end

	local label = buildLabel
	if label then
		label.Text = if t - devAt < DEV_TIME then "DEV MODE ON  (not really)" else Config.BUILD
	end
end

local function startAnimation()
	if animation then
		animation:Disconnect()
		animation = nil
	end
	if Motion.reduced() then
		return -- the title rests complete, as laid out
	end
	local t = 0
	blastAt = nil
	letterUnder = nil
	lastInputAt, asleep, caught = 0, 0, 0
	overchargeAt, rainbowAt, devAt = -math.huge, -math.huge, -math.huge
	titleTaps, buildTaps = EasterEggs.newTaps(), EasterEggs.newTaps()
	sweepState, typedState = EasterEggs.newSweep(), EasterEggs.newTyped()
	for _, l in letters do
		l.flipAt = -math.huge
	end
	animate(0, 0)
	animation = RunService.RenderStepped:Connect(function(dt)
		-- Loading the level stalls a frame; the launch should not skip ahead for it.
		dt = math.min(dt, 1 / 20)
		t += dt
		if blastAt == nil and not opened and impact then
			blastAt = t
		end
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

-- Break the card you picked and go. The run is asked for in the same frame; the pieces
-- fly over it while it loads.
local function launch(button: TextButton, input: InputObject, go: () -> ())
	-- The cards can still be hit while the menu fades out.
	if not opened then
		return
	end
	impact = GlassFx.shatter(button, input)
	go()
end

local function dailySub(d: DailyLevels.Daily, stars: number): string
	local top = d.shards[3]
	if stars == 0 then
		return `{if d.tier == "hard" then "HARDER" else "EASIER"}   ·   up to {top} shards`
	elseif stars < 3 then
		return `{Stars.text(stars)}   {d.shards[stars]} of {top} shards`
	end
	return `{Stars.text(stars)}   all {top} shards`
end

-- Show today's daily levels: their names, your stars and shards, and the time left.
function MenuUi.refreshDaily()
	if #dailyCards == 0 then
		return
	end
	local now = workspace:GetServerTimeNow()
	for i, d in DailyLevels.on(DailyLevels.dayOf(now)) do
		dailyIds[i] = d.id
		local b = dailyCards[i]
		local label = b:FindFirstChild("Label", true) :: TextLabel?
		local sub = b:FindFirstChild("Sub", true) :: TextLabel?
		if label and sub then
			label.Text = string.upper(d.name)
			sub.Text = dailySub(d, callbacks.dailyStars(d.id))
		end
	end
	dailyMinute = math.ceil(DailyLevels.secondsLeft(now) / 60)
	if dailyTimer then
		local hours, minutes = dailyMinute // 60, dailyMinute % 60
		dailyTimer.Text = `NEW IN {if hours > 0 then `{hours}H {minutes}M` else `{minutes}M`}`
	end
end

-- Two cards at the bottom right, away from the column: these are courses of the day, not
-- another menu entry.
local function buildDaily(parent: Instance)
	local x, width = 0.7, 0.265
	local heading = quietLabel(parent, "DailyHeading", "DAILY LEVELS", Theme.text)
	heading.Font = FONT
	heading.Size = UDim2.fromScale(width * 0.6, 0.034)
	heading.Position = UDim2.fromScale(x, 0.597)
	local timer = quietLabel(parent, "DailyTimer", "", SUB_TEXT)
	timer.TextXAlignment = Enum.TextXAlignment.Right
	timer.Size = UDim2.fromScale(width * 0.4, 0.024)
	timer.Position = UDim2.fromScale(x + width * 0.6, 0.606)
	dailyTimer = timer
	for i = 1, 2 do
		local pos = UDim2.fromScale(x, 0.645 + (i - 1) * 0.112)
		local b = card(parent, `Daily{i}`, "", "", nil, UDim2.fromScale(width, 0.098), pos, false)
		GlassFx.breakable(b)
		b.Activated:Connect(function(input: InputObject)
			launch(b, input, function()
				callbacks.daily(dailyIds[i])
			end)
		end)
		dailyCards[i] = b
	end
	MenuUi.refreshDaily()
	-- The countdown, and the new pair at midnight UTC.
	task.spawn(function()
		while true do
			task.wait(1)
			if opened and math.ceil(DailyLevels.secondsLeft(workspace:GetServerTimeNow()) / 60) ~= dailyMinute then
				MenuUi.refreshDaily()
			end
		end
	end)
end

local function fadeWave(show: boolean)
	for i, f in waveTicks do
		local lit = 0.4 * math.sin((i - 0.5) / WAVE_TICKS * math.pi)
		Motion.tween(f, Motion.QUICK, { BackgroundTransparency = if show then 1 - lit else 1 })
	end
end

-- Call after every other UI module has built, so their buttons and panels exist.
function MenuUi.build(hud: Hud.Hud, cb: Callbacks)
	hudRef = hud
	callbacks = cb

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
	Skin.bind(function(colors)
		divider.BackgroundColor3 = colors.edge
	end)
	dividerFrame = divider
	for i = 1, WAVE_TICKS do
		local tick = Instance.new("Frame")
		tick.Name = `Wave{i}`
		tick.AnchorPoint = Vector2.new(0.5, 0.5)
		tick.Position = UDim2.fromScale(0.5, (i - 0.5) / WAVE_TICKS)
		tick.Size = UDim2.fromOffset(0, 2)
		tick.BackgroundTransparency = 1
		tick.BorderSizePixel = 0
		tick.ZIndex = 2
		tick.Parent = divider
		waveTicks[i] = tick
	end
	Skin.bind(function(colors)
		for _, tick in waveTicks do
			tick.BackgroundColor3 = colors.outline
		end
	end)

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
	GlassFx.breakable(play)
	play.Activated:Connect(function(input: InputObject)
		launch(play, input, cb.play)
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

	-- However many cards there are, they share the space down to the XP bar.
	local pitch = 0.528 / (#PANEL_BUTTONS + 1)
	local size = UDim2.fromScale(width, pitch * 0.84)
	local function row(i: number): UDim2
		return UDim2.fromScale(x, 0.41 + (i - 1) * pitch)
	end
	local infinite = card(col, "Infinite", "INFINITE", "Endless run, beat your best", "01", size, row(1), false)
	GlassFx.breakable(infinite)
	infinite.Activated:Connect(function(input: InputObject)
		launch(infinite, input, cb.infinite)
	end)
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

	buildDaily(col)

	local build = quietLabel(col, "Build", Config.BUILD, INDEX_TEXT)
	buildLabel = build
	build.Size = UDim2.fromScale(0.2, 0.024)
	build.Position = UDim2.fromScale(x, 0.962) -- clear of the XP bar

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

	-- A finger counts as the cursor while it is down.
	local function touched(input: InputObject)
		if opened and input.UserInputType == Enum.UserInputType.Touch then
			touchPoint = Vector2.new(input.Position.X, input.Position.Y)
		end
	end
	UserInputService.InputBegan:Connect(touched)
	UserInputService.InputChanged:Connect(touched)

	-- Easter eggs: any input keeps the title awake; clicks and keys go to the secrets.
	UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
		if not opened then
			return
		end
		lastInputAt = menuTime
		if not columnShown then
			return -- a panel has the screen
		end
		local kind = input.UserInputType
		if kind == Enum.UserInputType.MouseButton1 or kind == Enum.UserInputType.Touch then
			onMenuTap(Vector2.new(input.Position.X, input.Position.Y))
		elseif kind == Enum.UserInputType.Keyboard and not processed then
			onMenuKey(input.KeyCode)
		end
	end)
	UserInputService.InputChanged:Connect(function(input: InputObject)
		local kind = input.UserInputType
		if opened and (kind == Enum.UserInputType.MouseMovement or kind == Enum.UserInputType.Touch) then
			lastInputAt = menuTime
		end
	end)
	UserInputService.InputEnded:Connect(function(input: InputObject)
		if input.UserInputType == Enum.UserInputType.Touch then
			touchPoint = nil
		end
	end)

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
	Hud.skinButton(menuButton)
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

-- The line under PLAY: what it will ride.
function MenuUi.setPlayName(name: string)
	if playSub then
		playSub.Text = string.upper(name)
	end
end

-- `playName` is what PLAY will ride.
function MenuUi.open(playName: string)
	setOpen(true)
	impact = nil
	Hud.closePanels(hudRef)
	setRideHud(false)
	MenuUi.setPlayName(playName)
	MenuUi.refreshDaily()
	if root then
		root.Visible = true
	end
	if shadeFrame then
		Motion.tween(shadeFrame, Motion.SLIDE, { BackgroundTransparency = 0 })
	end
	if dividerFrame then
		Motion.tween(dividerFrame, Motion.SLIDE, { BackgroundTransparency = 0 })
	end
	if not Motion.reduced() then
		fadeWave(true)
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
			c.button.Visible = true -- the last one picked may still be in pieces
			table.insert(sliding, c.button)
		end
	end
	for i, b in sliding do
		local side = if table.find(dailyCards, b :: any) then 0.1 else -0.1 -- in from the edge it's on
		Motion.slideIn(b, UDim2.fromScale(side, 0), 0.06 * i)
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
	fadeWave(false)
	-- The cards shoot off to the left while the shade lifts off the track. If one of them
	-- just shattered, the rest are blown away from it instead, the nearest first.
	local hit = impact
	for i, c in cards do
		if c.button.Name == "Back" then
			continue
		end
		if hit then
			local home = Motion.home(c.button)
			local x, y = home.X.Scale - hit.X, home.Y.Scale - hit.Y
			local distance = math.max(math.sqrt(x * x + y * y), 0.05)
			local throw = UDim2.fromScale(x / distance * BLAST, y / distance * BLAST)
			Motion.slideOut(c.button, throw, 0.08 * distance)
		else
			local side = if table.find(dailyCards, c.button) then 0.2 else -0.2
			Motion.slideOut(c.button, UDim2.fromScale(side, 0), 0.015 * (i - 1))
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
