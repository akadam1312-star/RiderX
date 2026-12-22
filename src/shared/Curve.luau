--!strict
-- Curved track: a path made of straight lines and arcs joined end to end, which can turn
-- any way it likes (past vertical, upside down, back over itself). The rest of the
-- ground has one height per x; a curve is followed by distance along it instead.
--
-- A curve has a riding direction and one rideable side: the left of that direction, so a
-- curve heading right is ridden on top, like normal ground. Pure geometry, no Roblox APIs.

local Config = require("./Config")
local Types = require("./Types")

type Part = {
	s0: number, -- distance along the curve where this part starts
	len: number,
	x: number, -- start point and heading
	y: number,
	heading: number,
	k: number, -- curvature: heading change per stud, positive turning left (upwards)
}

export type CompiledCurve = {
	parts: { Part },
	length: number,
	minX: number,
	maxX: number,
	minY: number,
	maxY: number,
}

-- The closest point of a curve to some position.
export type Nearest = {
	s: number, -- distance along the curve
	side: number, -- how far off the rideable side (negative: behind the curve)
	past: boolean, -- true if it's really past one of the ends, not beside the curve
}

local Curve = {}

local TAU = 2 * math.pi

local function pointOn(p: Part, u: number): (number, number, number)
	local a = p.heading + p.k * u
	if p.k == 0 then
		return p.x + u * math.cos(a), p.y + u * math.sin(a), a
	end
	return p.x + (math.sin(a) - math.sin(p.heading)) / p.k, p.y - (math.cos(a) - math.cos(p.heading)) / p.k, a
end

function Curve.compile(def: Types.CurveDef): CompiledCurve
	local c: CompiledCurve = {
		parts = {},
		length = 0,
		minX = def.x,
		maxX = def.x,
		minY = def.y,
		maxY = def.y,
	}
	local x, y, heading = def.x, def.y, def.heading
	for _, d in def.parts do
		assert(d.len > 0, "curve parts need a length")
		local p: Part = { s0 = c.length, len = d.len, x = x, y = y, heading = heading, k = d.turn / d.len }
		table.insert(c.parts, p)
		c.length += d.len
		x, y, heading = pointOn(p, d.len)
	end
	for _, pt in Curve.sample(c, 1) do
		c.minX, c.maxX = math.min(c.minX, pt.x), math.max(c.maxX, pt.x)
		c.minY, c.maxY = math.min(c.minY, pt.y), math.max(c.maxY, pt.y)
	end
	return c
end

-- Point, heading and curvature at distance s. Past either end the curve carries on
-- straight, so a bike rolling off the end keeps its line until its last wheel leaves.
function Curve.at(c: CompiledCurve, s: number): (number, number, number, number)
	if s < 0 then
		local p = c.parts[1]
		return p.x + s * math.cos(p.heading), p.y + s * math.sin(p.heading), p.heading, 0
	end
	for _, p in c.parts do
		if s <= p.s0 + p.len then
			local x, y, a = pointOn(p, s - p.s0)
			return x, y, a, p.k
		end
	end
	local p = c.parts[#c.parts]
	local x, y, a = pointOn(p, p.len)
	local over = s - c.length
	return x + over * math.cos(a), y + over * math.sin(a), a, 0
end

-- Where the bike's body centre sits, and its angle, with both wheels on the curve and
-- the point between them at distance s.
function Curve.pose(c: CompiledCurve, s: number): (number, number, number)
	local h, r = Config.Bike.halfWheelBase, Config.Bike.wheelRadius
	local xr, yr = Curve.at(c, s - h)
	local xf, yf = Curve.at(c, s + h)
	local _, _, heading = Curve.at(c, s)
	local chord = math.atan2(yf - yr, xf - xr)
	-- Same angle as the chord, but counted on from the heading so it never jumps.
	local a = heading + (chord - heading + math.pi) % TAU - math.pi
	return (xr + xf) / 2 - r * math.sin(a), (yr + yf) / 2 + r * math.cos(a), a
end

function Curve.nearest(c: CompiledCurve, px: number, py: number): Nearest
	local bestS, bestD2 = 0, math.huge
	for _, p in c.parts do
		local u: number
		if p.k == 0 then
			u = (px - p.x) * math.cos(p.heading) + (py - p.y) * math.sin(p.heading)
		else
			-- Angle round the arc's centre, as a distance from the start of the arc.
			local cx, cy = p.x - math.sin(p.heading) / p.k, p.y + math.cos(p.heading) / p.k
			local dir = if p.k > 0 then 1 else -1
			local heading = math.atan2((px - cx) * dir, -(py - cy) * dir)
			local turned = ((heading - p.heading) * dir) % TAU -- 0 .. a full turn
			local total = p.len * math.abs(p.k)
			if turned > total and turned > (total + TAU) / 2 then
				turned = 0 -- in the arc's opening, closer to its start
			end
			u = turned / math.abs(p.k)
		end
		u = math.clamp(u, 0, p.len)
		local x, y = pointOn(p, u)
		local d2 = (px - x) ^ 2 + (py - y) ^ 2
		if d2 < bestD2 then
			bestS, bestD2 = p.s0 + u, d2
		end
	end
	local x, y, a = Curve.at(c, bestS)
	local dx, dy = px - x, py - y
	local along = dx * math.cos(a) + dy * math.sin(a)
	return {
		s = bestS,
		side = dy * math.cos(a) - dx * math.sin(a),
		past = (bestS <= 0 and along < -1e-6) or (bestS >= c.length and along > 1e-6),
	}
end

-- Points along the curve at most `step` apart and including every join, for drawing.
function Curve.sample(c: CompiledCurve, step: number): { Types.Vec2 }
	local pts: { Types.Vec2 } = {}
	for i, p in c.parts do
		local n = if p.k == 0 then 1 else math.max(1, math.ceil(p.len / step))
		for j = if i == 1 then 0 else 1, n do
			local x, y = pointOn(p, p.len * j / n)
			table.insert(pts, { x = x, y = y })
		end
	end
	return pts
end

return Curve
