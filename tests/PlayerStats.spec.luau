--!strict
-- The names and groups of the player statistics, and that they fit Roblox's limits.

local DailyLevels = require("../src/shared/DailyLevels")
local Infinite = require("../src/shared/Infinite")
local LevelRegistry = require("../src/shared/LevelRegistry")
local PlayerStats = require("../src/shared/PlayerStats")

print("PlayerStats")

local ORDER = LevelRegistry.ORDER

-- Names sort in play order, and every level has its own.
local seen: { [string]: boolean } = {}
local last = ""
for i, id in ORDER do
	local name = PlayerStats.levelName(id)
	assert(not seen[name], `two levels called {name}`)
	seen[name] = true
	if i > 1 then
		assert(name > last, `{name} sorts before {last}`)
		last = name
	end
end
assert(PlayerStats.levelName("level04") == "Level 04: Lifts")
assert(PlayerStats.levelName(Infinite.ID) == "Infinite")
local tower = DailyLevels.LEVELS[#DailyLevels.LEVELS]
local daily = PlayerStats.levelName(DailyLevels.versionId(tower, 1))
assert(daily == PlayerStats.levelName(DailyLevels.versionId(tower, 2)), "a daily level keeps its name")
assert(string.match(daily, "^Daily: %a"), daily)
print("  ok  level names")

assert(PlayerStats.spot("level04", 0) == "Level 04 at 00-09%")
assert(PlayerStats.spot("level04", 47) == "Level 04 at 40-49%")
assert(PlayerStats.spot("level12", 100) == "Level 12 at 90-99%")
assert(PlayerStats.scoreGroup(0) == "000-004 points" and PlayerStats.scoreGroup(15) == "015-029 points")
assert(PlayerStats.scoreGroup(5000) == "200+ points")
assert(PlayerStats.beatenGroup(0) == "Beat 00 levels" and PlayerStats.beatenGroup(4) == "Beat 01-04 levels")
assert(PlayerStats.beatenGroup(30) == "Beat 30+ levels")
local layout = { { x = 0, name = "hill", points = 2 }, { x = 100, name = "saws", points = 5 } }
assert(PlayerStats.section(layout, -5) == "start")
assert(PlayerStats.section(layout, 99) == "hill" and PlayerStats.section(layout, 100) == "saws")
print("  ok  groups")

-- Level funnel: rode and beat each level in turn, only counting levels beaten in a row.
local cleared: { string } = {}
local step = PlayerStats.JOINED
assert(PlayerStats.levelStep(cleared) == step)
assert(PlayerStats.rideStep(cleared, ORDER[5]) == nil, "skipping ahead isn't progress in the row")
for _, id in ORDER do
	local rode = assert(PlayerStats.rideStep(cleared, id))
	assert(rode == step + 1 and PlayerStats.levelStepName(rode) == `Rode {PlayerStats.levelName(id)}`)
	table.insert(cleared, id)
	step = PlayerStats.levelStep(cleared)
	assert(step == rode + 1 and PlayerStats.levelStepName(step) == `Beat {PlayerStats.levelName(id)}`)
	assert(PlayerStats.rideStep(cleared, id) == nil, "riding a beaten level again")
end
assert(step <= 100, "Roblox takes 100 steps")
assert(PlayerStats.levelStep({ ORDER[1], ORDER[2], ORDER[4] }) == 5, "a gap stops the row")
print("  ok  level funnel")

assert(PlayerStats.infiniteStep(false, false, 0) == 0 and PlayerStats.infiniteStep(true, false, 0) == 1)
assert(PlayerStats.infiniteStep(true, true, 0) == 2 and PlayerStats.infiniteStep(true, false, 15) == 3)
assert(PlayerStats.infiniteStepName(3) == "Scored 15 points")
assert(PlayerStats.infiniteStepName(PlayerStats.infiniteStep(true, true, 9999)) == "Scored 200 points")
assert(PlayerStats.buyingStep(false, 0) == 0 and PlayerStats.buyingStep(true, 0) == 1)
assert(PlayerStats.buyingStepName(PlayerStats.buyingStep(true, 1)) == "Bought something")
assert(PlayerStats.buyingStepName(PlayerStats.buyingStep(true, 7)) == "Bought 5 things")
print("  ok  infinite and buying funnels")
