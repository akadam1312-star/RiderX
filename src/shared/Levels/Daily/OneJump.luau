--!strict
-- Daily level example "One Jump": the whole level is a single enormous jump. Race down the
-- hill, off the ramp, and spend the long fall on as many flips as you dare. The landing
-- slope is generous, so the only question is when to stop spinning.

local LevelKit = require("../../LevelKit")

local k = LevelKit.new(-40, 0)
LevelKit.flat(k, 100)
LevelKit.hint(k, -90, "ONE JUMP. How many flips do you dare?")
LevelKit.hill(k, 220, -90)
LevelKit.flat(k, 60)
local rampX = k.x
LevelKit.kicker(k, 90, 30)
LevelKit.gap(k, 90, -170)
LevelKit.landing(k, 460, 240)
LevelKit.flat(k, 200)

local def = LevelKit.build(k, "daily-example-1", "One Jump", -80)
def.cameraZones = { { x0 = rampX, x1 = rampX + 560, distance = 170, lower = 40 } }
return def
