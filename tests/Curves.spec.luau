--!strict
-- Curved track: bowls, overhangs, undercuts, dishes and hold-or-let-go pieces. Holding sticks to a
-- curve even upside down, letting go overhead drops you, curves are solid from behind,
-- and the shapes work across the speeds and angles a player really arrives at.

local BikeSim = require("../src/shared/BikeSim")
local Config = require("../src/shared/Config")
local Curve = require("../src/shared/Curve")
local LevelKit = require("../src/shared/LevelKit")
local Level14 = require("../src/shared/Levels/Level14")
local LevelRegistry = require("../src/shared/LevelRegistry")
local Infinite = require("../src/shared/Infinite")
local Track = require("../src/shared/Track")
local Types = require("../src/shared/Types")

print("Curves")

local HOLD = BikeSim.INPUT_HOLD
local H = Config.Bike.halfWheelBase

local function course(shape: (LevelKit.Kit) -> ()): Track.CompiledLevel
	local k = LevelKit.new(-40, 0)
	LevelKit.flat(k, 200)
	shape(k)
	LevelKit.flat(k, 150)
	return Track.compile(LevelKit.build(k, "curves", "Curves", -60))
end

-- Geometry: nearest() finds a point put beside the curve, on the right side of it.
do
	local c = Curve.compile({
		x = 3,
		y = -2,
		heading = 0.4,
		parts = { { len = 40, turn = 3.6 }, { len = 15, turn = 0 }, { len = 30, turn = -2.5 } },
	})
	local lastX, lastY = Curve.at(c, 0)
	for s = 0.5, c.length - 0.5, 0.5 do
		local x, y, a = Curve.at(c, s)
		assert(math.abs(math.sqrt((x - lastX) ^ 2 + (y - lastY) ^ 2) - 0.5) < 0.01, "curve has a jump in it")
		lastX, lastY = x, y
		for _, off in { 1, -1 } do
			local n = Curve.nearest(c, x - math.sin(a) * off, y + math.cos(a) * off)
			assert(math.abs(n.s - s) < 0.01 and math.abs(n.side - off) < 0.01 and not n.past, `nearest is off at s={s}`)
		end
	end
	print("  geometry: ok")
end

-- Rides a course: cruises at `speed`, holds on curves (unless `letGo` says otherwise)
-- and leans by `lean` radians on every jump.
local function ride(
	level: Track.CompiledLevel,
	speed: number,
	lean: number,
	letGo: ((Types.BikeState) -> boolean)?
): (Types.BikeState, { [number]: boolean }, number)
	local s = BikeSim.newState(level)
	s.x, s.maxX, s.speed = 100, 100, speed
	local ridden: { [number]: boolean } = {}
	local steepest = 0
	while s.status == "running" and s.tick < 60 * 15 do
		local hold = if s.curve
			then not (letGo and letGo(s))
			elseif s.grounded then s.speed < speed
			else s.airRotation + s.angVel / Config.Physics.spinDamping < lean
		BikeSim.step(s, if hold then HOLD else 0, level)
		if s.curve then
			ridden[s.curve] = true
			steepest = math.max(steepest, math.abs(s.angle))
		end
	end
	return s, ridden, steepest
end

local function overhead(s: Types.BikeState): boolean
	return math.abs(s.angle) > math.rad(100)
end

do
	local over = course(function(k)
		LevelKit.overhang(k, 17, 125)
	end)
	local under = course(function(k)
		LevelKit.undercut(k, 17, 125)
	end)
	for speed = 30, 90, 10 do
		for name, level in { overhang = over, undercut = under } do
			local s, _, steepest = ride(level, speed, 0)
			assert(s.status == "finished", `{name} at {speed}: {s.status} {s.crashReason}`)
			assert(steepest > math.rad(115), `{name} at {speed}: never went past vertical`)
		end
	end
	local s = ride(over, 60, 0, overhead)
	assert(s.x < 200, "letting go on the overhang should drop the bike off it")
	print("  overhang and undercut: hold = stick at any speed, let go = drop: ok")
end

