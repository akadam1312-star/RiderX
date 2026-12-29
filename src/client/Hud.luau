--!strict
-- Score, flip counter (it rides beside the bike), timer, phase meter, run messages, level name and picker, and the
-- mobile phase button. All text is white.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local BikeSim = require(ReplicatedStorage.Shared.BikeSim)
local Config = require(ReplicatedStorage.Shared.Config)
local FinishShow = require(ReplicatedStorage.Shared.FinishShow)
local Friends = require(ReplicatedStorage.Shared.Friends)
local HudSkins = require(ReplicatedStorage.Shared.HudSkins)
local LevelRegistry = require(ReplicatedStorage.Shared.LevelRegistry)
local Progression = require(ReplicatedStorage.Shared.Progression)
local SafeTop = require(ReplicatedStorage.Shared.SafeTop)
local Stars = require(ReplicatedStorage.Shared.Stars)
local Device = require("./Device")
local GlassFx = require("./GlassFx")
local Look = require("./Look")
local Motion = require("./Motion")
local PhaseBar = require("./PhaseBar")
local PhasePadView = require("./PhasePadView")
local Skin = require("./Skin")
local Theme = require("./Theme")
local TopBar = require("./TopBar")
local Types = require(ReplicatedStorage.Shared.Types)
local WorldSkins = require(ReplicatedStorage.Shared.WorldSkins)

-- The two running totals, bottom left.
export type Counter = "shards" | "xp"

export type Hud = {
	gui: ScreenGui,
	score: TextLabel,
	timer: TextLabel,
	best: TextLabel,
	flips: TextLabel,
	flipScale: UIScale,
	flipOffset: Vector2, -- smoothed screen position of the counter
	flipFades: { Tween },
	meter: Frame,
	phaseBar: PhaseBar.PhaseBar, -- draws the meter in the look of the GUI skin
	meterLabel: TextLabel,
	meterWasFull: boolean,
	message: TextLabel,
	subMessage: TextLabel,
	finishStars: { TextLabel }, -- the three stars over the finish message
	starRow: Frame, -- what holds them
	levelStars: { [string]: TextLabel }, -- star row on each level picker button
	levelPicks: { [string]: TextButton }, -- the buttons themselves
	nextLevel: string?, -- the one marked as next (Hud.setNextLevel)
	popup: TextLabel,
	messageToken: number, -- bumped on every show and hide, so an old fade can't clear a new message
	subPulse: Tween, -- the "hold to ride" line breathing
	phaseButton: TextButton,
	phasePad: PhasePadView.Pad, -- draws and moves that button
	hint: TextLabel,
	levelName: TextLabel,
	shards: TextLabel,
	playerLevel: TextLabel,
	xpFill: Frame,
	friends: TextLabel, -- the XP bonus for friends on the server, under the XP bar
	friendXp: number, -- what that bonus was in the last run, shown when its XP lands
	gains: { [Counter]: TextLabel }, -- the "+5" beside a corner counter
	held: { [Counter]: boolean }, -- see Hud.hold
	waiting: { [Counter]: number }, -- the total each held counter will show
	heldNotice: string?,
	notice: TextLabel,
	levelsButton: TextButton,
	levelPanel: Frame,
	dim: Frame, -- darkens the ride behind an open panel
	edgeLoops: { [Frame]: Tween }, -- the light running round each panel's edge
	isTouch: boolean, -- playing with a finger right now (Hud.followDevice)
	lastChain: number,
	lastScore: number,
	lastUpdate: number, -- os.clock() of the last update
}

local Hud = {}

local function label(parent: Instance, props: {
	name: string,
	size: UDim2,
	position: UDim2,
	anchor: Vector2?,
	text: string?,
	align: Enum.TextXAlignment?,
}): TextLabel
	local l = Instance.new("TextLabel")
	l.Name = props.name
	local anchor = props.anchor or Vector2.zero
	l.Size, l.Position = Look.roomy(props.size, props.position, anchor.Y)
	l.AnchorPoint = anchor
	l.BackgroundTransparency = 1
	l.FontFace = Look.NAME
	l.Text = props.text or ""
	l.TextScaled = true
	l.TextColor3 = Theme.text
	l.TextXAlignment = props.align or Enum.TextXAlignment.Center
	l.Parent = parent
	return l
end

local function formatTime(ticks: number): string
	return string.format("%.2f", ticks / Config.TICK_RATE)
end
Hud.formatTime = formatTime

local METER_SIZE = UDim2.fromScale(0.3, 0.034)
local METER_HOME = UDim2.fromScale(0.5, 0.935)
local NOTICE_HOME = UDim2.fromScale(0.5, 0.28)
local PANEL_HOME = UDim2.fromScale(0.5, 0.5)
local PANEL_BOTTOM = 0.88 -- the menu's BACK button is under this

-- Buttons that wear the GUI skin's colours.
function Hud.skinButton(b: TextButton)
	Skin.bind(function(colors)
		b.BackgroundColor3 = colors.button
		for _, child in b:GetChildren() do
			-- Not the outline round its letters (TextOutline looks after that).
			if child:IsA("UIStroke") and child.Name ~= "TextOutline" then
				(child :: UIStroke).Color = colors.outline
			end
		end
	end)
end

-- A dark glass panel in the middle of the screen, hidden until Hud.openPanel.
local function panelFrame(gui: ScreenGui, name: string): Frame
	local f = Instance.new("Frame")
	f.Name = name
	f.Size = UDim2.fromScale(0.6, 0.7)
	f.Position = PANEL_HOME
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	f.BackgroundTransparency = 0.03
	f.Active = true -- clicks on the panel don't reach what's under it
	f.Visible = false
	f.ZIndex = 5
	f:SetAttribute("Panel", true)
	f:SetAttribute("Open", false)
	f.Parent = gui
	Look.corner(f, 0.07)
	Look.drop(f, 40, 12)
	local halo = Look.halo(f, Theme.outline, 34)
	halo.Transparency = 0.78
	local shade = Instance.new("UIGradient")
	shade.Rotation = 90
	shade.Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(110, 110, 110))
	shade.Parent = f
	Look.weave(f, 5, 0.982)
	local stroke = Instance.new("UIStroke")
	stroke.Name = "Edge"
	stroke.Thickness = 1.5
	stroke.LineJoinMode = Enum.LineJoinMode.Miter
	stroke.Parent = f
	Skin.bind(function(colors)
		f.BackgroundColor3 = colors.panel
		halo.Color = colors.outline
		if not stroke:FindFirstChildOfClass("UIGradient") then
			stroke.Color = colors.edge -- once it has its running light, that sets the colour
		end
	end)
	return f
