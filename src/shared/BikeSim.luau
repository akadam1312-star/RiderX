--!strict
-- Deterministic fixed-step bike simulation. Pure Luau, no Roblox APIs.
-- The client runs it for instant feedback; the server runs the same code on the
-- same inputs and its result is the one that counts.
--
-- Input per tick is a number 0..3: bit 0 = holding (accelerate / spin), bit 1 = phase pressed.

local Config = require("./Config")
local Curve = require("./Curve")
local Gadgets = require("./Gadgets")
local Track = require("./Track")
local Types = require("./Types")

type BikeState = Types.BikeState
type SimEvent = Types.SimEvent
type CompiledLevel = Track.CompiledLevel

local BikeSim = {}

local TAU = 2 * math.pi
local Bike = Config.Bike
local P = Config.Physics
local S = Config.Score
local Ph = Config.Phase
local Ci = Config.Circle
local Cu = Config.Curve
local Z = Config.Zone
local Ch = Config.Checkpoint
local Ga = Config.Gadget

local MIN_AIR_TICKS = 4
local LIP_GRAZE = 0.3
-- Points between the wheels checked for an edge or corner coming up, centre first. Fine
-- enough that a turning triangle's tip can't slip up between two of them.
local BETWEEN_WHEELS = {
	0, -0.125, 0.125, -0.25, 0.25, -0.375, 0.375, -0.5, 0.5,
	-0.625, 0.625, -0.75, 0.75, -0.875, 0.875,
}
-- Touching a curve in the air is checked every this many studs of movement, so a fast
-- fall can't jump through it.
local SWEEP = 0.7
local BODY_GAP = 0.45 -- the frame or roof this close to a curve's line has hit it

BikeSim.INPUT_HOLD = 1
BikeSim.INPUT_PHASE = 2
-- Hazard ids in passedSpikes: spike i is i, obstacle j is HAZARD_OBSTACLES + j, spiked
-- rotor j is HAZARD_ROTORS + j, chasing saw j is HAZARD_GADGETS + j. Fixed offsets, so ids stay put when an infinite course
-- grows.
BikeSim.HAZARD_OBSTACLES = 1000000
BikeSim.HAZARD_ROTORS = 2000000
BikeSim.HAZARD_GADGETS = 3000000

local enterLoop: (BikeState, number, CompiledLevel) -> ()
local stepLoop: (BikeState, boolean, number, CompiledLevel) -> ()
local stepCircle: (BikeState, boolean, CompiledLevel) -> ()
local catchCircle: (BikeState, CompiledLevel, { SimEvent }?) -> boolean

local function wrapAngle(a: number): number
	return (a + math.pi) % TAU - math.pi
end
BikeSim.wrapAngle = wrapAngle

local function emit(events: { SimEvent }?, e: SimEvent)
	if events then
		table.insert(events, e)
	end
end

function BikeSim.newState(level: CompiledLevel): BikeState
	local x = level.def.startX
	local y, angle = Track.restPose(level, x, 0)
	assert(y ~= nil, "level start must be on the ground")
	return {
		tick = 0,
		status = "running",
		crashReason = nil,
		x = x,
		y = y,
		vx = 0,
		vy = 0,
		speed = 0,
		angle = angle,
		angVel = 0,
		grounded = true,
		airRotation = 0,
		airTicks = 0,
		jumpFlips = 0,
		chain = 0,
		chainTimer = 0,
		score = 0,
		totalFlips = 0,
		meter = 0,
		phaseTime = 0,
		maxX = x,
		lastGroundY = y,
		loop = nil,
		loopAngle = 0,
		circle = nil,
		circleAngle = 0,
		curve = nil,
		curveS = 0,
		gadget = nil,
		gadgetA = 0,
		ropeLen = 0,
		chases = {},
		usedGivers = {},
		shards = {},
		passedSpikes = {},
		zoneFlips = {},
		crumbled = {},
		down = 0,
		falls = 0,
		fallAt = 0,
		finishTick = nil,
	}
end

function BikeSim.clone(s: BikeState): BikeState
	local c = table.clone(s)
	c.usedGivers = table.clone(s.usedGivers)
	c.shards = table.clone(s.shards)
	c.passedSpikes = table.clone(s.passedSpikes)
	c.zoneFlips = table.clone(s.zoneFlips)
	c.crumbled = table.clone(s.crumbled)
	c.chases = table.clone(s.chases)
	return c
end

-- Flips shown on the counter: banked chain plus flips done in the current jump.
function BikeSim.displayChain(s: BikeState): number
	return s.chain + s.jumpFlips
end

-- Run time in seconds; everything that moves in a level is a function of it.
local function timeOf(s: BikeState): number
	return s.tick * Config.DT
end

local function crash(s: BikeState, reason: string, events: { SimEvent }?)
	s.status = "crashed"
	s.crashReason = reason
	emit(events, { kind = "Crash", reason = reason })
end

local function addSpeed(s: BikeState, amount: number)
	if s.grounded then
		s.speed += amount
	else
		local sp = math.sqrt(s.vx * s.vx + s.vy * s.vy)
		if sp > 1e-3 then
			s.vx += s.vx / sp * amount
			s.vy += s.vy / sp * amount
		else
			s.vx += amount
		end
	end
end

local function limitSpeed(speed: number, cap: number): number
	if speed > cap then
		return math.max(cap, speed - P.overSpeedDecay * Config.DT)
	end
	return speed
end

local function stepGround(s: BikeState, hold: boolean, cap: number, level: CompiledLevel, events: { SimEvent }?)
	local dt = Config.DT
	local slope = s.angle
	local accel = (if hold then P.accel else 0) - P.gravity * math.sin(slope) - P.rollDrag * s.speed
	s.speed = math.max(P.minSpeed, limitSpeed(s.speed + accel * dt, cap))

	local c, sn = math.cos(slope), math.sin(slope)
	local nx = s.x + s.speed * c * dt
	local ballisticY = s.y + s.speed * sn * dt - 0.5 * P.gravity * dt * dt
	local restY, restAngle = Track.restPose(level, nx, slope, timeOf(s), s.crumbled)

	if restY == nil or ballisticY > restY + P.liftoffEpsilon then
		-- The ground falls away faster than gravity can follow: take off.
		s.grounded = false
		s.x = nx
		s.y = ballisticY
		s.vx = s.speed * c
		s.vy = s.speed * sn - P.gravity * dt
		s.angVel = 0
		s.airRotation = 0
		s.airTicks = 0
		s.jumpFlips = 0
		return
	end

	if restY > ballisticY + P.ledgeCatch then
		crash(s, "Hit the edge", events) -- drove into the side of something
		return
	end

	s.x = nx
	s.y = restY
	s.angle = restAngle

	s.chainTimer += dt
	if s.chain > 0 and s.chainTimer > S.chainWindow then
		emit(events, { kind = "ChainEnd", chain = s.chain })
		s.chain = 0
	end
