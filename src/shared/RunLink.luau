--!strict
-- A link to race someone's recorded run, also when they're offline. The link itself only
-- carries whose run and on which course; the run is in the data store (server/RunLinks).
-- Pure.

local Config = require("./Config")
local GhostPick = require("./GhostPick")
local GhostRun = require("./GhostRun")
local Infinite = require("./Infinite")

-- As saved: the best run of one rider on one course.
export type Record = {
	id: number, -- user id
	name: string,
	vehicle: string,
	levelId: string,
	print: string, -- shared/LevelPrint of the road
	score: number, -- infinite: points
	ticks: number, -- levels: finish time
	seed: number?, -- infinite: what the road is built from
	pages: { number }?,
	at: number,
	run: GhostRun.Run,
}

-- What the client gets to race it.
export type Offer = {
	name: string,
	vehicle: string,
	levelId: string,
	score: number,
	ticks: number,
	seed: number?,
	run: GhostRun.Run,
}

local RunLink = {}

RunLink.SECONDS = 30 * 24 * 60 * 60 -- how long a link works
RunLink.MIN_SCORE = 5 -- an infinite run below this isn't worth saving

function RunLink.key(userId: number, levelId: string): string
	return `{userId}_{levelId}`
end

-- What the link carries. Roblox allows 200 bytes and anyone can write one, so it only ever
-- points at a run.
function RunLink.data(userId: number, levelId: string): string
	return `run:{userId}:{levelId}`
end

function RunLink.parse(data: unknown): (number?, string?)
	if typeof(data) ~= "string" or #data > 100 then
		return nil, nil
	end
	local id, levelId = string.match(data, "^run:(%d+):(%w+)$")
	local n = tonumber(id)
	if not n or n > 2 ^ 53 then
		return nil, nil
	end
	return n, levelId
end

function RunLink.isRecord(value: unknown): boolean
	if typeof(value) ~= "table" then
		return false
	end
	local v = value :: any
	if
		typeof(v.levelId) ~= "string"
		or typeof(v.print) ~= "string"
		or typeof(v.score) ~= "number"
		or #GhostPick.sanitize({ v }) == 0
	then
		return false
	end
	if v.levelId ~= Infinite.ID then
		return true
	end
	if not Infinite.isSeed(v.seed) or typeof(v.pages) ~= "table" then
		return false
	end
	for _, page in v.pages do
		if typeof(page) ~= "number" then
			return false
		end
	end
	return true
end

-- Should `new` take the place of `old`? A run on a road that has changed since is no use.
function RunLink.isBetter(new: Record, old: Record): boolean
	if new.levelId == Infinite.ID then
		return new.score > old.score
	end
	return new.print ~= old.print or new.ticks < old.ticks
end

function RunLink.timeText(ticks: number): string
	local seconds = ticks / Config.TICK_RATE
	local minutes = math.floor(seconds / 60)
	return if minutes > 0
		then string.format("%d:%05.2f", minutes, seconds - minutes * 60)
		else string.format("%.2f s", seconds)
end

-- What there is to beat, for one line of text.
function RunLink.goal(levelId: string, score: number, ticks: number): string
	return if levelId == Infinite.ID then `{score} points` else RunLink.timeText(ticks)
end

-- How your run went against theirs, and whether you won.
function RunLink.verdict(offer: Offer, score: number, ticks: number?): (string, boolean)
	if offer.levelId == Infinite.ID then
		if score > offer.score then
			return `You beat {offer.name}'s {offer.score} points`, true
		end
		return `{offer.score + 1 - score} more to beat {offer.name}`, false
	end
	local gap = (ticks or math.huge) - offer.ticks
	if gap < 0 then
		return `You beat {offer.name} by {string.format("%.2f", -gap / Config.TICK_RATE)} s`, true
	end
	return `{offer.name} was {string.format("%.2f", gap / Config.TICK_RATE)} s faster`, false
end

return RunLink
