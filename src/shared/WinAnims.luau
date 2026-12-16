--!strict
-- Win animations you can buy in the shop and equip. One plays when you win a race;
-- with none equipped you get a plain YOU WON. Cosmetic only.

local WinAnims = {}

export type Id = "monster" | "reassemble" | "squish" | "breakthrough"

export type WinAnim = {
	id: Id,
	name: string,
	price: number, -- shards (expensive on purpose: rides top out at 25)
	blurb: string,
}

WinAnims.LIST = {
	{ id = "squish", name = "Squish", price = 40, blurb = "The bar falls and squishes you flat" },
	{ id = "breakthrough", name = "Breakthrough", price = 50, blurb = "Smash the bar and ride off in flames" },
	{ id = "reassemble", name = "Reassemble", price = 60, blurb = "Blow apart, slam back together, swing" },
	{ id = "monster", name = "Monster Truck", price = 80, blurb = "Grow into a huge glowing monster truck" },
} :: { WinAnim }

local byId: { [string]: WinAnim } = {}
for _, a in WinAnims.LIST do
	byId[a.id] = a
end

function WinAnims.get(id: string): WinAnim?
	return byId[id]
end

return WinAnims
