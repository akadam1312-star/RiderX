--!strict
-- Infinite mode: courses are the same for the same seed, get harder further in, keep
-- every phase section fair, and the bot can ride a good way into them.

local Bot = require("./helpers/Bot")
local Fairness = require("./helpers/Fairness")
local Infinite = require("../src/shared/Infinite")
local Track = require("../src/shared/Track")

print("Infinite")

-- Same seed, same course; different seed, different course.
local a = Infinite.generate(42)
local b = Infinite.generate(42)
local c = Infinite.generate(43)
assert(#a.pieces == #b.pieces and a.finishX == b.finishX, "same seed gave different courses")
assert(a.finishX ~= c.finishX or #a.pieces ~= #c.pieces, "different seeds gave the same course")
print(string.format("  full course: %d studs, %d ground pieces", a.finishX, #a.pieces))

-- Every full course keeps phase sections fair.
for seed = 1, 30 do
	Fairness.check(`seed {seed}`, Infinite.generate(seed))
end
print("  hazard groups fit in one phase: ok")

-- Easy sections first, hard ones later.
assert(Infinite.difficulty(0) < 1.2 and Infinite.difficulty(100) > 3.8, "difficulty curve")

-- The bot has to get through short courses: some from the start, and some that begin
-- deeper in (where the hard sections show up), so every section type gets ridden.
local failed = {}
local t0 = os.clock()
local cases = {}
for seed = 1, 8 do
	table.insert(cases, { seed = seed, skip = 0, count = 14 })
end
for seed = 9, 20 do
	table.insert(cases, { seed = seed, skip = if seed % 2 == 0 then 60 else 25, count = 10 })
end
for _, case in cases do
	local def, layout = Infinite.generate(case.seed, case.count, case.skip)
	local level = Track.compile(def)
	local r = Bot.solve(level, 3, 80)
	local s = r.state
	local section = "start"
	for _, p in layout do
		if p.x <= s.x then
			section = p.name
		end
	end
	print(
		string.format(
			"  seed %-3d skip %-2d %-9s %-12s x=%5.0f/%-5.0f score=%d",
			case.seed,
			case.skip,
			s.status,
			if s.status == "finished" then "" else `{s.crashReason} ({section})`,
			s.x,
			level.def.finishX,
			Infinite.score(s, layout)
		)
	)
	if s.status ~= "finished" then
		table.insert(failed, `seed {case.seed} at {section}`)
	end
end
print(string.format("  (%.1fs)", os.clock() - t0))
if #failed > 0 then
	error(`bot could not ride: {table.concat(failed, ", ")}`, 0)
end

-- Spinning bars really block the way: riding flat out without timing them (and
-- without phase) has to die on some courses.
do
	local saved = Infinite.CHUNKS
	local keep = {}
	for _, c in saved do
		if c.name == "hop" or c.name == "spin bar" then
			table.insert(keep, c)
		end
	end
	Infinite.CHUNKS = keep
	local dead = 0
	for seed = 1, 12 do
		local r = Bot.solve(Track.compile(Infinite.generate(seed, 8)), 0, 0, false)
		if r.state.status ~= "finished" then
			dead += 1
		end
	end
	Infinite.CHUNKS = saved
	if dead == 0 then
		error("spinning bars never block a rider who doesn't time them", 0)
	end
	print(`  spinning bars need timing: ok ({dead}/12 blind runs hit one)`)
end

-- Distance points: one per Config.Score.distanceMeters, on top of flips and sections.
do
	local S = require("../src/shared/Config").Score
	local step = S.distanceMeters * S.studsPerMeter
	assert(Infinite.distancePoints(-50) == 0, "negative distance scored")
	assert(Infinite.distancePoints(step - 1) == 0, "scored before the first mark")
	assert(Infinite.distancePoints(step * 3 + 1) == 3, "wrong distance points")
	print("  distance points ok")
end
