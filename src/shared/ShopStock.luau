--!strict
-- The shop's rotating stock. Every ROTATE_SECONDS the stock changes, the same for every
-- player on every server: it's worked out from the time window number alone, so no
-- server has to tell another. Commons are usually in; legendaries rarely.

local Vehicles = require("./Vehicles")

local ShopStock = {}

ShopStock.ROTATE_SECONDS = 600
ShopStock.MIN_ITEMS = 3
-- Chance a ride of each rarity is in a given restock. Mythics never leave the shop.
ShopStock.CHANCE = { Common = 0.7, Rare = 0.35, Epic = 0.15, Legendary = 0.05, Mythic = 1 } :: { [Vehicles.Rarity]: number }

-- Restock number for a time in seconds (use workspace:GetServerTimeNow()).
function ShopStock.window(time: number): number
	return math.floor(time / ShopStock.ROTATE_SECONDS)
end

-- Seconds until the next restock.
function ShopStock.secondsLeft(time: number): number
	return ShopStock.ROTATE_SECONDS - (time % ShopStock.ROTATE_SECONDS)
end

-- Ride ids on sale in a window, in Vehicles.LIST order. The starter and secret rides
-- (achievement rewards) are never sold.
function ShopStock.stock(window: number): { string }
	local state = (window * 7919 + 104729) % 2147483647
	if state <= 0 then
		state += 2147483646
	end
	local function rand(): number
		state = (state * 48271) % 2147483647
		return state / 2147483647
	end
	local out: { string } = {}
	local commons: { string } = {}
	for _, v in Vehicles.LIST do
		local roll = rand() -- always draw, so one ride's result doesn't shift the others
		if v.id ~= Vehicles.STARTER_ID and v.rarity ~= "Secret" then
			if roll < ShopStock.CHANCE[v.rarity] then
				table.insert(out, v.id)
			elseif v.rarity == "Common" then
				table.insert(commons, v.id)
			end
		end
	end
	-- Never a near-empty shop: top up with commons that missed.
	while #out < ShopStock.MIN_ITEMS and #commons > 0 do
		table.insert(out, table.remove(commons, 1 + math.floor(rand() * #commons) % #commons) :: string)
	end
	return out
end

-- Is a ride on sale at `time`? A few seconds of grace after a restock, so a click
-- made just before the change still goes through.
function ShopStock.inStock(id: string, time: number): boolean
	local w = ShopStock.window(time)
	if table.find(ShopStock.stock(w), id) then
		return true
	end
	return ShopStock.window(time - 10) ~= w and table.find(ShopStock.stock(w - 1), id) ~= nil
end

return ShopStock
