--!strict
-- The slope behind the main menu: nothing but a straight slope, long enough to fill any screen.

local BikeSim = require("../src/shared/BikeSim")
local LevelRegistry = require("../src/shared/LevelRegistry")
local MenuSlope = require("../src/shared/MenuSlope")

local def = MenuSlope.def
assert(#MenuSlope.segments == 1 and MenuSlope.segments[1].slope < 0, "one downhill slope")
assert(#def.spikes == 0 and #def.givers == 0 and def.lessons == nil and def.hints == nil, "nothing on it")
assert(LevelRegistry.get(def.id) == nil, "not a level you can ride")
print("ok: a plain slope")

local s = BikeSim.newState(MenuSlope)
assert(s.grounded and math.abs(s.angle - MenuSlope.segments[1].slope) < 0.01, "the ride sits flat on the slope")
assert(s.x - MenuSlope.segments[1].x0 > 300 and MenuSlope.segments[1].x1 - s.x > 300, "no end in view")
print("ok: the ride is parked on it")
