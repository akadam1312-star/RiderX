--!strict
-- A crowd of made-up players, to compare how hard levels are. Each one holds its own
-- pace, tries its own number of flips, stops a spin a little early or late, presses phase
-- at its own distance from a hazard, and is a bit off when timing a wall or a saw. The share that
-- finishes on the first try says how hard the level is (against other levels: real
-- players also learn, which this doesn't model).

local Bot = require("./Bot")
local Track = require("../../src/shared/Track")

local Riders = {}

export type Crowd = { finished: number, riders: number, deaths: { [string]: number } }

function Riders.send(level: Track.CompiledLevel, count: number, seed: number): Crowd
	local state = seed
	local function between(lo: number, hi: number): number
		state = (state * 48271) % 2147483647
		return lo + (hi - lo) * state / 2147483647
	end
	for _ = 1, 10 do
		between(0, 1)
	end
	local lead, reads = Bot.lead, Bot.reads
	Bot.reads = true
	local crowd: Crowd = { finished = 0, riders = count, deaths = {} }
	for _ = 1, count do
		Bot.cruise = between(55, 95) -- over 90 is flat out
		Bot.lead = between(8, 40)
		Bot.slip = function(): number
			return between(-0.55, 0.55) + between(-0.35, 0.35)
		end
		Bot.late = function(): number
			return math.floor(between(-9, 10))
		end
		local s = Bot.run(level, math.floor(between(0, 2.99)), true, {}).state
		if s.status == "finished" then
			crowd.finished += 1
		else
			local where = `{s.crashReason or "Too slow"} at {math.floor(s.x / 50) * 50}`
			crowd.deaths[where] = (crowd.deaths[where] or 0) + 1
		end
	end
	Bot.cruise, Bot.lead, Bot.slip, Bot.late, Bot.reads = nil, lead, nil, nil, reads
	return crowd
end

return Riders