-- Shapes you jump into have to catch nearly every reasonable arrival.
do
	local shapes: { [string]: (LevelKit.Kit) -> () } = {
		bowl = function(k)
			LevelKit.bowl(k, 20, 45, 45)
			LevelKit.gap(k, 45, -8)
			LevelKit.landing(k, 60, 25)
		end,
		dishes = function(k)
			LevelKit.dishes(k, 3)
		end,
	}
	for name, shape in shapes do
		local level = course(shape)
		local ok, n = 0, 0
		for speed = 55, 90, 5 do
			for lean = -0.8, 0, 0.2 do
				local s = ride(level, speed, lean)
				n += 1
				if s.status == "finished" then
					ok += 1
				end
			end
		end
		print(`  {name}: {ok}/{n} arrivals get through`)
		assert(ok >= n * 0.85, `{name} is too fussy`)
	end
end

-- The hold-or-let-go pieces: the right answer works at any speed, and where a saw or a
-- wall marks the other answer as wrong, it really is.
do
	local function lettingGo(shape: (LevelKit.Kit) -> (), curve: number, below: number)
		local level = course(shape)
		return function(speed: number): Types.BikeState
			return ride(level, speed, 0, function(s)
				local _, _, _, k = Curve.at(level.curves[curve], s.curveS)
				return s.curve == curve and k < 0 and s.angle <= math.rad(below)
			end)
		end
	end
	type Piece = { shape: (LevelKit.Kit) -> (), curve: number, below: number, hold: boolean, go: boolean, from: number? }
	local pieces: { [string]: Piece } = {
		humps = { shape = function(k) LevelKit.humps(k, 3) end, curve = 1, below = 20, hold = true, go = false, from = 80 },
		split = { shape = function(k) LevelKit.split(k) end, curve = 2, below = 0, hold = true, go = true },
		splitLow = { shape = function(k) LevelKit.split(k, "low") end, curve = 2, below = 0, hold = false, go = true },
		splitHigh = { shape = function(k) LevelKit.split(k, "high") end, curve = 2, below = 0, hold = true, go = false },
		paperclip = { shape = function(k) LevelKit.paperclip(k) end, curve = 1, below = 0, hold = true, go = true },
		well = { shape = function(k) LevelKit.well(k) end, curve = 2, below = 0, hold = true, go = false },
		pillar = { shape = function(k) LevelKit.pillar(k) end, curve = 1, below = 10, hold = false, go = true },
	}
	for name, p in pieces do
		local release = lettingGo(p.shape, p.curve, p.below)
		local level = course(p.shape)
		for speed = 60, 90, 10 do
			local held = ride(level, speed, 0)
			assert((held.status == "finished") == p.hold, `{name} held at {speed}: {held.status} {held.crashReason}`)
			if speed < (p.from or 0) then
				continue -- slow enough to get away with it
			end
			local let = release(speed)
			assert((let.status == "finished") == p.go, `{name} let go at {speed}: {let.status} {let.crashReason}`)
		end
	end
	for count = 1, 2 do
		local level = course(function(k)
			LevelKit.switchback(k, count)
		end)
		for speed = 40, 90, 10 do
			local s, _, steepest = ride(level, speed, 0)
			assert(s.status == "finished", `switchback at {speed}: {s.status} {s.crashReason}`)
			assert(steepest > math.rad(160), "the switchback should turn you right over")
			assert(ride(level, speed, 0, overhead).status == "crashed", "letting go under the ceiling should drop you")
		end
	end
	print("  hold or let go: right answers work, wrong ones don't: ok")
end

-- Curves are solid: hit one from behind, or land on it upside down, and that's a crash.
do
	local level = course(function(k)
		LevelKit.floating(k, 20, 20, -30, { { r = 30, degrees = 60 } })
		LevelKit.gap(k, 80, 0)
	end)
	local c = level.curves[1]
	local cx, cy = Curve.at(c, c.length / 2)
	for _, case in {
		{ y = cy - 12, vy = 60, angle = 0, reason = "Hit the edge" },
		{ y = cy + 12, vy = -60, angle = math.pi, reason = "Bad landing" },
		{ y = cy + 40, vy = -240, angle = 0, reason = "" }, -- very fast fall: still lands
	} do
		local s = BikeSim.newState(level)
		s.grounded, s.airTicks = false, 10
		s.x, s.y, s.vx, s.vy, s.angle = cx, case.y, 5, case.vy, case.angle
		for _ = 1, 40 do
			BikeSim.step(s, 0, level)
			if s.status ~= "running" or s.curve then
				break
			end
		end
		if case.reason == "" then
			assert(s.curve == 1, `fast fall went through the curve: {s.status} y={s.y}`)
		else
			assert(s.crashReason == case.reason, `expected {case.reason}, got {s.status} {s.crashReason}`)
		end
	end
	print("  solid from behind, crash upside down, no tunnelling: ok")
