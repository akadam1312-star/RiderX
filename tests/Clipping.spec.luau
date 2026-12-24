--!strict
-- The bike must never end up inside a moving bar, a turning square or any other ground.
-- Clumsy random riders are dropped all over every level and the line between the bike's
-- axles is compared with the ground on every tick.

local BikeSim = require("../src/shared/BikeSim")
local Config = require("../src/shared/Config")
local Infinite = require("../src/shared/Infinite")
local LevelKit = require("../src/shared/LevelKit")
local LevelRegistry = require("../src/shared/LevelRegistry")
local Track = require("../src/shared/Track")
local Types = require("../src/shared/Types")

print("Clipping")

local HOLD, PHASE = BikeSim.INPUT_HOLD, BikeSim.INPUT_PHASE
local H = Config.Bike.halfWheelBase

-- A wheel may brush the lip it just left by this much. Deeper than UNDER the bike is
-- below the line altogether (falling past a ledge), not in it.
local GRAZE = 0.5
local UNDER = 2.9
-- Sharp corners can poke this far past the points checked under a resting bike.
local RESTING = 0.2

-- How far the axle line is under the surface.
local function depthInside(level: Track.CompiledLevel, s: Types.BikeState): number
	local worst = 0
	for u = -1, 1, 0.1 do
		local g = Track.heightAt(level, s.x + math.cos(s.angle) * H * u, s.tick * Config.DT, s.crumbled)
		local d = if g then g - (s.y + math.sin(s.angle) * H * u) else 0
		if d < UNDER or s.grounded then
			worst = math.max(worst, d)
		end
	end
	return worst
end

-- Tiny LCG, so runs are the same every time.
local seed = 7
local function nextNumber(lo: number, hi: number): number
	seed = (seed * 1103515245 + 12345) % 2147483648
	return lo + (hi - lo) * seed / 2147483648
end

local function dropIn(level: Track.CompiledLevel, x: number, tick: number, speed: number): Types.BikeState?
	local s = BikeSim.newState(level)
	local t = tick * Config.DT
	-- Not with a wheel hanging off a lip: a bike set down there level, on the end of a
	-- steep kicker, starts half inside it, which no real ride does.
	if not Track.heightAt(level, x - H, t) or not Track.heightAt(level, x + H, t) then
		return nil
	end
	local y, angle = Track.restPose(level, x, 0, t)
	if not y then
		return nil
	end
	s.x, s.y, s.angle, s.tick, s.speed = x, y, angle, tick, speed
	s.maxX, s.lastGroundY = x, y
	return s
end

local function rideAll(name: string, level: Track.CompiledLevel, runs: number)
	-- Each course gets its own fixed sequence, so adding a level doesn't reshuffle the
	-- riders on every course after it.
	seed = 7
	for i = 1, #name do
		seed = (seed * 31 + string.byte(name, i)) % 2147483648
	end
	for _ = 1, runs do
		local cruise = nextNumber(25, 90)
		local x = nextNumber(0, level.def.finishX * 0.95)
		local s = dropIn(level, x, math.floor(nextNumber(0, 300)), cruise)
		local spin, wasGrounded = 0, true
		local last = if s then s.tick + 1200 else 0
		while s and s.status == "running" and s.tick < last do
			if wasGrounded and not s.grounded then
				spin = math.floor(nextNumber(0, 1.4)) * 2 * math.pi
			end
			wasGrounded = s.grounded
			local hold = if s.grounded
				then s.speed < cruise
				else s.airRotation + s.angVel / Config.Physics.spinDamping < spin
			local input = if hold then HOLD else 0
			if s.meter >= 1 and nextNumber(0, 1) < 0.02 then
				input += PHASE
			end
			BikeSim.step(s, input, level)
			-- The tick it leaves the ground isn't checked for contact until the next one.
			local justLeft = not s.grounded and s.airTicks == 0
			if s.status == "running" and not s.loop and not s.circle and not s.curve and not justLeft then
				local d = depthInside(level, s)
				local limit = if s.grounded then RESTING else GRAZE
				assert(d <= limit, string.format("%s: %.2f inside the ground at x=%.1f tick %d", name, d, s.x, s.tick))
			end
		end
	end
end

for _, id in LevelRegistry.ORDER do
	rideAll(id, LevelRegistry.get(id) :: Track.CompiledLevel, 40)
end
print("  never inside the ground in any level: ok")
for s = 1, 6 do
	rideAll(`infinite seed {s}`, Track.compile((Infinite.generate(s, 14, 40))), 40)
end
-- Deep in, where the hard sections are.
for s = 7, 10 do
	rideAll(`deep infinite seed {s}`, Track.compile((Infinite.generate(s, 10, 75))), 40)
end
print("  never inside the ground in infinite: ok")

-- Off the end of one bar onto a lower one, at every speed: the bike rolls off and drops
-- down onto it, rather than sinking into the corner. (This was the piston bug.)
do
	local k = LevelKit.new(-40, 0)
	LevelKit.flat(k, 60)
	LevelKit.platform(k, 0, 0, 60, 0, 0, 1)
	LevelKit.platform(k, 60, -3, 200, 0, 0, 1)
	LevelKit.gap(k, 260, -3)
	LevelKit.flat(k, 100)
	local level = Track.compile(LevelKit.build(k, "step", "Step", 0))
	for speed = 10, 90, 5 do
		local s = dropIn(level, 60, 0, speed) :: Types.BikeState
		while s.x < 150 and s.status == "running" do
			BikeSim.step(s, if s.grounded and s.speed < speed then HOLD else 0, level)
			assert(depthInside(level, s) <= 0.05, `step down at speed {speed}: inside the bar at x={s.x}`)
		end
		assert(s.status == "running" and s.grounded, `step down at speed {speed}: {s.crashReason}`)
	end
	print("  stepping down between bars: ok")
end

-- Flying at the end of a bar: just under the top still gets up onto it, lower hits it.
do
	local k = LevelKit.new(-40, 0)
	LevelKit.flat(k, 60)
	LevelKit.platform(k, 40, 0, 100, 0, 0, 1)
	LevelKit.gap(k, 140, 0)
	LevelKit.flat(k, 50)
	local level = Track.compile(LevelKit.build(k, "end", "End", 0))
	local function flyAt(depth: number): Types.BikeState
		local s = BikeSim.newState(level)
		s.grounded, s.airTicks = false, 10
		s.x, s.y = 57, Config.Bike.wheelRadius - depth
		s.vx = 60
		while s.status == "running" and not s.grounded do
			BikeSim.step(s, 0, level)
		end
		return s
	end
	assert(flyAt(1).status == "running", "a near miss should get up onto the bar")
	local hit = flyAt(3)
	assert(hit.crashReason == "Hit the edge", `hitting the side of a bar: {hit.status} {hit.crashReason}`)
	print("  hitting the end of a bar: ok")
end
