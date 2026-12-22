--!strict
-- Level 28 "Carousel": discs again, but longer runs, faster spins and nothing that holds
-- still, with bow loops and dishes between them. Hold to stick, let go to fly.

local LevelKit = require("../LevelKit")

local k = LevelKit.new(-40, 0)
LevelKit.flat(k, 160)
LevelKit.hint(k, -120, "CAROUSEL: hold to stick, let go to fly")
LevelKit.shard(k, -40)
LevelKit.discRun(k, 3, { spin = -2 })
LevelKit.flat(k, 100)
LevelKit.shard(k, -40)
LevelKit.bowLoop(k, 20)
LevelKit.flat(k, 120)
LevelKit.discRun(k, 4, { bob = 4, period = 2.8 })
LevelKit.flat(k, 110)
LevelKit.shard(k, -40)
LevelKit.dishes(k, 3)
LevelKit.flat(k, 120)
LevelKit.shard(k, -40)
LevelKit.discRun(k, 4, { sway = 6, spin = -2.5 })
LevelKit.flat(k, 100)
LevelKit.shard(k, -40)
LevelKit.bowLoop(k, 22)
LevelKit.flat(k, 120)
LevelKit.discRun(k, 4, { bob = 4, sway = 4 })
LevelKit.flat(k, 220)

return LevelKit.build(k, "level28", "Level 28: Carousel", -80)
