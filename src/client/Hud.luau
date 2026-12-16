--!strict
-- Score, flip counter, timer, phase meter, run messages, level name and picker, and the
-- mobile phase button. All text is white.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local BikeSim = require(ReplicatedStorage.Shared.BikeSim)
local Config = require(ReplicatedStorage.Shared.Config)
local Progression = require(ReplicatedStorage.Shared.Progression)
local Theme = require("./Theme")
local Types = require(ReplicatedStorage.Shared.Types)

export type Hud = {
	gui: ScreenGui,
	score: TextLabel,
	timer: TextLabel,
	best: TextLabel,
	flips: TextLabel,
	flipScale: UIScale,
	meterFill: Frame,
	meterLabel: TextLabel,
	message: TextLabel,
	subMessage: TextLabel,
	popup: TextLabel,
	phaseButton: TextButton,
	hint: TextLabel,
	levelName: TextLabel,
	shards: TextLabel,
	playerLevel: TextLabel,
	xpFill: Frame,
	notice: TextLabel,
	levelsButton: TextButton,
	levelPanel: Frame,
	isTouch: boolean,
	lastChain: number,
}

local Hud = {}

local FONT = Enum.Font.GothamBlack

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
	l.Size = props.size
	l.Position = props.position
	l.AnchorPoint = props.anchor or Vector2.zero
	l.BackgroundTransparency = 1
	l.Font = FONT
	l.Text = props.text or ""
	l.TextScaled = true
	l.TextColor3 = Theme.text
	l.TextXAlignment = props.align or Enum.TextXAlignment.Center
	local stroke = Instance.new("UIStroke")
	stroke.Color = Theme.textStroke
	stroke.Thickness = 1.5
	stroke.Transparency = 0.4
	stroke.Parent = l
	l.Parent = parent
	return l
end

local function formatTime(ticks: number): string
	return string.format("%.2f", ticks / Config.TICK_RATE)
end
Hud.formatTime = formatTime

