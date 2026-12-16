--!strict
-- Level 13 "Discs": spinning discs over spike pits. A steep wall throws you onto the
-- side of the first one; hold to stick to it and drive over the top, let go on the
-- far side to jump to the next. Later discs bob and sway.

local LevelKit = require("../LevelKit")

local k = LevelKit.new(-40, 0)
LevelKit.flat(k, 160)
LevelKit.hint(k, -120, "DISCS: hold to stick, let go to jump off", "DISCS: hold to stick, let go to jump off")
LevelKit.shard(k, -40)
LevelKit.discRun(k, 2)
LevelKit.flat(k, 120)
LevelKit.shard(k, -60)
LevelKit.discRun(k, 3)
LevelKit.flat(k, 120)
LevelKit.shard(k, -60)
LevelKit.discRun(k, 3, { sway = 6, spin = -2.5 })
LevelKit.flat(k, 120)
LevelKit.shard(k, -60)
LevelKit.discRun(k, 3, { bob = 5, period = 2.6 })
LevelKit.flat(k, 120)
LevelKit.shard(k, -60)
LevelKit.discRun(k, 3, { bob = 4, sway = 4 })
LevelKit.flat(k, 220)

return LevelKit.build(k, "level13", "Level 13: Discs", -80)
