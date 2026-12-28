--!strict
-- Level 24 "Sawmill": saws everywhere, and a phase block before every row. Each row is
-- shaped differently (bobbing, sliding, stacked), and the speed you get out of a phase is
-- what you jump the next pit with once you've got it back under control.

local LevelKit = require("../LevelKit")
local TrickyPieces = require("../TrickyPieces")
local Types = require("../Types")

local function saw(k: LevelKit.Kit, offset: number, dy: number, r: number, motion: Types.Motion?)
	LevelKit.obstacle(k, offset, dy, { kind = "saw", hx = r, spin = 6, motion = motion })
end

local k = LevelKit.new(-40, 0)
LevelKit.flat(k, 120)
LevelKit.hint(k, -80, "SAWMILL: grab the block, phase through the row")
LevelKit.shard(k, -30)
LevelKit.giver(k, 0)
saw(k, 40, 3, 4, { dx = 0, dy = 4, period = 1.4 })
saw(k, 65, 3, 4, { dx = 0, dy = 4, period = 1.4, phase = 0.5 })
LevelKit.flat(k, 200)
LevelKit.shard(k, -50)
LevelKit.kicker(k, 45, 10)
LevelKit.pit(k, 60, 50, -18)
LevelKit.landing(k, 75, 36)
LevelKit.flat(k, 100)
-- Sliding saws that sweep the floor.
LevelKit.giver(k, -10)
saw(k, 45, 3, 4.5, { dx = 12, dy = 0, period = 2 })
saw(k, 75, 3, 4.5, { dx = -12, dy = 0, period = 2 })
LevelKit.flat(k, 210)
LevelKit.shard(k, -60)
LevelKit.hill(k, 120, -32)
LevelKit.flat(k, 60)
-- A giant saw hanging in the middle of a jump: phase through it in the air.
LevelKit.hint(k, -50, "Phase through the big one in mid-air")
LevelKit.giver(k, -20)
LevelKit.kicker(k, 45, 14)
saw(k, 36, 6, 11, nil)
LevelKit.pit(k, 75, 40, -12)
LevelKit.landing(k, 80, 38)
LevelKit.flat(k, 170)
-- Humps running under a row of saws: hold to stay down, or lose your head.
LevelKit.flat(k, 60)
LevelKit.shard(k, -30)
LevelKit.hint(k, -90, "Low ceiling. Hug the humps, or phase it")
LevelKit.humps(k, 3)
LevelKit.flat(k, 130)
LevelKit.shard(k, -15)
LevelKit.flat(k, 60)
LevelKit.hint(k, -150, "Ease off and hop under the saw")
TrickyPieces.lowBridge(k, "saw")
LevelKit.flat(k, 60)
-- A wall with a saw sliding across it. Wait at the bottom, or time it on the way up.
LevelKit.flat(k, 70)
LevelKit.hint(k, -60, "Up the wall! Let go for a moment if the saw's in the way")
LevelKit.sawWall(k, 95, { { up = 42, period = 3, phase = 0.3 }, { up = 80, period = 2.6, phase = 0.6 } })
LevelKit.flat(k, 30)
LevelKit.landing(k, 160, 80)
LevelKit.flat(k, 110)
LevelKit.shard(k, -40)
-- The full row: three in a line, one of them huge.
LevelKit.giver(k, -10)
saw(k, 35, 3, 4, { dx = 0, dy = 5, period = 1.2 })
saw(k, 62, 2, 7, nil)
saw(k, 90, 3, 4, { dx = 0, dy = 5, period = 1.2, phase = 0.5 })
LevelKit.flat(k, 230)
LevelKit.cliff(k, 9, 80, 60, 150, 76)
LevelKit.flat(k, 220)

return LevelKit.build(k, "level24", "Level 24: Sawmill", -80)
