--!strict
-- The bot rides every curved infinite section, mixed with plain hops.

local Bot = require("./helpers/Bot")
local Infinite = require("../src/shared/Infinite")
local Track = require("../src/shared/Track")

print("CurveCourses")

local NEW = { "bowl", "undercut", "overhang", "dishes", "overhang drop",
	"split road", "humps", "split, high shut", "switchback", "paperclip", "split, low shut", "well", "pillar" }
local saved = Infinite.CHUNKS
local failed = {}
for _, name in NEW do
	local keep = {}
	for _, c in saved do
		if c.name == name or c.name == "hop" then
			table.insert(keep, c)
		end
	end
	assert(#keep == 2, `no section called {name}`)
	Infinite.CHUNKS = keep
	for seed = 1, 3 do
		local r = Bot.solve(Track.compile((Infinite.generate(seed, 6, 0))), 3, 40)
		if r.state.status ~= "finished" then
			table.insert(failed, `{name} seed {seed}: {r.state.crashReason} at x={math.floor(r.state.x)}`)
		end
	end
end
Infinite.CHUNKS = saved
assert(#failed == 0, `bot failed curved sections: {table.concat(failed, ", ")}`)
print(`  bot clears all {#NEW} curved sections: ok`)
