--!strict
-- Daily level example "The Tower": almost no distance, all height. Fold back and forth up
-- the outside, then straight up a wall with saws sliding across it: let go to wait for a
-- gap and gravity drags you down. Jump across the top and fold back down the far side.

local LevelKit = require("../../LevelKit")

local k = LevelKit.new(-40, 0)
LevelKit.flat(k, 120)
LevelKit.hint(k, -110, "THE TOWER: hold to climb it. Never let go on a fold")
local footX = k.x
LevelKit.switchback(k, 2)
LevelKit.hint(k, -60, "SAWS ON THE WALL: ease off to wait, but gravity pulls you down")
LevelKit.sawWall(k, 150, {
	{ up = 38, period = 3, phase = 0.3 },
	{ up = 84, period = 2.6, phase = 0.5 },
	{ up = 128, period = 2.8, phase = 0 },
})
LevelKit.flat(k, 40)
LevelKit.kicker(k, 36, 12)
LevelKit.gap(k, 46, -8)
LevelKit.landing(k, 50, 18)
LevelKit.flat(k, 70)
LevelKit.paperclip(k)
LevelKit.flat(k, 60)
LevelKit.paperclip(k)
LevelKit.flat(k, 200)

local def = LevelKit.build(k, "daily-tower", "The Tower", -80)
local zones = def.cameraZones or {}
table.insert(zones, { x0 = footX - 40, x1 = k.x - 260, distance = 135, lower = 6 })
def.cameraZones = zones
return def
