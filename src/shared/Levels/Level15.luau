--!strict
-- Level 15 "The Big Drop": one huge climb, then one huge fall. A long ramp bends up to 30 degrees
-- and keeps going until you're hundreds of studs up; over the crest there's a short top
-- to get your speed back, a lip, and then nothing: the landing ramp starts far below
-- and keeps falling, so you get seconds of air to flip all the way down. It's steep
-- where you come down, so a clean landing is there for anyone who lines the bike up.
-- The camera pulls back on the climb and in the air (cameraZones) so you see the height.

local LevelKit = require("../LevelKit")

local CLIMB_DEG = 30
local CLIMB_LEN = 470 -- horizontal length of the straight part of the climb

local k = LevelKit.new(-40, 0)
LevelKit.flat(k, 110)
LevelKit.hint(k, -70, "THE BIG DROP: climb all the way up, then flip all the way down")
LevelKit.shard(k, -20)
LevelKit.waves(k, 160, 2, 6)
LevelKit.flat(k, 60)

-- The climb: bend up to 30 degrees, then a long straight ramp.
local slope = math.tan(math.rad(CLIMB_DEG))
local climbStart = k.x
LevelKit.curve(k, 40, 0, 80, 80 * slope / 2)
LevelKit.shard(k, 60, 60 * slope + 1.5)
LevelKit.giver(k, 200, 200 * slope + 1.5)
LevelKit.shard(k, 330, 330 * slope + 1.5)
LevelKit.flat(k, CLIMB_LEN, CLIMB_LEN * slope)
-- Over the crest: ease back to flat (gentle enough to stay on the ground).
LevelKit.curve(k, 60, 60 * slope, 120, 60 * slope)
LevelKit.flat(k, 80)
LevelKit.shard(k, -30)
LevelKit.hint(k, -60, "Phase off the edge for more air")
LevelKit.kicker(k, 24, 5)
local edgeX = k.x

-- The drop.
LevelKit.gap(k, 120, -150)
LevelKit.landing(k, 340, 170)
LevelKit.flat(k, 60)
LevelKit.shard(k, -20)
LevelKit.waves(k, 200, 2, 5)
LevelKit.flat(k, 220)

local def = LevelKit.build(k, "level15", "Level 15: The Big Drop", -80)
def.cameraZones = {
	-- Pull back more and more as you climb, so the ground you left stays in view.
	{ x0 = climbStart + 60, x1 = climbStart + 300, distance = 125, lower = 15 },
	{ x0 = climbStart + 300, x1 = edgeX, distance = 170, lower = 35 },
	-- Wide for the fall, looking down toward the landing.
	{ x0 = edgeX, x1 = edgeX + 380, distance = 170, lower = 40 },
}
return def
