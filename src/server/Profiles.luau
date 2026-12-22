--!strict
-- Player profile: which shards they've banked, which rides they own and which one is
-- equipped. Saved in a DataStore.
--
-- The shard balance is never stored as a number. It is worked out from what the
-- player has collected or bought (see Purchases) minus the price of what they own (plus any debug bonus). Saves
-- merge by union, so two servers writing at once can never lose a shard or a ride,
-- and nothing can be duplicated. A debug reset bumps `epoch`, which wins over older
-- data instead of merging with it.

local DataStoreService = game:GetService("DataStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Achievements = require(ReplicatedStorage.Shared.Achievements)
local LevelRegistry = require(ReplicatedStorage.Shared.LevelRegistry)
local Progression = require(ReplicatedStorage.Shared.Progression)
local Purchases = require("./Purchases")
local Stars = require(ReplicatedStorage.Shared.Stars)
local Vehicles = require(ReplicatedStorage.Shared.Vehicles)
local WinAnims = require(ReplicatedStorage.Shared.WinAnims)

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
	achieved: { string }, -- achievement ids unlocked
	stats: { [string]: number }, -- achievement counters (Achievements.STORED_STATS), only ever grow
	cleared: { string }, -- level ids finished at least once
	stars: { [string]: number }, -- levelId -> best star rating (1-3), only ever grows
}

-- What the client is told.
export type ProfileView = {
	shards: number,
	owned: { string },
	equipped: string,
	collected: { [string]: { number } },
	bestInfinite: number,
	xp: number,
	boxes: number, -- loot boxes ready to open
	ownedFx: { string },
	equippedFx: string,
	achieved: { string },
	stats: { [string]: number }, -- every achievement stat, stored and derived
	stars: { [string]: number }, -- best star rating per level
	levelCount: number,
	debug: boolean,
}

local SCHEMA_VERSION = 1
local STORE_NAME = "Profiles_v1"
local MAX_ATTEMPTS = 4
local MAX_BONUS = 100000
local MAX_SCORE = 1e9

local Profiles = {}

local store: DataStore? = nil
do
	local ok, result = pcall(function()
		return DataStoreService:GetDataStore(STORE_NAME)
	end)
	if ok then
		store = result
	else
		warn(`[Profiles] DataStore unavailable, profiles will not persist: {result}`)
	end
end

local profiles: { [Player]: Profile } = {}
local dirty: { [Player]: boolean } = {}
local saving: { [Player]: boolean } = {}
local pendingSaves = 0

local function newProfile(): Profile
	return {
		v = SCHEMA_VERSION,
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
		achieved = {},
		stats = {},
		cleared = {},
		stars = {},
	}
end

-- Rebuild a profile from stored data, keeping only what is valid today.
local function sanitize(value: unknown): Profile
	local p = newProfile()
	if typeof(value) ~= "table" then
		return p
	end
	local t = value :: any
	if typeof(t.epoch) == "number" then
		p.epoch = math.floor(t.epoch)
	end
	if typeof(t.bonus) == "number" then
		p.bonus = math.clamp(math.floor(t.bonus), 0, MAX_BONUS)
	end
	if typeof(t.xp) == "number" and t.xp == t.xp then
		p.xp = math.clamp(math.floor(t.xp), 0, MAX_SCORE)
	end
	if typeof(t.opened) == "number" and t.opened == t.opened then
		p.opened = math.clamp(math.floor(t.opened), 0, 10000)
	end
	if typeof(t.bestInfinite) == "number" and t.bestInfinite == t.bestInfinite then
		p.bestInfinite = math.clamp(math.floor(t.bestInfinite), 0, MAX_SCORE)
	end
	if typeof(t.infiniteShards) == "number" and t.infiniteShards == t.infiniteShards then
		p.infiniteShards = math.clamp(math.floor(t.infiniteShards), 0, MAX_SCORE)
	end
	if typeof(t.collected) == "table" then
		for levelId, list in t.collected do
			local level = typeof(levelId) == "string" and LevelRegistry.get(levelId)
			if level and typeof(list) == "table" then
				local count = #(level.def.shards or {})
				local clean = {}
				for _, i in list do
					if typeof(i) == "number" and i % 1 == 0 and i >= 1 and i <= count and not table.find(clean, i) then
						table.insert(clean, i)
					end
				end
				p.collected[levelId] = clean
			end
		end
	end
	if typeof(t.owned) == "table" then
		for _, id in t.owned do
			if typeof(id) == "string" and Vehicles.get(id) and not table.find(p.owned, id) then
				table.insert(p.owned, id)
			end
		end
	end
	if typeof(t.equipped) == "string" and table.find(p.owned, t.equipped) then
		p.equipped = t.equipped
	end
	if typeof(t.ownedFx) == "table" then
		for _, id in t.ownedFx do
			if typeof(id) == "string" and WinAnims.get(id) and not table.find(p.ownedFx, id) then
				table.insert(p.ownedFx, id)
			end
		end
	end
	if typeof(t.equippedFx) == "string" and table.find(p.ownedFx, t.equippedFx) then
		p.equippedFx = t.equippedFx
	end
	if typeof(t.achieved) == "table" then
		for _, id in t.achieved do
			if typeof(id) == "string" and Achievements.get(id) and not table.find(p.achieved, id) then
				table.insert(p.achieved, id)
			end
		end
	end
	if typeof(t.stats) == "table" then
		for _, name in Achievements.STORED_STATS do
			local n = t.stats[name]
			if typeof(n) == "number" and n == n then
				p.stats[name] = math.clamp(math.floor(n), 0, MAX_SCORE)
			end
		end
	end
	if typeof(t.cleared) == "table" then
		for _, id in t.cleared do
			if typeof(id) == "string" and LevelRegistry.get(id) and not table.find(p.cleared, id) then
				table.insert(p.cleared, id)
			end
		end
	end
	if typeof(t.stars) == "table" then
		for id, n in t.stars do
			if typeof(id) == "string" and LevelRegistry.get(id) and typeof(n) == "number" and n == n then
				local stars = math.clamp(math.floor(n), 0, Stars.MAX)
				if stars > 0 then
					p.stars[id] = stars
				end
			end
		end
	end
	return p
