--!strict
-- The infinite end screen, as pure timing and movement. The points sit in the middle of a
-- rev counter. Flips, sections and distance slam in one by one underneath, each throws its
-- points up into the number, and the dial revs up towards the old high score. Pass it and
-- the whole thing turns gold. Then the XP and shards fly to their counters.
-- client/InfiniteEndUi draws it. The numbers all come from the server's result.
-- Positions are shares of the screen (0..1).

local FinishShow = require("./FinishShow")
local Types = require("./Types")

export type Input = {
	breakdown: Types.InfiniteBreakdown,
	xp: number,
	shards: number,
}

-- A moment something happens. `n` is which source (1 flips, 2 sections, 3 distance), or
-- how much XP or how many shards have landed.
export type BeatKind = "open" | "card" | "hit" | "best" | "final" | "hint" | "xp" | "shard"
export type Beat = { at: number, kind: BeatKind, n: number }

-- One source of points: its card flies in, then its points lift off and hit the number.
export type Source = {
	points: number,
	inAt: number,
	landAt: number,
	liftAt: number?, -- nil when it brought no points
	hitAt: number?,
	from: number, -- the number before and after
	to: number,
	seconds: number, -- how long the count takes
}

export type Plan = {
	total: number,
	previousBest: number,
	isBest: boolean,
	full: number, -- points at the end of the dial
	sources: { Source },
	finalAt: number, -- the number is complete
	payout: FinishShow.Payout,
	beats: { Beat }, -- in order
	length: number, -- when everything has settled
}

local InfiniteShow = {}

InfiniteShow.TICKS = 54
InfiniteShow.CENTER = { x = 0.5, y = 0.43 } -- the dial, and the number in it
InfiniteShow.CARDS = { { x = 0.31, y = 0.79 }, { x = 0.5, y = 0.79 }, { x = 0.69, y = 0.79 } }

local OPEN = 0.5 -- the crash gets a moment to itself first
local DIAL = 0.4 -- the dial sweeps up and back, like turning the key
local CARD_FLY = 0.2
local CARD_WAIT = 0.12
local LIFT_FLY = 0.2
local OVERLAP = 0.2 -- the next card is already on its way while the last one counts
local BEST_AT = 0.8 -- where the old high score sits on the dial
local SETTLE = 0.5
local SWEEP = math.rad(270) -- the dial is open at the bottom

local function whole(n: number): number
	return math.max(0, math.floor(n))
end

local function mix(a: number, b: number, p: number): number
	return a + (b - a) * p
end

local function valueIn(s: Source, t: number): number
	local hit = s.hitAt
	if not hit or t < hit then
		return s.from
	end
	local left = 1 - math.min(1, (t - hit) / s.seconds)
	return mix(s.to, s.from, left * left * left)
end

-- The exact value the dial shows; the number is this, rounded.
local function valueAt(sources: { Source }, t: number): number
	local value = 0
	for _, s in sources do
		if s.hitAt and t >= s.hitAt then
			value = valueIn(s, t)
		end
	end
	return value
end

function InfiniteShow.plan(input: Input): Plan
	local b = input.breakdown
	local previousBest = whole(b.previousBest)
	local beats: { Beat } = {}
	local function beat(at: number, kind: BeatKind, n: number)
		table.insert(beats, { at = at, kind = kind, n = n })
	end
	beat(OPEN, "open", 0)

	local sources: { Source } = {}
	local total = 0
	local at = OPEN + DIAL
	local counted = at
	for i, raw in { b.flipPoints, b.sectionPoints, b.distancePoints } do
		local points = whole(raw)
		local landAt = at + CARD_FLY
		local source: Source = {
			points = points,
			inAt = at,
			landAt = landAt,
			liftAt = nil,
			hitAt = nil,
			from = total,
			to = total + points,
			seconds = math.clamp(0.25 + points * 0.02, 0.3, 0.8),
		}
		beat(landAt, "card", i)
		counted = landAt
		if points > 0 then
			local lift = landAt + CARD_WAIT
			local hit = lift + LIFT_FLY
			source.liftAt = lift
			source.hitAt = hit
			beat(hit, "hit", i)
			counted = hit + source.seconds
			at = counted - OVERLAP
		else
			at = landAt
		end
		total += points
		sources[i] = source
	end

	local finalAt = counted + 0.05
	local isBest = total > previousBest
	if isBest then
		-- The moment the number on screen passes the old one.
		local passed = finalAt
		if previousBest > 0 then
			for _, s in sources do
				local hit = s.hitAt
				if hit and s.from <= previousBest and s.to > previousBest then
					for i = 0, 60 do
						local t = hit + s.seconds * i / 60
						if math.round(valueIn(s, t)) > previousBest then
							passed = t
							break
						end
					end
				end
			end
		end
		beat(passed, "best", 0)
	end
	beat(finalAt, "final", 0)
	beat(finalAt + 0.2, "hint", 0)
	local center = InfiniteShow.CENTER
	local payout, last =
		FinishShow.payout(whole(input.xp), whole(input.shards), finalAt + 0.3, center.x, center.y, beat)
	table.sort(beats, function(x: Beat, y: Beat)
		return x.at < y.at
	end)
	return {
		total = total,
		previousBest = previousBest,
		isBest = isBest,
		full = math.max(1, if isBest then math.max(total, previousBest / BEST_AT) else previousBest / BEST_AT),
		sources = sources,
		finalAt = finalAt,
		payout = payout,
		beats = beats,
		length = last + SETTLE,
	}
