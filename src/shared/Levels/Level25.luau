--!strict
-- Level 25 "What Now?": a string of puzzles in the terrain. A shaft to drop down, a road
-- that folds under itself, a pillar that goes nowhere: each one asks whether to hold or
-- let go, and the saws show you which answer is wrong. Bowls and dishes in between.

local LevelKit = require("../LevelKit")
local TrickyPieces = require("../TrickyPieces")

local k = LevelKit.new(-40, 0)
LevelKit.flat(k, 150)
LevelKit.hint(k, -110, "WHAT NOW? Hold hugs the track, letting go flies. Look for the saws")
LevelKit.shard(k, -40)
LevelKit.well(k)
LevelKit.flat(k, 70)
LevelKit.shard(k, -20)
LevelKit.bowl(k, 24, 55, 45)
LevelKit.pit(k, 58, 40, -10)
LevelKit.landing(k, 70, 30)
LevelKit.flat(k, 90)
LevelKit.dishes(k, 4)
LevelKit.flat(k, 110)
LevelKit.shard(k, -40)
LevelKit.paperclip(k)
LevelKit.flat(k, 140)
LevelKit.shard(k, -40)
LevelKit.pillar(k)
LevelKit.flat(k, 120)
TrickyPieces.hangingBar(k)
LevelKit.flat(k, 70)
LevelKit.shard(k, -30)
TrickyPieces.hook(k)
LevelKit.shard(k, -40)
LevelKit.bowl(k, 20, 45, 45)
LevelKit.pit(k, 48, 40, -14)
LevelKit.crumbleBridge(k, 90, -26)
LevelKit.flat(k, 220)

return LevelKit.build(k, "level25", "Level 25: What Now?", -80)
