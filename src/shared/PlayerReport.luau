--!strict
-- What the owner's player lookup shows about a player, put into rows. Pure, so it can be
-- tested: server/LookupService gathers the parts and client/LookupUi draws the rows.

local Achievements = require("./Achievements")
local HudSkins = require("./HudSkins")
local Infinite = require("./Infinite")
local LevelRegistry = require("./LevelRegistry")
local PlayerLog = require("./PlayerLog")
local PlayerStats = require("./PlayerStats")
local ProfileData = require("./ProfileData")
local Progression = require("./Progression")
local ShardPacks = require("./ShardPacks")
local Vehicles = require("./Vehicles")
local WinAnims = require("./WinAnims")

-- `at` is a moment (os.time()), shown after the text in the reader's own time zone.
export type Row = { a: string, b: string?, at: number?, head: boolean? }
export type Visit = { at: number, now: boolean, line: string, rows: { Row } }

export type Report = {
	id: number,
	name: string,
	display: string,
	here: boolean, -- on this server right now
	overview: { Row },
	bought: { Row },
	clicks: { Row },
	levels: { Row },
	visits: { Visit }, -- newest first
}

export type Parts = {
	id: number,
	name: string,
	display: string,
	here: boolean,
	log: PlayerLog.Log, -- this visit included, if they are here
	profile: ProfileData.Profile?, -- nil: never saved
	created: number?, -- os.time() when the profile was first saved
	updated: number?, -- and last
	packs: { number }, -- shards in every pack ever bought
	purchasesRead: boolean, -- false: they couldn't be read just now
}

local PlayerReport = {}

local MAX_CLICKS = 80 -- rows

