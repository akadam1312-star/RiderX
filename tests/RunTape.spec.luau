--!strict
-- Riding the end of a run again for a clip: it has to be the same ride.

local BikeSim = require("../src/shared/BikeSim")
local Bot = require("./helpers/Bot")
local Config = require("../src/shared/Config")
local Infinite = require("../src/shared/Infinite")
local LevelRegistry = require("../src/shared/LevelRegistry")
local Prediction = require("../src/shared/Prediction")
local RunTape = require("../src/shared/RunTape")
local Track = require("../src/shared/Track")
local Types = require("../src/shared/Types")

local function check(cond: boolean, msg: string)
	if not cond then
		error(msg, 2)
	end
end

local function test(name: string, fn: () -> ())
	local ok, err = pcall(fn)
	if not ok then
		error(`{name}: {err}`, 0)
	end
	print(`  ok  {name}`)
end

type Logged = { tick: number, kind: string }

-- Ride for `ticks` at most, taping it. `on` can change the run on the way.
local function ride(level: Track.CompiledLevel, ticks: number, on: ((Prediction.Predictor, RunTape.Tape) -> ())?): (RunTape.Tape, Types.BikeState, { Logged })
	local p = Prediction.new(level, 300)
	local tape = RunTape.new(p.state)
	local log: { Logged } = {}
	while p.state.status == "running" and p.state.tick < ticks do
		local s = p.state
		local input = if s.grounded or s.tick % 90 < 30 then BikeSim.INPUT_HOLD else 0
		if s.tick % 200 == 0 then
			input += BikeSim.INPUT_PHASE
		end
		local events: { Types.SimEvent } = {}
		Prediction.step(p, input, events)
		RunTape.add(tape, input, p.state)
		for _, e in events do
			table.insert(log, { tick = p.state.tick, kind = e.kind })
		end
		if on then
			on(p, tape)
		end
	end
	return tape, p.state, log
end

-- Play it all at an uneven frame rate. Returns the ending, the first state and the events.
local function play(tape: RunTape.Tape, level: Track.CompiledLevel): (Types.BikeState, Types.BikeState, { Types.SimEvent })
	local take = RunTape.play(tape, level)
	local first = BikeSim.clone(take.predictor.state)
	local events: { Types.SimEvent } = {}
	local frames = 0
	while not take.over do
		RunTape.step(take, if frames % 3 == 0 then 0.031 else 0.012, events)
		check(take.accumulator < Config.DT, "less than a tick left over")
		frames += 1
		check(frames < 5000, "it ends")
	end
	return take.predictor.state, first, events
end

local function same(a: Types.BikeState, b: Types.BikeState)
	check(a.tick == b.tick, `ends at tick {b.tick}, not {a.tick}`)
	check(a.x == b.x and a.y == b.y and a.angle == b.angle, "ends in the same place")
	check(not BikeSim.diverged(a, b), "the same ending")
end

-- Without checkpoints, so that a crash ends the run.
local plain = table.clone((LevelRegistry.get("tutorial") :: Track.CompiledLevel).def)
plain.checkpoints, plain.cues = nil, nil
local tutorial = Track.compile(plain)

test("a short run plays from the start, to the same ending", function()
	local tape, last, log = ride(tutorial, 700)
	check(last.tick < RunTape.MAX_SECONDS * Config.TICK_RATE, "a short run")
	local ended, first, events = play(tape, tutorial)
	check(first.tick == 0, "from the start")
	same(ended, last)
	check(#events == #log, `{#log} events, not {#events}`)
	for i, e in events do
		check(e.kind == log[i].kind, `event {i} is {log[i].kind}`)
	end
end)

test("the course can grow while you ride", function()
	for seed = 1, 12 do
		local level, gen = Infinite.newCourse(seed)
		local tape, last = ride(level, 3600, function(p)
			if Infinite.needsPage(gen, p.state.x) then
				Infinite.extend(level, gen, 0)
			end
		end)
		same((play(tape, level)), last)
	end
end)

test("a long run plays its last seconds only, and the tape stays short", function()
	for seed = 1, 20 do
		local level = Track.compile((Infinite.generate(seed, 14)))
		local best = Bot.run(level, 1, true, {})
		if #best.inputs < 1800 then
			continue
		end
		local p = Prediction.new(level, 300)
		local tape = RunTape.new(p.state)
		local ticks = {}
		for i = 1, #best.inputs do
			local events: { Types.SimEvent } = {}
			local input = string.byte(best.inputs, i) - 48
			Prediction.step(p, input, events)
			RunTape.add(tape, input, p.state)
			for _ in events do
				table.insert(ticks, p.state.tick)
			end
		end
		local ended, first, events = play(tape, level)
		same(ended, p.state)
		local length = p.state.tick - first.tick
		check(length <= RunTape.MAX_SECONDS * Config.TICK_RATE, `{length} ticks`)
		check(length > 15 * Config.TICK_RATE, `only {length} ticks`)
		check(#tape.marks <= RunTape.MAX_SECONDS + 2, `{#tape.marks} marks`)
		local n = 0
		for _ in tape.inputs do
			n += 1
		end
		check(n <= (RunTape.MAX_SECONDS + 2) * Config.TICK_RATE, `{n} inputs`)
		local expected = 0
		for _, tick in ticks do
			if tick > first.tick then
				expected += 1
			end
		end
		check(#events == expected, `{expected} events, not {#events}`)
		return
	end
	error("no long run")
end)

test("a ride the server put right plays the way it really went", function()
	local moved = false
	local tape, last = ride(tutorial, 400, function(p, tape)
		if p.state.tick == 200 and not moved then
			moved = true
			-- The server had it a little further back at tick 100.
			local server = BikeSim.clone(p.history[100])
			server.x -= 1.5
			check(Prediction.reconcile(p, server), "put right")
			RunTape.fix(tape, server.tick, p.state.tick, p.history, false)
		end
	end)
	check(moved, "corrected")
	for _, mark in tape.marks do
		check(mark.tick == 0 or mark.tick % 60 == 0, "marks in place")
	end
	local ended, first = play(tape, tutorial)
	check(first.tick < 100, "from before the correction")
	same(ended, last)
end)

test("a crash that the server didn't agree with isn't on the tape", function()
	local tape, last = ride(tutorial, 500, function(p, tape)
		if p.state.tick == 300 then
			RunTape.fix(tape, 250, 300, p.history, true)
		end
	end)
	local ended, first = play(tape, tutorial)
	check(first.tick == 250, `from tick {first.tick}`)
	same(ended, last)
end)

test("only great runs", function()
	local function infinite(score: number, best: number): Types.RunResult
		return {
			kind = "crash",
			score = score,
			flips = 0,
			isBest = score > best,
			infinite = { flips = 0, flipPoints = score, sections = 0, sectionPoints = 0, meters = 0, distancePoints = 0, previousBest = best },
		} :: any
	end
	check(RunTape.isGreat(infinite(40, 30)), "a new high score")
	check(not RunTape.isGreat(infinite(30, 30)), "the same score")
	check(not RunTape.isGreat(infinite(6, 0)), "a first little run")
	local function finish(stars: number, isBest: boolean): Types.RunResult
		return { kind = "finish", score = 10, flips = 1, isBest = isBest, stars = stars } :: any
	end
	check(RunTape.isGreat(finish(3, true)), "three stars and a best time")
	check(not RunTape.isGreat(finish(2, true)) and not RunTape.isGreat(finish(3, false)), "an ordinary finish")
end)
