--!strict
-- Every ride you can unlock, with its rarity, its price in shards and its look.
-- All rides share the same physics (wheels, size and handling): the look is cosmetic,
-- so no ride is better than another and runs stay fair.
--
-- Looks are plain data drawn by the client. Body space: x forward, y up, studs. The
-- physics wheels sit at x = +-1.9 with radius 1, so the ground is at y = -1. A visual
-- wheel of radius r is drawn centred at y = r - 1 so it still touches the ground.

export type Rarity = "Common" | "Rare" | "Epic" | "Legendary"
export type ColorKey = "body" | "accent" | "dark" | "light" | "glass"
export type RGB = { number }

export type Shape = {
	kind: "bar" | "box" | "disc",
	-- bar: from (x, y) to (x2, y2), thickness t. box: centre (x, y), size (w, h),
	-- turned by rot radians. disc: centre (x, y), radius w / 2.
	x: number,
	y: number,
	x2: number?,
	y2: number?,
	t: number?,
	w: number?,
	h: number?,
	rot: number?,
	c: ColorKey,
	outline: boolean?, -- copied into flip outlines (default true for body/accent)
}

export type Wheel = { x: number, r: number }

export type Vehicle = {
	id: string,
	name: string,
	rarity: Rarity,
	price: number, -- shards; 0 = owned from the start
	body: RGB,
	accent: RGB,
	wheels: { Wheel },
	shapes: { Shape },
}

local Vehicles = {}

Vehicles.STARTER_ID = "phaser"

Vehicles.RARITY_ORDER = { "Common", "Rare", "Epic", "Legendary" } :: { Rarity }

-- Shop colours per rarity.
Vehicles.RARITY_COLORS = {
	Common = { 200, 210, 210 },
	Rare = { 60, 150, 255 },
	Epic = { 170, 80, 255 },
	Legendary = { 255, 190, 40 },
} :: { [Rarity]: RGB }

-- Price per rarity. Each level holds 5 shards (the tutorial too), and each shard can
-- only be banked once, so prices are set against the 55 shards in the game today
-- (enough for a good handful of rides, not all of them yet).
local PRICE: { [Rarity]: number } = { Common = 2, Rare = 4, Epic = 7, Legendary = 12 }

local function bar(x: number, y: number, x2: number, y2: number, t: number, c: ColorKey): Shape
	return { kind = "bar", x = x, y = y, x2 = x2, y2 = y2, t = t, c = c }
end

local function box(x: number, y: number, w: number, h: number, c: ColorKey, rot: number?): Shape
	return { kind = "box", x = x, y = y, w = w, h = h, c = c, rot = rot }
end

local function disc(x: number, y: number, d: number, c: ColorKey): Shape
	return { kind = "disc", x = x, y = y, w = d, c = c }
end

local W = { x = 1.9, r = 1 }
local function wheels(...: Wheel): { Wheel }
	return { ... }
end

-- Bicycle frame shared by the push bike and the e-bike.
local function bicycleFrame(): { Shape }
	local t = 0.2
	return {
		bar(-1.9, 0, -0.3, 1.3, t, "body"), -- seat stay
		bar(-0.3, 1.3, 1.3, 1.4, t, "body"), -- top tube
		bar(1.3, 1.4, 1.9, 0, t, "body"), -- fork
		bar(-1.9, 0, 0.2, 0, t, "body"), -- chain stay
		bar(0.2, 0, -0.3, 1.3, t, "body"), -- seat tube
		bar(0.2, 0, 1.3, 1.4, t, "body"), -- down tube
		box(-0.4, 1.5, 0.8, 0.18, "dark"), -- saddle
		bar(1.3, 1.4, 1.1, 1.95, 0.15, "accent"), -- stem
		bar(0.9, 1.95, 1.35, 1.95, 0.15, "accent"), -- bars
	}
end

