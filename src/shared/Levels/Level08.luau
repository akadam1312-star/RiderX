--!strict
-- Level 8 "Cube Jumps": turning cubes spaced out over spike pits, each one a step lower
-- than the last, so you hop from cube to cube. Every set starts after a long flat run-in
-- so you can ease off and time the first jump; catch it right and the rest line up.
-- Triangle jumps in the middle, then a longer cube run to finish.

local LevelKit = require("../LevelKit")

local k = LevelKit.new(-40, 0)
LevelKit.flat(k, 80)
LevelKit.shard(k, -40)
LevelKit.waves(k, 280, 2, 8)
LevelKit.flat(k, 170)
LevelKit.shard(k, -120)
LevelKit.lesson(k, -300, -45, "cubes", "CUBE JUMPS", "Slow down. Land when a side is flat.")
LevelKit.cubeJumps(k, 3)
LevelKit.flat(k, 120)
LevelKit.shard(k, -60)
LevelKit.hill(k, 120, -30)
LevelKit.flat(k, 170)
LevelKit.hint(k, -110, "Triangle jumps! Slow down and time the first one")
LevelKit.triangleJumps(k, 4, { turn = 0.64 })
LevelKit.flat(k, 130)
LevelKit.shard(k, -60)
LevelKit.waves(k, 280, 2, 8)
LevelKit.flat(k, 170)
LevelKit.hint(k, -110, "Five cubes this time. Same rhythm, keep it steady")
LevelKit.cubeJumps(k, 5, { turn = 1.41 })
LevelKit.flat(k, 140)
LevelKit.shard(k, -70)
LevelKit.kicker(k, 45, 14)
LevelKit.gap(k, 65, -10)
LevelKit.landing(k, 60, 30)
LevelKit.flat(k, 220)

return LevelKit.build(k, "level08", "Level 8: Cube Jumps", -80)
