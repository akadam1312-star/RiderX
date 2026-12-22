--!strict
-- Secrets hidden on the main menu. Pure: the list, and the little detectors that
-- notice when one is found. client/MenuUi plays the effects and tells the server,
-- which keeps the set found in the profile (shared/ProfileData `eggs`). Finding
-- enough of them unlocks achievements and a secret ride (shared/Achievements, stat
-- "eggs").
--
-- They're cosmetic, so the server takes the client's word for them; the worst a cheat
-- can do is unlock one fun ride early.

local EasterEggs = {}

export type Egg = {
	id: string,
	name: string, -- shown when it's found
	keyboard: boolean?, -- needs a keyboard, so touch players can't find it
}

local LIST: { Egg } = {
	{ id = "overcharge", name = "Overcharged" }, -- tap the title again and again
	{ id = "wave", name = "Mexican Wave" }, -- run the cursor or a finger along the title
	{ id = "motes", name = "Stargazer" }, -- catch the drifting diamonds
	{ id = "sleepy", name = "Nap Time" }, -- leave the menu alone
	{ id = "dev", name = "Not A Developer" }, -- tap the build number again and again
	{ id = "flip", name = "Typed It Out", keyboard = true }, -- type F L I P
}

local byId: { [string]: Egg } = {}
for _, e in LIST do
	assert(byId[e.id] == nil, `duplicate egg {e.id}`)
	byId[e.id] = e
end

EasterEggs.LIST = LIST
EasterEggs.COUNT = #LIST

-- Tuning, shared so the tests agree with the menu.
EasterEggs.TITLE_TAPS = 10 -- taps on the title...
EasterEggs.TITLE_WINDOW = 4 -- ...within this many seconds
EasterEggs.BUILD_TAPS = 7
EasterEggs.BUILD_WINDOW = 4
EasterEggs.WAVE_TIME = 1.5 -- seconds to sweep from the first letter to the last
EasterEggs.MOTES = 5 -- diamonds to catch
EasterEggs.SLEEP_AFTER = 40 -- seconds without touching anything
EasterEggs.CODE = "FLIP"

function EasterEggs.get(id: string): Egg?
	return byId[id]
end

-- Taps -----------------------------------------------------------------------------
-- Remembers recent tap times; met when `need` of them fall inside `window` seconds.

export type Taps = { times: { number } }

function EasterEggs.newTaps(): Taps
	return { times = {} }
end

-- Record a tap at time `t`. Returns true on the tap that completes the run (and starts
-- counting again from zero, so it doesn't fire on every tap after).
function EasterEggs.tap(s: Taps, t: number, need: number, window: number): boolean
	table.insert(s.times, t)
	while #s.times > 0 and t - s.times[1] > window do
		table.remove(s.times, 1)
	end
	if #s.times >= need then
		table.clear(s.times)
		return true
	end
	return false
end

-- How far along a run of taps is, 0..1 (for a build-up glow).
function EasterEggs.tapLevel(s: Taps, t: number, need: number, window: number): number
	local n = 0
	for _, at in s.times do
		if t - at <= window then
			n += 1
		end
	end
	return math.clamp(n / need, 0, 1)
end

-- Sweep ----------------------------------------------------------------------------
-- The pointer passes over letters 1, 2, ... `count` in order, quickly.

export type Sweep = { next: number, startedAt: number }

function EasterEggs.newSweep(): Sweep
	return { next = 1, startedAt = 0 }
end

-- The pointer came onto letter `i` at time `t`. Going back or pausing too long starts
-- over. Returns true when the last letter is reached in time.
function EasterEggs.sweep(s: Sweep, i: number, t: number, count: number, limit: number): boolean
	if i == 1 then
		s.next, s.startedAt = 2, t
		return false
	end
	if i ~= s.next or t - s.startedAt > limit then
		s.next = 1
		return false
	end
	if i >= count then
		s.next = 1
		return true
	end
	s.next = i + 1
	return false
end

-- Typing ---------------------------------------------------------------------------

export type Typed = { text: string }

function EasterEggs.newTyped(): Typed
	return { text = "" }
end

-- A letter key was pressed. Returns true when the last letters typed spell `code`.
function EasterEggs.type(s: Typed, letter: string, code: string): boolean
	s.text = string.sub(s.text .. string.upper(letter), -#code)
	if s.text == code then
		s.text = ""
		return true
	end
	return false
end

-- Found ----------------------------------------------------------------------------

-- How many of `found` are real eggs (an old save may hold ids that are gone).
function EasterEggs.countFound(found: { string }): number
	local n = 0
	for _, id in found do
		if byId[id] then
			n += 1
		end
	end
	return n
end

return EasterEggs
