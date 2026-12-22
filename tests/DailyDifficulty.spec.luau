--!strict
-- Which daily level is hardest? The same crowd of riders tries each one, and the shards
-- have to follow: fewer finishers, more shards.

local DailyLevels = require("../src/shared/DailyLevels")
local Riders = require("./helpers/Riders")
local Track = require("../src/shared/Track")

print("DailyDifficulty")

local COUNT = 30 -- riders per version
local before = math.huge
for _, e in DailyLevels.LEVELS do
	local finished, riders = 0, 0
	for v in e.versions do
		local crowd = Riders.send(DailyLevels.course(DailyLevels.versionId(e, v)) :: Track.CompiledLevel, COUNT, 2468)
		finished += crowd.finished
		riders += crowd.riders
	end
	local share = finished / riders
	print(string.format("  %s: %.0f%% finish, pays up to %d", e.key, share * 100, e.shards[3]))
	assert(share > 0.1, `{e.key}: hardly anyone gets through`)
	assert(share < before + 0.05, `{e.key} should be harder than the one before, because it pays more`)
	before = share
end
