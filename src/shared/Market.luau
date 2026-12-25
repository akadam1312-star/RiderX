--!strict
-- The legendary market. Every hour three legendary rides go on sale, the same three for
-- every player on every server. Each one sold makes that ride 10% dearer for the next
-- buyer, wherever they play, until the hour is over and the next three come in.
--
-- Which three is worked out from the time alone, so no server has to tell another. How
-- many have been sold is shared by server/LegendaryMarket. Everything here is pure.
--
-- Once a day, at a random hour, a mythic takes one of the three places. That is
-- the only time mythics are sold; the climb works the same for them.
--
-- Now and then a ride comes in as its recolor (shared/Recolors) for the hour, at the same
-- starting price. It is in the stock under its own id, so everyone sees which it is.
--
-- Around Christmas (shared/Season), some hours one of the three places goes to a Christmas
-- ride instead: a legendary, or now and then a mythic. They are sold nowhere
-- else and at no other time.
--
-- Every other ride (except secret ones) is always on sale at its own price.

local Recolors = require("./Recolors")
local Season = require("./Season")
local Vehicles = require("./Vehicles")

local Market = {}

Market.ROTATE_SECONDS = 3600
Market.SLOTS = 3
Market.MYTHIC_EVERY = 24 -- a mythic is in for one hour out of this many
Market.MYTHIC_SLOT = 2 -- the place it takes: the middle one
Market.CHRISTMAS = "christmas" -- the season, and Vehicle.season of its rides
Market.CHRISTMAS_CHANCE = 0.15 -- of an hour in the season having a Christmas ride
Market.CHRISTMAS_MYTHIC = 0.4 -- of that one being a mythic, any of them as likely
Market.STEP = 1.1 -- how much dearer each sale makes the next one
-- The climb stops at this many times the starting price (reached after 17 sales).
-- Without a ceiling a busy hour would price a ride out of everyone's reach: 100 sales
-- would make it 14,000 times dearer.
Market.MAX_RISE = 5

-- How many of each ride were sold this hour, by ride id.
export type Sold = { [string]: number }
-- What the server tells clients.
export type State = { window: number, sold: Sold }

-- Is this ride sold in the market (and only there)?
function Market.isTraded(v: Vehicles.Vehicle): boolean
	return v.rarity == "Legendary" or v.rarity == "Mythic"
end

-- Is this ride always on sale at its own price?
function Market.isAlwaysSold(v: Vehicles.Vehicle): boolean
	return v.id ~= Vehicles.STARTER_ID and v.rarity ~= "Secret" and not v.recolorOf and not Market.isTraded(v)
end

-- The hour a time falls in (use workspace:GetServerTimeNow()).
function Market.window(time: number): number
	return math.floor(time / Market.ROTATE_SECONDS)
end

-- Seconds until the next three come in.
function Market.secondsLeft(time: number): number
	return Market.ROTATE_SECONDS - (time % Market.ROTATE_SECONDS)
end

-- The rides of a rarity, all year round or only of one season.
local function ofRarity(rarity: Vehicles.Rarity, season: string?): { string }
	local ids: { string } = {}
	for _, v in Vehicles.LIST do
		if v.rarity == rarity and v.season == season then
			table.insert(ids, v.id)
		end
	end
	return ids
end

local function seeded(n: number): number
	local state = n % 2147483647
	return if state <= 0 then state + 2147483646 else state
end

-- An even number from 0 to 1 for an hour; `salt` keeps different questions about the same
-- hour apart. The bit shifts matter: multiplying alone comes round at regular hours, and
-- players would soon see the pattern.
local function chance(window: number, salt: number): number
	local state = (window * 7919 + salt) % 4294967296
	for _ = 1, 4 do
		state = bit32.bxor(state, bit32.rshift(state, 15))
		state = (state * 48271 + 12345) % 4294967296
	end
	return bit32.bxor(state, bit32.rshift(state, 16)) / 4294967296
end

-- Every legendary, shuffled for one round of the market.
local function shuffled(round: number): { string }
	local ids = ofRarity("Legendary")
	local state = seeded(round * 7919 + 104729)
	for i = #ids, 2, -1 do
		state = (state * 48271) % 2147483647
		local j = 1 + state % i
		ids[i], ids[j] = ids[j], ids[i]
	end
	return ids
end

