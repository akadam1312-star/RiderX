--!strict
-- The saved player profile and the rules for reading, merging and writing it. Kept
-- free of Roblox services so it can be tested; server/Profiles does the DataStore calls.
--
-- Saves merge by union (see `merge`), so two servers writing at once can never lose a
-- shard or a ride, and nothing can be duplicated. A debug reset bumps `epoch`, which
-- wins over older data instead of merging with it.
--
-- Adding a field: put it in the Profile type, `new`, `sanitize` and `merge`. Fields this
-- build doesn't know are carried through untouched by `toStored`, so an older server
-- (say, during a rolling update) never wipes a field a newer one saved.

local Achievements = require("./Achievements")
local EasterEggs = require("./EasterEggs")
local HudSkins = require("./HudSkins")
local LevelRegistry = require("./LevelRegistry")
local Settings = require("./Settings")
local Stars = require("./Stars")
local Vehicles = require("./Vehicles")
local WinAnims = require("./WinAnims")

export type Profile = {
	v: number,
	epoch: number,
	collected: { [string]: { number } }, -- levelId -> banked shard indices
	owned: { string }, -- vehicle ids (the starter is always owned)
	equipped: string,
	bonus: number, -- shards granted from the debug menu
	bestInfinite: number, -- infinite mode high score
	infiniteShards: number, -- shards banked from infinite runs (only ever grows)
	xp: number, -- total XP (sets the player level)
	opened: number, -- loot boxes opened; what each held is worked out from the box number
	ownedFx: { string }, -- win animations bought
	equippedFx: string, -- win animation that plays when you win ("" = plain)
	ownedSkins: { string }, -- GUI skins bought (shared/HudSkins)
	equippedSkin: string, -- "" = the classic look
	achieved: { string }, -- achievement ids unlocked
	stats: { [string]: number }, -- achievement counters (Achievements.STORED_STATS), only ever grow
	cleared: { string }, -- level ids finished at least once
	settings: { [string]: Settings.Value }, -- see shared/Settings; only non-default values
	stars: { [string]: number }, -- levelId -> best star rating (1-3), only ever grows
	eggs: { string }, -- menu secrets found (shared/EasterEggs)
}

local ProfileData = {}

ProfileData.SCHEMA_VERSION = 1
ProfileData.MAX_BONUS = 100000
ProfileData.MAX_SCORE = 1e9

local MAX_BONUS = ProfileData.MAX_BONUS
local MAX_SCORE = ProfileData.MAX_SCORE

function ProfileData.new(): Profile
	return {
		v = ProfileData.SCHEMA_VERSION,
		epoch = 0,
		collected = {},
		owned = { Vehicles.STARTER_ID },
		equipped = Vehicles.STARTER_ID,
		bonus = 0,
		bestInfinite = 0,
		infiniteShards = 0,
		xp = 0,
		opened = 0,
		ownedFx = {},
		equippedFx = "",
		ownedSkins = {},
		equippedSkin = "",
		achieved = {},
		stats = {},
		cleared = {},
		settings = {},
		stars = {},
		eggs = {},
	}
end

-- Top-level keys this build reads and writes; anything else is passed through.
local KNOWN: { [string]: boolean } = {}
for k in ProfileData.new() :: any do
	KNOWN[k] = true
end

local function count(value: unknown, limit: number): number?
	if typeof(value) == "number" and value == value then
		return math.clamp(math.floor(value), 0, limit)
	end
	return nil
end

local function idList(value: unknown, into: { string }, valid: (string) -> boolean)
	if typeof(value) ~= "table" then
		return
	end
	for _, id in value :: { unknown } do
		if typeof(id) == "string" and valid(id) and not table.find(into, id) then
			table.insert(into, id)
		end
	end
end

