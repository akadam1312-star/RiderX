--!strict
-- The hard infinite sections (levels 21-30 and the hardest daily levels): each one has a
-- way through whenever you arrive, never clips, and a server replaying a rider's inputs
-- on its own copy of a hard course ends up in exactly the same place.

local BikeSim = require("../src/shared/BikeSim")
local Bot = require("./helpers/Bot")
local Fairness = require("./helpers/Fairness")
local Infinite = require("../src/shared/Infinite")
local InfiniteHard = require("../src/shared/InfiniteHard")
local InputCodec = require("../src/shared/InputCodec")
local LevelKit = require("../src/shared/LevelKit")
local Track = require("../src/shared/Track")

print("InfiniteHard")

local seed = 77
local function between(a: number, b: number): number
	seed = (seed * 48271) % 2147483647
	return a + (b - a) * seed / 2147483647
end

-- Rides with a few random easings-off until one gets through, like a player on a few goes.
local function passable(level: Track.CompiledLevel, len: number): boolean
	for try = 1, 40 do
		Bot.reads = try % 2 == 0
		Bot.cruise = if try % 3 == 1 then nil else between(55, 90)
		local coasts = {}
		for _ = 1, try % 4 do
			local x = between(0, len)
			table.insert(coasts, { x0 = x, x1 = x + between(10, 70) })
		end
		local done = Bot.run(level, 0, true, coasts).state.status == "finished"
		Bot.reads, Bot.cruise = false, nil
		if done then
			return true
		end
	end
	return false
end

local names: { [string]: boolean } = {}
for _, c in Infinite.CHUNKS do
	assert(not names[c.name], `two sections called {c.name}`)
	names[c.name] = true
end

for _, c in InfiniteHard do
	local stuck = {}
	for i = 1, 10 do
		local k = LevelKit.new(-40, 0)
		LevelKit.flat(k, 130 + i * 41)
		local before = k.y
		c.build(k)
		assert(c.drops or k.y > before - 90, `{c.name} ends far lower than it starts: mark it drops`)
		LevelKit.flat(k, 200)
		local level = Track.compile(LevelKit.build(k, "hard", c.name, -150))
		level.def.fallDepth = Infinite.FALL_DEPTH
		Fairness.check(c.name, level.def)
		if not passable(level, k.x - 200) then
			table.insert(stuck, i)
		end
	end
	assert(#stuck == 0, `{c.name}: no way through on arrivals {table.concat(stuck, ", ")}`)
	print(`  {c.name}: ok`)
end

-- Client and server each grow their own copy of a course; the inputs of one give the same
-- ride on the other.
for run = 1, 4 do
	local clientLevel, clientGen = Infinite.newCourse(run * 101)
	local serverLevel, serverGen = Infinite.newCourse(run * 101)
	for _ = 1, 6 do
		Infinite.extend(clientLevel, clientGen, 150)
		Infinite.extend(serverLevel, serverGen, 150)
	end
	local r = Bot.run(clientLevel, 1, true, {})
	local s = BikeSim.newState(serverLevel)
	for i = 1, #r.inputs do
		BikeSim.step(s, InputCodec.at(r.inputs, i), serverLevel)
	end
	assert(s.x == r.state.x and s.y == r.state.y and s.status == r.state.status, "server replay differs")
	assert(Infinite.score(s, serverGen.layout) == Infinite.score(r.state, clientGen.layout), "server score differs")
end
print("  server replay matches: ok")
