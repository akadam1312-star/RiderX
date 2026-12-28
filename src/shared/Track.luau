--!strict
-- Ground queries over a level's polylines and moving platforms. Pure; no Roblox APIs.
-- Anything that moves is a function of run time t (seconds), so the client and the
-- server see exactly the same world at the same tick.

local Config = require("./Config")
local Curve = require("./Curve")
local Types = require("./Types")

export type Segment = {
	x0: number,
	y0: number,
	x1: number,
	y1: number,
	slope: number,
}

export type CompiledMover = {
	def: Types.MoverDef,
	segments: { Segment }, -- at offset 0
	minX: number,
	maxX: number,
}

export type Kind =
	"movers"
	| "rotors"
	| "spikes"
	| "obstacles"
	| "givers"
	| "shards"
	| "pits"
	| "loops"
	| "circles"
	| "curves"
	| "zones"
	| "crumbles"
	| "gadgets"

export type CompiledLevel = {
	def: Types.LevelDef,
	segments: { Segment }, -- static ground, sorted by x0, non-overlapping
	movers: { CompiledMover },
	curves: { Curve.CompiledCurve },
	-- Spatial index: for each kind, cell -> indices of the things that can reach into
	-- that cell. Long courses (infinite mode) only look at what's nearby.
	cells: { [Kind]: { [number]: { number } } },
}

local Track = {}

local TAU = 2 * math.pi
local CELL = 50
local NONE: { number } = {} -- shared empty result; never written to

local function addRange(index: { [number]: { number } }, lo: number, hi: number, i: number)
	for c = math.floor(lo / CELL), math.floor(hi / CELL) do
		local list = index[c]
		if list then
			table.insert(list, i)
		else
			index[c] = { i }
		end
	end
end

-- Build the spatial index. Ranges are padded by the bike's reach so a lookup at the
-- bike's x finds everything it could touch.
local function buildCells(
	def: Types.LevelDef,
	movers: { CompiledMover },
	curves: { Curve.CompiledCurve }
): { [Kind]: { [number]: { number } } }
	local pad = 8
	local cells: { [Kind]: { [number]: { number } } } = {
		movers = {},
		rotors = {},
		spikes = {},
		obstacles = {},
		givers = {},
		shards = {},
		pits = {},
		loops = {},
		circles = {},
		curves = {},
		zones = {},
		crumbles = {},
		gadgets = {},
	}
	for i, c in curves do
		addRange(cells.curves, c.minX - pad, c.maxX + pad, i)
	end
	for i, z in def.zones or {} do
		addRange(cells.zones, z.x0 - pad, z.x1 + pad, i)
	end
	for i, c in def.crumbles or {} do
		addRange(cells.crumbles, c.x0 - pad, c.x1 + pad, i)
	end
	for i, g in def.gadgets or {} do
		if g.kind == "bouncer" or g.kind == "booster" then
			addRange(cells.gadgets, g.x0 - pad, g.x1 + pad, i)
		elseif g.kind == "chaser" then
			addRange(cells.gadgets, g.x - pad, g.x1 + g.r + pad, i)
		else
			local reach = if g.kind == "rope" then g.reach elseif g.kind == "portal" then g.r else 0
			addRange(cells.gadgets, g.x - reach - pad, g.x + reach + pad, i)
		end
	end
	for i, l in def.loops or {} do
		addRange(cells.loops, l.x - pad, l.x + pad, i)
	end
	for i, c in def.circles or {} do
		local m = c.motion
		local dx = if m then math.abs(m.dx) else 0
		addRange(cells.circles, c.x - c.r - dx - pad, c.x + c.r + dx + pad, i)
	end
	for i, m in movers do
		local dx = math.abs(m.def.motion.dx)
		addRange(cells.movers, m.minX - dx - pad, m.maxX + dx + pad, i)
	end
	for i, r in def.rotors or {} do
		local dx = if r.motion then math.abs(r.motion.dx) else 0
		addRange(cells.rotors, r.x - r.radius - dx - pad, r.x + r.radius + dx + pad, i)
	end
	for i, sp in def.spikes do
		addRange(cells.spikes, sp.x - sp.w - pad, sp.x + sp.w + pad, i)
	end
	for i, o in def.obstacles or {} do
		local reach = math.max(o.hx, o.hy) * 1.5
			+ (if o.motion then math.abs(o.motion.dx) else 0)
			+ (if o.orbit then o.orbit.r else 0)
		addRange(cells.obstacles, o.x - reach - pad, o.x + reach + pad, i)
	end
	for i, g in def.givers do
		addRange(cells.givers, g.x - pad, g.x + pad, i)
	end
	for i, sh in def.shards or {} do
		addRange(cells.shards, sh.x - pad, sh.x + pad, i)
	end
	for i, pit in def.pits or {} do
		addRange(cells.pits, pit.x0, pit.x1, i)
	end
	return cells
