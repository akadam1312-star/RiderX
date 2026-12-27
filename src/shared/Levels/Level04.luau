--!strict
-- Level 4 "Lifts": platforms that rise and fall. This is the first moving ground in the
-- game, so every lift is reached off a long flat and moves well below it: drive off the edge
-- and land on it. None of them can be mistimed, and the fall is always one flip long (see
-- LevelKit.ledge), whether you hold or let go.

local LevelKit = require("../LevelKit")

local k = LevelKit.new(-40, 0)
LevelKit.flat(k, 100)
LevelKit.shard(k, -50)
LevelKit.lesson(k, -20, 395, "lift", "MOVING PLATFORMS", "Drive off the edge and land on it.")
LevelKit.waves(k, 280, 2, 8)
LevelKit.flat(k, 150)
LevelKit.shard(k, -60)
LevelKit.platform(k, 4, -22, 130, 0, 2, 3)
LevelKit.gap(k, 138, -44)
LevelKit.flat(k, 130)
LevelKit.hill(k, 160, 44)
LevelKit.flat(k, 150)
LevelKit.shard(k, -60)
-- Two in a row, going opposite ways
LevelKit.platform(k, 4, -22, 120, 0, 2, 3)
LevelKit.platform(k, 128, -44, 120, 0, 2, 3, 0.5)
LevelKit.gap(k, 252, -66)
LevelKit.flat(k, 150)
LevelKit.shard(k, -20)
LevelKit.hop(k)
LevelKit.flat(k, 120)
LevelKit.shard(k, -20)
LevelKit.hill(k, 120, 24)
LevelKit.flat(k, 40)
LevelKit.leap(k)
LevelKit.flat(k, 260)

return LevelKit.build(k, "level04", "Level 4: Lifts", -80)
