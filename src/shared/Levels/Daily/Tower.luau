--!strict
-- Daily level example "The Tower": almost no distance, all height. Fold back and forth up
-- the outside of a tower, ride over the top, and fold back down the other side.

local LevelKit = require("../../LevelKit")

local k = LevelKit.new(-40, 0)
LevelKit.flat(k, 150)
LevelKit.hint(k, -120, "THE TOWER: hold to climb it. Never let go on a fold")
local footX = k.x
LevelKit.switchback(k, 3)
LevelKit.flat(k, 50)
LevelKit.kicker(k, 36, 12)
LevelKit.gap(k, 46, -8)
LevelKit.landing(k, 50, 18)
LevelKit.flat(k, 70)
LevelKit.paperclip(k)
LevelKit.flat(k, 60)
LevelKit.paperclip(k)
LevelKit.flat(k, 220)

local def = LevelKit.build(k, "daily-example-3", "The Tower", -80)
local zones = def.cameraZones or {}
table.insert(zones, { x0 = footX - 40, x1 = k.x - 260, distance = 135, lower = 6 })
def.cameraZones = zones
return def
