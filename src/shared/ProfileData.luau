--!strict
-- The saved player profile and the rules for reading, merging and writing it. Kept
-- free of Roblox services so it can be tested; server/Profiles does the DataStore calls.
--
-- Saves merge by union (see `merge`), so two servers writing at once can never lose a
-- shard or a ride, and nothing can be duplicated. A debug reset bumps `epoch`, which
-- wins over older data instead of merging with it.
--
-- Shards: the balance is what was collected minus what was PAID. Prices paid and box
-- winnings are saved as they happen, never worked out again from today's prices or box
-- odds, so changing either can't take shards from anyone.
--
-- Adding a field: put it in the Profile type, `new`, `sanitize` and `merge`. Fields this
-- build doesn't know are carried through untouched by `toStored`, so an older server
-- (say, during a rolling update) never wipes a field a newer one saved.

local Achievements = require("./Achievements")
local Challenges = require("./Challenges")
local Config = require("./Config")
local DailyLevels = require("./DailyLevels")
local EasterEggs = require("./EasterEggs")
local HudSkins = require("./HudSkins")
local FirstRide = require("./FirstRide")
local InfiniteOffer = require("./InfiniteOffer")
local LevelNudge = require("./LevelNudge")
local LevelRegistry = require("./LevelRegistry")
local Progression = require("./Progression")
local Rivals = require("./Rivals")
local ScoreLines = require("./ScoreLines")
local Settings = require("./Settings")
local Stars = require("./Stars")
local Streak = require("./Streak")
local Unlocks = require("./Unlocks")
local Vehicles = require("./Vehicles")
local Weekly = require("./Weekly")
local WinAnims = require("./WinAnims")

export type Profile = {
	v: number,
	epoch: number,
	collected: { [string]: { number } }, -- levelId -> banked shard indices
	owned: { string }, -- vehicle ids (the starter is always owned)
	equipped: string,
	bonus: number, -- shards granted from the debug menu
	bestInfinite: number, -- infinite mode high score
	infiniteRuns: number, -- infinite runs ridden (since v1.71)
	recentInfinite: { number }, -- scores of the last ones, oldest first (shared/ScoreLines)
	infiniteShards: number, -- shards banked from infinite runs (only ever grows)
	infiniteOffered: boolean, -- the TRY INFINITE card was shown (shared/InfiniteOffer)
	offerShards: number, -- shards its goal has paid
	nudged: number, -- times the "play your next level" card was shown (shared/LevelNudge)
	firstRideShown: boolean, -- the PICK YOUR FIRST RIDE card was shown (shared/FirstRide)
	xp: number, -- total XP (sets the player level)
	opened: number, -- loot boxes opened
	boxShards: number, -- shards won from loot boxes (only ever grows)
	paid: { [string]: number }, -- ProfileData.paidKey -> shards paid; not listed = got for free
	books: number, -- 0 = saved before v0.79, without boxShards and paid (see `read`)
	ownedFx: { string }, -- win animations bought
	equippedFx: string, -- win animation that plays when you win ("" = plain)
	ownedSkins: { string }, -- GUI skins bought (shared/HudSkins)
	equippedSkin: string, -- "" = the classic look
	achieved: { string }, -- achievement ids unlocked
	achievementShards: { [string]: number }, -- achievement id -> shards it paid
	stats: { [string]: number }, -- achievement counters (Achievements.STORED_STATS), only ever grow
	cleared: { string }, -- level ids finished at least once
	settings: { [string]: Settings.Value }, -- see shared/Settings; only non-default values
	stars: { [string]: number }, -- levelId -> best star rating (1-3), only ever grows
	dailyStars: { [string]: number }, -- daily level id (one per day) -> best stars
	dailyShards: { [string]: number }, -- daily level id -> shards it has paid
	raceShards: { [string]: number }, -- day ("d20812") -> shards won in server races that day
	weekly: { [string]: Weekly.Entry }, -- weekly race id -> best score and the shards it paid
	eggs: { string }, -- menu secrets found (shared/EasterEggs)
	challenges: Challenges.Progress, -- daily and weekly challenges, and the shards they paid
	streak: Streak.State, -- days ridden in a row, and the shards that paid
	unlocked: { string }, -- menu features opened so far (shared/Unlocks), only ever grows
	rivals: Rivals.Records, -- duel record against each player
}

local ProfileData = {}

