--!strict
-- The end screen of an infinite run: a big rev counter with your points in the middle.
-- The timing and movement are in shared/InfiniteShow; this draws them.
-- A click while it is still counting jumps to the full score (InfiniteEndUi.skip), the next
-- one rides again. InfiniteEndUi.clear takes it off the screen and puts the riding HUD and
-- the corner counters back. With Reduced Motion on, the end state shows straight away.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local GlassFx = require("./GlassFx")
local Hud = require("./Hud")
local InfiniteShow = require(ReplicatedStorage.Shared.InfiniteShow)
local Look = require("./Look")
local Motion = require("./Motion")
local Payout = require("./Payout")
local RankUi = require("./RankUi")
local Sfx = require("./Sfx")
local Skin = require("./Skin")
local Theme = require("./Theme")
local Types = require(ReplicatedStorage.Shared.Types)
local World = require("./World")

local InfiniteEndUi = {}

local GOLD = Theme.star
local UNLIT = Color3.fromRGB(22, 48, 54)
local UNLIT_GOLD = Color3.fromRGB(72, 58, 26) -- past the old high score
local REV_NOTES = 8 -- plucks up the scale as the dial climbs
local NOTICE_AT = UDim2.fromScale(0.5, 0.11) -- a level up shows above the dial
local NOTICE_UNDER = UDim2.fromScale(0.5, 0.725) -- or under it, when your rank is up there
local REASON_Y = 0.055 -- how the run ended
local REASON_UNDER = 0.948
local WAVE = 0.5 -- times a second the light runs round a gold dial

type Card = { frame: Frame, value: TextLabel, caption: TextLabel, lift: TextLabel }
type Parts = {
	hud: Hud.Hud,
	scrim: Frame,
	flash: Frame,
	dial: Frame,
	ticks: { Frame },
	mark: Frame,
	number: TextLabel,
	numberStroke: UIStroke,
	numberFace: UIGradient,
	echo: TextLabel, -- a copy of the number that bursts outwards on a hit
	unit: TextLabel,
	reason: TextLabel,
	status: TextLabel,
	hint: TextLabel,
	cards: { Card },
	payout: Payout.Payout,
	rank: RankUi.Plate, -- your place on the leaderboard, across the top
	shake: (number) -> (),
}

local parts: Parts? = nil
local connection: RBXScriptConnection? = nil
local plan: InfiniteShow.Plan? = nil
local standing: Types.Standing? = nil
local clock = 0
local nextBeat = 1
local notesPlayed = 0
local gold = false
local against: string? = nil -- the rider whose shared run this was

local function frame(parent: Instance, name: string, color: Color3, z: number): Frame
	local f = Instance.new("Frame")
	f.Name = name
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	f.BackgroundColor3 = color
	f.BorderSizePixel = 0
	f.ZIndex = z
	f.Parent = parent
	return f
end

-- Place something at `p` (0..1) along the dial, turned to point outwards.
local function putOnDial(f: Frame, p: number, radius: number, turn: number)
	local a = InfiniteShow.angle(p)
	f.Position = UDim2.fromScale(0.5 + radius * math.sin(a), 0.5 - radius * math.cos(a))
	f.Rotation = math.deg(a) + turn
end

-- Small or coloured text reads better without the bright outline. TextOutline leaves a
-- label alone when it already has a stroke.
local function noOutline(l: TextLabel)
	local stroke = Instance.new("UIStroke")
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	stroke.Transparency = 1
	stroke.Parent = l
end

local function buildCard(holder: Frame, i: number): Card
	local f = frame(holder, "Card", Look.CARD, 2)
	f.Size = UDim2.fromScale(0.175, 0.115)
	f.Visible = false
	local edge = Look.card(f, Theme.text, 0.2)
	local light = f:FindFirstChild("Light") :: Frame
	local value = Payout.text(f, "Value", 0.9, 0.56, 2)
	value.Position = UDim2.fromScale(0.5, 0.36)
	value.TextTransparency = 0
	local caption = Payout.text(f, "Caption", 0.9, 0.27, 2)
	caption.Position = UDim2.fromScale(0.5, 0.77)
	caption.TextTransparency = 0
	noOutline(caption)
	local lift = Payout.text(holder, "Lift", 0.16, 0.065, 4)
	Skin.bind(function()
		local c = World.colors
		local accent = if i == 1 then c.outline elseif i == 2 then c.giver else c.shard
		edge.Color = accent
		light.BackgroundColor3 = accent
		lift.TextColor3 = accent
	end)
	return { frame = f, value = value, caption = caption, lift = lift }
end