function Hud.new(isTouch: boolean): Hud
	local gui = Instance.new("ScreenGui")
	gui.Name = "HUD"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

	label(gui, {
		name = "Title",
		size = UDim2.new(0.3, 0, 0.035, 0),
		position = UDim2.fromScale(0.02, 0.02),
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
	local notice = label(gui, {
		name = "Notice",
		size = UDim2.new(0.5, 0, 0.04, 0),
		position = UDim2.fromScale(0.5, 0.28),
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
		size = UDim2.new(0.4, 0, 0.07, 0),
		position = UDim2.fromScale(0.5, 0.11),
		anchor = Vector2.new(0.5, 0),
		text = "",
	})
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
	popup.FontFace = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Heavy, Enum.FontStyle.Italic)

	-- Phase meter
	local meter = Instance.new("Frame")
	meter.Name = "PhaseMeter"
	meter.Size = UDim2.new(0.3, 0, 0.025, 0)
	meter.Position = UDim2.fromScale(0.5, 0.93)
	meter.AnchorPoint = Vector2.new(0.5, 0.5)
	meter.BackgroundColor3 = Color3.fromRGB(10, 25, 30)
	meter.BorderSizePixel = 0
	meter.Parent = gui
	local meterStroke = Instance.new("UIStroke")
	meterStroke.Color = Theme.giver
	meterStroke.Thickness = 2
	meterStroke.Parent = meter
	local meterFill = Instance.new("Frame")
	meterFill.Name = "Fill"
	meterFill.Size = UDim2.fromScale(0, 1)
	meterFill.BackgroundColor3 = Theme.giver
	meterFill.BorderSizePixel = 0
	meterFill.Parent = meter
	local meterLabel = label(gui, {
		name = "PhaseLabel",
		size = UDim2.new(0.3, 0, 0.03, 0),
		position = UDim2.fromScale(0.5, 0.895),
		anchor = Vector2.new(0.5, 0.5),
		text = if isTouch then "PHASE" else "PHASE  [SPACE]",
	})

	local message = label(gui, {
		name = "Message",
		size = UDim2.new(0.6, 0, 0.12, 0),
		position = UDim2.fromScale(0.5, 0.4),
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

	local hint = label(gui, {
		name = "Hint",
		size = UDim2.new(0.7, 0, 0.04, 0),
		position = UDim2.fromScale(0.5, 0.84),
		anchor = Vector2.new(0.5, 0.5),
		text = "",
	})

	local phaseButton = Instance.new("TextButton")
	phaseButton.Name = "PhaseButton"
	phaseButton.Size = UDim2.fromScale(0.16, 0.16)
	phaseButton.Position = UDim2.fromScale(0.95, 0.9)
	phaseButton.AnchorPoint = Vector2.new(1, 1)
	phaseButton.BackgroundColor3 = Color3.fromRGB(0, 60, 55)
	phaseButton.BackgroundTransparency = 0.2
	phaseButton.Text = "PHASE"
	phaseButton.TextColor3 = Theme.text
	phaseButton.Font = FONT
	phaseButton.TextScaled = true
	phaseButton.Visible = isTouch
	phaseButton.Parent = gui
	local aspect = Instance.new("UIAspectRatioConstraint")
	aspect.Parent = phaseButton
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = phaseButton
	local buttonStroke = Instance.new("UIStroke")
	buttonStroke.Color = Theme.giver
	buttonStroke.Thickness = 3
	buttonStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	buttonStroke.Parent = phaseButton
	local padding = Instance.new("UIPadding")
	padding.PaddingLeft = UDim.new(0.18, 0)
	padding.PaddingRight = UDim.new(0.18, 0)
	padding.Parent = phaseButton

	-- Level picker: a LEVELS button opens a grid with one button per level.
	local levelsButton = Instance.new("TextButton")
	levelsButton.Name = "LevelsButton"
	levelsButton.Size = UDim2.new(0.1, 0, 0.045, 0)
	levelsButton.Position = UDim2.fromScale(0.98, 0.145)
	levelsButton.AnchorPoint = Vector2.new(1, 0)
	levelsButton.BackgroundColor3 = Color3.fromRGB(0, 30, 34)
	levelsButton.BackgroundTransparency = 0.3
	levelsButton.Text = "LEVELS"
	levelsButton.TextColor3 = Theme.text
	levelsButton.Font = FONT
	levelsButton.TextScaled = true
	levelsButton.Parent = gui
	local levelsStroke = Instance.new("UIStroke")
	levelsStroke.Color = Theme.track
	levelsStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	levelsStroke.Parent = levelsButton
	local levelsPad = Instance.new("UIPadding")
	levelsPad.PaddingTop = UDim.new(0.18, 0)
	levelsPad.PaddingBottom = UDim.new(0.18, 0)
	levelsPad.Parent = levelsButton

	local levelPanel = Instance.new("Frame")
	levelPanel.Name = "LevelPanel"
	levelPanel.Size = UDim2.fromScale(0.5, 0.55)
	levelPanel.Position = UDim2.fromScale(0.5, 0.5)
	levelPanel.AnchorPoint = Vector2.new(0.5, 0.5)
	levelPanel.BackgroundColor3 = Color3.fromRGB(0, 8, 10)
	levelPanel.BackgroundTransparency = 0.1
	levelPanel.Visible = false
	levelPanel.ZIndex = 5
	levelPanel.Parent = gui
	local panelStroke = Instance.new("UIStroke")
	panelStroke.Color = Theme.track
	panelStroke.Parent = levelPanel
	local panelPad = Instance.new("UIPadding")
	panelPad.PaddingTop = UDim.new(0.04, 0)
	panelPad.PaddingBottom = UDim.new(0.04, 0)
	panelPad.PaddingLeft = UDim.new(0.04, 0)
	panelPad.PaddingRight = UDim.new(0.04, 0)
	panelPad.Parent = levelPanel
	local grid = Instance.new("UIGridLayout")
	grid.CellSize = UDim2.fromScale(0.3, 0.2)
	grid.CellPadding = UDim2.fromScale(0.03, 0.04)
	grid.SortOrder = Enum.SortOrder.LayoutOrder
	grid.HorizontalAlignment = Enum.HorizontalAlignment.Center
	grid.Parent = levelPanel

	local player = Players.LocalPlayer
	gui.Parent = player:WaitForChild("PlayerGui")

	return {
		gui = gui,
		score = score,
		timer = timer,
		best = best,
		flips = flips,
		flipScale = flipScale,
		meterFill = meterFill,
		meterLabel = meterLabel,
		message = message,
		subMessage = subMessage,
		popup = popup,
		phaseButton = phaseButton,
		hint = hint,
		levelName = levelName,
		shards = shards,
		playerLevel = playerLevel,
		xpFill = xpFill,
		notice = notice,
		levelsButton = levelsButton,
		levelPanel = levelPanel,
		isTouch = isTouch,
		lastChain = 0,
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
	if not state then
		return
	end
	-- The score sits top centre; in infinite it's the point of the mode, so it's bigger.
	-- Infinite: bigger and a little lower, with the flip counter under it.
	hud.score.Size = if infiniteBest then UDim2.new(0.5, 0, 0.11, 0) else UDim2.new(0.3, 0, 0.055, 0)
	hud.score.Position = UDim2.fromScale(0.5, if infiniteBest then 0.07 else 0.02)
	hud.flips.Position = UDim2.fromScale(0.5, if infiniteBest then 0.19 else 0.11)
	if infiniteBest then
		hud.score.Text = tostring(infiniteScore or state.score)
		hud.timer.Text = `{math.floor(math.max(0, state.maxX) / Config.Score.studsPerMeter)} m`
	else
		hud.score.Text = tostring(state.score)
		-- In a race the clock runs from GO through every crash.
		hud.timer.Text = formatTime(raceTicks or state.finishTick or state.tick)
	end

	local chain = BikeSim.displayChain(state)
	if chain ~= hud.lastChain then
		hud.lastChain = chain
		if chain > 0 then
			hud.flips.Text = if chain == 1 then "1 FLIP" else `{chain}x FLIPS`
			hud.flipScale.Scale = 1.35
			TweenService:Create(hud.flipScale, TweenInfo.new(0.25, Enum.EasingStyle.Back), { Scale = 1 }):Play()
		else
			hud.flips.Text = ""
		end
	end

	local phasing = state.phaseTime > 0
	local fill = if phasing then state.phaseTime / Config.Phase.duration else state.meter
	hud.meterFill.Size = UDim2.fromScale(fill, 1)
	local full = state.meter >= 1 and not phasing
	local pulse = 0.5 + 0.5 * math.sin(os.clock() * 8)
	hud.meterFill.BackgroundColor3 = if phasing
		then Theme.phaseBright
		elseif full then Theme.giver:Lerp(Theme.phaseBright, pulse * 0.5)
		else Theme.glow
	hud.phaseButton.BackgroundTransparency = if full then 0.05 else 0.5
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
			text = if hud.isTouch and current.touchText then current.touchText else current.text
		end
	end
	if hud.hint.Text ~= text then
		hud.hint.Text = text
	end
end

function Hud.setShards(hud: Hud, count: number)
	hud.shards.Text = `SHARDS  {count}`
end

-- Player level and progress to the next one.
function Hud.setXp(hud: Hud, xp: number)
	local level, into, need = Progression.levelOf(xp)
	hud.playerLevel.Text = `LEVEL {level}   {into}/{need} XP`
	hud.xpFill.Size = UDim2.fromScale(math.clamp(into / need, 0, 1), 1)
end

-- A short message in the middle of the screen that fades out.
function Hud.showNotice(hud: Hud, text: string)
	local l = hud.notice
	l.Text = text
	l.TextTransparency = 0
	local info = TweenInfo.new(2.6, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	TweenService:Create(l, info, { TextTransparency = 1 }):Play()
end

-- A small button in the top-right column, under LEVELS (row 1, 2, ...).
function Hud.topButton(hud: Hud, name: string, text: string, row: number): TextButton
	local b = hud.levelsButton:Clone() :: TextButton
	b.Name = name
	b.Text = text
	b.Position = UDim2.fromScale(0.98, 0.145 + row * 0.055)
	b.Parent = hud.gui
	return b
end

-- A centred panel like the level picker, hidden until opened.
function Hud.panel(hud: Hud, name: string): Frame
	local f = Instance.new("Frame")
	f.Name = name
	f.Size = UDim2.fromScale(0.6, 0.7)
	f.Position = UDim2.fromScale(0.5, 0.5)
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	f.BackgroundColor3 = Color3.fromRGB(0, 8, 10)
	f.BackgroundTransparency = 0.05
	f.Visible = false
	f.ZIndex = 5
	f:SetAttribute("Panel", true)
	f.Parent = hud.gui
	local stroke = Instance.new("UIStroke")
	stroke.Color = Theme.track
	stroke.Parent = f
	return f
end

-- Close every panel except `keep`.
function Hud.closePanels(hud: Hud, keep: GuiObject?)
	for _, child in hud.gui:GetChildren() do
		if child:IsA("Frame") and child ~= keep and child:GetAttribute("Panel") then
			(child :: Frame).Visible = false
		end
	end
	if hud.levelPanel ~= keep then
		hud.levelPanel.Visible = false
	end
end

function Hud.setLevelName(hud: Hud, name: string)
	hud.levelName.Text = string.upper(name)
end

export type LevelEntry = { id: string, name: string }

-- Fill the level picker. `onPick` gets the chosen level id; the panel closes itself.
function Hud.buildLevelSelect(hud: Hud, entries: { LevelEntry }, onPick: (string) -> ())
	-- Three to a row; shrink the rows so every level fits on the panel.
	local grid = hud.levelPanel:FindFirstChildOfClass("UIGridLayout") :: UIGridLayout?
	if grid then
		local rows = math.max(4, math.ceil(#entries / 3))
		grid.CellSize = UDim2.fromScale(0.3, 0.96 / rows - 0.03)
		grid.CellPadding = UDim2.fromScale(0.03, 0.03)
	end
	for i, entry in entries do
		local b = Instance.new("TextButton")
		b.Name = entry.id
		b.LayoutOrder = i
		b.BackgroundColor3 = Color3.fromRGB(0, 30, 34)
		b.Text = entry.name
		b.TextColor3 = Theme.text
		b.Font = FONT
		b.TextScaled = true
		b.ZIndex = 6
		b.Parent = hud.levelPanel
		local stroke = Instance.new("UIStroke")
		stroke.Color = Theme.trackHalo
		stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		stroke.Parent = b
		local pad = Instance.new("UIPadding")
		pad.PaddingLeft = UDim.new(0.06, 0)
		pad.PaddingRight = UDim.new(0.06, 0)
		pad.PaddingTop = UDim.new(0.15, 0)
		pad.PaddingBottom = UDim.new(0.15, 0)
		pad.Parent = b
		b.Activated:Connect(function()
			hud.levelPanel.Visible = false
			onPick(entry.id)
		end)
	end
	hud.levelsButton.Activated:Connect(function()
		local open = not hud.levelPanel.Visible
		Hud.closePanels(hud)
		hud.levelPanel.Visible = open
	end)
end

function Hud.levelSelectOpen(hud: Hud): boolean
	return hud.levelPanel.Visible
end

function Hud.showMessage(hud: Hud, title: string, sub: string?)
	hud.message.Text = title
	hud.subMessage.Text = sub or ""
end

function Hud.hideMessage(hud: Hud)
	hud.message.Text = ""
	hud.subMessage.Text = ""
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
	l.FontFace = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Medium)
	l.Text = text
	l.TextScaled = true
	l.TextColor3 = Theme.text
	l.Parent = hud.gui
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

local LANDING_FONT = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Medium, Enum.FontStyle.Italic)

-- Slim, tilted landing text that pops out where you landed and drifts off as it fades.
function Hud.popLanding(hud: Hud, position: Vector3, text: string)
	local camera = workspace.CurrentCamera
	local screen, onScreen = camera:WorldToViewportPoint(position)
	if not onScreen then
		return
	end
	local height = math.clamp(camera.ViewportSize.Y * 0.045, 18, 40)
	local l = Instance.new("TextLabel")
	l.Name = "LandingText"
	l.AnchorPoint = Vector2.new(0, 0.5)
	l.Size = UDim2.fromOffset(height * 10, height)
	l.Position = UDim2.fromOffset(screen.X - height * 0.5, screen.Y + height * 0.6)
	l.BackgroundTransparency = 1
	l.FontFace = LANDING_FONT
	l.Text = text
	l.TextScaled = true
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.TextColor3 = Theme.text
	l.Rotation = -28
	l.Parent = hud.gui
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
	local info = TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	TweenService:Create(popup, info, { TextTransparency = 1 }):Play()
	local stroke = popup:FindFirstChildOfClass("UIStroke") :: UIStroke?
	if stroke then
		stroke.Transparency = 0
		TweenService:Create(stroke, info, { Transparency = 1 }):Play()
	end
end

return Hud
