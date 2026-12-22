--!strict
-- The end of an end screen: the XP and shards you earned fly down to their counters bottom
-- left, which go up as each one lands. Shared by the level finish (FinishUi) and the
-- infinite end screen (InfiniteEndUi). The movement is in shared/FinishShow.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local FinishShow = require(ReplicatedStorage.Shared.FinishShow)
local Hud = require("./Hud")
local Motion = require("./Motion")
local Sfx = require("./Sfx")
local Theme = require("./Theme")

local Payout = {}

local FONT = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Heavy, Enum.FontStyle.Italic)

export type Payout = {
	hud: Hud.Hud,
	xp: TextLabel,
	shards: { Frame },
	plan: FinishShow.Payout?,
	total: number, -- shards in all
}

-- Big slanted text, centred on its position, invisible to start with.
function Payout.text(parent: Instance, name: string, width: number, height: number, z: number): TextLabel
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

function Payout.place(obj: GuiObject, pose: FinishShow.Pose)
	obj.Position = UDim2.fromScale(pose.x, pose.y)
	obj.Rotation = pose.rotation
	Motion.scaleOf(obj).Scale = pose.scale
end

function Payout.placeText(l: TextLabel, pose: FinishShow.Pose?)
	if pose then
		Payout.place(l, pose)
		l.TextTransparency = 1 - pose.alpha
	else
		l.TextTransparency = 1
	end
end

function Payout.build(hud: Hud.Hud, holder: Frame): Payout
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
		f.ZIndex = 5
		f.Parent = holder
		local edge = Instance.new("UIStroke")
		edge.Color = Theme.outline
		edge.Thickness = 1.5
		edge.Parent = f
		shards[i] = f
	end
	return { hud = hud, xp = Payout.text(holder, "Xp", 0.3, 0.065, 5), shards = shards, plan = nil, total = 0 }
end

function Payout.start(p: Payout, plan: FinishShow.Payout, shards: number)
	p.plan = plan
	p.total = shards
	p.xp.Text = `+{plan.xp} XP`
end

function Payout.hide(p: Payout)
	p.xp.TextTransparency = 1
	for _, f in p.shards do
		f.Visible = false
	end
end

-- Everything in flight, `t` seconds into the sequence.
function Payout.draw(p: Payout, t: number)
	local plan = p.plan
	if not plan then
		return
	end
	Payout.placeText(p.xp, FinishShow.xp(plan, t))
	for i, f in p.shards do
		local pose = FinishShow.shard(plan, i, t)
		f.Visible = pose ~= nil
		if pose then
			Payout.place(f, pose)
		end
	end
end

-- The XP, or shards up to number `n`, reached the counter.
function Payout.land(p: Payout, kind: "xp" | "shard", n: number)
	if kind == "xp" then
		Hud.release(p.hud, "xp")
		Hud.gain(p.hud, "xp", n)
		Sfx.note(4, 0.6)
	else
		Hud.release(p.hud, "shards")
		Hud.gain(p.hud, "shards", n)
		Sfx.note(n, 0.5)
		if n == p.total then
			Sfx.play("chime", 1, 0.6)
		end
	end
end

-- Hand it all over at once (Reduced Motion).
function Payout.now(p: Payout)
	local plan = p.plan
	Hud.release(p.hud, "xp")
	Hud.release(p.hud, "shards")
	if plan then
		Hud.gain(p.hud, "xp", plan.xp)
		Hud.gain(p.hud, "shards", p.total)
	end
end

return Payout
