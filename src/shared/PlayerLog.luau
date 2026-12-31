--!strict
-- What the owner's player lookup (client/LookupUi) knows about each player beyond their
-- saved profile: when they played and for how long, the buttons they pressed, how their
-- rides went and what they bought. Kept free of Roblox services so it can be tested;
-- server/PlayerLogs fills it in and saves it.
--
-- Every visit is one Session with its own id. Saving puts the whole session in place of
-- the copy with that id, so saving twice, or again after an error, never counts anything
-- double. Only the last visits are kept in full; older ones are added up into `old`.

export type Buy = { at: number, item: string, price: number, robux: boolean }
export type Event = { t: number, text: string, n: number } -- seconds since they joined; n times in a row
export type Rides = { rides: number, beaten: number }
export type Session = {
	id: string,
	at: number, -- os.time() when they joined
	secs: number,
	build: string,
	device: string,
	levels: { [string]: Rides }, -- by PlayerStats.levelName
	clicks: { [string]: number },
	buys: { Buy },
	events: { Event },
	skipped: number, -- events left out of the middle
}
export type Old = { visits: number, secs: number, upTo: number, levels: { [string]: Rides }, clicks: { [string]: number }, buys: { Buy } }
export type Log = {
	v: number,
	since: number, -- when the first visit in here began
	sessions: { Session }, -- oldest first
	old: Old,
}
export type Totals = { visits: number, secs: number, levels: { [string]: Rides }, clicks: { [string]: number }, buys: { Buy } }

local PlayerLog = {}

PlayerLog.SCHEMA_VERSION = 1
PlayerLog.KEEP = 15 -- visits kept in full
PlayerLog.MAX_EVENTS = 120 -- a visit
PlayerLog.MAX_TEXT = 90 -- letters

local FIRST_EVENTS = 50 -- never left out: the start of a visit says the most
local MAX_NAMES = 120 -- different buttons, or levels, counted by name
local MAX_BUYS = 200
local OTHER = "Other"

-- Text that is safe to save and to show, or nil. A DataStore refuses broken UTF-8.
function PlayerLog.clean(value: unknown, limit: number?): string?
	if type(value) ~= "string" or #value > 1000 or not utf8.len(value) then
		return nil
	end
	local s = string.gsub(string.gsub(value, "%c", " "), " +", " ")
	s = string.match(s, "^ ?(.-) ?$") or ""
	local cut = utf8.offset(s, (limit or PlayerLog.MAX_TEXT) + 1)
	if cut and cut <= #s then
		s = string.sub(s, 1, cut - 1)
	end
	return if s ~= "" then s else nil
end

function PlayerLog.session(id: string, at: number, build: string): Session
	return {
		id = id,
		at = at,
		secs = 0,
		build = build,
		device = "",
		levels = {},
		clicks = {},
		buys = {},
		events = {},
		skipped = 0,
	}
end

function PlayerLog.new(): Log
	return {
		v = PlayerLog.SCHEMA_VERSION,
		since = 0,
		sessions = {},
		old = { visits = 0, secs = 0, upTo = 0, levels = {}, clicks = {}, buys = {} },
	}
end

-- `name`, or OTHER once the table has as many names as it may.
local function slot(into: { [string]: any }, name: string): string
	if into[name] ~= nil then
		return name
	end
	local n = 0
	for _ in into do
		n += 1
	end
	return if n < MAX_NAMES then name else OTHER
end

local function addClicks(into: { [string]: number }, name: string, n: number)
	local k = slot(into, name)
	into[k] = (into[k] or 0) + n
end

local function addRides(into: { [string]: Rides }, name: string, r: Rides)
	local k = slot(into, name)
	local has = into[k] or { rides = 0, beaten = 0 }
	into[k] = { rides = has.rides + r.rides, beaten = has.beaten + r.beaten }
end

local function addBuy(into: { Buy }, b: Buy)
	table.insert(into, b)
	if #into > MAX_BUYS then
		table.remove(into, 1)
	end
end