end

-- A "+5" that sits right after a counter's text, wherever that ends. `after` is the gap,
-- in text heights: shards have the "+" button there (ShardsUi).
local function gainLabel(counter: TextLabel, color: Color3, after: number): TextLabel
	local l = label(counter, {
		name = "Gain",
		size = UDim2.fromScale(0.8, 1.3),
		position = UDim2.fromScale(0, 0.5),
		anchor = Vector2.new(0, 0.5),
		align = Enum.TextXAlignment.Left,
	})
	l.TextColor3 = color
	l.TextTransparency = 1
	local function follow()
		l.Position = UDim2.new(0, counter.TextBounds.X + counter.AbsoluteSize.Y * after, 0.5, 0)
	end
	counter:GetPropertyChangedSignal("TextBounds"):Connect(follow)
	follow()
	return l
end

function Hud.new(isTouch: boolean): Hud
	local gui = Instance.new("ScreenGui")
	gui.Name = "HUD"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

	local dim = Instance.new("Frame")
	dim.Name = "Dim"
	dim.Size = UDim2.fromScale(1, 1)
	dim.BackgroundColor3 = Theme.background
	dim.BackgroundTransparency = 1
	dim.BorderSizePixel = 0
	dim.ZIndex = 0
	dim.Parent = gui

	label(gui, {
		name = "Title",
		size = UDim2.new(0.3, 0, 0.035, 0),
		position = UDim2.fromScale(0.02, 0.805), -- the top left corner is under Roblox's buttons
		text = `{string.upper(Config.GAME_NAME)}  {Config.BUILD}`,
		align = Enum.TextXAlignment.Left,
	})
	local levelName = label(gui, {
		name = "LevelName",
		size = UDim2.new(0.3, 0, 0.03, 0),
		position = UDim2.fromScale(0.02, 0.84),
		text = "",
		align = Enum.TextXAlignment.Left,
	})
	local shards = label(gui, {
		name = "Shards",
		size = UDim2.new(0.3, 0, 0.03, 0),
		position = UDim2.fromScale(0.02, 0.875),
		text = "",
		align = Enum.TextXAlignment.Left,
	})
	local playerLevel = label(gui, {
		name = "PlayerLevel",
		size = UDim2.new(0.3, 0, 0.028, 0),
		position = UDim2.fromScale(0.02, 0.91),
		text = "",
		align = Enum.TextXAlignment.Left,
	})
	-- Thin XP bar under the player level.
	local xpBar = Instance.new("Frame")
	xpBar.Name = "XpBar"
	xpBar.Size = UDim2.new(0.12, 0, 0.006, 0)
	xpBar.Position = UDim2.fromScale(0.02, 0.945)
	xpBar.BackgroundColor3 = Color3.new(1, 1, 1)
	xpBar.BackgroundTransparency = 0.85
	xpBar.BorderSizePixel = 0
	xpBar.Parent = gui
	local xpFill = Instance.new("Frame")
	xpFill.Name = "Fill"
	xpFill.Size = UDim2.fromScale(0, 1)
	xpFill.BackgroundColor3 = Color3.new(1, 1, 1)
	xpFill.BorderSizePixel = 0
	xpFill.Parent = xpBar
	-- Part of the bar, so it goes wherever the bar goes.
	local friends = label(xpBar, {
		name = "Friends",
		size = UDim2.fromScale(2.4, 3.8),
		position = UDim2.fromScale(0, 2),
		text = "",
		align = Enum.TextXAlignment.Left,
	})
	friends.TextColor3 = Theme.phaseBright
	local notice = label(gui, {
		name = "Notice",
		size = UDim2.new(0.5, 0, 0.04, 0),
		position = NOTICE_HOME,
		anchor = Vector2.new(0.5, 0.5),
		text = "",
	})
	local score = label(gui, {
		name = "Score",
		size = UDim2.new(0.3, 0, 0.055, 0),
		position = UDim2.fromScale(0.5, 0.02),
		anchor = Vector2.new(0.5, 0),
		text = "0",
	})
	local timer = label(gui, {
		name = "Timer",
		size = UDim2.new(0.25, 0, 0.06, 0),
		position = UDim2.fromScale(0.98, 0.03),
		anchor = Vector2.new(1, 0),
		text = "0.00",
		align = Enum.TextXAlignment.Right,
	})
	local best = label(gui, {
		name = "Best",
		size = UDim2.new(0.25, 0, 0.035, 0),
		position = UDim2.fromScale(0.98, 0.095),
		anchor = Vector2.new(1, 0),
		text = "",
		align = Enum.TextXAlignment.Right,
	})
	local flips = label(gui, {
		name = "Flips",
		size = UDim2.fromOffset(240, 40), -- followBike sizes it to the screen
		position = UDim2.fromScale(0.5, 0.5),
		anchor = Vector2.new(0.5, 0.5),
		text = "",
	})
	flips.FontFace = Look.SLANT
	local flipScale = Instance.new("UIScale")
	flipScale.Parent = flips
	local popup = label(gui, {
		name = "Popup",
		size = UDim2.new(0.4, 0, 0.05, 0),
		position = UDim2.fromScale(0.5, 0.19),
		anchor = Vector2.new(0.5, 0),
		text = "",
	})
	popup.Rotation = -6
	popup.FontFace = Look.SLANT

	-- Phase meter. A see-through frame of the bar's size; PhaseBar draws in and around it.
	local meter = Instance.new("Frame")
	meter.Name = "PhaseMeter"
	meter.Size = METER_SIZE
	meter.Position = METER_HOME
	meter.AnchorPoint = Vector2.new(0.5, 0.5)
	meter.BackgroundTransparency = 1
	meter.Parent = gui
	local meterLabel = label(gui, {
		name = "PhaseLabel",
		-- Above the reach of the tallest skin (BarArt.REACH).
		size = UDim2.new(0.3, 0, 0.028, 0),
		position = UDim2.fromScale(0.5, 0.853),
		anchor = Vector2.new(0.5, 0.5),
		text = "PHASE", -- Hud.followDevice adds the key
	})

	local message = label(gui, {
		name = "Message",
		size = UDim2.new(0.6, 0, 0.12, 0),
		position = UDim2.fromScale(0.5, FinishShow.MIDDLE.title),
		anchor = Vector2.new(0.5, 0.5),
		text = "",
	})
	local subMessage = label(gui, {
		name = "SubMessage",
		size = UDim2.new(0.6, 0, 0.045, 0),
		position = UDim2.fromScale(0.5, 0.49),
		anchor = Vector2.new(0.5, 0.5),
		text = "",
	})

	-- Three stars above the finish message, filled in one by one (Hud.showStars).
	local starRow = Instance.new("Frame")
	starRow.Name = "FinishStars"
	starRow.Size = UDim2.fromScale(0.24, 0.085)
	starRow.Position = UDim2.fromScale(0.5, FinishShow.MIDDLE.stars)
	starRow.AnchorPoint = Vector2.new(0.5, 0.5)
	starRow.BackgroundTransparency = 1
	starRow.Parent = gui
	local finishStars: { TextLabel } = {}
	for i = 1, Stars.MAX do
		local star = label(starRow, {
			name = `Star{i}`,
			size = UDim2.fromScale(1 / Stars.MAX, 1),
			position = UDim2.fromScale((i - 0.5) / Stars.MAX, 0.5),
			anchor = Vector2.new(0.5, 0.5),
			text = "★",
		})
		star.TextTransparency = 1
		table.insert(finishStars, star)
	end

	local hint = label(gui, {
		name = "Hint",
		size = UDim2.new(0.7, 0, 0.04, 0),
		position = UDim2.fromScale(0.5, 0.812),
		anchor = Vector2.new(0.5, 0.5),
		text = "",
	})

	local phasePad = PhasePadView.new(gui, isTouch)
	Skin.bind(function(colors)
		local classic = Skin.id() == HudSkins.CLASSIC
		xpFill.BackgroundColor3 = if classic then Color3.new(1, 1, 1) else colors.outline:Lerp(Color3.new(1, 1, 1), 0.35)
	end)

	-- Level picker: a LEVELS button opens a grid with one button per level.
	local levelsButton = Instance.new("TextButton")
	levelsButton.Name = "LevelsButton"
	-- The pixels keep it big enough for a thumb on a phone.
	levelsButton.Size = UDim2.new(0.08, 28, 0.03, 24)
	levelsButton.Position = UDim2.fromScale(0.98, 0.145)
	levelsButton.AnchorPoint = Vector2.new(1, 0)
	levelsButton.BackgroundTransparency = 0.2
	levelsButton.Text = "LEVELS"
	levelsButton.TextColor3 = Theme.text
	levelsButton.FontFace = Look.NAME
	levelsButton.TextScaled = true
	levelsButton.Parent = gui
	Look.button(levelsButton, Theme.track)
	local levelsPad = Instance.new("UIPadding")
	levelsPad.PaddingTop = UDim.new(0.2, 0)
	levelsPad.PaddingBottom = UDim.new(0.2, 0)
	levelsPad.PaddingLeft = UDim.new(0.06, 0)
	levelsPad.PaddingRight = UDim.new(0.06, 0)
	levelsPad.Parent = levelsButton
	Motion.centre(levelsButton)
	Motion.button(levelsButton)
	Hud.skinButton(levelsButton)

	local levelPanel = panelFrame(gui, "LevelPanel")
	levelPanel.Size = UDim2.fromScale(0.62, 0.74)
	local levelHeader = label(levelPanel, {
		name = "Header",
		size = UDim2.fromScale(0.5, 0.07),
		position = UDim2.fromScale(0.03, 0.03),
		text = "LEVELS",
		align = Enum.TextXAlignment.Left,
	})
	levelHeader.ZIndex = 7
	levelHeader.FontFace = Look.TITLE
	Look.header(levelPanel, 0.215, 0.12)

	local player = Players.LocalPlayer
	gui.Parent = player:WaitForChild("PlayerGui")
	TopBar.start(gui)

	return {
		gui = gui,
		score = score,
		timer = timer,
		best = best,
		flips = flips,
		flipScale = flipScale,
		flipOffset = Vector2.zero,
		flipFades = {},
		meter = meter,
		phaseBar = PhaseBar.new(meter),
		meterWasFull = false,
		meterLabel = meterLabel,
		message = message,
		subMessage = subMessage,
		finishStars = finishStars,
		starRow = starRow,
		levelStars = {},
		levelPicks = {},
		nextLevel = nil,
		popup = popup,
		messageToken = 0,
		subPulse = Motion.loop(subMessage, 0.9, { TextTransparency = 0.45 }),
		phaseButton = phasePad.button,
		phasePad = phasePad,
		hint = hint,
		levelName = levelName,
		shards = shards,
		playerLevel = playerLevel,
		xpFill = xpFill,
		friends = friends,
		friendXp = 0,
		gains = { shards = gainLabel(shards, Theme.shard, 1.8), xp = gainLabel(playerLevel, Theme.phaseBright, 0.6) },
		held = {},
		waiting = {},
		heldNotice = nil,
		notice = notice,
		levelsButton = levelsButton,
		levelPanel = levelPanel,
		dim = dim,
		edgeLoops = {},
		isTouch = isTouch,
		lastChain = 0,
		lastScore = 0,
		lastUpdate = os.clock(),
	}