end

-- Clumsy riders: the axle line never passes through a curve.
do
	local seed = 11
	local function nextNumber(lo: number, hi: number): number
		seed = (seed * 1103515245 + 12345) % 2147483648
		return lo + (hi - lo) * seed / 2147483648
	end
	local level = Track.compile(Level14)
	local jumps = 0
	for _ = 1, 150 do
		local s = BikeSim.newState(level)
		local x = nextNumber(0, Level14.finishX * 0.95)
		local y, angle = Track.restPose(level, x, 0)
		if not y then
			continue
		end
		s.x, s.y, s.angle, s.speed, s.maxX, s.lastGroundY = x, y, angle, nextNumber(30, 90), x, y
		local held = true
		local before: { [number]: { number } } = {}
		local lastX, lastY = s.x, s.y
		while s.status == "running" and s.tick < 900 do
			if nextNumber(0, 1) < 0.06 then
				held = nextNumber(0, 1) < 0.7
			end
			BikeSim.step(s, if held then HOLD else 0, level)
			if s.status ~= "running" then
				break
			end
			-- Settling onto the track may shift the bike by a wheel or so, never more.
			local v = if s.grounded then math.abs(s.speed) else math.sqrt(s.vx ^ 2 + s.vy ^ 2)
			local moved = math.sqrt((s.x - lastX) ^ 2 + (s.y - lastY) ^ 2)
			assert(moved < v / 60 + 3.5, `jumped {moved} studs at x={s.x}`)
			jumps = math.max(jumps, moved - v / 60)
			lastX, lastY = s.x, s.y
			local now: { [number]: { number } } = {}
			for _, i in Track.near(level, "curves", s.x) do
				local sides = {}
				for j = 0, 8 do
					local u = (j / 4 - 1) * H
					local n = Curve.nearest(level.curves[i], s.x + math.cos(s.angle) * u, s.y + math.sin(s.angle) * u)
					sides[j + 1] = if n.past or math.abs(n.side) > 4 then 0 else n.side
					local was = if before[i] then before[i][j + 1] else 0
					assert(not (was > 0.1 and sides[j + 1] < -0.1), `went through curve {i} at x={s.x} y={s.y}`)
				end
				now[i] = sides
			end
			before = now
		end
	end
	print(string.format("  never through a curve (biggest snap %.1f studs): ok", jumps))
end

-- No curve crosses the ground or another curve: that would be an invisible wall.
do
	type Line = { x0: number, y0: number, x1: number, y1: number, group: string }
	local function crosses(a: Line, b: Line): boolean
		local function turn(px: number, py: number, qx: number, qy: number, rx: number, ry: number): number
			return (qx - px) * (ry - py) - (qy - py) * (rx - px)
		end
		return turn(a.x0, a.y0, a.x1, a.y1, b.x0, b.y0) * turn(a.x0, a.y0, a.x1, a.y1, b.x1, b.y1) < -1e-6
			and turn(b.x0, b.y0, b.x1, b.y1, a.x0, a.y0) * turn(b.x0, b.y0, b.x1, b.y1, a.x1, a.y1) < -1e-6
	end
	local function check(id: string, level: Track.CompiledLevel)
		local lines: { Line } = {}
		for _, seg in level.segments do
			table.insert(lines, { x0 = seg.x0, y0 = seg.y0, x1 = seg.x1, y1 = seg.y1, group = "ground" })
		end
		for i, c in level.curves do
			local pts = Curve.sample(c, 2)
			for j = 1, #pts - 1 do
				local p, q = pts[j], pts[j + 1]
				local l: Line = { x0 = p.x, y0 = p.y, x1 = q.x, y1 = q.y, group = `curve {i}` }
				for _, o in lines do
					assert(o.group == l.group or not crosses(l, o), `{id}: {l.group} crosses {o.group} at x={p.x}`)
				end
				table.insert(lines, l)
			end
		end
	end
	for _, id in LevelRegistry.ORDER do
		local level = LevelRegistry.get(id) :: Track.CompiledLevel
		if #level.curves > 0 then
			check(id, level)
		end
	end
	for _, chunk in Infinite.CHUNKS do
		local k = LevelKit.new(0, 0)
		LevelKit.flat(k, 30)
		chunk.build(k)
		local level = Track.compile(LevelKit.build(k, chunk.name, chunk.name, 0))
		if #level.curves > 0 then
			check(chunk.name, level)
		end
	end
	print("  curves don't cross other track: ok")
end

