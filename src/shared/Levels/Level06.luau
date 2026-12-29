--!strict
-- Level 6 "Pistons": ground that pumps up and down. One big piston to drop onto, a whole
-- row of them out of step, a staircase of them going down, and a loop to finish.

local LevelKit = require("../LevelKit")

local k = LevelKit.new(-40, 0)

LevelKit.flat(k, 130)
LevelKit.shard(k, -40)
-- One, just below the edge: drive off and land on it, like the lifts in level 4.
LevelKit.platform(k, 4, -20, 85, 0, 6, 2.4)
LevelKit.gap(k, 93, -42)
LevelKit.flat(k, 70)
LevelKit.hill(k, 100, 34)
LevelKit.flat(k, 60)
LevelKit.shard(k, -20)
-- A road made of them, rolling under you.
LevelKit.hint(k, -40, "Stay on the gas across the pistons")
for i = 0, 4 do
	LevelKit.platform(k, 8 + i * 50, -2 - i * 2, 50, 0, 2, 2.4, i * 0.12)
end
LevelKit.gap(k, 265, -24)
LevelKit.flat(k, 70)
LevelKit.shard(k, -20)
-- Room for a flip or two.
LevelKit.cliff(k, 7, 55, 26, 95, 46)
LevelKit.flat(k, 90)
LevelKit.shard(k, -30)
-- Down the stairs, every step on its own beat.
for i = 0, 2 do
	LevelKit.platform(k, 4 + i * 84, -20 - i * 21, 76, 0, 6, 2.6, i * 0.33)
end
LevelKit.gap(k, 260, -82)
LevelKit.flat(k, 100)
LevelKit.shard(k, -30)
LevelKit.loop(k, 13)
LevelKit.flat(k, 230)

return LevelKit.build(k, "level06", "Level 6: Pistons", -80)
