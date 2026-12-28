--!strict
-- Rides every level the way someone good would and prints the inputs, for
-- `node luau.mjs guides`, which writes them to src/shared/GuideRides.luau. LEVELS is set by
-- that command: the level ids to do.

local Bot = require("./Bot")
local Guide = require("../../src/shared/Guide")
local LevelRegistry = require("../../src/shared/LevelRegistry")
local Track = require("../../src/shared/Track")

-- Something a person can copy: one flip a jump, waiting for what moves. More tries if not.
local function ride(level: Track.CompiledLevel): Bot.Result
	local best: Bot.Result? = nil
	for _, reads in { true, false } do
		Bot.reads = reads
		for _, flips in { 1, 0, 2 } do
			local r = Bot.run(level, flips, true, {})
			if r.state.status == "finished" then
				Bot.reads = false
				return r
			end
		end
	end
	for _, flips in { 1, 3 } do
		local r = Bot.solve(level, flips, 120)
		best = r
		if r.state.status == "finished" then
			break
		end
	end
	return best :: Bot.Result
end

for _, id in LEVELS do
	local r = ride(LevelRegistry.get(id) :: Track.CompiledLevel)
	print(`{id} {r.state.status} {Guide.pack(r.inputs)}`)
end
