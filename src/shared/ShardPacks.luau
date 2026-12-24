--!strict
-- Shard packs sold for Robux. Each one is a developer product made on the Creator Hub
-- (Monetization > Developer Products); paste its id below. A pack with id 0 shows as
-- COMING SOON and can't be bought.
--
-- The price players pay is the one set on the Creator Hub, and the shop shows that one.
-- `robux` is only what's shown until it has loaded.
--
-- Never remove a pack or its product id once it has been sold: a purchase that hasn't
-- been handed out yet needs it. To stop selling one, take it off sale on the Creator Hub.

local ShardPacks = {}

export type Pack = {
	id: string,
	name: string,
	shards: number,
	robux: number,
	productId: number,
	tag: string?, -- a ribbon on its card
}

-- What they are measured against: a legendary starts at 250 shards an hour and climbs, and
-- win animations run from 40 to 600. The small pack is for topping up, the crate buys
-- a fresh legendary outright, and every step up gives more shards per Robux.
ShardPacks.LIST = {
	{ id = "handful", name = "Handful", shards = 50, robux = 49, productId = 3751653027 },
	{ id = "pouch", name = "Pouch", shards = 130, robux = 99, productId = 3751653373 },
	{ id = "crate", name = "Crate", shards = 375, robux = 249, productId = 3751654005, tag = "A LEGENDARY'S WORTH" },
	{ id = "vault", name = "Vault", shards = 850, robux = 499, productId = 3751654887, tag = "BEST VALUE" },
} :: { Pack }

-- How many per cent more shards per Robux a pack gives than the smallest one.
function ShardPacks.bonus(pack: Pack): number
	local first = ShardPacks.LIST[1]
	return math.floor(((pack.shards / pack.robux) / (first.shards / first.robux) - 1) * 100)
end

-- The smallest pack that covers `missing` shards (the biggest one if none does).
function ShardPacks.covering(missing: number): Pack
	for _, p in ShardPacks.LIST do
		if p.shards >= missing then
			return p
		end
	end
	return ShardPacks.LIST[#ShardPacks.LIST]
end

function ShardPacks.get(id: string): Pack?
	for _, p in ShardPacks.LIST do
		if p.id == id then
			return p
		end
	end
	return nil
end

function ShardPacks.byProduct(productId: number): Pack?
	for _, p in ShardPacks.LIST do
		if p.productId ~= 0 and p.productId == productId then
			return p
		end
	end
	return nil
end

return ShardPacks
