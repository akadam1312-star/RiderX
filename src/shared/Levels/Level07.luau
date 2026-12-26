--!strict
-- Level 7 "Saws": spinning saw blades bob across the track. Each cluster sits right after
-- a phase block, so phasing through is the way past (and the boost carries you on).
-- Slopes end well before anything that moves, so there's time to see it and get ready.

local LevelKit = require("../LevelKit")

local function saw(k: LevelKit.Kit, offset: number, dy: number, r: number, bob: number, period: number, phase: number)
	LevelKit.obstacle(k, offset, dy, {
		kind = "saw",
		hx = r,
		spin = 6,
		motion = { dx = 0, dy = bob, period = period, phase = phase },
	})
end

local k = LevelKit.new(-40, 0)
LevelKit.flat(k, 80)
LevelKit.shard(k, -40)
LevelKit.waves(k, 280, 2, 8)
LevelKit.flat(k, 100)
LevelKit.shard(k, -20)
LevelKit.lesson(k, -300, 15, "saw", "SAWS", "Press SPACE to go through, like spikes.", "Tap PHASE to go through, like spikes.")
LevelKit.giver(k, 20)
saw(k, 60, 3, 3.5, 3, 2, 0)
LevelKit.flat(k, 120)
LevelKit.hill(k, 120, -30)
LevelKit.flat(k, 100)
LevelKit.shard(k, -20)
LevelKit.giver(k, 10)
saw(k, 45, 3, 3.5, 4, 1.6, 0)
saw(k, 75, 3, 3.5, 4, 1.6, 0.5)
LevelKit.flat(k, 140)
LevelKit.shard(k, -70)
LevelKit.hill(k, 120, -30)
LevelKit.flat(k, 100)
LevelKit.giver(k, 10)
saw(k, 40, 3, 4, 0, 1, 0)
saw(k, 70, 3, 4, 0, 1, 0)
saw(k, 100, 3, 4, 0, 1, 0)
LevelKit.flat(k, 150)
LevelKit.shard(k, -75)
LevelKit.waves(k, 280, 2, 9)
LevelKit.flat(k, 40)
LevelKit.hint(k, 0, "No phase block here: time the popping spikes")
LevelKit.popper(k, 170, 2, 2.2)
LevelKit.flat(k, 210)
LevelKit.flat(k, 30)
LevelKit.kicker(k, 45, 14)
LevelKit.gap(k, 65, -10)
LevelKit.landing(k, 60, 30)
LevelKit.flat(k, 220)

return LevelKit.build(k, "level07", "Level 7: Saws", -80)
