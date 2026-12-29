--!strict
-- Level 12 "Bow Loops": big loops hanging over spike pits (hold the throttle all the
-- way round or fall onto the spikes), with diagonal platforms and long falls between.

local LevelKit = require("../LevelKit")

local k = LevelKit.new(-40, 0)

LevelKit.flat(k, 170)
LevelKit.lesson(k, -190, -25, "loop", "BOW LOOP", "Keep holding all the way round.")
LevelKit.shard(k, -30)
LevelKit.bowLoop(k, 18)
LevelKit.flat(k, 60)
LevelKit.shard(k, -20)
-- Two pits in a row, landing to landing.
LevelKit.kicker(k, 32, 5)
LevelKit.pit(k, 42, 50, -16)
LevelKit.landing(k, 48, 20)
LevelKit.flat(k, 34)
LevelKit.kicker(k, 32, 5)
LevelKit.pit(k, 48, 50, -18)
LevelKit.landing(k, 56, 24)
LevelKit.flat(k, 80)
LevelKit.shard(k, -20)
LevelKit.bowLoop(k, 20)
LevelKit.flat(k, 60)
LevelKit.shard(k, -25)
-- A platform that swings up past you on a slant.
LevelKit.platform(k, 14, -20, 76, 12, 9, 3.2)
LevelKit.pit(k, 118, 70, -44)
LevelKit.flat(k, 90)
LevelKit.shard(k, -30)
LevelKit.hill(k, 110, 44)
LevelKit.flat(k, 50)
-- Two of them crossing.
LevelKit.platform(k, 14, -20, 70, 10, 8, 3, 0)
LevelKit.platform(k, 108, -42, 74, 10, -8, 3, 0.5)
LevelKit.pit(k, 206, 100, -66)
LevelKit.flat(k, 100)
LevelKit.shard(k, -40)
-- Round the biggest one and straight off a cliff.
LevelKit.bowLoop(k, 22)
LevelKit.flat(k, 45)
LevelKit.cliff(k, 7, 70, 50, 140, 70)
LevelKit.flat(k, 220)

return LevelKit.build(k, "level12", "Level 12: Bow Loops", -80)
