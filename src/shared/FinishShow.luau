--!strict
-- The level end sequence, as pure timing and movement: the points fly in on a diagonal
-- and slam down, the time bonus comes from the other side and crashes into them, the
-- total counts up lighting a star each time it reaches one, then the XP and the shards
-- fly down to their counters in the corner. client/FinishUi draws it.
-- Positions are shares of the screen (0..1). The numbers all come from the server's
-- result; nothing here decides anything.

local UiMotion = require("./UiMotion")

export type Input = {
	score: number,
	timeBonus: number,
	stars: number, -- the server's rating, 1..3
	two: number, -- points needed for 2 and 3 stars
	three: number,
	xp: number,
	shards: number, -- new shards, picked up and from stars
	raised: boolean?, -- up at the top, with a win animation playing below
}

-- A moment something happens (a sound, sparks, a counter going up). `n` is which star,
-- or how many shards have landed so far.
export type BeatKind = "points" | "time" | "star" | "xp" | "shard" | "hint"
export type Beat = { at: number, kind: BeatKind, n: number }

-- XP and shards flying to their counters. Any end screen can have one (InfiniteShow does).
export type Payout = {
	xp: number,
	xpFrom: number, -- when the XP lifts off
	shardFrom: number, -- when the first shard lifts off
	flying: number, -- shards drawn; a big gain shares them out
	fromX: number, -- where they come out of
	fromY: number,
}

export type Plan = {
	input: Input,
	total: number,
	mergeAt: number?, -- when the time bonus hits the points; nil with no bonus
	countSeconds: number,
	payout: Payout,
	beats: { Beat }, -- in order
	length: number, -- when everything has settled
}

export type Pose = { x: number, y: number, rotation: number, scale: number, alpha: number }

local FinishShow = {}

FinishShow.MAX_FLYING = 10

-- Heights on screen of everything on a level finish.
export type Layout = {
	stars: number,
	title: number, -- the finish time
	points: number,
	hint: number,
	rank: number, -- daily levels: your place on the leaderboard
	notice: number, -- a level up
	next: number, -- the button to the next level
	goal: number, -- what to chase next, with that button above it
	goalAlone: number, -- the same without the button
}
FinishShow.MIDDLE = { stars = 0.3, title = 0.4, points = 0.54, hint = 0.635, rank = 0.165, notice = 0.215, next = 0.745, goal = 0.85, goalAlone = 0.77 } :: Layout
-- Closer together under the score, so a win animation gets the rest of the screen.
FinishShow.RAISED = { stars = 0.125, title = 0.215, points = 0.325, hint = 0.405, rank = 0.905, notice = 0.49, next = 0.79, goal = 0.885, goalAlone = 0.79 } :: Layout

function FinishShow.layout(raised: boolean?): Layout
	return if raised then FinishShow.RAISED else FinishShow.MIDDLE
end

-- Where things rest.
FinishShow.POINTS = { x = 0.5, y = FinishShow.MIDDLE.points }
local TIME_X, TIME_BELOW = 0.755, 0.035 -- the time bonus: beside the points, a bit lower
FinishShow.XP = { x = 0.08, y = 0.925 } -- the player level, bottom left
FinishShow.SHARDS = { x = 0.06, y = 0.89 } -- the shard counter, bottom left

local POINTS_IN, POINTS_FLY = 0.15, 0.26
local TIME_IN, TIME_FLY = 0.62, 0.3 -- the bonus arrives beside the points...
local TIME_WAIT, TIME_HIT = 0.32, 0.15 -- ...long enough to read, then hits them
local STAR_GAP = 0.2
local XP_FLY = 0.62
local SHARD_FLY, SHARD_GAP = 0.6, 0.07
local SETTLE = 0.5

local function whole(n: number): number
	return math.max(0, math.floor(n))
end

