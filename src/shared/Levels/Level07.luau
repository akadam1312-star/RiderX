--!strict
-- Level 7 "Saws": spinning blades, a new trick with them each time. Phase through one, then
-- two; sail over one waiting at the foot of a jump; phase a whole row and take the speed over
-- a cliff; and at the end one hangs in the middle of the jump.
-- Slopes end well before anything that moves, so there's time to see it and get ready.

local LevelKit = require("../LevelKit")

local function saw(k: LevelKit.Kit, offset: number, dy: number, r: number, bob: number, period: number, phase: number?)
	LevelKit.obstacle(k, offset, dy, {
		kind = "saw",
		hx = r,
		spin = 6,
		motion = { dx = 0, dy = bob, period = period, phase = phase },
	})
end

local k = LevelKit.new(-40, 0)

LevelKit.flat(k, 190)
LevelKit.shard(k, -110)
LevelKit.lesson(k, -160, 15, "saw", "SAWS", "Press SPACE to go through, like spikes.", "Tap PHASE to go through, like spikes.")
LevelKit.giver(k, 20)
saw(k, 60, 3, 3.5, 3, 2, 0)
LevelKit.flat(k, 190)
LevelKit.shard(k, -60)
-- One in the pit: any sensible speed carries you over it.
LevelKit.hint(k, -60, "Keep your speed: you fly right over it")
LevelKit.kicker(k, 45, 6)
LevelKit.obstacle(k, 30, -20, { kind = "saw", hx = 9, spin = 4 })
LevelKit.pit(k, 60, 60, -24)
LevelKit.landing(k, 80, 40)
LevelKit.flat(k, 130)
LevelKit.shard(k, -80)
-- Two, one up while the other is down.
LevelKit.giver(k, 10)
saw(k, 45, 3, 3.5, 4, 1.6, 0)
saw(k, 75, 3, 3.5, 4, 1.6, 0.5)
LevelKit.flat(k, 210)
LevelKit.shard(k, -70)
LevelKit.hill(k, 110, 44)
LevelKit.flat(k, 90)
-- A row, and the speed it gives you goes straight over the edge.
LevelKit.giver(k, -20)
for i = 0, 1 do
	LevelKit.obstacle(k, 15 + i * 30, 3, { kind = "saw", hx = 4, spin = 6 })
end
LevelKit.flat(k, 110)
LevelKit.shard(k, -25)
LevelKit.cliff(k, 7, 65, 40, 140, 70)
LevelKit.flat(k, 150)
LevelKit.shard(k, -60)
-- The last one is in the way in mid-air.
LevelKit.hint(k, -110, "Phase through the big one in mid-air")
LevelKit.giver(k, -20)
LevelKit.kicker(k, 45, 9)
LevelKit.obstacle(k, 34, 2, { kind = "saw", hx = 12, spin = 5 })
LevelKit.pit(k, 75, 50, -24)
LevelKit.landing(k, 95, 42)
LevelKit.flat(k, 220)

return LevelKit.build(k, "level07", "Level 7: Saws", -80)
