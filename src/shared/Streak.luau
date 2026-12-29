--!strict
-- The daily streak: the first ride of a day pays shards, more for every day in a row up to
-- the seventh, then the seven start again while the day count goes on.
--
-- A day is a UTC day, which ends in the middle of the evening in much of the world. Someone
-- who rides at six one evening and at eight the next can skip a whole UTC day without ever
-- missing one of their own, so one day without a ride is forgiven. Two start the streak over.
--
-- Pure rules shared by server and client. The server counts and pays (server/StreakService);
-- the client works out by itself what today is worth.

local Streak = {}

Streak.SHARDS = { 2, 3, 4, 5, 6, 8, 15 } -- for day 1 to 7 of each round
Streak.FORGIVEN = 1 -- days without a ride that a streak survives

local DAY = 86400
local MAX = 1e9

export type State = {
	day: number, -- the last day ridden (days since 1970; 0 = never)
	began: number, -- the first day of this streak
	count: number, -- days ridden in it
	paid: number, -- shards all streaks ever paid (only grows)
	reminder: string, -- id of the notification waiting to be sent ("" = none)
}

-- What a day is worth.
export type Today = {
	count: number, -- which day of the streak today is, or would be
	shards: number, -- what it pays
	done: boolean, -- ridden already
}

function Streak.new(): State
	return { day = 0, began = 0, count = 0, paid = 0, reminder = "" }
end

function Streak.dayOf(now: number): number
	return now // DAY
end

-- Which of the seven days the `count`-th day in a row is.
function Streak.step(count: number): number
	return (math.max(count, 1) - 1) % #Streak.SHARDS + 1
end

function Streak.shardsFor(count: number): number
	return Streak.SHARDS[Streak.step(count)]
end

local function carriesOn(from: number, to: number): boolean
	return to - from <= Streak.FORGIVEN + 1
end

function Streak.today(s: State, now: number): Today
	local day = Streak.dayOf(now)
	local count = s.count
	-- A server with a slow clock may still be on yesterday: that day is done as well.
	local done = count > 0 and day <= s.day
	if not done then
		count = if count > 0 and carriesOn(s.day, day) then count + 1 else 1
	end
	return { count = count, shards = Streak.shardsFor(count), done = done }
end

-- The player rode at `now`. Returns the shards that paid: 0 after the first ride of a day.
function Streak.ride(s: State, now: number): number
	local today = Streak.today(s, now)
	if today.done then
		return 0
	end
	s.day = Streak.dayOf(now)
	if today.count == 1 then
		s.began = s.day
	end
	s.count = today.count
	s.paid += today.shards
	return today.shards
end

-- When to remind someone who rode at `now`: about the same time tomorrow, a little earlier,
-- and never before the new day has begun.
function Streak.remindAt(now: number): number
	return math.max(now + 23 * 3600, (Streak.dayOf(now) + 1) * DAY + 60)
end

-- Saving --------------------------------------------------------------------------

local function whole(value: unknown): number
	if typeof(value) == "number" and value == value then
		return math.clamp(math.floor(value), 0, MAX)
	end
	return 0
end

function Streak.sanitize(value: unknown): State
	local v: any = if typeof(value) == "table" then value else {}
	local s: State = {
		day = whole(v.day),
		began = whole(v.began),
		count = whole(v.count),
		paid = whole(v.paid),
		reminder = if typeof(v.reminder) == "string" and #v.reminder <= 200 then v.reminder else "",
	}
	if s.count == 0 or s.day == 0 or s.began > s.day then
		s.day, s.began, s.count = 0, 0, 0
	end
	return s
end

-- Combine two copies of the same player's streak.
function Streak.merge(x: State, y: State): State
	local a, b = x, y -- b is the one ridden last
	if a.day > b.day or (a.day == b.day and a.count > b.count) then
		a, b = b, a
	end
	local out = table.clone(b)
	out.paid = math.max(a.paid, b.paid)
	-- A streak that seems to begin right after the other one: the profile couldn't be loaded
	-- that day, so it counted from one. It carries on, and both were paid.
	if a.count > 0 and b.count > 0 and b.began > a.day and carriesOn(a.day, b.began) then
		out.began = a.began
		out.count = a.count + b.count
		out.paid = a.paid + b.paid
	end
	return out
end

return Streak
