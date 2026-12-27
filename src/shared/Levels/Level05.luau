--!strict
-- Level 5 "Shuttles": platforms that slide back and forth across wide gaps. Like the lifts,
-- they sit well below a flat run-up, close enough to reach wherever they are.

local LevelKit = require("../LevelKit")

local k = LevelKit.new(-40, 0)
LevelKit.flat(k, 80)
LevelKit.shard(k, -40)
LevelKit.waves(k, 280, 2, 8)
LevelKit.flat(k, 120)
LevelKit.shard(k, -20)
LevelKit.platform(k, 14, -22, 130, 10, 0, 4)
LevelKit.gap(k, 158, -44)
LevelKit.flat(k, 130)
LevelKit.shard(k, -15)
LevelKit.hill(k, 160, 44)
LevelKit.flat(k, 120)
-- Two shuttles moving opposite ways
LevelKit.platform(k, 14, -22, 130, 8, 0, 4)
LevelKit.platform(k, 160, -44, 130, 8, 0, 4, 0.5)
LevelKit.gap(k, 304, -66)
LevelKit.flat(k, 120)
LevelKit.shard(k, -20)
LevelKit.lesson(k, -20, 155, "wait", "WAIT FOR THE SPIKES", "Let go to slow down. Go when they drop.")
LevelKit.flat(k, 190)
LevelKit.lowPopper(k, 0, 1, 3)
LevelKit.flat(k, 120)
LevelKit.shard(k, -60)
LevelKit.waves(k, 280, 2, 9)
LevelKit.flat(k, 40)
LevelKit.leap(k)
LevelKit.flat(k, 260)

return LevelKit.build(k, "level05", "Level 5: Shuttles", -80)
