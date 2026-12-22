--!strict
-- Daily level "The Chase": a saw the size of a house rolls down the road after you. It
-- starts slowly and gets faster, and everything on the way costs you speed: bumps, jumps,
-- spikes to hop. Every flip is a risk, because a bad landing is the end.

local LevelKit = require("../../LevelKit")
local Types = require("../../Types")

-- The saw follows a slow swing, SWING studs either side of the middle of the course: slow
-- as it sets off, fastest halfway.
local SWING = 640
local RADIUS = 20

local function build(pick: (number, number, number) -> number): Types.LevelDef
	local k = LevelKit.new(-40, 0)
	LevelKit.flat(k, 110)
	LevelKit.hint(k, -100, "RUN! Don't let the saw catch you")
	LevelKit.waves(k, 180, 3, pick(8, 6, 9))
	LevelKit.flat(k, 20)
	LevelKit.kicker(k, 40, pick(12, 9, 14))
	LevelKit.pit(k, 55, 40, -4)
	LevelKit.landing(k, 50, 16)
	LevelKit.flat(k, 50)
	-- Spikes to hop.
	LevelKit.kicker(k, 32, 11)
	LevelKit.spikes(k, 12, 2)
	LevelKit.flat(k, 110, -8)
	-- Uphill costs speed just as the saw is at its fastest.
	LevelKit.hill(k, 90, pick(16, 10, 20))
	LevelKit.flat(k, 10)
	LevelKit.kicker(k, 34, 6)
	LevelKit.pit(k, 50, 40, -14)
	LevelKit.landing(k, 60, 20)
	LevelKit.flat(k, 40)
	LevelKit.waves(k, 180, 3, pick(8, 6, 9))
	LevelKit.flat(k, 170)
	local def = LevelKit.build(k, "daily", "The Chase", -80)

	local period = pick(47, 45, 49)
	def.obstacles = {
		{
			kind = "saw",
			x = def.finishX / 2 + 10,
			y = 10,
			hx = RADIUS,
			hy = RADIUS,
			spin = -5,
			motion = { dx = SWING, dy = 0, period = period, phase = -0.215 },
		},
	}
	def.cameraZones = { { x0 = -40, x1 = def.finishX, distance = 105 } }
	return def
end

return {
	key = "chase",
	name = "The Chase",
	tip = "A giant saw is right behind you. Run",
	build = build,
}
