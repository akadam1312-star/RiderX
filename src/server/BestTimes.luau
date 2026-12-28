--!strict
-- Personal best time and ghost per player per level.
-- The in-memory cache is updated at once; saving happens in the background with
-- retries, and UpdateAsync keeps whichever record is faster, so concurrent
-- servers can never overwrite a better time with a worse one.

local DataStoreService = game:GetService("DataStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local DailyLevels = require(ReplicatedStorage.Shared.DailyLevels)
local Ghost = require(ReplicatedStorage.Shared.Ghost)
local ProfileData = require(ReplicatedStorage.Shared.ProfileData)
local Types = require(ReplicatedStorage.Shared.Types)

export type Record = {
	v: number,
	ticks: number,
	score: number,
	ghost: Types.GhostData,
}

local SCHEMA_VERSION = 1
local STORE_NAME = "PersonalBests_v1"
local MAX_ATTEMPTS = 4
local IN_STUDIO = RunService:IsStudio()

local BestTimes = {}

local store: DataStore? = nil
do
	local ok, result = pcall(function()
		return DataStoreService:GetDataStore(STORE_NAME)
	end)
	if ok then
		store = result
	else
		warn(`[BestTimes] DataStore unavailable, bests will not persist: {result}`)
	end
end

local cache: { [Player]: { [string]: Record } } = {}
local pendingSaves = 0
local accessDenied = false -- Studio without API access: don't wait on retries

-- When a level is rebuilt its old times and ghosts are for a road that isn't there any more:
-- raise its number here and everyone starts afresh on it. The old records stay in the store.
-- Stars and shards aren't touched by this.
local LAYOUT: { [string]: number } = {}
for n = 6, 30 do
	if n ~= 14 and n ~= 26 then -- rebuilt in v1.64
		LAYOUT[string.format("level%02d", n)] = 2
	end
end

local function key(player: Player, levelId: string): string
	local layout = LAYOUT[levelId]
	return if layout then `{levelId}v{layout}_{player.UserId}` else `{levelId}_{player.UserId}`
end

local function isRecord(value: unknown): boolean
	if typeof(value) ~= "table" then
		return false
	end
	local t = value :: any
	return typeof(t.ticks) == "number" and t.ticks > 0 and typeof(t.score) == "number" and Ghost.isValid(t.ghost)
end

local function withRetries<T>(label: string, fn: () -> T): (boolean, T?)
	for attempt = 1, MAX_ATTEMPTS do
		if accessDenied then
			return false, nil
		end
		local ok, result = pcall(fn)
		if ok then
			return true, result
		end
		-- Only Studio can lack access for good. A live server that gets such an error
		-- keeps trying, or it would stop saving for everyone until it shut down.
		if IN_STUDIO and ProfileData.isAccessDenied(result) then
			accessDenied = true
			warn(`[BestTimes] {label} failed, bests won't save here: {result}`)
			return false, nil
		end
		warn(`[BestTimes] {label} failed (attempt {attempt}): {result}`)
		if attempt < MAX_ATTEMPTS then
			task.wait(2 ^ attempt)
		end
	end
	return false, nil
end

-- Yields. Loads the stored best into the cache and returns it.
function BestTimes.load(player: Player, levelId: string): Record?
	local playerCache = cache[player]
	if not playerCache then
		playerCache = {}
		cache[player] = playerCache
	end
	local activeStore = store
	if not activeStore or DailyLevels.parse(levelId) then
		return playerCache[levelId]
	end
	local ok, value = withRetries("load", function(): unknown
		return activeStore:GetAsync(key(player, levelId))
	end)
	if ok and isRecord(value) and player.Parent ~= nil then
		local record = value :: Record
		local current = playerCache[levelId]
		if not current or record.ticks < current.ticks then
			playerCache[levelId] = record
		end
	end
	return playerCache[levelId]
end

function BestTimes.get(player: Player, levelId: string): Record?
	local playerCache = cache[player]
	return if playerCache then playerCache[levelId] else nil
end

-- Returns true if this is a new personal best. Saves in the background.
function BestTimes.submit(player: Player, levelId: string, ticks: number, score: number, ghost: Types.GhostData): boolean
	local playerCache = cache[player]
	if not playerCache then
		playerCache = {}
		cache[player] = playerCache
	end
	local current = playerCache[levelId]
	if current and current.ticks <= ticks then
		return false
	end
	local record: Record = { v = SCHEMA_VERSION, ticks = ticks, score = score, ghost = ghost }
	playerCache[levelId] = record

	-- Daily levels are gone tomorrow, so their bests only last while you're here.
	local activeStore = store
	if activeStore and not DailyLevels.parse(levelId) then
		local k = key(player, levelId)
		pendingSaves += 1
		task.spawn(function()
			withRetries("save", function()
				return activeStore:UpdateAsync(k, function(old: unknown): Record?
					if isRecord(old) and (old :: Record).ticks <= record.ticks then
						return nil -- stored time is already as good; keep it
					end
					return record
				end)
			end)
			pendingSaves -= 1
		end)
	end
	return true
end

function BestTimes.forget(player: Player)
	cache[player] = nil
end

game:BindToClose(function()
	local deadline = os.clock() + 25
	while pendingSaves > 0 and os.clock() < deadline do
		task.wait(0.1)
	end
end)

return BestTimes
