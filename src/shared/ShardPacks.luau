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
}

ShardPacks.LIST = {
	{ id = "handful", name = "Handful", shards = 10, robux = 25, productId = 0 },
	{ id = "pouch", name = "Pouch", shards = 30, robux = 59, productId = 0 },
	{ id = "crate", name = "Crate", shards = 80, robux = 129, productId = 0 },
	{ id = "vault", name = "Vault", shards = 200, robux = 279, productId = 0 },
} :: { Pack }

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
