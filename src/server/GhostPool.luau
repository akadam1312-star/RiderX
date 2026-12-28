--!strict
-- Recorded runs of real players, for races without enough riders (rules in
-- shared/GhostPick). Every finished run on a race map is offered here by RunManager; a
-- rider's fastest one is kept.
--
-- Each map has a few stored lists. A server reads one of them now and then and adds its own
-- riders' runs to one, a map at a time, so many servers never queue up for the same list.
-- Nothing here holds up a race: it takes what is in memory.

local DataStoreService = game:GetService("DataStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local GhostPick = require(ReplicatedStorage.Shared.GhostPick)
local LevelPrint = require(ReplicatedStorage.Shared.LevelPrint)
local LevelRegistry = require(ReplicatedStorage.Shared.LevelRegistry)
local ProfileData = require(ReplicatedStorage.Shared.ProfileData)

type Entry = GhostPick.Entry

type Map = {
	key: string, -- the level and the fingerprint of its road
	stored: { Entry }, -- as last read
	mine: { Entry }, -- ridden on this server
	unsaved: { Entry },
	readAt: number,
	reading: boolean,
}

local STORE_NAME = "RaceGhosts_v1"
local PARTS = 4 -- stored lists per map
local REFRESH = 300 -- seconds before a list is read again
local SAVE_EVERY = 20 -- seconds between saves, one map each
local MINE = 20 -- runs of this server's riders kept per map
local CLOSE_SECONDS = 20

local GhostPool = {}

local store: DataStore? = nil
do
	local ok, result = pcall(function()
		return DataStoreService:GetDataStore(STORE_NAME)
	end)
	if ok then
		store = result
	else
		warn(`[GhostPool] DataStore unavailable, only this server's runs are raced: {result}`)
	end
end

local rng = Random.new()
local maps: { [string]: Map } = {}
local saving = 0

local function mapFor(levelId: string): Map?
	local found = maps[levelId]
	if found then
		return found
	end
	local level = LevelRegistry.get(levelId)
	if not level then
		return nil
	end
	local map: Map = {
		key = `{levelId}_{LevelPrint.of(level.def)}`,
		stored = {},
		mine = {},
		unsaved = {},
		readAt = -math.huge,
		reading = false,
	}
	maps[levelId] = map
	return map
end

-- Yields. Runs a request once; false if it failed.
local function try(label: string, fn: () -> ()): boolean
	if not store then
		return false
	end
	local ok, err = pcall(fn)
	if not ok then
		if RunService:IsStudio() and ProfileData.isAccessDenied(err) then
			store = nil -- Studio without API access
		end
		warn(`[GhostPool] {label} failed: {err}`)
	end
	return ok
end

local function partKey(map: Map): string
	return `{map.key}_{rng:NextInteger(1, PARTS)}`
end

-- Yields. Read a map's ghosts if that hasn't been done for a while.
function GhostPool.fetch(levelId: string)
	local map = mapFor(levelId)
	if not map or map.reading or os.clock() - map.readAt < REFRESH then
		return
	end
	map.reading = true
	local first = rng:NextInteger(1, PARTS)
	for i = 0, PARTS - 1 do
		local list: { Entry } = {}
		local ok = try("load", function()
			local active = store :: DataStore
			list = GhostPick.sanitize(active:GetAsync(`{map.key}_{(first + i - 1) % PARTS + 1}`))
		end)
		if not ok then
			break
		end
		-- Lists fill up at their own pace, so when the game is young some are still empty.
		map.stored = GhostPick.join(map.stored, list)
		map.readAt = os.clock()
		if #map.stored >= 3 then
			break
		end
	end
	while #map.stored > GhostPick.KEEP * 2 do
		table.remove(map.stored, rng:NextInteger(1, #map.stored))
	end
	map.reading = false
end

-- Up to `count` ghosts to race on this level, from what has been read so far.
function GhostPool.choose(levelId: string, ticks: number?, count: number, skip: { [number]: boolean }): { Entry }
	local map = mapFor(levelId)
	return if map then GhostPick.choose(GhostPick.join(map.stored, map.mine), ticks, count, skip) else {}
end

-- A finished run.
function GhostPool.add(levelId: string, entry: Entry)
	local map = mapFor(levelId)
	if not map then
		return
	end
	for _, e in map.mine do
		if e.id == entry.id and e.ticks <= entry.ticks then
			return
		end
	end
	map.mine = GhostPick.trim(GhostPick.join(map.mine, { entry }), MINE)
	map.unsaved = GhostPick.join(map.unsaved, { entry })
end

-- Yields. Put a map's new runs in one of its stored lists.
local function save(map: Map)
	local new = map.unsaved
	map.unsaved = {}
	saving += 1
	local ok = try("save", function()
		local active = store :: DataStore
		active:UpdateAsync(partKey(map), function(old: unknown): any
			return GhostPick.trim(GhostPick.join(GhostPick.sanitize(old), new), GhostPick.KEEP)
		end)
	end)
	if not ok then
		map.unsaved = GhostPick.trim(GhostPick.join(map.unsaved, new), MINE)
	end
	saving -= 1
end

function GhostPool.start()
	task.spawn(function()
		while true do
			task.wait(SAVE_EVERY)
			local most: Map? = nil
			for _, map in maps do
				if #map.unsaved > 0 and (not most or #map.unsaved > #most.unsaved) then
					most = map
				end
			end
			if most and store then
				save(most)
			end
		end
	end)
	game:BindToClose(function()
		for _, map in maps do
			if #map.unsaved > 0 and store then
				task.spawn(save, map)
			end
		end
		local deadline = os.clock() + CLOSE_SECONDS
		while saving > 0 and os.clock() < deadline do
			task.wait(0.1)
		end
	end)
end

return GhostPool
