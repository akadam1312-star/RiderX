--!strict
-- Win animations you can buy in the shop and equip. One plays when you win a race
-- or finish a level; with none equipped a race win gets a plain YOU WON. Cosmetic only.

local Season = require("./Season")
local Vehicles = require("./Vehicles")

local WinAnims = {}

export type Id = "monster" | "reassemble" | "squish" | "breakthrough" | "fireworks" | "liftoff" | "slam" | "blackhole" | "headon" | "cuts" | "dragon" | "snowglobe" | "naughty"

export type WinAnim = {
	id: Id,
	name: string,
	rarity: Vehicles.Rarity, -- same names and colours as rides
	price: number, -- shards
	blurb: string,
	season: string?, -- only sold while this is on (shared/Season); yours to keep once bought
}

-- Cheapest first. Each one costs about 40% more than the one before, so there is always a
-- next one to save for. What a player paid is saved, so prices can change freely.
WinAnims.LIST = {
	{ id = "squish", name = "Squish", rarity = "Common", price = 40, blurb = "The bar falls and squishes you flat" },
	{ id = "fireworks", name = "Fireworks", rarity = "Common", price = 55, blurb = "Pop a wheelie under a fireworks show" },
	{ id = "breakthrough", name = "Breakthrough", rarity = "Rare", price = 80, blurb = "Smash the bar and ride off in flames" },
	{ id = "liftoff", name = "Liftoff", rarity = "Rare", price = 110, blurb = "Tip up, fire the engines, blast into the sky" },
	{ id = "reassemble", name = "Reassemble", rarity = "Epic", price = 150, blurb = "Blow apart, slam back together, swing" },
	{ id = "slam", name = "Stunt Slam", rarity = "Epic", price = 210, blurb = "Leap up, triple backflip, slam the ground" },
	{ id = "monster", name = "Monster Truck", rarity = "Legendary", price = 300, blurb = "Grow into a huge glowing monster truck" },
	{ id = "headon", name = "Head On", rarity = "Legendary", price = 420, blurb = "Seen from the front: charge right at the camera" },
	{ id = "blackhole", name = "Black Hole", rarity = "Legendary", price = 600, blurb = "Swallowed by a black hole, thrown out by a supernova" },
	{ id = "cuts", name = "Thousand Cuts", rarity = "Mythic", price = 850, blurb = "Stop time and slice the gate to pieces" },
	{ id = "dragon", name = "Dragon Rider", rarity = "Mythic", price = 1200, blurb = "Loop the sky on the neck of a giant dragon" },
	-- Christmas only. Kept last, with prices of their own.
	{ id = "snowglobe", name = "Snow Globe", rarity = "Legendary", price = 500, blurb = "Ride up the Christmas tree and light the star", season = "christmas" },
	{ id = "naughty", name = "Naughty List", rarity = "Mythic", price = 1000, blurb = "Krampus chains you up and drags you down below", season = "christmas" },
} :: { WinAnim }

local byId: { [string]: WinAnim } = {}
for _, a in WinAnims.LIST do
	byId[a.id] = a
end

function WinAnims.get(id: string): WinAnim?
	return byId[id]
end

-- Can it be bought at this time (workspace:GetServerTimeNow())?
function WinAnims.isSold(a: WinAnim, time: number): boolean
	local season = a.season
	return season == nil or Season.isOn(season, time)
end

return WinAnims
