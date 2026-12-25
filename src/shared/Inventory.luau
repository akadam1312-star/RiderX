--!strict
-- What the inventory shows and what the shop hides. Pure, so it can be tested headless.
--   * The inventory lists only what you own: rides by rarity (Common first, secret rides
--     last, each recolor right after the ride it repaints) and win animations in shop order, with the plain win always there first.
--   * GUI skins work like win animations, with the classic look always there first.
--   * A secret ride you haven't unlocked yet shows as a "?" in the shop. This goes by
--     rarity, so any secret ride added later is hidden too.

local HudSkins = require("./HudSkins")
local Vehicles = require("./Vehicles")
local WinAnims = require("./WinAnims")

local Inventory = {}

-- The plain YOU WON, which everyone has. Equipping it sends "" to the server.
Inventory.BASIC_WIN = ""

local function rarityRank(r: Vehicles.Rarity): number
	return table.find(Vehicles.RARITY_ORDER, r) or #Vehicles.RARITY_ORDER + 1
end

-- True when the shop should show this ride as a "?".
function Inventory.isMystery(v: Vehicles.Vehicle, owned: { string }): boolean
	return v.rarity == "Secret" and table.find(owned, v.id) == nil
end

-- Owned rides, Common first and secret rides last, shop order within a rarity.
-- Ids that are no longer rides are skipped. The starter is always there.
function Inventory.rides(owned: { string }): { Vehicles.Vehicle }
	local list: { Vehicles.Vehicle } = {}
	local index: { [string]: number } = {}
	for i, v in Vehicles.LIST do
		index[v.id] = i
		if v.id == Vehicles.STARTER_ID or table.find(owned, v.id) then
			table.insert(list, v)
		end
	end
	for _, v in Vehicles.RECOLORS do
		index[v.id] = index[Vehicles.baseId(v.id)] + 0.5
		if table.find(owned, v.id) then
			table.insert(list, v)
		end
	end
	table.sort(list, function(a, b)
		local ra, rb = rarityRank(a.rarity), rarityRank(b.rarity)
		if ra ~= rb then
			return ra < rb
		end
		return index[a.id] < index[b.id]
	end)
	return list
end

-- Owned win animations in shop order, with the plain win ("") first.
function Inventory.wins(ownedFx: { string }): { string }
	local list = { Inventory.BASIC_WIN }
	for _, a in WinAnims.LIST do
		if table.find(ownedFx, a.id) then
			table.insert(list, a.id)
		end
	end
	return list
end

-- Owned GUI skins in shop order, with the classic look ("") first.
function Inventory.skins(ownedSkins: { string }): { string }
	local list: { string } = {}
	for _, s in HudSkins.LIST do
		if s.id == HudSkins.CLASSIC or table.find(ownedSkins, s.id) then
			table.insert(list, s.id)
		end
	end
	return list
end

-- How many skins you own and how many there are, without the classic look. A seasonal one
-- counts once you own it.
function Inventory.skinCount(ownedSkins: { string }): (number, number)
	local have, total = 0, 0
	for _, s in HudSkins.LIST do
		if s.id ~= HudSkins.CLASSIC then
			local owned = table.find(ownedSkins, s.id) ~= nil
			have += if owned then 1 else 0
			total += if owned or not s.season then 1 else 0
		end
	end
	return have, total
end

-- How many different rides you have, in whatever colours: owning both a ride and its
-- recolor counts once.
function Inventory.models(owned: { string }): number
	local seen: { [string]: boolean } = {}
	local n = 0
	for _, v in Inventory.rides(owned) do
		local id = Vehicles.baseId(v.id)
		if not seen[id] then
			seen[id] = true
			n += 1
		end
	end
	return n
end

-- Rides and win animations that can only be had at one time of the year don't count towards a total until you
-- own them, so a collection can be finished without them.
local function counted(list: { Vehicles.Vehicle }, owned: { string }): number
	local n = 0
	for _, v in list do
		local recolor = Vehicles.recolorOf(v.id)
		if not v.season or table.find(owned, v.id) or (recolor and table.find(owned, recolor.id)) then
			n += 1
		end
	end
	return n
end

-- Recolors owned, out of how many there are.
function Inventory.recolors(owned: { string }): (number, number)
	local n = 0
	for _, v in Vehicles.RECOLORS do
		if table.find(owned, v.id) then
			n += 1
		end
	end
	return n, counted(Vehicles.RECOLORS, owned)
end

-- How many of each you own, out of how many there are (the plain win isn't counted).
function Inventory.counts(owned: { string }, ownedFx: { string }): (number, number, number, number)
	local wins = 0
	for _, a in WinAnims.LIST do
		if not a.season or table.find(ownedFx, a.id) then
			wins += 1
		end
	end
	return Inventory.models(owned), counted(Vehicles.LIST, owned), #Inventory.wins(ownedFx) - 1, wins
end

return Inventory
