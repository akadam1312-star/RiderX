--!strict
-- The CHALLENGES panel: today's three tasks on the left, this week's harder three on the
-- right, each with a progress bar, what it pays and the time to the next reset. Also the
-- small card that slides in from the left when you complete one mid-run.
-- The server counts and pays (server/ChallengeService); this only draws. When a day or
-- week ends while you're looking, the new tasks appear by themselves (shared/Challenges
-- works them out from the time).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Challenges = require(ReplicatedStorage.Shared.Challenges)
local Hud = require("./Hud")
local Look = require("./Look")
local Motion = require("./Motion")
local Remotes = require("./Remotes")
local Sfx = require("./Sfx")
local Theme = require("./Theme")
local TopBar = require("./TopBar")
local UiMotion = require(ReplicatedStorage.Shared.UiMotion)

type Card = {
	frame: Frame,
	edge: UIStroke,
	light: Frame,
	desc: TextLabel,
	fill: Frame,
	count: TextLabel,
	reward: TextLabel,
	gem: Frame,
	target: number, -- how full the bar should be
}

type Column = {
	cards: { Card },
	clock: TextLabel,
	color: Color3,
	period: number, -- the day or week on show
}

type Toast = { kind: Challenges.Kind, desc: string, reward: number }

local ChallengesUi = {}

local DONE_COLOR = Color3.fromRGB(38, 31, 14)
local BAR_COLOR = Color3.fromRGB(8, 11, 14)
local EDGE_IDLE = 0.3
local LIGHT = 0.6 -- how strong the light in a finished card is (transparency)

-- Weekly ones wear violet, so the two never get mixed up.
local KINDS: { [Challenges.Kind]: { title: string, color: Color3, x: number } } = {
	daily = { title = "DAILY", color = Theme.outline, x = 0.03 },
	weekly = { title = "WEEKLY", color = Theme.zone, x = 0.515 },
}
local COLUMN_WIDTH = 0.455
local CARD_TOP = 0.25
local CARD_HEIGHT = 0.19
local CARD_PITCH = 0.215

local TOAST_HOME = UDim2.fromScale(0.02, 0.29) -- under the MENU button
local TOAST_OFF = UDim2.fromScale(-0.35, 0)
local TOAST_SECONDS = 3.2

local columns: { [Challenges.Kind]: Column } = {}
local progress = Challenges.new()
local gui: ScreenGui? = nil
local queue: { Toast } = {}
local showing = false
local clockRun = 0 -- bumped every time the panel opens or closes, so an old clock stops

-- The shard mark: a small pale square standing on its corner.
local function gem(parent: Instance, x: number, y: number, height: number): Frame
	local g = Instance.new("Frame")
	g.Name = "Gem"
	g.AnchorPoint = Vector2.new(0.5, 0.5)
	g.Position = UDim2.fromScale(x, y)
	g.Size = UDim2.fromScale(height, height)
	g.SizeConstraint = Enum.SizeConstraint.RelativeYY
	g.Rotation = 45
	g.BackgroundColor3 = Theme.shard
	g.BorderSizePixel = 0
	g.ZIndex = 8
	g.Parent = parent
	return g
end

local function buildCard(panel: Frame, kind: Challenges.Kind, slot: number): Card
	local look = KINDS[kind]
	local f = Instance.new("Frame")
	f.Name = `{kind}{slot}`
	f.Size = UDim2.fromScale(COLUMN_WIDTH, CARD_HEIGHT)
	f.Position = UDim2.fromScale(look.x, CARD_TOP + (slot - 1) * CARD_PITCH)
	f.BackgroundColor3 = Look.CARD
	f.ZIndex = 6
	f.Parent = panel
	local edge, light = Look.card(f, look.color, 0.2)
	Motion.centre(f)
	f.MouseEnter:Connect(function()
		Motion.sheen(f)
		Motion.tween(Motion.scaleOf(f), Motion.QUICK, { Scale = 1.02 })
	end)
	f.MouseLeave:Connect(function()
		Motion.tween(Motion.scaleOf(f), Motion.QUICK, { Scale = 1 })
	end)

	local desc = Look.quiet(f, "Desc", "", UDim2.fromScale(0.7, 0.27), UDim2.fromScale(0.05, 0.18), Theme.text)
	local reward = Look.text(f, "Reward", "", UDim2.fromScale(0.12, 0.34), UDim2.fromScale(0.77, 0.145), Theme.shard)
	reward.TextXAlignment = Enum.TextXAlignment.Right
	local mark = gem(f, 0.93, 0.315, 0.17)

	local bar = Instance.new("Frame")
	bar.Name = "Bar"
	bar.Size = UDim2.fromScale(0.6, 0.12)
	bar.Position = UDim2.fromScale(0.05, 0.67)
	bar.BackgroundColor3 = BAR_COLOR
	bar.BorderSizePixel = 0
	bar.ZIndex = 7
	bar.Parent = f
	Look.corner(bar, 0.5)
	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(0, 1)
	fill.BackgroundColor3 = look.color
	fill.BorderSizePixel = 0
	fill.ZIndex = 8
	fill.Parent = bar
	Look.corner(fill, 0.5)
	local shine = Instance.new("UIGradient") -- brightest at the end it grows from
	shine.Color = ColorSequence.new(Color3.new(0.45, 0.45, 0.45), Color3.new(1, 1, 1))
	shine.Parent = fill
	local count = Look.text(f, "Count", "", UDim2.fromScale(0.27, 0.22), UDim2.fromScale(0.68, 0.62))
	count.TextXAlignment = Enum.TextXAlignment.Right

	return {
		frame = f,
		edge = edge,
		light = light,
		desc = desc,
		fill = fill,
		count = count,
		reward = reward,
		gem = mark,
		target = 0,
	}
