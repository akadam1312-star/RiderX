--!strict
-- Level 13 "Discs": spinning discs over spike pits. Hold to stick to the rim and drive over
-- the top, let go on the far side to fly on. At first they wait below the edge of a cliff;
-- then they sway and bob, and each run is longer than the one before.

local LevelKit = require("../LevelKit")

local k = LevelKit.new(-40, 0)

LevelKit.flat(k, 190)
LevelKit.lesson(k, -200, -30, "disc", "DISCS", "Hold to stick. Let go to fly off.")
LevelKit.shard(k, -40)
LevelKit.discSteps(k, 1)
LevelKit.flat(k, 100)
LevelKit.shard(k, -40)
LevelKit.discSteps(k, 2)
LevelKit.flat(k, 80)
LevelKit.shard(k, -30)
LevelKit.hill(k, 130, 66)
LevelKit.flat(k, 70)
LevelKit.discSteps(k, 2, { sway = 3 })
LevelKit.flat(k, 100)
LevelKit.shard(k, -40)
LevelKit.hop(k)
LevelKit.flat(k, 90)
LevelKit.discSteps(k, 3, { step = 33, drop = 18, top = 0, bob = 3 })
LevelKit.flat(k, 130)
LevelKit.shard(k, -60)
LevelKit.hint(k, -110, "Three in a row, swinging. Pick your moment")
LevelKit.discSteps(k, 3, { step = 33, drop = 18, top = 0, sway = 4 })
LevelKit.flat(k, 220)

return LevelKit.build(k, "level13", "Level 13: Discs", -80)
