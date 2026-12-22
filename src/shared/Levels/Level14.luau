--!strict
-- Level 14 "Twists": curved terrain, and the first time the question is whether to hold or
-- let go. Bowls to swing through, an overhang that leans back past vertical, an undercut
-- that folds under itself, floating dishes, a road that splits in two, a switchback up
-- over your own head, and humps to hug under a row of saws.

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
LevelKit.hint(k, -110, "Two roads: hold to hug the nose, let go to fly across")
LevelKit.shard(k, -40)
LevelKit.split(k)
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
LevelKit.switchback(k)
LevelKit.flat(k, 30)
LevelKit.landing(k, 100, 50)
LevelKit.flat(k, 130)
LevelKit.hint(k, -110, "Saws above: hold and hug the humps")
LevelKit.shard(k, -40)
LevelKit.humps(k, 2)
LevelKit.flat(k, 220)

return LevelKit.build(k, "level14", "Level 14: Twists", -80)
