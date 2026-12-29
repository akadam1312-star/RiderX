--!strict
-- The attempt counter, "ATTEMPT 57", like Geometry Dash's: every try at a level is one
-- more, and another level, or riding on after a finish, starts at 1 again. For filming the
-- number can be set by hand (client/FilmUi): then it carries on from there wherever you
-- ride, or stays the same while you retake a shot. It is only a number on your own screen
-- (client/AttemptView) and isn't saved. Pure; no Roblox APIs.

export type Mode = "off" | "up" | "stay"
export type Attempts = {
	n: number, -- the attempt being ridden
	mode: Mode,
	rode: boolean, -- got going on this attempt, so the next run is a new one
	byHand: boolean, -- the number was set for filming, so other levels don't reset it
	levelId: string?, -- what it counts tries at
	done: boolean, -- finished that; the next run starts over
}

local Attempts = {}

Attempts.MAX = 999999

local NEXT: { [Mode]: Mode } = { up = "stay", stay = "off", off = "up" }

function Attempts.new(): Attempts
	return { n = 1, mode = "up", rode = false, byHand = false, levelId = nil, done = false }
end

function Attempts.set(a: Attempts, n: number)
	a.n = math.clamp(math.floor(n), 0, Attempts.MAX)
	a.rode = false -- the next run is the one with this number
	a.byHand = true
end

-- What was typed as a number, or nil if there isn't one in it. "1,000" is fine.
function Attempts.parse(text: string): number?
	local digits = string.gsub(text, "%D", "")
	local n = tonumber(string.sub(digits, 1, 9))
	return if n then math.min(n, Attempts.MAX) else nil
end

-- Counting up, then staying, then off. Out of off it counts from 1 again, by itself.
function Attempts.nextMode(a: Attempts)
	if a.mode == "off" then
		a.n = 1
		a.rode = false
	end
	a.mode = NEXT[a.mode]
	a.byHand = a.mode == "stay"
end

-- The ride moved.
function Attempts.moved(a: Attempts)
	a.rode = true
end

-- This run was broken off to change something, so it wasn't an attempt.
function Attempts.forget(a: Attempts)
	a.rode = false
end

function Attempts.finished(a: Attempts)
	a.done = true
end

-- A new run of `levelId` starts.
function Attempts.started(a: Attempts, levelId: string)
	if not a.byHand and (a.levelId ~= levelId or a.done) then
		a.n = 1
	elseif a.mode == "up" and a.rode then
		a.n = math.min(a.n + 1, Attempts.MAX)
	end
	a.levelId = levelId
	a.rode = false
	a.done = false
end

function Attempts.text(a: Attempts): string
	return if a.mode == "off" then "" else `ATTEMPT {a.n}`
end

return Attempts
