--!strict
-- Level 4 "Lifts": gaps bridged by platforms that rise and fall. Land on the lift,
-- ride off its end onto the next ground.

local LevelKit = require("../LevelKit")

local k = LevelKit.new(-40, 0)
LevelKit.flat(k, 100)
LevelKit.shard(k, -50)
LevelKit.lesson(k, -160, 280, "lift", "MOVING PLATFORMS", "Slow down, then go when it's level.")
LevelKit.waves(k, 280, 2, 8)
LevelKit.flat(k, 30)
LevelKit.shard(k, -10)
LevelKit.kicker(k, 40, 10)
-- Lift 1
LevelKit.platform(k, 40, -4, 70, 0, 6, 3)
LevelKit.gap(k, 125, -8)
LevelKit.landing(k, 40, 14)
LevelKit.flat(k, 80)
LevelKit.shard(k, -15)
LevelKit.waves(k, 280, 2, 8)
LevelKit.flat(k, 30)
LevelKit.kicker(k, 40, 12)
-- Lift 2, then lift 3 a little lower
LevelKit.platform(k, 40, -2, 60, 0, 8, 2.6)
LevelKit.platform(k, 115, -10, 60, 0, 8, 2.6, 0.5)
LevelKit.gap(k, 190, -18)
LevelKit.landing(k, 45, 14)
LevelKit.flat(k, 60)
LevelKit.shard(k, -10)
LevelKit.flat(k, 30)
LevelKit.kicker(k, 32, 11) -- steep enough to clear the spikes on momentum alone
LevelKit.spikes(k, 14, 3)
LevelKit.shard(k, 23, 14) -- over the spikes: grab it on the jump
LevelKit.flat(k, 110, -5) -- ease back down so the rest of the level keeps its height
LevelKit.flat(k, 40) -- run-up to the next kicker
LevelKit.kicker(k, 45, 14)
LevelKit.gap(k, 65, -10)
LevelKit.landing(k, 60, 30)
LevelKit.flat(k, 220)

return LevelKit.build(k, "level04", "Level 4: Lifts", -80)
