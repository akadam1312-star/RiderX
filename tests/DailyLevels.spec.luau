--!strict
-- The daily pair: which two are on, when they can be played, and what they pay.

local DailyLevels = require("../src/shared/DailyLevels")
local LevelRegistry = require("../src/shared/LevelRegistry")
local ProfileData = require("../src/shared/ProfileData")
local Stars = require("../src/shared/Stars")

print("DailyLevels")

local DAY = 86400
local FIRST = 20445

-- Two a day, an easier and a harder one, never the same one two days running, and every
-- version of every level gets its turn.
local seen: { [any]: boolean } = {}
local before: { [string]: boolean } = {}
local pairsSeen, pairCount = {} :: { [string]: boolean }, 0
for day = FIRST, FIRST + 59 do
	local two = DailyLevels.on(day)
	assert(#two == 2 and two[1].tier == "easy" and two[2].tier == "hard", "not one easier and one harder level")
	assert(two[1].shards[3] < two[2].shards[3], "the harder level doesn't pay more")
	local today: { [string]: boolean } = {}
	for _, d in two do
		assert(not before[d.name], `{d.name} is on two days running`)
		today[d.name] = true
		seen[DailyLevels.thresholds(d.id)] = true
	end
	before = today
	local pair = `{two[1].name}+{two[2].name}`
	if not pairsSeen[pair] then
		pairsSeen[pair] = true
		pairCount += 1
	end
end
assert(pairCount == 16, `only {pairCount} different pairs`)
for _, e in DailyLevels.LEVELS do
	for i, v in e.versions do
		assert(seen[v], `{e.key} version {i} never comes up`)
		assert(DailyLevels.thresholds(DailyLevels.versionId(e, i)) == v, "versionId gives another version")
	end
	assert(e.shards[1] < e.shards[2] and e.shards[2] < e.shards[3] and e.shards[3] <= DailyLevels.MAX_SHARDS, e.key)
end

-- Only today's can be played, with a little time after midnight to finish yesterday's.
local midnight = FIRST * DAY
local id = DailyLevels.on(FIRST)[2].id
assert(DailyLevels.dayOf(midnight) == FIRST and DailyLevels.secondsLeft(midnight + 60) == DAY - 60)
assert(not DailyLevels.isOpen(id, midnight - 1), "tomorrow's level is open already")
assert(DailyLevels.isOpen(id, midnight) and DailyLevels.isOpen(id, midnight + DAY - 1))
assert(DailyLevels.isOpen(id, midnight + DAY + DailyLevels.GRACE - 1), "no time to finish after midnight")
assert(not DailyLevels.isOpen(id, midnight + DAY + DailyLevels.GRACE))
local on: { [string]: boolean } = {}
for _, d in DailyLevels.on(FIRST) do
	on[d.id] = true
end
for _, e in DailyLevels.LEVELS do
	local other = DailyLevels.id(e.key, FIRST)
	assert(on[other] or not DailyLevels.isOpen(other, midnight), `{e.key} is open on a day it isn't on`)
end
for _, bad in { "daily-tower", "daily-nope-20445", "daily-tower-9999999", "daily-tower-20445x", "tower-20445", "level01" } do
	assert(not DailyLevels.parse(bad) and not DailyLevels.isOpen(bad, midnight), `{bad} passes for a daily level`)
	assert(DailyLevels.course(bad) == nil)
end

-- The registry builds them, but they're not part of the game's own levels.
local level = assert(LevelRegistry.get(id), "the registry doesn't build daily levels")
assert(level.def.id == id and LevelRegistry.get(id) == level and not LevelRegistry.counts(id))
assert(LevelRegistry.nextId(id) == nil and Stars.thresholds(id) == DailyLevels.thresholds(id))

-- Only the improvement pays, each day by itself.
local p = ProfileData.new()
local pay = DailyLevels.on(FIRST)[2].shards
local b, a, paid = ProfileData.rateDaily(p, id, 1)
assert(b == 0 and a == 1 and paid == pay[1])
b, a, paid = ProfileData.rateDaily(p, id, 3)
assert(b == 1 and a == 3 and paid == pay[3] - pay[1])
b, a, paid = ProfileData.rateDaily(p, id, 2)
assert(b == 3 and a == 3 and paid == 0, "riding again pays again")
assert(ProfileData.balance(p, 0) == pay[3])
local _, _, next = ProfileData.rateDaily(p, DailyLevels.on(FIRST + 1)[1].id, 1)
assert(next > 0 and ProfileData.balance(p, 0) == pay[3] + next)
assert(p.stars[id] == nil and #p.cleared == 0)

-- Saved, merged with another server's copy, and never paid twice or lost.
local other = ProfileData.new()
ProfileData.rateDaily(other, id, 2)
local merged = ProfileData.merge(ProfileData.sanitize(other), ProfileData.sanitize(p))
assert(merged.dailyStars[id] == 3 and ProfileData.balance(merged, 0) == ProfileData.balance(p, 0))
local dropped = ProfileData.sanitize({ dailyShards = { ["daily-gone-20000"] = 20, junk = 5, [id] = 9999 }, books = 1 })
assert(dropped.dailyShards["daily-gone-20000"] == 20, "shards from a level dropped since are lost")
assert(dropped.dailyShards.junk == nil and dropped.dailyShards[id] == DailyLevels.MAX_SHARDS)
