--!strict
-- Driving over a sharp corner carries straight on: the bike never tips over the corner
-- and sticks to the next face. And turning cubes and triangles always sit far enough
-- apart that the bike can't touch two at once (where they used to crush it).

local BikeSim = require("../src/shared/BikeSim")
local Config = require("../src/shared/Config")
local Infinite = require("../src/shared/Infinite")
local LevelKit = require("../src/shared/LevelKit")
local LevelRegistry = require("../src/shared/LevelRegistry")
local Track = require("../src/shared/Track")
local Types = require("../src/shared/Types")

print("Corners")

local H = Config.Bike.halfWheelBase

-- Rides at a steady `speed` until it leaves the ground, checking that its angle doesn't
-- move more than a degree from `heading` on the way. Returns the state at take-off.
local function rideOff(name: string, level: Track.CompiledLevel, x: number, speed: number, heading: number): Types.BikeState
	local s = BikeSim.newState(level)
	local y, angle = Track.restPose(level, x, heading, 0)
	s.x, s.y, s.angle, s.speed = x, y :: number, angle, speed
	while s.grounded and s.status == "running" and s.tick < 600 do
		BikeSim.step(s, if s.speed < speed then BikeSim.INPUT_HOLD else 0, level)
		assert(
			math.abs(s.angle - heading) < math.rad(1),
			`{name} at {speed}: turned {math.deg(s.angle - heading)} degrees at x={s.x}`
		)
	end
	assert(s.status == "running" and not s.grounded, `{name} at {speed}: {s.crashReason or "never left the ground"}`)
	return s
end

-- A flat top that breaks off down a slope, at speeds fast and slow.
for _, slope in { 20, 35, 45 } do
	local k = LevelKit.new(-40, 0)
	LevelKit.flat(k, 140)
	local edge = k.x
	LevelKit.flat(k, 100, -100 * math.tan(math.rad(slope)))
	LevelKit.flat(k, 200)
	local level = Track.compile(LevelKit.build(k, "crest", "Crest", 0))
	for speed = 15, 90, 15 do
		local s = rideOff(`{slope} degree crest`, level, edge - 20, speed, 0)
		assert(math.abs(s.x - edge - H) < 2, `{slope} degree crest at {speed}: left at {s.x}, not at the corner {edge}`)
	end
end
print("  straight on over a crest: ok")

-- The corner of a cube, tilted either way (held still, so the face is a fixed angle).
for _, tilt in { -20, 0, 20 } do
	local k = LevelKit.new(-40, 0)
	LevelKit.flat(k, 100)
	LevelKit.rotor(k, 60, 0, 20, 4, 0, { angle = math.rad(45 + tilt) })
	LevelKit.pit(k, 120, 60)
	LevelKit.flat(k, 100)
	local level = Track.compile(LevelKit.build(k, "corner", "Corner", 0))
	for speed = 30, 90, 20 do
		rideOff(`cube tilted {tilt}`, level, 120, speed, math.rad(tilt))
	end
end
print("  straight on off a cube: ok")

-- A gentle bend is still just road.
do
	local k = LevelKit.new(-40, 0)
	LevelKit.flat(k, 140)
	LevelKit.flat(k, 100, -100 * math.tan(math.rad(8)))
	LevelKit.flat(k, 100)
	local level = Track.compile(LevelKit.build(k, "bend", "Bend", 0))
	local s = BikeSim.newState(level)
	s.x, s.speed = 90, 20
	while s.x < 110 do
		BikeSim.step(s, 0, level)
		assert(s.grounded, "hopped off a gentle bend")
	end
	print("  gentle bends are still followed: ok")
end

-- Open air between every cube or triangle and the next, whatever way they're turned:
-- room for the whole bike, wheels and all, to drop through.
local MIN_GAP = 2 * (H + Config.Bike.wheelRadius)
local pairsSeen = 0
local function checkGaps(name: string, def: Types.LevelDef)
	local rotors = def.rotors or {}
	for i = 2, #rotors do
		local a, b = rotors[i - 1], rotors[i]
		local gap = b.x - a.x - a.radius - b.radius
		assert(gap >= MIN_GAP, `{name}: only {gap} studs between the shapes at x={a.x} and x={b.x}`)
		pairsSeen += 1
	end
end
for _, id in LevelRegistry.ORDER do
	checkGaps(id, (LevelRegistry.get(id) :: Track.CompiledLevel).def)
end
for seed = 1, 20 do
	checkGaps(`infinite seed {seed}`, (Infinite.generate(seed, 20, 60)))
end
assert(pairsSeen > 50, "hardly any cubes or triangles found")
print(`  open gaps between all {pairsSeen} neighbours: ok`)
