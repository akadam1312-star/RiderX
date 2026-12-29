--!strict
-- Plays the level end sequence: points and time bonus slam together in the middle, stars
-- light up as the total reaches them, then XP and shards fly to their counters bottom
-- left. The timing and movement are in shared/FinishShow; this draws them.
-- It never holds anyone up: a click moves on at any moment, and FinishUi.clear puts every
-- counter on its real number. With Reduced Motion on, the end state shows straight away.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Device = require("./Device")
local FinishShow = require(ReplicatedStorage.Shared.FinishShow)
local GlassFx = require("./GlassFx")
local GoalUi = require("./GoalUi")
local Hud = require("./Hud")
local Look = require("./Look")
local Motion = require("./Motion")
local NextGoal = require(ReplicatedStorage.Shared.NextGoal)
local Payout = require("./Payout")
local RankUi = require("./RankUi")
local Sfx = require("./Sfx")
local Skin = require("./Skin")
local Types = require(ReplicatedStorage.Shared.Types)

local FinishUi = {}

type Parts = {
	hud: Hud.Hud,
	points: TextLabel,
	time: TextLabel,
	hint: TextLabel,
	next: TextButton,
	payout: Payout.Payout,
	goal: GoalUi.Plate, -- what to chase next, at the bottom
	rank: RankUi.Plate, -- daily levels: your place on the leaderboard, above the stars
}

local parts: Parts? = nil
local connection: RBXScriptConnection? = nil
local standing: Types.Standing? = nil
local chase: NextGoal.Goal? = nil
local hasNext = false -- the button to the next level belongs to this finish
local layout = FinishShow.MIDDLE

-- Returns the NEXT button, which should do what a press anywhere does.
function FinishUi.build(hud: Hud.Hud): TextButton
	local holder = Instance.new("Frame")
	holder.Name = "Finish"
	holder.Size = UDim2.fromScale(1, 1)
	holder.BackgroundTransparency = 1
	holder.ZIndex = 3 -- over the HUD, under the panels
	holder.Parent = hud.gui
	local hint = Payout.text(holder, "Hint", 0.6, 0.036, 1)
	hint.FontFace = Look.BODY
	local size = UDim2.fromScale(0.3, 0.1)
	local nextButton, nextEdge = Look.newButton(holder, "Next", "", size, UDim2.fromScale(0.35, 0.7), Skin.colors().outline, true)
	nextButton.Visible = false
	Skin.bind(function(colors)
		Look.paint(nextButton, colors.outline, true)
		nextEdge.Color = colors.bright
	end)
	parts = {
		hud = hud,
		time = Payout.text(holder, "Time", 0.3, 0.07, 1),
		points = Payout.text(holder, "Points", 0.42, 0.095, 2),
		hint = hint,
		next = nextButton,
		payout = Payout.build(hud, holder),
		goal = GoalUi.build(holder, UDim2.fromScale(0.36, 0.088), UDim2.fromScale(0.5, FinishShow.MIDDLE.goal), 4),
		rank = RankUi.build(holder, UDim2.fromScale(0.52, 0.135), UDim2.fromScale(0.5, FinishShow.MIDDLE.rank), 4),
	}
	return nextButton
end

local function pointsText(n: number): string
	return `{n} {if n == 1 then "POINT" else "POINTS"}`
end

local function stop()
	if connection then
		connection:Disconnect()
		connection = nil
	end
end

local function hideFlying(p: Parts)
	p.time.TextTransparency = 1
	Payout.hide(p.payout)
end

local function showHint(p: Parts)
	Motion.tween(p.hint, Motion.QUICK, { TextTransparency = 0 })
	Motion.slideIn(p.hint, UDim2.fromScale(0, 0.03))
	if hasNext then
		p.next.Visible = true
		Motion.pop(p.next, 0.6)
	end
	local goal = chase
	if goal then
		GoalUi.show(p.goal, goal)
	end
end

