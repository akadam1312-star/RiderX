--!strict
-- Level 11 "Gauntlet": a bit of everything so far, one after the other. Saws, a sliding
-- platform, spiked cubes, pistons, spikes to time and triangles. Each phase section ends on
-- safe ground, and each spiked run has only one spiked cube, so one phase always covers it.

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

LevelKit.flat(k, 220)
LevelKit.shard(k, -60)
LevelKit.hint(k, -110, "GAUNTLET: everything you've learned so far")
LevelKit.giver(k, 0)
saw(k, 35, 3, 3.5, 3, 1.5, 0)
saw(k, 65, 3, 3.5, 3, 1.5, 0.5)
LevelKit.flat(k, 170)
LevelKit.shard(k, -40)
-- Off the edge onto a platform sliding by.
LevelKit.platform(k, 26, -20, 90, 18, 0, 4)
LevelKit.gap(k, 142, -42)
LevelKit.flat(k, 150)
LevelKit.shard(k, -80)
LevelKit.giver(k, -25)
LevelKit.cubeJumps(k, 4, { radius = 7, drop = 18, spin = -0.5, spiked = { 3 } })
LevelKit.flat(k, 110)
LevelKit.hill(k, 120, 52)
LevelKit.flat(k, 60)
LevelKit.shard(k, -20)
LevelKit.cliff(k, 7, 60, 34, 110, 52)
LevelKit.flat(k, 150)
LevelKit.shard(k, -80)
LevelKit.hint(k, -110, "No phase block here: time the popping spikes")
LevelKit.popper(k, 0, 1, 2.6)
LevelKit.flat(k, 120)
LevelKit.hill(k, 130, 60)
LevelKit.flat(k, 60)
LevelKit.shard(k, -20)
for i = 0, 2 do
	LevelKit.platform(k, 6 + i * 60, -3 - i * 5, 56, 0, 3, 2.2, i * 0.2)
end
LevelKit.gap(k, 190, -22)
LevelKit.flat(k, 200)
LevelKit.shard(k, -160)
LevelKit.hint(k, -150, "Ease off here, then hop triangle to triangle")
LevelKit.triangleJumps(k, 4, { radius = 8, gap = 12, drop = 18, spin = -0.9, turn = 0.6 })
LevelKit.flat(k, 100)
LevelKit.shard(k, -40)
LevelKit.loop(k, 14)
LevelKit.flat(k, 220)

return LevelKit.build(k, "level11", "Level 11: Gauntlet", -80)
