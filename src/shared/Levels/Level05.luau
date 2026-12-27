--!strict
-- Level 5 "Shuttles": platforms that slide back and forth across wide gaps, below a flat
-- run-up, then the first spikes that come and go.

local LevelKit = require("../LevelKit")

local k = LevelKit.new(-40, 0)
LevelKit.flat(k, 130)
LevelKit.shard(k, -40)
LevelKit.platform(k, 22, -21, 95, 16, 0, 4)
LevelKit.gap(k, 139, -42)
LevelKit.flat(k, 70)
LevelKit.shard(k, -15)
LevelKit.hill(k, 110, 40)
LevelKit.flat(k, 60)
-- Two shuttles moving opposite ways
LevelKit.platform(k, 18, -21, 90, 12, 0, 4)
LevelKit.platform(k, 130, -42, 90, 12, 0, 4, 0.5)
LevelKit.gap(k, 238, -63)
LevelKit.flat(k, 90)
LevelKit.shard(k, -10)
LevelKit.lesson(k, -20, 85, "wait", "WAIT FOR THE SPIKES", "Let go to slow down. Go when they drop.")
LevelKit.flat(k, 120)
LevelKit.lowPopper(k, 0, 2, 3)
LevelKit.flat(k, 90)
LevelKit.shard(k, -30)
LevelKit.kicker(k, 45, 8)
LevelKit.gap(k, 45, -6)
LevelKit.landing(k, 50, 14)
LevelKit.flat(k, 200)
LevelKit.shard(k, -120)

return LevelKit.build(k, "level05", "Level 5: Shuttles", -80)
