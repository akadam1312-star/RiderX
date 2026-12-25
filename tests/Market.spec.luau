--!strict
-- The hourly legendary market: which three are in, and how prices climb.

local Market = require("../src/shared/Market")
local Recolors = require("../src/shared/Recolors")
local Vehicles = require("../src/shared/Vehicles")

print("Market")

local function ok(name: string, cond: boolean)
	if not cond then
		error(`FAILED: {name}`, 0)
	end
	print(`  ok  {name}`)
end

local Season = require("../src/shared/Season")

local traded, legendaries = 0, 0
for _, v in Vehicles.LIST do
	if Market.isTraded(v) then
		traded += 1
		legendaries += if v.rarity == "Legendary" and not v.season then 1 else 0
		assert((v.rarity == "Legendary" or v.rarity == "Mythic") and not Market.isAlwaysSold(v), `{v.id} is sold in two places`)
	elseif v.rarity == "Secret" or v.id == Vehicles.STARTER_ID then
		assert(not Market.isAlwaysSold(v), `{v.id} must not be for sale`)
	else
		assert(Market.isAlwaysSold(v), `{v.id} can't be bought anywhere`)
	end
end
ok("every ride is sold in exactly one place, or not at all", traded >= 3 * Market.SLOTS)

-- Stock
local seen: { [string]: number } = {}
local HOURS = 3000
local start = Market.window(1.77e9) -- about now
local before: { string } = {}
local recolored = 0
for w = start, start + HOURS - 1 do
	local stock = Market.stock(w)
	assert(#stock == Market.SLOTS, `hour {w} has {#stock} rides`)
	assert(table.concat(stock, ",") == table.concat(Market.stock(w), ","), "stock not deterministic")
	for i, id in stock do
		local v = Vehicles.get(id) :: Vehicles.Vehicle
		assert(v and Market.isTraded(v) and not v.season, `{id} doesn't belong in the market now`)
		assert(table.find(stock, id) == i, `{id} is in twice`)
		if v.recolorOf then
			recolored += 1
		end
		id = Vehicles.baseId(id)
		stock[i] = id -- the rules below are about the ride, whatever colour it's in
		assert(not table.find(before, id), `{id} is in two hours in a row`)
		seen[id] = (seen[id] or 0) + 1
	end
	before = stock
end
print(string.format("      %.1f%% of the stock is a recolor", 100 * recolored / (HOURS * Market.SLOTS)))
ok("about 5% of the stock is a recolor", math.abs(recolored / (HOURS * Market.SLOTS) - Recolors.MARKET_CHANCE) < 0.01)
for _, r in Vehicles.RECOLORS do
	assert(not Market.isAlwaysSold(r), `{r.id} must not be for sale outside the market`)
	assert(Market.price(r.id, 0) == (Vehicles.get(Vehicles.baseId(r.id)) :: Vehicles.Vehicle).price, `{r.id} starts at its ride's price`)
end
ok("recolors are only sold when they're in the market", true)
ok("three new rides every hour, never the same one twice running", true)
for _, v in Vehicles.LIST do
	if v.rarity == "Legendary" and not v.season then
		local share = (seen[v.id] or 0) / HOURS
		assert(math.abs(share - Market.SLOTS / legendaries) < 0.03, `{v.id} is in {share} of the hours`)
	end
end
ok("every legendary gets its fair share of hours", true)
do
	local hoursUsed: { [number]: boolean } = {}
	local different, last, mythicRecolors = 0, "", 0
	local firstDay = start // Market.MYTHIC_EVERY
	for day = firstDay, firstDay + 199 do
		local found = 0
		for hour = 0, Market.MYTHIC_EVERY - 1 do
			local w = day * Market.MYTHIC_EVERY + hour
			local mythic = Market.mythic(w)
			for i, id in Market.stock(w) do
				local isMythic = (Vehicles.get(id) :: Vehicles.Vehicle).rarity == "Mythic"
				assert(isMythic == (mythic == Vehicles.baseId(id)), `{id} is in at the wrong time`)
				if isMythic then
					found += 1
					local base = Vehicles.baseId(id)
					assert(i == Market.MYTHIC_SLOT and base ~= last, "mythics take turns in the middle")
					last = base
					if base ~= id then
						mythicRecolors += 1
					end
				end
			end
			if mythic and not hoursUsed[hour] then
				hoursUsed[hour] = true
				different += 1
			end
		end
		assert(found == 1, `{found} mythic hours in a day`)
	end
	ok("a mythic is in for one hour a day, at any time of day", different >= 20)
	ok(`mythics can be in as a recolor ({mythicRecolors} days in 200)`, mythicRecolors > 0 and mythicRecolors < 25)
	ok("mythics start at 800 and climb too", Market.price(last, 0) == 800 and Market.price(last, 1) == 880)
end

-- Christmas
do
	local function at(y: number, m: number, d: number, h: number): number
		return os.time({ year = y, month = m, day = d, hour = h, min = 0, sec = 0 })
	end
	local function isOn(m: number, d: number, h: number): boolean
		return Season.isOn("christmas", at(2026, m, d, h))
	end
	ok("Christmas is on from December 1 to January 6", isOn(12, 1, 0) and isOn(12, 31, 23) and isOn(1, 1, 0) and isOn(1, 6, 23))
	ok("and at no other time", not isOn(11, 30, 23) and not isOn(1, 7, 0) and not isOn(7, 1, 12) and not Season.isOn("nope", at(2026, 12, 25, 0)))

	local hours, hit, times = 0, 0, {} :: { [string]: number }
	local places = { 0, 0, 0 }
	for year = 2026, 2035 do
		local previous = ""
		for w = Market.window(at(year, 11, 25, 0)), Market.window(at(year + 1, 1, 12, 0)) do
			local on = Season.isOn("christmas", w * Market.ROTATE_SECONDS)
			hours += if on then 1 else 0
			local found = ""
			local stock = Market.stock(w)
			assert(#stock == Market.SLOTS, "always three")
			for i, id in stock do
				local v = Vehicles.get(id) :: Vehicles.Vehicle
				if v.season then
					assert(on and found == "", `{id} is in at the wrong time, or not alone`)
					found = Vehicles.baseId(id)
					hit += 1
					places[i] += 1
					times[found] = (times[found] or 0) + 1
				end
			end
			assert(found == "" or found ~= previous, `{found} is in two hours in a row`)
			previous = found
			local mythic = Market.mythic(w)
			assert(not mythic or Vehicles.baseId(stock[Market.MYTHIC_SLOT]) == mythic, "the mythic of the day keeps its place")
		end
	end
	local share = hit / hours
	print(string.format("      %.1f%% of Christmas hours have a Christmas ride", share * 100))
	ok("about 15% of the hours around Christmas have one", math.abs(share - Market.CHRISTMAS_CHANCE) < 0.015)
	ok("in any of the three places", places[1] > 200 and places[2] > 200 and places[3] > 200)
	for _, v in Vehicles.LIST do
		if v.season then
			local n = (times[v.id] or 0) / hit
			assert(v.noBox and Market.isTraded(v) and not Market.isAlwaysSold(v), `{v.id} is only sold at Christmas`)
			assert(if v.rarity == "Mythic" then math.abs(n - Market.CHRISTMAS_MYTHIC / 2) < 0.05 else n > 0.25, `{v.id} is {n} of them`)
		end
	end
	ok("each of the two mythics is rarer than a legendary, the others take turns", true)
end
ok("a window is an hour", Market.window(3599) == 0 and Market.window(3600) == 1 and Market.secondsLeft(3590) == 10)

-- Prices
local id = Market.stock(start)[1] -- the first place is always a legendary
local base = (Vehicles.get(id) :: Vehicles.Vehicle).price
ok("legendaries start at 250", base == 250)
ok("starts at the list price", Market.price(id, 0) == base)
ok("each sale adds 10%", Market.price(id, 1) == math.floor(base * 1.1 + 0.5) and Market.price(id, 2) == math.floor(base * 1.21 + 0.5))
local last = 0
for n = 0, 200 do
	local p = Market.price(id, n)
	assert(p % 1 == 0 and (p > last or p == base * Market.MAX_RISE), `price stuck at {p} after {n} sales`)
	last = p
end
ok("climbs with every sale up to the ceiling", last == base * Market.MAX_RISE)
ok("absurd counts are fine", Market.price(id, 1e6) == base * Market.MAX_RISE)

-- Sales
do
	local none: Market.Sold = {}
	local one, paid = Market.sell(none, id, base)
	assert(one)
	ok("a sale counts one and charges the current price", one[id] == 1 and paid == base and none[id] == nil)
	local two, now = Market.sell(one, id, base)
	ok("nobody pays more than the price they saw", two == nil and now == Market.price(id, 1))
	local again = Market.sell(one, id, now)
	ok("at the new price it goes through", again ~= nil and again[id] == 2)
	ok("a sale that falls through is put back", Market.unsell(one, id)[id] == 0 and Market.unsell({}, id)[id] == 0)
	local other = Market.stock(start)[2]
	ok("each ride has its own price", Market.price(other, one[other] or 0) == base)
end
do
	local clean = Market.cleanSold({ [id] = 2.5, nope = 4, [Market.stock(start)[2]] = 0 / 0, [3] = 1 })
	local n = 0
	for _ in clean do
		n += 1
	end
	ok("junk counts are dropped", n == 1 and clean[id] == 2)
	ok("no counts yet is fine", next(Market.cleanSold(nil)) == nil)
end
