--!strict
-- The daily level examples: short, beatable at a steady pace as well as flat out, fair to
-- phase, and kept apart from the real levels.

local BikeSim = require("../src/shared/BikeSim")
local Bot = require("./helpers/Bot")
local Fairness = require("./helpers/Fairness")
local LevelRegistry = require("../src/shared/LevelRegistry")
local Stars = require("../src/shared/Stars")
local Track = require("../src/shared/Track")

print("DailyExamples")

local MAX_SECONDS = 20

for _, id in LevelRegistry.EXAMPLES do
	local level = LevelRegistry.get(id) :: Track.CompiledLevel
	assert(not LevelRegistry.counts(id), `{id} counts as a real level`)
	assert(Stars.LEVELS[id], `{id} has no star thresholds`)
	Fairness.check(id, level.def)
end

-- Rides `id` at `cruise`, turning `target` radians in every jump.
local function ride(id: string, cruise: number, target: number): any
	local level = LevelRegistry.get(id) :: Track.CompiledLevel
	local s = BikeSim.newState(level)
	while s.status == "running" and s.tick < 3600 do
		local hold = if s.grounded then s.speed < cruise else s.airRotation + s.angVel / 7 < target
		BikeSim.step(s, if hold then BikeSim.INPUT_HOLD else 0, level)
	end
	return s
end

-- One Jump: the landing is steep, so the bot's flip planner doesn't fit it; turn by hand.
for _, cruise in { 55, 75, 200 } do
	assert(ride("daily-example-1", cruise, 5).status == "finished", `One Jump: no clean landing at {cruise}`)
	local triple = ride("daily-example-1", cruise, 23.75)
	assert(triple.status == "finished" and triple.totalFlips == 3, `One Jump: no triple at {cruise}`)
end
local s = ride("daily-example-1", 200, 30)
assert(Stars.rate("daily-example-1", s.score, s.tick).stars == 3, "One Jump: a perfect quad isn't 3 stars")
assert(ride("daily-example-1", 200, 7.5).status == "crashed", "One Jump: a flip too many should crash")
print(`  One Jump: perfect quad, {s.score} points in {s.tick / 60}s`)

for _, id in { "daily-example-2", "daily-example-3", "daily-example-4" } do
	local level = LevelRegistry.get(id) :: Track.CompiledLevel
	for _, cruise in { 65, 75 } do
		Bot.cruise = cruise
		local steady = Bot.run(level, 2, true, {}).state
		assert(steady.status == "finished", `{level.def.name} at {cruise}: {steady.crashReason}`)
	end
	Bot.cruise = nil
	local best = Bot.run(level, 9, true, {}).state
	local rate = Stars.rate(id, best.score, best.tick)
	print(`  {level.def.name}: {best.score} points in {best.tick / 60}s, {rate.stars} stars`)
	assert(best.status == "finished" and rate.stars == 3, `{level.def.name}: flat out isn't 3 stars`)
	assert(best.tick / 60 < MAX_SECONDS, `{level.def.name} is too long`)
end
-- The saws in Domino are really in the way.
local domino = LevelRegistry.get("daily-example-4") :: Track.CompiledLevel
assert(Bot.solve(domino, 0, 20, false).state.status ~= "finished", "Domino can be finished without phasing")
