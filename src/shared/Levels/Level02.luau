--!strict
-- Level 2 "Momentum": dips you have to carry speed out of, and steep climbs that only
-- work if you hit them fast.

local LevelKit = require("../LevelKit")

local k = LevelKit.new(-40, 0)
LevelKit.flat(k, 60)
LevelKit.shard(k, -5)
LevelKit.hill(k, 120, -40) -- long drop to build speed
LevelKit.flat(k, 40)
LevelKit.shard(k, -20)
LevelKit.hill(k, 70, 30) -- steep climb
LevelKit.flat(k, 30)
LevelKit.kicker(k, 40, 10)
LevelKit.gap(k, 60, -10)
LevelKit.landing(k, 60, 40)
LevelKit.flat(k, 50)
LevelKit.shard(k, -10)
LevelKit.waves(k, 300, 2, 9)
LevelKit.hill(k, 140, -45)
LevelKit.flat(k, 30)
LevelKit.hint(k, 0, "These spikes pop up and down. Time it, no phase needed")
LevelKit.popper(k, 40, 2, 2.2)
LevelKit.flat(k, 90)
LevelKit.shard(k, -45)
LevelKit.hill(k, 80, 38)
LevelKit.flat(k, 20)
LevelKit.hint(k, 0, "PHASE JUMP: phase on the run-up and the speed carries you over")
LevelKit.flat(k, 200)
LevelKit.shard(k, -100)
LevelKit.giver(k, -40)
LevelKit.boost(k, -28)
LevelKit.kicker(k, 45, 14)
LevelKit.gap(k, 140, -20)
LevelKit.landing(k, 70, 40)
LevelKit.flat(k, 220)

return LevelKit.build(k, "level02", "Level 2: Momentum", -80)