end

-- The points on screen, `t` seconds in.
function InfiniteShow.number(plan: Plan, t: number): number
	return math.round(valueAt(plan.sources, t))
end

-- How much of the dial is lit, 0..1. It sweeps to the end and back as it appears.
function InfiniteShow.revs(plan: Plan, t: number): number
	local key = (t - OPEN) / DIAL
	if key < 1 then
		return if key <= 0 then 0 else math.sin(math.pi * key)
	end
	return math.clamp(valueAt(plan.sources, t) / plan.full, 0, 1)
end

-- Where the old high score sits on the dial, 0..1; nil if there isn't one.
function InfiniteShow.mark(plan: Plan): number?
	return if plan.previousBest > 0 then plan.previousBest / plan.full else nil
end

-- Direction of a point `p` (0..1) along the dial: radians clockwise from straight up.
function InfiniteShow.angle(p: number): number
	return (p - 0.5) * SWEEP
end

-- The dial: springs open, and jumps a little with every hit.
function InfiniteShow.dial(plan: Plan, t: number): FinishShow.Pose?
	local since = t - OPEN
	if since <= 0 then
		return nil
	end
	local p = math.min(1, since / DIAL)
	local scale = mix(0.6, 1, 1 - (1 - p) ^ 3)
	for _, s in plan.sources do
		if s.hitAt then
			scale += 0.035 * FinishShow.ring(t - s.hitAt)
		end
	end
	scale += 0.07 * FinishShow.ring(t - plan.finalAt)
	local c = InfiniteShow.CENTER
	return { x = c.x, y = c.y, rotation = 0, scale = scale, alpha = p }
end

-- The number: starts small, swells with every hit, and slams to full size at the end.
function InfiniteShow.points(plan: Plan, t: number): FinishShow.Pose?
	local since = t - OPEN
	if since <= 0 then
		return nil
	end
	local size = 0.66
	local rotation = 0
	for i, s in plan.sources do
		local hit = s.hitAt
		if hit and t >= hit then
			local ring = FinishShow.ring(t - hit)
			size += 0.07 * math.min(1, (t - hit) / 0.08) + 0.22 * ring
			rotation += (if i % 2 == 0 then -5 else 5) * ring
		end
	end
	if t >= plan.finalAt then
		size = mix(size, 1, math.min(1, (t - plan.finalAt) / 0.07)) + 0.3 * FinishShow.ring(t - plan.finalAt)
	end
	local c = InfiniteShow.CENTER
	return { x = c.x, y = c.y, rotation = rotation, scale = size * math.min(1, since / 0.12), alpha = 1 }
end

-- Card `i`: the outer two swing in from the sides, the middle one from below.
function InfiniteShow.card(plan: Plan, i: number, t: number): FinishShow.Pose?
	local s = plan.sources[i]
	local home = InfiniteShow.CARDS[i]
	local p = (t - s.inAt) / CARD_FLY
	if p <= 0 then
		return nil
	end
	local side = i - 2
	if p < 1 then
		local e = p * p
		return {
			x = mix(home.x + 0.3 * side, home.x, e),
			y = mix(home.y + (if side == 0 then 0.3 else 0.12), home.y, e),
			rotation = mix(18 * side, 0, e),
			scale = mix(1.4, 1, e),
			alpha = math.min(1, p * 3),
		}
	end
	local ring = FinishShow.ring(t - s.landAt)
	return { x = home.x, y = home.y, rotation = -3 * side * ring, scale = 1 + 0.12 * ring, alpha = 1 }
end

-- The points of card `i` on their way up into the number.
function InfiniteShow.lift(plan: Plan, i: number, t: number): FinishShow.Pose?
	local s = plan.sources[i]
	local lift, hit = s.liftAt, s.hitAt
	if not lift or not hit or t < lift or t >= hit then
		return nil
	end
	local e = ((t - lift) / LIFT_FLY) ^ 2
	local home, c = InfiniteShow.CARDS[i], InfiniteShow.CENTER
	return { x = mix(home.x, c.x, e), y = mix(home.y, c.y, e), rotation = 0, scale = mix(1, 1.5, e), alpha = 1 - 0.4 * e }
end

return InfiniteShow