end

local function land(
	s: BikeState,
	level: CompiledLevel,
	slope: number,
	groundY: number,
	wheelY: number,
	events: { SimEvent }?
)
	local diff = wrapAngle(s.angle - slope)
	if math.abs(diff) > S.landTolerance then
		crash(s, "Bad landing", events)
		return
	end

	-- One wheel down but the other against the side of something taller.
	local restY, restAngle = Track.restPose(level, s.x, slope, timeOf(s), s.crumbled)
	local settledY = s.y + groundY + Bike.wheelRadius - wheelY
	if restY and restY > settledY + P.ledgeCatch then
		crash(s, "Hit the edge", events)
		return
	end

	s.grounded = true
	s.speed = s.vx * math.cos(slope) + s.vy * math.sin(slope)
	s.vx, s.vy = 0, 0
	s.angVel = 0

	-- Settle onto the ground the same way stepGround rests the bike, so the next
	-- tick doesn't see a gap and hop.
	if restY then
		s.y = restY
		s.angle = restAngle
	else
		s.y = settledY
		s.angle = slope
	end

	BikeSim.bankLanding(s, diff, events)
end

-- Bank the flips of the jump that just ended in a landing `diff` off the surface.
function BikeSim.bankLanding(s: BikeState, diff: number, events: { SimEvent }?)
	local flips = s.jumpFlips
	local points = 0
	local perfect = false
	if flips > 0 then
		s.chain += flips
		s.totalFlips += flips
		points = S.flipPoints * flips
		perfect = math.abs(diff) <= S.perfectTolerance
		if perfect then
			points *= S.perfectMultiplier
		end
		s.score += points
		s.chainTimer = 0
	end
	s.jumpFlips = 0
	s.airRotation = 0
	emit(events, { kind = "Land", flips = flips, points = points, perfect = perfect })
end

-- Loops: riding round the inside of a circle. The bike's body centre runs on a circle
-- a wheel radius inside the track; gravity slows it on the way up. If the track can't
-- hold it (too slow near the top) it falls off into the air.
local function loopCentre(l: Types.LoopDef): (number, number, number)
	local rr = l.r - Bike.wheelRadius
	return l.x, l.y + l.r, rr
end

function enterLoop(s: BikeState, prevX: number, level: CompiledLevel)
	local loops = level.def.loops
	if not loops or not s.grounded or s.speed <= 0 then
		return
	end
	for _, i in Track.near(level, "loops", s.x) do
		local l = loops[i]
		if prevX < l.x and s.x >= l.x then
			s.loop = i
			s.loopAngle = 0
			local cx, cy, rr = loopCentre(l)
			s.x, s.y, s.angle = cx, cy - rr, 0
			return
		end
	end
end

function stepLoop(s: BikeState, hold: boolean, cap: number, level: CompiledLevel)
	local dt = Config.DT
	local l = (level.def.loops :: { Types.LoopDef })[s.loop :: number]
	local cx, cy, rr = loopCentre(l)
	local a = s.loopAngle
	local accel = (if hold then P.accel else 0) - P.gravity * math.sin(a) - P.rollDrag * s.speed
	s.speed = limitSpeed(s.speed + accel * dt, cap)
	-- Falls off when the track can't push back: v^2 / r + g cos(a) < 0.
	if s.speed <= 0 or s.speed * s.speed / rr + P.gravity * math.cos(a) < 0 then
		s.loop = nil
		s.grounded = false
		s.vx = s.speed * math.cos(a)
		s.vy = s.speed * math.sin(a)
		s.angVel = 0
		s.airRotation = 0
		s.airTicks = 0
		s.jumpFlips = 0
		return
	end
	a += s.speed * dt / rr
	local out = TAU + (l.exit or 0)
	if a >= out then
		-- Out the other side: back on the ground where the loop started, or onto a bow
		-- loop's exit ramp.
		s.loop = nil
		s.loopAngle = 0
		s.x = cx + rr * math.sin(out) + 0.01
		local restY, restAngle = Track.restPose(level, s.x, out - TAU, timeOf(s), s.crumbled)
		s.y = restY or (cy - rr * math.cos(out))
		s.angle = restAngle
		return
	end
	s.loopAngle = a
	s.x = cx + rr * math.sin(a)
	s.y = cy - rr * math.cos(a)
	s.angle = a
	s.chainTimer += dt
end

-- Discs: the body centre rides a circle a wheel radius outside the rim. `speed` is
-- relative to the rim; the disc's own spin carries the bike along on top of that.
function stepCircle(s: BikeState, hold: boolean, level: CompiledLevel)
	local dt = Config.DT
	local c = (level.def.circles :: { Types.CircleDef })[s.circle :: number]
	local rr = c.r + Bike.wheelRadius
	local phi = s.circleAngle
	-- Gravity along the rim: on the left side (phi = pi) it pulls you back down.
	local accel = (if hold then Ci.accel else 0) + P.gravity * math.cos(phi) - P.rollDrag * s.speed
	s.speed = math.clamp(s.speed + accel * dt, -Ci.maxSpeed, Ci.maxSpeed)
	local vAbs = s.speed - c.spin * rr -- forward speed over the world, not the rim
	-- Holding sticks to the rim; let go and only gravity keeps you on.
	if not hold and vAbs * vAbs / rr > P.gravity * math.sin(phi) then
		local cvx, cvy = Track.circleVelocity(c, timeOf(s))
		s.circle = nil
		s.grounded = false
		s.vx = vAbs * math.sin(phi) + cvx
		s.vy = -vAbs * math.cos(phi) + cvy
		s.angVel = 0
		s.airRotation = 0
		s.airTicks = 0
		s.jumpFlips = 0
		return
	end
	phi -= vAbs * dt / rr
	phi = wrapAngle(phi)
	s.circleAngle = phi
	local cx, cy = Track.circlePose(c, timeOf(s))
	s.x = cx + rr * math.cos(phi)
	s.y = cy + rr * math.sin(phi)
	s.angle = wrapAngle(phi - math.pi / 2)
	s.chainTimer += dt
end

