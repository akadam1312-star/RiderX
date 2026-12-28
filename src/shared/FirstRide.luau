--!strict
-- The one-time card on which new players pick their first own ride, after the second level.
-- It's bought with the shards they have by then, at the shop's price. The card is
-- client/FirstRideUi. The server decides who gets it (ProfileData.firstRide).
--
-- Not after the first level: the next press there has to lead to level 2 and nothing else
-- (see shared/LevelNudge).

local Vehicles = require("./Vehicles")

local FirstRide = {}

FirstRide.AFTER = 2 -- levels beaten, not counting the tutorial
FirstRide.RIDES = { "motorbike", "hatchback", "tractor" } -- to pick from: cheap, and nothing alike

export type Facts = {
	levels: number, -- levels beaten, not counting the tutorial
	owned: { string }, -- rides
	shards: number, -- to spend
	shown: boolean, -- the card was up before
}

function FirstRide.cost(): number
	local most = 0
	for _, id in FirstRide.RIDES do
		local v = Vehicles.get(id)
		most = math.max(most, if v then v.price else 0)
	end
	return most
end

function FirstRide.isDue(f: Facts): boolean
	if f.shown or f.levels < FirstRide.AFTER or f.shards < FirstRide.cost() then
		return false
	end
	for _, id in f.owned do
		if id ~= Vehicles.STARTER_ID then
			return false -- they found the way by themselves
		end
	end
	return true
end

return FirstRide
