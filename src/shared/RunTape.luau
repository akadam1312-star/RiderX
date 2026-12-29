--!strict
-- The end of your own run on tape, so that it can be ridden again on screen for a clip
-- (client/Clips). It keeps what you pressed on every tick, and the whole state once a
-- second. The simulation always does the same with the same presses, so playing from any of
-- those states gives the very same ride, with all its flips, landings and effects.
-- Pure, so it can be tested.

local BikeSim = require("./BikeSim")
local Config = require("./Config")
local Impact = require("./Impact")
local Prediction = require("./Prediction")
local Track = require("./Track")
local Types = require("./Types")

export type Tape = {
	inputs: { [number]: number }, -- by tick
	last: number, -- the last tick on it
	marks: { Types.BikeState }, -- a state every MARK_EVERY ticks, oldest first
	fixes: { [number]: Types.BikeState }, -- where the server put the ride, by tick
}

-- The tape being played.
export type Take = {
	predictor: Prediction.Predictor, -- what is on screen
	inputs: { [number]: number },
	fixes: { [number]: Types.BikeState },
	last: number,
	accumulator: number, -- seconds, always less than a tick
	landSpeed: number, -- how fast the ride last ran into the ground
	over: boolean,
}

local RunTape = {}

RunTape.MAX_SECONDS = 20 -- of riding; Roblox stops filming at 30, and the ending comes after
RunTape.INFINITE_SCORE = 15 -- a first high score has to be worth showing too

local MARK_EVERY = Config.TICK_RATE
local MAX_TICKS = RunTape.MAX_SECONDS * Config.TICK_RATE
local CALM_TICKS = 4 * Config.TICK_RATE -- how much later it may begin, to begin on the ground
local MAX_FRAME = 0.1

-- A run worth a clip: a new high score in infinite, or a best time with three stars.
function RunTape.isGreat(res: Types.RunResult): boolean
	local b = res.infinite
	if b then
		return res.score > b.previousBest and res.score >= RunTape.INFINITE_SCORE
	end
	return res.kind == "finish" and res.isBest and (res.stars or 0) >= 3
end

function RunTape.new(state: Types.BikeState): Tape
	return { inputs = {}, last = state.tick, marks = { BikeSim.clone(state) }, fixes = {} }
end

-- What was pressed on the tick that led to `state`.
function RunTape.add(tape: Tape, input: number, state: Types.BikeState)
	local tick = state.tick
	tape.inputs[tick] = input
	tape.last = tick
	if tick % MARK_EVERY ~= 0 then
		return
	end
	table.insert(tape.marks, BikeSim.clone(state))
	-- Forget what is too long ago for any clip.
	while #tape.marks > 1 and tick - tape.marks[2].tick >= MAX_TICKS do
		local old = table.remove(tape.marks, 1) :: Types.BikeState
		for t = old.tick, tape.marks[1].tick do
			tape.inputs[t] = nil
			tape.fixes[t] = nil
		end
	end
end

-- The server put the ride right from tick `from` on; `history` is how it went instead, up
-- to tick `last`. `restart`: it had already crashed here, so nothing before that is of use.
function RunTape.fix(tape: Tape, from: number, last: number, history: { [number]: Types.BikeState }, restart: boolean)
	local right = history[from]
	if not right then
		return
	end
	tape.last = last
	if restart then
		tape.marks = { BikeSim.clone(right) }
		tape.fixes = {}
		return
	end
	for tick in tape.fixes do
		if tick > from then
			tape.fixes[tick] = nil
		end
	end
	tape.fixes[from] = BikeSim.clone(right)
	for i = #tape.marks, 1, -1 do
		local tick = tape.marks[i].tick
		if tick < from then
			break
		end
		local fixed = if tick <= last then history[tick] else nil
		if fixed then
			tape.marks[i] = BikeSim.clone(fixed)
		elseif #tape.marks > 1 then
			table.remove(tape.marks, i)
		end
	end
end

-- The state to begin a clip from: at most MAX_SECONDS before the end, and on the ground if
-- there is a moment like that soon enough.
local function first(tape: Tape): Types.BikeState
	local from: Types.BikeState? = nil
	for _, mark in tape.marks do
		if tape.last - mark.tick <= MAX_TICKS then
			from = from or mark
			if mark.tick - (from :: Types.BikeState).tick > CALM_TICKS then
				break
			elseif mark.grounded and not mark.loop and not mark.circle and not mark.curve then
				return mark
			end
		end
	end
	return from or tape.marks[#tape.marks]
end

function RunTape.play(tape: Tape, level: Track.CompiledLevel): Take
	local state = first(tape)
	local predictor = Prediction.new(level, 4)
	predictor.state = BikeSim.clone(state)
	table.clear(predictor.history)
	predictor.history[state.tick] = BikeSim.clone(state)
	return {
		predictor = predictor,
		inputs = tape.inputs,
		fixes = tape.fixes,
		last = tape.last,
		accumulator = 0,
		landSpeed = 0,
		over = false,
	}
end

-- Play `dt` seconds. What happens on the way is added to `events`.
function RunTape.step(take: Take, dt: number, events: { Types.SimEvent })
	local p = take.predictor
	take.accumulator = math.min(take.accumulator + dt, MAX_FRAME)
	while take.accumulator >= Config.DT and not take.over do
		take.accumulator -= Config.DT
		local before = p.state
		local input = take.inputs[before.tick + 1]
		if before.status ~= "running" or before.tick >= take.last or input == nil then
			take.over = true
			break
		end
		local wasAirborne, vx, vy = not before.grounded, before.vx, before.vy
		Prediction.step(p, input, events)
		local after = p.state
		if wasAirborne and after.grounded then
			take.landSpeed = Impact.closing(vx, vy, after.angle)
		end
		local right = take.fixes[after.tick]
		if right then
			after = BikeSim.clone(right)
			p.state = after
			p.history[after.tick] = BikeSim.clone(right)
		end
		take.over = after.status ~= "running"
	end
	if take.over then
		take.accumulator = 0
	end
end

return RunTape
