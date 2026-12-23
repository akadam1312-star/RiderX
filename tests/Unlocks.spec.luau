--!strict
-- The order in which the menu opens up for a new player.

local Unlocks = require("../src/shared/Unlocks")

print("Unlocks")

local function ok(name: string, cond: boolean)
	if not cond then
		error(`FAILED: {name}`, 0)
	end
	print(`  ok  {name}`)
end

local function at(tutorialDone: boolean, levels: number, playerLevel: number): Unlocks.Progress
	return { tutorialDone = tutorialDone, levels = levels, playerLevel = playerLevel }
end

local all = Unlocks.upTo()
local seen: { [string]: boolean } = {}
for _, f in all do
	ok(`{f} has a name and opens in one step only`, Unlocks.NAMES[f] ~= nil and not seen[f])
	seen[f] = true
end
for f in Unlocks.NAMES do
	ok(`{f} opens in some step`, seen[f] == true)
end
for i = 2, #Unlocks.STEPS do
	local before, step = Unlocks.STEPS[i - 1], Unlocks.STEPS[i]
	ok(`step {i} comes after step {i - 1}`, step.levels > before.levels and step.playerLevel > before.playerLevel)
end

ok("a new player has nothing", #Unlocks.newlyMet(at(false, 0, 1), {}) == 0)
for i, step in Unlocks.STEPS do
	ok(`step {i} opens by finishing levels`, #Unlocks.newlyMet(at(true, step.levels, 1), {}) == #Unlocks.upTo(i))
	ok(`step {i} opens by player level alone`, #Unlocks.newlyMet(at(false, 0, step.playerLevel), {}) == #Unlocks.upTo(i))
	ok(`step {i} is announced once`, #Unlocks.newlyMet(at(true, step.levels, 1), Unlocks.upTo(i)) == 0)
	ok(`step {i} is next before it opens`, Unlocks.nextStep(Unlocks.upTo(i - 1)) == step)
end
ok("nothing left at the end", Unlocks.nextStep(all) == nil)
ok("goals read well", Unlocks.goal(Unlocks.STEPS[1], at(false, 0, 1)) == "Finish the tutorial")
ok(
	"goals count down",
	Unlocks.goal({ features = { "race" }, levels = 3, playerLevel = 9, pitch = "" }, at(true, 2, 1))
		== "Finish 1 more level, or reach player level 9"
)
