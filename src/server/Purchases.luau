--!strict
-- Shard packs bought with Robux. Roblox calls ProcessReceipt for every purchase; we only
-- answer "granted" once the purchase is saved. Anything else leaves the purchase open,
-- and Roblox sends it again when the player buys something else or rejoins.
--
-- Purchases have their own DataStore, apart from the profile, so nothing that rewrites a
-- profile (an older server during an update, a debug reset) can lose paid shards.

local DataStoreService = game:GetService("DataStoreService")
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Receipts = require("./Receipts")
local ShardPacks = require(ReplicatedStorage.Shared.ShardPacks)

local STORE_NAME = "Purchases_v1"
local MAX_ATTEMPTS = 4
local RELOAD_DELAY = 30 -- seconds before trying again when a ledger won't load

local Purchases = {}

local store: DataStore? = nil
do
	local ok, result = pcall(function()
		return DataStoreService:GetDataStore(STORE_NAME)
	end)
	if ok then
		store = result
	else
		warn(`[Purchases] DataStore unavailable, shard packs can't be bought: {result}`)
	end
end

local ledgers: { [number]: Receipts.Ledger } = {} -- by user id, for players in this server
local pending = 0

local function key(userId: number): string
	return `purchases_{userId}`
end

local function withRetries(label: string, fn: () -> unknown): (boolean, unknown)
	for attempt = 1, MAX_ATTEMPTS do
		local ok, result = pcall(fn)
		if ok then
			return true, result
		end
		warn(`[Purchases] {label} failed (attempt {attempt}): {result}`)
		if attempt < MAX_ATTEMPTS then
			task.wait(2 ^ attempt)
		end
	end
	return false, nil
end

local function remember(userId: number, ledger: Receipts.Ledger)
	if Players:GetPlayerByUserId(userId) then
		ledgers[userId] = Receipts.merge(ledgers[userId] or {}, ledger)
	end
end

-- Yields until the player's purchases have loaded (or they leave).
function Purchases.load(player: Player)
	local activeStore = store
	if not activeStore then
		return
	end
	while player.Parent do
		local ok, value = withRetries("load", function(): unknown
			return activeStore:GetAsync(key(player.UserId))
		end)
		if ok then
			remember(player.UserId, Receipts.read(value))
			return
		end
		task.wait(RELOAD_DELAY)
	end
end

function Purchases.forget(player: Player)
	ledgers[player.UserId] = nil
end

-- Shards this player has ever bought.
function Purchases.total(userId: number): number
	local ledger = ledgers[userId]
	return if ledger then Receipts.total(ledger) else 0
end

-- Yields. Only looks: the shards in each pack anyone ever bought, here or not. nil if it
-- couldn't be read.
function Purchases.peek(userId: number): { number }?
	local ledger = ledgers[userId]
	local activeStore = store
	if not ledger and activeStore then
		local ok, value = pcall(function(): unknown
			return (activeStore:GetAsync(key(userId)))
		end)
		if not ok then
			return nil
		end
		ledger = Receipts.read(value)
	end
	local out: { number } = {}
	for _, shards in ledger or {} do
		table.insert(out, shards)
	end
	return out
end

-- Open Roblox's purchase window for a pack. Returns why not, if it can't be sold.
function Purchases.prompt(player: Player, packId: string): string?
	local pack = ShardPacks.get(packId)
	if not pack then
		return "Unknown shard pack"
	elseif pack.productId == 0 then
		return "Shard packs are coming soon"
	elseif not store then
		return "Can't sell shards right now" -- never take Robux we couldn't save
	end
	local ok, err = pcall(function()
		MarketplaceService:PromptProductPurchase(player, pack.productId)
	end)
	if not ok then
		warn(`[Purchases] prompt failed: {err}`)
		return "Can't sell shards right now"
	end
	return nil
end

local function shardsFor(productId: number): number?
	local pack = ShardPacks.byProduct(productId)
	return if pack then pack.shards else nil
end

local function update(userId: number, transform: (unknown) -> Receipts.Stored): (boolean, unknown)
	local activeStore = store
	if not activeStore then
		return false, nil
	end
	return withRetries("save", function(): unknown
		return (activeStore:UpdateAsync(key(userId), transform))
	end)
end

-- Start taking purchases. `onGranted` runs when a player in this server gets new shards.
function Purchases.start(onGranted: (player: Player, shards: number, productId: number) -> ())
	MarketplaceService.ProcessReceipt = function(receipt: { [string]: any })
		pending += 1
		local ok, result = pcall(Receipts.process, receipt, shardsFor, update)
		pending -= 1
		if not ok then
			warn(`[Purchases] receipt {receipt.PurchaseId} errored: {result}`)
			return Enum.ProductPurchaseDecision.NotProcessedYet
		end
		local out = result :: Receipts.Outcome
		if not out.granted then
			warn(`[Purchases] receipt {receipt.PurchaseId} (product {receipt.ProductId}) not handed out yet`)
			return Enum.ProductPurchaseDecision.NotProcessedYet
		end
		remember(out.userId, out.ledger or {})
		local player = Players:GetPlayerByUserId(out.userId)
		if player and out.isNew then
			-- In its own thread, so nothing in there can stop the purchase being confirmed.
			task.spawn(onGranted, player, out.shards, receipt.ProductId)
		end
		return Enum.ProductPurchaseDecision.PurchaseGranted
	end
end

game:BindToClose(function()
	local deadline = os.clock() + 25
	while pending > 0 and os.clock() < deadline do
		task.wait(0.1)
	end
end)

return Purchases
