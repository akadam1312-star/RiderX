--!strict
-- Daily and weekly challenges: which are on, resets, counting, paying once, and saving.

local Challenges = require("../src/shared/Challenges")
local ProfileData = require("../src/shared/ProfileData")

print("Challenges")

local function ok(name: string, cond: boolean)
	if not cond then
		error(`FAILED: {name}`, 0)
	end
	print(`  ok  {name}`)
end

local DAY = 86400
local MONDAY = 1782086400 -- Mon 22 Jun 2026, 00:00 UTC

-- When things reset
do
	ok("a day lasts midnight to midnight UTC", Challenges.period("daily", MONDAY) == Challenges.period("daily", MONDAY + DAY - 1))
	ok("a new day starts at midnight", Challenges.period("daily", MONDAY) == Challenges.period("daily", MONDAY - 1) + 1)
	ok("a new week starts on Monday", Challenges.period("weekly", MONDAY) == Challenges.period("weekly", MONDAY - 1) + 1)
	ok("a week lasts until Sunday night", Challenges.period("weekly", MONDAY) == Challenges.period("weekly", MONDAY + 7 * DAY - 1))
	ok("the day ends when the next begins", Challenges.endsAt("daily", Challenges.period("daily", MONDAY + 5)) == MONDAY + DAY)
	ok("the week ends when the next begins", Challenges.endsAt("weekly", Challenges.period("weekly", MONDAY + 5)) == MONDAY + 7 * DAY)
	ok("time left reads well", Challenges.timeLeft(3 * DAY + 4 * 3600 + 9) == "3d 4h"
		and Challenges.timeLeft(5 * 3600 + 12 * 60) == "5h 12m"
		and Challenges.timeLeft(61) == "1m 1s"
		and Challenges.timeLeft(-3) == "0s")
	ok("big numbers get commas", Challenges.number(1234567) == "1,234,567" and Challenges.number(999) == "999")
end

