--!strict
-- The legendary market. Every hour three legendary rides go on sale, the same three for
-- every player on every server. Each one sold makes that ride 10% dearer for the next
-- buyer, wherever they play, until the hour is over and the next three come in.
--
-- Which three is worked out from the time alone, so no server has to tell another. How
-- many have been sold is shared by server/LegendaryMarket. Everything here is pure.
--
-- Every other ride (except secret ones) is always on sale at its own price.

local Vehicles = require("./Vehicles")

local Market = {}

Market.ROTATE_SECONDS = 3600
Market.SLOTS = 3
Market.STEP = 1.1 -- how much dearer each sale makes the next one
-- The climb stops at this many times the starting price (reached after about 25 sales).
-- Without a ceiling a busy hour would price a ride out of everyone's reach: 100 sales
-- would make it 14,000 times dearer.
Market.MAX_RISE = 10

-- How many of each ride were sold this hour, by ride id.
export type Sold = { [string]: number }
-- What the server tells clients.
export type State = { window: number, sold: Sold }

-- Is this ride sold in the market (and only there)?
function Market.isTraded(v: Vehicles.Vehicle): boolean
	return v.rarity == "Legendary"
end

-- Is this ride always on sale at its own price?
function Market.isAlwaysSold(v: Vehicles.Vehicle): boolean
	return v.id ~= Vehicles.STARTER_ID and v.rarity ~= "Secret" and not Market.isTraded(v)
end

-- The hour a time falls in (use workspace:GetServerTimeNow()).
function Market.window(time: number): number
	return math.floor(time / Market.ROTATE_SECONDS)
end

-- Seconds until the next three come in.
function Market.secondsLeft(time: number): number
	return Market.ROTATE_SECONDS - (time % Market.ROTATE_SECONDS)
end

local function traded(): { string }
	local ids: { string } = {}
	for _, v in Vehicles.LIST do
		if Market.isTraded(v) then
			table.insert(ids, v.id)
		end
	end
	return ids
end

-- Every traded ride, shuffled for one round of the market.
local function shuffled(round: number): { string }
	local ids = traded()
	local state = (round * 7919 + 104729) % 2147483647
	if state <= 0 then
		state += 2147483646
	end
	for i = #ids, 2, -1 do
		state = (state * 48271) % 2147483647
		local j = 1 + state % i
		ids[i], ids[j] = ids[j], ids[i]
	end
	return ids
end

-- Ride ids on sale in an hour. They are dealt from a shuffled deck, so nothing comes back
-- before every other ride has had a turn, and never two hours in a row.
function Market.stock(window: number): { string }
	local hours = math.max(1, #traded() // Market.SLOTS) -- how many hours one deck lasts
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
	return table.move(deck, hour * Market.SLOTS + 1, math.min(#deck, (hour + 1) * Market.SLOTS), 1, {})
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