end

local function now(): number
	return workspace:GetServerTimeNow()
end

local function drawCard(card: Card, color: Color3, t: Challenges.Track, c: Challenges.Challenge)
	local done = Challenges.isDone(t, c)
	local have = Challenges.have(t, c)
	card.target = have / c.goal
	card.desc.Text = c.desc
	card.reward.Text = `+{t.paid[c.id] or c.reward}`
	card.count.Text = if done then "DONE" else `{Challenges.number(have)} / {Challenges.number(c.goal)}`
	card.count.TextColor3 = if done then Theme.star else Theme.text
	card.frame.BackgroundColor3 = if done then DONE_COLOR else Look.CARD
	card.edge.Color = if done then Theme.star else color
	card.edge.Transparency = if done then 0.1 else EDGE_IDLE
	card.light.BackgroundColor3 = if done then Theme.star else color
	card.light.BackgroundTransparency = if done then LIGHT else 0.85
	card.fill.BackgroundColor3 = if done then Theme.star else color
	card.fill.Visible = have > 0 -- its round ends would leave a dot at zero
	Motion.tween(card.fill, Motion.SLIDE, { Size = UDim2.fromScale(card.target, 1) })
end

local function drawClocks(at: number)
	for kind, col in columns do
		local left = Challenges.endsAt(kind, Challenges.track(progress, kind).period) - at
		col.clock.Text = `NEW IN {Challenges.timeLeft(left)}`
	end
end

local function draw()
	local at = now()
	Challenges.rollAll(progress, at)
	for kind, col in columns do
		local t = Challenges.track(progress, kind)
		col.period = t.period
		for i, c in Challenges.current(kind, t.period) do
			drawCard(col.cards[i], col.color, t, c)
		end
	end
	drawClocks(at)
end

-- Once a second while the panel is open.
local function tick(run: number)
	if run ~= clockRun then
		return
	end
	local at = now()
	for kind, col in columns do
		if Challenges.period(kind, at) > col.period then
			draw() -- a new day or week began
		end
	end
	drawClocks(at)
	task.delay(1, tick, run)
end

local function buildColumn(panel: Frame, kind: Challenges.Kind)
	local look = KINDS[kind]
	Look.text(panel, `Title_{kind}`, look.title, UDim2.fromScale(0.25, 0.055), UDim2.fromScale(look.x, 0.155), look.color)
	local clock =
		Look.quiet(panel, `Clock_{kind}`, "", UDim2.fromScale(0.2, 0.034), UDim2.fromScale(look.x + COLUMN_WIDTH - 0.2, 0.167), Look.SUB)
	clock.TextXAlignment = Enum.TextXAlignment.Right
	local cards: { Card } = {}
	for slot in Challenges.POOLS[kind] do
		cards[slot] = buildCard(panel, kind, slot)
	end
	columns[kind] = { cards = cards, clock = clock, color = look.color, period = 0 }
end

-- The card for a completed challenge ------------------------------------------------