-- The pools
do
	local hardestDaily: { [string]: number } = {}
	local topDailyReward = 0
	for _, kind in Challenges.KINDS do
		local ids: { [string]: boolean } = {}
		for _, pool in Challenges.POOLS[kind] do
			for _, c in pool do
				assert(not ids[c.id], `{kind} {c.id} is there twice`)
				ids[c.id] = true
				assert(c.goal > 0 and c.reward > 0, c.id)
				if kind == "daily" then
					hardestDaily[c.stat] = math.max(hardestDaily[c.stat] or 0, c.goal)
					topDailyReward = math.max(topDailyReward, c.reward)
				else
					assert(c.goal > hardestDaily[c.stat], `weekly {c.id} must be harder than any daily one`)
					assert(c.reward > topDailyReward, `weekly {c.id} must pay more than any daily one`)
				end
			end
		end
	end
	ok("weekly ones are harder and pay more", true)

	local seen: { [string]: boolean } = {}
	local before: { Challenges.Challenge } = {}
	local start = Challenges.period("daily", MONDAY)
	for day = start, start + 71 do
		local list = Challenges.current("daily", day)
		assert(#list == 3, "three a day")
		assert(list[1].stat ~= list[2].stat and list[2].stat ~= list[3].stat and list[1].stat ~= list[3].stat, "three different things")
		for i, c in before do
			assert(c.stat ~= list[i].stat, `day {day} asks for {c.stat} again`)
		end
		before = list
		if day < start + 36 then
			local key = `{list[1].id} {list[2].id} {list[3].id}`
			assert(not seen[key], `day {day} is a repeat`)
			seen[key] = true
		end
	end
	ok("36 different days in a row, never the same task twice running", true)
	ok("three a week", #Challenges.current("weekly", Challenges.period("weekly", MONDAY)) == 3)
end

-- A moment when challenge `id` is on.
local function when(kind: Challenges.Kind, id: string): number
	for d = 0, 400 do
		local at = MONDAY + d * DAY
		for _, c in Challenges.current(kind, Challenges.period(kind, at)) do
			if c.id == id then
				return at
			end
		end
	end
	error(`{id} never comes up`)
end

-- Counting and paying
do
	local at = when("daily", "flips20")
	local p = Challenges.new()
	ok("not done at 19", #Challenges.bump(p, at, "flips", 19) == 0 and Challenges.earned(p) == 0)
	local done = Challenges.bump(p, at + 60, "flips", 3)
	ok("done past the goal", #done == 1 and done[1].kind == "daily" and done[1].challenge.id == "flips20")
	local reward = done[1].challenge.reward
	ok("paid", Challenges.earned(p) == reward)
	ok("paid once", #Challenges.bump(p, at + 90, "flips", 30) == 0 and Challenges.earned(p) == reward)
	ok("progress stops at the goal", Challenges.have(p.daily, done[1].challenge) == 20)
	ok("nothing for nothing", #Challenges.bump(p, at, "flips", 0) == 0)
	Challenges.bump(p, at + DAY, "phased", 1)
	ok("a new day starts from zero", p.daily.counts.flips == nil and p.daily.counts.phased == 1)
	ok("yesterday's shards stay", Challenges.earned(p) == reward)
	local day = p.daily.period
	Challenges.bump(p, at, "flips", 20)
	ok("a slow clock can't reopen yesterday", p.daily.period == day and Challenges.isDone(p.daily, done[1].challenge) == false)

	local q = Challenges.new()
	local c = when("daily", "chain8")
	Challenges.bump(q, c, "chain", 5)
	ok("chains don't add up", #Challenges.bump(q, c, "chain", 5) == 0 and q.daily.counts.chain == 5)
	ok("a long enough one counts", #Challenges.bump(q, c, "chain", 8) == 1)

	local w = Challenges.new()
	local wk = when("weekly", "flips200")
	wk = Challenges.endsAt("weekly", Challenges.period("weekly", wk)) - 7 * DAY
	for d = 0, 6 do
		Challenges.bump(w, wk + d * DAY, "flips", 30)
	end
	ok("a week adds up over its days", w.weekly.paid.flips200 ~= nil)
end

-- Saving, and two servers at once
do
	local at = when("daily", "flips20")
	local a = ProfileData.new()
	Challenges.bump(a.challenges, at, "flips", 25)
	local paid = Challenges.earned(a.challenges)
	ok("challenge shards can be spent", ProfileData.balance(a, 0) == paid and paid > 0)
	local back = ProfileData.sanitize(ProfileData.toStored(a, nil))
	ok("kept through a save", ProfileData.balance(back, 0) == paid and back.challenges.daily.counts.flips == 25)

	local both = ProfileData.merge(a, back)
	ok("done on two servers pays once", ProfileData.balance(both, 0) == paid)
	local other = ProfileData.new()
	local second = Challenges.current("daily", Challenges.period("daily", at))[2]
	Challenges.bump(other.challenges, at, second.stat, second.goal)
	local secondPaid = Challenges.earned(other.challenges)
	ok("different ones on two servers both pay", ProfileData.balance(ProfileData.merge(a, other), 0) == paid + secondPaid)

	local later = Challenges.copy(a.challenges)
	Challenges.bump(later, at + 8 * DAY, "phased", 1)
	local m = Challenges.merge(a.challenges, later)
	ok("an old copy doesn't pay again after a reset", Challenges.earned(m) == paid and m.daily.counts.flips == nil)
	ok("merging leaves the originals alone", a.challenges.daily.counts.flips == 25)

	local gone = ProfileData.sanitize({ books = 1, challenges = { daily = { period = 5, paid = { oldId = 4 }, counts = { nope = 3 } } } })
	ok("shards from a removed challenge stay", ProfileData.balance(gone, 0) == 4 and gone.challenges.daily.counts.nope == nil)
	local junk = ProfileData.sanitize({ books = 1, challenges = { daily = "x", weekly = { banked = 0 / 0, paid = { 3 } } } })
	ok("junk is dropped", ProfileData.balance(junk, 0) == 0)
end