end

-- Index of the anti-gravity zone the point (x, y) is in, if any.
function Track.zoneAt(level: CompiledLevel, x: number, y: number): number?
	local zones = level.def.zones
	if not zones then
		return nil
	end
	for _, i in level.cells.zones[math.floor(x / CELL)] or NONE do
		local z = zones[i]
		if x >= z.x0 and x <= z.x1 and y >= z.y0 and y <= z.y1 then
			return i
		end
	end
	return nil
end

-- Indices (into the level's list of `kind`) of things that can matter at x.
function Track.near(level: CompiledLevel, kind: Kind, x: number): { number }
	return level.cells[kind][math.floor(x / CELL)] or NONE
end

local function segmentsOf(points: { Types.Vec2 }, id: string, into: { Segment })
	for i = 1, #points - 1 do
		local a, b = points[i], points[i + 1]
		assert(b.x > a.x, `level {id}: polyline points must increase in x`)
		table.insert(into, {
			x0 = a.x,
			y0 = a.y,
			x1 = b.x,
			y1 = b.y,
			slope = math.atan2(b.y - a.y, b.x - a.x),
		})
	end
end

function Track.compile(def: Types.LevelDef): CompiledLevel
	local segments: { Segment } = {}
	for _, piece in def.pieces do
		segmentsOf(piece, def.id, segments)
	end
	table.sort(segments, function(a: Segment, b: Segment): boolean
		return a.x0 < b.x0
	end)
	for i = 2, #segments do
		assert(segments[i].x0 >= segments[i - 1].x1, `level {def.id}: ground pieces overlap in x`)
	end
	local movers: { CompiledMover } = {}
	for _, m in def.movers or {} do
		local segs: { Segment } = {}
		segmentsOf(m.points, def.id, segs)
		table.insert(movers, { def = m, segments = segs, minX = m.points[1].x, maxX = m.points[#m.points].x })
	end
	local curves: { Curve.CompiledCurve } = {}
	for _, c in def.curves or {} do
		table.insert(curves, Curve.compile(c))
	end
	return {
		def = def,
		segments = segments,
		movers = movers,
		curves = curves,
		cells = buildCells(def, movers, curves),
	}
end

function Track.motionOffset(m: Types.Motion?, t: number): (number, number)
	if not m then
		return 0, 0
	end
	local k = math.sin(TAU * (t / m.period + (m.phase or 0)))
	return m.dx * k, m.dy * k
end

local function findStatic(level: CompiledLevel, x: number): Segment?
	local segs = level.segments
	local lo, hi = 1, #segs
	local found: Segment? = nil
	while lo <= hi do
		local mid = (lo + hi) // 2
		local s = segs[mid]
		if s.x0 <= x then
			found = s
			lo = mid + 1
		else
			hi = mid - 1
		end
	end
	if found and x <= found.x1 then
		return found
	end
	return nil
end

local function onSegment(s: Segment, x: number): number
	return s.y0 + (s.y1 - s.y0) * (x - s.x0) / (s.x1 - s.x0)
end

-- Corners of a rotor at time t, counter-clockwise.
function Track.rotorCorners(r: Types.RotorDef, t: number): { Types.Vec2 }
	local ox, oy = Track.motionOffset(r.motion, t)
	local cx, cy = r.x + ox, r.y + oy
	local a0 = (r.angle or 0) + r.spin * t
	local pts: { Types.Vec2 } = {}
	for i = 0, r.sides - 1 do
		local a = a0 + TAU * i / r.sides
		table.insert(pts, { x = cx + r.radius * math.cos(a), y = cy + r.radius * math.sin(a) })
	end
	return pts
end

-- Top edge of a rotor's outline at x: (y, slope), or nil if x misses it.
local function rotorTop(r: Types.RotorDef, x: number, t: number): (number?, number)
	local pts = Track.rotorCorners(r, t)
	local bestY: number? = nil
	local bestSlope = 0
	for i = 1, #pts do
		local a, b = pts[i], pts[i % #pts + 1]
		local lo, hi = math.min(a.x, b.x), math.max(a.x, b.x)
		if hi - lo > 1e-6 and x >= lo and x <= hi then
			local y = a.y + (b.y - a.y) * (x - a.x) / (b.x - a.x)
			if bestY == nil or y > bestY then
				bestY = y
				-- Slope of the edge read left to right.
				bestSlope = if b.x > a.x then math.atan2(b.y - a.y, b.x - a.x) else math.atan2(a.y - b.y, a.x - b.x)
			end
		end
	end
	return bestY, bestSlope
end

local CRUMBLE_DELAY = math.floor(Config.Crumble.delay * Config.TICK_RATE + 0.5)
local CRUMBLE_BACK = CRUMBLE_DELAY + math.floor(Config.Crumble.down * Config.TICK_RATE + 0.5)

-- Ticks a crumbling plank takes to fall after it's touched, and to be back after that touch.
Track.CRUMBLE_DELAY = CRUMBLE_DELAY
Track.CRUMBLE_BACK = CRUMBLE_BACK

-- When crumbling plank i was touched (a tick), from a BikeState.crumbled list, or nil.
function Track.crumbleTouch(crumbled: { number }?, i: number): number?
	if crumbled then
		for j = 1, #crumbled, 2 do
			if crumbled[j] == i then
				return crumbled[j + 1]
			end
		end
	end
	return nil
end

-- True while crumbling plank i has fallen away at time t.
function Track.crumbleGone(crumbled: { number }?, i: number, t: number): boolean
	local touch = Track.crumbleTouch(crumbled, i)
	if not touch then
		return false
	end
	local age = math.floor(t * Config.TICK_RATE + 0.5) - touch
	return age >= CRUMBLE_DELAY and age < CRUMBLE_BACK
end

-- Height and slope of crumbling plank c at x (x must be on it).
function Track.crumbleY(c: Types.CrumbleDef, x: number): number
	return c.y0 + (c.y1 - c.y0) * (x - c.x0) / (c.x1 - c.x0)
end

-- Highest ground at x at time t, and its slope. nil over a gap. `crumbled` is the
-- rider's BikeState.crumbled (nil: every crumbling plank is up).
function Track.groundAt(level: CompiledLevel, x: number, t: number, crumbled: { number }?): (number?, number)
	local bestY: number? = nil
	local bestSlope = 0
	local s = findStatic(level, x)
	if s then
		bestY = onSegment(s, x)
		bestSlope = s.slope
	end
	for _, mi in Track.near(level, "movers", x) do
		local m = level.movers[mi]
		local ox, oy = Track.motionOffset(m.def.motion, t)
		local lx = x - ox
		if lx >= m.minX and lx <= m.maxX then
			for _, seg in m.segments do
				if lx >= seg.x0 and lx <= seg.x1 then
					local y = onSegment(seg, lx) + oy
					if bestY == nil or y > bestY then
						bestY = y
						bestSlope = seg.slope
					end
					break
				end
			end
		end
	end
	local rotors = level.def.rotors
	for _, ri in if rotors then Track.near(level, "rotors", x) else NONE do
		local r = (rotors :: { Types.RotorDef })[ri]
		if not r.spiked then
			local ox = if r.motion then math.abs(r.motion.dx) else 0
			if math.abs(x - r.x) <= r.radius + ox then
				local y, slope = rotorTop(r, x, t)
				if y and (bestY == nil or y > bestY) then
					bestY = y
					bestSlope = slope
				end
			end
		end
	end
	local crumbles = level.def.crumbles
	for _, ci in if crumbles then Track.near(level, "crumbles", x) else NONE do
		local c = (crumbles :: { Types.CrumbleDef })[ci]
		if x >= c.x0 and x <= c.x1 and not Track.crumbleGone(crumbled, ci, t) then
			local y = Track.crumbleY(c, x)
			if bestY == nil or y > bestY then
				bestY = y
				bestSlope = math.atan2(c.y1 - c.y0, c.x1 - c.x0)
			end
		end
	end
	return bestY, bestSlope
end

function Track.heightAt(level: CompiledLevel, x: number, t: number?, crumbled: { number }?): number?
	local y = Track.groundAt(level, x, t or 0, crumbled)
	return y
end

function Track.slopeAt(level: CompiledLevel, x: number, t: number?, crumbled: { number }?): number?
	local y, slope = Track.groundAt(level, x, t or 0, crumbled)
	return if y then slope else nil
end

-- Points checked under the bike between its wheels, and how sharply the ground may
-- change from one to the next before it counts as a cliff (the side of a platform or a
-- turning square) and not a slope.
local UNDER_STEPS = 8
local CLIFF = 1.8
-- A corner that bends down more than this between the wheels (the edge of a turning cube,
-- the end of a ramp) isn't followed round: the bike keeps the direction it was going.
local BREAK = math.rad(15)

-- Where the bike's body centre rests on the ground at x.
-- With both wheels over ground the bike sits on the chord between them. With one
-- wheel over a gap (rolling off a lip) it keeps `angle` and rides on the other wheel.
-- Moving platforms and turning squares have edges and corners: a wheel hanging past the
-- side of a bar, over something lower, counts as over a gap, and a corner poking up
-- between the wheels lifts the bike. Otherwise the bike would sink into the bar.
-- Over a sharp corner the bike stays on the face it's lined up with and the other wheel
-- hangs in the air, so it carries straight on and flies off instead of tipping over the
-- corner and sticking to the next face.
-- Returns nil when neither wheel has ground under it.
function Track.restPose(level: CompiledLevel, x: number, angle: number, t: number?, crumbled: { number }?): (number?, number)
	local h = Config.Bike.halfWheelBase
	local r = Config.Bike.wheelRadius
	local yr, slopeR = Track.groundAt(level, x - h, t or 0, crumbled)
	local yf, slopeF = Track.groundAt(level, x + h, t or 0, crumbled)
	if not yr and not yf then
		return nil, angle
	end
	if yr and yf and slopeR - slopeF > BREAK then
		if math.abs(angle - slopeR) <= math.abs(angle - slopeF) then
			yf = nil
		else
			yr = nil
		end
	end
	if
		yr
		and yf
		and #Track.near(level, "movers", x) == 0
		and #Track.near(level, "rotors", x) == 0
		and #Track.near(level, "crumbles", x) == 0
	then
		return (yr + yf) / 2 + r, math.atan2(yf - yr, 2 * h) -- plain ground has no edges to check
	end

	local step = 2 * h / UNDER_STEPS
	local under: { number? } = {}
	for i = 1, UNDER_STEPS - 1 do
		under[i] = Track.heightAt(level, x - h + i * step, t, crumbled)
	end
	if yr and yf then
		-- A cliff between the wheels: ride on the higher side only.
		local last: number = yr
		for i = 1, UNDER_STEPS do
			local g: number? = if i < UNDER_STEPS then under[i] else yf
			if g then
				if math.abs(g - last) > CLIFF then
					if yr >= yf then
						yf = nil
					else
						yr = nil
					end
					break
				end
				last = g
			end
		end
	end

	local y = 0
	local rest = angle
	if yr and yf then
		y = (yr + yf) / 2 + r
		rest = math.atan2(yf - yr, 2 * h)
	elseif yr then
		y = yr + r + math.tan(angle) * h
	elseif yf then
		y = yf + r - math.tan(angle) * h
	end
	-- Lift the bike until its underside clears whatever is between the wheels.
	local slope = math.tan(rest)
	local lift = 0
	for i = 1, UNDER_STEPS - 1 do
		local g = under[i]
		if g then
			lift = math.max(lift, g + Config.Bike.bellyClearance - (y + slope * (i * step - h)))
		end
	end
	return y + lift, rest
end

-- Centre of a disc at time t, and how far it has turned.
function Track.circlePose(c: Types.CircleDef, t: number): (number, number, number)
	local ox, oy = Track.motionOffset(c.motion, t)
	return c.x + ox, c.y + oy, c.spin * t
end

-- Velocity of a disc's centre at time t.
function Track.circleVelocity(c: Types.CircleDef, t: number): (number, number)
	local m = c.motion
	if not m then
		return 0, 0
	end
	local k = TAU / m.period * math.cos(TAU * (t / m.period + (m.phase or 0)))
	return m.dx * k, m.dy * k
end

-- Centre and angle of an obstacle at time t.
function Track.obstaclePose(o: Types.ObstacleDef, t: number): (number, number, number)
	local ox, oy = Track.motionOffset(o.motion, t)
	local orbit = o.orbit
	if orbit then
		local a = (orbit.phase or 0) + orbit.spin * t
		ox += orbit.r * math.cos(a)
		oy += orbit.r * math.sin(a)
	end
	return o.x + ox, o.y + oy, (o.angle or 0) + (o.spin or 0) * t
end

return Track
