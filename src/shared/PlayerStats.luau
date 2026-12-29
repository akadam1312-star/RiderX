--!strict
-- What the statistics on the Creator Dashboard are called and how they are grouped. Kept
-- free of Roblox services so it can be tested; server/Telemetry does the sending.
--
-- Names here are what the charts show. Renaming one starts a new line on its chart, so
-- the numbers from before the change end up under the old name.
--
-- Roblox's limits: 100 event names, 10 funnels of 100 steps, 3 fields per event, and 8000
-- different combinations of field values in the whole game. That is why percentages,
-- scores and progress are grouped.

local DailyLevels = require("./DailyLevels")
local Infinite = require("./Infinite")
local LevelRegistry = require("./LevelRegistry")
local Track = require("./Track")
local Weekly = require("./Weekly")
local Types = require("./Types")

local PlayerStats = {}

-- How far along a level counts as having ridden it, so a run that only loaded doesn't.
PlayerStats.MOVED = 5 -- studs

PlayerStats.INFINITE_FUNNEL = "Infinite mode"
PlayerStats.BUYING_FUNNEL = "Buying"

local INFINITE_GOALS = { 15, 30, 60, 100, 200 } -- points in one run (15 is the TRY INFINITE goal)
local BUYING_GOALS = { 1, 2, 5, 10, 20 } -- things bought
local SCORE_FROM = { 0, 5, 15, 30, 60, 100, 200 }
local BEATEN_FROM = { 0, 1, 5, 10, 20, 30 } -- levels beaten, not counting the tutorial

-- "Level 04: Lifts": with a zero, so that charts sort the levels in play order.
function PlayerStats.levelName(levelId: string): string
	if levelId == Infinite.ID then
		return "Infinite"
	elseif Weekly.parse(levelId) then
		return Weekly.NAME -- the same name every week
	end
	local level = LevelRegistry.get(levelId)
	if not level then
		return levelId
	end
	if DailyLevels.parse(levelId) then
		return `Daily: {level.def.name}` -- the same name every day it comes round
	end
	return (string.gsub(level.def.name, "^Level (%d):", "Level 0%1:"))
end

-- How much of the level the ride got through, 0 to 100.
function PlayerStats.percent(level: Track.CompiledLevel, s: Types.BikeState): number
	local def = level.def
	return math.floor(math.clamp((s.maxX - def.startX) / (def.finishX - def.startX), 0, 1) * 100)
end

-- "Level 04 at 40-49%": the level is in it, so one chart ranks the hardest spots of all.
function PlayerStats.spot(levelId: string, percent: number): string
	local from = math.min(math.floor(percent / 10) * 10, 90)
	local short = string.match(PlayerStats.levelName(levelId), "^Level %d+") or PlayerStats.levelName(levelId)
	return `{short} at {string.format("%02d-%02d", from, from + 9)}%`
end

-- The group of `value`, from the lowest values of the groups: "05-14", or "200+".
local function group(value: number, from: { number }, digits: number): string
	local at = 1
	for i, low in from do
		if value >= low then
			at = i
		end
	end
	local low, nextLow = from[at], from[at + 1]
	local format = `%0{digits}d`
	if not nextLow then
		return `{string.format(format, low)}+`
	elseif nextLow == low + 1 then
		return string.format(format, low)
	end
	return `{string.format(format, low)}-{string.format(format, nextLow - 1)}`
end

function PlayerStats.scoreGroup(score: number): string
	return `{group(score, SCORE_FROM, 3)} points`
end

function PlayerStats.beatenGroup(levels: number): string
	return `Beat {group(levels, BEATEN_FROM, 2)} levels`
end

-- The section of an infinite course that `x` is in.
function PlayerStats.section(layout: { Infinite.Placed }, x: number): string
	local name = "start"
	for _, placed in layout do
		if placed.x > x then
			break
		end
		name = placed.name
	end
	return name
end

-- The level funnel: joined, then two steps a level, riding it and beating it. Levels can be
-- picked in any order, but a funnel fills in the steps before the one it is told, so only
-- levels beaten in a row from the tutorial count.
local function inARow(cleared: { string }): number
	local n = 0
	for _, id in LevelRegistry.ORDER do
		if not table.find(cleared, id) then
			break
		end
		n += 1
	end
	return n
end

PlayerStats.JOINED = 1

function PlayerStats.levelStep(cleared: { string }): number
	return 1 + 2 * inARow(cleared)
end

-- The step for riding `levelId`, or nil if it isn't the next one in the row.
function PlayerStats.rideStep(cleared: { string }, levelId: string): number?
	local n = inARow(cleared)
	return if LevelRegistry.ORDER[n + 1] == levelId then 2 * n + 2 else nil
end

function PlayerStats.levelStepName(step: number): string
	if step <= PlayerStats.JOINED then
		return "Joined the game"
	end
	local name = PlayerStats.levelName(LevelRegistry.ORDER[step // 2])
	return if step % 2 == 0 then `Rode {name}` else `Beat {name}`
end

local function goalsMet(value: number, goals: { number }): number
	local n = 0
	for _, goal in goals do
		if value >= goal then
			n += 1
		end
	end
	return n
end

-- Infinite: unlocked, rode it, then the points goals. 0 = not unlocked yet.
function PlayerStats.infiniteStep(unlocked: boolean, rode: boolean, best: number): number
	if rode or best > 0 then
		return 2 + goalsMet(best, INFINITE_GOALS)
	end
	return if unlocked then 1 else 0
end

function PlayerStats.infiniteStepName(step: number): string
	if step <= 1 then
		return "Unlocked infinite"
	elseif step == 2 then
		return "Rode infinite"
	end
	return `Scored {INFINITE_GOALS[step - 2]} points`
end

-- Buying: the shop opened up, then how many things were bought. 0 = no shop yet.
function PlayerStats.buyingStep(unlocked: boolean, bought: number): number
	if bought > 0 then
		return 1 + goalsMet(bought, BUYING_GOALS)
	end
	return if unlocked then 1 else 0
end

function PlayerStats.buyingStepName(step: number): string
	if step <= 1 then
		return "Shop unlocked"
	end
	local n = BUYING_GOALS[step - 1]
	return if n == 1 then "Bought something" else `Bought {n} things`
end

return PlayerStats
