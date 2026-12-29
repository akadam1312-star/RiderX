--!strict
-- The filming tools: the attempt counter, where runs can start, and the slow motion replay.

local Attempts = require("../src/shared/Attempts")
local BikeSim = require("../src/shared/BikeSim")
local FailReplay = require("../src/shared/FailReplay")
local FilmSpots = require("../src/shared/FilmSpots")
local Infinite = require("../src/shared/Infinite")
local LevelRegistry = require("../src/shared/LevelRegistry")
local Types = require("../src/shared/Types")

print("Filming")

-- The counter: every try that got going is one more; another level, or a finish, starts over.
local a = Attempts.new()
Attempts.started(a, "level01")
assert(Attempts.text(a) == "ATTEMPT 1", "on for everyone, from 1")
Attempts.started(a, "level01")
assert(a.n == 1, "a run that never moved isn't an attempt")
Attempts.moved(a)
Attempts.started(a, "level01")
assert(a.n == 2, "counts up")
Attempts.moved(a)
Attempts.started(a, "level02")
assert(a.n == 1, "another level starts at 1")
Attempts.moved(a)
Attempts.started(a, "level02")
Attempts.moved(a)
Attempts.finished(a)
Attempts.started(a, "level02")
assert(a.n == 1, "so does riding it again after a finish")
Attempts.moved(a)
Attempts.forget(a)
Attempts.started(a, "level02")
assert(a.n == 1, "broken off to change something")

-- A number set by hand is the next run's, and is kept until the counter has been off.
Attempts.moved(a)
Attempts.set(a, 57)
Attempts.started(a, "level02")
assert(a.n == 57 and a.byHand, "the next run has the number that was set")
Attempts.moved(a)
Attempts.finished(a)
Attempts.started(a, "level03")
assert(a.n == 58, "carries on after a finish and on another level")
Attempts.nextMode(a)
Attempts.moved(a)
Attempts.started(a, "level03")
assert(a.mode == "stay" and a.n == 58, "stays for a retake")
Attempts.nextMode(a)
Attempts.started(a, "level03")
assert(Attempts.text(a) == "", "off")
Attempts.nextMode(a)
Attempts.started(a, "level03")
assert(Attempts.text(a) == "ATTEMPT 1" and not a.byHand, "and by itself again")
Attempts.set(a, -5)
assert(a.n == 0, "not below 0")
Attempts.set(a, 1e9)
Attempts.moved(a)
Attempts.started(a, "level03")
assert(a.n == Attempts.MAX, "not above the most it shows")
assert(Attempts.parse("1,000") == 1000 and Attempts.parse(" 42 ") == 42, "typed numbers")
assert(Attempts.parse("") == nil and Attempts.parse("abc") == nil, "not numbers")
assert(Attempts.parse("99999999999999999999") == Attempts.MAX, "far too big")

-- Every level has parts to jump to, and each start leaves time to react.
local count = 0
for _, id in LevelRegistry.ORDER do
	local level = LevelRegistry.get(id)
	assert(level)
	local parts = FilmSpots.parts(level)
	assert(#parts > 0 or level.def.checkpoints, `{id} has no parts`)
	local lastX = -math.huge
	for _, part in parts do
		count += 1
		assert(part.start > lastX and part.x0 - part.start >= 30, `{id} {part.name}: order or run-up`)
		lastX = part.x1
		local s = FilmSpots.place(level, part.start, FilmSpots.SPEED)
		assert(s and s.meter == 1 and FilmSpots.isCalm(s), `{id} {part.name}: ready to ride`)
		local before = BikeSim.clone(s)
		for _ = 1, 20 do
			BikeSim.step(s, BikeSim.INPUT_HOLD, level)
		end
		assert(s.status == "running" and s.x > before.x + 10, `{id} {part.name}: rides on`)
	end
end
print(`  {count} parts`)

-- Infinite: every section can open the road, and both sides build the same road.
for _, i in FilmSpots.sections() do
	local name = Infinite.CHUNKS[i].name
	local lv, gen = FilmSpots.course(1234, i, { 10, 25 })
	local lv2, gen2 = FilmSpots.course(1234, i, { 10, 25 })
	assert(gen.layout[1].name == name, `{name} comes first`)
	assert(#gen.layout == 17 and #gen.layout == #gen2.layout and gen.kit.x == gen2.kit.x, `{name}: the same road twice`)
	assert(#lv.segments == #lv2.segments, name)
	local s = FilmSpots.beforeSection(lv, gen)
	assert(s, `{name}: a place to start`)
	for _ = 1, 20 do
		BikeSim.step(s, BikeSim.INPUT_HOLD, lv)
	end
	assert(s.status == "running", `{name}: rides on`)
	assert(Infinite.clearedPoints(gen.layout, s.maxX) == 0, `{name}: no points yet`)
end
assert(#FilmSpots.sections() == #Infinite.CHUNKS, "all of them")

-- Before a crash: ride into something, go back, and the same presses crash the same way.
local level = LevelRegistry.get("level07") or LevelRegistry.get(LevelRegistry.ORDER[8])
assert(level)
local s = BikeSim.newState(level)
local calm: { Types.BikeState } = {}
local history: { [number]: Types.BikeState } = {}
while s.status == "running" and s.tick < 6000 do
	BikeSim.step(s, BikeSim.INPUT_HOLD, level)
	history[s.tick] = BikeSim.clone(s)
	if s.tick % FilmSpots.EVERY == 0 and FilmSpots.isCalm(s) then
		table.insert(calm, BikeSim.clone(s))
	end
end
assert(s.status == "crashed", "holding all the way crashes here")
local back = FilmSpots.beforeCrash(calm, s.tick)
assert(back and s.tick - back.tick >= math.min(s.tick - calm[1].tick, FilmSpots.BEFORE_CRASH), "time to react")
local again = BikeSim.clone(back)
while again.status == "running" do
	BikeSim.step(again, BikeSim.INPUT_HOLD, level)
end
assert(again.tick == s.tick and math.abs(again.x - s.x) < 1e-6, "everything is where it was")
assert(FilmSpots.beforeCrash({}, 100) == nil, "nothing to go back to")

-- Slow motion: starts after the crash, ends on it, and is over in a few seconds.
local r = FailReplay.new(history, s.tick)
assert(r and #r.frames == FailReplay.TICKS, "two seconds of it")
local beats, t, playing = {}, 0, 0
local lastTick = 0
while t < 20 do
	t += 1 / 60
	local beat = FailReplay.step(r, 1 / 60)
	if FailReplay.isPlaying(r) then
		playing += 1 / 60
		local p, q, k = FailReplay.pose(r)
		assert(q.tick == p.tick + 1 and k >= 0 and k <= 1 and p.tick >= lastTick, "runs forward")
		lastTick = p.tick
	end
	if beat then
		table.insert(beats, beat)
		if beat == "done" then
			break
		end
	end
end
assert(table.concat(beats, " ") == "start hit done" and lastTick >= s.tick - 3, table.concat(beats, " "))
assert(playing > 3 and playing < 6, `{playing} s of slow motion`)
assert(FailReplay.new({}, 50) == nil, "too short")
