--!strict
-- Win animations you can buy in the shop and equip. One plays when you win a race
-- or finish a level; with none equipped a race win gets a plain YOU WON. Cosmetic only.

local WinAnims = {}

export type Id = "monster" | "reassemble" | "squish" | "breakthrough" | "fireworks" | "liftoff" | "slam" | "blackhole" | "headon"

export type WinAnim = {
	id: Id,
	name: string,
	price: number, -- shards (expensive on purpose: rides top out at 25)
	blurb: string,
}

WinAnims.LIST = {
	{ id = "squish", name = "Squish", price = 40, blurb = "The bar falls and squishes you flat" },
	{ id = "fireworks", name = "Fireworks", price = 45, blurb = "Pop a wheelie under a fireworks show" },
	{ id = "breakthrough", name = "Breakthrough", price = 50, blurb = "Smash the bar and ride off in flames" },
	{ id = "liftoff", name = "Liftoff", price = 55, blurb = "Tip up, fire the engines, blast into the sky" },
	{ id = "reassemble", name = "Reassemble", price = 60, blurb = "Blow apart, slam back together, swing" },
	{ id = "slam", name = "Stunt Slam", price = 70, blurb = "Leap up, triple backflip, slam the ground" },
	{ id = "monster", name = "Monster Truck", price = 80, blurb = "Grow into a huge glowing monster truck" },
	{ id = "headon", name = "Head On", price = 90, blurb = "Seen from the front: charge right at the camera" },
	{ id = "blackhole", name = "Black Hole", price = 100, blurb = "Get sucked into a black hole, spat back out" },
} :: { WinAnim }

local byId: { [string]: WinAnim } = {}
for _, a in WinAnims.LIST do
	byId[a.id] = a
end

function WinAnims.get(id: string): WinAnim?
	return byId[id]
end

return WinAnims
