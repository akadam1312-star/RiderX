--!strict
-- Daily level "Saw Loops": loop-de-loops with a saw going round inside them. Go in just
-- behind the saw and you chase it round and out; go in at the wrong moment and you meet it.
-- Easing off to wait costs the speed you need to get over the top.

local LevelKit = require("../../LevelKit")
local Types = require("../../Types")

local function build(pick: (number, number, number) -> number): Types.LevelDef
	local k = LevelKit.new(-40, 0)
	LevelKit.flat(k, 170)
	LevelKit.hint(k, -150, "SAW LOOPS: go in just behind the saw, and keep your speed up")
	local spins = { pick(3.4, 3, 3.8), pick(3, 2.7, 3.4), pick(3.2, 2.7, 3.4) }
	for i, spin in spins do
		local r = 12 + i
		table.insert(k.obstacles, {
			kind = "saw" :: "saw",
			x = k.x + r + 10,
			y = k.y + r,
			hx = 3,
			hy = 3,
			spin = 6,
			orbit = { r = r - 4, spin = spin, phase = pick(i * 2, 0, 6.28) },
		})
		LevelKit.loop(k, r)
		LevelKit.flat(k, 40)
		if i < #spins then
			LevelKit.kicker(k, 40, pick(11, 8, 14))
			LevelKit.pit(k, 55, 40, -10)
			LevelKit.landing(k, 60, 28)
			LevelKit.flat(k, 100)
		end
	end
	LevelKit.flat(k, 180)
	return LevelKit.build(k, "daily", "Saw Loops", -80)
end

return {
	key = "sawloops",
	name = "Saw Loops",
	tip = "Chase the saw round the loop",
	build = build,
}
