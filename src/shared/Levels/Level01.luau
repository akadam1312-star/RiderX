--!strict
-- Level 1 "Rolling Start": easy hills, two jumps, one short spike floor.

local LevelKit = require("../LevelKit")

local k = LevelKit.new(-40, 0)
LevelKit.flat(k, 80)
LevelKit.waves(k, 280, 2, 8)
LevelKit.flat(k, 30)
LevelKit.kicker(k, 45, 12)
LevelKit.gap(k, 45, 8)
LevelKit.landing(k, 45, 20)
LevelKit.flat(k, 60)
LevelKit.waves(k, 280, 2, 8)
LevelKit.flat(k, 40)
LevelKit.hint(k, 0, "Jump the spikes off the ramp. Save your phase.")
LevelKit.flat(k, 40)
LevelKit.kicker(k, 30, 6)
LevelKit.spikes(k, 14, 3)
LevelKit.flat(k, 110)
LevelKit.hill(k, 80, 20)
LevelKit.flat(k, 30)
LevelKit.kicker(k, 40, 10)
LevelKit.gap(k, 55, -5)
LevelKit.landing(k, 60, 35)
LevelKit.flat(k, 220)

return LevelKit.build(k, "level01", "Level 1: Rolling Start", -80)
