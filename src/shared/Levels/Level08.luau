--!strict
-- Level 8 "Cube Jumps": turning cubes spaced out over spike pits, each one a step lower
-- than the last, so you hop from cube to cube. Every set starts after a long flat run-in
-- so you can ease off and time the first jump; catch it right and the rest line up.
-- A bowl and triangles in the middle, then a longer cube run off the top of a hill.

local LevelKit = require("../LevelKit")

local k = LevelKit.new(-40, 0)

LevelKit.flat(k, 270)
LevelKit.shard(k, -200)
LevelKit.lesson(k, -240, -45, "cubes", "CUBE JUMPS", "Slow down. Land when a side is flat.")
LevelKit.cubeJumps(k, 3, { radius = 7, drop = 18, spin = -0.5, turn = 1.4 })
LevelKit.flat(k, 110)
LevelKit.shard(k, -50)
-- Swing down one side and up the other.
LevelKit.bowl(k, 20, 40, 34)
LevelKit.gap(k, 34, -14)
LevelKit.landing(k, 70, 30)
LevelKit.flat(k, 170)
LevelKit.shard(k, -50)
LevelKit.hint(k, -130, "Triangles! Same again: ease off, time the first one")
LevelKit.triangleJumps(k, 3, { radius = 8, gap = 12, drop = 20, spin = -0.9, turn = 1.5 })
LevelKit.flat(k, 90)
LevelKit.shard(k, -40)
LevelKit.hill(k, 130, 55)
LevelKit.flat(k, 170)
LevelKit.hint(k, -130, "Four cubes this time. Same rhythm, keep it steady")
LevelKit.cubeJumps(k, 4, { radius = 7, drop = 18, spin = -0.5 })
LevelKit.flat(k, 90)
LevelKit.shard(k, -40)
LevelKit.leap(k)
LevelKit.flat(k, 190)

return LevelKit.build(k, "level08", "Level 8: Cube Jumps", -80)
