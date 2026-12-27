--!strict
-- Levels 1 to 5 are the first thing people ride after the tutorial, so they have to forgive:
-- the two simplest ways to ride work, and a crowd gets through on the first try.

local Beginners = require("./helpers/Beginners")
local BikeSim = require("../src/shared/BikeSim")
local LevelRegistry = require("../src/shared/LevelRegistry")
local Riders = require("./helpers/Riders")
local Track = require("../src/shared/Track")

print("EarlyLevels")

-- Rides at `pace` (90 is flat out), either holding or letting go in every jump, setting off
-- after `wait` ticks so that moving parts are somewhere else each time.
local function ride(level: Track.CompiledLevel, pace: number, holdInAir: boolean, wait: number): string
	local s = BikeSim.newState(level)
	while s.status == "running" and s.tick < 60 * 120 do
		local hold = if s.grounded then pace >= 90 or s.speed < pace else holdInAir
		BikeSim.step(s, if hold and s.tick >= wait then BikeSim.INPUT_HOLD else 0, level)
	end
	return if s.status == "finished" then "finished" else `{s.crashReason or s.status} at {math.floor(s.x)}`
end

for n = 1, 5 do
	local id = `level0{n}`
	local level = LevelRegistry.get(id) :: Track.CompiledLevel
	for wait = 0, 176, 16 do
		-- Level 5's popping spikes are the one thing that takes a look first.
		local function check(pace: number, holdInAir: boolean)
			local how = ride(level, pace, holdInAir, wait)
			local spikes = n == 5 and string.find(how, "Spiked", 1, true) ~= nil
			assert(how == "finished" or spikes, `{id} at pace {pace}, {if holdInAir then "always holding" else "never flipping"}: {how}`)
		end
		check(90, true)
		for pace = 50, 90, 10 do
			check(pace, false)
		end
	end
	-- People who can play, and people who mostly can't (first try, no second chances).
	local riders = Riders.send(level, 40, 77)
	local beginners = Beginners.send(level, 200, 77, 120)
	print(`  {id}: {riders.finished} of {riders.riders} riders and {beginners.finished} of 200 beginners finish first try`)
	assert(riders.finished >= 36, `{id} is too hard for its place`)
	assert(beginners.finished >= 40, `{id} loses too many beginners`)
end