local LIST: { Vehicle } = {
	-- Common ---------------------------------------------------------------------------
	{
		id = "phaser",
		name = "Phaser",
		rarity = "Common",
		price = 0,
		body = { 0, 130, 155 },
		accent = { 0, 190, 200 },
		wheels = wheels({ x = -1.9, r = 1 }, W),
		shapes = {
			bar(-2.25, 0.3, 2.25, 0.3, 0.7, "body"),
			bar(-0.9, 0.95, 0.7, 1.0, 0.55, "body"),
			bar(0.7, 1.0, 1.9, 0.55, 0.3, "body"),
		},
	},
	{
		id = "bicycle",
		name = "Pedal Pusher",
		rarity = "Common",
		price = PRICE.Common,
		body = { 0, 150, 120 },
		accent = { 160, 170, 170 },
		wheels = wheels({ x = -1.9, r = 1 }, W),
		shapes = bicycleFrame(),
	},
	{
		id = "motorbike",
		name = "Torque",
		rarity = "Common",
		price = PRICE.Common,
		body = { 170, 50, 50 },
		accent = { 160, 170, 170 },
		wheels = wheels({ x = -1.9, r = 1 }, W),
		shapes = {
			box(0.2, 0.95, 1.9, 0.65, "body"), -- tank
			bar(-1.5, 1.05, -0.4, 1.05, 0.3, "dark"), -- seat
			box(0, 0.25, 0.9, 0.6, "dark"), -- engine
			bar(-1.9, 0.2, -0.2, 0.4, 0.2, "accent"), -- exhaust
			bar(1.9, 0, 1.3, 1.5, 0.25, "accent"), -- fork
			bar(1.3, 1.5, 1.0, 1.8, 0.15, "accent"), -- bars
			bar(-1.9, 0, -0.2, 0.5, 0.25, "body"), -- swing arm
		},
	},
	{
		id = "ebike",
		name = "Volt Cruiser",
		rarity = "Common",
		price = PRICE.Common,
		body = { 40, 160, 60 },
		accent = { 0, 200, 255 },
		wheels = wheels({ x = -1.9, r = 1 }, W),
		shapes = (function()
			local s = bicycleFrame()
			table.insert(s, box(0.75, 0.7, 0.9, 0.35, "accent", math.rad(52))) -- battery
			table.insert(s, box(1.45, 1.6, 0.25, 0.25, "light")) -- headlight
			table.insert(s, disc(-1.9, 0, 0.7, "accent")) -- hub motor
			return s
		end)(),
	},
	{
		id = "trike",
		name = "Tri-Rider",
		rarity = "Common",
		price = PRICE.Common,
		body = { 200, 150, 0 },
		accent = { 30, 30, 30 },
		-- Two rear wheels (one behind the other in side view) and one at the front.
		wheels = wheels({ x = -1.9, r = 0.85 }, { x = -1.1, r = 0.85 }, { x = 1.9, r = 0.8 }),
		shapes = {
			box(-0.9, 0.55, 2.6, 0.8, "body"), -- rear tub
			box(-0.7, 1.65, 2.4, 0.15, "body"), -- roof
			bar(-1.9, 0.9, -1.9, 1.65, 0.15, "accent"),
			bar(0.4, 0.9, 0.4, 1.65, 0.15, "accent"),
			bar(0.4, 0.6, 1.9, -0.2, 0.25, "body"), -- front fork
			bar(0.5, 1.2, 1.0, 1.2, 0.15, "accent"), -- bars
		},
	},
	{
		id = "tractor",
		name = "Furrow",
		rarity = "Common",
		price = PRICE.Common,
		body = { 40, 150, 40 },
		accent = { 210, 170, 0 },
		wheels = wheels({ x = -1.55, r = 1.45 }, { x = 1.9, r = 0.7 }),
		shapes = {
			box(0.75, 0.25, 2.3, 0.9, "body"), -- hood
			box(-1.2, 0.35, 1.4, 1.1, "body"), -- cab base
			bar(-1.85, 0.9, -1.85, 2.3, 0.15, "accent"), -- cab frame
			bar(-0.5, 0.9, -0.5, 2.3, 0.15, "accent"),
			box(-1.18, 2.35, 1.6, 0.15, "accent"), -- roof
			bar(1.2, 0.7, 1.2, 1.8, 0.2, "dark"), -- exhaust
			box(-1.18, 1.6, 1.2, 1.1, "glass"),
		},
	},
	{
		id = "hatchback",
		name = "Daily Driver",
		rarity = "Common",
		price = PRICE.Common,
		body = { 40, 90, 200 },
		accent = { 170, 180, 190 },
		wheels = wheels({ x = -1.9, r = 0.75 }, { x = 1.9, r = 0.75 }),
		shapes = {
			box(0, 0.25, 4.8, 0.85, "body"), -- lower body
			box(-0.4, 1.05, 2.9, 0.8, "body"), -- cabin
			box(-0.25, 1.05, 2.4, 0.55, "glass"),
			bar(1.05, 1.42, 1.9, 0.68, 0.18, "body"), -- windscreen pillar
			box(2.3, 0.4, 0.2, 0.25, "light"), -- headlight
			box(-2.35, 0.45, 0.15, 0.25, "accent"), -- tail light
		},
	},
	-- Rare -----------------------------------------------------------------------------
	{
		id = "emblem",
		name = "Starline Coupe",
		rarity = "Rare",
		price = PRICE.Rare,
		body = { 150, 20, 60 },
		accent = { 255, 210, 90 },
		wheels = wheels({ x = -1.9, r = 0.8 }, { x = 1.9, r = 0.8 }),
		shapes = {
			box(0, 0.2, 5, 0.75, "body"),
			box(-0.3, 0.9, 2.4, 0.65, "body"),
			box(-0.2, 0.92, 2.0, 0.45, "glass"),
			bar(0.9, 1.22, 1.8, 0.6, 0.16, "body"),
			-- The symbol on the door: a four-point star in a ring.
			disc(0.1, 0.2, 0.75, "accent"),
			box(0.1, 0.2, 0.42, 0.42, "dark", math.rad(45)),
			box(0.1, 0.2, 0.2, 0.62, "accent"),
			box(0.1, 0.2, 0.62, 0.2, "accent"),
			box(2.45, 0.35, 0.15, 0.2, "light"),
		},
	},
	{
		id = "stretchbike",
		name = "Long Hauler",
		rarity = "Rare",
		price = PRICE.Rare,
		body = { 90, 60, 200 },
		accent = { 190, 190, 200 },
		-- A chopper: the wheels are drawn wider apart than the physics wheels.
		wheels = wheels({ x = -2.7, r = 1 }, { x = 2.9, r = 0.9 }),
		shapes = {
			bar(-2.7, 0, 0.6, 0.6, 0.3, "body"), -- long frame
			box(-0.3, 0.95, 1.6, 0.55, "body"), -- tank
			bar(-2.0, 0.95, -1.0, 0.95, 0.3, "dark"), -- seat
			bar(-2.3, 0.95, -2.5, 1.7, 0.18, "accent"), -- sissy bar
			bar(2.9, -0.1, 1.3, 1.6, 0.2, "accent"), -- raked fork
			bar(1.3, 1.6, 0.8, 2.1, 0.15, "accent"), -- ape hangers
			box(0.3, 0.25, 0.9, 0.55, "dark"), -- engine
			bar(-2.7, 0.15, 0.0, 0.25, 0.18, "accent"), -- exhaust
		},
	},
	{
		id = "limo",
		name = "Grand Stretch",
		rarity = "Rare",
		price = PRICE.Rare,
		body = { 30, 30, 40 },
		accent = { 200, 200, 210 },
		wheels = wheels({ x = -3.0, r = 0.75 }, { x = 3.0, r = 0.75 }),
		shapes = {
			box(0, 0.25, 7.4, 0.85, "body"),
			box(-0.4, 1.05, 5.6, 0.75, "body"),
			box(-1.9, 1.05, 1.1, 0.45, "glass"),
			box(-0.6, 1.05, 1.1, 0.45, "glass"),
			box(0.7, 1.05, 1.1, 0.45, "glass"),
			box(1.8, 1.05, 0.7, 0.45, "glass"),
			bar(-3.7, 0.35, 3.7, 0.35, 0.08, "accent"), -- chrome line
			box(3.65, 0.4, 0.15, 0.25, "light"),
		},
	},
	{
		id = "pickup",
		name = "Workhorse",
		rarity = "Rare",
		price = PRICE.Rare,
		body = { 160, 90, 20 },
		accent = { 170, 175, 180 },
		wheels = wheels({ x = -1.9, r = 0.9 }, { x = 1.9, r = 0.9 }),
		shapes = {
			box(0.1, 0.45, 5.2, 0.9, "body"),
			box(0.9, 1.35, 1.7, 0.9, "body"), -- cab
			box(1.0, 1.4, 1.3, 0.55, "glass"),
			bar(-2.5, 0.9, -2.5, 1.35, 0.15, "accent"), -- bed walls
			bar(-2.5, 1.35, -0.05, 1.35, 0.15, "accent"),
			box(2.65, 0.6, 0.15, 0.3, "light"),
		},
	},
	-- Epic -----------------------------------------------------------------------------
	{
		id = "monster",
		name = "Crusher",
		rarity = "Epic",
		price = PRICE.Epic,
		body = { 200, 40, 160 },
		accent = { 230, 230, 60 },
		wheels = wheels({ x = -2.0, r = 1.8 }, { x = 2.0, r = 1.8 }),
		shapes = {
			box(0, 1.6, 4.6, 0.9, "body"),
			box(-0.2, 2.45, 2.2, 0.8, "body"),
			box(-0.1, 2.45, 1.7, 0.5, "glass"),
			bar(-2.0, 0.8, -0.6, 1.2, 0.25, "accent"), -- suspension
			bar(2.0, 0.8, 0.6, 1.2, 0.25, "accent"),
			box(0, 1.05, 2.0, 0.2, "dark"),
			box(2.35, 1.75, 0.15, 0.3, "light"),
		},
	},
	{
		id = "cargo",
		name = "Long Haul",
		rarity = "Epic",
		price = PRICE.Epic,
		body = { 200, 60, 30 },
		accent = { 60, 120, 200 },
		wheels = wheels({ x = -2.7, r = 0.75 }, { x = -1.7, r = 0.75 }, { x = 2.3, r = 0.75 }),
		shapes = {
			box(-1.1, 1.4, 4.6, 2.1, "accent"), -- container
			bar(-3.4, 0.9, -3.4, 2.45, 0.1, "dark"),
			bar(-2.2, 0.35, -2.2, 2.45, 0.08, "dark"),
			bar(-1.0, 0.35, -1.0, 2.45, 0.08, "dark"),
			bar(0.2, 0.35, 0.2, 2.45, 0.08, "dark"),
			box(-0.5, 0.15, 6.0, 0.3, "dark"), -- chassis
			box(2.2, 0.9, 1.6, 1.7, "body"), -- cab
			box(2.45, 1.25, 0.9, 0.6, "glass"),
			box(3.05, 0.45, 0.15, 0.3, "light"),
		},
	},
	{
		id = "train",
		name = "Little Loco",
		rarity = "Epic",
		price = PRICE.Epic,
		body = { 20, 120, 60 },
		accent = { 220, 170, 30 },
		wheels = wheels(
			{ x = -1.9, r = 0.55 },
			{ x = -0.65, r = 0.55 },
			{ x = 0.65, r = 0.55 },
			{ x = 1.9, r = 0.55 }
		),
		shapes = {
			box(0.6, 0.75, 2.8, 1.1, "body"), -- boiler
			box(-1.45, 1.05, 1.5, 1.8, "body"), -- cab
			box(-1.45, 1.4, 0.8, 0.6, "glass"),
			box(-1.45, 2.05, 1.9, 0.2, "accent"), -- cab roof
			box(1.4, 1.65, 0.4, 0.8, "dark"), -- chimney
			box(1.4, 2.1, 0.65, 0.15, "accent"),
			bar(2.0, 0.25, 2.5, -0.6, 0.15, "accent"), -- cowcatcher
			bar(1.9, -0.05, -1.9, -0.05, 0.12, "accent"), -- coupling rod
			box(2.05, 1.0, 0.15, 0.3, "light"),
		},
	},
	-- Legendary -----------------------------------------------------------------------
	{
		id = "vortex",
		name = "Vortex GT",
		rarity = "Legendary",
		price = PRICE.Legendary,
		body = { 220, 30, 30 },
		accent = { 255, 200, 60 },
		wheels = wheels({ x = -1.9, r = 0.75 }, { x = 1.9, r = 0.75 }),
		shapes = {
			box(-0.2, 0.15, 4.8, 0.6, "body"),
			bar(2.5, 0.0, -0.2, 0.95, 0.25, "body"), -- wedge nose
			bar(-0.2, 0.95, -2.3, 0.6, 0.3, "body"), -- fastback
			box(0.05, 0.75, 1.3, 0.35, "glass", math.rad(-12)),
			bar(-2.7, 1.05, -1.9, 1.05, 0.12, "accent"), -- wing
			bar(-2.4, 1.05, -2.2, 0.5, 0.1, "accent"),
			bar(-2.5, -0.05, 2.4, -0.05, 0.08, "accent"), -- side stripe
			box(2.3, 0.25, 0.25, 0.12, "light"),
		},
	},
	{
		id = "aurora",
		name = "Aurora V12",
		rarity = "Legendary",
		price = PRICE.Legendary,
		body = { 230, 230, 235 },
		accent = { 0, 190, 255 },
		wheels = wheels({ x = -1.9, r = 0.78 }, { x = 1.9, r = 0.78 }),
		shapes = {
			box(0, 0.2, 5.0, 0.7, "body"),
			box(-0.5, 0.75, 2.2, 0.55, "body", math.rad(-4)),
			box(-0.45, 0.8, 1.8, 0.35, "glass", math.rad(-4)),
			disc(-1.9, 0.35, 1.9, "body"), -- rounded haunches
			disc(1.9, 0.3, 1.8, "body"),
			bar(-2.5, 0.05, 2.5, 0.05, 0.1, "accent"),
			box(2.5, 0.35, 0.12, 0.2, "light"),
		},
	},
	{
		id = "shadow",
		name = "Shadow Interceptor",
		rarity = "Legendary",
		price = PRICE.Legendary,
		body = { 25, 25, 35 },
		accent = { 255, 90, 20 },
		wheels = wheels({ x = -1.9, r = 0.85 }, { x = 1.9, r = 0.85 }),
		shapes = {
			box(0, 0.3, 5.2, 0.8, "body"),
			bar(2.6, 0.2, 0.4, 1.0, 0.3, "body"), -- long armoured nose
			box(-0.4, 1.0, 1.6, 0.55, "body"),
			box(-0.3, 1.0, 1.1, 0.3, "glass"),
			bar(-1.4, 0.7, -2.6, 1.6, 0.18, "body"), -- tail fin
			bar(-2.6, 1.6, -2.6, 0.7, 0.12, "accent"),
			box(-2.75, 0.35, 0.25, 0.35, "accent"), -- jet exhaust glow
			bar(-2.6, -0.05, 2.6, -0.05, 0.08, "accent"),
		},
	},
}

local byId: { [string]: Vehicle } = {}
for _, v in LIST do
	assert(byId[v.id] == nil, `duplicate vehicle id {v.id}`)
	byId[v.id] = v
end
assert(byId[Vehicles.STARTER_ID], "starter vehicle missing")

Vehicles.LIST = LIST

function Vehicles.get(id: string): Vehicle?
	return byId[id]
end

return Vehicles
