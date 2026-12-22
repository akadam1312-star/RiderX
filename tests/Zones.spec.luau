--!strict
-- Anti-gravity zones: lighter gravity in the air, but no hovering in place and only a
-- couple of flips counted per zone, so they can't be farmed.

local BikeSim = require("../src/shared/BikeSim")
local Bot = require("./helpers/Bot")
local Config = require("../src/shared/Config")
local LevelKit = require("../src/shared/LevelKit")
local LevelRegistry = require("../src/shared/LevelRegistry")
local Track = require("../src/shared/Track")
local Types = require("../src/shared/Types")

print("Zones")

local function floatLevel(gravity: number?): Track.CompiledLevel
	local k = LevelKit.new(-40, 0)
	LevelKit.flat(k, 200)
	if gravity then
		LevelKit.floatJump(k, 150, gravity)
	else
		LevelKit.kicker(k, 45, 12)
		LevelKit.pit(k, 150, 40, -20)
		LevelKit.landing(k, 70, 30)
	end
	LevelKit.flat(k, 200)
	return Track.compile(LevelKit.build(k, "zone-test", "Zone", -50))
end

-- Throttle to the kicker, then (optionally) spin flat out for the whole jump.
local function ride(level: Track.CompiledLevel, spin: boolean): (Types.BikeState, number, { Types.SimEvent })
	local s = BikeSim.newState(level)
	local events: { Types.SimEvent } = {}
	local airTicks = 0
	for _ = 1, 60 * 30 do
		local input = if s.grounded then 1 elseif spin then 1 else 0
		BikeSim.step(s, input, level, events)
		if not s.grounded then
			airTicks = math.max(airTicks, s.airTicks)
		end
		if s.status ~= "running" then
			break
		end
	end
	return s, airTicks, events
end

-- 1. A low-gravity zone really floats you: much longer in the air than the same jump without one.
do
	local _, plain = ride(floatLevel(nil), false)
	local _, floaty = ride(floatLevel(0.35), false)
	print(string.format("  air time: plain %.2fs, zone %.2fs", plain / 60, floaty / 60))
	assert(floaty > plain * 1.3, "a low-gravity zone should give a lot more air time")
end

-- 2. Spinning flat out through a zone banks no more than its allowance of zone flips.
do
	local level = floatLevel(0.2)
	local s, _, events = ride(level, true)
	local full = 0
	for _, e in events do
		if e.kind == "ZoneFull" then
			full += 1
		end
	end
	print(string.format("  spinning through: zone flips %d, ZoneFull events %d, jump flips %d", #s.zoneFlips, full, s.totalFlips + s.jumpFlips))
	assert(BikeSim.zoneCount(s, 1) <= Config.Zone.maxFlips, "zone counted more flips than its allowance")
	assert(full == 1, "ZoneFull should fire once when the allowance runs out")
end

-- 3. No hovering: a bike stopped dead in the middle of a zero-gravity zone still drifts
-- out of it quickly.
do
	local k = LevelKit.new(-40, 0)
	LevelKit.flat(k, 100)
	LevelKit.zone(k, 0, 200, -50, 200, 0)
	LevelKit.pit(k, 200, 300, 0)
	LevelKit.flat(k, 100)
	local level = Track.compile(LevelKit.build(k, "hover-test", "Hover", -20))
	local s = BikeSim.newState(level)
	s.grounded = false
	s.x, s.y = 70, 50
	s.vx, s.vy = 0, 0
	s.airTicks = 10
	local ticks = 0
	while Track.zoneAt(level, s.x, s.y) and ticks < 60 * 30 do
		BikeSim.step(s, 1, level)
		ticks += 1
	end
	local limit = (200 - 10) / Config.Zone.minDrift + 1.5
	print(string.format("  stopped in a zero-g zone: out after %.1fs (limit %.1fs)", ticks / 60, limit))
	assert(ticks / 60 <= limit, "a bike can hang in a zone")
end

-- 4. A lifting zone can't fling you upward faster than maxRise.
do
	local k = LevelKit.new(-40, 0)
	LevelKit.flat(k, 100)
	LevelKit.zone(k, 0, 400, -50, 400, -3)
	LevelKit.pit(k, 400, 300, 0)
	LevelKit.flat(k, 100)
	local level = Track.compile(LevelKit.build(k, "lift-test", "Lift", -20))
	local s = BikeSim.newState(level)
	s.grounded = false
	s.x, s.y, s.vx, s.vy, s.airTicks = 70, 50, 40, 0, 10
	local top = 0
	for _ = 1, 120 do
		BikeSim.step(s, 0, level)
		top = math.max(top, s.vy)
	end
	assert(top <= Config.Zone.maxRise + 1e-6, `rise speed {top} over the cap`)
	print("  lift speed capped: ok")
end

-- 5. The zone level is finishable and the bot needs the zones: without them it can't
-- clear the updrafts.
do
	local level = LevelRegistry.get("level18") :: Track.CompiledLevel
	local copy = table.clone(level.def)
	copy.zones = nil
	local r = Bot.solve(Track.compile(copy), 3, 40)
	assert(r.state.status ~= "finished", "level 18 can be finished without the zones")
	print("  level 18 needs the zones: ok")
end
