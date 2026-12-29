--!strict
-- The next goal on the finish screen, and which level is next.

local Challenges = require("../src/shared/Challenges")
local LevelRegistry = require("../src/shared/LevelRegistry")
local NextGoal = require("../src/shared/NextGoal")
local ProfileData = require("../src/shared/ProfileData")
local Progression = require("../src/shared/Progression")
local Unlocks = require("../src/shared/Unlocks")
local Vehicles = require("../src/shared/Vehicles")

print("NextGoal")

local function ok(name: string, cond: boolean)
	if not cond then
		error(`FAILED: {name}`, 0)
	end
	print(`  ok  {name}`)
end

local NOW = 1782086400

local function everything(): { string }
	local out: { string } = {}
	for _, v in Vehicles.LIST do
		table.insert(out, v.id)
	end
	return out
end

local function facts(): NextGoal.Facts
	return {
		unlocked = Unlocks.upTo(),
		tutorialDone = true,
		levelsDone = 9,
		xp = 0,
		shards = 0,
		owned = everything(),
		challenges = Challenges.new(),
	}
end

-- New players
do
	local f = facts()
	f.unlocked = Unlocks.upTo(2)
	f.levelsDone = 1
	local g = NextGoal.pick(f, NOW)
	ok("what opens next comes first", g.kind == "OPENS NEXT" and g.left == "1 more level" and g.progress == 0.5)
	for n = 0, #Unlocks.STEPS - 1 do
		f.unlocked = Unlocks.upTo(n)
		for levels = 0, 6 do
			f.levelsDone = levels
			local p = NextGoal.pick(f, NOW).progress
			assert(p >= 0 and p < 1, "never full while it's still closed")
		end
	end
	ok("and is never shown as done", true)
end

-- Everything open
do
	local f = facts()
	local xpAt5 = 0
	for l = 1, 4 do
		xpAt5 += Progression.xpToNext(l)
	end
	f.xp = xpAt5 - 10
	local g = NextGoal.pick(f, NOW)
	ok("the next loot box", g.kind == "NEXT LOOT BOX" and g.left == "10 XP to go" and g.progress > 0.9)
	f.xp = xpAt5
	g = NextGoal.pick(f, NOW)
	ok("starts from empty after one", g.name == "PLAYER LEVEL 10" and g.progress == 0)

	local c = Challenges.current("daily", Challenges.period("daily", NOW))[1]
	Challenges.rollAll(f.challenges, NOW)
	f.challenges.daily.counts[c.stat] = math.ceil(c.goal / 2)
	g = NextGoal.pick(f, NOW)
	ok("a challenge that is further along", g.name == string.upper(c.desc) and g.progress >= 0.5)
	ok("not yesterday's", NextGoal.pick(f, NOW + 86400).name ~= string.upper(c.desc))
	Challenges.bump(f.challenges, NOW, c.stat, c.goal)
	ok("nor a finished one", NextGoal.pick(f, NOW).name ~= string.upper(c.desc))

	f.owned = { Vehicles.STARTER_ID }
	f.shards = 9
	f.challenges = Challenges.new()
	g = NextGoal.pick(f, NOW)
	ok("a ride you're saving for", g.kind == "NEW RIDE" and g.left == "9 of 10 shards")
end

-- Which level is next
do
	local p = ProfileData.new()
	ok("the tutorial for a new player", ProfileData.nextLevel(p) == LevelRegistry.DEFAULT_ID)
	p.cleared = { LevelRegistry.ORDER[1], LevelRegistry.ORDER[2], LevelRegistry.ORDER[4] }
	ok("the first one skipped", ProfileData.nextLevel(p) == LevelRegistry.ORDER[3])
	p.cleared = table.clone(LevelRegistry.ORDER)
	ok("none once all are beaten", ProfileData.nextLevel(p) == nil)
end
