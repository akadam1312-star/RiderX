--!strict
-- Infinite courses that begin deep in, where the hard sections follow each other, always
-- have a way through from end to end.

local Explorer = require("./helpers/Explorer")
local Infinite = require("../src/shared/Infinite")
local Track = require("../src/shared/Track")

print("InfiniteDeep")

local failed = {}
for seed = 9, 28 do
	-- 25 sections in is about 50 points, 60 about 120, 75 about 150 (see Infinite.difficulty).
	local skip = if seed > 20 then 75 elseif seed % 2 == 0 then 60 else 25
	local def, layout = Infinite.generate(seed, if seed > 20 then 8 else 10, skip)
	local s = Explorer.solve(Track.compile(def), 150).state
	local section = "start"
	for _, p in layout do
		if p.x <= s.x then
			section = p.name
		end
	end
	local how = if s.status == "finished" then "finished" else `{s.crashReason} at {section}`
	print(string.format("  seed %-3d skip %-2d x=%5.0f/%-5.0f %s", seed, skip, s.x, def.finishX, how))
	if s.status ~= "finished" then
		table.insert(failed, `seed {seed} at {section}`)
	end
end
assert(#failed == 0, `no way through: {table.concat(failed, ", ")}`)
