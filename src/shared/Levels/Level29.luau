--!strict
-- Level 29 "Overdrive": the hard version of everything, back to back. Triangle jumps,
-- orbiting bars, saws, crumbling jumps and a split road, with just enough flat to breathe.

local LevelKit = require("../LevelKit")

local k = LevelKit.new(-40, 0)
LevelKit.flat(k, 210)
LevelKit.hint(k, -170, "OVERDRIVE: everything, back to back")
LevelKit.shard(k, -130)
-- Five triangles, one more than anywhere before.
LevelKit.triangleJumps(k, 5, { turn = 1.47 })
LevelKit.flat(k, 150)
LevelKit.shard(k, -50)
-- Crumbling ramps.
LevelKit.crumbleBridge(k, 56, 8)
LevelKit.pit(k, 44, 40, -14)
LevelKit.crumbleBridge(k, 64, 8)
LevelKit.pit(k, 44, 40, -16)
LevelKit.crumbleBridge(k, 88, -20)
LevelKit.flat(k, 130)
LevelKit.shard(k, -80)
-- A pair of orbiting bars to phase.
LevelKit.giver(k, -40)
LevelKit.orbitBar(k, 5, { height = 11, radius = 4, length = 13.5, spin = 1, orbit = -2, angle = 0.8 })
LevelKit.orbitBar(k, 50, { height = 11, radius = 4, length = 13.5, spin = -1, orbit = 2, angle = 0.2, phase = 1 })
LevelKit.flat(k, 210)
LevelKit.shard(k, -40)
-- The low road is shut: let go over the nose and fly.
LevelKit.split(k, "low")
LevelKit.flat(k, 135)
LevelKit.updraft(k, 115, 18)
LevelKit.flat(k, 60)
LevelKit.shard(k, -40)
-- Two platforms passing each other.
LevelKit.kicker(k, 40, 10)
LevelKit.platform(k, 45, -4, 60, 12, 10, 3, 0)
LevelKit.platform(k, 130, -10, 60, 12, -10, 3, 0.5)
LevelKit.pit(k, 215, 40, -18)
LevelKit.landing(k, 40, 10)
LevelKit.flat(k, 110)
LevelKit.shard(k, -40)
-- A saw row at the bottom of a hill.
LevelKit.hill(k, 110, -30)
LevelKit.flat(k, 50)
LevelKit.giver(k, -20)
for i = 0, 2 do
	LevelKit.obstacle(k, 25 + i * 27, 3, {
		kind = "saw",
		hx = 4,
		spin = 6,
		motion = { dx = 0, dy = 5, period = 1.2, phase = i / 3 },
	})
end
LevelKit.flat(k, 230)
LevelKit.bowLoop(k, 21)
LevelKit.flat(k, 40)
LevelKit.kicker(k, 50, 18)
LevelKit.pit(k, 80, 40, -10)
LevelKit.landing(k, 80, 46)
LevelKit.flat(k, 220)

return LevelKit.build(k, "level29", "Level 29: Overdrive", -80)