ProfileData.SCHEMA_VERSION = 1
ProfileData.MAX_BONUS = 100000
ProfileData.MAX_SCORE = 1e9

local MAX_BONUS = ProfileData.MAX_BONUS
local MAX_SCORE = ProfileData.MAX_SCORE
local MAX_RACE_DAY = 10000 -- only guards against junk

function ProfileData.new(): Profile
	return {
		v = ProfileData.SCHEMA_VERSION,
		epoch = 0,
		collected = {},
		owned = { Vehicles.STARTER_ID },
		equipped = Vehicles.STARTER_ID,
		bonus = 0,
		bestInfinite = 0,
		infiniteRuns = 0,
		recentInfinite = {},
		infiniteShards = 0,
		infiniteOffered = false,
		offerShards = 0,
		nudged = 0,
		firstRideShown = false,
		xp = 0,
		opened = 0,
		boxShards = 0,
		paid = {},
		books = 1,
		ownedFx = {},
		equippedFx = "",
		ownedSkins = {},
		equippedSkin = "",
		achieved = {},
		achievementShards = {},
		stats = {},
		cleared = {},
		settings = {},
		stars = {},
		dailyStars = {},
		dailyShards = {},
		raceShards = {},
		weekly = {},
		eggs = {},
		challenges = Challenges.new(),
		streak = Streak.new(),
		unlocked = {},
		rivals = {},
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

local function union(into: { string }, from: { string })
	for _, id in from do
		if not table.find(into, id) then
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
	p.boxShards = count(t.boxShards, MAX_SCORE) or 0
	p.books = count(t.books, 1) or 0
	if typeof(t.paid) == "table" then
		for k, value in t.paid do
			local n = count(value, MAX_SCORE)
			if typeof(k) == "string" and n and n > 0 then
				p.paid[k] = n
			end
		end
	end
	p.bestInfinite = count(t.bestInfinite, MAX_SCORE) or 0
	p.infiniteRuns = count(t.infiniteRuns, MAX_SCORE) or 0
	if typeof(t.recentInfinite) == "table" then
		for _, value in ipairs(t.recentInfinite) do
			local n = count(value, MAX_SCORE)
			if n then
				ScoreLines.record(p.recentInfinite, n)
			end
		end
	end
	p.infiniteShards = count(t.infiniteShards, MAX_SCORE) or 0
	p.infiniteOffered = t.infiniteOffered == true
	p.offerShards = count(t.offerShards, MAX_SCORE) or 0
	p.nudged = count(t.nudged, LevelNudge.TIMES) or 0
	p.firstRideShown = t.firstRideShown == true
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
	if typeof(t.achievementShards) == "table" then
		-- Kept even for an achievement that no longer exists: the shards may be spent.
		for id, value in t.achievementShards do
			local n = count(value, MAX_SCORE)
			if typeof(id) == "string" and n and n > 0 then
				p.achievementShards[id] = n
			end
		end
	end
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
	if typeof(t.unlocked) == "table" then
		idList(t.unlocked, p.unlocked, function(id)
			return Unlocks.NAMES[id] ~= nil
		end)
	else
		p.unlocked = Unlocks.upTo() -- saved before the menu opened up in steps (v1.00): all of it
	end
	p.settings = Settings.sanitize(t.settings)
	p.rivals = Rivals.sanitize(t.rivals)
	p.challenges = Challenges.sanitize(t.challenges)
	p.streak = Streak.sanitize(t.streak)
	if typeof(t.stars) == "table" then
		for id, value in t.stars do
			local n = count(value, Stars.MAX)
			if typeof(id) == "string" and LevelRegistry.get(id) and n and n > 0 then
				p.stars[id] = n
			end
		end
	end
	-- Any daily id is kept, even of a level that has since been dropped: what it paid may
	-- have been spent.
	local function dailies(from: unknown, into: { [string]: number }, limit: number)
		if typeof(from) ~= "table" then
			return
		end
		for id, value in from :: { [unknown]: unknown } do
			local n = count(value, limit)
			if typeof(id) == "string" and string.match(id, "^daily%-%l+%-%d+$") and n and n > 0 then
				into[id] = n
			end
		end
	end
	dailies(t.dailyStars, p.dailyStars, Stars.MAX)
	dailies(t.dailyShards, p.dailyShards, DailyLevels.MAX_SHARDS)
	if typeof(t.raceShards) == "table" then
		for day, value in t.raceShards do
			local n = count(value, MAX_RACE_DAY)
			if typeof(day) == "string" and string.match(day, "^d%d+$") and n and n > 0 then
				p.raceShards[day] = n
			end
		end
	end
	if typeof(t.weekly) == "table" then
		for id, value in t.weekly do
			if typeof(id) == "string" and Weekly.parse(id) and typeof(value) == "table" then
				p.weekly[id] = {
					best = count(value.best, MAX_SCORE) or 0,
					goals = count(value.goals, Weekly.MAX_GOALS) or 0,
					prize = count(value.prize, Weekly.MAX_PRIZE),
				}
			end
		end
	end
	return p
end

export type PaidKind = "ride" | "fx" | "skin"

-- Ids are only unique within a kind, so the kind is part of the key.
function ProfileData.paidKey(kind: PaidKind, id: string): string
	return `{kind}:{id}`
end

-- Shards to spend, given the shards bought with Robux.
function ProfileData.balance(p: Profile, purchased: number): number
	local total = p.bonus + p.boxShards + p.infiniteShards + p.offerShards + ProfileData.achievementTotal(p) + Challenges.earned(p.challenges) + p.streak.paid + purchased
	for _, list in p.collected do
		total += #list
	end
	-- Star shards: each level pays the total for its best rating once.
	for _, n in p.stars do
		total += Stars.shardsFor(n)
	end
	for _, n in p.dailyShards do
		total += n
	end
	for _, n in p.raceShards do
		total += n
	end
	for _, e in p.weekly do
		total += Weekly.earned(e)
	end
	return total - ProfileData.spent(p)
end

-- Record a weekly race score and pay the goals it reaches. Returns whether it beat your
-- best of the week, that best, and the shards paid.
function ProfileData.rateWeekly(p: Profile, id: string, score: number): (boolean, number, number)
	local e = p.weekly[id]
	local before = if e then e.best else 0
	local best = math.min(math.floor(score), MAX_SCORE)
	if best <= before then
		return false, before, 0
	end
	local paid = if e then e.goals else 0
	local goals = math.max(paid, Weekly.goalShards(best))
	p.weekly[id] = { best = best, goals = goals, prize = if e then e.prize else nil }
	return true, before, goals - paid
end

-- Weekly races whose places are final and that haven't been settled with this player.
function ProfileData.unsettledWeeks(p: Profile, now: number): { string }
	local out: { string } = {}
	for id, e in p.weekly do
		local week = Weekly.parse(id)
		if week and e.prize == nil and now >= Weekly.endOf(week) + Weekly.SETTLE then
			table.insert(out, id)
		end
	end
	table.sort(out)
	return out
end

-- Pay the prize for a week's final place (0: none). Only once; returns whether it did.
function ProfileData.settleWeek(p: Profile, id: string, shards: number): boolean
	local e = p.weekly[id]
	if not e or e.prize ~= nil then
		return false
	end
	e.prize = shards
	return true
end

-- Rate a finished daily level. Returns the best stars before and after, and the shards
-- this added: like a level's star shards, only the improvement pays.
function ProfileData.rateDaily(p: Profile, id: string, stars: number): (number, number, number)
	local before = p.dailyStars[id] or 0
	local after = math.max(before, math.clamp(math.floor(stars), 0, Stars.MAX))
	if after == 0 then
		return 0, 0, 0
	end
	local paid = p.dailyShards[id] or 0
	local due = math.max(paid, math.min(DailyLevels.shardsFor(id, after), DailyLevels.MAX_SHARDS))
	p.dailyStars[id] = after
	p.dailyShards[id] = if due > 0 then due else nil
	return before, after, due - paid
end

-- Pay the bonus for a 3-star win in a server race. Returns the shards paid. `now` is
-- os.time().
function ProfileData.payRace(p: Profile, now: number): number
	local day = `d{now // 86400}`
	p.raceShards[day] = (p.raceShards[day] or 0) + Config.Race.rewardShards
	return Config.Race.rewardShards
end

function ProfileData.spent(p: Profile): number
	local total = 0
	for _, n in p.paid do
		total += n
	end
	return total
end

-- How far the player is, for shared/Unlocks.
function ProfileData.progress(p: Profile): Unlocks.Progress
	local tutorialDone = table.find(p.cleared, LevelRegistry.DEFAULT_ID) ~= nil
	return {
		tutorialDone = tutorialDone,
		levels = #p.cleared - (if tutorialDone then 1 else 0),
		playerLevel = (Progression.levelOf(p.xp)),
	}
end

-- Where the player is with the offer to try infinite mode.
function ProfileData.offerState(p: Profile): InfiniteOffer.State
	return InfiniteOffer.state({
		levels = ProfileData.progress(p).levels,
		best = p.bestInfinite,
		offered = p.infiniteOffered,
		paid = p.offerShards,
	})
end

-- The card is on screen: it won't be shown again, and its goal can be won from now on.
-- Returns false if this player isn't due it.
function ProfileData.offerInfinite(p: Profile): boolean
	if ProfileData.offerState(p) ~= "ready" then
		return false
	end
	p.infiniteOffered = true
	return true
end

-- Pay the offer's goal if this infinite run reached it. Returns the shards paid.
function ProfileData.payInfiniteOffer(p: Profile, score: number): number
	if ProfileData.offerState(p) ~= "open" or score < InfiniteOffer.TARGET then
		return 0
	end
	p.offerShards = InfiniteOffer.SHARDS
	return p.offerShards
end

-- The first level the player hasn't beaten, or nil if they have beaten them all.
function ProfileData.nextLevel(p: Profile): string?
	for _, id in LevelRegistry.ORDER do
		if not table.find(p.cleared, id) then
			return id
		end
	end
	return nil
end

-- The level to point the player at after an infinite run of `score`: their next one. nil if
-- they don't need telling.
function ProfileData.nudgeLevel(p: Profile, score: number): string?
	if not LevelNudge.isDue({ levels = ProfileData.progress(p).levels, shown = p.nudged }, score) then
		return nil
	end
	return ProfileData.nextLevel(p)
end

-- That card is on screen. Returns false if it has been shown often enough.
function ProfileData.countNudge(p: Profile): boolean
	if p.nudged >= LevelNudge.TIMES then
		return false
	end
	p.nudged += 1
	return true
end

-- Is the player due the PICK YOUR FIRST RIDE card? `shards` is what they have to spend.
function ProfileData.firstRide(p: Profile, shards: number): boolean
	return FirstRide.isDue({
		levels = ProfileData.progress(p).levels,
		owned = p.owned,
		shards = shards,
		shown = p.firstRideShown,
	})
end

-- Open every menu feature the player has earned by now. Returns the new ones.
function ProfileData.unlockMenu(p: Profile): { string }
	local new = Unlocks.newlyMet(ProfileData.progress(p), p.unlocked)
	union(p.unlocked, new)
	return new
end

-- Shards all achievements have paid.
function ProfileData.achievementTotal(p: Profile): number
	local total = 0
	for _, n in p.achievementShards do
		total += n
	end
	return total
end

-- Pay for every unlocked achievement that gives shards and hasn't paid yet, including
-- ones unlocked before achievements gave any. Returns the shards paid.
function ProfileData.payAchievements(p: Profile): number
	local total = 0
	for _, id in p.achieved do
		local a = Achievements.get(id)
		local n = a and a.shards
		if n and not p.achievementShards[id] then
			p.achievementShards[id] = n
			total += n
		end
	end
	return total
end

-- Open the next loot box: the prize goes into the profile. A ride you already own pays
-- shards instead, so a box is never empty.
function ProfileData.openBox(p: Profile, userId: number): Progression.Reward
	p.opened += 1
	local r = Progression.reward(userId, p.opened)
	if r.kind == "shards" then
		p.boxShards += r.amount
		return r
	end
	if not table.find(p.owned, r.id) then
		table.insert(p.owned, r.id)
		return r
	end
	local v = Vehicles.get(r.id)
	local amount = if v then Progression.DUPLICATE[v.rarity] or 0 else 0
	p.boxShards += amount
	return { kind = "ride", id = r.id, duplicate = amount }
end

-- Prices up to v0.78, for `openBooks`. Frozen: later price changes don't belong here.
-- Skins, new in v0.78, are charged at their list price.
local OLD_RIDE_PRICE: { [string]: number } = { Common = 2, Rare = 5, Epic = 10, Legendary = 25 }
local OLD_FX_PRICE: { [string]: number } = {
	squish = 40,
	fireworks = 45,
	breakthrough = 50,
	liftoff = 55,
	reassemble = 60,
	slam = 70,
	monster = 80,
	headon = 90,
	blackhole = 100,
}

-- Fill in what a profile saved before v0.79 paid and won. Until then the balance was
-- worked out from the current prices, so it went below zero when prices rose, and new
-- shards vanished into that hidden debt. Whatever debt is left is dropped here.
local function openBooks(p: Profile, userId: number)
	local won: { [string]: boolean } = {}
	for i = 1, p.opened do
		local r = Progression.oldReward(userId, i)
		if r.kind == "shards" then
			p.boxShards += r.amount
		else
			won[r.id] = true
		end
	end
	local function charge(kind: PaidKind, id: string, price: number)
		if price > 0 then
			p.paid[ProfileData.paidKey(kind, id)] = price
		end
	end
	for _, id in p.owned do
		local v = Vehicles.get(id)
		if v and not won[id] then
			charge("ride", id, if v.price > 0 then OLD_RIDE_PRICE[v.rarity] or v.price else 0)
		end
	end
	for _, id in p.ownedFx do
		local a = WinAnims.get(id)
		if a then
			charge("fx", id, OLD_FX_PRICE[id] or a.price)
		end
	end
	for _, id in p.ownedSkins do
		local s = HudSkins.get(id)
		if s then
			charge("skin", id, s.price)
		end
	end
	p.books = 1
	-- Shard packs weren't on sale before v0.79, so there are no purchases to count.
	local debt = -ProfileData.balance(p, 0)
	if debt > 0 then
		p.bonus = math.min(p.bonus + debt, MAX_BONUS)
	end
end

-- Stored data -> profile, bringing one from before v0.79 up to date.
function ProfileData.read(value: unknown, userId: number): Profile
	local p = ProfileData.sanitize(value)
	if p.books == 0 then
		openBooks(p, userId)
	end
	return p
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
	-- Recent scores: from whoever has seen the most runs. Runs from before the stored profile
	-- could be loaded go after the stored ones.
	local latest = if stored.infiniteRuns > mine.infiniteRuns then stored else mine
	out.infiniteRuns = latest.infiniteRuns
	out.recentInfinite = table.clone(latest.recentInfinite)
	if synced == false then
		out.infiniteRuns = stored.infiniteRuns + mine.infiniteRuns
		out.recentInfinite = table.clone(stored.recentInfinite)
		for _, score in mine.recentInfinite do
			ScoreLines.record(out.recentInfinite, score)
		end
	end
	out.xp = math.max(stored.xp, mine.xp)
	out.infiniteShards = math.max(stored.infiniteShards, mine.infiniteShards)
	out.infiniteOffered = stored.infiniteOffered or mine.infiniteOffered
	out.offerShards = math.max(stored.offerShards, mine.offerShards)
	out.nudged = math.max(stored.nudged, mine.nudged)
	out.firstRideShown = stored.firstRideShown or mine.firstRideShown
	out.opened = math.max(stored.opened, mine.opened)
	out.boxShards = math.max(stored.boxShards, mine.boxShards)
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
		for k, n in src.paid do
			out.paid[k] = math.min(out.paid[k] or n, n)
		end
		for id, n in src.achievementShards do
			out.achievementShards[id] = math.max(out.achievementShards[id] or 0, n)
		end
		union(out.owned, src.owned)
		union(out.ownedFx, src.ownedFx)
		union(out.ownedSkins, src.ownedSkins)
		union(out.achieved, src.achieved)
		union(out.cleared, src.cleared)
		union(out.eggs, src.eggs)
		union(out.unlocked, src.unlocked)
		for levelId, n in src.stars do
			out.stars[levelId] = math.max(out.stars[levelId] or 0, n)
		end
		for id, n in src.dailyStars do
			out.dailyStars[id] = math.max(out.dailyStars[id] or 0, n)
		end
		for id, n in src.dailyShards do
			out.dailyShards[id] = math.max(out.dailyShards[id] or 0, n)
		end
		for day, n in src.raceShards do
			out.raceShards[day] = math.max(out.raceShards[day] or 0, n)
		end
		for id, e in src.weekly do
			local o = out.weekly[id]
			local a, b = if o then o.prize else nil, e.prize
			out.weekly[id] = {
				best = math.max(if o then o.best else 0, e.best),
				goals = math.max(if o then o.goals else 0, e.goals),
				prize = if a and b then math.max(a, b) else a or b,
			}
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
	out.rivals = Rivals.merge(stored.rivals, mine.rivals)
	out.challenges = Challenges.merge(stored.challenges, mine.challenges)
	out.streak = Streak.merge(stored.streak, mine.streak)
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
