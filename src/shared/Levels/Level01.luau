--!strict
-- Level 1 "Rolling Start": easy hills, small jumps and one short spike floor. Solid road all
-- the way: the only things that can go wrong are a bad landing and the spikes.

local LevelKit = require("../LevelKit")

local k = LevelKit.new(-40, 0)
LevelKit.flat(k, 80)
LevelKit.shard(k, -40)
LevelKit.waves(k, 280, 2, 8)
LevelKit.flat(k, 30)
LevelKit.hop(k)
LevelKit.flat(k, 130)
LevelKit.shard(k, -15)
LevelKit.hill(k, 120, 24)
LevelKit.flat(k, 50)
LevelKit.shard(k, -20)
LevelKit.ledge(k)
LevelKit.flat(k, 150)
LevelKit.shard(k, -20)
LevelKit.hint(k, -60, "Keep your speed: you fly right over the spikes")
LevelKit.flat(k, 40)
LevelKit.spikeLedge(k, 2)
LevelKit.flat(k, 150)
LevelKit.shard(k, -20)
LevelKit.hill(k, 120, 24)
LevelKit.flat(k, 40)
LevelKit.leap(k)
LevelKit.flat(k, 260)

return LevelKit.build(k, "level01", "Level 1: Rolling Start", -80)
