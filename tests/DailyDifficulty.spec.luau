--!strict
-- Which daily level is hardest? The same crowd of riders tries each one, and the shards
-- have to follow: fewer finishers, more shards.

local DailyLevels = require("../src/shared/DailyLevels")
local LevelRegistry = require("../src/shared/LevelRegistry")
local Riders = require("./helpers/Riders")
local Track = require("../src/shared/Track")

print("DailyDifficulty")

local COUNT = 150
assert(#DailyLevels.PAY == #LevelRegistry.EXAMPLES, "every daily level needs its pay set")
local before: { finished: number, top: number }? = nil
for _, pay in DailyLevels.PAY do
	local level = LevelRegistry.get(pay.id) :: Track.CompiledLevel
	local crowd = Riders.send(level, COUNT, 2468)
	local one, two, top = pay.shards[1], pay.shards[2], pay.shards[3]
	print(`  {level.def.name}: {crowd.finished}/{COUNT} finish, pays {one}/{two}/{top}`)
	assert(one < two and two < top and top <= DailyLevels.MAX_SHARDS, `{pay.id}: shards out of order or over the most`)
	assert(crowd.finished > COUNT * 0.1, `{pay.id}: hardly anyone gets through`)
	if before then
		assert(crowd.finished < before.finished and top > before.top, `{pay.id} should be harder and pay more than the one before`)
	end
	before = { finished = crowd.finished, top = top }
end
