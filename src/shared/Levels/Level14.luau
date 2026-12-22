--!strict
-- Level 14 "Curls": curved terrain. Bowls to swing through, an overhang that leans back
-- past vertical, an undercut that folds under itself, floating dishes, and big open
-- curls that carry you upside down and drop you into a bowl. Hold to stick to a curve.

local LevelKit = require("../LevelKit")

local k = LevelKit.new(-40, 0)
LevelKit.flat(k, 130)
LevelKit.hint(k, -90, "CURVES: hold to stick to them, even upside down", "CURVES: keep holding to stick to them, even upside down")
LevelKit.shard(k, -30)
LevelKit.bowl(k, 20, 45, 45)
LevelKit.gap(k, 45, -8)
LevelKit.landing(k, 60, 25)
LevelKit.flat(k, 120)
LevelKit.shard(k, -40)
-- Up the overhang onto a high ledge, and down again
LevelKit.overhang(k, 17, 115)
LevelKit.flat(k, 40)
LevelKit.landing(k, 90, 45)
LevelKit.flat(k, 140)
LevelKit.hint(k, -110, "Full speed off the ramp, up into the curl")
LevelKit.shard(k, -40)
LevelKit.curl(k)
LevelKit.flat(k, 80)
LevelKit.shard(k, -30)
LevelKit.dishes(k, 3)
LevelKit.flat(k, 90)
LevelKit.shard(k, -40)
LevelKit.overhang(k, 19, 135)
LevelKit.flat(k, 30)
LevelKit.undercut(k, 19, 135)
LevelKit.flat(k, 140)
LevelKit.shard(k, -40)
LevelKit.curl(k, true)
LevelKit.flat(k, 220)

return LevelKit.build(k, "level14", "Level 14: Curls", -80)
