--!strict
-- The rules of the leaderboards: infinite mode has one for all time, and every daily level
-- has its own for its day. This is the pure part; server/Leaderboards stores them.
--
-- A board ranks each rider once, by their best. What it sorts on is one whole number (the
-- "value"): the points in infinite; on a daily level the points (score + time bonus) with
-- the finish time behind them, so that of two riders on the same points the faster is
-- ahead. The same value shares a rank.
--
-- Roblox can list the top of a board but can't say where number 4,000 stands. So besides
-- the list there's a count of how many riders have each value as their best. Adding up
-- everyone above you gives your rank, and everyone below you how many you beat: counted
-- over every rider on the board, not guessed from a sample.

local DailyLevels = require("./DailyLevels")
local Infinite = require("./Infinite")
local Types = require("./Types")

export type Counts = { [number]: number } -- value -> how many riders have it as their best
export type Entry = { id: number, value: number } -- id = user id
export type Row = { id: number, value: number, rank: number, name: string }
export type Standing = Types.Standing

-- What the leaderboard panel is sent.
export type View = {
	board: string,
	ready: boolean, -- false while the board hasn't loaded
	total: number,
	rows: { Row },
	you: Standing?, -- nil if you aren't on it yet
}

local Leaderboard = {}

Leaderboard.INFINITE = Infinite.ID
Leaderboard.LISTED = 100 -- how much of the top is read; Roblox gives 100 at a time
Leaderboard.SHOWN = 50 -- and how much of that the panel shows

local TIME_STEPS = 10000 -- room for the time behind a daily level's points
local TICKS_PER_STEP = 6 -- tenths of a second
local FEW = 10 -- with fewer others than this, "3 of 5" says more than a percentage

-- Values ----------------------------------------------------------------------------

-- A daily level's value: `rating` is the score plus the time bonus.
function Leaderboard.dailyValue(rating: number, ticks: number): number
	local steps = math.clamp(math.floor(ticks / TICKS_PER_STEP), 0, TIME_STEPS - 1)
	return math.max(0, math.floor(rating)) * TIME_STEPS + (TIME_STEPS - 1 - steps)
end

-- The points in a board's value, and the time in seconds on a daily level.
function Leaderboard.read(board: string, value: number): (number, number?)
	if board == Leaderboard.INFINITE then
		return value, nil
	end
	local rest = value % TIME_STEPS
	return (value - rest) / TIME_STEPS, (TIME_STEPS - 1 - rest) / 10
end

-- Is this a board that can be looked at now?
function Leaderboard.isOpen(board: string, time: number): boolean
	return board == Leaderboard.INFINITE or DailyLevels.isOpen(board, time)
end

-- Counts ----------------------------------------------------------------------------

function Leaderboard.add(counts: Counts, value: number, n: number)
	local now = (counts[value] or 0) + n
	counts[value] = if now == 0 then nil else now
end

-- A rider's best went from `old` (nil: new on the board) to `new`.
function Leaderboard.move(counts: Counts, old: number?, new: number)
	if old then
		Leaderboard.add(counts, old, -1)
	end
	Leaderboard.add(counts, new, 1)
end

function Leaderboard.addAll(counts: Counts, more: Counts)
	for value, n in more do
		Leaderboard.add(counts, value, n)
	end
end

function Leaderboard.fromEntries(list: { Entry }): Counts
	local counts: Counts = {}
	for _, e in list do
		Leaderboard.add(counts, e.value, 1)
	end
	return counts
end

-- To and from what a DataStore can hold. A single part of the counts can go below zero
-- (someone added on one server and moved on by another); only the sum has to add up.
function Leaderboard.pack(counts: Counts): { [string]: number }
	local out: { [string]: number } = {}
	for value, n in counts do
		out[string.format("%d", value)] = n
	end
	return out
end

function Leaderboard.unpack(stored: unknown): Counts
	local out: Counts = {}
	if typeof(stored) == "table" then
		for k, n in stored :: { [any]: any } do
			local value = tonumber(k)
			if value and value >= 0 and value % 1 == 0 and typeof(n) == "number" and n % 1 == 0 and n ~= 0 then
				out[value] = n
			end
		end
	end
	return out
end

-- The list ----------------------------------------------------------------------------

-- `list` with newer bests put in, best first. `known` is user id -> value.
function Leaderboard.merge(list: { Entry }, known: { [number]: number }): { Entry }
	local best = table.clone(known)
	for _, e in list do
		best[e.id] = math.max(best[e.id] or 0, e.value)
	end
	local out: { Entry } = {}
	for id, value in best do
		table.insert(out, { id = id, value = value })
	end
	table.sort(out, function(a: Entry, b: Entry)
		return if a.value ~= b.value then a.value > b.value else a.id < b.id
	end)
	return out
