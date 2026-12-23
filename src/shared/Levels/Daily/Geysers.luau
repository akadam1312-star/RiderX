--!strict
-- Daily level "Geysers": the way up is to be blown there. Each geyser throws you out of a
-- pit and through a hole in the spikes above it, and the holes sit at different heights. You can't
-- steer in the air, so the speed you go in with decides where you come out.

local LevelKit = require("../../LevelKit")
local Types = require("../../Types")

local function build(pick: (number, number, number) -> number): Types.LevelDef
	local k = LevelKit.new(-40, 0)
	LevelKit.flat(k, 140)
	LevelKit.hint(k, -120, "GEYSERS: your speed going in decides where you come out")
	-- The slower you go in, the longer it blows and the higher you come out. So a high hole
	-- wants a slow run-up and a low one wants full speed.
	local holes = {
		{ height = pick(36, 34, 38), opening = 22 },
		{ height = pick(43, 42, 43.5), opening = 14 }, -- slow
		{ height = pick(33.5, 33, 35), opening = 14 }, -- fast
	}
	for _, hole in holes do
		LevelKit.flat(k, 60)
		LevelKit.kicker(k, 30, 4)
		LevelKit.zone(k, 10, 75, -40, 32, -0.45)
		LevelKit.slot(k, 92, hole.height, hole.opening)
		LevelKit.pit(k, 110, 40, 24)
		LevelKit.flat(k, 110)
	end
	-- Off the top, all the way back down.
	LevelKit.kicker(k, 40, 10)
	LevelKit.gap(k, 70, -40)
	LevelKit.landing(k, 120, 60)
	LevelKit.flat(k, 180)
	return LevelKit.build(k, "daily", "Geysers", -80)
end

return {
	key = "geysers",
	name = "Geysers",
	tip = "Get blown up through the holes in the spikes",
	build = build,
}
