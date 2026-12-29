--!strict
-- The attempt counter for filming: "ATTEMPT 57". You can set it to any number, let it
-- count up by itself, or make it stay on one number while you retake a shot. It is only a
-- number on the owner's own screen (client/FilmUi). Pure; no Roblox APIs.

export type Mode = "off" | "up" | "stay"
export type Attempts = {
	n: number, -- the attempt being ridden
	mode: Mode,
	rode: boolean, -- got going on this attempt, so the next run is a new one
}

local Attempts = {}

Attempts.MAX = 999999

local NEXT: { [Mode]: Mode } = { off = "up", up = "stay", stay = "off" }

function Attempts.new(): Attempts
	return { n = 1, mode = "off", rode = false }
end

function Attempts.set(a: Attempts, n: number)
	a.n = math.clamp(math.floor(n), 0, Attempts.MAX)
	a.rode = false -- the next run is the one with this number
end

-- What was typed as a number, or nil if there isn't one in it. "1,000" is fine.
function Attempts.parse(text: string): number?
	local digits = string.gsub(text, "%D", "")
	local n = tonumber(string.sub(digits, 1, 9))
	return if n then math.min(n, Attempts.MAX) else nil
end

function Attempts.nextMode(a: Attempts)
	if a.mode == "off" then
		a.rode = false -- the run you turn it on in is the first one
	end
	a.mode = NEXT[a.mode]
end

-- The ride moved.
function Attempts.moved(a: Attempts)
	a.rode = true
end

-- This run was broken off to change something, so it wasn't an attempt.
function Attempts.forget(a: Attempts)
	a.rode = false
end

-- A new run starts. Returns whether the number went up.
function Attempts.started(a: Attempts): boolean
	local up = a.mode == "up" and a.rode and a.n < Attempts.MAX
	if up then
		a.n += 1
	end
	a.rode = false
	return up
end

function Attempts.text(a: Attempts): string
	return if a.mode == "off" then "" else `ATTEMPT {a.n}`
end

return Attempts