end

-- Combine stored and in-memory data: newer epoch wins outright, else union.
local function merge(stored: Profile, mine: Profile): Profile
	if mine.epoch > stored.epoch then
		return mine
	elseif stored.epoch > mine.epoch then
		return stored
	end
	local out = newProfile()
	out.epoch = mine.epoch
	out.bonus = math.max(stored.bonus, mine.bonus)
	out.bestInfinite = math.max(stored.bestInfinite, mine.bestInfinite)
	out.xp = math.max(stored.xp, mine.xp)
	out.infiniteShards = math.max(stored.infiniteShards, mine.infiniteShards)
	out.opened = math.max(stored.opened, mine.opened)
	out.equipped = mine.equipped
	out.equippedFx = mine.equippedFx
	for _, name in Achievements.STORED_STATS do
		local n = math.max(stored.stats[name] or 0, mine.stats[name] or 0)
		if n > 0 then
			out.stats[name] = n
		end
	end
	for _, src in { stored, mine } do
		for levelId, n in src.stars do
			out.stars[levelId] = math.max(out.stars[levelId] or 0, n)
		end
		for levelId, list in src.collected do
			local dst = out.collected[levelId] or {}
			out.collected[levelId] = dst
			for _, i in list do
				if not table.find(dst, i) then
					table.insert(dst, i)
				end
			end
		end
		for _, id in src.owned do
			if not table.find(out.owned, id) then
				table.insert(out.owned, id)
			end
		end
		for _, id in src.ownedFx do
			if not table.find(out.ownedFx, id) then
				table.insert(out.ownedFx, id)
			end
		end
		for _, id in src.achieved do
			if not table.find(out.achieved, id) then
				table.insert(out.achieved, id)
			end
		end
		for _, id in src.cleared do
			if not table.find(out.cleared, id) then
				table.insert(out.cleared, id)
			end
		end
	end
	return out
end

local function withRetries<T>(label: string, fn: () -> T): (boolean, T?)
	for attempt = 1, MAX_ATTEMPTS do
		local ok, result = pcall(fn)
		if ok then
			return true, result
		end
		warn(`[Profiles] {label} failed (attempt {attempt}): {result}`)
		if attempt < MAX_ATTEMPTS then
			task.wait(2 ^ attempt)
		end
	end
	return false, nil
end

local function key(player: Player): string
	return `profile_{player.UserId}`
end

-- Rides won from loot boxes (free) and shards won from them, worked out from how many
-- boxes have been opened.
local function boxWinnings(p: Profile, userId: number): ({ string }, number)
	local rides: { string } = {}
	local shards = 0
	for i = 1, p.opened do
		local r = Progression.reward(userId, i)
		if r.kind == "shards" then
			shards += r.amount
		elseif not table.find(rides, r.id) then
			table.insert(rides, r.id)
		end
	end
	return rides, shards
end

