--!strict
-- Level 17 "Orbit": spiked bars that swing round in circles. Watch the gap underneath,
-- ease off or go for it. The first ones have a phase block in case you get it wrong; the
-- later ones are timing only, with jumps in between to throw your rhythm off.

local LevelKit = require("../LevelKit")
local TrickyPieces = require("../TrickyPieces")

local k = LevelKit.new(-40, 0)
LevelKit.flat(k, 130)
LevelKit.shard(k, -50)
LevelKit.lesson(k, -190, -10, "bar", "SPINNING BARS", "Let go to wait. Go under when it lifts.")
LevelKit.giver(k, -10)
LevelKit.orbitBar(k, 45, { height = 11, radius = 4, length = 13.5, spin = 1, orbit = -2, angle = 0.8 })
LevelKit.flat(k, 170)
LevelKit.kicker(k, 45, 9)
LevelKit.pit(k, 62, 50, -20)
LevelKit.landing(k, 80, 38)
LevelKit.flat(k, 110)
LevelKit.shard(k, -20)
LevelKit.waves(k, 200, 2, 7)
-- No block here: a wide, slow bar you can read from far off.
LevelKit.flat(k, 100)
LevelKit.hint(k, -90, "No block this time. Ease off and pick your moment")
LevelKit.spinBar(k, 40, 9, 17, 1.1)
LevelKit.flat(k, 120)
LevelKit.shard(k, -30)
-- A bowl to get the speed back, thrown out over a pit.
LevelKit.bowl(k, 20, 40, 42)
LevelKit.pit(k, 48, 40, -8)
LevelKit.landing(k, 60, 25)
LevelKit.flat(k, 120)
LevelKit.orbitBar(k, 0, { height = 11, radius = 4, length = 13.5, spin = -1.2, orbit = 1.7, angle = 0.3, phase = 2 })
LevelKit.flat(k, 110)
LevelKit.shard(k, -40)
LevelKit.flat(k, 120)
-- One that doesn't move at all, right across the top of a jump.
LevelKit.hint(k, -170, "Too fast and you hit the bar: ease off, hop under")
TrickyPieces.lowBridge(k)
LevelKit.flat(k, 110)
-- Two of them close enough for one phase.
LevelKit.giver(k, -10)
LevelKit.orbitBar(k, 40, { height = 11, radius = 4, length = 13.5, spin = 1, orbit = -2, angle = 0.8 })
LevelKit.orbitBar(k, 85, { height = 11, radius = 4, length = 13.5, spin = -1, orbit = 2, angle = 0.2, phase = 1 })
LevelKit.flat(k, 150)
LevelKit.shard(k, -60)
LevelKit.loop(k, 14)
LevelKit.flat(k, 90)
-- And one big slow one in front of the finish, with the phase used up.
LevelKit.hint(k, -80, "Last one. Watch it, then go")
LevelKit.spinBar(k, 40, 9, 17, -1.2, 0.6)
LevelKit.flat(k, 220)

return LevelKit.build(k, "level17", "Level 17: Orbit", -80)
