--!strict
-- Levels 1 to 5 are the first thing people ride after the tutorial: about 14 seconds each,
-- never flipping gets you through, and a crowd shows they forgive without being a gift.

local Beginners = require("./helpers/Beginners")
local BikeSim = require("../src/shared/BikeSim")
local LevelRegistry = require("../src/shared/LevelRegistry")
local Riders = require("./helpers/Riders")
local Track = require("../src/shared/Track")

print("EarlyLevels")

-- Rides at `pace` (90 is flat out) without ever flipping, setting off after `wait` ticks so
-- that moving parts are somewhere else each time. Says how it went, and the seconds it took
-- (about a second more than with phases).
local function ride(level: Track.CompiledLevel, pace: number, wait: number): (string, number)
	local s = BikeSim.newState(level)
	while s.status == "running" and s.tick < 60 * 120 do
		local hold = s.grounded and s.tick >= wait and (pace >= 90 or s.speed < pace)
		BikeSim.step(s, if hold then BikeSim.INPUT_HOLD else 0, level)
	end
	local how = if s.status == "finished" then "finished" else `{s.crashReason or s.status} at {math.floor(s.x)}`
	return how, ((s.finishTick or s.tick) - wait) / 60
end

for n = 1, 5 do
	local id = `level0{n}`
	local level = LevelRegistry.get(id) :: Track.CompiledLevel
	local quickest = math.huge
	for wait = 0, 176, 16 do
		for pace = 70, 90, 10 do
			local how, seconds = ride(level, pace, wait)
			if how == "finished" then
				quickest = math.min(quickest, seconds)
			else
				-- Level 5's popping spikes are the one thing that takes a look first.
				assert(n == 5 and string.find(how, "Spiked", 1, true), `{id} at pace {pace}, never flipping: {how}`)
			end
		end
	end
	assert(quickest > 13 and quickest < 16, `{id} takes {quickest} s, not about 14`)
	-- People who can play, and people who mostly can't (first try, no second chances).
	local riders = Riders.send(level, 40, 77)
	local beginners = Beginners.send(level, 200, 77, 120)
	print(string.format("  %s: %.1f s, %d of %d riders and %d of 200 beginners finish first try", id, quickest, riders.finished, riders.riders, beginners.finished))
	assert(riders.finished >= 32, `{id} is too hard for its place`)
	assert(beginners.finished >= 40 and beginners.finished <= 130, `{id} is too hard or too easy for beginners`)
end
