--!strict
-- Level 10 "Turning Cubes": runs of spaced-out turning cubes with no spikes at all.
-- Hop from one to the next, with longer runs and bigger cubes as you go. Each run
-- starts after a long flat so you can time the first cube.

local LevelKit = require("../LevelKit")

local k = LevelKit.new(-40, 0)
LevelKit.flat(k, 80)
LevelKit.shard(k, -40)
LevelKit.waves(k, 280, 2, 8)
LevelKit.flat(k, 170)
LevelKit.shard(k, -140)
LevelKit.hint(k, -110, "No spikes here: just hop cube to cube")
LevelKit.cubeJumps(k, 3)
LevelKit.flat(k, 120)
LevelKit.shard(k, -60)
LevelKit.hill(k, 120, -30)
LevelKit.flat(k, 170)
LevelKit.cubeJumps(k, 4, { turn = 0.16 })
LevelKit.flat(k, 120)
LevelKit.shard(k, -60)
LevelKit.waves(k, 280, 2, 8)
LevelKit.flat(k, 170)
LevelKit.cubeJumps(k, 4, { radius = 8, turn = 0.16 })
LevelKit.flat(k, 120)
LevelKit.hill(k, 120, -30)
LevelKit.flat(k, 170)
LevelKit.cubeJumps(k, 6)
LevelKit.flat(k, 140)
LevelKit.shard(k, -70)
LevelKit.kicker(k, 45, 14)
LevelKit.gap(k, 65, -10)
LevelKit.landing(k, 60, 30)
LevelKit.flat(k, 220)

return LevelKit.build(k, "level10", "Level 10: Turning Cubes", -80)
