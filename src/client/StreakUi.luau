--!strict
-- The daily streak (shared/Streak): the DAILY STREAK panel with the seven days and what each
-- pays, the text and dots on its card on the menu, and the banner when a day is ridden.
-- The panel can also ask Roblox to ask the player for notifications (REMIND ME). Roblox
-- decides who can be asked and when, and the button is only there when it says yes. Nothing
-- in the game depends on the answer.

local ExperienceNotificationService = game:GetService("ExperienceNotificationService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AchievementsUi = require("./AchievementsUi")
local Config = require(ReplicatedStorage.Shared.Config)
local Device = require("./Device")
local Hud = require("./Hud")
local Look = require("./Look")
local Motion = require("./Motion")
local Remotes = require("./Remotes")
local Sfx = require("./Sfx")
local Skin = require("./Skin")
local Streak = require(ReplicatedStorage.Shared.Streak)
local Theme = require("./Theme")

local StreakUi = {}

local DAYS = #Streak.SHARDS
local DONE_COLOR = Color3.fromRGB(38, 31, 14)
local PIP_OFF = Color3.fromRGB(60, 70, 74)
local LEFT, WIDTH, GAP = 0.03, 0.94, 0.012 -- the row of days, in shares of the panel

type DayCard = { frame: Frame, edge: UIStroke, light: Frame, day: TextLabel, shards: TextLabel, state: TextLabel }

local streak = Streak.new()
local days: { DayCard } = {}
local headline: TextLabel? = nil
local line: TextLabel? = nil
local remind: TextButton? = nil
local canRemind = false

local function today(): Streak.Today
	return Streak.today(streak, workspace:GetServerTimeNow())
end

local function shardText(n: number): string
	return `+{n} shard{if n == 1 then "" else "s"}`
end

-- The name and the line for the card on the menu.
function StreakUi.summary(): (string, string)
	local t = today()
	local title = if t.count > 1 or t.done then `STREAK   DAY {t.count}` else "DAILY STREAK"
	if not t.done then
		return title, `Ride today for {shardText(t.shards)}`
	elseif canRemind then
		return title, `Done today! {Device.press()} for a reminder tomorrow`
	end
	return title, `Done today! Tomorrow {shardText(Streak.shardsFor(t.count + 1))}`
end

-- How many of the seven days of this round are ridden.
local function ridden(t: Streak.Today): number
	return Streak.step(t.count) - (if t.done then 0 else 1)
end

-- Seven small dots in the corner of the menu card.
function StreakUi.addPips(card: TextButton)
	local streaks = card:FindFirstChild("Streaks") :: GuiObject?
	if streaks then
		streaks.Visible = false -- the dots are there instead
	end
	for i = 1, DAYS do
		local pip = Instance.new("Frame")
		pip.Name = `Pip{i}`
		pip.AnchorPoint = Vector2.new(0.5, 0.5)
		pip.Position = UDim2.fromScale(0.73 + i * 0.03, 0.32)
		pip.Size = UDim2.fromScale(0.12, 0.12)
		pip.SizeConstraint = Enum.SizeConstraint.RelativeYY
		pip.Rotation = 45
		pip.BorderSizePixel = 0
		pip.ZIndex = 5
		pip.Parent = card
	end
end

function StreakUi.drawPips(card: TextButton)
	local n = ridden(today())
	for i = 1, DAYS do
		local pip = card:FindFirstChild(`Pip{i}`) :: Frame?
		if pip then
			pip.BackgroundColor3 = if i <= n then Theme.star else PIP_OFF
		end
	end
end

local function draw()
	local t = today()
	local step = Streak.step(t.count)
	local colors = Skin.colors()
	for i, c in days do
		local done = i < step or (i == step and t.done)
		local isToday = i == step
		local color = if done then Theme.star elseif isToday then colors.outline else Look.SUB
		c.frame.BackgroundColor3 = if done then DONE_COLOR else Look.CARD
		c.edge.Color = color
		c.edge.Transparency = if done or isToday then 0.1 else 0.7
		c.light.BackgroundColor3 = color
		c.light.BackgroundTransparency = if isToday then 0.45 elseif done then 0.7 else 1
		c.day.Text = `DAY {t.count - step + i}`
		c.shards.Text = `+{Streak.SHARDS[i]}`
		c.state.Text = if done then "DONE" elseif isToday then "TODAY" else ""
		c.state.TextColor3 = color
	end
	if headline then
		headline.Text = if t.done then `{t.count} DAY{if t.count == 1 then "" else "S"} IN A ROW` else `DAY {t.count} IS WAITING`
	end
	if line then
		line.Text = if t.done
			then `Ride again tomorrow for {shardText(Streak.shardsFor(t.count + 1))}`
			else `One ride, any mode, for {shardText(t.shards)}`
	end
	if remind then
		remind.Visible = canRemind
	end
end

function StreakUi.refresh(latest: Streak.State)
	streak = latest
	draw()
end

-- The day's first ride just paid.
function StreakUi.paid(count: number, shards: number)
	Sfx.play("chime", 1.2, 0.6)
	AchievementsUi.banner({
		kind = "DAILY STREAK",
		name = `DAY {count}`,
		desc = `Ride again tomorrow for {shardText(Streak.shardsFor(count + 1))}`,
		reward = { text = shardText(shards), color = Theme.shard },
		color = Theme.star,
		back = DONE_COLOR,
	})
end

-- See if Roblox would let us ask for notifications.
local function checkReminder()
	if Config.Reminder.messageId == "" then
		return
	end
	local ok, can = pcall(function(): boolean
		return ExperienceNotificationService:CanPromptOptInAsync()
	end)
	canRemind = ok and can == true
	draw()
end

local function buildDay(panel: Frame, i: number): DayCard
	local width = (WIDTH - GAP * (DAYS - 1)) / DAYS
	local f = Instance.new("Frame")
	f.Name = `Day{i}`
	f.Size = UDim2.fromScale(width, 0.36)
	f.Position = UDim2.fromScale(LEFT + (i - 1) * (width + GAP), 0.4)
	f.BackgroundColor3 = Look.CARD
	f.ZIndex = 6
	f.Parent = panel
	local edge, light = Look.card(f, Theme.outline, 0.16)
	local function middle(l: TextLabel): TextLabel
		l.TextXAlignment = Enum.TextXAlignment.Center
		return l
	end
	return {
		frame = f,
		edge = edge,
		light = light,
		day = middle(Look.quiet(f, "Day", "", UDim2.fromScale(0.9, 0.15), UDim2.fromScale(0.05, 0.12), Look.SUB)),
		shards = middle(Look.text(f, "Shards", "", UDim2.fromScale(0.9, 0.3), UDim2.fromScale(0.05, 0.34), Theme.shard)),
		state = middle(Look.quiet(f, "State", "", UDim2.fromScale(0.9, 0.14), UDim2.fromScale(0.05, 0.75), Look.SUB)),
	}
end

function StreakUi.build(hud: Hud.Hud)
	local panel = Hud.panel(hud, "StreakPanel")
	panel.Size = UDim2.fromScale(0.62, 0.56)
	Look.text(panel, "Title", "DAILY STREAK", UDim2.fromScale(0.5, 0.1), UDim2.fromScale(0.03, 0.04)).FontFace = Look.TITLE
	Look.header(panel, 0.48, 0.18)
	headline = Look.text(panel, "Headline", "", UDim2.fromScale(0.6, 0.075), UDim2.fromScale(LEFT, 0.215))
	line = Look.quiet(panel, "Line", "", UDim2.fromScale(0.6, 0.05), UDim2.fromScale(LEFT, 0.31), Theme.text)
	for i = 1, DAYS do
		days[i] = buildDay(panel, i)
	end
	Look.quiet(
		panel,
		"Foot",
		"The first ride of each day counts. Missing one day is fine, two in a row start it over.",
		UDim2.fromScale(WIDTH, 0.045),
		UDim2.fromScale(LEFT, 0.85),
		Look.SUB
	)
	local b, edge =
		Look.newButton(panel, "Remind", "REMIND ME", UDim2.fromScale(0.25, 0.13), UDim2.fromScale(0.72, 0.225), Skin.colors().outline, true)
	b.Visible = false
	remind = b
	b.Activated:Connect(function()
		if Hud.isPanelOpen(panel) and canRemind then
			pcall(function()
				ExperienceNotificationService:PromptOptIn()
			end)
		end
	end)
	ExperienceNotificationService.OptInPromptClosed:Connect(function()
		canRemind = false -- Roblox asks at most once a month
		draw()
		Remotes.Shop:FireServer("remind")
	end)
	Skin.bind(function(colors)
		Look.paint(b, colors.outline, true)
		edge.Color = colors.bright
		draw()
	end)
	Hud.onPanelOpen(panel, function()
		draw() -- it may have become a new day
		for i, c in days do
			Motion.slideIn(c.frame, UDim2.fromScale(0, 0.3), 0.04 * i)
		end
	end)
	task.spawn(checkReminder)
end

return StreakUi
