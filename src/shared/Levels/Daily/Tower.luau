--!strict
-- Daily level "The Tower": almost no distance, all height. Fold back and forth up
-- the outside, then straight up a wall with saws sliding across it: let go to wait for a
-- gap and gravity drags you down. Jump across the top and fold back down the far side.

local LevelKit = require("../../LevelKit")
local Types = require("../../Types")

local function build(pick: (number, number, number) -> number): Types.LevelDef
	local k = LevelKit.new(-40, 0)
	LevelKit.flat(k, 120)
	LevelKit.hint(k, -110, "THE TOWER: hold to climb it. Never let go on a fold")
	local footX = k.x
	LevelKit.switchback(k, 2)
	LevelKit.hint(k, -60, "SAWS ON THE WALL: ease off to wait, but gravity pulls you down")
	LevelKit.sawWall(k, 150, {
		{ up = 38, period = pick(3, 2.7, 3.4), phase = pick(0.3, 0, 1) },
		{ up = 84, period = pick(2.6, 2.5, 3.2), phase = pick(0.5, 0, 1) },
		{ up = 128, period = pick(2.8, 2.5, 3.2), phase = pick(0, 0, 1) },
	})
	LevelKit.flat(k, 40)
	LevelKit.kicker(k, 36, pick(12, 9, 14))
	LevelKit.gap(k, pick(46, 40, 52), -8)
	LevelKit.landing(k, 50, 18)
	LevelKit.flat(k, 70)
	LevelKit.paperclip(k)
	LevelKit.flat(k, 60)
	LevelKit.paperclip(k)
	LevelKit.flat(k, 200)

	local def = LevelKit.build(k, "daily", "The Tower", -80)
	local zones = def.cameraZones or {}
	table.insert(zones, { x0 = footX - 40, x1 = k.x - 260, distance = 135, lower = 6 })
	def.cameraZones = zones
	return def
end

return {
	key = "tower",
	name = "The Tower",
	tip = "Climb it, dodge the saws on the wall",
	build = build,
}
