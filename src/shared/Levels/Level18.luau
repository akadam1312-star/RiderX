--!strict
-- Level 18 "Float": anti-gravity zones. Low-gravity gaps you sail through in slow
-- motion, then updrafts that lift you over spikes onto higher ground. Each zone only
-- counts a couple of flips, so the points are in landing them clean, not spinning.

local LevelKit = require("../LevelKit")

local k = LevelKit.new(-40, 0)
LevelKit.flat(k, 160)
LevelKit.lesson(k, -220, 0, "float", "LOW GRAVITY", "You fall slowly. Only 2 flips count here.")
LevelKit.shard(k, -40)
LevelKit.floatJump(k)
LevelKit.flat(k, 100)
LevelKit.shard(k, -50)
LevelKit.floatJump(k, 155, 0.35)
LevelKit.flat(k, 120)
LevelKit.lesson(k, -80, 0, "updraft", "UPDRAFT", "It lifts you over the spikes.")
LevelKit.shard(k, -40)
LevelKit.updraft(k)
LevelKit.flat(k, 60)
LevelKit.shard(k, -30)
LevelKit.updraft(k, 120, 20)
LevelKit.flat(k, 80)
LevelKit.shard(k, -40)
LevelKit.floatJump(k, 160)
LevelKit.flat(k, 220)

return LevelKit.build(k, "level18", "Level 18: Float", -80)
