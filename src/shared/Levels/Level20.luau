--!strict
-- Level 20 "Skylift": climbing. Lifts, updrafts and diagonal platforms carry you higher
-- and higher over spike pits, and at the top there is only one way back: a long float
-- down off the edge.

local LevelKit = require("../LevelKit")

local k = LevelKit.new(-40, 0)
LevelKit.flat(k, 140)
LevelKit.hint(k, -100, "SKYLIFT: ride everything that goes up")
LevelKit.shard(k, -40)
local climbX = k.x
-- A lift that tops out level with the next ledge.
LevelKit.kicker(k, 40, 10)
LevelKit.platform(k, 38, -4, 80, 0, 7, 3)
LevelKit.pit(k, 122, 40, -9)
LevelKit.flat(k, 90)
LevelKit.shard(k, -40)
LevelKit.updraft(k, 110, 18)
LevelKit.flat(k, 50)
LevelKit.shard(k, -20)
-- Two diagonal platforms, one after the other.
LevelKit.kicker(k, 40, 12)
LevelKit.platform(k, 42, -4, 72, 10, 8, 3, 0)
LevelKit.platform(k, 132, -14, 78, 10, 8, 3, 0.15)
LevelKit.pit(k, 222, 50, -30)
LevelKit.flat(k, 90)
LevelKit.shard(k, -40)
-- Double updraft: the second one starts as soon as you're down.
LevelKit.updraft(k, 115, 20)
LevelKit.updraft(k, 115, 20)
LevelKit.flat(k, 60)
LevelKit.hill(k, 160, 45)
LevelKit.flat(k, 90)
LevelKit.shard(k, -40)
LevelKit.hint(k, -60, "Top of the world. Now float home")
local topX = k.x
-- Over the edge: low gravity first, then real gravity takes over.
LevelKit.kicker(k, 45, 12)
LevelKit.zone(k, 6, 110, -40, 60, 0.35)
LevelKit.gap(k, 170, -60)
LevelKit.landing(k, 190, 100)
LevelKit.flat(k, 240)

local def = LevelKit.build(k, "level20", "Level 20: Skylift", -80)
def.cameraZones = {
	{ x0 = climbX, x1 = topX, distance = 100, lower = 8 },
	{ x0 = topX, x1 = topX + 330, distance = 150, lower = 35 },
}
return def