-- The mythic on sale in an hour, or nil (nearly always); maybe as its recolor (see `stock`). Each day has one mythic hour at
-- random, and the mythics take turns by the day.
function Market.mythic(window: number): string?
	local ids = ofRarity("Mythic")
	if #ids == 0 then
		return nil
	end
	local day, hour = window // Market.MYTHIC_EVERY, window % Market.MYTHIC_EVERY
	local state = seeded(day * 6151 + 15485863)
	for _ = 1, 3 do -- stir: days in a row start from nearly the same number
		state = (state * 48271) % 2147483647
	end
	return if hour == state % Market.MYTHIC_EVERY then ids[1 + day % #ids] else nil
end

-- Is the ride in this place of the hour's stock its recolor?
local function isRecolored(window: number, place: number): boolean
	local state = seeded((window * Market.SLOTS + place) * 7001 + 32452843)
	for _ = 1, 3 do
		state = (state * 48271) % 2147483647
	end
	return state / 2147483647 < Recolors.MARKET_CHANCE
end

-- The Christmas ride on sale in an hour and the place it takes, or nil (it may come as its
-- recolor, see `stock`). Never the same one two hours in a row.
function Market.christmas(window: number): (string?, number)
	local function isIn(w: number): boolean
		return Season.isOn(Market.CHRISTMAS, w * Market.ROTATE_SECONDS) and chance(w, 49979687) < Market.CHRISTMAS_CHANCE
	end
	local function wantsMythic(w: number): boolean
		return isIn(w) and chance(w, 67867967) < Market.CHRISTMAS_MYTHIC
	end
	if not isIn(window) then
		return nil, 0
	end
	local place = 1 + math.floor(chance(window, 86028121) * Market.SLOTS) % Market.SLOTS
	if Market.mythic(window) and place == Market.MYTHIC_SLOT then
		place = place % Market.SLOTS + 1 -- not in the way of the mythic of the day
	end
	local mythics = ofRarity("Mythic", Market.CHRISTMAS)
	if #mythics > 0 and wantsMythic(window) and not wantsMythic(window - 1) then
		return mythics[1 + math.floor(chance(window, 198491317) * #mythics) % #mythics], place
	end
	-- Any of them, but when several hours in a row have one they take turns.
	local ids = ofRarity("Legendary", Market.CHRISTMAS)
	local first = window
	while isIn(first - 1) do
		first -= 1
	end
	return ids[1 + (math.floor(chance(first, 141650939) * #ids) + window - first) % #ids], place
end

-- Ride ids on sale in an hour, recolors under their own. Legendaries are dealt from a shuffled deck, so none comes
-- back before every other one has had a turn, and never two hours in a row. When a mythic is in,
-- the legendary whose place it takes sits that turn out.
function Market.stock(window: number): { string }
	local hours = math.max(1, #ofRarity("Legendary") // Market.SLOTS) -- how many hours one deck lasts
	local round, hour = window // hours, window % hours
	local deck = shuffled(round)
	if hours >= 3 then
		-- A new deck may not open with what the old one just ended on: swap those with cards
		-- from the middle. (The last hour is never touched, so this can look back safely.)
		local before = shuffled(round - 1)
		local last = (hours - 1) * Market.SLOTS
		local function justSold(id: string): boolean
			local at = table.find(before, id) :: number
			return at > last and at <= last + Market.SLOTS
		end
		local spare = Market.SLOTS + 1
		for i = 1, Market.SLOTS do
			if justSold(deck[i]) then
				while justSold(deck[spare]) do
					spare += 1
				end
				deck[i], deck[spare] = deck[spare], deck[i]
				spare += 1
			end
		end
	end
	local stock = table.move(deck, hour * Market.SLOTS + 1, math.min(#deck, (hour + 1) * Market.SLOTS), 1, {})
	local mythic = Market.mythic(window)
	if mythic then
		stock[Market.MYTHIC_SLOT] = mythic
	end
	local christmas, at = Market.christmas(window)
	if christmas then
		stock[at] = christmas
	end
	for place, id in stock do
		local recolor = Vehicles.recolorOf(id)
		if recolor and isRecolored(window, place) then
			stock[place] = recolor.id
		end
	end
	return stock
end

-- What a traded ride costs after `sold` of them went this hour.
function Market.price(id: string, sold: number): number
	local v = Vehicles.get(id)
	local base = if v then v.price else 0
	-- Capping the count too keeps the power from overflowing.
	local rise = math.min(Market.STEP ^ math.clamp(sold, 0, 1000), Market.MAX_RISE)
	return math.floor(base * rise + 0.5)
end

-- Sell one more, if it still costs no more than `most` (the price the buyer saw).
-- Returns the new counts, or nil if it got dearer, and the price either way.
function Market.sell(sold: Sold, id: string, most: number): (Sold?, number)
	local count = sold[id] or 0
	local price = Market.price(id, count)
	if price > most then
		return nil, price
	end
	local after = table.clone(sold)
	after[id] = count + 1
	return after, price
end

-- Put one back (the sale fell through).
function Market.unsell(sold: Sold, id: string): Sold
	local after = table.clone(sold)
	after[id] = math.max(0, (after[id] or 0) - 1)
	return after
end

-- Counts read from the shared store, keeping only what makes sense.
function Market.cleanSold(value: unknown): Sold
	local out: Sold = {}
	if typeof(value) == "table" then
		for id, n in value :: { [any]: any } do
			if typeof(id) == "string" and Vehicles.get(id) and typeof(n) == "number" and n == n and n > 0 then
				out[id] = math.floor(math.min(n, 1e6))
			end
		end
	end
	return out
end

return Market
