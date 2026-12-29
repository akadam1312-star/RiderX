--!strict
-- Prints the levels whose recorded ride (src/shared/GuideRides) is missing or no longer gets
-- to the finish.

local BikeSim = require("../../src/shared/BikeSim")
local Guide = require("../../src/shared/Guide")
local GuideRides = require("../../src/shared/GuideRides")
local InputCodec = require("../../src/shared/InputCodec")
local LevelRegistry = require("../../src/shared/LevelRegistry")
local Track = require("../../src/shared/Track")

for i, id in LevelRegistry.ORDER do
	local level = LevelRegistry.get(id) :: Track.CompiledLevel
	local s = BikeSim.newState(level)
	local inputs = Guide.unpack(GuideRides[id] or "")
	while s.status == "running" and s.tick < #inputs do
		BikeSim.step(s, InputCodec.at(inputs, s.tick + 1), level)
	end
	if i > 1 and s.status ~= "finished" then -- the tutorial has its own help
		print(id)
	end
end