-- Plan a payout starting at `at` out of (fromX, fromY). Calls `land` for the XP and for
-- each shard, with what has landed by then. Also returns when the last one is in.
function FinishShow.payout(
	xp: number,
	shards: number,
	at: number,
	fromX: number,
	fromY: number,
	land: (at: number, kind: "xp" | "shard", n: number) -> ()
): (Payout, number)
	local last = at
	if xp > 0 then
		last = at + XP_FLY
		land(last, "xp", xp)
	end
	local shardFrom = if xp > 0 then at + 0.22 else at
	local flying = math.min(shards, FinishShow.MAX_FLYING)
	for i = 1, flying do
		local landAt = shardFrom + (i - 1) * SHARD_GAP + SHARD_FLY
		last = math.max(last, landAt)
		land(landAt, "shard", math.floor(shards * i / flying))
	end
	return { xp = xp, xpFrom = at, shardFrom = shardFrom, flying = flying, fromX = fromX, fromY = fromY }, last
end

function FinishShow.plan(raw: Input): Plan
	local input: Input = {
		score = whole(raw.score),
		timeBonus = whole(raw.timeBonus),
		stars = math.clamp(whole(raw.stars), 1, 3),
		two = raw.two,
		three = raw.three,
		xp = whole(raw.xp),
		shards = whole(raw.shards),
		raised = raw.raised,
	}
	local total = input.score + input.timeBonus
	local beats: { Beat } = {}
	local function beat(at: number, kind: BeatKind, n: number)
		table.insert(beats, { at = at, kind = kind, n = n })
	end
	local landed = POINTS_IN + POINTS_FLY
	beat(landed, "points", 0)

	local mergeAt: number? = nil
	local countSeconds = 0
	if input.timeBonus > 0 then
		local hit = TIME_IN + TIME_FLY + TIME_WAIT + TIME_HIT
		mergeAt = hit
		countSeconds = UiMotion.countSeconds(input.score, total)
		beat(hit, "time", 0)
	end

	-- A star lights when the number on screen reaches it, one at a time.
	local starAt = landed
	for star = 1, input.stars do
		local need = if star == 1 then 0 elseif star == 2 then input.two else input.three
		local reached = landed
		if mergeAt and need > input.score then
			reached = mergeAt + countSeconds
			for i = 0, 40 do
				local t = countSeconds * i / 40
				if UiMotion.countAt(input.score, total, t, countSeconds) >= need then
					reached = mergeAt + t
					break
				end
			end
		end
		starAt = if star == 1 then reached + 0.08 else math.max(reached, starAt + STAR_GAP)
		beat(starAt, "star", star)
	end

	local settled = math.max(starAt, (mergeAt or landed) + countSeconds)
	beat(settled + 0.1, "hint", 0)
	local payout, last =
		FinishShow.payout(input.xp, input.shards, settled + 0.15, FinishShow.POINTS.x - 0.16, FinishShow.layout(input.raised).points, beat)
	table.sort(beats, function(a: Beat, b: Beat)
		return a.at < b.at
	end)
	return {
		input = input,
		total = total,
		mergeAt = mergeAt,
		countSeconds = countSeconds,
		payout = payout,
		beats = beats,
		length = last + SETTLE,
	}
end

-- The points on screen, `t` seconds in.
function FinishShow.number(plan: Plan, t: number): number
	local from = plan.mergeAt
	if not from then
		return plan.total
	end
	return UiMotion.countAt(plan.input.score, plan.total, t - from, plan.countSeconds)
end

local function mix(a: number, b: number, p: number): number
	return a + (b - a) * p
end

-- The wobble of something heavy that was just hit, dying away.
function FinishShow.ring(since: number): number
	return if since < 0 then 0 else math.exp(-9 * since) * math.cos(24 * since)
end

