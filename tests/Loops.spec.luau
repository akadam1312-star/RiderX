--!strict
-- Loop-de-loops: ride all the way round with speed, fall off without it. Infinite
-- courses grow page by page the same way on server and client.

local BikeSim = require("../src/shared/BikeSim")
local Bot = require("./helpers/Bot")
local Infinite = require("../src/shared/Infinite")
local LevelKit = require("../src/shared/LevelKit")
local Track = require("../src/shared/Track")

print("Loops")

local function loopLevel(runIn: number): Track.CompiledLevel
	local k = LevelKit.new(-40, 0)
	LevelKit.flat(k, runIn)
	LevelKit.loop(k, 13)
	LevelKit.flat(k, 200)
	return Track.compile(LevelKit.build(k, "loop-test", "Loop", 100))
end

-- Holds the throttle for `holdTicks`, then coasts. Returns the state and whether the
-- bike went all the way round.
local function ride(level: Track.CompiledLevel, holdTicks: number): (any, boolean, boolean)
	local s = BikeSim.newState(level)
	local loopX = (level.def.loops :: any)[1].x
	local wasIn, maxAngle = false, 0
	for t = 1, 60 * 20 do
		BikeSim.step(s, if t <= holdTicks then 1 else 0, level)
		if s.loop then
			wasIn = true
			maxAngle = math.max(maxAngle, s.loopAngle)
		end
		if s.status ~= "running" or (wasIn and not s.loop and s.x > loopX + 40 and s.grounded) then
			break
		end
	end
	return s, wasIn and maxAngle > 6 and s.status == "running", wasIn
end

local fast, fastOk = ride(loopLevel(200), 60 * 20)
assert(fastOk, `full-speed loop failed: {fast.status} {fast.crashReason} x={fast.x}`)
-- Only a short run-up: too slow at the loop, so it comes off partway round.
local slow, slowOk, slowIn = ride(loopLevel(30), 60 * 20)
assert(slowIn and not slowOk, `a slow bike made it round the loop (entered: {slowIn})`)
print(string.format("  fast round: ok, slow: %s at x=%.0f", slow.status, slow.x))

-- Paging: the same seed and the same scores give the same course.
local _, g1 = Infinite.newCourse(7)
local _, g2 = Infinite.newCourse(7)
for _, score in { 5, 40, 120 } do
	Infinite.addPage(g1, score)
	Infinite.addPage(g2, score)
end
assert(#g1.def.pieces == #g2.def.pieces and g1.kit.x == g2.kit.x, "paging is not deterministic")
-- Higher scores pick harder sections.
assert(Infinite.difficultyForScore(0) < 1.1 and Infinite.difficultyForScore(100) > 3.8, "difficulty by score")

-- Extending in place keeps earlier hazards and shards where they were.
local level, gen = Infinite.newCourse(11)
local shardsBefore = #(level.def.shards or {})
local segsBefore = #level.segments
Infinite.extend(level, gen, 60)
assert(#level.segments > segsBefore and #(level.def.shards or {}) >= shardsBefore, "extend grew nothing")
print("  paging: ok")

-- The bot gets through courses made only of loops and swoops.
do
	local saved = Infinite.CHUNKS
	local keep = {}
	for _, c in saved do
		if c.name == "loop" or c.name == "swoop" or c.name == "loop kick" or c.name == "swoop loop" or c.name == "hop" then
			table.insert(keep, c)
		end
	end
	Infinite.CHUNKS = keep
	local failed = {}
	for seed = 1, 6 do
		local def = Infinite.generate(seed, 8, 60)
		local r = Bot.solve(Track.compile(def), 3, 60)
		if r.state.status ~= "finished" then
			table.insert(failed, `seed {seed}: {r.state.crashReason} at x={math.floor(r.state.x)}`)
		end
	end
	Infinite.CHUNKS = saved
	assert(#failed == 0, `bot failed loop courses: {table.concat(failed, ", ")}`)
	print("  bot rides loops and swoops: ok")
end
