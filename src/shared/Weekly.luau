--!strict
-- The weekly race: one infinite course a week, the same for everyone, with its own
-- leaderboard. New at midnight between Sunday and Monday UTC. Ride it as often as you
-- like; your best run counts.
--
-- It rides like infinite mode, with two differences. The seed comes from the week. And
-- where infinite makes each new page as hard as your score calls for, here every page is
-- as hard as it is for a rider who gets a usual score, or two riders would get two
-- different tracks (see `pageScore`).
--
-- It pays twice: for reaching GOALS, once each a week, as soon as you do; and for your
-- place on the board when the week is over (server/WeeklyService), one prize.

local Infinite = require("./Infinite")

export type Goal = { points: number, shards: number }
-- `place`: up to this place, or `share`: in this share of everyone on the board.
export type Prize = { place: number?, share: number?, shards: number, name: string }
-- What a profile remembers of one week. `prize` is nil until the week has been settled.
export type Entry = { best: number, goals: number, prize: number? }

local Weekly = {}

Weekly.NAME = "Weekly race"
Weekly.GRACE = 600 -- seconds last week's race can still be started
-- Seconds after a week ends before its places are final: the last runs are over by then,
-- and every server has written its riders down.
Weekly.SETTLE = 1800

-- Easiest first. Our test riders reach 15 in about one infinite run in three.
Weekly.GOALS = {
	{ points = 20, shards = 5 },
	{ points = 50, shards = 10 },
	{ points = 100, shards = 20 },
} :: { Goal }

-- Best first; you get the first one you qualify for.
Weekly.PRIZES = {
	{ place = 1, shards = 60, name = "1st" },
	{ place = 3, shards = 40, name = "top 3" },
	{ place = 10, shards = 25, name = "top 10" },
	{ share = 0.1, shards = 15, name = "top 10%" },
	{ share = 0.5, shards = 8, name = "top half" },
} :: { Prize }

local DAY = 86400
local WEEK = 7 * DAY
local OFFSET = 3 * DAY -- 1 January 1970 was a Thursday; weeks start on Monday (as in Challenges)

function Weekly.weekOf(time: number): number
	return (time + OFFSET) // WEEK
end

-- When a week is over.
function Weekly.endOf(week: number): number
	return (week + 1) * WEEK - OFFSET
end

function Weekly.id(week: number): string
	return `weekly-{week}`
end

-- The race that is on at this time.
function Weekly.current(time: number): string
	return Weekly.id(Weekly.weekOf(time))
end

-- The week an id stands for, or nil if it isn't a weekly race's.
function Weekly.parse(id: string): number?
	local digits = string.match(id, "^weekly%-(%d+)$")
	return if digits and #digits <= 5 then tonumber(digits) else nil
end

function Weekly.isOpen(id: string, time: number): boolean
	local week = Weekly.parse(id)
	return week ~= nil and (week == Weekly.weekOf(time) or week == Weekly.weekOf(time - Weekly.GRACE))
end

-- Infinite mode or a weekly race: ridden and scored the same way.
function Weekly.isEndless(id: string): boolean
	return id == Infinite.ID or Weekly.parse(id) ~= nil
end

-- The course ---------------------------------------------------------------------------

function Weekly.seed(week: number): number
	return (week * 7919 + 104729) % 2147483646 + 1
end

-- The score to build the next page of a weekly course at. It only looks at the course so
-- far, so everyone gets the same: the points for getting this far, and flips worth as much
-- as the sections, which is about what a good run makes.
function Weekly.pageScore(gen: Infinite.Generator): number
	local x = gen.pages[#gen.pages]
	return 2 * (Infinite.clearedPoints(gen.layout, x)) + Infinite.distancePoints(x)
end

-- Pay --------------------------------------------------------------------------------------

-- Shards that a best of `best` has earned in goals.
function Weekly.goalShards(best: number): number
	local total = 0
	for _, g in Weekly.GOALS do
		if best >= g.points then
			total += g.shards
		end
	end
	return total
end

-- The next goal for a best of `best`, or nil once they're all reached.
function Weekly.nextGoal(best: number): Goal?
	for _, g in Weekly.GOALS do
		if best < g.points then
			return g
		end
	end
	return nil
end

-- The prize for ending a week in place `rank` out of `total`, or nil.
function Weekly.prizeFor(rank: number, total: number): Prize?
	for _, p in Weekly.PRIZES do
		local last = p.place or math.floor(total * (p.share or 0))
		if rank <= last then
			return p
		end
	end
	return nil
end

-- The most a week can have paid; only guards against junk in a save.
Weekly.MAX_GOALS = 1000
Weekly.MAX_PRIZE = 1000

function Weekly.earned(e: Entry): number
	return e.goals + (e.prize or 0)
end

-- Words --------------------------------------------------------------------------------------

-- "3D 4H", "4H 12M", "12M"
function Weekly.timeLeft(time: number): string
	local minutes = math.ceil((Weekly.endOf(Weekly.weekOf(time)) - time) / 60)
	local days, hours = minutes // 1440, minutes % 1440 // 60
	if days > 0 then
		return `{days}D {hours}H`
	end
	return if hours > 0 then `{hours}H {minutes % 60}M` else `{minutes}M`
end

-- What the end of a run says about the goals. `best` has this run in it, `paid` is what it paid.
function Weekly.line(best: number, score: number, paid: number): string?
	if paid > 0 then
		return `Goal reached: +{paid} shards!`
	end
	local g = Weekly.nextGoal(best)
	if not g then
		return nil
	end
	local left = g.points - score
	return `{left} more point{if left == 1 then "" else "s"} for {g.shards} shards`
end

-- "1st 60 · top 3 40 · ..."
function Weekly.prizeLine(): string
	local parts: { string } = {}
	for _, p in Weekly.PRIZES do
		table.insert(parts, `{p.name} +{p.shards}`)
	end
	return table.concat(parts, "  ·  ")
end

function Weekly.ordinal(n: number): string
	local tens, ones = n % 100, n % 10
	local ending = if tens >= 11 and tens <= 13 then "th" elseif ones == 1 then "st" elseif ones == 2 then "nd" elseif ones == 3 then "rd" else "th"
	return `{n}{ending}`
end

return Weekly
