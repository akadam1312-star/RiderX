--!strict
-- Player profile: shards banked, rides and win animations owned, XP, loot boxes,
-- achievements, levels cleared and settings. Saved in a DataStore so it follows the
-- player between sessions and servers. What a profile holds and how two copies merge
-- is in shared/ProfileData.
--
-- The shard balance is never stored as a number. It is worked out from what the
-- player has collected or bought (see Purchases) minus what they paid for what they own
-- (see ProfileData.balance).
--
-- When it saves: soon after anything changes (in the background, and at most every
-- SAVE_EVERY seconds, so nobody can use up the save allowance all servers share), on an
-- autosave every minute for anything not yet written, when the player leaves, and for
-- everyone still in the server when it shuts down (BindToClose).

local DataStoreService = game:GetService("DataStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Achievements = require(ReplicatedStorage.Shared.Achievements)
local Challenges = require(ReplicatedStorage.Shared.Challenges)
local EasterEggs = require(ReplicatedStorage.Shared.EasterEggs)
local HudSkins = require(ReplicatedStorage.Shared.HudSkins)
local DailyLevels = require(ReplicatedStorage.Shared.DailyLevels)
local InfiniteOffer = require(ReplicatedStorage.Shared.InfiniteOffer)
local Inventory = require(ReplicatedStorage.Shared.Inventory)
local Leaderboard = require(ReplicatedStorage.Shared.Leaderboard)
local Leaderboards = require("./Leaderboards")
local LevelRegistry = require(ReplicatedStorage.Shared.LevelRegistry)
local ProfileData = require(ReplicatedStorage.Shared.ProfileData)
local Progression = require(ReplicatedStorage.Shared.Progression)
local Purchases = require("./Purchases")
local Rivals = require(ReplicatedStorage.Shared.Rivals)
local ScoreLines = require(ReplicatedStorage.Shared.ScoreLines)
local Settings = require(ReplicatedStorage.Shared.Settings)
local Stars = require(ReplicatedStorage.Shared.Stars)
local Streak = require(ReplicatedStorage.Shared.Streak)
local Unlocks = require(ReplicatedStorage.Shared.Unlocks)
local Vehicles = require(ReplicatedStorage.Shared.Vehicles)
local Weekly = require(ReplicatedStorage.Shared.Weekly)
local WinAnims = require(ReplicatedStorage.Shared.WinAnims)

export type Profile = ProfileData.Profile

-- What the client is told.
export type ProfileView = {
	shards: number,
	owned: { string },
	equipped: string,
	collected: { [string]: { number } },
	bestInfinite: number,
	recentInfinite: { number },
	infiniteOffer: InfiniteOffer.State,
	firstRide: boolean, -- due the PICK YOUR FIRST RIDE card
	xp: number,
	boxes: number, -- loot boxes ready to open
	ownedFx: { string },
	equippedFx: string,
	ownedSkins: { string },
	equippedSkin: string,
	achieved: { string },
	stats: { [string]: number }, -- every achievement stat, stored and derived
	settings: { [string]: Settings.Value }, -- every setting, defaults filled in
	stars: { [string]: number }, -- best star rating per level
	dailyStars: { [string]: number }, -- best stars on the latest daily levels
	weekly: { id: string, best: number }, -- this week's race and your best score in it
	streak: Streak.State,
	nextLevel: string?, -- the first one they haven't beaten
	challenges: Challenges.Progress,
	levelCount: number,
	tutorialDone: boolean, -- finished the tutorial at least once
	levelsDone: number, -- levels finished, not counting the tutorial
	unlocked: { string }, -- menu features (shared/Unlocks)
	saving: boolean, -- false when progress can't be saved here (see Profiles.problem)
	debug: boolean,
}

local STORE_NAME = "Profiles_v1"
local MAX_ATTEMPTS = 4
local IN_STUDIO = RunService:IsStudio()
local SETTLE_SECONDS = 0.5 -- wait this long after a change, so everything a run's end changes is one write
local SAVE_EVERY = 6 -- seconds between two writes of the same profile
local LEAVE_TRIES = 4 -- a leaving player's save is tried this many times over
local MAX_BONUS = ProfileData.MAX_BONUS
local MAX_SCORE = ProfileData.MAX_SCORE
local AUTOSAVE_SECONDS = 60
local SHUTDOWN_SECONDS = 25 -- Roblox gives BindToClose 30

local ACCESS_HELP = "Player data can't be saved here. In Studio: File > Game Settings > Security > "
	.. "turn on 'Enable Studio Access to API Services' (the place must be published to Roblox first: "
	.. "File > Publish to Roblox). Live servers save normally."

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
local synced: { [Player]: boolean } = {} -- true once the profile matches what's stored
local unsaved: { [Player]: boolean } = {} -- changed (or a save failed) since the last good save
local dirty: { [Player]: boolean } = {}
local saving: { [Player]: boolean } = {}
local leaving: { [Player]: boolean } = {} -- saves of a leaving player don't wait
local lastWrite: { [Player]: number } = {} -- os.clock() of the last write started
local pendingSaves = 0
local accessDenied = false
local closing = false

-- Says why saving doesn't work here, or nil if it does.
function Profiles.problem(): string?
	if not store or accessDenied then
		return ACCESS_HELP
	end
	return nil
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
			warn(`[Profiles] {label} failed: {result}`)
			warn(`[Profiles] {ACCESS_HELP}`)
			return false, nil
		end
		warn(`[Profiles] {label} failed (attempt {attempt}): {result}`)
		if attempt < MAX_ATTEMPTS then
			task.wait(if closing then 1 else 2 ^ attempt)
		end
	end
	return false, nil
end

local function key(player: Player): string
	return `profile_{player.UserId}`
end

function Profiles.balance(p: Profile, userId: number): number
	return ProfileData.balance(p, Purchases.total(userId))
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
	local r = ProfileData.openBox(p, player.UserId)
	Profiles.save(player)
	return r
end

-- Copy `from` into the live profile table (callers may hold a reference to it).
local function adopt(p: Profile, from: Profile)
	for k, v in from :: any do
		(p :: any)[k] = v
	end
end

-- Yields. Loads (or creates) the player's profile. If the store can't be read right now,
-- the player starts with a blank profile that keeps whatever they earn; the next save
-- merges it into their stored data (and autosave keeps trying until one works).
function Profiles.load(player: Player): Profile
	local p = ProfileData.new()
	local loaded = false
	local activeStore = store
	if activeStore then
		local ok, value = withRetries("load", function(): unknown
			return activeStore:GetAsync(key(player))
		end)
		if ok then
			p = ProfileData.read(value, player.UserId)
			loaded = true
			-- High scores from before there was a leaderboard go on it too.
			task.spawn(Leaderboards.prepare, player, Leaderboard.INFINITE, p.bestInfinite)
		end
	end
	if player.Parent ~= nil then
		profiles[player] = p
		synced[player] = loaded
		if not loaded and activeStore and not accessDenied then
			warn(`[Profiles] couldn't load {player.Name}'s profile; will merge it on the next save`)
			p.unlocked = Unlocks.upTo() -- may well be an old player: don't lock their menu
		end
	end
	return p
end

export type Saved = { profile: Profile?, created: number?, updated: number? } -- the times are os.time()

-- Yields. Only looks: anyone's profile, here or not, and when it was first and last saved.
-- Returns false if the store couldn't be read.
function Profiles.peek(userId: number): (boolean, Saved)
	local out: Saved = { profile = nil, created = nil, updated = nil }
	local activeStore = store
	local ok = true
	if activeStore and not accessDenied then
		ok = pcall(function()
			local value, info = activeStore:GetAsync(`profile_{userId}`)
			if value ~= nil then
				out.profile = ProfileData.read(value, userId)
			end
			if info then
				out.created = (info :: any).CreatedTime // 1000
				out.updated = (info :: any).UpdatedTime // 1000
			end
		end)
	end
	for player, p in profiles do
		if player.UserId == userId then
			out.profile = p -- newer than what's saved
			return true, out
		end
	end
	return ok, out
end

function Profiles.get(player: Player): Profile?
	return profiles[player]
end

-- Mark a change to be written by the next save or autosave, without saving now.
function Profiles.touch(player: Player)
	if profiles[player] then
		unsaved[player] = true
	end
end

-- Save in the background. Changes made before the write starts go with it; changes made
-- while it runs go in the next one.
-- After each write the live profile picks up anything another server saved meanwhile.
function Profiles.save(player: Player)
	local p = profiles[player]
	local activeStore = store
	if not p then
		return
	end
	unsaved[player] = true
	if not activeStore or accessDenied then
		return
	end
	dirty[player] = true
	if saving[player] then
		return
	end
	saving[player] = true
	pendingSaves += 1
	task.spawn(function()
		while dirty[player] and not accessDenied do
			local due = math.max(os.clock() + SETTLE_SECONDS, (lastWrite[player] or -math.huge) + SAVE_EVERY)
			while os.clock() < due and not leaving[player] and not closing do
				task.wait(0.1)
			end
			lastWrite[player] = os.clock()
			dirty[player] = nil
			unsaved[player] = nil
			local current = profiles[player] or p
			local wasSynced = synced[player] ~= false
			local written: Profile? = nil
			local ok = withRetries("save", function()
				return activeStore:UpdateAsync(key(player), function(old: unknown): { [string]: any }
					local merged = ProfileData.merge(ProfileData.read(old, player.UserId), current, wasSynced)
					written = merged
					return ProfileData.toStored(merged, old)
				end)
			end)
			local live = profiles[player]
			local result = written
			if ok and result and live then
				-- Anything changed during the write stays (union), and the other server's
				-- progress (or a reset) comes in.
				adopt(live, ProfileData.merge(result, live, true))
				synced[player] = true
			elseif not ok then
				unsaved[player] = true -- autosave tries again
			end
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
	if count == 0 then
		return 0
	end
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
	if not p or not LevelRegistry.counts(levelId) then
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

-- Rate a finished daily level and pay for any improvement. Returns the best stars before
-- and after, and the shards added.
function Profiles.submitDaily(player: Player, id: string, stars: number): (number, number, number)
	local p = profiles[player]
	if not p then
		return 0, 0, 0
	end
	local before, after, gained = ProfileData.rateDaily(p, id, stars)
	if after > before or gained > 0 then
		Profiles.save(player)
	end
	return before, after, gained
end

-- Pay the bonus for a 3-star win in a server race. Returns the shards paid.
function Profiles.payRace(player: Player): number
	local p = profiles[player]
	local paid = if p then ProfileData.payRace(p, os.time()) else 0
	if paid > 0 then
		Profiles.save(player)
	end
	return paid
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

-- The TRY INFINITE card is on the player's screen. Returns false if they aren't due it.
function Profiles.offerInfinite(player: Player): boolean
	local p = profiles[player]
	if not p or not ProfileData.offerInfinite(p) then
		return false
	end
	Profiles.save(player)
	return true
end

-- The card that points at the next level is on the player's screen.
function Profiles.countNudge(player: Player)
	local p = profiles[player]
	if p and ProfileData.countNudge(p) then
		Profiles.save(player)
	end
end

-- The PICK YOUR FIRST RIDE card is on the player's screen.
function Profiles.showFirstRide(player: Player)
	local p = profiles[player]
	if p and ProfileData.firstRide(p, Profiles.balance(p, player.UserId)) then
		p.firstRideShown = true
		Profiles.save(player)
	end
end

-- Pay the goal of the TRY INFINITE card if an infinite run reached it. Returns the shards paid.
function Profiles.payInfiniteOffer(player: Player, score: number): number
	local p = profiles[player]
	local paid = if p then ProfileData.payInfiniteOffer(p, score) else 0
	if paid > 0 then
		Profiles.save(player)
	end
	return paid
end

-- Remember the score of an infinite run, best or not, for the lines on the track. The next
-- save takes it along.
function Profiles.noteInfinite(player: Player, score: number)
	local p = profiles[player]
	if p then
		p.infiniteRuns += 1
		ScoreLines.record(p.recentInfinite, math.clamp(math.floor(score), 0, MAX_SCORE))
		unsaved[player] = true
	end
end

-- Record an infinite mode score. Returns true if it beat the saved high score.
function Profiles.submitInfinite(player: Player, score: number): boolean
	local p = profiles[player]
	if not p or score <= p.bestInfinite then
		return false
	end
	p.bestInfinite = math.min(math.floor(score), MAX_SCORE)
	Leaderboards.submit(player, Leaderboard.INFINITE, p.bestInfinite)
	Profiles.save(player)
	return true
end

-- Record a weekly race score. Returns whether it beat the week's best, what that was, and
-- the shards its goals paid.
function Profiles.submitWeekly(player: Player, id: string, score: number): (boolean, number, number)
	local p = profiles[player]
	if not p then
		return false, 0, 0
	end
	local isBest, before, paid = ProfileData.rateWeekly(p, id, score)
	if isBest then
		Profiles.save(player)
	end
	return isBest, before, paid
end

-- Pay the prize of a week that is over (0: no prize). Returns false if it was settled already.
function Profiles.settleWeek(player: Player, id: string, shards: number): boolean
	local p = profiles[player]
	if not p or not ProfileData.settleWeek(p, id, shards) then
		return false
	end
	Profiles.save(player)
	return true
end

-- Is this the saved profile, rather than a blank one because the store couldn't be read?
function Profiles.isLoaded(player: Player): boolean
	return profiles[player] ~= nil and synced[player] == true
end

local function pay(p: Profile, kind: ProfileData.PaidKind, id: string, price: number)
	p.paid[ProfileData.paidKey(kind, id)] = if price > 0 then price else nil
end

-- Buy a ride, for `price` if it isn't sold at its usual one. Returns (ok, reason).
function Profiles.buy(player: Player, vehicleId: string, price: number?): (boolean, string?)
	local p = profiles[player]
	local v = Vehicles.get(vehicleId)
	local cost = price or (if v then v.price else 0)
	if not p then
		return false, "Profile still loading"
	elseif not v then
		return false, "Unknown ride"
	elseif v.rarity == "Secret" then
		return false, "Unlocked by an achievement"
	elseif table.find(p.owned, vehicleId) then
		return false, "Already owned"
	elseif Profiles.balance(p, player.UserId) < cost then
		return false, "Not enough shards"
	end
	table.insert(p.owned, vehicleId)
	pay(p, "ride", vehicleId, cost)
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
	elseif not WinAnims.isSold(a, workspace:GetServerTimeNow()) then
		return false, "Not on sale at this time of year"
	elseif Profiles.balance(p, player.UserId) < a.price then
		return false, "Not enough shards"
	end
	table.insert(p.ownedFx, id)
	pay(p, "fx", id, a.price)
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
			table.insert(p.ownedFx, a.id)
		end
	end
	Profiles.save(player)
end

-- Buy a GUI skin (and equip it). Returns (ok, reason).
function Profiles.buySkin(player: Player, id: string): (boolean, string?)
	local p = profiles[player]
	local s = HudSkins.forSale(id)
	if not p then
		return false, "Profile still loading"
	elseif not s then
		return false, "Unknown skin"
	elseif table.find(p.ownedSkins, id) then
		return false, "Already owned"
	elseif not HudSkins.onSale(s, workspace:GetServerTimeNow()) then
		return false, "Not on sale right now"
	elseif Profiles.balance(p, player.UserId) < s.price then
		return false, "Not enough shards"
	end
	table.insert(p.ownedSkins, id)
	pay(p, "skin", id, s.price)
	p.equippedSkin = id
	Profiles.save(player)
	return true, nil
end

-- Equip an owned GUI skin, or "" for the classic look.
function Profiles.equipSkin(player: Player, id: string): boolean
	local p = profiles[player]
	if not p or (id ~= HudSkins.CLASSIC and not table.find(p.ownedSkins, id)) then
		return false
	end
	p.equippedSkin = id
	Profiles.save(player)
	return true
end

function Profiles.debugUnlockAllSkins(player: Player)
	local p = profiles[player]
	if not p then
		return
	end
	for _, s in HudSkins.LIST do
		if s.id ~= HudSkins.CLASSIC and not table.find(p.ownedSkins, s.id) then
			table.insert(p.ownedSkins, s.id)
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

-- Debug menu actions (the caller checks who may use them). Unlocks are free.
function Profiles.debugGrant(player: Player, amount: number)
	local p = profiles[player]
	if p then
		p.bonus = math.clamp(p.bonus + math.floor(amount), 0, MAX_BONUS)
		Profiles.save(player)
	end
end

-- Enough XP to reach the next level that comes with a loot box.
function Profiles.debugGrantBox(player: Player)
	local p = profiles[player]
	if p then
		local level, into = Progression.levelOf(p.xp)
		local target = (Progression.boxesEarned(level) + 1) * Progression.BOX_EVERY
		local xp = -into
		for l = level, target - 1 do
			xp += Progression.xpToNext(l)
		end
		Profiles.addXp(player, xp)
	end
end

function Profiles.debugUnlockAll(player: Player)
	local p = profiles[player]
	if not p then
		return
	end
	for _, v in Vehicles.LIST do
		if not table.find(p.owned, v.id) then
			table.insert(p.owned, v.id)
		end
	end
	Profiles.save(player)
end

function Profiles.debugUnlockRecolors(player: Player)
	local p = profiles[player]
	if not p then
		return
	end
	for _, v in Vehicles.RECOLORS do
		if not table.find(p.owned, v.id) then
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
	local kept = p.boxShards + ProfileData.achievementTotal(p) + Challenges.earned(p.challenges) + Purchases.total(player.UserId)
	local spent = math.max(0, ProfileData.spent(p) - kept)
	p.epoch += 1
	p.collected = {}
	p.stars = {}
	p.dailyStars = {}
	p.dailyShards = {}
	p.raceShards = {}
	p.weekly = {}
	p.streak = Streak.new()
	p.infiniteShards = 0
	p.offerShards = 0
	p.bonus = math.min(MAX_BONUS, spent) -- keep owned rides paid for
	Profiles.save(player)
end

function Profiles.debugResetAll(player: Player)
	local p = profiles[player]
	if not p then
		return
	end
	local fresh = ProfileData.new()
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
	out.rides = Inventory.models(p.owned)
	out.eggs = EasterEggs.countFound(p.eggs)
	return out
end

-- Remember a menu secret. Returns how many are found now, or nil if it isn't a secret
-- or was found before.
function Profiles.findEgg(player: Player, id: string): number?
	local p = profiles[player]
	if not p or not EasterEggs.get(id) or table.find(p.eggs, id) then
		return nil
	end
	table.insert(p.eggs, id)
	Profiles.save(player)
	return EasterEggs.countFound(p.eggs)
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
	unsaved[player] = true
end

-- Count a duel against `other` in the player's records.
function Profiles.addDuel(player: Player, other: Player, result: Rivals.Result)
	local p = profiles[player]
	if p then
		Rivals.add(p.rivals, other.UserId, other.DisplayName, result, os.time())
		Profiles.save(player)
	end
end

-- Change a setting (see shared/Settings). Returns false if it isn't a valid one.
function Profiles.setSetting(player: Player, name: unknown, value: unknown): boolean
	local p = profiles[player]
	local clean = Settings.clean(name, value)
	if not p or clean == nil then
		return false
	end
	local n = name :: string
	local stored = if clean == Settings.DEFAULTS[n] then nil else clean
	if p.settings[n] == stored then
		return true
	end
	p.settings[n] = stored
	Profiles.save(player)
	return true
end

-- Remember that a level was finished. Returns true the first time.
function Profiles.markCleared(player: Player, levelId: string): boolean
	local p = profiles[player]
	if not p or not LevelRegistry.counts(levelId) or table.find(p.cleared, levelId) then
		return false
	end
	table.insert(p.cleared, levelId)
	Profiles.save(player)
	return true
end

-- Open the menu features the player has earned (shared/Unlocks), and save if any are new.
function Profiles.unlockMenu(player: Player)
	local p = profiles[player]
	if p and #ProfileData.unlockMenu(p) > 0 then
		Profiles.save(player)
	end
end

function Profiles.hasFeature(player: Player, feature: Unlocks.Feature): boolean
	local p = profiles[player]
	return p ~= nil and table.find(p.unlocked, feature) ~= nil
end

-- Pay for achievements unlocked before they gave shards. Returns the shards paid.
function Profiles.payOldAchievements(player: Player): number
	local p = profiles[player]
	local paid = if p then ProfileData.payAchievements(p) else 0
	if paid > 0 then
		Profiles.save(player)
	end
	return paid
end

-- Unlock every achievement whose goal is now met, give any secret rides and shards that
-- come with them, and save. Returns what was unlocked.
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
	ProfileData.payAchievements(p)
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
	ProfileData.payAchievements(p)
	Profiles.save(player)
	return a
end

-- Debug: forget achievements, their counters, levels cleared, menu secrets and the secret
-- rides and shards they gave (bumps the epoch so other servers' saves don't merge them back).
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
	p.achievementShards = {}
	-- Anything bought with those shards stays paid for.
	p.bonus = math.min(MAX_BONUS, p.bonus + math.max(0, -Profiles.balance(p, player.UserId)))
	p.stats = {}
	p.cleared = {}
	p.eggs = {}
	Profiles.save(player)
end

-- Count something towards the daily and weekly challenges, paying any that it completes.
-- Returns those. Only saves when something was paid; the rest is saved with the run.
function Profiles.bumpChallenge(player: Player, stat: Challenges.Stat, amount: number): { Challenges.Completed }
	local p = profiles[player]
	if not p then
		return {}
	end
	local done = Challenges.bump(p.challenges, os.time(), stat, amount)
	unsaved[player] = true
	if #done > 0 then
		Profiles.save(player)
	end
	return done
end

-- Debug: today's and this week's challenges start again from zero. Shards already paid
-- stay (bumps the epoch so other servers' saves don't merge the progress back).
function Profiles.debugResetChallenges(player: Player)
	local p = profiles[player]
	if not p then
		return
	end
	local fresh = Challenges.new()
	fresh.daily.banked = Challenges.earned(p.challenges)
	p.epoch += 1
	p.challenges = fresh
	Profiles.save(player)
end

-- The player rode today. Returns the shards their streak paid: 0 after the day's first ride.
function Profiles.rideStreak(player: Player): number
	local p = profiles[player]
	local paid = if p then Streak.ride(p.streak, os.time()) else 0
	if paid > 0 then
		Profiles.save(player)
	end
	return paid
end

-- Remember the notification that is waiting to be sent ("" = none).
function Profiles.setReminder(player: Player, id: string)
	local p = profiles[player]
	if p and p.streak.reminder ~= id then
		p.streak.reminder = id
		Profiles.save(player)
	end
end

-- Debug: as if the last ride was a day earlier, so the next one is a new day of the streak
-- (bumps the epoch so other servers' saves don't merge the real day back).
function Profiles.debugStreakDay(player: Player)
	local p = profiles[player]
	if p and p.streak.count > 0 then
		p.epoch += 1
		p.streak.day -= 1
		p.streak.began -= 1
		Profiles.save(player)
	end
end

local function settingsView(p: Profile): { [string]: Settings.Value }
	local out: { [string]: Settings.Value } = {}
	for name in Settings.DEFAULTS do
		out[name] = Settings.get(p.settings, name) :: Settings.Value
	end
	return out
end

-- Daily stars go back forever; the client only needs the days that can still be played.
local function recentDailies(p: Profile): { [string]: number }
	local out: { [string]: number } = {}
	local yesterday = DailyLevels.dayOf(workspace:GetServerTimeNow()) - 1
	for id, n in p.dailyStars do
		local _, day = DailyLevels.parse(id)
		if day >= yesterday then
			out[id] = n
		end
	end
	return out
end

local function weeklyView(p: Profile): { id: string, best: number }
	local id = Weekly.current(workspace:GetServerTimeNow())
	local e = p.weekly[id]
	return { id = id, best = if e then e.best else 0 }
end

function Profiles.view(player: Player, isDebug: boolean): ProfileView?
	local p = profiles[player]
	if not p then
		return nil
	end
	local progress = ProfileData.progress(p)
	return {
		-- Can dip below zero for a moment if the profile loads before the purchases do.
		shards = math.max(0, Profiles.balance(p, player.UserId)),
		owned = table.clone(p.owned),
		equipped = p.equipped,
		collected = p.collected,
		bestInfinite = p.bestInfinite,
		recentInfinite = table.clone(p.recentInfinite),
		infiniteOffer = ProfileData.offerState(p),
		firstRide = ProfileData.firstRide(p, Profiles.balance(p, player.UserId)),
		xp = p.xp,
		boxes = Profiles.boxesReady(p),
		ownedFx = table.clone(p.ownedFx),
		equippedFx = p.equippedFx,
		ownedSkins = table.clone(p.ownedSkins),
		equippedSkin = p.equippedSkin,
		achieved = table.clone(p.achieved),
		stats = Profiles.stats(p),
		settings = settingsView(p),
		stars = table.clone(p.stars),
		dailyStars = recentDailies(p),
		weekly = weeklyView(p),
		challenges = Challenges.copy(p.challenges),
		streak = table.clone(p.streak),
		nextLevel = ProfileData.nextLevel(p),
		levelCount = #LevelRegistry.ORDER,
		tutorialDone = progress.tutorialDone,
		levelsDone = progress.levels,
		unlocked = table.clone(p.unlocked),
		saving = Profiles.problem() == nil,
		debug = isDebug,
	}
end

function Profiles.release(player: Player)
	leaving[player] = true
	Profiles.save(player)
	task.spawn(function()
		for try = 1, LEAVE_TRIES do
			while saving[player] do
				task.wait(0.5)
			end
			if not unsaved[player] or not store or accessDenied or closing or try == LEAVE_TRIES then
				break
			end
			task.wait(10) -- it failed; this is the last chance to keep their progress
			Profiles.save(player)
		end
		leaving[player] = nil
		lastWrite[player] = nil
		profiles[player] = nil
		synced[player] = nil
		unsaved[player] = nil
		dirty[player] = nil
	end)
end

-- Autosave: write anything not yet saved (stat counters, failed saves, a profile whose
-- load failed) once a minute.
task.spawn(function()
	while true do
		task.wait(AUTOSAVE_SECONDS)
		for player in profiles do
			if unsaved[player] or synced[player] == false then
				Profiles.save(player)
			end
		end
	end
end)

-- On shutdown, save everyone still here. PlayerRemoving can fire after this starts (it
-- does when a Studio test stops), so don't wait for it to queue the saves.
game:BindToClose(function()
	closing = true
	for player in profiles do
		Profiles.save(player)
	end
	local deadline = os.clock() + SHUTDOWN_SECONDS
	while pendingSaves > 0 and os.clock() < deadline do
		task.wait(0.1)
	end
end)

return Profiles
