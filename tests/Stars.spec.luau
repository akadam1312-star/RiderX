--!strict
-- Level star ratings: thresholds, time bonus and the shards they pay.
-- (Levels.spec checks the bot earns 3 stars on every level.)

local Config = require("../src/shared/Config")
local LevelRegistry = require("../src/shared/LevelRegistry")
local Stars = require("../src/shared/Stars")

print("Stars")

local function ok(name: string, cond: boolean)
	if not cond then
		error(`FAILED: {name}`, 0)
	end
	print(`  ok  {name}`)
end

local missing = {}
local ordered = true
for _, id in LevelRegistry.ORDER do
	local th = Stars.LEVELS[id]
	if not th then
		table.insert(missing, id)
	elseif not (th.par > 0 and th.two >= 1 and th.three > th.two) then
		ordered = false
	end
end
ok(`every level has thresholds ({table.concat(missing, ", ")})`, #missing == 0)
ok("3 stars needs more than 2", ordered)
for id in Stars.LEVELS do
	assert(LevelRegistry.get(id), `thresholds for unknown level {id}`)
end

local id = "level01"
local th = Stars.thresholds(id)
local parTicks = th.par / Config.DT
ok("no time bonus at or over par", Stars.timeBonus(id, parTicks) == 0 and Stars.timeBonus(id, parTicks * 2) == 0)
ok("a point per whole second under par", Stars.timeBonus(id, parTicks - 10.5 / Config.DT) == 10)
ok("finishing is at least 1 star", Stars.rate(id, 0, parTicks * 3).stars == 1)
ok("two stars at the threshold", Stars.rate(id, th.two, parTicks).stars == 2)
ok("time bonus counts toward stars", Stars.rate(id, th.three - 5, parTicks - 5 / Config.DT).stars == 3)
ok("just under three is two", Stars.rate(id, th.three - 1, parTicks).stars == 2)
ok("a clean, quick finish with no flips is 1 star", Stars.rate(id, 0, (th.par - 10) / Config.DT).stars == 1)

-- Shards: the balance counts the best rating's total once, so a replay for the same
-- stars pays nothing and an improvement pays the difference.
ok("shards grow with stars", Stars.shardsFor(0) == 0 and Stars.shardsFor(1) < Stars.shardsFor(2) and Stars.shardsFor(2) < Stars.shardsFor(3))
ok("out-of-range ratings are clamped", Stars.shardsFor(9) == Stars.shardsFor(3) and Stars.shardsFor(-1) == 0)
ok("star text", Stars.text(2) == "★★☆" and Stars.text(0) == "☆☆☆")
ok("unknown level falls back", Stars.thresholds("nope") == Stars.DEFAULT)
