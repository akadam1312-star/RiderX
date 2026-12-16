--!strict
-- Ground queries over a level's polylines and moving platforms. Pure; no Roblox APIs.
-- Anything that moves is a function of run time t (seconds), so the client and the
-- server see exactly the same world at the same tick.

local Config = require("./Config")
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

export type CompiledLevel = {
	def: Types.LevelDef,
	segments: { Segment }, -- static ground, sorted by x0, non-overlapping
	movers: { CompiledMover },
}

local Track = {}

local TAU = 2 * math.pi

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
	return { def = def, segments = segments, movers = movers }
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

-- Highest ground at x at time t, and its slope. nil over a gap.
function Track.groundAt(level: CompiledLevel, x: number, t: number): (number?, number)
	local bestY: number? = nil
	local bestSlope = 0
	local s = findStatic(level, x)
	if s then
		bestY = onSegment(s, x)
		bestSlope = s.slope
	end
	for _, m in level.movers do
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
	for _, r in level.def.rotors or {} do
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
	return bestY, bestSlope
end

function Track.heightAt(level: CompiledLevel, x: number, t: number?): number?
	local y = Track.groundAt(level, x, t or 0)
	return y
end

function Track.slopeAt(level: CompiledLevel, x: number, t: number?): number?
	local y, slope = Track.groundAt(level, x, t or 0)
	return if y then slope else nil
end

-- Where the bike's body centre rests on the ground at x.
-- With both wheels over ground the bike sits on the chord between them. With one
-- wheel over a gap (rolling off a lip) it keeps `angle` and rides on the other wheel.
-- Returns nil when neither wheel has ground under it.
function Track.restPose(level: CompiledLevel, x: number, angle: number, t: number?): (number?, number)
	local h = Config.Bike.halfWheelBase
	local r = Config.Bike.wheelRadius
	local yr = Track.heightAt(level, x - h, t)
	local yf = Track.heightAt(level, x + h, t)
	if yr and yf then
		return (yr + yf) / 2 + r, math.atan2(yf - yr, 2 * h)
	elseif yr then
		return yr + r + math.tan(angle) * h, angle
	elseif yf then
		return yf + r - math.tan(angle) * h, angle
	end
	return nil, angle
end

-- Centre and angle of an obstacle at time t.
function Track.obstaclePose(o: Types.ObstacleDef, t: number): (number, number, number)
	local ox, oy = Track.motionOffset(o.motion, t)
	return o.x + ox, o.y + oy, (o.angle or 0) + (o.spin or 0) * t
end

return Track
