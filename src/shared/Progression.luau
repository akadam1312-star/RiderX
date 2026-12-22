--!strict
-- Player levels and loot boxes. Pure rules shared by server and client.
--
-- XP comes from runs (flips, finishing, distance in infinite). Every BOX_EVERY levels
-- earns a loot box. What box number n holds is decided by the player's id and n alone,
-- so a profile only needs to store its XP and how many boxes it has opened; the
-- rewards can always be worked out again, and two servers can never hand out different
-- prizes for the same box.

local Vehicles = require("./Vehicles")

export type Reward = { kind: "shards", amount: number } | { kind: "ride", id: string }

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
-- listed (Mythic, Secret) never comes from a box.
Progression.RIDE_CHANCE = 0.3
Progression.RIDE_ODDS = { Common = 60, Rare = 28, Epic = 10, Legendary = 2 } :: { [Vehicles.Rarity]: number }
Progression.SHARDS_MIN = 3
Progression.SHARDS_MAX = 8

function Progression.reward(userId: number, box: number): Reward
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
	for _, w in Progression.RIDE_ODDS do
		total += w
	end
	local r = rand() * total
	local rarity: Vehicles.Rarity = "Common"
	for _, name in Vehicles.RARITY_ORDER do
		r -= Progression.RIDE_ODDS[name] or 0
		if r < 0 then
			rarity = name
			break
		end
	end
	local pool: { string } = {}
	for _, v in Vehicles.LIST do
		if v.rarity == rarity and v.id ~= Vehicles.STARTER_ID then -- never "Mythic" or "Secret": not in RIDE_ODDS
			table.insert(pool, v.id)
		end
	end
	return { kind = "ride", id = pool[1 + math.floor(rand() * #pool) % #pool] }
end

return Progression
