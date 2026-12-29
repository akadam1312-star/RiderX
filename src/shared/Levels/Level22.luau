--!strict
-- Level 22 "Freefall": down, down, down. Each drop is bigger than the last, and each
-- landing leaves a little less room before the next edge.

local LevelKit = require("../LevelKit")

local k = LevelKit.new(-40, 0)
LevelKit.flat(k, 140)
LevelKit.hint(k, -100, "FREEFALL: flip all the way down, land on the slope")
LevelKit.shard(k, -40)
local zones = {}
-- Off a lip, `fall` studs of nothing, and a long steep landing.
local function drop(lip: number, gap: number, fall: number, len: number, slope: number, distance: number)
	local x0 = k.x
	LevelKit.kicker(k, 45, lip)
	LevelKit.gap(k, gap, -fall)
	LevelKit.landing(k, len, slope)
	table.insert(zones, { x0 = x0, x1 = k.x - len * 0.4, distance = distance, lower = distance * 0.2 })
end
drop(7, 80, 40, 110, 60, 100)
LevelKit.flat(k, 100)
LevelKit.shard(k, -40)
drop(8, 90, 70, 150, 85, 120)
LevelKit.flat(k, 90)
LevelKit.shard(k, -40)
-- The road folds under itself: follow it down, or let go and take the whole drop at once.
LevelKit.paperclip(k)
LevelKit.flat(k, 100)
LevelKit.shard(k, -40)
-- Down onto crumbling track.
LevelKit.kicker(k, 45, 8)
LevelKit.pit(k, 80, 90, -45)
LevelKit.crumbleBridge(k, 130, -50)
LevelKit.flat(k, 110)
LevelKit.shard(k, -40)
drop(8, 100, 100, 210, 120, 145)
LevelKit.flat(k, 90)
LevelKit.shard(k, -40)
-- And the biggest one last.
drop(9, 120, 150, 300, 165, 170)
LevelKit.flat(k, 260)

local def = LevelKit.build(k, "level22", "Level 22: Freefall", -80)
def.cameraZones = zones
return def
