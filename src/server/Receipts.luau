--!strict
-- The rules for handing out Robux purchases, kept free of Roblox services so they can
-- be tested. A player's ledger maps each purchase id to the shards it gave. Roblox can
-- send the same receipt more than once, even to two servers at the same time; since a
-- purchase id can only be in the ledger once, it can only ever pay out once.

export type Ledger = { [string]: number }
export type Stored = { v: number, receipts: Ledger }

-- Runs `transform` on the player's saved ledger and saves the result (UpdateAsync).
-- Returns whether it was saved, and what was saved.
export type Update = (userId: number, transform: (old: unknown) -> Stored) -> (boolean, unknown)

export type Outcome = {
	granted: boolean, -- true only once the purchase is safely in the saved ledger
	isNew: boolean, -- false if it had been handed out before
	userId: number,
	shards: number,
	ledger: Ledger?,
}

local SCHEMA_VERSION = 1

local Receipts = {}

-- Read a saved ledger, dropping anything malformed.
function Receipts.read(value: unknown): Ledger
	local out: Ledger = {}
	if type(value) ~= "table" then
		return out
	end
	local receipts = (value :: any).receipts
	if type(receipts) ~= "table" then
		return out
	end
	for id, shards in receipts do
		if type(id) == "string" and type(shards) == "number" and shards == shards and shards > 0 then
			out[id] = math.floor(shards)
		end
	end
	return out
end

function Receipts.merge(a: Ledger, b: Ledger): Ledger
	local out = table.clone(a)
	for id, shards in b do
		if out[id] == nil then
			out[id] = shards
		end
	end
	return out
end

function Receipts.total(ledger: Ledger): number
	local sum = 0
	for _, shards in ledger do
		sum += shards
	end
	return sum
end

-- Record one receipt. `shardsFor` looks up what a product gives (nil = unknown product).
function Receipts.process(receipt: { [string]: any }, shardsFor: (number) -> number?, update: Update): Outcome
	local userId, productId, purchaseId = receipt.PlayerId, receipt.ProductId, receipt.PurchaseId
	local out: Outcome = { granted = false, isNew = false, userId = 0, shards = 0, ledger = nil }
	if type(userId) ~= "number" or type(productId) ~= "number" then
		return out
	end
	local id = tostring(purchaseId or "")
	local shards = shardsFor(productId)
	if id == "" or not shards then
		return out
	end
	out.userId = userId
	out.shards = shards
	local isNew = false
	local ok, saved = update(userId, function(old: unknown): Stored
		-- May run more than once if another server saves at the same moment.
		local ledger = Receipts.read(old)
		isNew = ledger[id] == nil
		if isNew then
			ledger[id] = shards
		end
		return { v = SCHEMA_VERSION, receipts = ledger }
	end)
	if ok then
		local ledger = Receipts.read(saved)
		if ledger[id] ~= nil then
			out.granted = true
			out.isNew = isNew
			out.ledger = ledger
		end
	end
	return out
end

return Receipts