-- A ride you bought and then also won from a box is refunded (only bought rides cost).
function Profiles.balance(p: Profile, userId: number): number
	local won, boxShards = boxWinnings(p, userId)
	local total = p.bonus + boxShards + p.infiniteShards + Purchases.total(userId)
	for _, list in p.collected do
		total += #list
	end
	-- Star shards: each level pays the total for its best rating once.
	for _, n in p.stars do
		total += Stars.shardsFor(n)
	end
	for _, id in p.owned do
		local v = Vehicles.get(id)
		if v and not table.find(won, id) then
			total -= v.price
		end
	end
	for _, id in p.ownedFx do
		local a = WinAnims.get(id)
		if a then
			total -= a.price
		end
	end
	return total
end

function Profiles.boxesReady(p: Profile): number
	local level = Progression.levelOf(p.xp)
	return math.max(0, Progression.boxesEarned(level) - p.opened)
end

-- Add XP from a run. Returns (old level, new level).
function Profiles.addXp(player: Player, amount: number): (number, number)
	local p = profiles[player]
	if not p then
		return 1, 1
	end
	local before = Progression.levelOf(p.xp)
	p.xp = math.min(p.xp + math.max(0, math.floor(amount)), MAX_SCORE)
	local after = Progression.levelOf(p.xp)
	Profiles.save(player)
	return before, after
end

-- Open one loot box. Returns the reward, or nil if none are ready.
function Profiles.openBox(player: Player): Progression.Reward?
	local p = profiles[player]
	if not p or Profiles.boxesReady(p) <= 0 then
		return nil
	end
	p.opened += 1
	local r = Progression.reward(player.UserId, p.opened)
	if r.kind == "ride" and not table.find(p.owned, r.id) then
		table.insert(p.owned, r.id)
	end
	Profiles.save(player)
	return r
end

-- Yields. Loads (or creates) the player's profile.
function Profiles.load(player: Player): Profile
	local p = newProfile()
	local activeStore = store
	if activeStore then
		local ok, value = withRetries("load", function(): unknown
			return activeStore:GetAsync(key(player))
		end)
		if ok then
			p = sanitize(value)
		end
	end
	if player.Parent ~= nil then
		profiles[player] = p
	end
	return p
end

function Profiles.get(player: Player): Profile?
	return profiles[player]
end

-- Save in the background. Changes made while a save is running are saved right after.
function Profiles.save(player: Player)
	local p = profiles[player]
	local activeStore = store
	if not p or not activeStore then
		return
	end
	dirty[player] = true
	if saving[player] then
		return
	end
	saving[player] = true
	pendingSaves += 1
	task.spawn(function()
		while dirty[player] do
			dirty[player] = nil
			local current = profiles[player] or p
			withRetries("save", function()
				return activeStore:UpdateAsync(key(player), function(old: unknown): Profile
					return merge(sanitize(old), current)
				end)
			end)
		end
		saving[player] = nil
		pendingSaves -= 1
	end)
end

-- Bank shards picked up on a finished run. Returns how many were new.
function Profiles.bankShards(player: Player, levelId: string, indices: { number }): number
	local p = profiles[player]
	local level = LevelRegistry.get(levelId)
	if not p or not level then
		return 0
	end
	local count = #(level.def.shards or {})
	local list = p.collected[levelId] or {}
	p.collected[levelId] = list
	local gained = 0
	for _, i in indices do
		if i >= 1 and i <= count and not table.find(list, i) then
			table.insert(list, i)
			gained += 1
		end
	end
	if gained > 0 then
		Profiles.save(player)
	end
	return gained
end

-- Record a level's star rating. Returns the best rating before and after (only goes up).
function Profiles.submitStars(player: Player, levelId: string, stars: number): (number, number)
	local p = profiles[player]
	if not p or not LevelRegistry.get(levelId) then
		return 0, 0
	end
	local before = p.stars[levelId] or 0
	local after = math.max(before, math.clamp(math.floor(stars), 0, Stars.MAX))
	if after > before then
		p.stars[levelId] = after
		Profiles.save(player)
	end
	return before, after
end

-- Bank shards picked up on an infinite run (every run's shards count, finished or
-- not, since there is no finish). Returns how many were banked.
function Profiles.bankInfiniteShards(player: Player, count: number): number
	local p = profiles[player]
	if not p or count <= 0 then
		return 0
	end
	local n = math.min(math.floor(count), 1000)
	p.infiniteShards = math.min(p.infiniteShards + n, MAX_SCORE)
	Profiles.save(player)
	return n
end

