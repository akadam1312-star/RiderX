--!strict
-- Leaderboards: what they sort on, ranks, how many riders a run beats, and the words.

local DailyLevels = require("../src/shared/DailyLevels")
local Leaderboard = require("../src/shared/Leaderboard")

print("Leaderboard")

local function ok(name: string, cond: boolean)
	if not cond then
		error(`FAILED: {name}`, 0)
	end
	print(`  ok  {name}`)
end

local function same(name: string, got: any, want: any)
	ok(`{name} ({got})`, got == want)
end

local INF = Leaderboard.INFINITE
local daily = DailyLevels.on(20000)[1].id

-- Values
local v = Leaderboard.dailyValue(24, 60 * 21)
local points, seconds = Leaderboard.read(daily, v)
ok("a daily value gives its points and time back", points == 24 and seconds == 21)
ok("points come first", Leaderboard.dailyValue(25, 60 * 90) > Leaderboard.dailyValue(24, 60 * 10))
ok("then the faster time", Leaderboard.dailyValue(24, 60 * 10) > Leaderboard.dailyValue(24, 60 * 11))
ok("a very slow run stays under the next point", Leaderboard.dailyValue(24, 1e9) > Leaderboard.dailyValue(23, 0))
same("infinite is just points", (Leaderboard.read(INF, 312)), 312)
ok("only today's daily boards", Leaderboard.isOpen(daily, 20000.5 * 86400) and not Leaderboard.isOpen(daily, 20003 * 86400))

-- Counts
local a: Leaderboard.Counts = {}
Leaderboard.move(a, nil, 30)
local b: Leaderboard.Counts = {}
Leaderboard.move(b, 30, 50) -- the same rider, improved on another server
local sum: Leaderboard.Counts = {}
Leaderboard.addAll(sum, Leaderboard.unpack(Leaderboard.pack(a)))
Leaderboard.addAll(sum, Leaderboard.unpack(Leaderboard.pack(b)))
ok("parts add up to one rider", sum[30] == nil and sum[50] == 1)
local junk = Leaderboard.unpack({ x = 3, ["5"] = "no", ["7"] = 2, ["1.5"] = 1 })
ok("junk is dropped", junk[7] == 2 and junk[5] == nil and junk[1.5] == nil)

-- A small board: the list is everyone.
local list = Leaderboard.merge({ { id = 1, value = 90 }, { id = 2, value = 40 }, { id = 3, value = 40 } }, { [4] = 60, [2] = 35 })
ok("newer bests go in, older ones don't", #list == 4 and list[2].id == 4 and list[3].id == 2 and list[3].value == 40)
local ranks = Leaderboard.ranks(list)
ok("equal scores share a place", ranks[3] == 3 and ranks[4] == 3)
local s = Leaderboard.standing(INF, Leaderboard.fromEntries(list), list, 60, nil, 60)
ok("second of four, beating two", s.rank == 2 and s.total == 4 and s.beaten == 2 and s.improved)
same("a percentage with few riders too", Leaderboard.headline(s), "YOU BEAT 66% OF RIDERS")
local worse = Leaderboard.standing(INF, Leaderboard.fromEntries(list), list, 60, 60, 41)
ok("a worse run keeps the rank", worse.rank == 2 and worse.beaten == 2 and not worse.improved and worse.rankBefore == nil)
same("and says it's about the run", Leaderboard.headline(worse), "THIS RUN BEATS 66% OF RIDERS")
same("a tie isn't a win", Leaderboard.standing(INF, Leaderboard.fromEntries(list), list, 60, 60, 40).beaten, 0)
local alone = Leaderboard.standing(INF, { [12] = 1 }, { { id = 1, value = 12 } }, 12, nil, 12)
ok("alone on the board", alone.rank == 1 and alone.total == 1)
same("alone is 100%", Leaderboard.headline(alone), "YOU BEAT 100% OF RIDERS")
local aloneWorse = Leaderboard.standing(INF, { [12] = 1 }, { { id = 1, value = 12 } }, 12, 12, 5)
same("alone on a worse run too", Leaderboard.headline(aloneWorse), "YOU BEAT 100% OF RIDERS")

-- A big one, checked against counting every rider.
math.randomseed(5)
local bests: { number } = {}
local entries: { Leaderboard.Entry } = {}
for i = 1, 20000 do
	bests[i] = math.floor(-40 * math.log(1 - math.random() * 0.9999)) + 1
	entries[i] = { id = i, value = bests[i] }
end
local all = Leaderboard.fromEntries(entries)
local top = Leaderboard.merge(entries, {})
local best100: { Leaderboard.Entry } = table.move(top, 1, 100, 1, {})
local right = true
for _, i in { 1, 7, 500, 9999, 20000 } do
	local mine = bests[i]
	local higher, lower = 0, 0
	for _, other in bests do
		higher += if other > mine then 1 else 0
		lower += if other < mine then 1 else 0
	end
	local st = Leaderboard.standing(INF, all, best100, mine, nil, mine)
	right = right and st.rank == higher + 1 and st.beaten == lower and st.total == 20000
end
ok("rank and riders beaten are exact in 20,000", right)
local moved = table.clone(all)
Leaderboard.move(moved, bests[7], 130)
local up = Leaderboard.standing(INF, moved, best100, 130, bests[7], 130)
local wasAt = Leaderboard.standing(INF, all, best100, bests[7], nil, bests[7]).rank
ok("places climbed", up.rankBefore == wasAt and up.rank < wasAt)
-- Counts that haven't caught up can't put you inside a list you're not on.
ok("the list leads", Leaderboard.standing(INF, {}, best100, 1, nil, 1).rank == 101)

-- Words
same("thousands", Leaderboard.number(1234567), "1,234,567")
same("hundreds", Leaderboard.number(312), "312")
same("rounded down", Leaderboard.percent(0.8999), "89%")
same("a tiny share isn't nothing", Leaderboard.percent(0.0001), "0.1%")
same("90 is 90", Leaderboard.percent(0.9), "90%")
same("29 is 29", Leaderboard.percent(0.29), "29%")
same("nearly everyone isn't everyone", Leaderboard.percent(0.99999), "99.9%")
local function line(beaten: number, total: number): string
	return Leaderboard.headline({
		board = INF, rank = 5, total = total, beaten = beaten, improved = true, best = 1, top = 1, middle = 1,
	})
end
same("a share", line(900, 1001), "YOU BEAT 90% OF RIDERS")
same("under one percent", line(3, 1001), "YOU BEAT 0.3% OF RIDERS")
same("everyone", line(1000, 1001), "YOU BEAT 100% OF RIDERS")
same("nobody yet", line(0, 1001), "YOU BEAT 0% OF RIDERS")
