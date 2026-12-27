--!strict
-- Watching someone else's run (client/RunController while spectating). The server passes on
-- the rider's own inputs, tick by tick, and this replays them through the same BikeSim, so
-- the watcher sees every flip, landing and effect as smoothly as the rider does. The
-- server's state comes along with each batch and settles any difference.
-- A few ticks are kept waiting, so an uneven connection doesn't show. Pure, so it can be
-- tested.

local BikeSim = require("./BikeSim")
local Config = require("./Config")
local Prediction = require("./Prediction")
local Track = require("./Track")
local Types = require("./Types")

export type Playback = {
	predictor: Prediction.Predictor, -- what is on screen
	inputs: { [number]: number }, -- by tick, not played yet
	last: number, -- the last tick received
	checks: { Types.BikeState }, -- server states not reached yet, oldest first
	accumulator: number, -- seconds, always less than a tick once stepped
	flowing: boolean, -- false while it saves up a few ticks
}

local Playback = {}

local BUFFER = 12 -- ticks kept waiting (0.2 s)
local BEHIND = 90 -- with more than this waiting, skip ahead
local HISTORY = 120 -- ticks the predictor can rewind; checks are never older
local MAX_FRAME = 0.25

-- Start watching from `state`, which can be halfway through the run.
function Playback.new(level: Track.CompiledLevel, state: Types.BikeState): Playback
	local predictor = Prediction.new(level, HISTORY)
	predictor.state = BikeSim.clone(state)
	table.clear(predictor.history)
	predictor.history[state.tick] = BikeSim.clone(state)
	return {
		predictor = predictor,
		inputs = {},
		last = state.tick,
		checks = {},
		accumulator = 0,
		flowing = false,
	}
end

-- The next inputs from the server (InputCodec digits), and its state after the last of them.
function Playback.push(pb: Playback, inputs: string, state: Types.BikeState)
	local first = state.tick - #inputs
	for i = 1, #inputs do
		pb.inputs[first + i] = string.byte(inputs, i) - 48
	end
	pb.last = math.max(pb.last, state.tick)
	table.insert(pb.checks, state)
end

-- Ticks received but not played yet.
function Playback.waiting(pb: Playback): number
	return pb.last - pb.predictor.state.tick
end

-- Compare with the server wherever we've caught up with it.
local function settle(pb: Playback)
	local p = pb.predictor
	while #pb.checks > 0 do
		local check = pb.checks[1]
		if check.tick > p.state.tick then
			if p.state.status == "running" then
				return
			end
			-- It crashed here but rode on over there.
			p.state = BikeSim.clone(check)
			p.history[check.tick] = BikeSim.clone(check)
		else
			Prediction.reconcile(p, check)
		end
		table.remove(pb.checks, 1)
	end
end

local function playTick(pb: Playback, events: { Types.SimEvent }?): boolean
	local p = pb.predictor
	local tick = p.state.tick + 1
	local input = pb.inputs[tick]
	if p.state.status ~= "running" or input == nil then
		return false
	end
	pb.inputs[tick] = nil
	Prediction.step(p, input, events)
	settle(pb)
	return true
end

-- Play `dt` seconds. What happens on the way is added to `events`.
function Playback.step(pb: Playback, dt: number, events: { Types.SimEvent })
	settle(pb)
	-- Far behind (the window was in the background): catch up without the effects.
	if Playback.waiting(pb) > BEHIND then
		while Playback.waiting(pb) > BUFFER and playTick(pb, nil) do
		end
	end
	local newest = pb.checks[#pb.checks]
	local ending = newest ~= nil and newest.status ~= "running" -- nothing more is coming
	local waiting = Playback.waiting(pb)
	if not pb.flowing then
		if waiting < BUFFER and not ending then
			return
		end
		pb.flowing = true
	end
	-- A touch faster or slower keeps the wait at BUFFER.
	local rate = if ending then 1 else math.clamp(1 + (waiting - BUFFER) / 100, 0.9, 1.2)
	pb.accumulator = math.min(pb.accumulator + dt * rate, MAX_FRAME)
	while pb.accumulator >= Config.DT do
		if not playTick(pb, events) then
			-- Ran dry: hold still, and save up again before going on.
			pb.accumulator = 0
			pb.flowing = false
			return
		end
		pb.accumulator -= Config.DT
	end
end

return Playback
