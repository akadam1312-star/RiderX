--!strict
-- The card that points a new player at their next level after an early crash in infinite.

local LevelNudge = require("../src/shared/LevelNudge")
local LevelRegistry = require("../src/shared/LevelRegistry")
local ProfileData = require("../src/shared/ProfileData")

print("LevelNudge")

local ORDER = LevelRegistry.ORDER
local LOW = LevelNudge.BELOW - 1
local function reload(p: ProfileData.Profile): ProfileData.Profile
	return ProfileData.read(ProfileData.toStored(p, nil), 1)
end

-- It names the first level you haven't beaten, until you've beaten level 2.
local p = ProfileData.new()
table.insert(p.cleared, ORDER[1])
assert(ProfileData.nudgeLevel(p, LOW) == ORDER[2], "level 1 after the tutorial")
table.insert(p.cleared, ORDER[2])
assert(ProfileData.nudgeLevel(p, LOW) == ORDER[3], "level 2 after level 1")
assert(ProfileData.nudgeLevel(p, 0) == ORDER[3], "a run with nothing at all")
assert(ProfileData.nudgeLevel(p, LevelNudge.BELOW) == nil, "not after a decent run")
local further = reload(p)
table.insert(further.cleared, ORDER[3])
assert(ProfileData.nudgeLevel(further, 0) == nil, "not once level 2 is beaten")

-- Only so often, also after rejoining and on two servers.
local elsewhere = reload(p)
for _ = 1, LevelNudge.TIMES do
	assert(ProfileData.nudgeLevel(p, LOW) ~= nil)
	assert(ProfileData.countNudge(p))
	p = reload(p)
end
assert(ProfileData.nudgeLevel(p, LOW) == nil and not ProfileData.countNudge(p), "shown often enough")
assert(ProfileData.merge(elsewhere, p).nudged == LevelNudge.TIMES, "merging keeps the count")

assert(LevelNudge.shortName("Level 12: Bows") == "LEVEL 12" and LevelNudge.shortName("Tutorial") == "TUTORIAL")
print("  ok  points at the next level, a few times at most")
