--!strict
-- Achievement rules: ids, goals, unlocking and secret ride rewards.

local Achievements = require("../src/shared/Achievements")
local Vehicles = require("../src/shared/Vehicles")

print("Achievements")

local function ok(name: string, cond: boolean)
	if not cond then
		error(`FAILED: {name}`, 0)
	end
	print(`  ok  {name}`)
end

local LEVELS = 12

-- Well formed: every achievement has a known category, a positive goal and (if any) a
-- secret ride as its reward; every secret ride has exactly one achievement.
for _, a in Achievements.LIST do
	assert(Achievements.get(a.id) == a, `get {a.id}`)
	assert(table.find(Achievements.CATEGORY_ORDER, a.category), `{a.id}: unknown category`)
	assert(Achievements.goalOf(a, LEVELS) > 0, `{a.id}: needs a goal`)
	if a.reward then
		local v = Vehicles.get(a.reward)
		assert(v and v.rarity == "Secret", `{a.id}: reward {a.reward} must be a secret ride`)
	end
end
for _, v in Vehicles.LIST do
	if v.rarity == "Secret" then
		local n = 0
		for _, a in Achievements.LIST do
			n += if a.reward == v.id then 1 else 0
		end
		assert(n == 1, `secret ride {v.id} needs exactly one achievement (has {n})`)
		assert(Achievements.forReward(v.id), `forReward {v.id}`)
	end
end
ok(`{#Achievements.LIST} achievements, every secret ride has one`, true)

-- Unlocking
do
	local met = Achievements.newlyMet({ bestJump = 4 }, {}, LEVELS)
	local ids = {}
	for _, a in met do
		table.insert(ids, a.id)
	end
	ok("a quad flip unlocks flips 1-4, not 5", table.concat(ids, ",") == "flip1,flip2,flip3,flip4")
	ok("the quad flip gives Gyro", Achievements.get("flip4").reward == "gyro" and Achievements.get("flip5").reward == "nova")
	ok("already unlocked ones aren't repeated", #Achievements.newlyMet({ bestJump = 4 }, { "flip1", "flip2", "flip3", "flip4" }, LEVELS) == 0)
	ok("nothing for nothing", #Achievements.newlyMet({}, {}, LEVELS) == 0)
	local all = Achievements.get("clearAll") :: Achievements.Achievement
	ok("every level means the level count", Achievements.goalOf(all, LEVELS) == LEVELS)
	local found = false
	for _, a in Achievements.newlyMet({ cleared = LEVELS - 1 }, {}, LEVELS) do
		found = found or a.id == "clearAll"
	end
	ok("one level short doesn't count", not found)
	ok("progress is clamped", Achievements.progress(all, { cleared = 99 }, LEVELS) == 1 and Achievements.progress(all, {}, LEVELS) == 0)
end

-- Shards: only the hard ones pay, and of two goals for the same stat the harder one never
-- pays less.
do
	local total, paying = 0, 0
	for _, a in Achievements.LIST do
		local n = a.shards
		if n then
			assert(n > 0 and n % 1 == 0, `{a.id}: shards must be a whole number above 0`)
			total += n
			paying += 1
		end
		for _, b in Achievements.LIST do
			if a.stat == b.stat and a.goal ~= Achievements.ALL_LEVELS and b.goal ~= Achievements.ALL_LEVELS and a.goal > b.goal then
				assert((a.shards or 0) >= (b.shards or 0), `{a.id} pays less than the easier {b.id}`)
			end
		end
	end
	ok(`{paying} achievements pay {total} shards in all`, paying > 0 and paying < #Achievements.LIST / 2)
	for _, id in { "flip1", "perfect1", "phase1", "clear1", "race1", "egg1" } do
		assert((Achievements.get(id) :: Achievements.Achievement).shards == nil, `{id} is too easy to pay shards`)
	end
	ok("first-time achievements pay nothing", true)
end

-- Every stat an achievement uses is stored or worked out from the profile.
local derived = { cleared = true, infinite = true, level = true, rides = true, eggs = true }
for _, a in Achievements.LIST do
	assert(derived[a.stat] or table.find(Achievements.STORED_STATS, a.stat), `{a.id}: stat {a.stat} is never tracked`)
end
ok("every stat is tracked", true)

-- Menu secrets: enough of them give the Oddball, and "every secret" means all of them.
do
	local EasterEggs = require("../src/shared/EasterEggs")
	local ids = {}
	for _, a in Achievements.newlyMet({ eggs = 5 }, {}, LEVELS) do
		table.insert(ids, a.id)
	end
	ok("5 secrets unlock Nosy and Egg Hunter", table.concat(ids, ",") == "egg1,egg5")
	ok("Egg Hunter gives the Oddball", (Achievements.get("egg5") :: Achievements.Achievement).reward == "oddball")
	ok("every secret = every egg", (Achievements.get("eggAll") :: Achievements.Achievement).goal == EasterEggs.COUNT)
	local touch = 0
	for _, e in EasterEggs.LIST do
		touch += if e.keyboard then 0 else 1
	end
	ok("the ride can be earned without a keyboard", touch >= (Achievements.get("egg5") :: Achievements.Achievement).goal)
end
