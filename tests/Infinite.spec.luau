--!strict
-- Infinite mode: courses are the same for the same seed, get harder further in, keep
-- every phase section fair, and the bot can ride a good way into them.

local Bot = require("./helpers/Bot")
local Explorer = require("./helpers/Explorer")
local Fairness = require("./helpers/Fairness")
local Infinite = require("../src/shared/Infinite")
local LevelKit = require("../src/shared/LevelKit")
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
for score = 1, 200 do
	assert(Infinite.difficultyForScore(score) >= Infinite.difficultyForScore(score - 1), "gets easier")
end

-- Fresh all the way: no section comes back soon, the same kind is rarely twice in a row, and
-- there's a big fall to breathe in every few sections.
do
	local byName: { [string]: Infinite.Chunk } = {}
	for _, c in Infinite.CHUNKS do
		byName[c.name] = c
	end
	local pairsSeen, same = 0, 0
	for seed = 1, 40 do
		local gen = Infinite.newGenerator(seed * 7919)
		for page = 0, 14 do
			Infinite.addPage(gen, page * 11)
		end
		local since = 0
		for i, p in gen.layout do
			for back = 1, Infinite.NO_REPEAT do
				local earlier = gen.layout[i - back]
				assert(not earlier or earlier.name ~= p.name, `seed {seed}: {p.name} again after {back}`)
			end
			since = if byName[p.name].show then 0 else since + 1
			assert(since <= Infinite.SHOW_EVERY + 3, `seed {seed}: no big fall for {since} sections`)
			if i > 1 then
				pairsSeen += 1
				same += if byName[p.name].family == byName[gen.layout[i - 1].name].family then 1 else 0
			end
		end
	end
	print(string.format("  the same kind twice in a row: %.0f%%", same / pairsSeen * 100))
	assert(same / pairsSeen < 0.15, "too much of the same kind")
end

-- What a rider actually meets: ride many live courses page by page, and look at the
-- sections reached around a score (not the big falls: those are breathers on purpose).
-- Levels 21-30 stuff by 55, the hardest dailies by 130.
do
	local function share(at: number, tier: number): number
		local hits, total = 0, 0
		local tiers: { [string]: number } = {}
		for _, c in Infinite.CHUNKS do
			tiers[c.name] = if c.show then 0 else c.tier
		end
		for seed = 1, 60 do
			local _, gen = Infinite.newCourse(seed * 7919)
			local score, i = 0, 1
			while score < at + 15 do
				if Infinite.needsPage(gen, gen.layout[i].x) then
					Infinite.addPage(gen, score)
				end
				if math.abs(score - at) <= 10 and tiers[gen.layout[i].name] > 0 then
					total += 1
					hits += if tiers[gen.layout[i].name] >= tier then 1 else 0
				end
				score += gen.layout[i].points + 1 -- a flip a section
				i += 1
			end
		end
		return hits / total
	end
	local early, at55, at130, hardest = share(10, 4), share(55, 5), share(130, 5), share(130, 6)
	print(string.format("  hard sections: %.0f%% at 10, %.0f%% at 55, %.0f%% at 130 (%.0f%% hardest)", early * 100, at55 * 100, at130 * 100, hardest * 100))
	assert(early < 0.15, "too hard too soon")
	assert(at55 > 0.6, "not at levels 21-30 by 55")
	assert(at130 > 0.9 and hardest > 0.6, "not at the hardest daily levels by 130")
end

-- The bot has to get through short courses from the start (InfiniteDeep.spec does the ones
-- that begin deeper in).
local failed = {}
local t0 = os.clock()
local cases = {}
for seed = 1, 8 do
	table.insert(cases, { seed = seed, skip = 0, count = 14 })
end
for _, case in cases do
	local def, layout = Infinite.generate(case.seed, case.count, case.skip)
	local level = Track.compile(def)
	local r = Explorer.solve(level, 150)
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

-- Orbiting bars: the pose circles the point while the bar turns, riding blind hits them
-- some of the time, and the bot gets past on throttle timing alone (no phase).
do
	local o = {
		kind = "bar" :: "bar",
		x = 10,
		y = 13,
		hx = 7,
		hy = 0.7,
		spin = 2,
		orbit = { r = 4, spin = 1, phase = 0 },
	}
	local x, y, angle = Track.obstaclePose(o, math.pi / 2)
	assert(math.abs(x - 10) < 1e-6 and math.abs(y - 17) < 1e-6, "orbit position")
	assert(math.abs(angle - math.pi) < 1e-6, "orbiting bar's own spin")

	-- Each section on its own, after run-ups of many lengths so the bike arrives at
	-- every part of the swing.
	for _, name in { "orbit bar", "orbit pair" } do
		local chunk
		for _, c in Infinite.CHUNKS do
			if c.name == name then
				chunk = c
			end
		end
		assert(chunk, `no section called {name}`)
		local dead, stuck = 0, {}
		for i = 0, 23 do
			local k = LevelKit.new(-40, 0)
			LevelKit.flat(k, 80 + i * 23)
			chunk.build(k)
			LevelKit.flat(k, 200) -- the finish line sits well short of the end
			local level = Track.compile(LevelKit.build(k, "orbit", "Orbit", -80))
			Fairness.check(name, level.def)
			if Bot.run(level, 0, false, {}).state.status ~= "finished" then
				dead += 1
				-- Caught at full throttle: easing off (no phase) has to get through.
				-- The pair may need its phase block instead.
				local r = Bot.solve(level, 0, 60, name == "orbit pair")
				if r.state.status ~= "finished" then
					table.insert(stuck, i)
				end
			end
		end
		print(`  {name}: {dead}/24 blind runs hit it`)
		assert(dead > 0, `{name} never blocks a rider who doesn't time it`)
		assert(#stuck == 0, `{name}: bot stuck on run-ups {table.concat(stuck, ", ")}`)
	end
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
