--!strict
-- Daily and weekly challenges: small tasks like "Land 20 flips" that pay shards. Three
-- a day and three harder ones a week, the same for every player. (Not to be confused with
-- the Daily Levels, which are courses to ride.)
--
-- Pure rules shared by server and client. The server counts (from its own replay of each
-- run) and pays the moment a goal is reached. The client uses the same rules to draw the
-- panel, and can work out by itself what is on after a reset.
--
-- Days turn over at midnight UTC, weeks at midnight between Sunday and Monday UTC.

local Challenges = {}

export type Kind = "daily" | "weekly"

-- What is counted while a day or week lasts.
export type Stat =
	"flips" -- flips landed
	| "doubles" -- jumps landed with 2 flips or more
	| "triples" -- jumps landed with 3 flips or more
	| "perfects" -- perfect landings with a flip
	| "phased" -- hazards phased through
	| "chain" -- longest flip chain
	| "finishes" -- levels finished (the same one can count again)
	| "infinite" -- best infinite score
	| "meters" -- distance ridden, in any mode

export type Challenge = {
	id: string, -- unique within its kind; saved, so never reuse one for something else
	desc: string,
	stat: Stat,
	goal: number,
	reward: number, -- shards
}

-- One kind's progress, as saved in the profile.
export type Track = {
	period: number, -- the day or week the rest is about
	counts: { [string]: number }, -- Stat -> how much this period
	paid: { [string]: number }, -- challenge id -> shards it paid this period
	banked: number, -- shards paid in earlier periods (only ever grows)
}

export type Progress = { daily: Track, weekly: Track }

Challenges.KINDS = { "daily", "weekly" } :: { Kind }

-- These keep the best value instead of adding up.
local BEST: { [string]: boolean } = { chain = true, infinite = true }

local STATS: { [string]: boolean } = {
	flips = true,
	doubles = true,
	triples = true,
	perfects = true,
	phased = true,
	chain = true,
	finishes = true,
	infinite = true,
	meters = true,
}

local TEXT: { [Stat]: string } = {
	flips = "Land %s flips",
	doubles = "Land %s doubles or better",
	triples = "Land %s triples or better",
	perfects = "Land %s perfect flips",
	phased = "Phase through %s hazards",
	chain = "Build a %s flip chain",
	finishes = "Finish %s levels",
	infinite = "Score %s in infinite",
	meters = "Ride %s meters",
}

-- 12500 -> "12,500"
function Challenges.number(n: number): string
	local s = tostring(math.floor(n))
	while true do
		local out, changed = string.gsub(s, "^(%d+)(%d%d%d)", "%1,%2")
		if changed == 0 then
			return out
		end
		s = out
	end
end

local function challenge(stat: Stat, goal: number, reward: number): Challenge
	return {
		id = `{stat}{goal}`,
		desc = string.format(TEXT[stat], Challenges.number(goal)),
		stat = stat,
		goal = goal,
		reward = reward,
	}
end

-- One pool per slot, easiest first. The slots never share a stat, and each pool goes
-- through its three stats in turn, twice (see `current` for why that matters).
-- Races are left out: they need someone else on the server.
Challenges.POOLS = {
	daily = {
		{
			challenge("flips", 20, 2),
			challenge("finishes", 2, 2),
			challenge("meters", 1500, 2),
			challenge("flips", 30, 2),
			challenge("finishes", 3, 2),
			challenge("meters", 2000, 2),
		},
		{
			challenge("doubles", 6, 3),
			challenge("phased", 12, 3),
			challenge("perfects", 8, 3),
			challenge("doubles", 10, 3),
			challenge("phased", 20, 3),
			challenge("perfects", 12, 3),
		},
		{
			challenge("chain", 8, 5),
			challenge("infinite", 30, 5),
			challenge("triples", 2, 5),
			challenge("chain", 10, 5),
			challenge("infinite", 40, 5),
			challenge("triples", 4, 5),
		},
	},
	weekly = {
		{
			challenge("meters", 15000, 8),
			challenge("flips", 200, 8),
			challenge("finishes", 15, 8),
			challenge("meters", 20000, 8),
			challenge("flips", 300, 8),
			challenge("finishes", 20, 8),
		},
		{
			challenge("perfects", 60, 12),
			challenge("doubles", 60, 12),
			challenge("phased", 100, 12),
			challenge("perfects", 80, 12),
			challenge("doubles", 80, 12),
			challenge("phased", 150, 12),
		},
		{
			challenge("triples", 15, 20),
			challenge("chain", 15, 20),
			challenge("infinite", 60, 20),
			challenge("triples", 25, 20),
			challenge("chain", 20, 20),
			challenge("infinite", 75, 20),
		},
	},
} :: { [Kind]: { { Challenge } } }

-- How far each slot's pool shifts against the others every time round. With 6 in a pool,
-- the same three challenges only come back together after 36 days, and no slot asks for
-- the same stat two days running.
local SHIFT = { 0, 1, 3 }

local DAY = 86400
-- 1 January 1970 was a Thursday, so counting weeks from the Monday before it makes them
-- turn over on Mondays.
local WEEK_OFFSET = 3

-- The day or week `now` (Unix time) falls in.
function Challenges.period(kind: Kind, now: number): number
	local day = now // DAY
	return if kind == "daily" then day else (day + WEEK_OFFSET) // 7
end

-- Unix time when a period ends and the next one starts.
function Challenges.endsAt(kind: Kind, period: number): number
	return if kind == "daily" then (period + 1) * DAY else ((period + 1) * 7 - WEEK_OFFSET) * DAY
end

