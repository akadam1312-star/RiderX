--!strict
-- Level 3 "Big Air": taller jumps with long slopes to come down on, room for double flips,
-- a row of spikes to jump or phase through and a big drop to finish.

local LevelKit = require("../LevelKit")

local k = LevelKit.new(-40, 0)
LevelKit.flat(k, 50)
LevelKit.shard(k, -5)
LevelKit.hill(k, 90, -30)
LevelKit.flat(k, 60)
LevelKit.shard(k, -15)
LevelKit.leap(k)
LevelKit.flat(k, 160)
LevelKit.shard(k, -70)
LevelKit.hint(k, -120, "Jump the spikes, or phase through them")
LevelKit.giver(k, -25)
LevelKit.kicker(k, 45, 5.4)
LevelKit.landing(k, 12, 5.4)
LevelKit.spikes(k, 3, 3)
LevelKit.flat(k, 120)
LevelKit.shard(k, -15)
LevelKit.bigLeap(k)
LevelKit.flat(k, 70)
LevelKit.hill(k, 90, 30)
LevelKit.hint(k, -60, "BIG DROP: go for as many flips as you can")
LevelKit.flat(k, 30)
LevelKit.shard(k, -15)
LevelKit.kicker(k, 45, 10)
LevelKit.gap(k, 60, -30)
LevelKit.landing(k, 130, 70)
LevelKit.flat(k, 210)

return LevelKit.build(k, "level03", "Level 3: Big Air", -80)
