--!strict
-- Daily level "Heavy Light": the air keeps changing weight. Light air carries you
-- over gaps you could never jump, heavy air drops you like a stone right behind a row of
-- spikes, and the last jump is both: float over the saw, then get slammed down behind it.
-- One more row of spikes on the way needs a phase.

local LevelKit = require("../../LevelKit")
local Types = require("../../Types")

local HEAVY = 2.4
local LIGHT = 0.3

local function build(pick: (number, number, number) -> number): Types.LevelDef
	local k = LevelKit.new(-40, 0)
	LevelKit.flat(k, 140)
	LevelKit.hint(k, -120, "Light air floats you, heavy air slams you down")
	-- Light: far too wide for a normal jump.
	LevelKit.kicker(k, 45, pick(12, 10, 14))
	LevelKit.zone(k, 6, 120, -30, 70, LIGHT)
	LevelKit.pit(k, 145, 40, -18)
	LevelKit.landing(k, 70, 30)
	LevelKit.flat(k, 60)
	-- Phase through these.
	LevelKit.giver(k, -10)
	LevelKit.spikes(k, 34, 3)
	LevelKit.flat(k, 170)
	-- Heavy: a big ramp that hardly gets you off the ground. Don't start a flip you can't end.
	LevelKit.kicker(k, 60, pick(22, 17, 24))
	LevelKit.zone(k, 4, 90, -60, 70, HEAVY)
	LevelKit.gap(k, 20, -20)
	LevelKit.landing(k, 90, 40)
	LevelKit.flat(k, 60)
	-- A low hop over spikes, with heavy air right behind them.
	LevelKit.kicker(k, 32, 11)
	LevelKit.spikes(k, 10, 2)
	LevelKit.zone(k, 24, 60, -10, 60, HEAVY)
	LevelKit.flat(k, 120, -4)
	-- Both: over the saw and straight down behind it.
	LevelKit.kicker(k, 50, pick(18, 15, 20))
	LevelKit.zone(k, 6, 100, -40, 80, LIGHT)
	LevelKit.zone(k, 106, 70, -70, 80, HEAVY)
	LevelKit.obstacle(k, 80, -8, { kind = "saw", hx = pick(12, 9, 13), spin = 3 })
	LevelKit.pit(k, 118, 60, -32)
	LevelKit.landing(k, 90, 40)
	LevelKit.flat(k, 200)

	return LevelKit.build(k, "daily", "Heavy Light", -80)
end

return {
	key = "heavylight",
	name = "Heavy Light",
	tip = "Light air floats you, heavy air slams you",
	build = build,
}
