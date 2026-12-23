--!strict
-- Daily levels: two short special courses a day, an easier and a harder one, the same for
-- everyone, new at midnight UTC. (The daily and weekly CHALLENGES, "do 20 flips" and so
-- on, are something else.)
--
-- Both the server and the client work out today's pair from the date, so nothing has to
-- be sent. A daily level's id says which level and which day ("daily-tower-20445"), so
-- every day is rated and paid by itself. LevelRegistry.get builds the course from the id.
--
-- Every level has a few versions: the same idea with other numbers (see DailyCourses).
-- The versions below were picked by riding them: the test bot finishes each one, and a
-- crowd of made-up riders (tests/helpers/Riders) says how hard it is. The shards follow
-- the share of the crowd that finishes; tests/DailyLevels and DailyDifficulty check it.

local DailyCourses = require("./DailyCourses")
local Track = require("./Track")

export type Tier = "easy" | "hard"
export type Version = { seed: number, par: number, two: number, three: number } -- see Stars
export type Entry = {
	key: string,
	tier: Tier,
	shards: { number }, -- total shards for a best of 1, 2 or 3 stars
	versions: { Version },
}
export type Daily = { id: string, name: string, tip: string, tier: Tier, shards: { number } }

local DailyLevels = {}

DailyLevels.MAX_SHARDS = 35 -- the most one daily level pays, for 3 stars
DailyLevels.GRACE = 600 -- seconds yesterday's levels can still be started and finished

-- Easiest first.
DailyLevels.LEVELS = {
	{ -- about 73% of the crowd finishes first try
		key = "crossroads",
		tier = "easy",
		shards = { 2, 6, 12 },
		versions = {
			{ seed = 0, par = 27, two = 11, three = 14 }, -- bot: 8 pts in 16.6s
			{ seed = 1, par = 27, two = 11, three = 15 }, -- bot: 9 pts in 16.6s
			{ seed = 2, par = 27, two = 11, three = 17 }, -- bot: 11 pts in 16.4s
		},
	},
	{ -- about 67% of the crowd finishes first try
		key = "geysers",
		tier = "easy",
		shards = { 3, 7, 14 },
		versions = {
			{ seed = 0, par = 26, two = 12, three = 21 }, -- bot: 16 pts in 15.4s
			{ seed = 1, par = 26, two = 12, three = 21 }, -- bot: 16 pts in 15.4s
			{ seed = 2, par = 26, two = 12, three = 21 }, -- bot: 16 pts in 15.4s
		},
	},
	{ -- about 58% of the crowd finishes first try
		key = "sawloops",
		tier = "easy",
		shards = { 3, 8, 16 },
		versions = {
			{ seed = 0, par = 30, two = 11, three = 13 }, -- bot: 4 pts in 20.0s
			{ seed = 1, par = 26, two = 11, three = 13 }, -- bot: 5 pts in 15.3s
			{ seed = 2, par = 29, two = 11, three = 13 }, -- bot: 4 pts in 18.6s
		},
	},
	{ -- about 50% of the crowd finishes first try
		key = "chase",
		tier = "easy",
		shards = { 4, 9, 18 },
		versions = {
			{ seed = 0, par = 26, two = 11, three = 16 }, -- bot: 10 pts in 15.3s
			{ seed = 1, par = 25, two = 11, three = 14 }, -- bot: 8 pts in 15.0s
			{ seed = 3, par = 26, two = 11, three = 18 }, -- bot: 12 pts in 15.3s
		},
	},
	{ -- about 36% of the crowd finishes first try
		key = "domino",
		tier = "hard",
		shards = { 5, 12, 24 },
		versions = {
			{ seed = 0, par = 29, two = 11, three = 13 }, -- bot: 5 pts in 18.8s
			{ seed = 1, par = 31, two = 11, three = 13 }, -- bot: 2 pts in 18.9s
			{ seed = 3, par = 31, two = 11, three = 13 }, -- bot: 2 pts in 19.0s
		},
	},
	{ -- about 32% of the crowd finishes first try
		key = "heavylight",
		tier = "hard",
		shards = { 5, 14, 27 },
		versions = {
			{ seed = 0, par = 27, two = 11, three = 15 }, -- bot: 8 pts in 16.1s
			{ seed = 1, par = 27, two = 11, three = 18 }, -- bot: 12 pts in 16.1s
			{ seed = 3, par = 27, two = 11, three = 15 }, -- bot: 8 pts in 16.2s
		},
	},
	{ -- about 30% of the crowd finishes first try
		key = "greenlight",
		tier = "hard",
		shards = { 6, 15, 30 },
		versions = {
			{ seed = 0, par = 38, two = 11, three = 13 }, -- bot: 0 pts in 23.3s
			{ seed = 8, par = 27, two = 11, three = 13 }, -- bot: 4 pts in 16.4s
			{ seed = 6, par = 25, two = 11, three = 13 }, -- bot: 4 pts in 14.8s
		},
	},
	{ -- about 20% of the crowd finishes first try
		key = "tower",
		tier = "hard",
		shards = { 7, 18, 35 },
		versions = {
			{ seed = 0, par = 32, two = 11, three = 13 }, -- bot: 2 pts in 20.0s
			{ seed = 10, par = 33, two = 11, three = 13 }, -- bot: 2 pts in 20.2s
			{ seed = 15, par = 31, two = 11, three = 13 }, -- bot: 2 pts in 18.2s
		},
	},
} :: { Entry }