local function onBeat(p: Parts, beat: FinishShow.Beat)
	local hud = p.hud
	if beat.kind == "points" then
		GlassFx.tap(p.points)
		Sfx.play("land1", 1, 0.7)
	elseif beat.kind == "time" then
		GlassFx.celebrate(p.points)
		Motion.flashText(p.points)
		Sfx.play("land2", 1, 0.8)
	elseif beat.kind == "star" then
		Hud.lightStar(hud, beat.n)
		Sfx.note(beat.n * 2, 0.8)
		if beat.n == 3 then
			Sfx.play("perfect", 1, 0.7)
		end
	elseif beat.kind == "xp" or beat.kind == "shard" then
		Payout.land(p.payout, beat.kind, beat.n)
		if beat.kind == "xp" then
			-- A level up shows as the XP lands; keep it clear of the rest.
			hud.notice.Position = UDim2.fromScale(0.5, layout.notice)
		end
	elseif beat.kind == "hint" then
		if standing then
			RankUi.show(p.rank, standing)
		end
		showHint(p)
	end
end

-- Stop the sequence and take it off the screen. The counters go to their real numbers.
function FinishUi.clear()
	local p = parts
	if not p then
		return
	end
	stop()
	hideFlying(p)
	RankUi.hide(p.rank)
	GoalUi.hide(p.goal)
	p.next.Visible = false -- at once, or it would take presses meant for the next run
	Motion.tween(p.points, Motion.QUICK, { TextTransparency = 1 })
	Motion.tween(p.hint, Motion.QUICK, { TextTransparency = 1 })
	Hud.release(p.hud, "xp")
	Hud.release(p.hud, "shards")
end

-- The goal under the numbers. It can change while it's on screen: the server counts the run
-- towards levels and challenges just after it sends the result.
function FinishUi.setGoal(goal: NextGoal.Goal)
	local p = parts
	chase = goal
	if p and GoalUi.isShown(p.goal) then
		GoalUi.set(p.goal, goal)
	end
end

-- Play it for a finished run, under the finish time. `hint` is the line that says what to
-- do next, `place` where the run puts you on the leaderboard of a daily level, `nextName`
-- the level that the NEXT button names (no button without it).
function FinishUi.play(input: FinishShow.Input, hint: string, place: Types.Standing?, nextName: string?)
	local p = parts
	if not p then
		return
	end
	stop()
	hideFlying(p)
	RankUi.hide(p.rank)
	standing = place
	layout = FinishShow.layout(input.raised)
	Hud.placeFinish(p.hud, layout.title, layout.stars)
	Motion.setHome(p.hint, UDim2.fromScale(0.5, layout.hint))
	hasNext = nextName ~= nil
	p.next.Visible = false
	p.next.Text = Device.label(`PLAY {nextName or ""}`, Device.HOLD)
	p.next.Position = UDim2.fromScale(0.5, layout.next)
	GoalUi.hide(p.goal)
	Motion.setHome(p.goal.frame, UDim2.fromScale(0.5, if hasNext then layout.goal else layout.goalAlone))
	Motion.setHome(p.rank.frame, UDim2.fromScale(0.5, layout.rank))
	local plan = FinishShow.plan(input)
	p.hint.Text = hint
	p.hint.TextTransparency = 1
	p.time.Text = `+{plan.input.timeBonus} TIME`
	Payout.start(p.payout, plan.payout, plan.input.shards)
	Hud.dimStars(p.hud)

	if Motion.reduced() then
		p.points.Text = pointsText(plan.total)
		Payout.placeText(p.points, FinishShow.points(plan, plan.length + 10))
		for i = 1, plan.input.stars do
			Hud.lightStar(p.hud, i)
		end
		Payout.now(p.payout)
		if place then
			RankUi.set(p.rank, place)
		end
		showHint(p)
		return
	end

	local t = 0
	local nextBeat = 1
	connection = RunService.RenderStepped:Connect(function(dt: number)
		t += dt
		p.points.Text = pointsText(FinishShow.number(plan, t))
		Payout.placeText(p.points, FinishShow.points(plan, t))
		Payout.placeText(p.time, FinishShow.time(plan, t))
		Payout.draw(p.payout, t)
		while nextBeat <= #plan.beats and plan.beats[nextBeat].at <= t do
			onBeat(p, plan.beats[nextBeat])
			nextBeat += 1
		end
		if t >= plan.length then
			stop()
			hideFlying(p)
		end
	end)
end

return FinishUi
