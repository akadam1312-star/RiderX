--!strict
-- Level 12 "Bow Loops": big loops hanging over spike pits (hold the throttle all the
-- way round or fall onto the spikes), jumps over pits, and platforms sliding
-- diagonally.

local LevelKit = require("../LevelKit")

local k = LevelKit.new(-40, 0)
LevelKit.flat(k, 120)
LevelKit.hint(k, -60, "BOW LOOP: hold the throttle all the way round!", "BOW LOOP: keep holding all the way round!")
LevelKit.shard(k, -30)
LevelKit.bowLoop(k, 18)
LevelKit.flat(k, 60)
LevelKit.shard(k, -20)
-- Jumps over pits
for _ = 1, 2 do
	LevelKit.kicker(k, 30, 8)
	LevelKit.pit(k, 45, 30, -8)
	LevelKit.landing(k, 30, 10)
	LevelKit.flat(k, 40)
end
LevelKit.shard(k, -15)
LevelKit.flat(k, 40)
-- Diagonal lift across a pit
LevelKit.kicker(k, 40, 10)
LevelKit.platform(k, 40, -4, 75, 10, 8, 3.2)
LevelKit.pit(k, 125, 40, -8)
LevelKit.landing(k, 40, 14)
LevelKit.flat(k, 80)
LevelKit.shard(k, -20)
LevelKit.bowLoop(k, 19)
LevelKit.flat(k, 30)
LevelKit.kicker(k, 45, 14)
LevelKit.gap(k, 65, -10)
LevelKit.landing(k, 65, 35)
LevelKit.flat(k, 60)
-- Two platforms passing each other on diagonals
LevelKit.kicker(k, 40, 10)
LevelKit.platform(k, 45, -4, 60, 12, 10, 3, 0)
LevelKit.platform(k, 130, -10, 60, 12, -10, 3, 0.5)
LevelKit.pit(k, 215, 40, -18)
LevelKit.landing(k, 40, 10)
LevelKit.flat(k, 80)
LevelKit.shard(k, -30)
LevelKit.bowLoop(k, 21)
LevelKit.flat(k, 220)

return LevelKit.build(k, "level12", "Level 12: Bow Loops", -80)
