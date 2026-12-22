--!strict
-- Daily level "Crossroads": the road splits again and again, and each time a saw shuts one
-- way. Hold to dive down the low road, let go to fly to the high one. You get a second to
-- look, and the last fork is a dead end you have to jump off.

local LevelKit = require("../../LevelKit")
local Types = require("../../Types")

local function build(pick: (number, number, number) -> number): Types.LevelDef
	local k = LevelKit.new(-40, 0)
	LevelKit.flat(k, 140)
	LevelKit.hint(k, -125, "CROSSROADS: hold for the low road, let go for the high one")
	-- Which way is shut at each fork.
	local shut = { pick(0, 0, 1) < 0.5, pick(1, 0, 1) < 0.5, pick(0, 0, 1) < 0.5 }
	for i, high in shut do
		LevelKit.split(k, if high then "high" else "low")
		LevelKit.flat(k, 90)
		if i == 2 then
			LevelKit.kicker(k, 40, 12)
			LevelKit.pit(k, 55, 40, -10)
			LevelKit.landing(k, 60, 25)
			LevelKit.flat(k, 80)
		end
	end
	LevelKit.pillar(k, pick(22, 18, 28))
	LevelKit.flat(k, 200)
	return LevelKit.build(k, "daily", "Crossroads", -80)
end

return {
	key = "crossroads",
	name = "Crossroads",
	tip = "High road or low road? One has a saw on it",
	build = build,
}