-- Rebuild a profile from stored data, keeping only what is valid today.
function ProfileData.sanitize(value: unknown): Profile
	local p = ProfileData.new()
	if typeof(value) ~= "table" then
		return p
	end
	local t = value :: any
	if typeof(t.epoch) == "number" and t.epoch == t.epoch then
		p.epoch = math.floor(t.epoch)
	end
	p.bonus = count(t.bonus, MAX_BONUS) or 0
	p.xp = count(t.xp, MAX_SCORE) or 0
	p.opened = count(t.opened, 10000) or 0
	p.bestInfinite = count(t.bestInfinite, MAX_SCORE) or 0
	p.infiniteShards = count(t.infiniteShards, MAX_SCORE) or 0
	if typeof(t.collected) == "table" then
		for levelId, list in t.collected do
			local level = typeof(levelId) == "string" and LevelRegistry.get(levelId)
			if level and typeof(list) == "table" then
				local n = #(level.def.shards or {})
				local clean = {}
				for _, i in list do
					if typeof(i) == "number" and i % 1 == 0 and i >= 1 and i <= n and not table.find(clean, i) then
						table.insert(clean, i)
					end
				end
				p.collected[levelId] = clean
			end
		end
	end
	idList(t.owned, p.owned, function(id)
		return Vehicles.get(id) ~= nil
	end)
	if typeof(t.equipped) == "string" and table.find(p.owned, t.equipped) then
		p.equipped = t.equipped
	end
	idList(t.ownedFx, p.ownedFx, function(id)
		return WinAnims.get(id) ~= nil
	end)
	if typeof(t.equippedFx) == "string" and table.find(p.ownedFx, t.equippedFx) then
		p.equippedFx = t.equippedFx
	end
	idList(t.ownedSkins, p.ownedSkins, function(id)
		return HudSkins.forSale(id) ~= nil
	end)
	if typeof(t.equippedSkin) == "string" and table.find(p.ownedSkins, t.equippedSkin) then
		p.equippedSkin = t.equippedSkin
	end
	idList(t.achieved, p.achieved, function(id)
		return Achievements.get(id) ~= nil
	end)
	if typeof(t.stats) == "table" then
		for _, name in Achievements.STORED_STATS do
			local n = count(t.stats[name], MAX_SCORE)
			if n and n > 0 then
				p.stats[name] = n
			end
		end
	end
	idList(t.cleared, p.cleared, function(id)
		return LevelRegistry.get(id) ~= nil
	end)
	idList(t.eggs, p.eggs, function(id)
		return EasterEggs.get(id) ~= nil
	end)
	p.settings = Settings.sanitize(t.settings)
	if typeof(t.stars) == "table" then
		for id, value in t.stars do
			local n = count(value, Stars.MAX)
			if typeof(id) == "string" and LevelRegistry.get(id) and n and n > 0 then
				p.stars[id] = n
			end
		end
	end
	return p
end

local function union(into: { string }, from: { string })
	for _, id in from do
		if not table.find(into, id) then
			table.insert(into, id)
		end
	end
end

-- Combine stored and in-memory data: newer epoch wins outright, else union.
-- `synced` says whether `mine` has ever been loaded from (or saved to) the store. A
-- profile that hasn't (its load failed) is only what this session earned, so it joins
-- the stored epoch instead of losing to it, and choices (equipped ride, settings) come
-- from the stored copy.
function ProfileData.merge(stored: Profile, mine: Profile, synced: boolean?): Profile
	if synced ~= false then
		if mine.epoch > stored.epoch then
			return mine
		elseif stored.epoch > mine.epoch then
			return stored
		end
	end
	local choices = if synced == false then stored else mine
	local out = ProfileData.new()
	out.epoch = math.max(stored.epoch, mine.epoch)
	out.bonus = math.max(stored.bonus, mine.bonus)
	out.bestInfinite = math.max(stored.bestInfinite, mine.bestInfinite)
	out.xp = math.max(stored.xp, mine.xp)
	out.infiniteShards = math.max(stored.infiniteShards, mine.infiniteShards)
	out.opened = math.max(stored.opened, mine.opened)
	for _, name in Achievements.STORED_STATS do
		local n = math.max(stored.stats[name] or 0, mine.stats[name] or 0)
		if n > 0 then
			out.stats[name] = n
		end
	end
	for _, src in { stored, mine } do
		for levelId, list in src.collected do
			local dst = out.collected[levelId] or {}
			out.collected[levelId] = dst
			for _, i in list do
				if not table.find(dst, i) then
					table.insert(dst, i)
				end
			end
		end
		union(out.owned, src.owned)
		union(out.ownedFx, src.ownedFx)
		union(out.ownedSkins, src.ownedSkins)
		union(out.achieved, src.achieved)
		union(out.cleared, src.cleared)
		union(out.eggs, src.eggs)
		for levelId, n in src.stars do
			out.stars[levelId] = math.max(out.stars[levelId] or 0, n)
		end
	end
	out.equipped = if table.find(out.owned, choices.equipped) then choices.equipped else mine.equipped
	out.equippedFx = if choices.equippedFx == "" or table.find(out.ownedFx, choices.equippedFx)
		then choices.equippedFx
		else mine.equippedFx
	out.equippedSkin = if choices.equippedSkin == "" or table.find(out.ownedSkins, choices.equippedSkin)
		then choices.equippedSkin
		else mine.equippedSkin
	out.settings = table.clone(choices.settings)
	return out
end

-- The table to write: the profile plus any top-level fields from `old` (what was stored)
-- that this build doesn't know about.
function ProfileData.toStored(p: Profile, old: unknown): { [string]: any }
	local out: { [string]: any } = table.clone(p) :: any
	if typeof(old) == "table" then
		for k, v in old :: { [any]: any } do
			if typeof(k) == "string" and not KNOWN[k] then
				out[k] = v
			end
		end
	end
	return out
end

-- True when a DataStore error means saving can't work at all here (Studio without API
-- access, or a place that was never published), so retrying is pointless.
function ProfileData.isAccessDenied(err: unknown): boolean
	local s = tostring(err)
	return string.find(s, "StudioAccessToApisNotAllowed", 1, true) ~= nil
		or string.find(s, "publish this place", 1, true) ~= nil
		or string.find(s, "HTTP 403", 1, true) ~= nil
end

return ProfileData
