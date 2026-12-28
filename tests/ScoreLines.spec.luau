--!strict
-- The lines for the scores to beat: which ones there are, that passing one means the score
-- is beaten, and that recent scores survive saving.

local BikeSim = require("../src/shared/BikeSim")
local Infinite = require("../src/shared/Infinite")
local ProfileData = require("../src/shared/ProfileData")
local ScoreLines = require("../src/shared/ScoreLines")

print("ScoreLines")

local function ok(name: string, cond: boolean)
	if not cond then
		error(`FAILED: {name}`, 0)
	end
	print(`  ok  {name}`)
end

local function text(goals: { ScoreLines.Goal }): string
	local out: { string } = {}
	for _, g in goals do
		table.insert(out, `{g.label} {g.score}`)
	end
	return table.concat(out, ", ")
end

ok("nothing to beat on the first run", #ScoreLines.goals(0, {}, nil) == 0)
ok("all four", text(ScoreLines.goals(64, { 64, 20, 30 }, { name = "Sam", score = 84 })) == "BEST 64, LAST 30, AVERAGE 38, Sam 84")
ok("your best was your last run: one line", text(ScoreLines.goals(64, { 10, 64 }, nil)) == "BEST 64")
ok("no average of two runs", text(ScoreLines.goals(64, { 10, 20 }, nil)) == "BEST 64, LAST 20")
ok("a last run of 0 gets no line", text(ScoreLines.goals(64, { 0 }, nil)) == "BEST 64")
ok("a friend on your score keeps their line", text(ScoreLines.goals(64, {}, { name = "Sam", score = 64 })) == "BEST 64, Sam 64")

local friends: { ScoreLines.Friend } = { { name = "A", score = 20 }, { name = "B", score = 90 }, { name = "C", score = 70 }, { name = "D", score = 45 } }
local function picked(best: number): string
	local f = ScoreLines.pickFriend(best, friends)
	return if f then f.name else "-"
end
ok("the first friend above you", picked(50) == "C" and picked(70) == "B")
ok("the best friend once you're above all of them", picked(500) == "B")
ok("no friends, no line", ScoreLines.pickFriend(10, {}) == nil)

-- Ride the points of real courses: a line is where the score first goes past.
do
	local checked, unbuilt = 0, 0
	for seed = 1, 12 do
		local level, gen = Infinite.newCourse(seed)
		Infinite.extend(level, gen, 30)
		local s = BikeSim.newState(level)
		for _, flips in { 0, 7 } do
			s.score = flips
			for score = 0, 90 do
				local x = ScoreLines.place(gen.layout, flips, score)
				if not x then
					s.maxX = gen.layout[#gen.layout].x
					assert(Infinite.score(s, gen.layout) <= score, `seed {seed}: {score} is on the course but got no line`)
					unbuilt += 1
					continue
				end
				s.maxX = x
				assert(Infinite.score(s, gen.layout) > score, `seed {seed}: at the line of {score} it isn't beaten`)
				s.maxX = x - 0.01
				assert(x == 0 or Infinite.score(s, gen.layout) <= score, `seed {seed}: {score} is beaten before its line`)
				local closer = ScoreLines.place(gen.layout, flips + 1, score) :: number
				assert(closer <= x, `seed {seed}: a flip moved the line of {score} away`)
				checked += 1
			end
		end
	end
	ok(`{checked} lines stand exactly where the score is beaten, {unbuilt} are past the course so far`, checked > 300 and unbuilt > 0)
end

do
	local function profile(runs: number, recent: { number }): ProfileData.Profile
		local p = ProfileData.new()
		p.infiniteRuns = runs
		p.recentInfinite = recent
		return p
	end
	local function same(p: ProfileData.Profile, runs: number, recent: string): boolean
		return p.infiniteRuns == runs and table.concat(p.recentInfinite, " ") == recent
	end
	local stored, mine = profile(2, { 5, 6 }), profile(3, { 5, 6, 7 })
	ok("the newer list wins", same(ProfileData.merge(stored, mine, true), 3, "5 6 7") and same(ProfileData.merge(mine, stored, true), 3, "5 6 7"))
	local late = ProfileData.merge(stored, profile(1, { 9 }), false)
	ok("runs from before the profile loaded go on the end", same(late, 3, "5 6 9"))
	ok("and only once", same(ProfileData.merge(late, profile(1, { 9 }), true), 3, "5 6 9"))
	ok("saved and read back", same(ProfileData.read(ProfileData.toStored(mine, nil), 1), 3, "5 6 7"))
	local junk = ProfileData.sanitize({ recentInfinite = { 4, "x", -3, 0 / 0, 8.7 } })
	ok("junk is dropped", table.concat(junk.recentInfinite, " ") == "4 0 8")
	local long: { number } = {}
	for i = 1, 50 do
		ScoreLines.record(long, i)
	end
	ok("only the recent runs are kept", #long == ScoreLines.RECENT and long[#long] == 50)
end
