--!strict
-- Ground queries over a level's polylines. Pure; no Roblox APIs.

local Config = require("./Config")
local Types = require("./Types")

export type Segment = {
	x0: number,
	y0: number,
	x1: number,
	y1: number,
	slope: number,
}

export type CompiledLevel = {
	def: Types.LevelDef,
	segments: { Segment }, -- sorted by x0, non-overlapping
}

local Track = {}

function Track.compile(def: Types.LevelDef): CompiledLevel
	local segments: { Segment } = {}
	for _, piece in def.pieces do
		for i = 1, #piece - 1 do
			local a, b = piece[i], piece[i + 1]
			assert(b.x > a.x, `level {def.id}: polyline points must increase in x`)
			table.insert(segments, {
				x0 = a.x,
				y0 = a.y,
				x1 = b.x,
				y1 = b.y,
				slope = math.atan2(b.y - a.y, b.x - a.x),
			})
		end
	end
	table.sort(segments, function(a: Segment, b: Segment): boolean
		return a.x0 < b.x0
	end)
	for i = 2, #segments do
		assert(segments[i].x0 >= segments[i - 1].x1, `level {def.id}: ground pieces overlap in x`)
	end
	return { def = def, segments = segments }
end

local function findSegment(level: CompiledLevel, x: number): Segment?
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

-- Ground height at x, or nil over a gap.
function Track.heightAt(level: CompiledLevel, x: number): number?
	local s = findSegment(level, x)
	if not s then
		return nil
	end
	local t = (x - s.x0) / (s.x1 - s.x0)
	return s.y0 + (s.y1 - s.y0) * t
end

function Track.slopeAt(level: CompiledLevel, x: number): number?
	local s = findSegment(level, x)
	return if s then s.slope else nil
end

-- Where the bike's body centre rests on the ground at x.
-- With both wheels over ground the bike sits on the chord between them. With one
-- wheel over a gap (rolling off a lip) it keeps `angle` and rides on the other wheel.
-- Returns nil when neither wheel has ground under it.
function Track.restPose(level: CompiledLevel, x: number, angle: number): (number?, number)
	local h = Config.Bike.halfWheelBase
	local r = Config.Bike.wheelRadius
	local yr = Track.heightAt(level, x - h)
	local yf = Track.heightAt(level, x + h)
	if yr and yf then
		return (yr + yf) / 2 + r, math.atan2(yf - yr, 2 * h)
	elseif yr then
		return yr + r + math.tan(angle) * h, angle
	elseif yf then
		return yf + r - math.tan(angle) * h, angle
	end
	return nil, angle
end

return Track
