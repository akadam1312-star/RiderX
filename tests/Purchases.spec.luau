--!strict
-- Shard packs and handing out Robux purchases exactly once.

local Receipts = require("../src/server/Receipts")
local ShardPacks = require("../src/shared/ShardPacks")
local Vehicles = require("../src/shared/Vehicles")

print("Purchases")

local function ok(name: string, cond: boolean)
	if not cond then
		error(`FAILED: {name}`, 0)
	end
	print(`  ok  {name}`)
end

-- Packs
do
	local ids: { [string]: boolean } = {}
	local products: { [number]: boolean } = {}
	local lastRate = math.huge
	for _, p in ShardPacks.LIST do
		assert(not ids[p.id], `duplicate pack {p.id}`)
		ids[p.id] = true
		assert(p.shards > 0 and p.shards % 1 == 0 and p.robux > 0, `bad pack {p.id}`)
		assert(p.productId == 0 or not products[p.productId], `product id used twice: {p.id}`)
		products[p.productId] = true
		assert(p.robux / p.shards < lastRate, `{p.id} should be better value than the pack before it`)
		lastRate = p.robux / p.shards
		assert(ShardPacks.get(p.id) == p, `get {p.id}`)
	end
	ok("packs are valid and bigger ones are better value", true)
	-- The products on the Creator Hub: a mix-up here would hand out the wrong amount.
	for productId, shards in { [3751653027] = 50, [3751653373] = 130, [3751654005] = 375, [3751654887] = 850 } do
		local pack = ShardPacks.byProduct(productId)
		assert(pack and pack.shards == shards, `product {productId} should give {shards} shards`)
	end
	ok("every product on the Creator Hub gives the shards it was sold as", true)
	ok("a pack that isn't set up never matches a receipt", ShardPacks.byProduct(0) == nil)
	ok("unknown pack is nil", ShardPacks.get("nope") == nil)
	ok("the first pack is the yardstick", ShardPacks.bonus(ShardPacks.LIST[1]) == 0 and ShardPacks.bonus(ShardPacks.LIST[2]) > 0)
	ok(
		"the smallest pack that covers a gap",
		ShardPacks.covering(1) == ShardPacks.LIST[1]
			and ShardPacks.covering(ShardPacks.LIST[1].shards + 1) == ShardPacks.LIST[2]
			and ShardPacks.covering(1e6) == ShardPacks.LIST[#ShardPacks.LIST]
	)
	local legendary = (Vehicles.get("vortex") :: Vehicles.Vehicle).price
	for _, p in ShardPacks.LIST do
		local tagged = p.tag == "A LEGENDARY'S WORTH"
		assert(tagged == (p == ShardPacks.covering(legendary)), `wrong legendary ribbon on {p.id}`)
	end
	ok("the legendary ribbon is on the smallest pack that buys a fresh one", ShardPacks.covering(legendary).shards >= legendary)
end

-- A pretend DataStore.
local saved: { [number]: any } = {}
local online = true
local function update(userId: number, transform: (unknown) -> Receipts.Stored): (boolean, unknown)
	if not online then
		return false, nil
	end
	saved[userId] = transform(saved[userId])
	return true, saved[userId]
end
local function shardsFor(productId: number): number?
	return if productId == 111 then 80 else nil
end
local function receipt(purchase: any, product: any, player: any): { [string]: any }
	return { PurchaseId = purchase, ProductId = product, PlayerId = player }
end
local function total(userId: number): number
	return Receipts.total(Receipts.read(saved[userId]))
end

local first = Receipts.process(receipt("a", 111, 7), shardsFor, update)
ok("a purchase pays out", first.granted and first.isNew and first.shards == 80 and total(7) == 80)
local again = Receipts.process(receipt("a", 111, 7), shardsFor, update)
ok("the same receipt again is confirmed but pays nothing", again.granted and not again.isNew and total(7) == 80)
Receipts.process(receipt("b", 111, 7), shardsFor, update)
ok("buying the same pack twice pays twice", total(7) == 160)
ok("other players get nothing", total(8) == 0)

online = false
local down = Receipts.process(receipt("c", 111, 7), shardsFor, update)
ok("not confirmed when it couldn't be saved", not down.granted and total(7) == 160)
online = true
local retry = Receipts.process(receipt("c", 111, 7), shardsFor, update)
ok("and pays out when Roblox sends it again", retry.granted and retry.isNew and total(7) == 240)

ok("unknown products are left open", not Receipts.process(receipt("d", 999, 7), shardsFor, update).granted)
ok("malformed receipts are left open", not Receipts.process(receipt(nil, 111, 7), shardsFor, update).granted
	and not Receipts.process(receipt("e", nil, 7), shardsFor, update).granted
	and not Receipts.process(receipt("e", 111, nil), shardsFor, update).granted
	and total(7) == 240)

-- A save that has to run again because another server got in first.
do
	local calls = 0
	local out = Receipts.process(receipt("r", 111, 9), shardsFor, function(_: number, transform)
		calls += 1
		transform(nil)
		calls += 1
		return true, transform({ v = 1, receipts = { r = 80 } })
	end)
	ok("two servers handling one receipt pay once", calls == 2 and out.granted and not out.isNew
		and Receipts.total(out.ledger or {}) == 80)
end

-- Later price or size changes don't touch what was already bought.
do
	local bigger = Receipts.process(receipt("a", 111, 7), function()
		return 500
	end, update)
	ok("old purchases keep their size", bigger.granted and total(7) == 240)
end

ok("damaged data is ignored", Receipts.total(Receipts.read({ receipts = { a = "x", b = -5, c = 0 / 0, d = 10 } })) == 10
	and Receipts.total(Receipts.read(nil)) == 0
	and Receipts.total(Receipts.read("junk")) == 0)
ok("merging ledgers never counts a purchase twice", Receipts.total(Receipts.merge({ a = 10, b = 5 }, { b = 5, c = 1 })) == 16)
