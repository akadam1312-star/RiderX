--!strict
-- Rides every level the way someone good would and prints the inputs, for
-- `node luau.mjs guides`, which writes them to src/shared/GuideRides.luau. LEVELS is set by
-- that command: the level ids to do.

local Bot = require("./Bot")
local Guide = require("../../src/shared/Guide")
local GuideFollow = require("./GuideFollow")
local LevelRegistry = require("../../src/shared/LevelRegistry")
local Track = require("../../src/shared/Track")

-- Something a person can copy: one flip a jump, waiting for what moves, and pressing just
-- what the replay says gets past every spot. More tries if not; else the ride where that
-- works at the most spots.
local function ride(level: Track.CompiledLevel): Bot.Result
	local best: Bot.Result? = nil
	local most = -1
	local function try(r: Bot.Result): boolean
		if r.state.status == "finished" then
			local n = GuideFollow.count(level, Guide.pack(r.inputs))
			if n > most then
				best, most = r, n
			end
		end
		return most == GuideFollow.SPOTS
	end
	for _, reads in { true, false } do
		for _, flips in { 1, 0, 2 } do
			Bot.reads = reads
			local r = Bot.run(level, flips, true, {})
			Bot.reads = false
			if try(r) then
				return r
			end
		end
	end
	if best then
		return best
	end
	local last: Bot.Result? = nil
	for _, flips in { 1, 3 } do
		local r = Bot.solve(level, flips, 120)
		last = r
		try(r)
		if best then
			break
		end
	end
	return (best or last) :: Bot.Result
end

for _, id in LEVELS do
	local level = LevelRegistry.get(id) :: Track.CompiledLevel
	local r = ride(level)
	print(`{id} {r.state.status} {Guide.pack(r.inputs)}`)
end
