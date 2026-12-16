--!strict
-- Level 8 "Turning Squares": bridges of rotating squares and triangles over spike
-- pits. Ride across the squares' tops; they turn under you, so pick your moment.
-- The triangles are spaced out as jumps, with a flat run-in to set your speed.

local LevelKit = require("../LevelKit")

local k = LevelKit.new(-40, 0)
LevelKit.flat(k, 80)
LevelKit.shard(k, -40)
LevelKit.waves(k, 280, 2, 8)
LevelKit.flat(k, 60)
LevelKit.shard(k, -30)
LevelKit.hint(k, -60, "Ride across the turning squares. Don't fall in the pit!")
LevelKit.rotorBridge(k, 5, { spin = 0.5 })
LevelKit.flat(k, 120)
LevelKit.shard(k, -60)
LevelKit.hill(k, 120, -30)
LevelKit.flat(k, 170)
LevelKit.hint(k, -110, "Triangle jumps! Slow down and time the first one")
LevelKit.triangleJumps(k, 4)
LevelKit.flat(k, 130)
LevelKit.shard(k, -60)
LevelKit.waves(k, 280, 2, 8)
LevelKit.flat(k, 60)
LevelKit.rotorBridge(k, 7, { spin = 0.7 })
LevelKit.flat(k, 140)
LevelKit.shard(k, -70)
LevelKit.kicker(k, 45, 14)
LevelKit.gap(k, 65, -10)
LevelKit.landing(k, 60, 30)
LevelKit.flat(k, 220)

return LevelKit.build(k, "level08", "Level 8: Turning Squares", -80)
