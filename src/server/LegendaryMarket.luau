--!strict
-- How many of each legendary were sold this hour, shared by every server through
-- MemoryStore, so the price climbs for everyone at once. The rules are in shared/Market.
--
-- Sales go through an atomic update, so two people buying at the same moment on different
-- servers pay different prices. If MemoryStore can't be reached (Studio without API
-- access, an outage), this server counts its own sales until it's back.

local MemoryStoreService = game:GetService("MemoryStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Market = require(ReplicatedStorage.Shared.Market)
local Remotes = require("./Remotes")

local MAP_NAME = "LegendaryMarket_v1"
local KEEP_SECONDS = 2 * Market.ROTATE_SECONDS
local POLL_SECONDS = 10 -- how soon a sale on another server shows here
local RETRY_SECONDS = 60 -- leave MemoryStore alone this long after it fails

local LegendaryMarket = {}

local map: MemoryStoreHashMap? = nil
do
	local ok, result = pcall(function()
		return MemoryStoreService:GetHashMap(MAP_NAME)
	end)
	if ok then
		map = result
	else
		warn(`[Market] MemoryStore unavailable, prices only follow this server's sales: {result}`)
	end
end

local state: Market.State = { window = -1, sold = {} }
local downUntil = 0
local revision = 0 -- goes up with every local change, so a slow read can't undo one

local function now(): number
	return workspace:GetServerTimeNow()
end

local function failed(err: unknown)
	if downUntil == 0 then
		warn(`[Market] MemoryStore failed, counting this server's sales for now: {err}`)
	end
	downUntil = os.clock() + RETRY_SECONDS
end

local function reachable(): MemoryStoreHashMap?
	return if os.clock() >= downUntil then map else nil
end

local function same(a: Market.Sold, b: Market.Sold): boolean
	for id, n in a do
		if b[id] ~= n then
			return false
		end
	end
	for id in b do
		if a[id] == nil then
			return false
		end
	end
	return true
end

-- Take over new counts for an hour, and tell everyone if they changed.
local function adopt(window: number, sold: Market.Sold)
	if window ~= state.window or same(sold, state.sold) then
		return -- the hour ended meanwhile, or nothing new
	end
	revision += 1
	state.sold = sold
	Remotes.Market:FireAllClients(state)
end

local function rollOver()
	local window = Market.window(now())
	if window ~= state.window then
		revision += 1
		state = { window = window, sold = {} }
		Remotes.Market:FireAllClients(state)
	end
end

local function poll()
	local shared = reachable()
	if not shared then
		return
	end
	local window, before = state.window, revision
	local ok, value = pcall(function(): unknown
		return shared:GetAsync(tostring(window))
	end)
	if not ok then
		failed(value)
		return
	end
	downUntil = 0
	if revision == before then
		adopt(window, Market.cleanSold(value))
	end
end

-- Yields. Change the shared counts of an hour; `change` returns nil to leave them alone.
-- Falls back to this server's own counts.
local function update(window: number, change: (Market.Sold) -> Market.Sold?)
	local shared = reachable()
	if shared then
		local result: Market.Sold? = nil
		local ok, err = pcall(function()
			shared:UpdateAsync(tostring(window), function(old: unknown): any
				local current = Market.cleanSold(old)
				local after = change(current)
				result = after or current
				return after -- nil cancels the write
			end, KEEP_SECONDS)
		end)
		if ok and result then
			downUntil = 0
			adopt(window, result)
			return
		end
		failed(err)
	end
	if window == state.window then
		local after = change(state.sold)
		if after then
			adopt(window, after)
		end
	end
end

export type Sale = { window: number, id: string, price: number }

-- Yields. Claim one of `id` for at most `most` shards. Returns the sale, or nil and the
-- price it has gone up to (or nil and nil if it isn't on sale). A sale that isn't paid
-- for must be handed back with `cancel`.
function LegendaryMarket.claim(id: string, most: number): (Sale?, number?)
	rollOver()
	local window = state.window
	if not table.find(Market.stock(window), id) then
		return nil, nil
	end
	local sold, price = false, 0
	update(window, function(counts)
		local after, cost = Market.sell(counts, id, most)
		sold, price = after ~= nil, cost
		return after
	end)
	if not sold then
		return nil, price
	end
	return { window = window, id = id, price = price }, price
end

-- Yields.
function LegendaryMarket.cancel(sale: Sale)
	update(sale.window, function(counts)
		return Market.unsell(counts, sale.id)
	end)
end

-- What it costs right now, or nil if it isn't on sale.
function LegendaryMarket.price(id: string): number?
	rollOver()
	return if table.find(Market.stock(state.window), id) then Market.price(id, state.sold[id] or 0) else nil
end

function LegendaryMarket.send(player: Player)
	Remotes.Market:FireClient(player, state)
end

function LegendaryMarket.start()
	rollOver()
	task.spawn(function()
		local since = POLL_SECONDS
		while true do
			rollOver()
			if since >= POLL_SECONDS and #Players:GetPlayers() > 0 then
				since = 0
				poll()
			end
			since += task.wait(1)
		end
	end)
end

return LegendaryMarket
