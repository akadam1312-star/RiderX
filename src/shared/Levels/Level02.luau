--!strict
-- Level 2 "Momentum": dips you have to carry speed out of, and a first phase jump that can't
-- go wrong: without the phase you come down in the valley and ride up the other side.

local LevelKit = require("../LevelKit")

local k = LevelKit.new(-40, 0)
LevelKit.flat(k, 60)
LevelKit.shard(k, -5)
LevelKit.hill(k, 120, -40) -- long drop to build speed
LevelKit.flat(k, 40)
LevelKit.shard(k, -20)
LevelKit.hill(k, 90, 30)
LevelKit.flat(k, 40)
LevelKit.ledge(k)
LevelKit.flat(k, 130)
LevelKit.shard(k, -10)
LevelKit.waves(k, 300, 2, 9)
LevelKit.hill(k, 140, -45)
LevelKit.flat(k, 90)
LevelKit.shard(k, -45)
LevelKit.hill(k, 100, 38)
LevelKit.flat(k, 20)
LevelKit.lesson(k, -30, 105, "fast", "PHASE JUMP", "Press SPACE on the arrows to get across.", "Tap PHASE on the arrows to get across.")
LevelKit.flat(k, 200)
LevelKit.shard(k, -100)
LevelKit.giver(k, -40)
LevelKit.boost(k, -28)
LevelKit.kicker(k, 45, 8)
LevelKit.landing(k, 45, 32)
LevelKit.flat(k, 35)
LevelKit.hill(k, 60, 20)
LevelKit.flat(k, 300)

return LevelKit.build(k, "level02", "Level 2: Momentum", -80)