-- Record an infinite mode score. Returns true if it beat the saved high score.
function Profiles.submitInfinite(player: Player, score: number): boolean
	local p = profiles[player]
	if not p or score <= p.bestInfinite then
		return false
	end
	p.bestInfinite = math.min(math.floor(score), MAX_SCORE)
	Profiles.save(player)
	return true
end

-- Returns (ok, reason).
function Profiles.buy(player: Player, vehicleId: string): (boolean, string?)
	local p = profiles[player]
	local v = Vehicles.get(vehicleId)
	if not p then
		return false, "Profile still loading"
	elseif not v then
		return false, "Unknown ride"
	elseif v.rarity == "Secret" then
		return false, "Unlocked by an achievement"
	elseif table.find(p.owned, vehicleId) then
		return false, "Already owned"
	elseif Profiles.balance(p, player.UserId) < v.price then
		return false, "Not enough shards"
	end
	table.insert(p.owned, vehicleId)
	p.equipped = vehicleId
	Profiles.save(player)
	return true, nil
end

-- Buy a win animation (and equip it). Returns (ok, reason).
function Profiles.buyFx(player: Player, id: string): (boolean, string?)
	local p = profiles[player]
	local a = WinAnims.get(id)
	if not p then
		return false, "Profile still loading"
	elseif not a then
		return false, "Unknown win animation"
	elseif table.find(p.ownedFx, id) then
		return false, "Already owned"
	elseif Profiles.balance(p, player.UserId) < a.price then
		return false, "Not enough shards"
	end
	table.insert(p.ownedFx, id)
	p.equippedFx = id
	Profiles.save(player)
	return true, nil
end

-- Equip an owned win animation, or "" for the plain one.
function Profiles.equipFx(player: Player, id: string): boolean
	local p = profiles[player]
	if not p or (id ~= "" and not table.find(p.ownedFx, id)) then
		return false
	end
	p.equippedFx = id
	Profiles.save(player)
	return true
end

function Profiles.debugUnlockAllFx(player: Player)
	local p = profiles[player]
	if not p then
		return
	end
	for _, a in WinAnims.LIST do
		if not table.find(p.ownedFx, a.id) then
			p.bonus = math.min(p.bonus + a.price, MAX_BONUS)
			table.insert(p.ownedFx, a.id)
		end
	end
	Profiles.save(player)
end

function Profiles.equip(player: Player, vehicleId: string): boolean
	local p = profiles[player]
	if not p or not table.find(p.owned, vehicleId) then
		return false
	end
	p.equipped = vehicleId
	Profiles.save(player)
	return true
end

-- Debug menu actions (the caller checks who may use them).
function Profiles.debugGrant(player: Player, amount: number)
	local p = profiles[player]
	if p then
		p.bonus = math.clamp(p.bonus + math.floor(amount), 0, MAX_BONUS)
		Profiles.save(player)
	end
end

function Profiles.debugUnlockAll(player: Player)
	local p = profiles[player]
	if not p then
		return
	end
	-- Grant exactly enough to cover everything, so the balance stays sensible.
	for _, v in Vehicles.LIST do
		if not table.find(p.owned, v.id) then
			p.bonus = math.min(p.bonus + v.price, MAX_BONUS)
			table.insert(p.owned, v.id)
		end
	end
	Profiles.save(player)
end

-- Forget banked shards and star ratings so every level's shards and stars can be won again.
function Profiles.debugResetShards(player: Player)
	local p = profiles[player]
	if not p then
		return
	end
	local won, boxShards = boxWinnings(p, player.UserId)
	local spent = 0
	for _, id in p.owned do
		local v = Vehicles.get(id)
		spent += if v and not table.find(won, id) then v.price else 0
	end
	for _, id in p.ownedFx do
		local a = WinAnims.get(id)
		spent += if a then a.price else 0
	end
	spent = math.max(0, spent - boxShards - Purchases.total(player.UserId))
	p.epoch += 1
	p.collected = {}
	p.stars = {}
	p.infiniteShards = 0
	p.bonus = math.min(MAX_BONUS, spent) -- keep owned rides paid for
	Profiles.save(player)
end

function Profiles.debugResetAll(player: Player)
	local p = profiles[player]
	if not p then
		return
	end
	local fresh = newProfile()
	fresh.epoch = p.epoch + 1
	profiles[player] = fresh
	Profiles.save(player)
end

-- Achievements ------------------------------------------------------------------

-- Every achievement stat: the stored counters plus ones worked out from the profile.
function Profiles.stats(p: Profile): Achievements.Stats
	local out: Achievements.Stats = table.clone(p.stats)
	out.cleared = #p.cleared
	out.infinite = p.bestInfinite
	out.level = (Progression.levelOf(p.xp))
	out.rides = #p.owned
	return out
