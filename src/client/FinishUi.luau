--!strict
-- Plays the level end sequence: points and time bonus slam together in the middle, stars
-- light up as the total reaches them, then XP and shards fly to their counters bottom
-- left. The timing and movement are in shared/FinishShow; this draws them.
-- It never holds anyone up: a click moves on at any moment, and FinishUi.clear puts every
-- counter on its real number. With Reduced Motion on, the end state shows straight away.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local FinishShow = require(ReplicatedStorage.Shared.FinishShow)
local GlassFx = require("./GlassFx")
local Hud = require("./Hud")
local Motion = require("./Motion")
local Sfx = require("./Sfx")
local Theme = require("./Theme")

local FinishUi = {}

local FONT = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Heavy, Enum.FontStyle.Italic)

type Parts = {
	hud: Hud.Hud,
	points: TextLabel,
	time: TextLabel,
	xp: TextLabel,
	hint: TextLabel,
	shards: { Frame },
}

local parts: Parts? = nil
local connection: RBXScriptConnection? = nil

local function text(parent: Instance, name: string, width: number, height: number, z: number): TextLabel
	local l = Instance.new("TextLabel")
	l.Name = name
	l.AnchorPoint = Vector2.new(0.5, 0.5)
	l.Size = UDim2.fromScale(width, height)
	l.BackgroundTransparency = 1
	l.FontFace = FONT
	l.TextScaled = true
	l.TextColor3 = Theme.text
	l.TextTransparency = 1
	l.Text = ""
	l.ZIndex = z
	l.Parent = parent
	return l
end

function FinishUi.build(hud: Hud.Hud)
	local holder = Instance.new("Frame")
	holder.Name = "Finish"
	holder.Size = UDim2.fromScale(1, 1)
	holder.BackgroundTransparency = 1
	holder.ZIndex = 3 -- over the HUD, under the panels
	holder.Parent = hud.gui
	local shards: { Frame } = {}
	for i = 1, FinishShow.MAX_FLYING do
		local f = Instance.new("Frame")
		f.Name = "Shard"
		f.AnchorPoint = Vector2.new(0.5, 0.5)
		f.Size = UDim2.fromScale(0.022, 0.022)
		f.SizeConstraint = Enum.SizeConstraint.RelativeYY
		f.BackgroundColor3 = Theme.shard
		f.BorderSizePixel = 0
		f.Visible = false
		f.Parent = holder
		local edge = Instance.new("UIStroke")
		edge.Color = Theme.outline
		edge.Thickness = 1.5
		edge.Parent = f
		shards[i] = f
	end
	local hint = text(holder, "Hint", 0.6, 0.036, 1)
	hint.FontFace = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Heavy)
	hint.Position = UDim2.fromScale(0.5, 0.635)
	parts = {
		hud = hud,
		time = text(holder, "Time", 0.3, 0.07, 1),
		points = text(holder, "Points", 0.42, 0.095, 2),
		xp = text(holder, "Xp", 0.3, 0.065, 2),
		hint = hint,
		shards = shards,
	}
end

local function place(obj: GuiObject, pose: FinishShow.Pose)
	obj.Position = UDim2.fromScale(pose.x, pose.y)
	obj.Rotation = pose.rotation
	Motion.scaleOf(obj).Scale = pose.scale
end

local function placeText(l: TextLabel, pose: FinishShow.Pose?)
	if pose then
		place(l, pose)
		l.TextTransparency = 1 - pose.alpha
	else
		l.TextTransparency = 1
	end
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
	p.xp.TextTransparency = 1
	for _, f in p.shards do
		f.Visible = false
	end
end

local function showHint(p: Parts)
	Motion.tween(p.hint, Motion.QUICK, { TextTransparency = 0 })
	Motion.slideIn(p.hint, UDim2.fromScale(0, 0.03))
end

local function onBeat(p: Parts, plan: FinishShow.Plan, beat: FinishShow.Beat)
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
	elseif beat.kind == "xp" then
		Hud.release(hud, "xp")
		Hud.gain(hud, "xp", beat.n)
		Sfx.note(4, 0.6)
	elseif beat.kind == "shard" then
		Hud.release(hud, "shards")
		Hud.gain(hud, "shards", beat.n)
		Sfx.note(beat.n, 0.5)
		if beat.n == plan.input.shards then
			Sfx.play("chime", 1, 0.6)
		end
	elseif beat.kind == "hint" then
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
	Motion.tween(p.points, Motion.QUICK, { TextTransparency = 1 })
	Motion.tween(p.hint, Motion.QUICK, { TextTransparency = 1 })
	Hud.release(p.hud, "xp")
	Hud.release(p.hud, "shards")
end

-- Play it for a finished run, under the finish time. `hint` is the line that says what to
-- do next.
function FinishUi.play(input: FinishShow.Input, hint: string)
	local p = parts
	if not p then
		return
	end
	stop()
	hideFlying(p)
	local plan = FinishShow.plan(input)
	p.hint.Text = hint
	p.hint.TextTransparency = 1
	p.time.Text = `+{plan.input.timeBonus} TIME`
	p.xp.Text = `+{plan.input.xp} XP`
	Hud.dimStars(p.hud)

	if Motion.reduced() then
		p.points.Text = pointsText(plan.total)
		placeText(p.points, FinishShow.points(plan, plan.length + 10))
		for i = 1, plan.input.stars do
			Hud.lightStar(p.hud, i)
		end
		Hud.release(p.hud, "xp")
		Hud.release(p.hud, "shards")
		Hud.gain(p.hud, "xp", plan.input.xp)
		Hud.gain(p.hud, "shards", plan.input.shards)
		showHint(p)
		return
	end

	local t = 0
	local nextBeat = 1
	connection = RunService.RenderStepped:Connect(function(dt: number)
		t += dt
		p.points.Text = pointsText(FinishShow.number(plan, t))
		placeText(p.points, FinishShow.points(plan, t))
		placeText(p.time, FinishShow.time(plan, t))
		placeText(p.xp, FinishShow.xp(plan, t))
		for i, f in p.shards do
			local pose = FinishShow.shard(plan, i, t)
			f.Visible = pose ~= nil
			if pose then
				place(f, pose)
			end
		end
		while nextBeat <= #plan.beats and plan.beats[nextBeat].at <= t do
			onBeat(p, plan, plan.beats[nextBeat])
			nextBeat += 1
		end
		if t >= plan.length then
			stop()
			hideFlying(p)
		end
	end)
end

return FinishUi