end

-- The place of each entry: the same value shares one.
function Leaderboard.ranks(list: { Entry }): { number }
	local out: { number } = {}
	for i, e in list do
		out[i] = if i > 1 and list[i - 1].value == e.value then out[i - 1] else i
	end
	return out
end

-- Where you stand --------------------------------------------------------------------------

local function above(counts: Counts, value: number): number
	local n = 0
	for v, c in counts do
		if v > value and c > 0 then
			n += c
		end
	end
	return n
end

-- The place `value` has. The list is exact for as far as it goes, so it leads there and
-- keeps the counted rank from landing inside it further down.
local function rankOf(counts: Counts, list: { Entry }, value: number): number
	local listed = 0
	for _, e in list do
		if e.value > value then
			listed += 1
		end
	end
	if listed < #list then
		return listed + 1
	end
	return math.max(listed, above(counts, value)) + 1
end

local function middleOf(counts: Counts, total: number): number
	local values: { number } = {}
	for v, c in counts do
		if c > 0 then
			table.insert(values, v)
		end
	end
	table.sort(values)
	local seen = 0
	for _, v in values do
		seen += counts[v]
		if seen * 2 >= total then
			return v
		end
	end
	return 0
end

-- How a run compares. `counts` and `list` already have your best in them: `best`, which
-- was `before` ahead of this run (nil if you weren't on the board). `run` is what this
-- run made, never more than `best`; just looking at the board, it is your best.
function Leaderboard.standing(board: string, counts: Counts, list: { Entry }, best: number, before: number?, run: number): Standing
	local total, beaten, top = 0, 0, best
	for v, c in counts do
		if c > 0 then
			total += c
			top = math.max(top, v)
			if v < run then
				beaten += c
			end
		end
	end
	if list[1] then
		top = math.max(top, list[1].value)
	end
	local rank = rankOf(counts, list, best)
	total = math.max(total, #list, rank)
	local rankBefore: number? = nil
	if before and before < best then
		-- You've moved up since, so nobody counts you above your old place.
		rankBefore = math.max(rank, rankOf(counts, list, before) - 1)
	end
	return {
		board = board,
		rank = rank,
		rankBefore = rankBefore,
		total = total,
		beaten = math.clamp(beaten, 0, total - 1),
		improved = before == nil or before < best,
		best = best,
		top = top,
		middle = middleOf(counts, total),
	}
end

-- Words --------------------------------------------------------------------------------------

-- 18332 -> "18,332"
function Leaderboard.number(n: number): string
	local s = string.format("%d", n)
	local out = string.gsub(string.reverse(s), "(%d%d%d)", "%1,")
	return (string.gsub(string.reverse(out), "^,", ""))
end

-- The share of the other riders you beat, 0..1.
function Leaderboard.share(s: Standing): number
	return if s.total > 1 then s.beaten / (s.total - 1) else 1
end

-- "90%", always rounded down: 99.96% isn't everyone.
function Leaderboard.percent(share: number): string
	local tenths = math.floor(share * 1000 + 1e-6)
	if tenths >= 990 and tenths < 1000 then
		return string.format("%.1f%%", tenths / 10)
	end
	return `{tenths // 10}%`
end

-- "YOU BEAT 90% OF RIDERS". A run short of your best compares that run, and says so.
function Leaderboard.headline(s: Standing): string
	local others = s.total - 1
	if others <= 0 then
		return "FIRST RIDER ON THE BOARD"
	end
	local who = if s.improved then "YOU BEAT" else "THIS RUN BEATS"
	if s.beaten >= others then
		return `{who} EVERYONE`
	elseif s.beaten <= 0 then
		return if s.improved then "YOU'RE ON THE BOARD" else "YOUR BEST STILL COUNTS"
	elseif others < FEW then
		return `{who} {s.beaten} OF {others} RIDERS`
	elseif s.beaten * 100 < others then
		return `{who} {Leaderboard.number(s.beaten)} {if s.beaten == 1 then "RIDER" else "RIDERS"}`
	end
	return `{who} {Leaderboard.percent(s.beaten / others)} OF RIDERS`
end

-- "BEST 64   ·   MIDDLE 41   ·   TOP 312": you, the rider half way down, and first place.
function Leaderboard.compare(s: Standing): string
	local function points(value: number): string
		return Leaderboard.number((Leaderboard.read(s.board, value)))
	end
	return `YOUR BEST {points(s.best)}   ·   HALFWAY {points(s.middle)}   ·   TOP {points(s.top)}`
end

return Leaderboard