-- Something happened, `t` seconds into the visit.
function PlayerLog.event(s: Session, t: number, text: string)
	local clean = PlayerLog.clean(text)
	if not clean then
		return
	end
	local last = s.events[#s.events]
	if last and last.text == clean then
		last.n += 1
		return
	end
	table.insert(s.events, { t = math.max(0, math.floor(t)), text = clean, n = 1 })
	if #s.events > PlayerLog.MAX_EVENTS then
		table.remove(s.events, FIRST_EVENTS + 1)
		s.skipped += 1
	end
end

function PlayerLog.click(s: Session, t: number, button: string)
	addClicks(s.clicks, button, 1)
	PlayerLog.event(s, t, `Clicked {button}`)
end

-- A ride is over. `text` is how it went.
function PlayerLog.ride(s: Session, t: number, level: string, beaten: boolean, text: string)
	addRides(s.levels, level, { rides = 1, beaten = if beaten then 1 else 0 })
	PlayerLog.event(s, t, text)
end

function PlayerLog.buy(s: Session, t: number, item: string, price: number, robux: boolean)
	addBuy(s.buys, { at = s.at + math.floor(t), item = item, price = price, robux = robux })
	PlayerLog.event(s, t, `Bought {item} for {price} {if robux then "Robux" else "shards"}`)
end

local function addAll(into: Totals | Old, from: { visits: number, secs: number, levels: { [string]: Rides }, clicks: { [string]: number }, buys: { Buy } })
	into.visits += from.visits
	into.secs += from.secs
	for name, r in from.levels do
		addRides(into.levels, name, r)
	end
	for name, n in from.clicks do
		addClicks(into.clicks, name, n)
	end
	for _, b in from.buys do
		addBuy(into.buys, b)
	end
end

local function asPart(s: Session)
	return { visits = 1, secs = s.secs, levels = s.levels, clicks = s.clicks, buys = s.buys }
end

-- Put a visit in the log, in place of the copy from earlier in that visit.
function PlayerLog.put(log: Log, s: Session)
	for i, other in log.sessions do
		if other.id == s.id then
			log.sessions[i] = s
			return
		end
	end
	if s.at < log.old.upTo then
		return -- so long ago that it has been added up already
	end
	if log.since == 0 or s.at < log.since then
		log.since = s.at
	end
	table.insert(log.sessions, s)
	table.sort(log.sessions, function(a: Session, b: Session): boolean
		return if a.at == b.at then a.id < b.id else a.at < b.at
	end)
	while #log.sessions > PlayerLog.KEEP do
		local first = table.remove(log.sessions, 1) :: Session
		addAll(log.old, asPart(first))
		log.old.upTo = math.max(log.old.upTo, first.at + 1)
	end
end

-- Everything ever, added up.
function PlayerLog.totals(log: Log): Totals
	local out: Totals = { visits = 0, secs = 0, levels = {}, clicks = {}, buys = {} }
	addAll(out, log.old)
	for _, s in log.sessions do
		addAll(out, asPart(s))
	end
	return out
end

-- Reading back what was saved ----------------------------------------------------------

local function count(value: unknown): number
	return if type(value) == "number" and value == value then math.clamp(math.floor(value), 0, 1e12) else 0
end

local function each(value: unknown): { [any]: any }
	return if type(value) == "table" then value :: any else {}
end

local function readClicks(value: unknown): { [string]: number }
	local out: { [string]: number } = {}
	for name, n in each(value) do
		if type(name) == "string" and count(n) > 0 then
			out[name] = count(n)
		end
	end
	return out
end

local function readLevels(value: unknown): { [string]: Rides }
	local out: { [string]: Rides } = {}
	for name, r in each(value) do
		if type(name) == "string" and type(r) == "table" then
			out[name] = { rides = count(r.rides), beaten = count(r.beaten) }
		end
	end
	return out
end

local function readBuys(value: unknown): { Buy }
	local out: { Buy } = {}
	for _, b in each(value) do
		if type(b) == "table" and type(b.item) == "string" then
			table.insert(out, { at = count(b.at), item = b.item, price = count(b.price), robux = b.robux == true })
		end
	end
	return out
end

local function readSession(value: unknown): Session?
	local t = each(value)
	if type(t.id) ~= "string" or count(t.at) == 0 then
		return nil
	end
	local s = PlayerLog.session(t.id, count(t.at), if type(t.build) == "string" then t.build else "")
	s.secs = count(t.secs)
	s.device = if type(t.device) == "string" then t.device else ""
	s.levels = readLevels(t.levels)
	s.clicks = readClicks(t.clicks)
	s.buys = readBuys(t.buys)
	s.skipped = count(t.skipped)
	for _, e in each(t.events) do
		if type(e) == "table" and type(e.text) == "string" then
			table.insert(s.events, { t = count(e.t), text = e.text, n = math.max(1, count(e.n)) })
		end
	end
	return s
end

-- Anything malformed is dropped.
function PlayerLog.read(value: unknown): Log
	local log = PlayerLog.new()
	local t = each(value)
	log.since = count(t.since)
	local old = each(t.old)
	log.old = {
		visits = count(old.visits),
		secs = count(old.secs),
		upTo = count(old.upTo),
		levels = readLevels(old.levels),
		clicks = readClicks(old.clicks),
		buys = readBuys(old.buys),
	}
	for _, value2 in each(t.sessions) do
		local s = readSession(value2)
		if s then
			table.insert(log.sessions, s)
		end
	end
	return log
end

return PlayerLog
