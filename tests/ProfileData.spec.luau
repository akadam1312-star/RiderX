--!strict
-- Saved player profiles: cleaning stored data, merging two copies, keeping unknown
-- fields, settings, and spotting "saving can't work here" errors.

local Achievements = require("../src/shared/Achievements")
local LevelRegistry = require("../src/shared/LevelRegistry")
local Config = require("../src/shared/Config")
local ProfileData = require("../src/shared/ProfileData")
local Progression = require("../src/shared/Progression")
local Settings = require("../src/shared/Settings")
local Unlocks = require("../src/shared/Unlocks")
local Vehicles = require("../src/shared/Vehicles")
local WinAnims = require("../src/shared/WinAnims")

print("ProfileData")

local function ok(name: string, cond: boolean)
	if not cond then
		error(`FAILED: {name}`, 0)
	end
	print(`  ok  {name}`)
end

local levelId = LevelRegistry.ORDER[2]
local otherRide: string = Vehicles.STARTER_ID
for _, v in Vehicles.LIST do
	if v.id ~= Vehicles.STARTER_ID and v.rarity ~= "Secret" then
		otherRide = v.id
		break
	end
end
local fx = WinAnims.LIST[1].id
local ach = Achievements.LIST[1].id
local stat = Achievements.STORED_STATS[1]