-- "45 sec", "12 min" or "3 h 05 min".
function PlayerReport.length(secs: number): string
	if secs < 60 then
		return `{math.floor(secs)} sec`
	elseif secs < 3600 then
		return `{secs // 60} min`
	end
	return string.format("%d h %02d min", secs // 3600, secs % 3600 // 60)
end

-- "3:07" or "1:02:09" into a visit.
local function clock(secs: number): string
	if secs >= 3600 then
		return string.format("%d:%02d:%02d", secs // 3600, secs % 3600 // 60, secs % 60)
	end
	return string.format("%d:%02d", secs // 60, secs % 60)
end

local function plural(n: number, word: string): string
	return if n == 1 then `1 {word}` else `{n} {word}s`
end

-- What a thing in the shop is called in the log (server/ShopService says it the same way).
function PlayerReport.itemName(paidKey: string): string
	local kind, id = string.match(paidKey, "^(%w+):(.+)$")
	if not kind or not id then
		return paidKey
	elseif kind == "ride" then
		local v = Vehicles.get(id)
		return `Ride: {if v then v.name else id}`
	elseif kind == "fx" then
		local a = WinAnims.get(id)
		return `Win animation: {if a then a.name else id}`
	end
	local s = HudSkins.get(id)
	return `GUI skin: {if s then s.name else id}`
end

local function packOf(shards: number): ShardPacks.Pack?
	for _, p in ShardPacks.LIST do
		if p.shards == shards then
			return p
		end
	end
	return nil
end

function PlayerReport.packItem(pack: ShardPacks.Pack): string
	return `Shard pack: {pack.name}`
end

local function overview(parts: Parts, totals: PlayerLog.Totals): { Row }
	local rows: { Row } = {}
	local function add(a: string, b: string?, at: number?)
		table.insert(rows, { a = a, b = b, at = at })
	end
	local log, p = parts.log, parts.profile
	local last = log.sessions[#log.sessions]
	local first = parts.created or (if log.since > 0 then log.since else nil)
	if first then
		add("First played", nil, first)
	end
	if parts.here then
		add("Last seen", "On this server right now")
	else
		local seen = math.max(if last then last.at + last.secs else 0, parts.updated or 0)
		if seen > 0 then
			add("Last seen", nil, seen)
		end
	end
	if totals.visits > 0 then
		add("Time played", `{PlayerReport.length(totals.secs)} in {plural(totals.visits, "visit")}`)
		add("Average visit", PlayerReport.length(totals.secs // totals.visits))
		if first and log.since - first > 3600 then
			add("Time, clicks and rides counted since", nil, log.since)
		end
	else
		add("Time played", "Not recorded yet, starts with their next visit")
	end
	if last and last.device ~= "" then
		add("Plays on", last.device)
	end
	if p then
		local level = Progression.levelOf(p.xp)
		local progress = ProfileData.progress(p)
		local stars = 0
		for _, n in p.stars do
			stars += n
		end
		add("Player level", `{level} ({p.xp} XP)`)
		add("Levels beaten", `{progress.levels} of {#LevelRegistry.ORDER - 1}{if progress.tutorialDone then "" else ", tutorial not finished"}`)
		add("Stars", tostring(stars))
		add("Infinite", if p.bestInfinite > 0 or p.infiniteRuns > 0 then `Best {p.bestInfinite} points, {plural(p.infiniteRuns, "run")}` else "Never rode it")
		local shards, robux = 0, 0
		for _, n in parts.packs do
			local pack = packOf(n)
			shards += n
			robux += if pack then pack.robux else 0
		end
		add("Robux spent", if not parts.purchasesRead then "Couldn't be read, try again" else `{robux} on {plural(#parts.packs, "shard pack")}`)
		local things = 0
		for _ in p.paid do
			things += 1
		end
		add("Shards spent", `{ProfileData.spent(p)} on {plural(things, "thing")}`)
		if parts.purchasesRead then
			add("Shards left", tostring(math.max(0, ProfileData.balance(p, shards))))
		end
		local ride = Vehicles.get(p.equipped)
		add("Rides", `{#p.owned} owned, on {if ride then ride.name else p.equipped} now`)
		add("Loot boxes opened", tostring(p.opened))
		add("Daily streak", plural(p.streak.count, "day"))
		add("Achievements", `{#p.achieved} of {#Achievements.LIST}`)
		add("Flips landed", `{p.stats.flips or 0}, {p.stats.perfects or 0} perfect landings`)
		add("Races won", tostring(p.stats.raceWins or 0))
	else
		add("Saved progress", "None")
	end
	return rows
end

local function bought(parts: Parts, totals: PlayerLog.Totals): { Row }
	local rows: { Row } = {}
	local p = parts.profile
	-- When things were bought is only in the log; that they were is in the saves.
	table.insert(rows, { a = "WITH ROBUX", head = true })
	if not parts.purchasesRead then
		table.insert(rows, { a = "Couldn't be read right now, try again" })
	elseif #parts.packs == 0 then
		table.insert(rows, { a = "Nothing yet" })
	end
	local times: { [string]: { number } } = {}
	for _, b in totals.buys do
		local list = times[b.item] or {}
		times[b.item] = list
		table.insert(list, b.at)
	end
	local packs: { Row } = {}
	for _, shards in parts.packs do
		local pack = packOf(shards)
		local item = if pack then PlayerReport.packItem(pack) else `{shards} shards`
		local list = times[item]
		table.insert(packs, { a = item, b = if pack then `{pack.robux} Robux` else nil, at = if list then table.remove(list) else nil })
	end
	local things: { Row } = {}
	local cost: { [Row]: number } = {}
	if p then
		for key, price in p.paid do
			local item = PlayerReport.itemName(key)
			local list = times[item]
			local row: Row = { a = item, b = `{price} shards`, at = if list then list[#list] else nil }
			cost[row] = price
			table.insert(things, row)
		end
	end
	local function newestFirst(a: Row, b: Row): boolean
		local x, y = a.at or 0, b.at or 0
		if x ~= y then
			return x > y
		elseif cost[a] ~= cost[b] then
			return (cost[a] or 0) > (cost[b] or 0)
		end
		return a.a < b.a
	end
	table.sort(packs, newestFirst)
	table.sort(things, newestFirst)
	table.move(packs, 1, #packs, #rows + 1, rows)
	table.insert(rows, { a = "WITH SHARDS", head = true })
	if #things == 0 then
		table.insert(rows, { a = "Nothing yet" })
	end
	table.move(things, 1, #things, #rows + 1, rows)
	if p then
		local free: { string } = {}
		local function look(kind: ProfileData.PaidKind, owned: { string })
			for _, id in owned do
				local key = ProfileData.paidKey(kind, id)
				if not p.paid[key] and not (kind == "ride" and id == Vehicles.STARTER_ID) then
					table.insert(free, PlayerReport.itemName(key))
				end
			end
		end
		look("ride", p.owned)
		look("fx", p.ownedFx)
		look("skin", p.ownedSkins)
		if #free > 0 then
			table.insert(rows, { a = "WON OR UNLOCKED", head = true })
			for _, item in free do
				table.insert(rows, { a = item })
			end
		end
	end
	return rows
end

local function clicks(totals: PlayerLog.Totals): { Row }
	local names: { string } = {}
	for name in totals.clicks do
		table.insert(names, name)
	end
	table.sort(names, function(a: string, b: string): boolean
		local x, y = totals.clicks[a], totals.clicks[b]
		return if x == y then a < b else x > y
	end)
	local rows: { Row } = {}
	for i = 1, math.min(#names, MAX_CLICKS) do
		table.insert(rows, { a = names[i], b = `{totals.clicks[names[i]]}x` })
	end
	if #rows == 0 then
		table.insert(rows, { a = "No clicks recorded yet" })
	end
	return rows
end

local function levels(parts: Parts, totals: PlayerLog.Totals): { Row }
	local rows: { Row } = {}
	local p = parts.profile
	local listed: { [string]: boolean } = {}
	local function add(name: string, id: string?)
		listed[name] = true
		local r = totals.levels[name]
		local words: { string } = {}
		if p and id then
			local stars = p.stars[id] or 0
			if stars > 0 then
				table.insert(words, plural(stars, "star"))
			elseif table.find(p.cleared, id) then
				table.insert(words, "Beaten")
			elseif r then
				table.insert(words, "Not beaten")
			end
		end
		if r then
			table.insert(words, plural(r.rides, "ride"))
			if r.beaten > 0 then
				table.insert(words, `beat it {r.beaten}x`)
			end
		end
		if #words > 0 then
			table.insert(rows, { a = name, b = table.concat(words, ", ") })
		end
	end
	for _, id in LevelRegistry.ORDER do
		add(PlayerStats.levelName(id), id)
	end
	add(PlayerStats.levelName(Infinite.ID))
	local rest: { string } = {}
	for name in totals.levels do
		if not listed[name] then
			table.insert(rest, name)
		end
	end
	table.sort(rest)
	for _, name in rest do
		add(name)
	end
	if #rows == 0 then
		table.insert(rows, { a = "No rides yet" })
	end
	return rows
end

local function visits(parts: Parts): { Visit }
	local out: { Visit } = {}
	local sessions = parts.log.sessions
	for i = #sessions, 1, -1 do
		local s = sessions[i]
		local rides, pressed = 0, 0
		for _, r in s.levels do
			rides += r.rides
		end
		for _, n in s.clicks do
			pressed += n
		end
		local words = { PlayerReport.length(s.secs), plural(rides, "ride"), plural(pressed, "click") }
		if #s.buys > 0 then
			table.insert(words, `{#s.buys} bought`)
		end
		if s.device ~= "" then
			table.insert(words, s.device)
		end
		table.insert(words, s.build)
		local rows: { Row } = {}
		for _, e in s.events do
			table.insert(rows, { a = `{clock(e.t)}  {e.text}`, b = if e.n > 1 then `{e.n}x` else nil })
		end
		if s.skipped > 0 then
			table.insert(rows, 1, { a = `{s.skipped} things in the middle of this long visit aren't listed` })
		end
		if #rows == 0 then
			table.insert(rows, { a = "Did nothing" })
		end
		table.insert(out, { at = s.at, now = parts.here and i == #sessions, line = table.concat(words, ", "), rows = rows })
	end
	return out
end

function PlayerReport.make(parts: Parts): Report
	local totals = PlayerLog.totals(parts.log)
	return {
		id = parts.id,
		name = parts.name,
		display = parts.display,
		here = parts.here,
		overview = overview(parts, totals),
		bought = bought(parts, totals),
		clicks = clicks(totals),
		levels = levels(parts, totals),
		visits = visits(parts),
	}
end

return PlayerReport
