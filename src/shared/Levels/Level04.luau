--!strict
-- Level 4 "Lifts": gaps bridged by platforms that rise and fall. This is the first moving
-- ground in the game, so every lift is reached off a long flat and moves below it: drive off
-- the edge and land on it. The first can't be mistimed; the two after it only want a look.

local LevelKit = require("../LevelKit")

local k = LevelKit.new(-40, 0)
LevelKit.flat(k, 100)
LevelKit.shard(k, -50)
LevelKit.lesson(k, -20, 395, "lift", "MOVING PLATFORMS", "Drive off the edge and land on it.")
LevelKit.waves(k, 280, 2, 8)
LevelKit.flat(k, 150)
LevelKit.shard(k, -60)
-- Lift 1: always lower than the road before it and higher than the road after it
LevelKit.platform(k, 8, -8, 110, 0, 5, 3)
LevelKit.gap(k, 126, -16)
LevelKit.flat(k, 100)
LevelKit.shard(k, -50)
LevelKit.waves(k, 280, 2, 8)
LevelKit.flat(k, 150)
-- Lift 2, then lift 3 a little lower, going the other way
LevelKit.platform(k, 8, -8, 90, 0, 6, 3)
LevelKit.platform(k, 106, -17, 90, 0, 6, 3, 0.5)
LevelKit.gap(k, 204, -26)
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
