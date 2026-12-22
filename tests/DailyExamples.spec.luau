--!strict
-- The daily level examples: short, beatable at a steady pace, fair to phase, and kept
-- apart from the real levels. The hard bits have to matter: the saws on the Tower's wall,
-- the narrow gap in Domino.

local Bot = require("./helpers/Bot")
local Fairness = require("./helpers/Fairness")
local LevelRegistry = require("../src/shared/LevelRegistry")
local Stars = require("../src/shared/Stars")
local Track = require("../src/shared/Track")

print("DailyExamples")

local MAX_SECONDS = 25

local function get(id: string): Track.CompiledLevel
	return LevelRegistry.get(id) :: Track.CompiledLevel
end

for _, id in LevelRegistry.EXAMPLES do
	assert(not LevelRegistry.counts(id), `{id} counts as a real level`)
	assert(Stars.LEVELS[id], `{id} has no star thresholds`)
	Fairness.check(id, get(id).def)
	for _, cruise in { 65, 70 } do
		Bot.cruise = cruise
		local steady = Bot.run(get(id), 2, true, {}).state
		assert(steady.status == "finished", `{id} at {cruise}: {steady.crashReason}`)
		assert(steady.tick / 60 < MAX_SECONDS, `{id} is too long`)
	end
	Bot.cruise = nil
end

-- 3 stars can be reached. In Domino that takes easing off before the narrow gap.
local slotX = 0
for _, o in get("daily-domino").def.obstacles or {} do
	if o.kind == "box" then
		slotX = o.x
	end
end
local function best(id: string, coasts: { Bot.Coast })
	local s = Bot.run(get(id), 3, true, coasts).state
	local rate = Stars.rate(id, s.score, s.tick)
	print(string.format("  %s: %d points in %.1fs, %d stars", get(id).def.name, s.score, s.tick / 60, rate.stars))
	assert(s.status == "finished" and rate.stars == 3, `{id}: a very good run isn't 3 stars`)
end
best("daily-heavy-light", {})
best("daily-tower", {})
best("daily-domino", { { x0 = slotX - 398, x1 = slotX - 78 } })

-- Flat out all the way flies into the top of the narrow gap.
local flat = Bot.run(get("daily-domino"), 0, true, {}).state
assert(flat.status == "crashed" and math.abs(flat.x - slotX) < 15, "the narrow gap doesn't stop a rider going flat out")

-- Climbing the Tower's wall without waiting for a saw is death, at any pace.
for _, cruise in { 55, 70, 85, 200 } do
	Bot.cruise = cruise
	Bot.late = function(): number
		return -1000 -- never waits
	end
	local s = Bot.run(get("daily-tower"), 0, true, {}).state
	Bot.late = nil
	assert(s.crashReason == "Sawed", `the wall can be climbed blind at {cruise}`)
end
Bot.cruise = nil
