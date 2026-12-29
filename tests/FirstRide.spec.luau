--!strict
-- The card on which new players pick their first ride: once, when they can pay for any of
-- the rides on it, and only while they have none.

local FirstRide = require("../src/shared/FirstRide")
local LevelRegistry = require("../src/shared/LevelRegistry")
local Market = require("../src/shared/Market")
local ProfileData = require("../src/shared/ProfileData")
local Vehicles = require("../src/shared/Vehicles")

print("FirstRide")

assert(#FirstRide.RIDES == 3)
for _, id in FirstRide.RIDES do
	local v = assert(Vehicles.get(id), `{id} is gone`)
	assert(Market.isAlwaysSold(v) and id ~= Vehicles.STARTER_ID, `{id} has to be on sale at all times`)
	assert(v.price <= 4, `{id}: two levels pay at least 4 shards`)
end

local cost = FirstRide.cost()
local p = ProfileData.new()
for i = 1, 2 do
	table.insert(p.cleared, LevelRegistry.ORDER[i])
	assert(not ProfileData.firstRide(p, 50), "not before level 2 is beaten")
end
table.insert(p.cleared, LevelRegistry.ORDER[3])
assert(ProfileData.firstRide(p, cost) and not ProfileData.firstRide(p, cost - 1))

local rider = ProfileData.read(ProfileData.toStored(p, nil), 1)
table.insert(rider.owned, "bicycle")
assert(not ProfileData.firstRide(rider, 50), "they have one already")

local before = ProfileData.read(ProfileData.toStored(p, nil), 1)
p.firstRideShown = true
assert(not ProfileData.firstRide(p, 50), "only once")
assert(ProfileData.read(ProfileData.toStored(p, nil), 1).firstRideShown, "also after rejoining")
assert(ProfileData.merge(before, p).firstRideShown and ProfileData.merge(p, before).firstRideShown)
print("  ok  once, when there's something to spend")