end

-- `infiniteBest` is set in infinite mode: no timer there, the score (`infiniteScore`)
-- counts flips and sections passed, and the corner shows the high score and distance.
function Hud.update(hud: Hud, state: Types.BikeState?, bestTicks: number?, infiniteBest: number?, infiniteScore: number?, raceTicks: number?)
	if infiniteBest then
		hud.best.Text = if infiniteBest > 0 then `HIGH {infiniteBest}` else ""
	else
		hud.best.Text = if bestTicks then `BEST {formatTime(bestTicks)}` else ""
	end
	local now = os.clock()
	local dt = math.min(now - hud.lastUpdate, 0.1)
	hud.lastUpdate = now
	if not state then
		-- No run yet: an empty bar.
		PhaseBar.update(hud.phaseBar, 0, false, false, dt, Motion.reduced())
		if hud.isTouch then
			PhasePadView.update(hud.phasePad, 0, false, false, false, dt)
		end
		return
	end
	-- The score sits top centre; in infinite it's the point of the mode, so it's bigger.
	-- Infinite: bigger and a little lower.
	hud.score.Size = if infiniteBest then UDim2.new(0.5, 0, 0.135, 0) else UDim2.new(0.3, 0, 0.068, 0)
	hud.score.Position = UDim2.fromScale(0.5, if infiniteBest then 0.058 else 0.013)
	local score = if infiniteBest then infiniteScore or state.score else state.score
	if score > hud.lastScore then
		-- Punch in harder for bigger gains.
		Motion.pop(hud.score, 1.2 + 0.05 * math.min(score - hud.lastScore, 8))
		Motion.flashText(hud.score)
	end
	hud.lastScore = score
	if infiniteBest then
		hud.score.Text = tostring(score)
		hud.timer.Text = `{math.floor(math.max(0, state.maxX) / Config.Score.studsPerMeter)} m`
	else
		hud.score.Text = tostring(score)
		-- In a race the clock runs from GO through every crash.
		hud.timer.Text = formatTime(raceTicks or state.finishTick or state.tick)
	end

	local phasing = state.phaseTime > 0
	local fill = if phasing then state.phaseTime / Config.Phase.duration else state.meter
	local full = state.meter >= 1 and not phasing
	PhaseBar.update(hud.phaseBar, fill, full, phasing, dt, Motion.reduced())
	if full and not hud.meterWasFull then
		Motion.pop(hud.meterLabel, 1.4)
		Motion.flashText(hud.meterLabel)
	end
	hud.meterWasFull = full
	if hud.isTouch then
		PhasePadView.update(hud.phasePad, fill, full, phasing, state.status == "running", dt)
	end
