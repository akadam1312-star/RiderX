--!strict
-- Does someone who does what the shown ride says to press, and nothing else, get past the
-- spot too?

local BikeSim = require("../../src/shared/BikeSim")
local Guide = require("../../src/shared/Guide")
local InputCodec = require("../../src/shared/InputCodec")
local Track = require("../../src/shared/Track")
local Types = require("../../src/shared/Types")

local GuideFollow = {}

GuideFollow.SPOTS = 12 -- looked at in every level

function GuideFollow.spot(level: Track.CompiledLevel, part: number): number
	local def = level.def
	return def.startX + (def.finishX - def.startX) * (part - 0.5) / GuideFollow.SPOTS
end

function GuideFollow.works(level: Track.CompiledLevel, c: Guide.Clip, from: Types.BikeState): boolean
	local s = BikeSim.clone(from)
	while s.status == "running" and s.x < c.spotX + 30 do
		local tick = math.min(s.tick + 1, #c.presses)
		local press, before = c.presses[tick], c.presses[math.max(tick - 1, 1)]
		local input = if press == "hold" then 1 else 0
		if press == "phase" then -- and go on holding, or not
			input = InputCodec.at(c.inputs, tick) % 2 + (if before ~= "phase" then BikeSim.INPUT_PHASE else 0)
		end
		BikeSim.step(s, input, level)
	end
	return s.status ~= "crashed"
end

-- At how many of a level's spots that works, with this ride.
function GuideFollow.count(level: Track.CompiledLevel, packed: string): number
	local n = 0
	for part = 1, GuideFollow.SPOTS do
		local c = Guide.clip(level, GuideFollow.spot(level, part), packed) :: Guide.Clip
		while c.stage == "looking" do
			Guide.look(c, 60)
		end
		if c.stage == "ready" and GuideFollow.works(level, c, c.state) then
			n += 1
		end
	end
	return n
end

return GuideFollow