end

-- Raise a stored counter to at least `value` (mode "max") or add `value` to it ("add").
-- Doesn't save; the caller saves when the run ends or something unlocks.
function Profiles.bumpStat(player: Player, name: Achievements.Stat, value: number, mode: "max" | "add")
	local p = profiles[player]
	if not p or value <= 0 or not table.find(Achievements.STORED_STATS, name) then
		return
	end
	local old = p.stats[name] or 0
	local new = if mode == "add" then old + math.floor(value) else math.max(old, math.floor(value))
	p.stats[name] = math.min(new, MAX_SCORE)
end

-- Remember that a level was finished. Returns true the first time.
function Profiles.markCleared(player: Player, levelId: string): boolean
	local p = profiles[player]
	if not p or not LevelRegistry.get(levelId) or table.find(p.cleared, levelId) then
		return false
	end
	table.insert(p.cleared, levelId)
	Profiles.save(player)
	return true
end

-- Unlock every achievement whose goal is now met, give any secret rides that come
-- with them, and save. Returns what was unlocked.
function Profiles.unlockMet(player: Player): { Achievements.Achievement }
	local p = profiles[player]
	if not p then
		return {}
	end
	local met = Achievements.newlyMet(Profiles.stats(p), p.achieved, #LevelRegistry.ORDER)
	for _, a in met do
		table.insert(p.achieved, a.id)
		local ride = a.reward
		if ride and Vehicles.get(ride) and not table.find(p.owned, ride) then
			table.insert(p.owned, ride)
		end
	end
	-- A new ride can complete a collection achievement in turn.
	if #met > 0 then
		for _, a in Profiles.unlockMet(player) do
			table.insert(met, a)
		end
		Profiles.save(player)
	end
	return met
end

-- Debug: unlock one achievement straight away (its stat jumps to the goal, so progress
-- bars agree). Returns it, or nil if unknown or already unlocked.
function Profiles.debugAchieve(player: Player, id: string): Achievements.Achievement?
	local p = profiles[player]
	local a = Achievements.get(id)
	if not p or not a or table.find(p.achieved, id) then
		return nil
	end
	if table.find(Achievements.STORED_STATS, a.stat) then
		Profiles.bumpStat(player, a.stat, Achievements.goalOf(a, #LevelRegistry.ORDER), "max")
	end
	table.insert(p.achieved, a.id)
	local ride = a.reward
	if ride and Vehicles.get(ride) and not table.find(p.owned, ride) then
		table.insert(p.owned, ride)
	end
	Profiles.save(player)
	return a
end

-- Debug: forget achievements, their counters, levels cleared and the secret rides they
-- gave (bumps the epoch so other servers' saves don't merge them back).
function Profiles.debugResetAchievements(player: Player)
	local p = profiles[player]
	if not p then
		return
	end
	for _, id in p.achieved do
		local a = Achievements.get(id)
		local ride = a and a.reward
		local i = ride and table.find(p.owned, ride)
		if i then
			table.remove(p.owned, i)
			if p.equipped == ride then
				p.equipped = Vehicles.STARTER_ID
			end
		end
	end
	p.epoch += 1
	p.achieved = {}
	p.stats = {}
	p.cleared = {}
	Profiles.save(player)
end

function Profiles.view(player: Player, isDebug: boolean): ProfileView?
	local p = profiles[player]
	if not p then
		return nil
	end
	return {
		-- Can dip below zero for a moment if the profile loads before the purchases do.
		shards = math.max(0, Profiles.balance(p, player.UserId)),
		owned = table.clone(p.owned),
		equipped = p.equipped,
		collected = p.collected,
		bestInfinite = p.bestInfinite,
		xp = p.xp,
		boxes = Profiles.boxesReady(p),
		ownedFx = table.clone(p.ownedFx),
		equippedFx = p.equippedFx,
		achieved = table.clone(p.achieved),
		stats = Profiles.stats(p),
		stars = table.clone(p.stars),
		levelCount = #LevelRegistry.ORDER,
		debug = isDebug,
	}
end

function Profiles.release(player: Player)
	Profiles.save(player)
	task.spawn(function()
		while saving[player] do
			task.wait(0.5)
		end
		profiles[player] = nil
	end)
end

game:BindToClose(function()
	local deadline = os.clock() + 25
	while pendingSaves > 0 and os.clock() < deadline do
		task.wait(0.1)
	end
end)

return Profiles
