--!strict
-- Level 6 "Pistons": a long pit crossed on a row of platforms pumping up and down
-- out of step with each other, then a lift and a spike floor to finish.

local LevelKit = require("../LevelKit")

local k = LevelKit.new(-40, 0)
LevelKit.flat(k, 100)
LevelKit.shard(k, -50)
LevelKit.waves(k, 280, 2, 8)
LevelKit.flat(k, 40)
LevelKit.shard(k, -20)
-- Piston row across a pit
for i = 0, 4 do
	LevelKit.platform(k, 8 + i * 50, -2 - i * 2, 50, 0, 2, 2.4, i * 0.12)
end
LevelKit.gap(k, 265, -24)
LevelKit.flat(k, 30)
LevelKit.hill(k, 60, 8)
LevelKit.flat(k, 30)
LevelKit.shard(k, -10)
LevelKit.flat(k, 20)
LevelKit.kicker(k, 32, 11) -- steep enough to clear the spikes on momentum alone
LevelKit.spikes(k, 14, 3)
LevelKit.shard(k, 23, 14) -- over the spikes: grab it on the jump
LevelKit.flat(k, 110, -5) -- ease back down so the rest of the level keeps its height
LevelKit.hill(k, 120, -30)
LevelKit.flat(k, 30)
LevelKit.kicker(k, 45, 14)
LevelKit.platform(k, 45, -6, 60, 0, 10, 3)
LevelKit.platform(k, 120, -2, 60, 10, 0, 3.2, 0.25)
LevelKit.gap(k, 195, -22)
LevelKit.flat(k, 20)
LevelKit.landing(k, 45, 8)
LevelKit.flat(k, 60)
LevelKit.shard(k, -10)
LevelKit.waves(k, 280, 2, 9)
LevelKit.flat(k, 30)
LevelKit.kicker(k, 45, 14)
LevelKit.gap(k, 65, -10)
LevelKit.landing(k, 60, 30)
LevelKit.flat(k, 220)

return LevelKit.build(k, "level06", "Level 6: Pistons", -80)
