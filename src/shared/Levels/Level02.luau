--!strict
-- Level 2 "Momentum": dips you have to carry speed out of, and steep climbs that only
-- work if you hit them fast.

local LevelKit = require("../LevelKit")

local k = LevelKit.new(-40, 0)
LevelKit.flat(k, 60)
LevelKit.hill(k, 120, -40) -- long drop to build speed
LevelKit.flat(k, 40)
LevelKit.hill(k, 70, 30) -- steep climb
LevelKit.flat(k, 30)
LevelKit.kicker(k, 40, 10)
LevelKit.gap(k, 60, -10)
LevelKit.landing(k, 60, 40)
LevelKit.flat(k, 50)
LevelKit.waves(k, 300, 2, 9)
LevelKit.hill(k, 140, -45)
LevelKit.flat(k, 30)
LevelKit.giver(k, 5)
LevelKit.spikes(k, 40, 3)
LevelKit.flat(k, 90)
LevelKit.hill(k, 80, 38)
LevelKit.flat(k, 20)
LevelKit.kicker(k, 45, 14)
LevelKit.gap(k, 70, -20)
LevelKit.landing(k, 70, 40)
LevelKit.flat(k, 220)

return LevelKit.build(k, "level02", "Level 2: Momentum", -80)
