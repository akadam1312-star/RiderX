--!strict
-- Level 9 "Spiked Cubes": rotating spiked cubes sitting on the track, some sliding back
-- and forth. Phase blocks sit just before each group.

local LevelKit = require("../LevelKit")

local function cube(k: LevelKit.Kit, offset: number, size: number, spin: number, mx: number, period: number, phase: number)
	LevelKit.obstacle(k, offset, size + 0.5, {
		kind = "box",
		hx = size,
		spin = spin,
		motion = if mx ~= 0 then { dx = mx, dy = 0, period = period, phase = phase } else nil,
	})
end

local k = LevelKit.new(-40, 0)
LevelKit.flat(k, 80)
LevelKit.shard(k, -40)
LevelKit.waves(k, 280, 2, 8)
LevelKit.flat(k, 40)
LevelKit.hint(k, 0, "Spiked cubes block the track: phase through")
LevelKit.giver(k, 20)
cube(k, 60, 3, 1.5, 0, 1, 0)
cube(k, 90, 3, -1.5, 0, 1, 0)
LevelKit.flat(k, 130)
LevelKit.shard(k, -65)
LevelKit.hill(k, 120, -30)
LevelKit.flat(k, 40)
LevelKit.giver(k, 10)
cube(k, 50, 3, 2, 12, 1.8, 0)
cube(k, 95, 3, -2, 12, 1.8, 0.5)
LevelKit.flat(k, 150)
LevelKit.shard(k, -75)
LevelKit.hill(k, 120, -30)
LevelKit.flat(k, 40)
LevelKit.giver(k, 10)
LevelKit.spikes(k, 35, 2)
cube(k, 60, 3.5, 1.2, 0, 1, 0)
LevelKit.spikes(k, 75, 2)
cube(k, 100, 3.5, -1.2, 0, 1, 0)
LevelKit.flat(k, 150)
LevelKit.shard(k, -75)
LevelKit.flat(k, 30)
LevelKit.hint(k, 0, "No phase block here: time the popping spikes")
LevelKit.popper(k, 20, 3, 1.6)
LevelKit.flat(k, 60)
LevelKit.waves(k, 280, 2, 9)
LevelKit.flat(k, 80)
LevelKit.shard(k, -40)
LevelKit.giver(k, 10)
cube(k, 45, 3, 2.5, 15, 1.4, 0)
cube(k, 80, 3, 2.5, 15, 1.4, 0.33)
cube(k, 115, 3, 2.5, 15, 1.4, 0.66)
LevelKit.flat(k, 160)
LevelKit.kicker(k, 45, 14)
LevelKit.gap(k, 65, -10)
LevelKit.landing(k, 60, 30)
LevelKit.flat(k, 220)

return LevelKit.build(k, "level09", "Level 9: Spiked Cubes", -80)