-- The challenges of a period, easiest first.
function Challenges.current(kind: Kind, period: number): { Challenge }
	local out: { Challenge } = {}
	for slot, pool in Challenges.POOLS[kind] do
		local n = #pool
		table.insert(out, pool[1 + (period + (period // n) * SHIFT[slot]) % n])
	end
	return out
end

-- "5h 12m", "3d 4h" or "42s" until the next reset.
function Challenges.timeLeft(seconds: number): string
	local s = math.max(0, math.ceil(seconds))
	if s >= DAY then
		return `{s // DAY}d {s % DAY // 3600}h`
	elseif s >= 3600 then
		return `{s // 3600}h {s % 3600 // 60}m`
	elseif s >= 60 then
		return `{s // 60}m {s % 60}s`
	end
	return `{s}s`
end

-- Progress ------------------------------------------------------------------------

local function newTrack(): Track
	return { period = 0, counts = {}, paid = {}, banked = 0 }
end

function Challenges.new(): Progress
	return { daily = newTrack(), weekly = newTrack() }
end

local function paidNow(t: Track): number
	local total = 0
	for _, n in t.paid do
		total += n
	end
	return total
end

function Challenges.track(p: Progress, kind: Kind): Track
	return if kind == "daily" then p.daily else p.weekly
end

-- Every shard challenges have paid so far.
function Challenges.earned(p: Progress): number
	return p.daily.banked + paidNow(p.daily) + p.weekly.banked + paidNow(p.weekly)
end

-- Bring a track to `period`: a new one starts from zero, keeping the shards already paid.
-- Never goes back, so a server with a slow clock can't reopen a finished day.
function Challenges.roll(t: Track, period: number)
	if period > t.period then
		t.banked += paidNow(t)
		t.period = period
		t.counts = {}
		t.paid = {}
	end
end

function Challenges.rollAll(p: Progress, now: number)
	for _, kind in Challenges.KINDS do
		Challenges.roll(Challenges.track(p, kind), Challenges.period(kind, now))
	end
end

function Challenges.isDone(t: Track, c: Challenge): boolean
	return t.paid[c.id] ~= nil
end

-- How far along a challenge is, never past its goal.
function Challenges.have(t: Track, c: Challenge): number
	return if Challenges.isDone(t, c) then c.goal else math.min(t.counts[c.stat] or 0, c.goal)
end

export type Completed = { kind: Kind, challenge: Challenge }

-- Count `amount` of `stat` at Unix time `now`, and pay every challenge that reaches its
-- goal. Returns the ones completed by this.
function Challenges.bump(p: Progress, now: number, stat: Stat, amount: number): { Completed }
	local out: { Completed } = {}
	local n = math.floor(amount)
	if n <= 0 then
		return out
	end
	Challenges.rollAll(p, now)
	for _, kind in Challenges.KINDS do
		local t = Challenges.track(p, kind)
		local old = t.counts[stat] or 0
		local count = if BEST[stat] then math.max(old, n) else old + n
		t.counts[stat] = count
		for _, c in Challenges.current(kind, t.period) do
			if c.stat == stat and count >= c.goal and not Challenges.isDone(t, c) then
				t.paid[c.id] = c.reward
				table.insert(out, { kind = kind, challenge = c })
			end
		end
	end
	return out
end

-- Saving --------------------------------------------------------------------------

local MAX = 1e9

local function whole(value: unknown): number
	if typeof(value) == "number" and value == value then
		return math.clamp(math.floor(value), 0, MAX)
	end
	return 0
end

local function cleanTrack(value: unknown): Track
	local t = newTrack()
	if typeof(value) ~= "table" then
		return t
	end
	local v = value :: any
	t.period = whole(v.period)
	t.banked = whole(v.banked)
	if typeof(v.counts) == "table" then
		for stat, n in v.counts do
			if typeof(stat) == "string" and STATS[stat] and whole(n) > 0 then
				t.counts[stat] = whole(n)
			end
		end
	end
	if typeof(v.paid) == "table" then
		-- Any id is kept, even one this build doesn't know: those shards may be spent.
		for id, n in v.paid do
			if typeof(id) == "string" and whole(n) > 0 then
				t.paid[id] = whole(n)
			end
		end
	end
	return t
end

function Challenges.sanitize(value: unknown): Progress
	local v: any = if typeof(value) == "table" then value else {}
	return { daily = cleanTrack(v.daily), weekly = cleanTrack(v.weekly) }
end

local function copyTrack(t: Track): Track
	return { period = t.period, counts = table.clone(t.counts), paid = table.clone(t.paid), banked = t.banked }
end

function Challenges.copy(p: Progress): Progress
	return { daily = copyTrack(p.daily), weekly = copyTrack(p.weekly) }
end

local function mergeTrack(x: Track, y: Track): Track
	local a, b = copyTrack(x), copyTrack(y)
	-- The older copy catches up first, so its shards are compared as earlier ones.
	local period = math.max(a.period, b.period)
	Challenges.roll(a, period)
	Challenges.roll(b, period)
	a.banked = math.max(a.banked, b.banked)
	for stat, n in b.counts do
		a.counts[stat] = math.max(a.counts[stat] or 0, n)
	end
	for id, n in b.paid do
		a.paid[id] = math.max(a.paid[id] or 0, n)
	end
	return a
end

-- Combine two copies of the same player's progress. A challenge done on both pays once.
function Challenges.merge(x: Progress, y: Progress): Progress
	return { daily = mergeTrack(x.daily, y.daily), weekly = mergeTrack(x.weekly, y.weekly) }
end

return Challenges
