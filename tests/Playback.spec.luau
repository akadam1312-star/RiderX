--!strict
-- Watching someone else's run: what the watcher sees vs. what the server rode.

local BikeSim = require("../src/shared/BikeSim")
local Config = require("../src/shared/Config")
local Infinite = require("../src/shared/Infinite")
local LevelRegistry = require("../src/shared/LevelRegistry")
local Playback = require("../src/shared/Playback")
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

type Batch = { inputs: string, state: Types.BikeState }

-- Ride `level` holding on the ground, and cut it into the batches the server would send.
local function ride(level: Track.CompiledLevel, ticks: number, events: { Types.SimEvent }): { Batch }
	local s = BikeSim.newState(level)
	local out: { Batch } = {}
	local inputs = ""
	while s.status == "running" and s.tick < ticks do
		local input = if s.grounded or s.tick % 90 < 30 then BikeSim.INPUT_HOLD else 0
		BikeSim.step(s, input, level, events)
		inputs ..= tostring(input)
		if #inputs >= Config.Net.snapshotEvery or s.status ~= "running" then
			table.insert(out, { inputs = inputs, state = BikeSim.clone(s) })
			inputs = ""
		end
	end
	return out
end

local function count(events: { Types.SimEvent }): string
	local n: { [string]: number } = {}
	for _, e in events do
		n[e.kind] = (n[e.kind] or 0) + 1
	end
	return `{n.Flip or 0} flips, {n.Land or 0} landings, {n.Crash or 0} crashes`
end

-- As an ordinary level, where a crash ends the run.
local plain = table.clone((LevelRegistry.get("tutorial") :: Track.CompiledLevel).def)
plain.checkpoints, plain.cues = nil, nil
local tutorial = Track.compile(plain)

-- Play the batches from number `from` on, each `delay(i)` seconds late.
local function watch(level: Track.CompiledLevel, batches: { Batch }, from: number, delay: (number) -> number)
	local start = if from == 1 then BikeSim.newState(level) else batches[from - 1].state
	local pb = Playback.new(level, start)
	local events: { Types.SimEvent } = {}
	local nextBatch, t, stalls, lastTick = from, 0, 0, start.tick
	local last = batches[#batches].state
	while pb.predictor.state.tick < last.tick and t < 120 do
		t += 1 / 60
		while nextBatch <= #batches do
			local due = (batches[nextBatch].state.tick - start.tick) / 60 + delay(nextBatch)
			if due > t then
				break
			end
			Playback.push(pb, batches[nextBatch].inputs, batches[nextBatch].state)
			nextBatch += 1
		end
		Playback.step(pb, 1 / 60, events)
		if pb.predictor.state.tick == lastTick then
			stalls += 1
		end
		lastTick = pb.predictor.state.tick
	end
	return pb, events, stalls
end

test("shows the same run, with every flip and landing", function()
	local real: { Types.SimEvent } = {}
	local batches = ride(tutorial, 60 * 25, real)
	local pb, seen, stalls = watch(tutorial, batches, 1, function()
		return 0.05
	end)
	local last = batches[#batches].state
	check(pb.predictor.state.tick == last.tick, `stopped at {pb.predictor.state.tick} of {last.tick}`)
	check(not BikeSim.diverged(pb.predictor.state, last), "ended somewhere else")
	check(pb.predictor.rewinds == 0, "needed correcting")
	check(#real > 0 and count(seen) == count(real), `{count(seen)} instead of {count(real)}`)
	check(stalls < 40, `held still for {stalls} frames`)
end)

test("an uneven connection doesn't show", function()
	local batches = ride(tutorial, 60 * 15, {})
	local _, _, stalls = watch(tutorial, batches, 1, function(i: number): number
		return if i % 3 == 0 then 0.12 else 0.03
	end)
	check(stalls < 45, `held still for {stalls} frames`)
end)

test("can join halfway", function()
	local batches = ride(tutorial, 60 * 25, {})
	local pb = watch(tutorial, batches, #batches // 2, function()
		return 0.05
	end)
	check(pb.predictor.rewinds == 0, "needed correcting")
	check(not BikeSim.diverged(pb.predictor.state, batches[#batches].state), "ended somewhere else")
end)

test("a crash that only happened on the watcher's side is undone", function()
	local batches = ride(tutorial, 60 * 6, {})
	local pb = Playback.new(tutorial, BikeSim.newState(tutorial))
	Playback.push(pb, batches[1].inputs, batches[1].state)
	Playback.push(pb, batches[2].inputs, batches[2].state)
	Playback.push(pb, batches[3].inputs, batches[3].state)
	Playback.step(pb, 1 / 30, {})
	pb.predictor.state.status = "crashed"
	for i = 4, 8 do
		Playback.push(pb, batches[i].inputs, batches[i].state)
	end
	for _ = 1, 60 do
		Playback.step(pb, 1 / 60, {})
	end
	check(pb.predictor.state.status == "running", "still crashed")
	check(not BikeSim.diverged(pb.predictor.state, batches[8].state), "not where the server is")
end)

test("catches up after the window was in the background", function()
	local batches = ride(tutorial, 60 * 12, {})
	local pb = Playback.new(tutorial, BikeSim.newState(tutorial))
	for _, b in batches do
		Playback.push(pb, b.inputs, b.state)
	end
	Playback.step(pb, 1 / 60, {})
	check(Playback.waiting(pb) <= 15 or pb.predictor.state.status ~= "running", `{Playback.waiting(pb)} ticks behind`)
end)

test("an infinite course is rebuilt the same", function()
	local live, gen = Infinite.newCourse(4321)
	local scores = { 12, 30, 55 }
	for _, score in scores do
		Infinite.extend(live, gen, score)
	end
	local again, gen2 = Infinite.rebuild(4321, scores)
	check(#gen.pages == #gen2.pages and gen.kit.x == gen2.kit.x, "another length")
	check(#live.segments == #again.segments and #live.def.spikes == #again.def.spikes, "other pieces")
	for i, spike in live.def.spikes do
		check(spike.x == again.def.spikes[i].x, `spike {i} is elsewhere`)
	end
end)