-- `shake` jolts the camera.
function InfiniteEndUi.build(hud: Hud.Hud, shake: (number) -> ())
	-- Behind the corner counters and the buttons, so those stay bright.
	local scrim = frame(hud.gui, "InfiniteScrim", Theme.background, 0)
	scrim.Size = UDim2.fromScale(1, 1)
	scrim.Position = UDim2.fromScale(0.5, 0.5)
	scrim.BackgroundTransparency = 1

	local holder = frame(hud.gui, "InfiniteEnd", Theme.background, 3)
	holder.Size = UDim2.fromScale(1, 1)
	holder.Position = UDim2.fromScale(0.5, 0.5)
	holder.BackgroundTransparency = 1

	local flash = frame(holder, "Flash", GOLD, 6)
	flash.Size = UDim2.fromScale(1, 1)
	flash.Position = UDim2.fromScale(0.5, 0.5)
	flash.BackgroundTransparency = 1

	local dial = frame(holder, "Dial", Theme.background, 1)
	dial.Size = UDim2.fromScale(0.56, 0.56)
	dial.SizeConstraint = Enum.SizeConstraint.RelativeYY
	dial.BackgroundTransparency = 1
	dial.Visible = false
	local ticks: { Frame } = {}
	for i = 1, InfiniteShow.TICKS do
		local f = frame(dial, "Tick", UNLIT, 1)
		local major = (i - 1) % 6 == 0 or i == InfiniteShow.TICKS
		f.Size = UDim2.fromScale(0.016, if major then 0.075 else 0.05)
		putOnDial(f, (i - 1) / (InfiniteShow.TICKS - 1), 0.46, 0)
		ticks[i] = f
	end
	local mark = frame(dial, "Mark", GOLD, 2)
	mark.Size = UDim2.fromScale(0.035, 0.035)
	mark.Visible = false

	local number = Payout.text(holder, "Number", 0.42, 0.3, 3)
	number.SizeConstraint = Enum.SizeConstraint.RelativeYY
	number.FontFace = Look.TITLE
	local numberStroke = Instance.new("UIStroke")
	numberStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	numberStroke.Color = World.colors.outline
	numberStroke.Transparency = 1
	numberStroke.Thickness = 1
	numberStroke.Parent = number
	local numberFace = Instance.new("UIGradient") -- chrome
	numberFace.Rotation = 90
	numberFace.Parent = number
	local echo = Payout.text(holder, "Echo", 0.42, 0.3, 2)
	echo.SizeConstraint = Enum.SizeConstraint.RelativeYY
	echo.FontFace = Look.TITLE
	echo.Position = UDim2.fromScale(InfiniteShow.CENTER.x, InfiniteShow.CENTER.y)

	local unit = Payout.text(holder, "Unit", 0.2, 0.034, 3)
	unit.Position = UDim2.fromScale(0.5, 0.575)
	unit.Text = "POINTS"
	local status = Payout.text(holder, "Status", 0.5, 0.058, 3)
	status.Position = UDim2.fromScale(0.5, 0.665)
	local reason = Payout.text(holder, "Reason", 0.6, 0.034, 3)
	reason.Position = UDim2.fromScale(0.5, REASON_Y)
	local hint = Payout.text(holder, "Hint", 0.6, 0.036, 3)
	hint.Position = UDim2.fromScale(0.5, 0.905)

	for _, l in { unit, status, reason, hint } do
		noOutline(l)
	end

	local cards: { Card } = {}
	for i = 1, #InfiniteShow.CARDS do
		cards[i] = buildCard(holder, i)
	end
	parts = {
		hud = hud,
		scrim = scrim,
		flash = flash,
		dial = dial,
		ticks = ticks,
		mark = mark,
		number = number,
		numberStroke = numberStroke,
		numberFace = numberFace,
		echo = echo,
		unit = unit,
		reason = reason,
		status = status,
		hint = hint,
		cards = cards,
		payout = Payout.build(hud, holder),
		rank = RankUi.build(holder, UDim2.fromScale(0.52, 0.135), UDim2.fromScale(0.5, 0.08), 4),
		shake = shake,
	}
end

local function plural(n: number, word: string): string
	return if n == 1 then `{n} {word}` else `{n} {word}S`
end

