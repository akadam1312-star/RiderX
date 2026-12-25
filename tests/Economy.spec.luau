--!strict
-- Player levels, loot boxes and win animation prices. (The market is in Market.spec.)

local Progression = require("../src/shared/Progression")
local Recolors = require("../src/shared/Recolors")
local Season = require("../src/shared/Season")
local Vehicles = require("../src/shared/Vehicles")
local WinAnims = require("../src/shared/WinAnims")

print("Economy")

local function ok(name: string, cond: boolean)
	if not cond then
		error(`FAILED: {name}`, 0)
	end
	print(`  ok  {name}`)
end

-- Levels
do
	local level, into, need = Progression.levelOf(0)
	ok("start at level 1", level == 1 and into == 0 and need == 100)
	level = Progression.levelOf(100)
	ok("100 XP is level 2", level == 2)
	local xp = 0
	for l = 1, 4 do
		xp += Progression.xpToNext(l)
	end
	ok("first loot box at level 5", Progression.levelOf(xp) == 5 and Progression.boxesEarned(5) == 1 and Progression.boxesEarned(4) == 0)
	ok("run XP is capped", Progression.runXp(1000, true, 0, false) == Progression.MAX_RUN_XP)
	ok("finishing a level gives XP", Progression.runXp(4, true, 0, false) == 70)
end

-- Loot boxes
do
	local rides, shards, legend = 0, 0, 0
	for box = 1, 3000 do
		local r = Progression.reward(123456, box)
		local again = Progression.reward(123456, box)
		assert(r.kind == again.kind, "reward not deterministic")
		if r.kind == "ride" then
			rides += 1
			local v = Vehicles.get(r.id) :: Vehicles.Vehicle
			assert(v and r.id ~= Vehicles.STARTER_ID, "bad ride reward")
			assert(v.rarity ~= "Secret", "secret rides never come from loot boxes")
			assert(not v.noBox, `{r.id} is only sold, never in a box`)
			if v.rarity == "Legendary" then
				legend += 1
			end
		else
			assert(r.amount >= Progression.SHARDS_MIN and r.amount <= Progression.SHARDS_MAX, "shard amount")
			shards += 1
		end
	end
	print(string.format("      %d%% rides, %.1f%% legendary", rides / 30, legend / 30))
	ok("boxes mostly give shards, sometimes rides", rides > 600 and rides < 1200)
	ok("legendary rides from boxes are rare", legend > 0 and legend < 60)
	-- Mythics: possible, but really rare. Counted over many players' first 40 boxes.
	local mythics, golds, boxes = 0, 0, 0
	local which: { [string]: boolean } = {}
	local rides2, repainted = 0, 0
	local kinds: { [string]: boolean } = {}
	for user = 1, 5000 do
		for box = 1, 40 do
			local r = Progression.reward(1e6 + user * 7919, box)
			boxes += 1
			local v = if r.kind == "ride" then Vehicles.get(r.id) else nil
			if v then
				rides2 += 1
				if v.recolorOf then
					repainted += 1
					kinds[v.id] = true
				end
			end
			if v and v.rarity == "Mythic" then
				mythics += 1
				which[Vehicles.baseId(v.id)] = true
			elseif v and v.rarity == "Legendary" then
				golds += 1
			end
		end
	end
	print(string.format("      1 box in %.0f is mythic, 1 in %.0f legendary", boxes / mythics, boxes / golds))
	print(string.format("      %.1f%% of box rides are recolors, 1 box in %.0f", 100 * repainted / rides2, boxes / repainted))
	ok("1 box ride in 10 is a recolor", math.abs(repainted / rides2 - Recolors.BOX_CHANCE) < 0.01)
	for _, r in Vehicles.RECOLORS do
		assert(r.noBox or kinds[r.id], `{r.id} never drops`)
	end
	ok("about 1 box in 370 holds a mythic", boxes / mythics > 300 and boxes / mythics < 460)
	ok("mythics are rarer than legendaries", mythics < golds)
	ok("either mythic can drop", which.dreadwake and which.jadewyrm)
	for _, rarity in Vehicles.RARITY_ORDER do
		assert((Progression.DUPLICATE[rarity] or 0) > 0, `a duplicate {rarity} pays nothing`)
	end
	-- The frozen v0.78 pool: these answers must never change, or old boxes are re-rolled.
	local sum = 0
	for box = 1, 200 do
		local r = Progression.oldReward(123456, box)
		if r.kind == "shards" then
			sum = (sum * 31 + r.amount) % 1000003
		else
			for i = 1, #r.id do
				sum = (sum * 31 + string.byte(r.id, i)) % 1000003
			end
		end
	end
	ok(`old box prizes are frozen ({sum})`, sum == 225700)
	local same = 0
	for box = 1, 50 do
		local a, b = Progression.reward(1, box), Progression.reward(2, box)
		if a.kind == b.kind and (a :: any).amount == (b :: any).amount and (a :: any).id == (b :: any).id then
			same += 1
		end
	end
	ok("different players get different boxes", same < 40)
end

-- Win animations: unique ids, look-up works, and each dearer and no less rare than the last.
local seenFx: { [string]: boolean } = {}
local lastPrice, lastRank = 0, 0
local seasonalFx = 0
local function at(month: number, day: number): number
	return os.time({ year = 2027, month = month, day = day, hour = 12 })
end
for _, a in WinAnims.LIST do
	assert(not seenFx[a.id], `duplicate win animation {a.id}`)
	seenFx[a.id] = true
	assert(WinAnims.get(a.id) == a, `get {a.id}`)
	local rank = table.find(Vehicles.RARITY_ORDER, a.rarity)
	if a.season then
		seasonalFx += 1
		assert(rank and rank >= 1 and a.price > 0 and Season.DATES[a.season], `{a.id} has a rarity, a price and a season`)
		assert(WinAnims.isSold(a, at(12, 25)) and WinAnims.isSold(a, at(1, 6)), `{a.id} is sold over Christmas`)
		assert(not WinAnims.isSold(a, at(1, 7)) and not WinAnims.isSold(a, at(7, 1)), `{a.id} is not sold the rest of the year`)
		continue
	end
	assert(WinAnims.isSold(a, at(7, 1)), `{a.id} is sold all year`)
	assert(rank and rank >= lastRank, `{a.id} is less rare than a cheaper one`)
	assert(a.price > lastPrice * 1.2, `{a.id} should clearly cost more than the one before`)
	lastPrice, lastRank = a.price, rank
end
ok("win animations are unique", #WinAnims.LIST == 13 and seasonalFx == 2)
ok("win animations get steadily dearer and rarer", lastRank == table.find(Vehicles.RARITY_ORDER, "Mythic" :: Vehicles.Rarity))
ok("unknown win animation is nil", WinAnims.get("nope") == nil and WinAnims.get("") == nil)
