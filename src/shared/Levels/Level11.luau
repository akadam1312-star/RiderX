--!strict
-- Level 11 "Gauntlet": a bit of everything. Saws to phase through, a sliding
-- platform, spiked square bridges, pop-up spikes to time and triangle jumps.
-- Every phase section ends on safe ground, and each spiked bridge has only one
-- spiked square, so one phase always covers it.

local LevelKit = require("../LevelKit")

local function saw(k: LevelKit.Kit, offset: number, bob: number, period: number, phase: number)
	LevelKit.obstacle(k, offset, 3, {
		kind = "saw",
		hx = 3.5,
		spin = 6,
		motion = { dx = 0, dy = bob, period = period, phase = phase },
	})
end

local k = LevelKit.new(-40, 0)
LevelKit.flat(k, 80)
LevelKit.shard(k, -40)
LevelKit.waves(k, 280, 2, 8)
LevelKit.flat(k, 40)
LevelKit.shard(k, -20)
LevelKit.hint(k, 0, "Last one. Everything you've learned")
LevelKit.giver(k, 20)
saw(k, 55, 3, 1.5, 0)
saw(k, 85, 3, 1.5, 0.5)
LevelKit.flat(k, 170)
LevelKit.shard(k, -60)
LevelKit.hill(k, 120, -30)
LevelKit.flat(k, 30)
LevelKit.kicker(k, 40, 10)
LevelKit.platform(k, 60, -4, 80, 20, 0, 4)
LevelKit.gap(k, 175, -16)
LevelKit.flat(k, 100)
LevelKit.giver(k, -25)
LevelKit.rotorBridge(k, 6, { spiked = { 3 }, spin = 0.5 })
LevelKit.flat(k, 150)
LevelKit.shard(k, -75)
LevelKit.waves(k, 280, 2, 8)
LevelKit.flat(k, 30)
LevelKit.hint(k, 0, "No phase block here: time the popping spikes")
LevelKit.popper(k, 20, 2, 2.4)
LevelKit.flat(k, 120)
LevelKit.shard(k, -40)
LevelKit.hill(k, 120, -30)
-- Long flat run-out after the slope: room to ease off and time the first triangle.
LevelKit.flat(k, 170)
LevelKit.hint(k, -110, "Ease off here, then hop triangle to triangle")
LevelKit.triangleJumps(k, 4)
LevelKit.flat(k, 110)
LevelKit.giver(k, -25)
LevelKit.rotorBridge(k, 6, { spiked = { 4 }, spin = 0.5 })
LevelKit.flat(k, 160)
LevelKit.kicker(k, 45, 14)
LevelKit.gap(k, 65, -10)
LevelKit.landing(k, 60, 30)
LevelKit.flat(k, 220)

return LevelKit.build(k, "level11", "Level 11: Gauntlet", -80)