end

local FLIP_FADE = TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

local function cancelFlipFade(hud: Hud)
	for _, tween in hud.flipFades do
		tween:Cancel()
	end
	table.clear(hud.flipFades)
end

-- The flip counter floats just above and behind the bike. It punches in on every new
-- flip, grows with the chain, and fades where it was once the chain or the run ends.
-- `position` is the bike in the world, or nil while something else owns the bike.
function Hud.followBike(hud: Hud, state: Types.BikeState?, position: Vector3?, dt: number)
	local l = hud.flips
	local chain = if state and position and state.status == "running" then BikeSim.displayChain(state) else 0
	if chain ~= hud.lastChain then
		local appearing = hud.lastChain == 0
		hud.lastChain = chain
		cancelFlipFade(hud)
		if chain > 0 then
			l.Text = if chain == 1 then "1 FLIP" else `{chain}x FLIPS`
			l.TextTransparency = 0
			local rest = 1 + 0.1 * math.min(chain - 1, 4)
			hud.flipScale.Scale = rest * 1.7
			l.Rotation = if chain % 2 == 0 then 6 else -22
			local pop = TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
			TweenService:Create(hud.flipScale, pop, { Scale = rest }):Play()
			TweenService:Create(l, pop, { Rotation = -8 }):Play()
			if appearing then
				hud.flipOffset = Vector2.zero -- start in place, don't slide in from the last one
			end
		else
			local fades = {
				TweenService:Create(l, FLIP_FADE, { TextTransparency = 1 }),
				TweenService:Create(hud.flipScale, FLIP_FADE, { Scale = 0.6 }),
			}
			hud.flipFades = fades
			for _, tween in fades do
				tween:Play()
			end
		end
	end
	if chain == 0 or not position then
		return
	end

	local camera = workspace.CurrentCamera
	local screen = camera:WorldToViewportPoint(position)
	local view = camera.ViewportSize
	local height = math.clamp(view.Y * 0.066, 26, 62)
	l.Size = UDim2.fromOffset(height * 6, height)
	local target = Vector2.new(screen.X - height * 1.8, screen.Y - height * 2)
	-- Trail the bike a little so it feels loose rather than glued on.
	local current = if hud.flipOffset == Vector2.zero then target else hud.flipOffset
	current = current:Lerp(target, 1 - math.exp(-14 * dt))
	hud.flipOffset = current
	local bob = math.sin(os.clock() * 7) * height * 0.08
	l.Position = UDim2.fromOffset(
		math.clamp(current.X, height * 2, math.max(height * 2, view.X - height * 2)),
		math.clamp(current.Y + bob, height, math.max(height, view.Y - height))
	)
end

local HINT_RANGE = 140 -- studs a tip stays up after its trigger point

-- Tutorial tip for the bike's position, if the level has tips.
function Hud.updateHint(hud: Hud, hints: { Types.HintDef }?, x: number, running: boolean)
	local text = ""
	if hints and running then
		local current: Types.HintDef? = nil
		for _, h in hints do
			if x >= h.x and x < h.x + HINT_RANGE then
				current = h
			end
		end
		if current then
			text = Device.words(current.text, current.touchText)
			text = WorldSkins.hint(Skin.id(), text)
		end
	end
	if hud.hint.Text ~= text then
		hud.hint.Text = text
		if text ~= "" then
			hud.hint.TextTransparency = 1
			Motion.tween(hud.hint, Motion.QUICK, { TextTransparency = 0 })
			Motion.slideIn(hud.hint, UDim2.fromScale(0, 0.03))
		end
	end
end

local function drawShards(hud: Hud, count: number)
	local gained = Motion.count(hud.shards, count, function(n)
		hud.shards.Text = `SHARDS  {n}`
	end)
	if gained then
		Motion.flashText(hud.shards)
	end
end

-- Player level and progress to the next one.
local function drawXp(hud: Hud, xp: number)
	local level, into, need = Progression.levelOf(xp)
	local before = hud.playerLevel:GetAttribute("Level")
	hud.playerLevel:SetAttribute("Level", level)
	hud.playerLevel.Text = `LEVEL {level}   {into}/{need} XP`
	if typeof(before) == "number" and level > before then
		-- Levelled up: the bar starts again from empty.
		hud.xpFill.Size = UDim2.fromScale(0, 1)
		Motion.pop(hud.playerLevel, 1.5)
		Motion.flashText(hud.playerLevel)
	end
	Motion.tween(hud.xpFill, TweenInfo.new(0.7, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), {
		Size = UDim2.fromScale(math.clamp(into / need, 0, 1), 1),
	})
end

function Hud.setShards(hud: Hud, count: number)
	if hud.held.shards then
		hud.waiting.shards = count
	else
		drawShards(hud, count)
	end
end

function Hud.setXp(hud: Hud, xp: number)
	if hud.held.xp then
		hud.waiting.xp = xp
	else
		drawXp(hud, xp)
	end
end

-- Keep the corner counters on their old numbers until Hud.release, so the end of a level
-- can hand the gains over one by one. New totals wait meanwhile.
function Hud.hold(hud: Hud)
	table.clear(hud.waiting)
	hud.held = { shards = true, xp = true }
end

-- Hold only the shard counter (while a loot box is being opened).
function Hud.holdShards(hud: Hud)
	hud.held.shards = true
end