local function drawDial(p: Parts, show: InfiniteShow.Plan, t: number)
	local revs = InfiniteShow.revs(show, t)
	local lit = revs * InfiniteShow.TICKS
	local mark = InfiniteShow.mark(show)
	for i, f in p.ticks do
		local at = (i - 1) / (InfiniteShow.TICKS - 1)
		local past = mark ~= nil and at >= mark
		local on = math.clamp(lit - (i - 1), 0, 1)
		local bright: Color3
		if gold then
			-- Light keeps running round a record.
			local wave = 0.5 + 0.5 * math.cos((at - t * WAVE) * 2 * math.pi)
			bright = GOLD:Lerp(Theme.text, 0.6 * wave ^ 6)
		else
			bright = if past then GOLD else World.colors.track:Lerp(World.colors.outline, at)
			if on > 0 and lit - (i - 1) < 2 then
				bright = Theme.text -- the tip of the needle
			end
		end
		f.BackgroundColor3 = (if past then UNLIT_GOLD else UNLIT):Lerp(bright, on)
	end
	-- A pluck up the scale each time it climbs another step.
	if t > show.sources[1].inAt then
		local step = math.floor(revs * REV_NOTES)
		if step > notesPlayed then
			notesPlayed = step
			Sfx.note(step, 0.45)
		end
	end
end

local function draw(p: Parts, show: InfiniteShow.Plan, t: number)
	local dial = InfiniteShow.dial(show, t)
	p.dial.Visible = dial ~= nil
	if dial then
		Payout.place(p.dial, dial)
		drawDial(p, show, t)
	end
	local text = tostring(InfiniteShow.number(show, t))
	p.number.Text = text
	p.echo.Text = text
	Payout.placeText(p.number, InfiniteShow.points(show, t))
	p.numberStroke.Transparency = p.number.TextTransparency
	for i, card in p.cards do
		local pose = InfiniteShow.card(show, i, t)
		card.frame.Visible = pose ~= nil
		if pose then
			Payout.place(card.frame, pose)
		end
		Payout.placeText(card.lift, InfiniteShow.lift(show, i, t))
	end
	Payout.draw(p.payout, t)
end

-- The number bursts outwards.
local function burst(p: Parts, size: number)
	if Motion.reduced() then
		return
	end
	local scale = Motion.scaleOf(p.echo)
	scale.Scale = Motion.scaleOf(p.number).Scale
	p.echo.TextTransparency = 0.45
	local info = TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	Motion.tween(scale, info, { Scale = size })
	Motion.tween(p.echo, info, { TextTransparency = 1 })
end

local function fadeIn(l: TextLabel)
	Motion.tween(l, Motion.QUICK, { TextTransparency = 0 })
end

-- Everything about the look that a new high score changes.
local function turnGold(p: Parts)
	gold = true
	p.numberStroke.Color = GOLD
	p.numberFace.Color = Look.face(GOLD, true)
	p.echo.TextColor3 = GOLD
	p.status.TextColor3 = GOLD
	p.status.Text = if against then `YOU BEAT {string.upper(against)}` else "NEW HIGH SCORE"
	p.status.TextTransparency = 0
end

local function placeNotice(p: Parts)
	p.hud.notice.Position = if standing then NOTICE_UNDER else NOTICE_AT
end

local function onBeat(p: Parts, show: InfiniteShow.Plan, beat: InfiniteShow.Beat)
	if beat.kind == "open" then
		Hud.hideMessage(p.hud)
		Hud.setRunHud(p.hud, false)
		Motion.tween(p.scrim, Motion.SLIDE, { BackgroundTransparency = 0.3 })
		fadeIn(p.unit)
		fadeIn(p.reason)
	elseif beat.kind == "card" then
		GlassFx.tap(p.cards[beat.n].frame)
		Sfx.play("land1", 1, 0.45)
	elseif beat.kind == "hit" then
		burst(p, 1.5)
		GlassFx.tap(p.number)
		Motion.flashText(p.number)
		Sfx.play(`land{beat.n}`, 1, 0.8)
		p.shake(0.1 + 0.04 * beat.n)
	elseif beat.kind == "best" then
		turnGold(p)
		burst(p, 2.4)
		Motion.pop(p.status, 2.2)
		GlassFx.celebrate(p.number)
		p.flash.BackgroundTransparency = 0.65
		Motion.tween(p.flash, TweenInfo.new(0.5), { BackgroundTransparency = 1 })
		Sfx.play("perfect", 1, 0.9)
		p.shake(0.4)
	elseif beat.kind == "final" then
		burst(p, 1.9)
		if show.isBest then
			GlassFx.celebrate(p.number)
			Motion.flashText(p.number)
			Sfx.play("land4", 1, 0.9)
			p.shake(0.35)
		else
			GlassFx.tap(p.number)
			Sfx.play("land3", 1, 0.8)
			p.shake(0.2)
			fadeIn(p.status)
			Motion.pop(p.status, 1.5)
		end
	elseif beat.kind == "hint" then
		if standing then
			RankUi.show(p.rank, standing)
		end
		fadeIn(p.hint)
		Motion.slideIn(p.hint, UDim2.fromScale(0, 0.03))
	elseif beat.kind == "xp" or beat.kind == "shard" then
		Payout.land(p.payout, beat.kind, beat.n)
		if beat.kind == "xp" then
			placeNotice(p)
		end
	end
