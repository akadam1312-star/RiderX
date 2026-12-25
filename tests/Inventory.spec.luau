--!strict
-- Inventory lists and the shop's "?" for locked secret rides.

local Inventory = require("../src/shared/Inventory")
local Vehicles = require("../src/shared/Vehicles")
local WinAnims = require("../src/shared/WinAnims")

print("Inventory")

local secrets: { Vehicles.Vehicle } = {}
local normal: Vehicles.Vehicle? = nil
for _, v in Vehicles.LIST do
	if v.rarity == "Secret" then
		table.insert(secrets, v)
	elseif v.id ~= Vehicles.STARTER_ID and not normal then
		normal = v
	end
end
assert(#secrets > 0, "expected some secret rides")
local other = normal :: Vehicles.Vehicle

-- Every secret ride is a "?" until owned; other rides never are.
for _, v in secrets do
	assert(Inventory.isMystery(v, {}), v.id .. " should be hidden")
	assert(not Inventory.isMystery(v, { v.id }), v.id .. " owned should show")
end
assert(not Inventory.isMystery(other, {}), "normal rides are never hidden")
-- A secret ride added later is hidden too (goes by rarity, not a list of ids).
local future = table.clone(secrets[1])
future.id = "someFutureSecret"
assert(Inventory.isMystery(future, {}), "new secret rides hide automatically")

-- Rides: starter always, unknown ids skipped, secret rides last, Common before Rare.
local fresh = Inventory.rides({})
assert(#fresh == 1 and fresh[1].id == Vehicles.STARTER_ID, "new player has just the starter")
local all: { string } = { "notARide" }
for _, v in Vehicles.LIST do
	table.insert(all, v.id)
end
local full = Inventory.rides(all)
assert(#full == #Vehicles.LIST, "every ride listed once")
local seenSecret = false
local lastRank = 0
for _, v in full do
	local rank = table.find(Vehicles.RARITY_ORDER, v.rarity) or 99
	assert(rank >= lastRank, "rides sorted by rarity: " .. v.id)
	lastRank = rank
	if v.rarity == "Secret" then
		seenSecret = true
	else
		assert(not seenSecret, "secret rides come last")
	end
end
local mixed = Inventory.rides({ secrets[1].id, other.id })
assert(#mixed == 3 and mixed[3].id == secrets[1].id, "secret after normal rides")

-- Wins: plain win first, then owned in shop order, unknown ids skipped.
local w = Inventory.wins({})
assert(#w == 1 and w[1] == Inventory.BASIC_WIN, "plain win always there")
local last = WinAnims.LIST[#WinAnims.LIST].id
local first = WinAnims.LIST[1].id
local w2 = Inventory.wins({ last, "nope", first })
assert(#w2 == 3 and w2[2] == first and w2[3] == last, "wins in shop order")

-- Skins: the classic look first, then owned in shop order.
local s = Inventory.skins({ "goop", "nope", "water" })
assert(#s == 3 and s[1] == "" and s[2] == "water" and s[3] == "goop", "skins in shop order")
assert(#Inventory.skins({}) == 1, "classic look always there")
local _, always = Inventory.skinCount({})
local have, withChristmas = Inventory.skinCount({ "goop", "christmas", "nope" })
assert(have == 2 and withChristmas == always + 1, "a seasonal skin only counts once it's yours")

-- Christmas rides only count towards the total once you have one.
local function yearRound(list: { Vehicles.Vehicle }): number
	local n = 0
	for _, v in list do
		n += if v.season then 0 else 1
	end
	return n
end
assert(yearRound(Vehicles.LIST) < #Vehicles.LIST, "there are seasonal rides")
for _, id in { "krampus", "krampus-frostbite" } do
	local have, total = Inventory.counts({ id }, {})
	assert(have == 2 and total == yearRound(Vehicles.LIST) + 1, `owning {id} makes room for it in the count`)
end

local r, rt, f, ft = Inventory.counts({ other.id }, { first })
assert(r == 2 and rt == yearRound(Vehicles.LIST) and f == 1 and ft == #WinAnims.LIST - 2, "counts")
local _, _, f2, ft2 = Inventory.counts({}, { "naughty" })
assert(f2 == 1 and ft2 == #WinAnims.LIST - 1, "owning a seasonal win animation makes room for it in the count")

-- Recolors: listed right after their ride, and no extra ride in the count.
do
	local r1 = Vehicles.recolorOf(other.id) :: Vehicles.Vehicle
	local both = Inventory.rides({ r1.id, other.id, secrets[1].id })
	assert(#both == 4 and both[2] == other and both[3] == r1, "a recolor sits next to its ride")
	assert(Inventory.models({ r1.id, other.id }) == 2 and Inventory.models({ r1.id }) == 2, "a ride and its recolor count once")
	local n, total = Inventory.recolors({ r1.id, other.id })
	assert(n == 1 and total == yearRound(Vehicles.RECOLORS), "recolors are counted apart")
end

print("  ok")