local function showNext()
	local parent = gui
	local toast = table.remove(queue, 1)
	if not parent or not toast then
		showing = false
		return
	end
	showing = true
	local color = KINDS[toast.kind].color
	local f = Instance.new("Frame")
	f.Name = "ChallengeDone"
	f.Size = UDim2.fromScale(0.27, 0.1)
	-- On a small phone the MENU button reaches further down: it hangs from Roblox's bar.
	local bar, screen = TopBar.get()
	f.Position = if bar + 0.06 * screen + 32 > TOAST_HOME.Y.Scale * screen
		then UDim2.new(TOAST_HOME.X.Scale, 0, 0.06, bar + 32)
		else TOAST_HOME
	f.BackgroundColor3 = Look.CARD
	f.ZIndex = 20
	Look.card(f, color, 0.25)
	Look.drop(f, 24, 6)
	Look.halo(f, color, 22).Transparency = 0.6
	local function line(name: string, value: string, size: UDim2, pos: UDim2, textColor: Color3): TextLabel
		local l = Look.quiet(f, name, value, size, pos, textColor)
		l.ZIndex = 21
		return l
	end
	local what = if toast.kind == "daily" then "DAILY CHALLENGE DONE" else "WEEKLY CHALLENGE DONE"
	line("Kind", what, UDim2.fromScale(0.66, 0.24), UDim2.fromScale(0.05, 0.17), color)
	line("Desc", toast.desc, UDim2.fromScale(0.68, 0.32), UDim2.fromScale(0.05, 0.5), Theme.text)
	local reward = line("Reward", `+{toast.reward}`, UDim2.fromScale(0.14, 0.44), UDim2.fromScale(0.74, 0.28), Theme.shard)
	reward.TextXAlignment = Enum.TextXAlignment.Right
	gem(f, 0.935, 0.5, 0.22).ZIndex = 21
	f.Parent = parent
	Motion.slideIn(f, TOAST_OFF)
	Sfx.play("chime", 1.2, 0.6)
	task.delay(0.35, function()
		Motion.sheen(f)
	end)
	task.delay(TOAST_SECONDS, function()
		Motion.slideOut(f, TOAST_OFF)
		task.delay(0.25, function()
			f:Destroy()
			showNext()
		end)
	end)
end

function ChallengesUi.completed(kind: unknown, desc: unknown, reward: unknown)
	if (kind ~= "daily" and kind ~= "weekly") or typeof(desc) ~= "string" or typeof(reward) ~= "number" then
		return
	end
	table.insert(queue, { kind = kind :: Challenges.Kind, desc = desc, reward = reward })
	if not showing then
		showNext()
	end
end

function ChallengesUi.build(hud: Hud.Hud)
	gui = hud.gui
	local panel = Hud.panel(hud, "ChallengesPanel")
	panel.Size = UDim2.fromScale(0.68, 0.74)
	local title = Look.text(panel, "Title", "CHALLENGES", UDim2.fromScale(0.4, 0.075), UDim2.fromScale(0.03, 0.03))
	title.FontFace = Look.TITLE
	Look.header(panel, 0.42, 0.14)
	Hud.panelLink(hud, panel, "ACHIEVEMENTS", "AchievementsPanel", UDim2.fromScale(0.23, 0.09), UDim2.fromScale(0.74, 0.022))
	for _, kind in Challenges.KINDS do
		buildColumn(panel, kind)
	end
	local foot = Look.quiet(
		panel,
		"Foot",
		"Every run counts. Shards are yours the moment you finish one.",
		UDim2.fromScale(0.94, 0.034),
		UDim2.fromScale(0.03, 0.915),
		Look.SUB
	)
	foot.TextXAlignment = Enum.TextXAlignment.Center
	draw()

	panel:GetAttributeChangedSignal("Open"):Connect(function()
		clockRun += 1
		if not Hud.isPanelOpen(panel) then
			return
		end
		draw()
		task.delay(1, tick, clockRun)
		-- Cards rise in one after another and every bar fills up from empty.
		for i, kind in Challenges.KINDS do
			for slot, card in columns[kind].cards do
				local delay = UiMotion.stagger((slot - 1) * 2 + i, 0.04, 0.4)
				Motion.slideIn(card.frame, UDim2.fromScale(0, 0.3), delay)
				if not Motion.reduced() then
					card.fill.Size = UDim2.fromScale(0, 1)
					local info = TweenInfo.new(0.7, Enum.EasingStyle.Quint, Enum.EasingDirection.Out, 0, false, delay + 0.15)
					Motion.tween(card.fill, info, { Size = UDim2.fromScale(card.target, 1) })
				end
			end
		end
	end)
	Remotes.Challenge.OnClientEvent:Connect(ChallengesUi.completed)
end

function ChallengesUi.refresh(latest: Challenges.Progress)
	progress = Challenges.copy(latest)
	draw()
end

return ChallengesUi
