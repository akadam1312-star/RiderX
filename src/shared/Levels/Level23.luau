--!strict
-- Level 23 "Moonwalk": low gravity over things you'd normally rush. Float between
-- drifting platforms, over a saw, across a triangle field, and ride an updraft out.

local LevelKit = require("../LevelKit")

local k = LevelKit.new(-40, 0)
LevelKit.flat(k, 150)
LevelKit.hint(k, -110, "MOONWALK: long floats, small targets")
LevelKit.shard(k, -40)
-- Float to a single island, then float again.
LevelKit.kicker(k, 45, 12)
LevelKit.zone(k, 6, 110, -30, 70, 0.4)
LevelKit.platform(k, 118, -16, 117, 0, 6, 4)
LevelKit.pit(k, 260, 50, -30)
LevelKit.landing(k, 60, 20)
LevelKit.flat(k, 120)
LevelKit.shard(k, -50)
-- Triangles with real gravity, to remind you what it feels like.
LevelKit.flat(k, 220)
LevelKit.hint(k, -160, "Ease off here, then hop triangle to triangle")
LevelKit.triangleJumps(k, 4, { turn = 1.47 })
LevelKit.flat(k, 110)
LevelKit.shard(k, -40)
-- A long float down onto crumbling track.
LevelKit.kicker(k, 45, 12)
LevelKit.zone(k, 6, 130, -30, 70, 0.35)
LevelKit.pit(k, 150, 40, -20)
LevelKit.crumbleBridge(k, 130, -34)
LevelKit.flat(k, 100)
LevelKit.shard(k, -40)
-- Updraft, then a float off the ledge it leaves you on.
LevelKit.updraft(k, 115, 18)
LevelKit.flat(k, 40)
LevelKit.floatJump(k, 170, 0.3)
LevelKit.flat(k, 110)
LevelKit.shard(k, -40)
-- One giant leap.
LevelKit.kicker(k, 50, 18)
LevelKit.zone(k, 6, 190, -50, 80, 0.3)
LevelKit.pit(k, 235, 60, -50)
LevelKit.landing(k, 130, 60)
LevelKit.flat(k, 230)

return LevelKit.build(k, "level23", "Level 23: Moonwalk", -80)
