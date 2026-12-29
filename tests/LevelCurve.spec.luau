--!strict
-- How hard the levels are, one after the other: a crowd of made-up riders (helpers/Riders)
-- takes one try at each. No level may be a wall, and they get harder as you go.
-- (tests/EarlyLevels.spec looks at levels 1 to 5 more closely.)

local LevelRegistry = require("../src/shared/LevelRegistry")
local Riders = require("./helpers/Riders")
local Track = require("../src/shared/Track")

print("LevelCurve")

local RIDERS = 24
local groups = {
	{ from = 6, to = 11, least = 0.5 },
	{ from = 12, to = 20, least = 0.45 },
	{ from = 21, to = 30, least = 0.25 },
}
local before = 1
for _, g in groups do
	local finished = 0
	for n = g.from, g.to do
		local id = string.format("level%02d", n)
		local crowd = Riders.send(LevelRegistry.get(id) :: Track.CompiledLevel, RIDERS, 77, true)
		print(string.format("  %s: %d of %d finish first try", id, crowd.finished, RIDERS))
		assert(crowd.finished >= (if n < 28 then 3 else 1), `{id} is a wall`)
		finished += crowd.finished
	end
	local share = finished / RIDERS / (g.to - g.from + 1)
	print(string.format("  levels %d to %d: %.0f%%", g.from, g.to, share * 100))
	assert(share >= g.least, `levels {g.from} to {g.to} are too hard`)
	assert(share < before + 0.05, `levels {g.from} to {g.to} are easier than the ones before`)
	before = share
end