local DAY = 86400

local tiers: { [Tier]: { Entry } } = { easy = {}, hard = {} }
for _, e in DailyLevels.LEVELS do
	table.insert(tiers[e.tier], e)
end

function DailyLevels.dayOf(time: number): number
	return math.floor(time / DAY)
end

-- Seconds until the next pair.
function DailyLevels.secondsLeft(time: number): number
	return DAY - time % DAY
end

function DailyLevels.id(key: string, day: number): string
	return `daily-{key}-{day}`
end

-- Which level and day an id stands for, or nil if it isn't a daily level's.
function DailyLevels.parse(id: string): (Entry?, number)
	local key, digits = string.match(id, "^daily%-(%l+)%-(%d+)$")
	if not key or not digits or #digits > 6 then
		return nil, 0
	end
	for _, e in DailyLevels.LEVELS do
		if e.key == key then
			return e, tonumber(digits) :: number
		end
	end
	return nil, 0
end

-- Each time a level comes round it's the next version.
local function versionOf(e: Entry, day: number): Version
	return e.versions[math.floor(day / #tiers[e.tier]) % #e.versions + 1]
end

-- An id for one particular version, whatever today is (for the debug menu and tests).
function DailyLevels.versionId(e: Entry, version: number): string
	return DailyLevels.id(e.key, (version - 1) * #tiers[e.tier])
end

local function daily(e: Entry, day: number): Daily
	local course = assert(DailyCourses.find(e.key), `no daily course {e.key}`)
	return { id = DailyLevels.id(e.key, day), name = course.name, tip = course.tip, tier = e.tier, shards = e.shards }
end

-- The two levels of a day, the easier one first. The harder list moves on an extra step
-- every round, so the same two don't always come together.
function DailyLevels.on(day: number): { Daily }
	local easy, hard = tiers.easy, tiers.hard
	return {
		daily(easy[day % #easy + 1], day),
		daily(hard[(day + math.floor(day / #hard)) % #hard + 1], day),
	}
end

-- Can this daily level be played at this time?
function DailyLevels.isOpen(id: string, time: number): boolean
	local e, day = DailyLevels.parse(id)
	if not e or (day ~= DailyLevels.dayOf(time) and day ~= DailyLevels.dayOf(time - DailyLevels.GRACE)) then
		return false
	end
	for _, d in DailyLevels.on(day) do
		if d.id == id then
			return true
		end
	end
	return false
end

local built: { [string]: Track.CompiledLevel } = {}
local builtCount = 0

-- The course for a daily level's id, or nil if it isn't one.
function DailyLevels.course(id: string): Track.CompiledLevel?
	local level = built[id]
	if level then
		return level
	end
	local e, day = DailyLevels.parse(id)
	local course = e and DailyCourses.find(e.key)
	if not e or not course then
		return nil
	end
	if builtCount >= 16 then
		-- A server that stays up for days doesn't need last week's.
		table.clear(built)
		builtCount = 0
	end
	local new = DailyCourses.build(course, versionOf(e, day).seed, id)
	built[id] = new
	builtCount += 1
	return new
end

-- What it takes for 2 and 3 stars, or nil if it isn't a daily level.
function DailyLevels.thresholds(id: string): Version?
	local e, day = DailyLevels.parse(id)
	return if e then versionOf(e, day) else nil
end

-- Total shards a daily level pays for its best star count.
function DailyLevels.shardsFor(id: string, stars: number): number
	local e = DailyLevels.parse(id)
	return if e then e.shards[math.clamp(stars, 0, 3)] or 0 else 0
end

return DailyLevels