function Hud.release(hud: Hud, counter: Counter)
	if not hud.held[counter] then
		return
	end
	hud.held[counter] = nil
	local value = hud.waiting[counter]
	hud.waiting[counter] = nil
	if value then
		if counter == "shards" then
			drawShards(hud, value)
		else
			drawXp(hud, value)
		end
	end
	local notice = hud.heldNotice
	if counter == "xp" and notice then
		hud.heldNotice = nil
		Hud.showNotice(hud, notice)
		hud.notice.Position = UDim2.fromScale(0.5, FinishShow.MIDDLE.notice) -- above the stars
	end
end

-- Say what the friends on this server are worth, or nothing without any.
function Hud.setFriends(hud: Hud, count: number)
	local text = if count > 0
		then `{count} {if count == 1 then "FRIEND" else "FRIENDS"} HERE  {Friends.bonusText(count)}`
		else ""
	if hud.friends.Text == text then
		return
	end
	hud.friends.Text = text
	if count > 0 then
		Motion.pop(hud.friends, 1.4)
	end
end

local GAIN_FADE = TweenInfo.new(0.7, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0, false, 1.6)

-- Pop "+n" beside a corner counter. It stays a moment, then fades.
function Hud.gain(hud: Hud, counter: Counter, amount: number)
	if amount <= 0 then
		return
	end
	local l = hud.gains[counter]
	l.Text = if counter == "xp" then `+{amount} XP` else `+{amount}`
	l.TextTransparency = 0
	Motion.pop(l, 1.8)
	Motion.tween(l, GAIN_FADE, { TextTransparency = 1 })
	if counter == "xp" and hud.friendXp > 0 then
		l.Text ..= `  ({hud.friendXp} FROM FRIENDS)`
		hud.friendXp = 0
		Motion.pop(hud.friends, 1.4)
	end
end

