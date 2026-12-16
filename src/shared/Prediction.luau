--!strict
-- Client-side prediction with rewind. Keeps recent states and inputs by tick so a
-- server snapshot can be compared with what the client predicted for that tick,
-- and if they differ, the client adopts the server state and replays its inputs.
-- Pure Luau so it can be tested headless.

local BikeSim = require("./BikeSim")
local Track = require("./Track")
local Types = require("./Types")

export type Predictor = {
	level: Track.CompiledLevel,
	state: Types.BikeState,
	history: { [number]: Types.BikeState },
	inputs: { [number]: number },
	keep: number,
	rewinds: number,
}

local Prediction = {}

function Prediction.new(level: Track.CompiledLevel, keep: number): Predictor
	local s = BikeSim.newState(level)
	return {
		level = level,
		state = s,
		history = { [0] = BikeSim.clone(s) },
		inputs = {},
		keep = keep,
		rewinds = 0,
	}
end

function Prediction.step(p: Predictor, input: number, events: { Types.SimEvent }?)
	local s = p.state
	BikeSim.step(s, input, p.level, events)
	local t = s.tick
	p.inputs[t] = input
	p.history[t] = BikeSim.clone(s)
	p.history[t - p.keep] = nil
	p.inputs[t - p.keep] = nil
end

-- Returns true if the client state was replaced.
function Prediction.reconcile(p: Predictor, server: Types.BikeState): boolean
	local s = p.state
	local t = server.tick
	if t > s.tick then
		return false -- can't happen with a well-behaved server; ignore
	end
	local mine = p.history[t]
	if mine and not BikeSim.diverged(mine, server) then
		return false
	end
	local fixed = BikeSim.clone(server)
	p.history[t] = BikeSim.clone(fixed)
	for tick = t + 1, s.tick do
		local input = p.inputs[tick]
		if input == nil then
			break
		end
		BikeSim.step(fixed, input, p.level)
		p.history[tick] = BikeSim.clone(fixed)
	end
	p.state = fixed
	p.rewinds += 1
	return true
end

return Prediction
