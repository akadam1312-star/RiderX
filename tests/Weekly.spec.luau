--!strict
-- The weekly race: when it changes, the same track for everyone, and what it pays.

local Infinite = require("../src/shared/Infinite")
local Leaderboard = require("../src/shared/Leaderboard")
local ProfileData = require("../src/shared/ProfileData")
local Weekly = require("../src/shared/Weekly")

print("Weekly race")

local function ok(name: string, cond: boolean)
	if not cond then
		error(`FAILED: {name}`, 0)
	end
	print(`  ok  {name}`)
end

local MONDAY = 1798416000 -- Monday 28 December 2026, 00:00 UTC
local DAY = 86400

-- When
local week = Weekly.weekOf(MONDAY)
local id = Weekly.id(week)
ok("starts on Monday", Weekly.weekOf(MONDAY - 1) == week - 1 and Weekly.weekOf(MONDAY + 7 * DAY - 1) == week)
ok("ends where the next one starts", Weekly.endOf(week) == MONDAY + 7 * DAY)
ok("ids read back", Weekly.parse(id) == week and Weekly.parse("weekly-") == nil and Weekly.parse("infinite") == nil)
ok("open all week", Weekly.isOpen(id, MONDAY) and Weekly.isOpen(id, MONDAY + 7 * DAY - 1))
ok("and a little after", Weekly.isOpen(id, MONDAY + 7 * DAY + 60) and not Weekly.isOpen(id, MONDAY + 7 * DAY + 601))
ok("not before", not Weekly.isOpen(Weekly.id(week + 1), MONDAY + 3 * DAY))
ok("its board is open with it", Leaderboard.isOpen(id, MONDAY) and not Leaderboard.isOpen(id, MONDAY + 8 * DAY))
ok("ridden like infinite", Weekly.isEndless(id) and Weekly.isEndless(Infinite.ID) and not Weekly.isEndless("level01"))
ok("time left", Weekly.timeLeft(MONDAY + DAY) == "6D 0H" and Weekly.timeLeft(MONDAY + 7 * DAY - 90) == "2M")

-- One track, whatever anyone scores
local function names(w: number, pages: number): string
	local level, gen = Infinite.newCourse(Weekly.seed(w))
	for _ = 1, pages do
		Infinite.extend(level, gen, Weekly.pageScore(gen))
	end
	local out: { string } = {}
	for _, p in gen.layout do
		table.insert(out, `{p.name}@{p.x}`)
	end
	return table.concat(out, ",")
end
ok("the same track twice", names(week, 8) == names(week, 8))
ok("another one next week", names(week, 2) ~= names(week + 1, 2))
for w = week, week + 20 do
	assert(Infinite.isSeed(Weekly.seed(w)))
end
local level, gen = Infinite.newCourse(Weekly.seed(week))
local last = -1
local climbs = true
for _ = 1, 10 do
	local score = Weekly.pageScore(gen)
	climbs = climbs and score > last
	last = score
	Infinite.extend(level, gen, score)
end
ok(`gets harder all the way (page 12 at {last})`, climbs and last > 95)

-- Pay
ok("goals add up", Weekly.goalShards(19) == 0 and Weekly.goalShards(50) == 15 and Weekly.goalShards(500) == 35)
local function shards(rank: number, total: number): number
	local p = Weekly.prizeFor(rank, total)
	return if p then p.shards else 0
end
ok("prizes by place", shards(1, 1) == 60 and shards(3, 500) == 40 and shards(10, 500) == 25)
ok("then by share", shards(50, 500) == 15 and shards(51, 500) == 8 and shards(250, 500) == 8 and shards(251, 500) == 0)
ok("places in words", Weekly.ordinal(1) == "1st" and Weekly.ordinal(12) == "12th" and Weekly.ordinal(103) == "103rd")

-- In the profile
local p = ProfileData.new()
local isBest, before, paid = ProfileData.rateWeekly(p, id, 55)
ok("the first run pays its goals", isBest and before == 0 and paid == 15 and ProfileData.balance(p, 0) == 15)
isBest, before, paid = ProfileData.rateWeekly(p, id, 40)
ok("a worse one nothing", not isBest and before == 55 and paid == 0)
isBest, before, paid = ProfileData.rateWeekly(p, id, 120)
ok("a better one the rest", isBest and paid == 20 and ProfileData.balance(p, 0) == 35)
ok("not settled while places can change", #ProfileData.unsettledWeeks(p, Weekly.endOf(week) + 60) == 0)
local due = ProfileData.unsettledWeeks(p, Weekly.endOf(week) + 90 * DAY)
ok("still due long after", #due == 1 and due[1] == id)
local other = ProfileData.sanitize(ProfileData.toStored(p, nil))
ok("settled once", ProfileData.settleWeek(p, id, 25) and not ProfileData.settleWeek(p, id, 25) and #ProfileData.unsettledWeeks(p, 1e10) == 0)
ok("the prize is in the balance", ProfileData.balance(p, 0) == 60)
ProfileData.settleWeek(other, id, 25)
ok("two servers settling pay once", ProfileData.balance(ProfileData.merge(other, p), 0) == 60)
local saved = ProfileData.sanitize(ProfileData.toStored(p, nil))
ok("saved and read back", saved.weekly[id].best == 120 and saved.weekly[id].prize == 25)
local none = ProfileData.new()
ProfileData.rateWeekly(none, id, 5)
ProfileData.settleWeek(none, id, 0)
ok("no prize also settles", #ProfileData.unsettledWeeks(ProfileData.sanitize(ProfileData.toStored(none, nil)), 1e10) == 0)

ok("what's next, in words", Weekly.line(12, 9, 0) == "11 more points for 5 shards" and Weekly.line(120, 90, 0) == nil)
ok("and what was paid", Weekly.line(55, 55, 15) == "Goal reached: +15 shards!")