end

local function stop()
	if connection then
		connection:Disconnect()
		connection = nil
	end
end

-- Take it off the screen, and give the riding HUD and the counters back.
function InfiniteEndUi.clear()
	local p = parts
	if not p then
		return
	end
	stop()
	Payout.hide(p.payout)
	RankUi.hide(p.rank)
	Hud.release(p.hud, "xp")
	Hud.release(p.hud, "shards")
	if not plan then
		return
	end
	plan = nil
	p.dial.Visible = false
	for _, card in p.cards do
		card.frame.Visible = false
		card.lift.TextTransparency = 1
	end
	p.number.TextTransparency = 1
	p.numberStroke.Transparency = 1
	for _, l in { p.echo, p.unit, p.reason, p.status, p.hint } do
		Motion.tween(l, Motion.QUICK, { TextTransparency = 1 })
	end
	Motion.tween(p.scrim, Motion.QUICK, { BackgroundTransparency = 1 })
	Hud.setRunHud(p.hud, true)
end

-- Show the end of an infinite run. `reason` is how it ended, `hint` what a click does,
-- `place` where it puts you on the leaderboard (nil if that isn't known). `rival`: whose score
-- it was up against, if not your own best.
function InfiniteEndUi.play(input: InfiniteShow.Input, reason: string, hint: string, place: Types.Standing?, rival: string?)
	local p = parts
	if not p then
		return
	end
	stop()
	Payout.hide(p.payout)
	RankUi.hide(p.rank)
	local show = InfiniteShow.plan(input)
	plan = show
	standing = place
	against = rival
	p.reason.Position = UDim2.fromScale(0.5, if place then REASON_UNDER else REASON_Y)
	clock = 0
	nextBeat = 1
	notesPlayed = 0
	gold = false

	local b = input.breakdown
	local captions = { plural(b.flips, "FLIP"), plural(b.sections, "SECTION"), `{b.meters} METERS` }
	for i, card in p.cards do
		card.value.Text = `+{show.sources[i].points}`
		card.lift.Text = card.value.Text
		card.caption.Text = captions[i]
	end
	p.number.TextColor3 = Theme.text
	p.numberStroke.Color = World.colors.outline
	p.numberFace.Color = Look.face(World.colors.outline, true)
	p.echo.TextColor3 = World.colors.outline
	p.status.TextColor3 = Theme.text
	p.status.TextTransparency = 1
	p.status.Text = if show.previousBest > 0 then `{show.previousBest + 1 - show.total} MORE TO BEAT {if rival then string.upper(rival) else show.previousBest}` else ""
	p.reason.Text = string.upper(reason)
	p.hint.Text = hint
	p.hint.TextTransparency = 1
	local mark = InfiniteShow.mark(show)
	p.mark.Visible = mark ~= nil
	if mark then
		putOnDial(p.mark, mark, 0.53, 45)
	end
	Payout.start(p.payout, show.payout, input.shards)

	if Motion.reduced() then
		clock = show.length + 10
		notesPlayed = REV_NOTES
		Hud.hideMessage(p.hud)
		Hud.setRunHud(p.hud, false)
		p.scrim.BackgroundTransparency = 0.3
		if show.isBest then
			turnGold(p)
		end
		for _, l in { p.unit, p.reason, p.status, p.hint } do
			l.TextTransparency = 0
		end
		draw(p, show, clock)
		Payout.now(p.payout)
		placeNotice(p)
		if standing then
			RankUi.set(p.rank, standing)
		end
		return
	end

	connection = RunService.RenderStepped:Connect(function(dt: number)
		clock += dt
		draw(p, show, clock)
		while nextBeat <= #show.beats and show.beats[nextBeat].at <= clock do
			local beat = show.beats[nextBeat]
			nextBeat += 1
			onBeat(p, show, beat)
		end
		if clock >= show.length and not gold then
			stop() -- a gold dial keeps shining
		end
	end)
end

-- Jump to the finished score. Returns false if it was already there (or nothing is showing).
function InfiniteEndUi.skip(): boolean
	local p, show = parts, plan
	if not p or not show or clock >= show.finalAt then
		return false
	end
	clock = show.finalAt
	notesPlayed = REV_NOTES
	-- What still has to happen happens now, without the noise of every hit in between.
	while nextBeat <= #show.beats and show.beats[nextBeat].at < clock do
		local beat = show.beats[nextBeat]
		nextBeat += 1
		if beat.kind == "open" or beat.kind == "best" then
			onBeat(p, show, beat)
		end
	end
	return true
end

return InfiniteEndUi
