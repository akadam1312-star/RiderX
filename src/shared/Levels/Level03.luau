--!strict
-- Level 3 "Big Air": taller jumps with long slopes to come down on, room for double flips,
-- and a big drop to finish.

local LevelKit = require("../LevelKit")

local k = LevelKit.new(-40, 0)
LevelKit.flat(k, 60)
LevelKit.shard(k, -5)
LevelKit.hill(k, 100, -30)
LevelKit.flat(k, 60)
LevelKit.shard(k, -20)
LevelKit.leap(k)
LevelKit.flat(k, 160)
LevelKit.shard(k, -55)
LevelKit.waves(k, 280, 2, 9)
LevelKit.flat(k, 30)
LevelKit.bigLeap(k)
LevelKit.flat(k, 160)
LevelKit.shard(k, -10)
LevelKit.hill(k, 120, 30)
LevelKit.flat(k, 60)
LevelKit.spikeLedge(k, 3)
LevelKit.flat(k, 160)
LevelKit.shard(k, -50)
LevelKit.hint(k, 0, "BIG DROP: go for as many flips as you can")
LevelKit.hill(k, 120, 30)
LevelKit.flat(k, 40)
LevelKit.kicker(k, 45, 6)
LevelKit.landing(k, 150, 100)
LevelKit.flat(k, 320)

return LevelKit.build(k, "level03", "Level 3: Big Air", -80)
