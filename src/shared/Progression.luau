--!strict
-- Player levels and loot boxes. Pure rules shared by server and client.
--
-- XP comes from runs (flips, finishing, distance in infinite). Every BOX_EVERY levels
-- earns a loot box. What box number n holds is decided by the player's id and n, so two
-- servers never hand out different prizes for the same box. The prize is saved when the
-- box is opened (ProfileData.openBox).

local Recolors = require("./Recolors")
local Vehicles = require("./Vehicles")

export type Reward = { kind: "shards", amount: number } | {
	kind: "ride",
	id: string,
	duplicate: number?, -- already owned: the shards it paid instead
}

local Progression = {}

Progression.BOX_EVERY = 5
Progression.MAX_RUN_XP = 600

-- XP to go from `level` to the next one.
function Progression.xpToNext(level: number): number
	return 100 + 25 * (level - 1)
end

-- Level for a total XP, plus XP into that level and XP needed for the next.
function Progression.levelOf(xp: number): (number, number, number)
	local level = 1
	local need = Progression.xpToNext(1)
	while xp >= need and level < 999 do
		xp -= need
		level += 1
		need = Progression.xpToNext(level)
	end
	return level, xp, need
end

-- Loot boxes earned by reaching `level`.
function Progression.boxesEarned(level: number): number
	return level // Progression.BOX_EVERY
end

-- XP for one run.
function Progression.runXp(flips: number, finished: boolean, distance: number, isInfinite: boolean): number
	local xp = flips * 5
	if isInfinite then
		xp += math.floor(math.max(0, distance) / 50)
	elseif finished then
		xp += 50
	end
	return math.clamp(xp, 0, Progression.MAX_RUN_XP)
end

-- Box odds: mostly shards, sometimes a ride. Rarer rides are rarer. A rarity that isn't
-- listed (Secret) never comes from a box. With the upgrade below, about 1 box in 370
-- holds a mythic and 1 in 210 a legendary. Any of them can turn out to be a recolor
-- (Recolors.BOX_CHANCE).
Progression.RIDE_CHANCE = 0.3
Progression.RIDE_ODDS = { Common = 60, Rare = 28, Epic = 10, Legendary = 2, Mythic = 0.5 } :: { [Vehicles.Rarity]: number }
-- A box that comes up legendary gets one more roll: this often it holds a mythic instead.
Progression.MYTHIC_UPGRADE = 0.2
Progression.SHARDS_MIN = 3
Progression.SHARDS_MAX = 8

-- What a box ride you already own pays instead (so a box is never empty).
Progression.DUPLICATE = { Common = 4, Rare = 6, Epic = 12, Legendary = 40, Mythic = 100 } :: { [Vehicles.Rarity]: number }

type Pool = { rarity: Vehicles.Rarity, odds: number, ids: { string } }

-- `upgrade` = how often a legendary turns into a mythic, `recolor` = how often a ride is its
-- recolor.
local function roll(userId: number, box: number, pools: { Pool }, upgrade: number, recolor: number): Reward
	local state = (math.abs(math.floor(userId)) * 31 + box * 9973 + 12345) % 2147483647
	if state <= 0 then
		state += 2147483646
	end
	local function rand(): number
		state = (state * 48271) % 2147483647
		return state / 2147483647
	end
	rand()
	if rand() >= Progression.RIDE_CHANCE then
		local span = Progression.SHARDS_MAX - Progression.SHARDS_MIN + 1
		return { kind = "shards", amount = Progression.SHARDS_MIN + math.floor(rand() * span) % span }
	end
	local total = 0
	for _, p in pools do
		total += p.odds
	end
	local r = rand() * total
	local pool = pools[1]
	for _, p in pools do
		r -= p.odds
		if r < 0 then
			pool = p
			break
		end
	end
	if upgrade > 0 and pool.rarity == "Legendary" and rand() < upgrade then
		for _, p in pools do
			if p.rarity == "Mythic" then
				pool = p
			end
		end
	end
	local ids = pool.ids
	local id = ids[1 + math.floor(rand() * #ids) % #ids]
	local repaint = Vehicles.recolorOf(id)
	if repaint and recolor > 0 and rand() < recolor then
		id = repaint.id
	end
	return { kind = "ride", id = id }
end

-- What box number `box` holds with today's rides and odds. Only call this to open a box:
-- adding a ride or changing the odds changes the answer for old boxes too, so what a
-- box gave is saved in the profile when it's opened.
function Progression.reward(userId: number, box: number): Reward
	local pools: { Pool } = {}
	for _, rarity in Vehicles.RARITY_ORDER do
		local odds = Progression.RIDE_ODDS[rarity]
		local ids: { string } = {}
		for _, v in Vehicles.LIST do
			if v.rarity == rarity and v.id ~= Vehicles.STARTER_ID and not v.noBox then
				table.insert(ids, v.id)
			end
		end
		if odds and #ids > 0 then
			table.insert(pools, { rarity = rarity, odds = odds, ids = ids })
		end
	end
	return roll(userId, box, pools, Progression.MYTHIC_UPGRADE, Recolors.BOX_CHANCE)
end

-- The rides and odds up to v0.78, when profiles only saved how many boxes were opened.
-- Frozen: it's how ProfileData works out what those boxes gave.
local OLD_POOLS: { Pool } = {
	{ rarity = "Common", odds = 60, ids = { "bicycle", "motorbike", "ebike", "trike", "tractor", "hatchback" } },
	{ rarity = "Rare", odds = 28, ids = { "emblem", "stretchbike", "limo", "pickup" } },
	{ rarity = "Epic", odds = 10, ids = { "monster", "cargo", "train" } },
	{ rarity = "Legendary", odds = 2, ids = { "vortex", "aurora", "shadow" } },
}

function Progression.oldReward(userId: number, box: number): Reward
	return roll(userId, box, OLD_POOLS, 0, 0)
end

return Progression
