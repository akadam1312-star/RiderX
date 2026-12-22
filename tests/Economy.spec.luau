--!strict
-- Shop rotation, player levels and loot boxes.

local Progression = require("../src/shared/Progression")
local ShopStock = require("../src/shared/ShopStock")
local Vehicles = require("../src/shared/Vehicles")
local WinAnims = require("../src/shared/WinAnims")

print("Economy")

local function ok(name: string, cond: boolean)
	if not cond then
		error(`FAILED: {name}`, 0)
	end
	print(`  ok  {name}`)
end

-- Shop stock
local seenLegendary, minItems, total = 0, math.huge, 0
for w = 1, 2000 do
	local stock = ShopStock.stock(w)
	minItems = math.min(minItems, #stock)
	total += #stock
	for _, id in stock do
		local v = Vehicles.get(id) :: Vehicles.Vehicle
		assert(v and id ~= Vehicles.STARTER_ID, `bad stock item {id}`)
		assert(v.rarity ~= "Secret", `secret ride {id} in the shop`)
		if v.rarity == "Legendary" then
			seenLegendary += 1
		end
	end
	assert(table.concat(stock, ",") == table.concat(ShopStock.stock(w), ","), "stock not deterministic")
end
ok("stock is deterministic and never near-empty", minItems >= ShopStock.MIN_ITEMS)
print(string.format("      avg %.1f rides per restock, a legendary in stock %.0f%% of restocks", total / 2000, seenLegendary / 20))
ok("legendaries are rare in the shop", seenLegendary > 0 and seenLegendary < 2000 * 0.25)
ok("stock rotates every 10 minutes", ShopStock.window(599) == 0 and ShopStock.window(600) == 1)
ok("countdown", ShopStock.secondsLeft(590) == 10)
do
	local w = 777
	local onlyBefore: string? = nil
	for _, id in ShopStock.stock(w - 1) do
		if not table.find(ShopStock.stock(w), id) then
			onlyBefore = id
		end
	end
	if onlyBefore then
		local t = w * 600
		ok("a click just before a restock still counts", ShopStock.inStock(onlyBefore, t + 3))
		ok("but not long after", not ShopStock.inStock(onlyBefore, t + 60))
	end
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

-- Win animations: unique ids, look-up works, and dearer than any ride.
local maxRide = 0
for _, v in Vehicles.LIST do
	maxRide = math.max(maxRide, v.price)
end
local seenFx: { [string]: boolean } = {}
for _, a in WinAnims.LIST do
	assert(not seenFx[a.id], `duplicate win animation {a.id}`)
	seenFx[a.id] = true
	assert(WinAnims.get(a.id) == a, `get {a.id}`)
end
ok("win animations are unique", #WinAnims.LIST == 9)
for _, a in WinAnims.LIST do
	assert(a.price > maxRide, `{a.id} should cost more than any ride`)
end
ok("win animations cost more than any ride", true)
ok("unknown win animation is nil", WinAnims.get("nope") == nil and WinAnims.get("") == nil)
