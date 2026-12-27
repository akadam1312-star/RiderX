--!strict
-- Level 4 "Lifts": platforms that rise and fall. This is the first moving ground in the
-- game, so every lift is reached off a flat and moves below it: drive off the edge and land
-- on it. A short pit to finish.

local LevelKit = require("../LevelKit")

local k = LevelKit.new(-40, 0)
LevelKit.flat(k, 80)
LevelKit.shard(k, -30)
LevelKit.lesson(k, -20, 195, "lift", "MOVING PLATFORMS", "Drive off the edge and land on it.")
LevelKit.waves(k, 140, 1, 8)
LevelKit.flat(k, 90)
LevelKit.shard(k, -40)
LevelKit.platform(k, 4, -20, 85, 0, 3, 3)
LevelKit.gap(k, 93, -42)
LevelKit.flat(k, 80)
LevelKit.hill(k, 110, 40)
LevelKit.flat(k, 70)
LevelKit.shard(k, -30)
-- Two in a row, going opposite ways
LevelKit.platform(k, 4, -21, 85, 0, 3, 3)
LevelKit.platform(k, 93, -43, 85, 0, 3, 3, 0.5)
LevelKit.gap(k, 182, -65)
LevelKit.flat(k, 80)
LevelKit.shard(k, -20)
LevelKit.kicker(k, 45, 8)
LevelKit.gap(k, 45, -6)
LevelKit.landing(k, 50, 14)
LevelKit.flat(k, 200)
LevelKit.shard(k, -120)

return LevelKit.build(k, "level04", "Level 4: Lifts", -80)