-- The points: in from the lower left, speeding up into the slam.
function FinishShow.points(plan: Plan, t: number): Pose?
	local p = (t - POINTS_IN) / POINTS_FLY
	if p <= 0 then
		return nil
	end
	local home = { x = FinishShow.POINTS.x, y = FinishShow.layout(plan.input.raised).points }
	if p < 1 then
		local e = p * p
		return {
			x = mix(0.12, home.x, e),
			y = mix(0.86, home.y, e),
			rotation = mix(-24, -5, e),
			scale = mix(1.9, 1, e),
			alpha = math.min(1, p * 3),
		}
	end
	local landed = t - POINTS_IN - POINTS_FLY
	local scale = 1 + 0.16 * FinishShow.ring(landed)
	local rotation = -5 * FinishShow.ring(landed)
	local x = home.x
	local hit = plan.mergeAt
	if hit and t >= hit then
		scale += 0.34 * FinishShow.ring(t - hit)
		rotation += 7 * FinishShow.ring(t - hit)
		x -= 0.018 * FinishShow.ring(t - hit) -- knocked back by the bonus
	end
	return { x = x, y = home.y, rotation = rotation, scale = scale, alpha = 1 }
end

-- The time bonus: in from the lower right, hangs beside the points, then hits them.
function FinishShow.time(plan: Plan, t: number): Pose?
	local hit = plan.mergeAt
	if not hit or t <= TIME_IN or t >= hit then
		return nil
	end
	local pointsY = FinishShow.layout(plan.input.raised).points
	local rest = { x = TIME_X, y = pointsY + TIME_BELOW }
	local p = (t - TIME_IN) / TIME_FLY
	if p < 1 then
		local e = 1 - (1 - p) ^ 3
		return {
			x = mix(1.12, rest.x, e),
			y = mix(0.95, rest.y, e),
			rotation = mix(-34, -12, e),
			scale = mix(1.5, 1, e),
			alpha = 1,
		}
	end
	local q = math.clamp((t - (hit - TIME_HIT)) / TIME_HIT, 0, 1)
	-- A small step back before it goes.
	local wind = math.clamp((t - (hit - TIME_HIT - 0.12)) / 0.12, 0, 1) * (1 - q)
	local e = q * q
	return {
		x = mix(rest.x, FinishShow.POINTS.x + 0.06, e) + 0.018 * wind,
		y = mix(rest.y, pointsY, e) + 0.012 * wind,
		rotation = mix(-12, 0, e) - 4 * wind,
		scale = mix(1, 0.7, e),
		alpha = 1 - 0.5 * e,
	}
end

-- From (fromX, fromY) to a corner: pops out, hangs for a moment, then dives.
local function dive(p: number, fromX: number, fromY: number, toX: number, toY: number, bendX: number, bendY: number): Pose
	local e = p * p * (3 - 2 * p)
	e = mix(e, p * p * p, 0.5)
	local a, b, c = (1 - e) ^ 2, 2 * e * (1 - e), e * e
	return {
		x = a * fromX + b * bendX + c * toX,
		y = a * fromY + b * bendY + c * toY,
		rotation = 0,
		scale = math.min(1, p * 6) * mix(1.25, 0.55, e),
		alpha = 1,
	}
end

function FinishShow.xp(out: Payout, t: number): Pose?
	local p = (t - out.xpFrom) / XP_FLY
	if out.xp <= 0 or p <= 0 or p >= 1 then
		return nil
	end
	local pose = dive(p, out.fromX, out.fromY, FinishShow.XP.x, FinishShow.XP.y, 0.2, 0.5)
	pose.rotation = -10 * math.sin(math.pi * p)
	return pose
end

-- Shard number `i`; they fan out and close in again on the counter.
function FinishShow.shard(out: Payout, i: number, t: number): Pose?
	local p = (t - out.shardFrom - (i - 1) * SHARD_GAP) / SHARD_FLY
	if i > out.flying or p <= 0 or p >= 1 then
		return nil
	end
	local fan = (i * 0.618) % 1 -- spreads any number of them evenly
	local pose = dive(p, out.fromX, out.fromY, FinishShow.SHARDS.x, FinishShow.SHARDS.y, mix(0.08, 0.34, fan), mix(0.4, 0.95, fan))
	pose.rotation = 45 + 300 * p * (if i % 2 == 0 then 1 else -1)
	return pose
end

return FinishShow
