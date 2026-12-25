--!strict
-- Your duel record against each player you've duelled: times played, won and lost. Saved
-- in the profile (ProfileData.rivals) by the other player's user id. Pure, so it can be
-- tested.

export type Record = {
	name: string, -- their display name at the last duel
	played: number, -- can be more than won + lost: a duel nobody finishes has no winner
	won: number,
	lost: number,
	at: number, -- os.time() of the last duel
}

export type Records = { [string]: Record }

export type Result = "won" | "lost" | "none"

-- As sent to the client.
export type Row = { id: number, name: string, played: number, won: number, lost: number }

local Rivals = {}

Rivals.MAX = 100 -- the ones you haven't played for longest are dropped beyond this

local MAX_COUNT = 1e9

-- Drop the oldest records beyond the limit.
local function trim(records: Records)
	local ids: { string } = {}
	for id in records do
		table.insert(ids, id)
	end
	if #ids <= Rivals.MAX then
		return
	end
	table.sort(ids, function(a: string, b: string): boolean
		local x, y = records[a].at, records[b].at
		return if x == y then a < b else x > y
	end)
	for i = Rivals.MAX + 1, #ids do
		records[ids[i]] = nil
	end
end

function Rivals.get(records: Records, userId: number): Record?
	return records[tostring(userId)]
end

-- Count a duel that just ended.
function Rivals.add(records: Records, userId: number, name: string, result: Result, at: number)
	local key = tostring(userId)
	local old = records[key]
	records[key] = {
		name = name,
		played = (if old then old.played else 0) + 1,
		won = (if old then old.won else 0) + (if result == "won" then 1 else 0),
		lost = (if old then old.lost else 0) + (if result == "lost" then 1 else 0),
		at = at,
	}
	trim(records)
end

-- Two copies of the same player's records: counts only ever grow, so the higher one is right.
function Rivals.merge(a: Records, b: Records): Records
	local out: Records = {}
	for id, r in a do
		out[id] = table.clone(r)
	end
	for id, r in b do
		local o = out[id]
		out[id] = if o
			then {
				name = if r.at >= o.at then r.name else o.name,
				played = math.max(o.played, r.played),
				won = math.max(o.won, r.won),
				lost = math.max(o.lost, r.lost),
				at = math.max(o.at, r.at),
			}
			else table.clone(r)
	end
	trim(out)
	return out
end

local function count(value: unknown): number
	return if typeof(value) == "number" and value == value then math.clamp(math.floor(value), 0, MAX_COUNT) else 0
end

-- Stored data -> records, keeping only what is valid.
function Rivals.sanitize(value: unknown): Records
	local out: Records = {}
	if typeof(value) ~= "table" then
		return out
	end
	for id, r in value :: { [unknown]: any } do
		if typeof(id) == "string" and tonumber(id) and typeof(r) == "table" and count(r.played) > 0 then
			out[id] = {
				name = if typeof(r.name) == "string" then r.name else "?",
				played = count(r.played),
				won = count(r.won),
				lost = count(r.lost),
				at = if typeof(r.at) == "number" and r.at == r.at then r.at else 0,
			}
		end
	end
	trim(out)
	return out
end

-- Latest duel first.
function Rivals.rows(records: Records): { Row }
	local ids: { string } = {}
	for id in records do
		table.insert(ids, id)
	end
	table.sort(ids, function(a: string, b: string): boolean
		local x, y = records[a].at, records[b].at
		return if x == y then a < b else x > y
	end)
	local out: { Row } = {}
	for _, id in ids do
		local r = records[id]
		table.insert(out, { id = tonumber(id) :: number, name = r.name, played = r.played, won = r.won, lost = r.lost })
	end
	return out
end

-- The score between you and them, for one line of text.
function Rivals.score(r: Record): string
	return `You {r.won} - {r.lost} {r.name}`
end

-- What a friend's invite carries (Roblox hands it to the server when they join from it):
-- who sent it, and whether it's for a duel or just to ride on the same server.
function Rivals.inviteData(fromId: number, toDuel: boolean): string
	return `{if toDuel then "duel" else "ride"}:{fromId}`
end

-- Who sent the invite and whether it's for a duel, from that text. Anyone can write such a
-- link, so don't trust it with more than asking that player for a duel, or joining them if
-- they really are friends.
function Rivals.invitedBy(data: unknown): (number?, boolean)
	if typeof(data) ~= "string" then
		return nil, false
	end
	local kind, id = string.match(data, "^(%l+):(%d+)$")
	if not id or (kind ~= "duel" and kind ~= "ride") then
		return nil, false
	end
	return tonumber(id), kind == "duel"
end

return Rivals
