--!strict
-- Level 9 "Spiked Squares": some of the turning cubes carry spikes now. Grab the phase block
-- before each run and phase through the spiked one; the last one hangs in the middle of a jump.

local LevelKit = require("../LevelKit")

local k = LevelKit.new(-40, 0)

LevelKit.flat(k, 250)
LevelKit.shard(k, -210)
LevelKit.lesson(k, -240, -45, "square", "SPIKED SQUARES", "Don't land on one. Phase through it.")
LevelKit.giver(k, -25)
LevelKit.cubeJumps(k, 4, { radius = 7, drop = 18, spin = -0.5, spiked = { 2 }, turn = 1.2 })
LevelKit.flat(k, 130)
LevelKit.shard(k, -20)
LevelKit.hill(k, 110, 48)
LevelKit.flat(k, 170)
LevelKit.hint(k, -140, "No block for this one: time the triangle jumps")
LevelKit.triangleJumps(k, 4, { radius = 8, gap = 12, drop = 19, spin = -0.9, turn = 0.9 })
LevelKit.flat(k, 100)
LevelKit.shard(k, -40)
LevelKit.cliff(k, 7, 55, 26, 95, 46)
LevelKit.flat(k, 130)
LevelKit.shard(k, -70)
-- Hop two, then the spiked one.
LevelKit.giver(k, -25)
LevelKit.cubeJumps(k, 5, { radius = 7, drop = 18, spin = -0.5, spiked = { 3 } })
LevelKit.flat(k, 150)
LevelKit.shard(k, -60)
LevelKit.hill(k, 110, 48)
LevelKit.flat(k, 100)
LevelKit.hint(k, -90, "Straight through the middle: phase in mid-air")
LevelKit.giver(k, -20)
LevelKit.kicker(k, 45, 8)
LevelKit.rotor(k, 38, -2, 12.5, 4, -0.8, { spiked = true })
LevelKit.pit(k, 80, 60, -28)
LevelKit.landing(k, 100, 46)
LevelKit.flat(k, 220)

return LevelKit.build(k, "level09", "Level 9: Spiked Squares", -80)
