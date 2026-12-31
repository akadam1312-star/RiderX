--!strict
-- The owner's player lookup: a visit saved twice counts once, long visits and many visits
-- stay small, junk is dropped, and the report adds it all up.

local PlayerLog = require("../src/shared/PlayerLog")
local PlayerReport = require("../src/shared/PlayerReport")
local ProfileData = require("../src/shared/ProfileData")
local ShardPacks = require("../src/shared/ShardPacks")
local Vehicles = require("../src/shared/Vehicles")

print("PlayerLog")

local function ok(name: string, cond: boolean)
	if not cond then
		error(`FAILED: {name}`, 0)
	end
	print(`  ok  {name}`)
end

local function visit(i: number): PlayerLog.Session
	local s = PlayerLog.session(`v{i}`, 1000 * i, "v1.88")
	s.secs = 60
	PlayerLog.click(s, 1, "PLAY")
	PlayerLog.click(s, 2, "PLAY")
	PlayerLog.ride(s, 9, "Level 01: X", i % 2 == 0, "Crashed")
	PlayerLog.buy(s, 10, "Ride: X", 5, false)
	return s
end

do
	local s = visit(1)
	ok("the same thing in a row is one line", #s.events == 3 and s.events[1].n == 2 and s.clicks.PLAY == 2)
	for i = 1, 500 do
		PlayerLog.event(s, 10 + i, `thing {i}`)
	end
	ok("a long visit keeps its start and its end", #s.events == PlayerLog.MAX_EVENTS and s.events[1].text == "Clicked PLAY" and s.events[#s.events].text == "thing 500" and s.skipped == 503 - PlayerLog.MAX_EVENTS)
	for i = 1, 500 do
		PlayerLog.click(s, 600, `button {i}`)
	end
	local names, pressed = 0, 0
	for _, n in s.clicks do
		names += 1
		pressed += n
	end
	ok("made-up buttons can't fill it, and all are counted", names <= 121 and pressed == 502)
end

do
	ok("broken UTF-8 is refused", PlayerLog.clean("a\255b") == nil and PlayerLog.clean(4) == nil and PlayerLog.clean(" \n ") == nil)
	ok("long text is cut between letters", PlayerLog.clean(string.rep("é", 200), 10) == string.rep("é", 10))
	ok("short text stays", PlayerLog.clean(" Buy \n 60 ") == "Buy 60")
end

do
	local log = PlayerLog.new()
	for i = 1, 40 do
		PlayerLog.put(log, visit(i))
		PlayerLog.put(log, visit(i)) -- saved again
		log = PlayerLog.read(log) -- by another server
	end
	local t = PlayerLog.totals(log)
	ok("old visits are added up", #log.sessions == PlayerLog.KEEP and log.old.visits == 40 - PlayerLog.KEEP)
	ok("nothing counts double", t.visits == 40 and t.secs == 2400 and t.clicks.PLAY == 80 and t.levels["Level 01: X"].rides == 40 and t.levels["Level 01: X"].beaten == 20 and #t.buys == 40)
	PlayerLog.put(log, visit(3))
	ok("nor when a visit comes back after it was added up", PlayerLog.totals(log).visits == 40)
	ok("the first visit is remembered", log.since == 1000)
	local junk = PlayerLog.read({ sessions = { 4, { id = 3 }, { id = "x", at = 5, clicks = { a = "b" }, events = { 1, { t = 0 / 0, text = "hi" } } } }, old = "no" })
	ok("junk is dropped", #junk.sessions == 1 and next(junk.sessions[1].clicks) == nil and #junk.sessions[1].events == 1)
	ok("nothing saved reads as empty", PlayerLog.totals(PlayerLog.read(nil)).visits == 0)
end

do
	ok("lengths", PlayerReport.length(45) == "45 sec" and PlayerReport.length(725) == "12 min" and PlayerReport.length(3905) == "1 h 05 min")
	local ride: Vehicles.Vehicle
	for _, v in Vehicles.LIST do
		if v.price > 0 then
			ride = v
			break
		end
	end
	local pack = ShardPacks.LIST[2]
	local p = ProfileData.new()
	table.insert(p.owned, ride.id)
	p.paid[ProfileData.paidKey("ride", ride.id)] = 7
	p.cleared = { "tutorial", "level01" }
	local log = PlayerLog.new()
	local parts: PlayerReport.Parts = {
		id = 1, name = "a", display = "A", here = false, log = log, profile = p,
		created = 500, updated = 900, packs = { pack.shards, pack.shards }, purchasesRead = true,
	}
	local function text(rows: { PlayerReport.Row }): string
		local out = {}
		for _, r in rows do
			table.insert(out, `{r.a}|{r.b or ""}|{r.at or ""}`)
		end
		return table.concat(out, "\n")
	end
	local function has(rows: { PlayerReport.Row }, s: string): boolean
		return string.find(text(rows), s, 1, true) ~= nil
	end
	local r = PlayerReport.make(parts)
	ok("someone from before the log: what the saves know", has(r.overview, "First played||500") and has(r.overview, "Not recorded yet") and has(r.overview, `Robux spent|{2 * pack.robux} on 2 shard packs`) and has(r.levels, "Beaten") and has(r.clicks, "No clicks"))
	ok("purchases without a date", has(r.bought, `Ride: {ride.name}|7 shards|\n`) or string.sub(text(r.bought), -10) == "|7 shards|")
	local s = PlayerLog.session("now", 100000, "v1.88")
	s.secs = 600
	PlayerLog.buy(s, 5, `Ride: {ride.name}`, 7, false)
	PlayerLog.buy(s, 8, PlayerReport.packItem(pack), pack.robux, true)
	PlayerLog.put(log, s)
	r = PlayerReport.make(parts)
	ok("with a date", has(r.bought, `Ride: {ride.name}|7 shards|100005`) and has(r.bought, `|{pack.robux} Robux|100008\n`) and has(r.bought, `|{pack.robux} Robux|\n`))
	ok("time and visits", has(r.overview, "Time played|10 min in 1 visit") and #r.visits == 1 and has(r.overview, "Last seen||100600") and has(r.overview, "counted since||100000"))
	parts.profile, parts.purchasesRead = nil, false
	ok("no save at all still works", has(PlayerReport.make(parts).overview, "Saved progress|None"))
end
