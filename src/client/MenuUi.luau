--!strict
-- Main menu: the glowing title and a stack of neon cards down the left, over the start of a level with the
-- bike parked. While it is open the in-game HUD is hidden and no run is going; the MENU
-- button (top left, during play) brings it back.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage.Shared.Config)
local DebugUi = require("./DebugUi")
local Hud = require("./Hud")
local Theme = require("./Theme")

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
	"MenuButton",
}
local ABOVE_SHADE = { "Shards", "PlayerLevel", "XpBar" }
-- Menu entries that just open an existing panel, by the panel's name.
local PANEL_BUTTONS = {
	{ text = "LEVELS", sub = "Pick any level you've reached", panel = "LevelPanel" },
	{ text = "RACE", sub = "Duel other riders on this server", panel = "RacePanel" },
	{ text = "SHOP", sub = "Rides and win animations", panel = "ShopPanel" },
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
local SLIDE = TweenInfo.new(0.38, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)

type Card = {
	button: TextButton,
	home: UDim2, -- resting position, cards slide in to it when the menu opens
}

local hudRef: Hud.Hud
local root: Frame? = nil -- shade and buttons
local column: CanvasGroup? = nil -- title and buttons, hidden while a panel is open
local back: TextButton? = nil
local playSub: TextLabel? = nil
local cards: { Card } = {}
local loops: { Tween } = {} -- shimmer and pulse, only run while the menu is up
local opened = false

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

	table.insert(cards, { button = b, home = pos })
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

local function panels(): { Frame }
	local list: { Frame } = { hudRef.levelPanel }
	for _, child in hudRef.gui:GetChildren() do
		if child:IsA("Frame") and child:GetAttribute("Panel") then
			table.insert(list, child :: Frame)
		end
	end
	return list
end

-- While a panel is open it takes the screen, with a BACK button under it.
local function refreshPanels()
	local anyOpen = false
	for _, p in panels() do
		anyOpen = anyOpen or p.Visible
	end
	if column then
		column.Visible = not anyOpen
	end
	if back then
		back.Visible = anyOpen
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

	local col = Instance.new("CanvasGroup")
	col.Name = "Column"
	col.Size = UDim2.fromScale(1, 1)
	col.BackgroundTransparency = 1
	col.ZIndex = 2
	col.Parent = frame
	column = col

	buildTitle(col)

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
	play.Activated:Connect(function()
		cb.play()
	end)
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
			cb.infinite()
		end
	)
	for i, entry in PANEL_BUTTONS do
		card(col, entry.panel, entry.text, entry.sub, string.format("%02d", i + 1), size, row(i + 1), false).Activated:Connect(
			function()
				local panel = hud.gui:FindFirstChild(entry.panel)
				if panel then
					local f = panel :: Frame
					Hud.closePanels(hud, f)
					f.Visible = true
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

	for _, p in panels() do
		p:GetPropertyChangedSignal("Visible"):Connect(refreshPanels)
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
	menuButton.Parent = hud.gui
	menuButton.Activated:Connect(function()
		cb.menu()
	end)
end

-- `levelName` is what PLAY will ride.
function MenuUi.open(levelName: string)
	opened = true
	Hud.closePanels(hudRef)
	setRideHud(false)
	if playSub then
		playSub.Text = string.upper(levelName)
	end
	refreshPanels()
	if root then
		root.Visible = true
	end
	-- Fade the column in and slide the cards to their places one after another.
	local col = column
	if col then
		col.GroupTransparency = 1
		TweenService:Create(col, SLIDE, { GroupTransparency = 0 }):Play()
	end
	for i, c in cards do
		if c.button.Name ~= "Back" then
			c.button.Position = c.home - UDim2.fromScale(0.04, 0)
			local slide = TweenInfo.new(0.38, Enum.EasingStyle.Quint, Enum.EasingDirection.Out, 0, false, 0.04 * i)
			TweenService:Create(c.button, slide, { Position = c.home }):Play()
		end
	end
	for _, t in loops do
		t:Play()
	end
end

function MenuUi.close()
	if not opened then
		return
	end
	opened = false
	Hud.closePanels(hudRef)
	if root then
		root.Visible = false
	end
	for _, t in loops do
		t:Cancel()
	end
	setRideHud(true)
end

function MenuUi.isOpen(): boolean
	return opened
end

return MenuUi
