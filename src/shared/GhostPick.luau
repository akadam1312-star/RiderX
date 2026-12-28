--!strict
-- The recorded runs that fill up races: which ones are kept for a level, and which ones you
-- get to race. Pure; server/GhostPool saves them and server/RaceService rides them.

local GhostRun = require("./GhostRun")

export type Entry = {
	id: number, -- user id of who rode it
	name: string,
	vehicle: string,
	ticks: number, -- finish time
	at: number, -- os.time() of the run
	run: GhostRun.Run,
}

local GhostPick = {}

GhostPick.KEEP = 10 -- runs per stored list

-- How fast the ghosts are next to you: one a little faster, one close behind, one to beat.
local NEAR = { 0.96, 1.05, 1.18 }
-- For someone who hasn't finished the level: next to the middle of what there is.
local NEW = { 1.1, 1.3, 1.6 }

local function isEntry(value: unknown): boolean
	if typeof(value) ~= "table" then
		return false
	end
	local v = value :: any
	return typeof(v.id) == "number"
		and typeof(v.name) == "string"
		and typeof(v.vehicle) == "string"
		and typeof(v.ticks) == "number"
		and v.ticks > 0
		and typeof(v.at) == "number"
		and GhostRun.isValid(v.run)
end

-- Stored data -> the entries in it that are good.
function GhostPick.sanitize(value: unknown): { Entry }
	local out: { Entry } = {}
	if typeof(value) == "table" then
		for _, v in value :: { [unknown]: unknown } do
			if isEntry(v) then
				table.insert(out, v :: any)
			end
		end
	end
	return out
end

-- Both lists as one, fastest first, with only the fastest run of each rider.
function GhostPick.join(a: { Entry }, b: { Entry }): { Entry }
	local best: { [number]: Entry } = {}
	for _, list in { a, b } do
		for _, e in list do
			local old = best[e.id]
			if not old or e.ticks < old.ticks then
				best[e.id] = e
			end
		end
	end
	local out: { Entry } = {}
	for _, e in best do
		table.insert(out, e)
	end
	table.sort(out, function(x: Entry, y: Entry): boolean
		return if x.ticks == y.ticks then x.id < y.id else x.ticks < y.ticks
	end)
	return out
end

-- Cut a sorted list down to `keep`, dropping whichever run is most like the ones around it,
-- so there stays someone to race for slow and fast riders alike. Of two alike, the older goes.
function GhostPick.trim(list: { Entry }, keep: number): { Entry }
	local out = table.clone(list)
	while #out > keep do
		local worst, least = 1, math.huge
		for i = 1, #out - 1 do
			local gap = out[i + 1].ticks / out[i].ticks
			if gap < least then
				least = gap
				worst = if out[i].at <= out[i + 1].at then i else i + 1
			end
		end
		table.remove(out, worst)
	end
	return out
end

-- Up to `count` runs to race. `ticks` is the rider's own best time (nil if none yet), and
-- `skip` the riders who are in the race themselves.
function GhostPick.choose(list: { Entry }, ticks: number?, count: number, skip: { [number]: boolean }): { Entry }
	local left: { Entry } = {}
	for _, e in list do
		if not skip[e.id] then
			table.insert(left, e)
		end
	end
	table.sort(left, function(x: Entry, y: Entry): boolean
		return x.ticks < y.ticks
	end)
	if #left == 0 then
		return {}
	end
	local target = ticks or left[(#left + 1) // 2].ticks
	local pace = if ticks then NEAR else NEW
	local out: { Entry } = {}
	for i = 1, math.min(count, #left) do
		local want = math.log(target * pace[(i - 1) % #pace + 1])
		local at, off = 1, math.huge
		for j, e in left do
			local d = math.abs(math.log(e.ticks) - want)
			if d < off then
				at, off = j, d
			end
		end
		table.insert(out, table.remove(left, at) :: Entry)
	end
	return out
end

return GhostPick
