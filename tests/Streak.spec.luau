--!strict
-- The daily streak: which day it is, what it pays, missed days, saving and merging.

local ProfileData = require("../src/shared/ProfileData")
local Streak = require("../src/shared/Streak")

print("Streak")

local function ok(name: string, cond: boolean)
	if not cond then
		error(`FAILED: {name}`, 0)
	end
	print(`  ok  {name}`)
end

local DAY = 86400
local T = 20600 * DAY + 18 * 3600 -- six in the evening UTC

-- Counting and paying
do
	local s = Streak.new()
	local first = Streak.today(s, T)
	ok("a new player starts at day 1", first.count == 1 and not first.done and first.shards == Streak.SHARDS[1])
	ok("the first ride pays", Streak.ride(s, T) == Streak.SHARDS[1] and s.count == 1)
	ok("the second one that day doesn't", Streak.ride(s, T + 60) == 0 and s.count == 1)
	ok("today is done", Streak.today(s, T + 60).done)
	ok("a server a day behind can't pay again", Streak.ride(s, T - DAY) == 0 and Streak.today(s, T - DAY).done)

	local total = s.paid
	for i = 2, 7 do
		local paid = Streak.ride(s, T + (i - 1) * DAY)
		assert(paid == Streak.SHARDS[i] and s.count == i, `day {i}`)
		total += paid
	end
	ok("each day in a row pays its own amount", s.paid == total)
	ok("day 8 starts the seven again and counts on", Streak.ride(s, T + 7 * DAY) == Streak.SHARDS[1] and s.count == 8)
	for i = 2, #Streak.SHARDS do
		assert(Streak.SHARDS[i] > Streak.SHARDS[i - 1], "later days pay more")
	end
end

-- Missed days
do
	local s = Streak.new()
	Streak.ride(s, T)
	ok("one missed day is forgiven", Streak.today(s, T + 2 * DAY).count == 2)
	ok("two start it over", Streak.today(s, T + 3 * DAY).count == 1)
	Streak.ride(s, T + 3 * DAY)
	ok("starting over keeps the shards", s.count == 1 and s.paid == 2 * Streak.SHARDS[1])
	-- Monday 18:00 and Tuesday 20:00 in New York are Monday 23:00 and Wednesday 01:00 UTC.
	local evening = Streak.new()
	Streak.ride(evening, 20600 * DAY + 23 * 3600)
	ok("riding every evening never breaks it", Streak.today(evening, 20602 * DAY + 3600).count == 2)
end

-- The reminder
do
	for hour = 0, 23 do
		local now = 20600 * DAY + hour * 3600 + 1
		local at = Streak.remindAt(now)
		local s = Streak.new()
		Streak.ride(s, now)
		local then_ = Streak.today(s, at)
		assert(not then_.done and then_.count == 2, `a reminder after riding at {hour}:00 comes when the next day can be ridden`)
		assert(at - now <= DAY + 60, "and within a day")
	end
	ok("a reminder comes when the next day is open", true)
end

-- Saving
do
	local s = Streak.new()
	Streak.ride(s, T)
	s.reminder = "abc"
	local back = Streak.sanitize(s)
	ok("saving keeps it", back.day == s.day and back.count == 1 and back.paid == s.paid and back.reminder == "abc")
	local junk = Streak.sanitize({ day = "x", count = 0 / 0, paid = -5, reminder = 3 })
	ok("junk becomes a fresh streak", junk.day == 0 and junk.count == 0 and junk.paid == 0 and junk.reminder == "")
	ok("a profile from before has none", ProfileData.sanitize({}).streak.count == 0)
	local p = ProfileData.new()
	local before = ProfileData.balance(p, 0)
	local paid = Streak.ride(p.streak, T)
	ok("its shards can be spent", ProfileData.balance(p, 0) == before + paid)
end

-- Two copies
do
	local stored = Streak.new()
	Streak.ride(stored, T)
	Streak.ride(stored, T + DAY)
	local mine = table.clone(stored)
	Streak.ride(mine, T + 2 * DAY)
	local m = Streak.merge(stored, mine)
	ok("the latest one wins", m.count == 3 and m.paid == mine.paid)
	m = Streak.merge(mine, stored)
	ok("whichever way round", m.count == 3 and m.paid == mine.paid)

	-- The load failed, so this session started counting from one.
	local blank = Streak.new()
	Streak.ride(blank, T + 2 * DAY)
	m = Streak.merge(stored, blank)
	ok("a failed load doesn't break a streak", m.count == 3 and m.paid == stored.paid + blank.paid)
	local again = Streak.merge(m, blank)
	ok("merging it again changes nothing", again.count == 3 and again.paid == m.paid)

	-- Started over after a real gap.
	local late = table.clone(stored)
	Streak.ride(late, T + 9 * DAY)
	m = Streak.merge(stored, late)
	ok("a streak that ended stays ended", m.count == 1 and m.paid == late.paid)
	ok("merged with the profile", (function(): boolean
		local a, b = ProfileData.new(), ProfileData.new()
		a.streak, b.streak = stored, mine
		return ProfileData.merge(a, b).streak.count == 3
	end)())
end
