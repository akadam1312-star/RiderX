--!strict
-- Level 1 "Rolling Start": easy hills, two jumps, one short spike floor.

local LevelKit = require("../LevelKit")

local k = LevelKit.new(-40, 0)
LevelKit.flat(k, 80)
LevelKit.shard(k, -40)
LevelKit.waves(k, 280, 2, 8)
LevelKit.flat(k, 30)
LevelKit.kicker(k, 45, 12)
LevelKit.gap(k, 45, 8)
LevelKit.landing(k, 45, 20)
LevelKit.flat(k, 60)
LevelKit.shard(k, -15)
LevelKit.waves(k, 280, 2, 8)
LevelKit.flat(k, 40)
LevelKit.shard(k, -20)
LevelKit.hint(k, 0, "Jump the spikes off the ramp. Save your phase.")
LevelKit.flat(k, 40)
LevelKit.shard(k, -20)
LevelKit.kicker(k, 32, 11) -- steep enough to clear the spikes on momentum alone
LevelKit.spikes(k, 14, 3)
LevelKit.shard(k, 23, 14) -- over the spikes: grab it on the jump
LevelKit.flat(k, 110, -5) -- ease back down so the rest of the level keeps its height
LevelKit.hill(k, 80, 20)
LevelKit.flat(k, 30)
LevelKit.kicker(k, 40, 10)
LevelKit.gap(k, 55, -5)
LevelKit.landing(k, 60, 35)
LevelKit.flat(k, 220)

return LevelKit.build(k, "level01", "Level 1: Rolling Start", -80)