-- In the air: touching a disc lands on it if the bike lines up with the rim, and
-- crashes otherwise. Returns true if the bike touched one.
function catchCircle(s: BikeState, level: CompiledLevel, events: { SimEvent }?): boolean
	local circles = level.def.circles
	if not circles then
		return false
	end
	local t = timeOf(s)
	local ca, sa = math.cos(s.angle), math.sin(s.angle)
	for _, i in Track.near(level, "circles", s.x) do
		local c = circles[i]
		local cx, cy = Track.circlePose(c, t)
		local dx, dy = s.x - cx, s.y - cy
		local d = math.sqrt(dx * dx + dy * dy)
		local rr = c.r + Bike.wheelRadius
		local touching = d <= rr
		if not touching then
			-- A wheel or the roof dug into the rim while the body is still clear.
			for _, p in {
				{ s.x - ca * Bike.halfWheelBase, s.y - sa * Bike.halfWheelBase, Bike.wheelRadius * 0.6 },
				{ s.x + ca * Bike.halfWheelBase, s.y + sa * Bike.halfWheelBase, Bike.wheelRadius * 0.6 },
				{ s.x - sa * Bike.headHeight, s.y + ca * Bike.headHeight, 0 },
			} do
				local px, py = p[1] - cx, p[2] - cy
				if px * px + py * py <= (c.r + p[3]) ^ 2 then
					touching = true
					break
				end
			end
		end
		if touching and d > 1e-3 then
			local nx, ny = dx / d, dy / d
			local cvx, cvy = Track.circleVelocity(c, t)
			local rvx, rvy = s.vx - cvx, s.vy - cvy
			-- Just let go of this rim (still moving away from it): not a landing.
			if s.airTicks >= MIN_AIR_TICKS or rvx * nx + rvy * ny < 0 then
				local phi = math.atan2(dy, dx)
				local diff = wrapAngle(s.angle - (phi - math.pi / 2))
				if math.abs(diff) > Ci.landTolerance then
					crash(s, "Bad landing", events)
					return true
				end
				-- The wheels bite and drive on the way the bike faces, keeping the speed it
				-- hit the rim with (so dropping onto a disc's side still carries you up),
				-- and the disc's spin carries you along on top of that.
				local vAbs = math.abs(rvx * math.sin(phi) - rvy * math.cos(phi))
				s.circle = i
				s.circleAngle = phi
				s.grounded = true
				s.speed = math.min(vAbs, Ci.maxSpeed)
				s.vx, s.vy, s.angVel = 0, 0, 0
				s.x = cx + rr * math.cos(phi)
				s.y = cy + rr * math.sin(phi)
				s.angle = wrapAngle(phi - math.pi / 2)
				BikeSim.bankLanding(s, diff, events)
				return true
			end
		end
	end
	return false
end

-- Curves: the bike follows the line by distance along it (see Curve). Gravity slows it
-- going up and pulls it off overhead unless speed or grip (holding) keeps it on.

-- Leave the ground (or a curve) at the current speed and angle.
local function takeOff(s: BikeState)
	s.grounded = false
	s.vx = s.speed * math.cos(s.angle)
	s.vy = s.speed * math.sin(s.angle)
	s.angVel = 0
	s.airRotation = 0
	s.airTicks = 0
	s.jumpFlips = 0
end

local function rideCurve(s: BikeState, level: CompiledLevel, index: number, along: number)
	s.curve = index
	s.curveS = along
	s.x, s.y, s.angle = Curve.pose(level.curves[index], along)
end

-- Riding along the ground onto an end of a curve that joins it.
local function enterCurve(s: BikeState, prevX: number, level: CompiledLevel)
	for _, i in Track.near(level, "curves", s.x) do
		local c = level.curves[i]
		for _, along in { 0, c.length } do
			local x, y, heading = Curve.at(c, along)
			local over = s.x - x
			local crossed = if along == 0 then prevX < x and over >= 0 else prevX > x and over <= 0
			-- Rolling backwards off the ground can leave it a little early.
			if crossed and math.cos(heading) > 0.3 and math.abs(s.y - y) < 2.5 then
				if math.abs(wrapAngle(s.angle - heading)) < 0.6 then
					if not s.grounded then
						s.speed = s.vx * math.cos(heading) + s.vy * math.sin(heading)
						s.vx, s.vy = 0, 0
						s.grounded = true
					end
					rideCurve(s, level, i, along + over / math.cos(heading))
					return
				end
			end
		end
	end
end

local function stepCurve(s: BikeState, hold: boolean, cap: number, level: CompiledLevel)
	local dt = Config.DT
	local c = level.curves[s.curve :: number]
	local _, _, a, k = Curve.at(c, s.curveS)
	local accel = (if hold and s.speed < cap then Cu.accel else 0) - P.gravity * math.sin(a) - P.rollDrag * s.speed
	s.speed = math.max(-cap, limitSpeed(s.speed + accel * dt, cap))

	-- Without grip, it comes off where the track would have to pull and not push.
	local grips = hold and math.abs(s.speed) >= Cu.gripSpeed
	if not grips and s.speed * s.speed * k + P.gravity * math.cos(a) < 0 then
		s.curve = nil
		takeOff(s)
		return
	end

	local along = s.curveS + s.speed * dt
	rideCurve(s, level, s.curve :: number, along)
	if along >= 0 and along <= c.length then
		s.chainTimer += dt
		return
	end
	-- Off an end: onto the ground there, or into the air once the last wheel is off.
	local restY, restAngle = Track.restPose(level, s.x, wrapAngle(s.angle), timeOf(s), s.crumbled)
	if restY and math.abs(restY - s.y) < 1 and math.abs(wrapAngle(restAngle - s.angle)) < 0.5 then
		s.curve = nil
		s.y, s.angle = restY, restAngle
	elseif along < -Bike.halfWheelBase or along > c.length + Bike.halfWheelBase then
		s.curve = nil
		takeOff(s)
	end
end

-- The frame or roof is on a curve's line (either side of it).
local function bodyHitsCurve(c: Curve.CompiledCurve, x: number, y: number, angle: number): boolean
	for _, up in { 0, Bike.headHeight } do
		local n = Curve.nearest(c, x - math.sin(angle) * up, y + math.cos(angle) * up)
		if not n.past and math.abs(n.side) < BODY_GAP then
			return true
		end
	end
	return false
end

-- Riding along the ground (or one curve) into the side of another curve.
local function runsIntoCurve(s: BikeState, level: CompiledLevel): boolean
	for _, i in Track.near(level, "curves", s.x) do
		if i ~= s.curve and bodyHitsCurve(level.curves[i], s.x, s.y, s.angle) then
			return true
		end
	end
	return false
end

-- Wheels met curve `index` at distance `along`: land on it, or crash if they met the
-- back of it or the bike isn't lined up.
local function touchCurve(
	s: BikeState,
	level: CompiledLevel,
	index: number,
	along: number,
	behind: boolean,
	events: { SimEvent }?
)
	local _, _, heading = Curve.at(level.curves[index], along)
	local diff = wrapAngle(s.angle - heading)
	if behind then
		crash(s, "Hit the edge", events)
	elseif math.abs(diff) > Cu.landTolerance then
		crash(s, "Bad landing", events)
	else
		s.grounded = true
		s.speed = s.vx * math.cos(heading) + s.vy * math.sin(heading)
		s.vx, s.vy, s.angVel = 0, 0, 0
		rideCurve(s, level, index, along)
		BikeSim.bankLanding(s, diff, events)
	end
end

-- In the air, having moved from (x0, y0, a0) to where `s` is now: touching a curve's
-- rideable side with the wheels lands on it, anything else is a crash. Returns true if
-- the bike touched one.
local function catchCurve(
	s: BikeState,
	level: CompiledLevel,
	x0: number,
	y0: number,
	a0: number,
	events: { SimEvent }?
): boolean
	local near = Track.near(level, "curves", s.x)
	if #near == 0 then
		return false
	end
	local reach = Bike.halfWheelBase + Bike.wheelRadius + 1
	local moved = math.sqrt((s.x - x0) ^ 2 + (s.y - y0) ^ 2) + math.abs(s.angle - a0) * Bike.halfWheelBase
	local steps = math.max(1, math.ceil(moved / SWEEP))
	local x1, y1, a1 = s.x, s.y, s.angle
	for _, i in near do
		local c = level.curves[i]
		if x1 < c.minX - reach or x1 > c.maxX + reach or y1 < c.minY - reach or y1 > c.maxY + reach then
			continue
		end
		for j = 1, steps do
			local f = j / steps
			local x, y, a = x0 + (x1 - x0) * f, y0 + (y1 - y0) * f, a0 + (a1 - a0) * f
			local hx, hy = math.cos(a) * Bike.halfWheelBase, math.sin(a) * Bike.halfWheelBase
			local body = Curve.nearest(c, x, y)
			local _, _, heading = Curve.at(c, body.s)
			local toward = s.vx * math.sin(heading) - s.vy * math.cos(heading)
			for _, side in { -1, 1 } do
				local w = Curve.nearest(c, x + hx * side, y + hy * side)
				if w.past or w.side >= Bike.wheelRadius or w.side <= -BODY_GAP then
					continue
				end
				-- Peeling away from it, or only just off its end: not a landing.
				local graze = if s.airTicks < MIN_AIR_TICKS or toward <= 0 then LIP_GRAZE else 0
				if w.side > Bike.wheelRadius - graze then
					continue
				end
				s.x, s.y, s.angle = x, y, a
				touchCurve(s, level, i, body.s, w.side < 0 or body.side < -1, events)
				return true
			end
			-- Came down across the end of it, between the wheels: get up onto it.
			if not body.past and math.abs(body.side) < BODY_GAP and toward > 0 then
				s.x, s.y, s.angle = x, y, a
				touchCurve(s, level, i, body.s, false, events)
				return true
			end
			if bodyHitsCurve(c, x, y, a) then
				s.x, s.y, s.angle = x, y, a
				crash(s, if body.side < 0 then "Hit the edge" else "Bad landing", events)
				return true
			end
		end
	end
	return false
end

-- Flips zone `i` has already counted this run.
local function zoneCount(s: BikeState, i: number): number
	local n = 0
	for _, z in s.zoneFlips do
		if z == i then
			n += 1
		end
	end
	return n
end
BikeSim.zoneCount = zoneCount

local function zoneAllowance(z: Types.ZoneDef): number
	return z.flips or Z.maxFlips
end

-- Gadgets (see shared/Gadgets).

-- Coming down on a trampoline: the jump is banked like a landing, and up you go again.
-- Returns true if the bike touched one.
local function bounce(s: BikeState, level: CompiledLevel, fromY: number, fromAngle: number, events: { SimEvent }?): boolean
	local gadgets = level.def.gadgets
	if not gadgets or s.vy >= 0 then
		return false
	end
	local reach = Bike.halfWheelBase
	for _, i in Track.near(level, "gadgets", s.x) do
		local g = gadgets[i]
		if g.kind == "bouncer" and s.x > g.x0 - reach and s.x < g.x1 + reach then
			local low = s.y - math.abs(math.sin(s.angle)) * reach - Bike.wheelRadius
			local was = fromY - math.abs(math.sin(fromAngle)) * reach - Bike.wheelRadius
			if low <= g.y and was >= g.y - P.ledgeCatch then
				local diff = wrapAngle(s.angle)
				if math.abs(diff) > S.landTolerance then
					crash(s, "Bad landing", events)
					return true
				end
				BikeSim.bankLanding(s, diff, events)
				s.y = g.y + Bike.wheelRadius
				s.vx, s.vy = g.forward, g.power
				s.angle, s.angVel, s.airTicks = 0, 0, 0
				s.lastGroundY = s.y
				emit(events, { kind = "Gadget", index = i, what = "bounce" })
				return true
			end
		end
	end
	return false
end

-- Into the hands of a cannon or a rope: the jump so far is banked.
local function hangOn(s: BikeState, index: number, events: { SimEvent }?)
	if not s.grounded then
		BikeSim.bankLanding(s, math.pi, events)
	end
	s.gadget = index
	s.gadgetA = 0
	s.grounded = true
	s.vx, s.vy, s.angVel = 0, 0, 0
	emit(events, { kind = "Gadget", index = index, what = "enter" })
end

-- Whatever a cannon, rope, boost strip, portal or chase does to a bike that gets to it.
local function meetGadgets(s: BikeState, hold: boolean, prevX: number, level: CompiledLevel, events: { SimEvent }?)
	local gadgets = level.def.gadgets
	if not gadgets then
		return
	end
	for _, i in Track.near(level, "gadgets", s.x) do
		local g = gadgets[i]
		if g.kind == "cannon" then
			local dx, dy = s.x - g.x, s.y - g.y
			if dx * dx + dy * dy <= Ga.cannonCatch ^ 2 and (s.grounded or s.airTicks >= Ga.rearmTicks) then
				hangOn(s, i, events)
				s.loop, s.circle, s.curve = nil, nil, nil
				s.speed = 0
				s.x, s.y, s.angle = g.x, g.y, Gadgets.aim(g, timeOf(s))
				return
			end
		elseif g.kind == "rope" then
			if hold and not s.grounded and s.airTicks >= Ga.ropeTicks and Gadgets.canGrab(g, s.x, s.y, s.vx) then
				local a = math.atan2(s.x - g.x, g.y - s.y)
				local fast = math.sqrt(s.vx * s.vx + s.vy * s.vy)
				local along = s.vx * math.cos(a) + s.vy * math.sin(a)
				hangOn(s, i, events)
				s.speed = math.min(math.max(along, fast * Ga.ropeKeep), Ga.ropeMaxSpeed)
				s.gadgetA = a
				s.ropeLen = math.sqrt((s.x - g.x) ^ 2 + (s.y - g.y) ^ 2)
				s.angle = a
				return
			end
		elseif g.kind == "booster" then
			if s.grounded and s.speed > 0 and s.x >= g.x0 and s.x <= g.x1 and math.abs(s.y - g.y) < 4 then
				if s.speed < g.speed then
					s.speed = math.min(g.speed, s.speed + Ga.boostAccel * Config.DT)
				end
				if prevX < g.x0 then
					emit(events, { kind = "Gadget", index = i, what = "boost" })
				end
			end
		elseif g.kind == "portal" then
			local dx, dy = s.x - g.x, s.y - g.y
			if dx * dx + dy * dy <= g.r * g.r then
				local fast = if s.grounded then math.abs(s.speed) else math.sqrt(s.vx * s.vx + s.vy * s.vy)
				if not s.grounded then
					BikeSim.bankLanding(s, math.pi, events)
				end
				s.loop, s.circle, s.curve = nil, nil, nil
				s.x, s.y, s.angle = g.toX, g.toY, g.angle
				s.speed = math.max(fast, g.least)
				takeOff(s)
				s.lastGroundY = s.y
				emit(events, { kind = "Gadget", index = i, what = "portal" })
				return
			end
		elseif g.kind == "chaser" then
			if prevX < g.x and s.x >= g.x and not Gadgets.chaseStart(s.chases, i) then
				table.insert(s.chases, i)
				table.insert(s.chases, s.tick)
				emit(events, { kind = "Gadget", index = i, what = "chase" })
			end
		end
	end
end

-- In a cannon or on a rope.
local function stepHeld(s: BikeState, hold: boolean, level: CompiledLevel, events: { SimEvent }?)
	local index = s.gadget :: number
	local g = (level.def.gadgets :: { Types.GadgetDef })[index]
	if g.kind == "cannon" then
		s.angle = Gadgets.aim(g, timeOf(s))
		if hold then
			s.gadgetA += 1
		elseif s.gadgetA >= Ga.cannonHold then
			s.gadget = nil
			s.speed = g.power
			takeOff(s)
			emit(events, { kind = "Gadget", index = index, what = "fire" })
		else
			s.gadgetA = 0 -- only just got in, or not holding yet: stay put
		end
	elseif g.kind == "rope" then
		local dt = Config.DT
		s.speed -= P.gravity * math.sin(s.gadgetA) * dt
		s.gadgetA = wrapAngle(s.gadgetA + s.speed * dt / s.ropeLen)
		s.x, s.y = Gadgets.swingPose(g, s.ropeLen, s.gadgetA)
		s.angle = s.gadgetA
		-- Swinging into the road puts you down on it.
		local ground = Track.heightAt(level, s.x, timeOf(s), s.crumbled)
		local down = ground ~= nil and s.y - Bike.wheelRadius < ground and s.y > ground - 4
		if not hold or down then
			s.gadget = nil
			takeOff(s)
			emit(events, { kind = "Gadget", index = index, what = "fire" })
		end
	end
end

local function stepAir(s: BikeState, hold: boolean, level: CompiledLevel, events: { SimEvent }?)
	local dt = Config.DT
	local fromX, fromY, fromAngle = s.x, s.y, s.angle
	if hold then
		s.angVel = math.min(s.angVel + P.spinAccel * dt, P.spinMax)
	else
		s.angVel *= math.exp(-P.spinDamping * dt)
	end

	-- Anti-gravity zone: lighter (or upside-down) gravity, always drifting forward so you
	-- can't hang in one, and a cap on how many flips it counts.
	local zi = Track.zoneAt(level, s.x, s.y)
	local zone = if zi then (level.def.zones :: { Types.ZoneDef })[zi] else nil
	local counting = true
	if zone and zi then
		s.vy -= P.gravity * zone.gravity * dt
		if zone.gravity < 0 then
			s.vy = math.min(s.vy, Z.maxRise)
		end
		if s.vx < Z.minDrift then
			s.vx = math.min(Z.minDrift, s.vx + Z.driftAccel * dt)
		end
		counting = zoneCount(s, zi) < zoneAllowance(zone)
	else
		s.vy -= P.gravity * dt
	end
	s.x += s.vx * dt
	s.y += s.vy * dt
	s.angle += s.angVel * dt
	-- Once a zone's flips are used up, spinning inside it doesn't add to the flip count
	-- (it picks up again where it left off once you're out).
	if counting then
		s.airRotation += s.angVel * dt
	end
	s.airTicks += 1

	local completed = math.floor((math.abs(s.airRotation) + S.flipGrace) / TAU)
	while s.jumpFlips < completed do
		s.jumpFlips += 1
		emit(events, { kind = "Flip", count = s.chain + s.jumpFlips })
		if zone and zi then
			table.insert(s.zoneFlips, zi)
			if zoneCount(s, zi) >= zoneAllowance(zone) then
				emit(events, { kind = "ZoneFull", index = zi })
			end
		end
	end

	local ca, sa = math.cos(s.angle), math.sin(s.angle)

	if catchCurve(s, level, fromX, fromY, fromAngle, events) then
		return
	end
	if bounce(s, level, fromY, fromAngle, events) then
		return
	end

	-- Head hitting the ground is always a crash.
	local headX = s.x - sa * Bike.headHeight
	local headY = s.y + ca * Bike.headHeight
	local headGround = Track.heightAt(level, headX, timeOf(s), s.crumbled)
	if headGround and headY <= headGround and headY >= headGround - 4 then
		crash(s, "Bad landing", events)
		return
	end

	if catchCircle(s, level, events) then
		return
	end

	-- Just left a lip: the rear wheel may still graze it, but not sink into it.
	local graze = if s.airTicks < MIN_AIR_TICKS then LIP_GRAZE else 0

	local hx, hy = ca * Bike.halfWheelBase, sa * Bike.halfWheelBase
	-- Check the lower wheel first so a slanted landing uses the wheel that touched.
	local wheels = if hy >= 0 then { -1, 1 } else { 1, -1 }
	for _, side in wheels do
		local wx = s.x + hx * side
		local wy = s.y + hy * side
		local g = Track.heightAt(level, wx, timeOf(s), s.crumbled)
		local depth = if g then g - (wy - Bike.wheelRadius) else -1
		if g and depth >= graze and depth <= 4 then
			if depth > P.ledgeCatch then
				-- Deep under the surface: fine if it came down through the top this tick
				-- (a fast fall), otherwise it ran into the side or underneath of it.
				local px = fromX + math.cos(fromAngle) * Bike.halfWheelBase * side
				local py = fromY + math.sin(fromAngle) * Bike.halfWheelBase * side
				local was = Track.heightAt(level, px, timeOf(s) - dt, s.crumbled)
				if was == nil or py - Bike.wheelRadius < was - P.ledgeCatch then
					crash(s, "Hit the edge", events)
					return
				end
			end
			local slope = Track.slopeAt(level, wx, timeOf(s), s.crumbled)
			land(s, level, slope or 0, g, wy, events)
			return
		end
	end

	-- Both wheels clear, but the edge or corner of something came up between them.
	for _, u in BETWEEN_WHEELS do
		local bx, by = s.x + hx * u, s.y + hy * u
		local g = Track.heightAt(level, bx, timeOf(s), s.crumbled)
		if g and by <= g - graze and by >= g - 4 then
			if by < g - P.ledgeCatch then
				crash(s, "Hit the edge", events)
			else
				land(s, level, Track.slopeAt(level, bx, timeOf(s), s.crumbled) or 0, g, by, events)
			end
			return
		end
	end
end

local function circleHitsSpike(cx: number, cy: number, r: number, sp: Types.SpikeDef): boolean
	-- Spikes are triangles; a slightly shrunken box is close enough and forgiving.
	local halfW = sp.w * 0.35
	local minX, maxX = sp.x - halfW, sp.x + halfW
	local minY, maxY = sp.y, sp.y + sp.h * 0.85
	local nx = math.clamp(cx, minX, maxX)
	local ny = math.clamp(cy, minY, maxY)
	local dx, dy = cx - nx, cy - ny
	return dx * dx + dy * dy <= r * r
end

local function touchesSpike(s: BikeState, sp: Types.SpikeDef): boolean
	local ca, sa = math.cos(s.angle), math.sin(s.angle)
	local hx, hy = ca * Bike.halfWheelBase, sa * Bike.halfWheelBase
	return circleHitsSpike(s.x - hx, s.y - hy, Bike.wheelRadius, sp)
		or circleHitsSpike(s.x + hx, s.y + hy, Bike.wheelRadius, sp)
		or circleHitsSpike(s.x, s.y, Bike.bodyRadius, sp)
end

local function circleHitsObstacle(px: number, py: number, r: number, o: Types.ObstacleDef, t: number): boolean
	local cx, cy, angle = Track.obstaclePose(o, t)
	local dx, dy = px - cx, py - cy
	if o.kind == "saw" then
		local reach = r + o.hx
		return dx * dx + dy * dy <= reach * reach
	end
	-- Into the box's own frame, then circle vs. rectangle.
	local c, sn = math.cos(-angle), math.sin(-angle)
	local lx = dx * c - dy * sn
	local ly = dx * sn + dy * c
	local nx = lx - math.clamp(lx, -o.hx, o.hx)
	local ny = ly - math.clamp(ly, -o.hy, o.hy)
	return nx * nx + ny * ny <= r * r
end

local function touchesObstacle(s: BikeState, o: Types.ObstacleDef, t: number): boolean
	local ca, sa = math.cos(s.angle), math.sin(s.angle)
	local hx, hy = ca * Bike.halfWheelBase, sa * Bike.halfWheelBase
	return circleHitsObstacle(s.x - hx, s.y - hy, Bike.wheelRadius, o, t)
		or circleHitsObstacle(s.x + hx, s.y + hy, Bike.wheelRadius, o, t)
		or circleHitsObstacle(s.x, s.y, Bike.bodyRadius, o, t)
end

-- Circle against a (convex) rotor outline: inside it, or within r of an edge.
local function circleHitsRotor(px: number, py: number, rad: number, r: Types.RotorDef, t: number): boolean
	local pts = Track.rotorCorners(r, t)
	local inside = true
	for i = 1, #pts do
		local a, b = pts[i], pts[i % #pts + 1]
		local ex, ey = b.x - a.x, b.y - a.y
		local wx, wy = px - a.x, py - a.y
		if ex * wy - ey * wx < 0 then
			inside = false
		end
		local u = math.clamp((wx * ex + wy * ey) / (ex * ex + ey * ey), 0, 1)
		local dx, dy = wx - ex * u, wy - ey * u
		if dx * dx + dy * dy <= rad * rad then
			return true
		end
	end
	return inside
end

local function touchesRotor(s: BikeState, r: Types.RotorDef, t: number): boolean
	local ca, sa = math.cos(s.angle), math.sin(s.angle)
	local hx, hy = ca * Bike.halfWheelBase, sa * Bike.halfWheelBase
	return circleHitsRotor(s.x - hx, s.y - hy, Bike.wheelRadius, r, t)
		or circleHitsRotor(s.x + hx, s.y + hy, Bike.wheelRadius, r, t)
		or circleHitsRotor(s.x, s.y, Bike.bodyRadius, r, t)
end

-- In the air: a turning square is solid all the way through, not just along its top. True
-- if a wheel dug well into one, or the frame is inside it.
local function insideRotor(s: BikeState, level: CompiledLevel): boolean
	local rotors = level.def.rotors
	if not rotors then
		return false
	end
	local t = timeOf(s)
	local hx, hy = math.cos(s.angle) * Bike.halfWheelBase, math.sin(s.angle) * Bike.halfWheelBase
	for _, i in Track.near(level, "rotors", s.x) do
		local r = rotors[i]
		if not r.spiked then
			for u = -1, 1, 0.5 do
				local rad = if math.abs(u) == 1 then Bike.wheelRadius * 0.5 else 0
				if circleHitsRotor(s.x + hx * u, s.y + hy * u, rad, r, t) then
					return true
				end
			end
		end
	end
	return false
end

-- Passing a hazard while phasing gives a boost (once per hazard); touching one otherwise ends the run.
-- Returns false if the run ended.
local function hitHazard(s: BikeState, index: number, reason: string, events: { SimEvent }?): boolean
	if s.phaseTime > 0 then
		if not table.find(s.passedSpikes, index) then
			table.insert(s.passedSpikes, index)
			addSpeed(s, Ph.spikeBoost)
			emit(events, { kind = "SpikePass", index = index })
		end
		return true
	end
	crash(s, reason, events)
	return false
end

-- Saws that have set off after you.
local function runFromSaws(s: BikeState, level: CompiledLevel, events: { SimEvent }?)
	for j = 1, #s.chases, 2 do
		local index = s.chases[j]
		local g = (level.def.gadgets :: { Types.GadgetDef })[index]
		if g.kind == "chaser" then
			local x, y = Gadgets.chaserPose(level, g, (s.tick - s.chases[j + 1]) * Config.DT)
			if x and (s.x - x) ^ 2 + (s.y - y) ^ 2 <= (g.r + Bike.bodyRadius) ^ 2 then
				if not hitHazard(s, BikeSim.HAZARD_GADGETS + index, "Sawed", events) then
					return
				end
			end
		end
	end
end

-- Crumbling planks: forget the ones that have grown back, then start the clock on any
-- plank a wheel is resting on.
local function stepCrumbles(s: BikeState, level: CompiledLevel)
	local list = s.crumbled
	local j = 1
	while j < #list do
		if s.tick - list[j + 1] >= Track.CRUMBLE_BACK then
			table.remove(list, j + 1)
			table.remove(list, j)
		else
			j += 2
		end
	end
	local crumbles = level.def.crumbles
	if not crumbles or not s.grounded or s.loop or s.circle or s.gadget then
		return
	end
	local ca, sa = math.cos(s.angle), math.sin(s.angle)
	for side = -1, 1, 2 do
		local wx = s.x + ca * Bike.halfWheelBase * side
		local wy = s.y + sa * Bike.halfWheelBase * side - Bike.wheelRadius
		for _, i in Track.near(level, "crumbles", wx) do
			local c = crumbles[i]
			if
				wx >= c.x0
				and wx <= c.x1
				and math.abs(Track.crumbleY(c, wx) - wy) < 0.75
				and not Track.crumbleTouch(list, i)
			then
				table.insert(list, i)
				table.insert(list, s.tick)
			end
		end
	end
end

-- Checkpoints (LevelDef.checkpoints, only the tutorial): a crash doesn't end the run there.
-- The bike lies still for a moment, then stands at the last checkpoint it got to.

-- The last checkpoint reached, 0 for the start.
local function checkpointOf(s: BikeState, checkpoints: { number }): number
	local at = 0
	for i, x in checkpoints do
		if s.maxX >= x then
			at = i
		end
	end
	return at
end

-- The run just ended in a crash: lie down instead. Someone who keeps crashing at the same
-- place has their next bad landing set right for them, so nobody is stuck for good.
local function fall(s: BikeState, level: CompiledLevel, checkpoints: { number }, events: { SimEvent }?)
	s.status = "running"
	local at = checkpointOf(s, checkpoints)
	if at ~= s.fallAt then
		s.fallAt, s.falls = at, 0
	end
	local restY, restAngle = Track.restPose(level, s.x, 0, timeOf(s), s.crumbled)
	if s.crashReason == "Bad landing" and s.falls >= Ch.helpAfter and restY then
		if events then
			table.remove(events) -- the crash
		end
		s.crashReason = nil
		s.grounded = true
		s.speed = math.max(s.vx, 0)
		s.vx, s.vy, s.angVel = 0, 0, 0
		s.y, s.angle = restY, restAngle
		s.jumpFlips, s.airRotation = 0, 0
		emit(events, { kind = "Land", flips = 0, points = 0, perfect = false })
		return
	end
	s.falls += 1
	s.down = Ch.downTicks
end

local function backToCheckpoint(s: BikeState, level: CompiledLevel, checkpoints: { number }, events: { SimEvent }?)
	local x = checkpoints[s.fallAt] or level.def.startX
	local y, angle = Track.restPose(level, x, 0, timeOf(s), s.crumbled)
	assert(y ~= nil, "a checkpoint must be on the ground")
	s.x, s.y, s.angle = x, y, angle
	s.vx, s.vy, s.speed, s.angVel = 0, 0, 0, 0
	s.grounded = true
	s.airRotation, s.airTicks, s.jumpFlips = 0, 0, 0
	s.chain, s.chainTimer = 0, 0
	s.phaseTime = 0
	s.crashReason = nil
	s.lastGroundY = y
	s.loop, s.circle, s.curve, s.gadget = nil, nil, nil, nil
	table.clear(s.chases)
	-- What lies ahead is as it was.
	for i = #s.usedGivers, 1, -1 do
		if level.def.givers[s.usedGivers[i]].x > x then
			table.remove(s.usedGivers, i)
		end
	end
	emit(events, { kind = "Back" })
end

-- Riding on would cross the end of a cue (LevelDef.cues) without phasing: the bike hangs
-- there until you press phase.
function BikeSim.isWaiting(s: BikeState, def: Types.LevelDef): boolean
	if not def.cues or s.status ~= "running" or s.down > 0 or not s.grounded or s.phaseTime > 0 then
		return false
	end
	for _, c in def.cues do
		if s.x < c.x1 and s.x + s.speed * math.cos(s.angle) * Config.DT >= c.x1 then
			return true
		end
	end
	return false
end

-- Crossing the end of a cue: enough phase and speed to get past what comes after it,
-- however early it was pressed and however slowly you came.
local function leaveCue(s: BikeState, prevX: number, def: Types.LevelDef)
	for _, c in def.cues or {} do
		if prevX < c.x1 and s.x >= c.x1 and s.phaseTime > 0 then
			s.phaseTime = math.max(s.phaseTime, Ch.cuePhase)
			s.speed = math.max(s.speed, Ch.cueSpeed)
		end
	end
end

local advance: (BikeState, number, CompiledLevel, { SimEvent }?) -> ()

-- Advance one fixed tick. Mutates `s`. Appends to `events` when given.
function BikeSim.step(s: BikeState, input: number, level: CompiledLevel, events: { SimEvent }?)
	if s.status ~= "running" then
		return
	end
	s.tick += 1
	local checkpoints = level.def.checkpoints
	if s.down > 0 and checkpoints then
		s.down -= 1
		if s.down == 0 then
			backToCheckpoint(s, level, checkpoints, events)
		end
		return
	end
	advance(s, input, level, events)
	if checkpoints and s.status == "crashed" then
		fall(s, level, checkpoints, events)
	end
end

function advance(s: BikeState, input: number, level: CompiledLevel, events: { SimEvent }?)
	local hold = bit32.btest(input, BikeSim.INPUT_HOLD)
	local phasePressed = bit32.btest(input, BikeSim.INPUT_PHASE)

	local waiting = BikeSim.isWaiting(s, level.def)
	if waiting then
		s.meter = 1
		if not phasePressed then
			return
		end
	end

	if phasePressed and s.phaseTime <= 0 and s.meter >= 1 then
		s.meter = 0
		s.phaseTime = Ph.duration
		addSpeed(s, Ph.boost)
		emit(events, { kind = "PhaseStart" })
	end
	local phasing = s.phaseTime > 0
	local cap = if phasing then P.phaseMaxSpeed else P.maxSpeed

	local prevX = s.x
	if s.gadget then
		stepHeld(s, hold, level, events)
	elseif s.loop then
		stepLoop(s, hold, cap, level)
	elseif s.circle then
		stepCircle(s, hold, level)
	elseif s.curve then
		stepCurve(s, hold, cap, level)
	elseif s.grounded then
		stepGround(s, hold, cap, level, events)
		if s.status == "running" then
			leaveCue(s, prevX, level.def)
			enterLoop(s, prevX, level)
			enterCurve(s, prevX, level)
		end
	else
		stepAir(s, hold, level, events)
		if s.status == "running" and not s.grounded and insideRotor(s, level) then
			crash(s, "Hit the edge", events)
		end
	end
	if s.status == "running" and s.grounded and not s.gadget and runsIntoCurve(s, level) then
		crash(s, "Hit the edge", events)
	end
	if s.status == "running" and not s.gadget then
		meetGadgets(s, hold, prevX, level, events)
	end
	if s.status ~= "running" then
		return
	end
	stepCrumbles(s, level)

	-- Phase meter fills with forward progress, not while phasing.
	if s.x > s.maxX then
		if not phasing then
			s.meter = math.min(1, s.meter + (s.x - s.maxX) / Ph.fillDistance)
		end
		s.maxX = s.x
	end
	if phasing then
		s.phaseTime -= Config.DT
		if s.phaseTime <= 0 then
			s.phaseTime = 0
			emit(events, { kind = "PhaseEnd" })
		end
	end

	local def = level.def
	local r2 = Ph.giverRadius * Ph.giverRadius
	for _, i in Track.near(level, "givers", s.x) do
		local g = def.givers[i]
		local dx, dy = s.x - g.x, s.y - g.y
		if dx * dx + dy * dy <= r2 and not table.find(s.usedGivers, i) then
			table.insert(s.usedGivers, i)
			s.meter = 1
			emit(events, { kind = "PhaseRefill", index = i })
		end
	end
	local shardDefs = def.shards
	for _, i in if shardDefs then Track.near(level, "shards", s.x) else {} do
		local sh = (shardDefs :: { Types.Vec2 })[i]
		local dx, dy = s.x - sh.x, s.y - sh.y
		if dx * dx + dy * dy <= Config.Shards.pickupRadius ^ 2 and not table.find(s.shards, i) then
			table.insert(s.shards, i)
			emit(events, { kind = "ShardPickup", index = i })
		end
	end

	for _, i in Track.near(level, "spikes", s.x) do
		local sp = def.spikes[i]
		if math.abs(sp.x - s.x) < sp.w + 4 and touchesSpike(s, sp) then
			if not hitHazard(s, i, "Spiked", events) then
				return
			end
		end
	end
	local obstacles = def.obstacles
	if obstacles then
		local t = timeOf(s)
		local base = BikeSim.HAZARD_OBSTACLES
		for _, j in Track.near(level, "obstacles", s.x) do
			local o = obstacles[j]
			local m = o.motion
			local reach = math.max(o.hx, o.hy) * 1.5
				+ 4
				+ (if m then math.abs(m.dx) else 0)
				+ (if o.orbit then o.orbit.r else 0)
			if math.abs(o.x - s.x) < reach and touchesObstacle(s, o, t) then
				if not hitHazard(s, base + j, if o.kind == "saw" then "Sawed" else "Spiked", events) then
					return
				end
			end
		end
	end

	local rotors = def.rotors
	if rotors then
		local t = timeOf(s)
		local base = BikeSim.HAZARD_ROTORS
		for _, j in Track.near(level, "rotors", s.x) do
			local r = rotors[j]
			local m = r.motion
			if r.spiked and math.abs(r.x - s.x) < r.radius + 4 + (if m then math.abs(m.dx) else 0) then
				if touchesRotor(s, r, t) and not hitHazard(s, base + j, "Spiked", events) then
					return
				end
			end
		end
	end

	runFromSaws(s, level, events)
	if s.status ~= "running" then
		return
	end

	local pits = def.pits
	for _, pi in if pits then Track.near(level, "pits", s.x) else {} do
		local pit = (pits :: { { x0: number, x1: number, y: number } })[pi]
		if s.x > pit.x0 and s.x < pit.x1 and s.y < pit.y then
			crash(s, "Spiked", events)
			return
		end
	end

	if s.grounded then
		s.lastGroundY = s.y
	end
	if s.y < def.killY or (def.fallDepth ~= nil and s.y < s.lastGroundY - def.fallDepth) then
		crash(s, "Fell", events)
		return
	end

	if s.x >= def.finishX then
		s.status = "finished"
		s.finishTick = s.tick
		emit(events, { kind = "Finish", ticks = s.tick })
	end
end

-- True when two states differ enough that the client should rewind to the server's.
function BikeSim.diverged(a: BikeState, b: BikeState): boolean
	return a.status ~= b.status
		or a.down ~= b.down
		or a.falls ~= b.falls
		or a.grounded ~= b.grounded
		or a.score ~= b.score
		or a.chain ~= b.chain
		or a.jumpFlips ~= b.jumpFlips
		or #a.usedGivers ~= #b.usedGivers
		or #a.shards ~= #b.shards
		or #a.zoneFlips ~= #b.zoneFlips
		or #a.crumbled ~= #b.crumbled
		or a.loop ~= b.loop
		or a.circle ~= b.circle
		or a.curve ~= b.curve
		or a.gadget ~= b.gadget
		or #a.chases ~= #b.chases
		or math.abs(a.x - b.x) > 0.05
		or math.abs(a.y - b.y) > 0.05
		or math.abs(a.angle - b.angle) > 0.01
		or math.abs(a.meter - b.meter) > 0.005
		or math.abs(a.phaseTime - b.phaseTime) > 0.02
end

return BikeSim