-- A short message in the middle of the screen that fades out. Level ups wait for the XP
-- to land.
function Hud.showNotice(hud: Hud, text: string)
	if hud.held.xp then
		hud.heldNotice = text
		return
	end
	local l = hud.notice
	l.Position = NOTICE_HOME
	l.Text = text
	l.TextTransparency = 0
	Motion.pop(l, 0.7)
	local info = TweenInfo.new(2.6, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	TweenService:Create(l, info, { TextTransparency = 1 }):Play()
end

-- From one button in the top-right column to the next.
Hud.TOP_PITCH = UDim2.new(0, 0, 0.034, 27)

-- A button in the top-right column, under LEVELS (MenuUi puts it in its row). Only for
-- what you need while riding; everything else belongs on the main menu.
function Hud.topButton(hud: Hud, name: string, text: string): TextButton
	local b = hud.levelsButton:Clone() :: TextButton
	b.Name = name
	b.Text = text
	b.Position = hud.levelsButton.Position + Hud.TOP_PITCH
	b.Parent = hud.gui
	Motion.button(b)
	Hud.skinButton(b)
	return b
end

-- A centred panel like the level picker, hidden until opened.
function Hud.panel(hud: Hud, name: string): Frame
	return panelFrame(hud.gui, name)
end

-- Panels ----------------------------------------------------------------------------
-- The "Open" attribute says whether a panel is open; Visible stays on a moment longer
-- while it slides away. Listen to the attribute, and open and close only through these.

function Hud.isPanelOpen(panel: Frame): boolean
	return panel:GetAttribute("Open") == true
end

function Hud.panels(hud: Hud): { Frame }
	local list: { Frame } = {}
	for _, child in hud.gui:GetChildren() do
		if child:IsA("Frame") and child:GetAttribute("Panel") then
			table.insert(list, child :: Frame)
		end
	end
	return list
end

-- Give a panel the height that fits under Roblox's buttons; returns its resting place.
local function fitPanel(panel: Frame): UDim2
	local full = panel:GetAttribute("FullSize")
	if typeof(full) ~= "UDim2" then
		full = panel.Size
		panel:SetAttribute("FullSize", full)
	end
	local size = full :: UDim2
	local bar, screen = TopBar.get()
	local height, centre = SafeTop.panel(bar, screen, size.Y.Scale, PANEL_BOTTOM)
	panel.Size = UDim2.new(size.X.Scale, size.X.Offset, height, size.Y.Offset)
	return UDim2.fromScale(PANEL_HOME.X.Scale, centre)
end

local function setDim(hud: Hud, on: boolean)
	Motion.tween(hud.dim, Motion.SLIDE, { BackgroundTransparency = if on then 0.45 else 1 })
end

local function slideAway(hud: Hud, panel: Frame, to: UDim2)
	panel:SetAttribute("Open", false)
	local function done()
		if not Hud.isPanelOpen(panel) then
			panel.Visible = false
			local loop = hud.edgeLoops[panel]
			if loop then
				loop:Pause()
			end
		end
	end
	if Motion.reduced() then
		done()
		return
	end
	local info = TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	Motion.tween(panel, info, { Position = to }).Completed:Once(done)
end

-- Start the light running round a panel's edge, in the skin's colours.
local function runEdge(hud: Hud, panel: Frame)
	local loop = hud.edgeLoops[panel]
	if not loop then
		local edge = panel:FindFirstChild("Edge") :: UIStroke
		loop = Motion.runningEdge(edge, Skin.colors().edge, Skin.colors().bright, 5)
		hud.edgeLoops[panel] = loop
	end
	loop:Play()
end

-- Put a GUI skin on: the phase bar and everything bound to client/Skin.
function Hud.setSkin(hud: Hud, id: string)
	if not HudSkins.get(id) or hud.phaseBar.skinId == id then
		return
	end
	hud.phaseBar.skinId = id
	Skin.set(id)
	-- The running lights have their colours baked in, so make new ones.
	for panel, loop in hud.edgeLoops do
		loop:Cancel()
		local edge = panel:FindFirstChild("Edge") :: UIStroke
		local light = edge:FindFirstChildOfClass("UIGradient")
		if light then
			light:Destroy()
		end
		edge.Color = Skin.colors().edge
	end
	table.clear(hud.edgeLoops)
	for _, panel in Hud.panels(hud) do
		if Hud.isPanelOpen(panel) and not Motion.reduced() then
			runEdge(hud, panel)
		end
	end
end

-- Panels rise from below. Going from one straight to another pushes the old one out to
-- the left while the new one follows it in from the right.
function Hud.openPanel(hud: Hud, panel: Frame)
	if Hud.isPanelOpen(panel) then
		return
	end
	-- Open the new one first, so there's never a moment with no panel open.
	panel:SetAttribute("Open", true)
	local swap = false
	for _, other in Hud.panels(hud) do
		if other ~= panel and Hud.isPanelOpen(other) then
			swap = true
			slideAway(hud, other, UDim2.fromScale(-0.6, 0.5))
		end
	end
	setDim(hud, true)
	local home = fitPanel(panel)
	panel.Visible = true
	if Motion.reduced() then
		panel.Position = home
		return
	end
	panel.Position = if swap then UDim2.fromScale(1.6, 0.5) else UDim2.fromScale(0.5, 1.5)
	Motion.tween(panel, Motion.SLIDE, { Position = home })
	runEdge(hud, panel)
end

-- Close every panel.
function Hud.isAnyPanelOpen(hud: Hud): boolean
	for _, panel in Hud.panels(hud) do
		if Hud.isPanelOpen(panel) then
			return true
		end
	end
	return false
end

function Hud.closePanels(hud: Hud)
	for _, panel in Hud.panels(hud) do
		if Hud.isPanelOpen(panel) then
			slideAway(hud, panel, UDim2.fromScale(0.5, 1.5))
		end
	end
	setDim(hud, false)
end

function Hud.togglePanel(hud: Hud, panel: Frame)
	if Hud.isPanelOpen(panel) then
		Hud.closePanels(hud)
	else
		Hud.openPanel(hud, panel)
	end
end

-- A button in a panel's header that goes to another panel. `before` runs first, to set that
-- one up.
function Hud.panelLink(hud: Hud, panel: Frame, text: string, target: string, size: UDim2, pos: UDim2, before: (() -> ())?)
	local b, edge = Look.newButton(panel, "Link", text, size, pos, Skin.colors().outline, false)
	Skin.bind(function(colors)
		Look.paint(b, colors.outline, false)
		edge.Color = colors.outline
	end)
	b.Activated:Connect(function()
		local other = hud.gui:FindFirstChild(target)
		if other then
			if before then
				before()
			end
			Hud.openPanel(hud, other :: Frame)
		end
	end)
end

-- For a controller ------------------------------------------------------------------

type Tabs = (by: number) -> GuiObject
local tabsOf: { [Frame]: Tabs } = {}
local backOf: { [Frame]: () -> () } = {}

-- Where a controller starts on a screen (the top left button otherwise).
Hud.PAD_FIRST = "PadFirst"

-- `step` opens the next tab (or the one before, -1) and returns its button: what the
-- bumpers do on this panel.
function Hud.setTabs(panel: Frame, step: Tabs, first: GuiObject)
	tabsOf[panel] = step
	first:SetAttribute(Hud.PAD_FIRST, true)
end

function Hud.stepTab(panel: Frame, by: number): GuiObject?
	local step = tabsOf[panel]
	return if step then step(by) else nil
end

-- What going back does on a panel where it's more than closing it.
function Hud.setBack(panel: Frame, back: () -> ())
	backOf[panel] = back
end

function Hud.goBack(hud: Hud, panel: Frame)
	local back = backOf[panel]
	if back then
		back()
	else
		Hud.closePanels(hud)
	end
end

-- The phase bar's label names the key, and only a finger has the PHASE button.
-- `changed` runs after a switch, to show or hide the button.
function Hud.followDevice(hud: Hud, changed: () -> ())
	Device.bind(function()
		hud.isTouch = Device.isTouch()
		hud.meterLabel.Text = if Device.isPad()
			then `PHASE  [{Device.name(Device.PHASE)}]`
			elseif hud.isTouch then "PHASE"
			else "PHASE  [SPACE]"
		changed()
	end)
end

-- Run `fn` each time the panel opens.
function Hud.onPanelOpen(panel: Frame, fn: () -> ())
	panel:GetAttributeChangedSignal("Open"):Connect(function()
		if Hud.isPanelOpen(panel) then
			fn()
		end
	end)
end

function Hud.setLevelName(hud: Hud, name: string)
	local text = string.upper(name)
	if hud.levelName.Text ~= text then
		hud.levelName.Text = text
		Motion.slideIn(hud.levelName, UDim2.fromScale(-0.15, 0))
	end
end

-- What recording mode (client/Recording) keeps off the screen while riding.
Hud.OFF_CAMERA = {
	Title = true,
	LevelName = true,
	Timer = true,
	Best = true,
	PhaseLabel = true,
	Hint = true,
	Shards = true,
	PlayerLevel = true,
	XpBar = true,
	MenuButton = true,
	LevelsButton = true,
	DebugButton = true,
	SpectateButton = true,
	FilmButton = true,
} :: { [string]: boolean }

-- MenuUi.refreshRideHud shows and hides the pieces afterwards. The phase bar moves in from
-- the edges of a vertical crop, clear of the captions that TikTok and Shorts put there.
function Hud.setRecording(hud: Hud, on: boolean)
	hud.gui:SetAttribute("Recording", on)
	hud.meter.Size = if on then UDim2.fromScale(0.21, 0.028) else METER_SIZE
	hud.meter.Position = if on then UDim2.fromScale(0.5, 0.77) else METER_HOME
end

function Hud.isRecording(hud: Hud): boolean
	return hud.gui:GetAttribute("Recording") == true
end

-- Show or hide what belongs to the run itself, for an end screen that takes over the
-- middle of the screen. The corner counters and the buttons stay.
function Hud.setRunHud(hud: Hud, shown: boolean)
	local recording = Hud.isRecording(hud)
	local riding: { GuiObject } =
		{ hud.score, hud.timer, hud.best, hud.flips, hud.popup, hud.meter, hud.meterLabel, hud.hint }
	for _, obj in riding do
		obj.Visible = shown and not (recording and Hud.OFF_CAMERA[obj.Name])
	end
	hud.phaseButton.Visible = shown and hud.isTouch -- filming on a phone still needs it
end

export type LevelEntry = { id: string, name: string }

local STAR_HEX = Theme.star:ToHex()

-- Gold for stars earned, faint outlines for the rest.
local function drawLevelStars(row: TextLabel, stars: number)
	local n = math.clamp(math.floor(stars), 0, Stars.MAX)
	local filled = string.rep("★", n)
	local empty = string.rep("☆", Stars.MAX - n)
	row.Text = `<font color="#{STAR_HEX}">{filled}</font><font color="#a9c4c9">{empty}</font>`
end

-- Show each level's best star rating on the picker.
function Hud.setLevelStars(hud: Hud, stars: { [string]: number })
	for id, row in hud.levelStars do
		local n = stars[id]
		drawLevelStars(row, if typeof(n) == "number" then n else 0)
	end
end

local LEVEL_COLUMNS = 4

-- The marked level is painted like PLAY and says NEXT where its stars will be.
local function paintPick(hud: Hud, id: string)
	local b, row = hud.levelPicks[id], hud.levelStars[id]
	if not b then
		return
	end
	local isNext = id == hud.nextLevel
	Look.paint(b, Skin.colors().outline, isNext)
	if isNext then
		if row then
			row.Text = "NEXT"
			row.TextColor3 = Look.INK
			row.FontFace = Look.LOUD
		end
		return
	end
	b:SetAttribute("Bg", Look.STEEL)
	b.BackgroundColor3 = Look.STEEL
	b.TextColor3 = Theme.text
	if row then
		row.Font = Enum.Font.GothamBlack
		row.TextColor3 = Theme.star
	end
end

-- Mark the first level the player hasn't beaten on the picker (nil = all beaten). Call it
-- after Hud.setLevelStars, which draws stars on every level.
function Hud.setNextLevel(hud: Hud, id: string?)
	local old = hud.nextLevel
	hud.nextLevel = id
	if old and old ~= id then
		paintPick(hud, old)
	end
	if id then
		paintPick(hud, id)
	end
end

-- Fill the level picker, a scrolling grid that takes any number of levels. `onPick` gets
-- the chosen level id; the panel closes itself.
function Hud.buildLevelSelect(hud: Hud, entries: { LevelEntry }, onPick: (string) -> ())
	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = "Levels"
	scroll.Size = UDim2.fromScale(0.95, 0.84)
	scroll.Position = UDim2.fromScale(0.03, 0.13)
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.ScrollBarThickness = 5
	scroll.ScrollBarImageColor3 = Theme.track
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.CanvasSize = UDim2.new()
	scroll.ZIndex = 6
	scroll.Parent = hud.levelPanel
	local scrollPad = Instance.new("UIPadding")
	-- Room for the outer buttons to swell without being cut off.
	scrollPad.PaddingTop = UDim.new(0, 6)
	scrollPad.PaddingBottom = UDim.new(0, 8)
	scrollPad.PaddingLeft = UDim.new(0, 8)
	scrollPad.PaddingRight = UDim.new(0, 14)
	scrollPad.Parent = scroll
	local grid = Instance.new("UIGridLayout")
	grid.CellPadding = UDim2.new(0.02, 0, 0, 10)
	grid.SortOrder = Enum.SortOrder.LayoutOrder
	grid.Parent = scroll
	-- Rows are a set share of the visible height, however many there are.
	local function sizeCells()
		grid.CellSize = UDim2.new(0.98 / LEVEL_COLUMNS - 0.015, 0, 0, math.max(34, math.floor(scroll.AbsoluteSize.Y * 0.15)))
	end
	scroll:GetPropertyChangedSignal("AbsoluteSize"):Connect(sizeCells)
	sizeCells()

	local buttons: { GuiObject } = {}
	for i, entry in entries do
		local slot = Motion.slot(scroll, entry.id, i)
		slot.ZIndex = 6
		local b = Instance.new("TextButton")
		b.Name = "Pick"
		b.BackgroundColor3 = Look.STEEL
		b.AutoButtonColor = false
		b.Text = entry.name
		b.TextColor3 = Theme.text
		b.FontFace = Look.NAME
		b.TextScaled = true
		b.ZIndex = 6
		Motion.fill(b, slot)
		local stroke = Look.button(b, Theme.outline)
		local pad = Instance.new("UIPadding")
		pad.PaddingLeft = UDim.new(0.06, 0)
		pad.PaddingRight = UDim.new(0.06, 0)
		pad.PaddingTop = UDim.new(0.18, 0)
		pad.PaddingBottom = UDim.new(0.18, 0)
		pad.Parent = b
		if LevelRegistry.counts(entry.id) then
			-- Best star rating, under the name (Hud.setLevelStars fills it in).
			pad.PaddingTop = UDim.new(0.07, 0)
			pad.PaddingBottom = UDim.new(0.36, 0)
			local row = Instance.new("TextLabel")
			row.Name = "Stars"
			row.Size = UDim2.fromScale(1, 0.62)
			row.Position = UDim2.new(0.5, 0, 1, 2)
			row.AnchorPoint = Vector2.new(0.5, 0)
			row.BackgroundTransparency = 1
			row.Font = Enum.Font.GothamBlack
			row.TextScaled = true
			row.RichText = true
			row.TextColor3 = Theme.star
			row.ZIndex = 6
			row.Parent = b
			hud.levelStars[entry.id] = row
			drawLevelStars(row, 0)
		end
		hud.levelPicks[entry.id] = b
		b:SetAttribute("Bg", Look.STEEL)
		Skin.bind(function(colors)
			stroke.Color = colors.outline
			if entry.id == hud.nextLevel then
				paintPick(hud, entry.id)
			end
		end)
		Motion.button(b, { hover = 1.06 })
		Motion.pointed(b, function()
			local lit = if entry.id == hud.nextLevel then Color3.new(1, 1, 1) else Skin.colors().outline
			Motion.tween(b, Motion.QUICK, { BackgroundColor3 = (b:GetAttribute("Bg") :: Color3):Lerp(lit, 0.45) })
		end, function()
			Motion.tween(b, Motion.QUICK, { BackgroundColor3 = b:GetAttribute("Bg") :: Color3 })
		end)
		GlassFx.breakable(b)
		b.Activated:Connect(function(input: InputObject)
			-- Not while it slides away: a double click must not pick twice.
			if Hud.isPanelOpen(hud.levelPanel) then
				GlassFx.shatter(b, input)
				Hud.closePanels(hud)
				onPick(entry.id)
			end
		end)
		table.insert(buttons, b)
	end
	Hud.onPanelOpen(hud.levelPanel, function()
		-- Start at the row with the next level, with the one before it still in view.
		local index = 1
		for i, entry in entries do
			if entry.id == hud.nextLevel then
				index = i
			end
		end
		local row = (index - 1) // LEVEL_COLUMNS
		local pitch = grid.CellSize.Y.Offset + grid.CellPadding.Y.Offset
		scroll.CanvasPosition = Vector2.new(0, math.max(row - 1, 0) * pitch)
		Motion.cascade(buttons, UDim2.fromScale(0, 0.9))
	end)
	hud.levelsButton.Activated:Connect(function()
		Hud.togglePanel(hud, hud.levelPanel)
	end)
end

function Hud.levelSelectOpen(hud: Hud): boolean
	return Hud.isPanelOpen(hud.levelPanel)
end

-- Show the three stars over the finish message, all still to be earned.
function Hud.dimStars(hud: Hud)
	for _, star in hud.finishStars do
		star.TextColor3 = Color3.fromRGB(90, 122, 128)
		star.Text = "☆"
		star.TextTransparency = 1
		Motion.tween(star, Motion.QUICK, { TextTransparency = 0.3 })
	end
end

-- Pop star `i` in gold.
function Hud.lightStar(hud: Hud, i: number)
	local star = hud.finishStars[i]
	star.Text = "★"
	star.TextColor3 = Theme.star
	Motion.tween(star, Motion.PRESS, { TextTransparency = 0 })
	Motion.pop(star, 1.9)
	GlassFx.tap(star)
	if i == Stars.MAX then
		Motion.flashText(star, Theme.star)
	end
end

-- Fill in a finish's stars one at a time over the finish message: earned ones pop in
-- gold, the rest stay faint. Cleared by the next message.
function Hud.showStars(hud: Hud, stars: number)
	local token = hud.messageToken
	Hud.dimStars(hud)
	for i = 1, math.clamp(math.floor(stars), 0, Stars.MAX) do
		task.delay(0.25 + 0.28 * i, function()
			if token == hud.messageToken then
				Hud.lightStar(hud, i)
			end
		end)
	end
end

local function hideStars(hud: Hud)
	for _, star in hud.finishStars do
		Motion.tween(star, Motion.QUICK, { TextTransparency = 1 })
	end
end

-- How far down the screen the finish message and its stars are. The next message puts them
-- back in the middle.
function Hud.placeFinish(hud: Hud, title: number, stars: number)
	hud.message.Position = UDim2.fromScale(0.5, title)
	hud.starRow.Position = UDim2.fromScale(0.5, stars)
end

-- "crash" shakes the title, "win" lights it up.
export type MessageMood = "crash" | "win"

function Hud.showMessage(hud: Hud, title: string, sub: string?, mood: MessageMood?)
	hideStars(hud)
	Hud.placeFinish(hud, FinishShow.MIDDLE.title, FinishShow.MIDDLE.stars)
	hud.messageToken += 1
	local message, subMessage = hud.message, hud.subMessage
	-- The same title again (the server confirming a crash) only updates the line under it.
	local fresh = message.Text ~= title or message.TextTransparency > 0.5
	message.Text = title
	Motion.tween(message, Motion.PRESS, { TextTransparency = 0 })
	if fresh then
		Motion.pop(message, 1.7)
		if mood == "crash" then
			Motion.wobble(message, 7)
		elseif mood == "win" then
			Motion.flashText(message)
			GlassFx.celebrate(message)
		end
	end
	local line = sub or ""
	if fresh or subMessage.Text ~= line then
		subMessage.Text = line
		Motion.slideIn(subMessage, UDim2.fromScale(0, 0.03))
	end
	hud.subPulse:Cancel()
	if Motion.reduced() then
		Motion.tween(subMessage, Motion.PRESS, { TextTransparency = 0 })
	else
		subMessage.TextTransparency = 0
		hud.subPulse:Play()
	end
end

function Hud.hideMessage(hud: Hud)
	hideStars(hud)
	hud.messageToken += 1
	local token = hud.messageToken
	hud.subPulse:Cancel()
	Motion.tween(hud.message, Motion.QUICK, { TextTransparency = 1 })
	Motion.tween(hud.subMessage, Motion.QUICK, { TextTransparency = 1 })
	task.delay(Motion.QUICK.Time, function()
		if token == hud.messageToken then
			hud.message.Text = ""
			hud.subMessage.Text = ""
		end
	end)
end

-- Small "+1" that floats up from a point in the world (the bike) and fades.
function Hud.popAtWorld(hud: Hud, position: Vector3, text: string)
	local camera = workspace.CurrentCamera
	local screen, onScreen = camera:WorldToViewportPoint(position)
	if not onScreen then
		return
	end
	local l = Instance.new("TextLabel")
	l.Name = "WorldPop"
	l.Size = UDim2.fromOffset(60, 26)
	l.AnchorPoint = Vector2.new(0.5, 1)
	l.Position = UDim2.fromOffset(screen.X + 30, screen.Y - 20)
	l.BackgroundTransparency = 1
	l.FontFace = Look.BODY
	l.Text = text
	l.TextScaled = true
	l.TextColor3 = Theme.text
	l.Parent = hud.gui
	Motion.pop(l, 1.8)
	local info = TweenInfo.new(0.7, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(l, info, {
		Position = UDim2.fromOffset(screen.X + 30, screen.Y - 70),
		TextTransparency = 1,
	}):Play()
	task.delay(0.75, function()
		l:Destroy()
	end)
end

local FLIP_NAMES = { "flip!", "double flip!", "triple flip!", "quad flip!" }

-- Name for a landing with `flips` flips, e.g. "perfect double flip!".
function Hud.flipName(flips: number, perfect: boolean): string
	local name = FLIP_NAMES[flips] or `{flips}x flip!`
	return if perfect then `perfect {name}` else name
end

-- Slim, tilted landing text that pops out where you landed and drifts off as it fades.
-- `power` (0..1, shared/Impact) makes it bigger for bigger landings.
function Hud.popLanding(hud: Hud, position: Vector3, text: string, power: number)
	local camera = workspace.CurrentCamera
	local screen, onScreen = camera:WorldToViewportPoint(position)
	if not onScreen then
		return
	end
	local height = math.clamp(camera.ViewportSize.Y * 0.054, 22, 48) * (0.9 + 0.8 * power)
	local l = Instance.new("TextLabel")
	l.Name = "LandingText"
	l.AnchorPoint = Vector2.new(0, 0.5)
	l.Size = UDim2.fromOffset(height * 10, height)
	l.Position = UDim2.fromOffset(screen.X - height * 0.5, screen.Y + height * 0.6)
	l.BackgroundTransparency = 1
	l.FontFace = Look.SLANT
	l.Text = text
	l.TextScaled = true
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.TextColor3 = Theme.text
	l.Rotation = -28
	l.Parent = hud.gui
	Motion.pop(l, 0.4)
	local info = TweenInfo.new(1.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(l, info, {
		Position = UDim2.fromOffset(screen.X + height * 1.5, screen.Y - height * 0.8),
		TextTransparency = 1,
	}):Play()
	task.delay(1.15, function()
		l:Destroy()
	end)
end

function Hud.popPoints(hud: Hud, text: string)
	local popup = hud.popup
	popup.Text = text
	popup.TextTransparency = 0
	Motion.pop(popup, 0.5)
	Motion.slideIn(popup, UDim2.fromScale(0, 0.04))
	local info = TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	TweenService:Create(popup, info, { TextTransparency = 1 }):Play()
end

return Hud