-- A full profile survives a round trip through storage.
do
	local p = ProfileData.new()
	p.xp = 1234
	p.opened = 3
	p.bestInfinite = 77
	p.infiniteShards = 12
	p.bonus = 5
	p.collected[levelId] = { 1 }
	table.insert(p.owned, otherRide)
	p.equipped = otherRide
	table.insert(p.ownedFx, fx)
	p.equippedFx = fx
	table.insert(p.ownedSkins, "goop")
	p.equippedSkin = "goop"
	table.insert(p.achieved, ach)
	p.stats[stat] = 9
	table.insert(p.cleared, levelId)
	p.settings.music = false
	p.stars[levelId] = 2
	table.insert(p.eggs, "wave")
	local back = ProfileData.sanitize(ProfileData.toStored(p, nil))
	ok("xp kept", back.xp == 1234)
	ok("boxes opened kept", back.opened == 3)
	ok("infinite best and shards kept", back.bestInfinite == 77 and back.infiniteShards == 12)
	ok("bonus kept", back.bonus == 5)
	ok("level shards kept", back.collected[levelId] ~= nil and back.collected[levelId][1] == 1)
	ok("rides and equipped kept", table.find(back.owned, otherRide) ~= nil and back.equipped == otherRide)
	ok("win animations kept", table.find(back.ownedFx, fx) ~= nil and back.equippedFx == fx)
	ok("GUI skins kept", #back.ownedSkins == 1 and back.equippedSkin == "goop")
	ok("achievements and stats kept", table.find(back.achieved, ach) ~= nil and back.stats[stat] == 9)
	ok("levels cleared kept", table.find(back.cleared, levelId) ~= nil)
	ok("settings kept", back.settings.music == false)
	ok("stars kept", back.stars[levelId] == 2)
	ok("menu secrets kept", #back.eggs == 1 and back.eggs[1] == "wave")
end

-- Junk is dropped, never crashes.
do
	local p = ProfileData.sanitize({
		xp = 0 / 0,
		opened = -4,
		owned = { "nope", 5, Vehicles.STARTER_ID },
		equipped = "nope",
		collected = { nope = { 1 }, [levelId] = { 1, 1, 999, 1.5 } },
		settings = { music = "yes", unknownSetting = true },
		stats = { notAStat = 4 },
		stars = { nope = 3, [levelId] = 99 },
		eggs = { "wave", "wave", "notAnEgg", 7 },
		ownedSkins = { "laser", "laser", "", "notASkin", 3 },
		equippedSkin = "goop",
	})
	ok("NaN xp becomes 0", p.xp == 0)
	ok("negative clamps to 0", p.opened == 0)
	ok("unknown rides dropped, no duplicate starter", #p.owned == 1)
	ok("equipped falls back to starter", p.equipped == Vehicles.STARTER_ID)
	ok("unknown level dropped", p.collected.nope == nil)
	ok("bad shard indices dropped", #p.collected[levelId] == 1)
	ok("bad settings dropped", next(p.settings) == nil)
	ok("unknown stats dropped", next(p.stats) == nil)
	ok("stars clamped, unknown level dropped", p.stars[levelId] == 3 and p.stars.nope == nil)
	ok("unknown and repeated secrets dropped", #p.eggs == 1)
	ok("unknown, repeated and classic skins dropped", #p.ownedSkins == 1)
	ok("a skin you don't own isn't equipped", p.equippedSkin == "")
	ok("non-table gives a new profile", ProfileData.sanitize("x").xp == 0)
end

-- Merging two servers' copies never loses anything.
do
	local a = ProfileData.new()
	a.xp = 100
	a.collected[levelId] = { 1 }
	table.insert(a.cleared, levelId)
	local b = ProfileData.new()
	b.xp = 50
	table.insert(b.owned, otherRide)
	b.equipped = otherRide
	b.stats[stat] = 3
	a.stars[levelId] = 3
	b.stars[levelId] = 1
	table.insert(a.eggs, "wave")
	table.insert(b.eggs, "motes")
	table.insert(b.eggs, "wave")
	table.insert(a.ownedSkins, "water")
	table.insert(b.ownedSkins, "laser")
	b.equippedSkin = "laser"
	local m = ProfileData.merge(a, b)
	ok("union skins, in-memory one on", #m.ownedSkins == 2 and m.equippedSkin == "laser")
	ok("union menu secrets", #m.eggs == 2)
	ok("best stars kept", m.stars[levelId] == 3)
	ok("max xp", m.xp == 100)
	ok("union rides", table.find(m.owned, otherRide) ~= nil)
	ok("union shards and cleared", #m.collected[levelId] == 1 and #m.cleared == 1)
	ok("stats kept", m.stats[stat] == 3)
	ok("in-memory choice wins when synced", m.equipped == otherRide)
end

-- A newer epoch (debug reset) wins outright when synced.
do
	local stored = ProfileData.new()
	stored.xp = 500
	local mine = ProfileData.new()
	mine.epoch = 1
	ok("reset wins", ProfileData.merge(stored, mine).xp == 0)
	ok("stored reset wins", ProfileData.merge(mine, stored).xp == 0)
end

-- A profile whose load failed joins the stored data instead of losing to it.
do
	local stored = ProfileData.new()
	stored.epoch = 3
	stored.xp = 900
	table.insert(stored.owned, otherRide)
	stored.equipped = otherRide
	stored.settings.music = false
	local mine = ProfileData.new()
	mine.xp = 40
	mine.collected[levelId] = { 1 }
	stored.stars[levelId] = 1
	mine.stars[levelId] = 3
	local m = ProfileData.merge(stored, mine, false)
	ok("unsynced keeps this session's shards", m.collected[levelId] ~= nil)
	ok("unsynced keeps stored progress", m.xp == 900 and table.find(m.owned, otherRide) ~= nil)
	ok("unsynced keeps the better stars", m.stars[levelId] == 3)
	ok("unsynced takes stored epoch", m.epoch == 3)
	ok("unsynced takes stored choices", m.equipped == otherRide and m.settings.music == false)
end

-- Fields from a newer build pass through an older one.
do
	local p = ProfileData.new()
	local out = ProfileData.toStored(p, { futureField = { level01 = 3 }, xp = 7 })
	ok("unknown field kept", typeof(out.futureField) == "table" and out.futureField.level01 == 3)
	ok("known field not overwritten by old", out.xp == 0)
end

-- Settings
do
	ok("default music on", Settings.get(nil, "music") == true)
	ok("clean rejects wrong type", Settings.clean("music", 1) == nil)
	ok("clean rejects unknown", Settings.clean("nope", true) == nil)
	ok("defaults not stored", next(Settings.sanitize({ music = true })) == nil)
end

-- Errors that mean saving can't work here.
do
	ok("studio access", ProfileData.isAccessDenied("StudioAccessToApisNotAllowed"))
	ok("403", ProfileData.isAccessDenied("502: API Services rejected request with error. HTTP 403 (Forbidden)"))
	ok("unpublished", ProfileData.isAccessDenied("You must publish this place to the web to access DataStore."))
	ok("throttle is not", not ProfileData.isAccessDenied("Request was throttled. Try sending fewer requests."))
end

-- Shards: prices paid and box winnings are saved, so price and odds changes can't touch them.
do
	local USER = 123456
	local p = ProfileData.new()
	p.infiniteShards = 50
	table.insert(p.owned, otherRide)
	p.paid[ProfileData.paidKey("ride", otherRide)] = 7
	ok("balance takes off what was paid, not today's price", ProfileData.balance(p, 0) == 43)
	ok("bought shards count", ProfileData.balance(p, 10) == 53)
	local back = ProfileData.read(ProfileData.toStored(p, nil), USER)
	ok("paid prices survive storage", ProfileData.balance(back, 0) == 43)
	ok("and merging", ProfileData.balance(ProfileData.merge(back, p), 0) == 43)

	-- Every box changes something, whatever is owned already.
	local q = ProfileData.new()
	local dups = 0
	for i = 1, 400 do
		local before, rides = ProfileData.balance(q, 0), #q.owned
		local r = ProfileData.openBox(q, USER)
		local gained = ProfileData.balance(q, 0) - before
		if r.kind == "shards" then
			assert(gained == r.amount, "shard box pays what it shows")
		elseif r.duplicate then
			dups += 1
			assert(gained == r.duplicate and gained > 0, "duplicate pays what it shows")
		else
			assert(#q.owned == rides + 1 and gained == 0, "new ride is owned, for free")
		end
		assert(q.opened == i, "box counted")
	end
	ok("no box is ever empty", dups > 0)
	local again = ProfileData.read(ProfileData.toStored(q, nil), USER)
	ok("box winnings survive storage", ProfileData.balance(again, 0) == ProfileData.balance(q, 0) and #again.owned == #q.owned)
end

-- Profiles from before v0.79 have no prices paid and no box winnings.
do
	local USER = 123456
	-- Three legendaries bought when they were cheaper than 25: 75 at the old list price.
	local old = { owned = { "vortex", "aurora", "shadow" }, infiniteShards = 36, opened = 0 }
	local p = ProfileData.read(old, USER)
	ok("hidden debt is dropped", ProfileData.balance(p, 0) == 0)
	p.infiniteShards += 5
	ok("so new shards show up straight away", ProfileData.balance(p, 0) == 5)
	ok("and only once", ProfileData.balance(ProfileData.read(ProfileData.toStored(p, nil), USER), 0) == 5)

	local rich = ProfileData.read({ owned = { "vortex" }, ownedFx = { "squish" }, infiniteShards = 100 }, USER)
	ok("a healthy balance stays the same", ProfileData.balance(rich, 0) == 35)

	local won, shards, n = {} :: { string }, 0, 0
	while #won == 0 or shards == 0 do
		n += 1
		local r = Progression.oldReward(USER, n)
		if r.kind == "ride" then
			table.insert(won, r.id)
		else
			shards += r.amount
		end
	end
	local boxed = ProfileData.read({ owned = won, opened = n }, USER)
	ok("old box prizes stay free and their shards kept", ProfileData.balance(boxed, 0) == shards and next(boxed.paid) == nil)
	ok("a new profile needs no conversion", ProfileData.read(nil, USER).books == 1)
end

-- Achievement shards: paid once, and never lost or doubled by saving, merging or loading.
do
	local easy = Achievements.get("flip1") :: Achievements.Achievement
	local hard = Achievements.get("flip5") :: Achievements.Achievement
	local other = Achievements.get("inf100") :: Achievements.Achievement
	local worth, otherWorth = hard.shards or 0, other.shards or 0
	-- Unlocked before achievements paid anything (nothing saved about shards).
	local p = ProfileData.read({ books = 1, achieved = { easy.id, hard.id } }, USER)
	ok("an achievement from before gets paid", worth > 0 and ProfileData.payAchievements(p) == worth and ProfileData.balance(p, 0) == worth)
	ok("only once", ProfileData.payAchievements(p) == 0 and ProfileData.balance(p, 0) == worth)
	local back = ProfileData.read(ProfileData.toStored(p, nil), USER)
	ok("not again after a reload", ProfileData.payAchievements(back) == 0 and ProfileData.balance(back, 0) == worth)
	-- Another server unlocked the same one and one more.
	local q = ProfileData.new()
	q.achieved = { hard.id, other.id }
	ProfileData.payAchievements(q)
	local m = ProfileData.merge(p, q)
	ok("merging never doubles or loses them", ProfileData.payAchievements(m) == 0 and ProfileData.balance(m, 0) == worth + otherWorth)
	local bad = ProfileData.sanitize({ achievementShards = { [hard.id] = -5, [other.id] = "x", gone = 7 } })
	ok("bad amounts dropped, a removed achievement keeps its shards", ProfileData.balance(bad, 0) == 7)
end

-- Menu features: new players start with none, players from before keep them all, and
-- nothing ever closes again.
do
	local all = Unlocks.upTo()
	ok("a new player starts with a bare menu", #ProfileData.read(nil, USER).unlocked == 0)
	ok("a player from before keeps the whole menu", #ProfileData.read({ xp = 30 }, USER).unlocked == #all)
	local p = ProfileData.new()
	ok("nothing opens by itself", #ProfileData.unlockMenu(p) == 0)
	ok("an empty menu survives a reload", #ProfileData.read(ProfileData.toStored(p, nil), USER).unlocked == 0)
	table.insert(p.cleared, LevelRegistry.DEFAULT_ID)
	ok("the tutorial opens the first step", #ProfileData.unlockMenu(p) == #Unlocks.STEPS[1].features)
	ok("only once", #ProfileData.unlockMenu(p) == 0)
	local other = ProfileData.new()
	other.unlocked = { "race" }
	local m = ProfileData.merge(p, other)
	ok("merging keeps what either copy opened", #m.unlocked == #p.unlocked + 1 and table.find(m.unlocked, "race") ~= nil)
	local odd = ProfileData.sanitize({ unlocked = { "shop", "gone", 4, "shop" } })
	ok("unknown and repeated features dropped", #odd.unlocked == 1 and odd.unlocked[1] == "shop")
end

-- Server race bonus: full pay for the first wins of a day, less after, kept on merge.
do
	local R = Config.Race
	local p = ProfileData.new()
	local now = 20812 * 86400 + 5
	local total = 0
	for i = 1, R.rewardsPerDay do
		local paid = ProfileData.payRace(p, now + i)
		assert(paid == R.rewardShards, `win {i} of the day pays {paid}`)
		total += paid
	end
	assert(ProfileData.payRace(p, now + 100) == R.rewardAfter, "later wins pay less")
	total += R.rewardAfter
	assert(ProfileData.balance(p, 0) == total, "race shards count in the balance")
	assert(ProfileData.payRace(p, now + 86400) == R.rewardShards, "a new day pays in full again")
	total += R.rewardShards
	local stored = ProfileData.sanitize(ProfileData.toStored(p, nil))
	assert(ProfileData.balance(stored, 0) == total, "race shards are saved")
	assert(ProfileData.balance(ProfileData.merge(stored, p), 0) == total, "merging doesn't pay twice")
	local junk = ProfileData.sanitize({ raceShards = { x = 5, d1 = -4, d2 = "a" }, books = 1 })
	assert(next(junk.raceShards) == nil, "junk race days are dropped")
	print("  ok  server race bonus")
end
