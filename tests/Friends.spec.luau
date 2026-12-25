--!strict
-- The XP bonus for friends on the server, what counts as a run together, and that the
-- count survives saving.

local Achievements = require("../src/shared/Achievements")
local Friends = require("../src/shared/Friends")
local ProfileData = require("../src/shared/ProfileData")
local Vehicles = require("../src/shared/Vehicles")

print("Friends")

local function ok(name: string, cond: boolean)
	if not cond then
		error(`FAILED: {name}`, 0)
	end
	print(`  ok  {name}`)
end

ok("nothing extra alone", Friends.extraXp(200, 0) == 0)
ok("a quarter more with one friend", Friends.extraXp(200, 1) == 50 and Friends.bonusText(1) == "+25% XP")
ok("half more with two, and no more than that", Friends.extraXp(200, 2) == 100 and Friends.extraXp(200, 9) == 100)
ok("whole XP, never negative", Friends.extraXp(55, 1) == 14 and Friends.extraXp(-10, 2) == 0)
ok("a quick crash or riding alone isn't a run together", not Friends.countsAsTogether(5, 3) and not Friends.countsAsTogether(500, 0))
ok("a real run is", Friends.countsAsTogether(Friends.MIN_RUN_XP, 1))

do
	local a = Achievements.get("friend25") :: Achievements.Achievement
	local ride = Vehicles.get(a.reward :: string)
	ok("25 runs together give the tandem", ride ~= nil and ride.id == "tandem")
	for _, x in Achievements.LIST do
		assert(x.category ~= "Friends" or x.shards == nil, `{x.id}: friends never pay shards`)
	end
end

do
	-- A save from before this existed, then the count going through a save and a merge.
	local old = ProfileData.new()
	old.xp, old.stats.flips = 900, 40
	local p = ProfileData.read(ProfileData.toStored(old, nil), 1)
	ok("an older save still loads whole", p.xp == 900 and p.stats.flips == 40 and p.stats.friendRuns == nil)
	p.stats.friendRuns = 7
	table.insert(p.owned, "tandem")
	local back = ProfileData.merge(old, ProfileData.read(ProfileData.toStored(p, nil), 1), true)
	ok("runs together and the ride are saved", back.stats.friendRuns == 7 and table.find(back.owned, "tandem") ~= nil)
end
