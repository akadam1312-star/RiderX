--!strict
-- Daily level "Green Light": spikes that pop up and sink back like traffic lights, one in
-- each dip, with a hill before every one. You have no brakes, so the hills are how you
-- wait: let go on the way up and you crawl over the top, hold and you make the green.

local LevelKit = require("../../LevelKit")
local Types = require("../../Types")

local LIGHTS = 5

local function build(pick: (number, number, number) -> number): Types.LevelDef
	local k = LevelKit.new(-40, 0)
	LevelKit.flat(k, 100)
	LevelKit.hint(k, -110, "GREEN LIGHT: hold to make it, or let go uphill to wait")
	for i = 1, LIGHTS do
		LevelKit.hill(k, 60, 14)
		LevelKit.hill(k, 55, -15)
		-- Like LevelKit.popper, but down for half the time.
		LevelKit.obstacle(k, 28, -2.2, {
			kind = "box",
			hx = 6,
			hy = 2.5,
			motion = { dx = 0, dy = 3.5, period = pick(2.4, 2.2, 2.8), phase = pick(i * 0.37 % 1, 0, 1) },
		})
		LevelKit.flat(k, 70)
	end
	LevelKit.flat(k, 50)
	LevelKit.kicker(k, 45, 14)
	LevelKit.gap(k, 60, -10)
	LevelKit.landing(k, 60, 30)
	LevelKit.flat(k, 180)
	return LevelKit.build(k, "daily", "Green Light", -80)
end

return {
	key = "greenlight",
	name = "Green Light",
	tip = "Spikes on a timer. Let go uphill to wait",
	build = build,
}
