--!strict
-- Every ride you can unlock, with its rarity, its price in shards and its look.
-- All rides share the same physics (wheels, size and handling): the look is cosmetic,
-- so no ride is better than another and runs stay fair.
--
-- Looks are plain data drawn by the client. Body space: x forward, y up, studs. The
-- physics wheels sit at x = +-1.9 with radius 1, so the ground is at y = -1. A visual
-- wheel of radius r is drawn centred at y = r - 1 so it still touches the ground.

-- Secret rides can't be bought or won from loot boxes: each comes with an achievement.
export type Rarity = "Common" | "Rare" | "Epic" | "Legendary" | "Secret"
export type ColorKey = "body" | "accent" | "dark" | "light" | "glass" | "rider"
export type RGB = { number }
-- Which corner of a "tri" holds the right angle (body space: r = forward, t = up).
export type Corner = "bl" | "br" | "tl" | "tr"

export type Shape = {
	kind: "bar" | "box" | "disc" | "tri",
	-- bar: from (x, y) to (x2, y2), thickness t, drawn with round ends. box: centre
	-- (x, y), size (w, h), turned by rot radians. disc: centre (x, y), radius w / 2.
	-- tri: right triangle filling half the box at centre (x, y), size (w, h), with the
	-- right angle in `corner` (for windscreens, noses and fins).
	x: number,
	y: number,
	x2: number?,
	y2: number?,
	t: number?,
	w: number?,
	h: number?,
	rot: number?,
	corner: Corner?,
	c: ColorKey,
	outline: boolean?, -- copied into flip outlines (default true for body/accent)
	neck: { number }?, -- part of a rider's or driver's head: {x, y} it wobbles about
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
	solidWheels: boolean?, -- cars: a dark tyre behind the rim (bikes are see-through)
	seeThrough: number?, -- 0..1: the body (not the wheels) is this transparent (ghost rides)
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
	Secret = { 255, 110, 220 },
} :: { [Rarity]: RGB }

-- Price per rarity. Each level holds 5 shards (the tutorial too) and each shard can
-- only be banked once; loot boxes from player levels add more. Legendaries are meant
-- to be a long-term goal.
local PRICE: { [Rarity]: number } = { Common = 2, Rare = 5, Epic = 10, Legendary = 25 }

local function bar(x: number, y: number, x2: number, y2: number, t: number, c: ColorKey): Shape
	return { kind = "bar", x = x, y = y, x2 = x2, y2 = y2, t = t, c = c }
end

local function box(x: number, y: number, w: number, h: number, c: ColorKey, rot: number?): Shape
	return { kind = "box", x = x, y = y, w = w, h = h, c = c, rot = rot }
end

local function disc(x: number, y: number, d: number, c: ColorKey): Shape
	return { kind = "disc", x = x, y = y, w = d, c = c }
end

-- Right triangle spanning x0..x1, y0..y1 with its right angle at `corner`.
local function tri(x0: number, y0: number, x1: number, y1: number, corner: Corner, c: ColorKey): Shape
	return { kind = "tri", x = (x0 + x1) / 2, y = (y0 + y1) / 2, w = x1 - x0, h = y1 - y0, corner = corner, c = c }
end

local function add(list: { Shape }, more: { Shape }): { Shape }
	for _, sh in more do
		table.insert(list, sh)
	end
	return list
end

-- A crouched rider: hips on the seat, hands on the bars, feet on the pegs. The helmet
-- takes the ride's accent colour. Riders are never copied into flip outlines.
local function rider(hipX: number, hipY: number, handX: number, handY: number, footX: number, footY: number): { Shape }
	local shX, shY = hipX + 0.5, hipY + 0.72 -- shoulders lean toward the bars
	local kneeX, kneeY = (hipX + footX) / 2 + 0.45, (hipY + footY) / 2 + 0.2
	local elbowX, elbowY = (shX + handX) / 2, math.min(shY, handY) - 0.12
	local list = {
		bar(hipX, hipY, shX, shY, 0.42, "rider"), -- torso
		bar(hipX, hipY, kneeX, kneeY, 0.3, "rider"), -- thigh
		bar(kneeX, kneeY, footX, footY, 0.24, "rider"), -- shin
		bar(shX, shY, elbowX, elbowY, 0.2, "rider"), -- upper arm
		bar(elbowX, elbowY, handX, handY, 0.18, "rider"), -- forearm
		disc(shX + 0.2, shY + 0.4, 0.66, "accent"), -- helmet
		box(shX + 0.4, shY + 0.4, 0.2, 0.22, "glass"), -- visor
	}
	local neck = { shX + 0.05, shY + 0.1 }
	for _, sh in list do
		sh.outline = false
	end
	list[6].neck = neck
	list[7].neck = neck
	return list
end

-- A driver's head seen through a car window.
local function driver(x: number, y: number): Shape
	local head = disc(x, y, 0.5, "dark")
	head.outline = false
	head.neck = { x, y - 0.25 }
	return head
end

local W = { x = 1.9, r = 1 }
local function wheels(...: Wheel): { Wheel }
	return { ... }
end

-- Bicycle frame shared by the push bike and the e-bike, with its rider.
local function bicycleFrame(): { Shape }
	local t = 0.17
	return add({
		bar(-1.9, 0, -0.35, 1.25, t, "body"), -- seat stay
		bar(-0.35, 1.25, 1.25, 1.35, t, "body"), -- top tube
		bar(1.25, 1.35, 1.9, 0, t, "body"), -- fork
		bar(-1.9, 0, 0.15, 0, t, "body"), -- chain stay
		bar(0.15, 0, -0.35, 1.25, t, "body"), -- seat tube
		bar(0.15, 0, 1.25, 1.35, t, "body"), -- down tube
		disc(0.15, 0, 0.55, "accent"), -- chainring
		box(-0.45, 1.42, 0.75, 0.16, "dark"), -- saddle
		bar(1.25, 1.35, 1.1, 1.85, 0.13, "accent"), -- stem
		bar(0.95, 1.85, 1.35, 1.9, 0.13, "accent"), -- bars
	}, rider(-0.45, 1.55, 1.2, 1.9, 0.3, -0.1))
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
		-- A neon stunt bike: low swingarm, sharp tank and tail, long fenders.
		shapes = add({
			bar(-1.9, 0, -0.15, 0.4, 0.24, "accent"), -- swingarm
			bar(-0.15, 0.4, 1.0, 1.1, 0.24, "body"), -- frame
			box(0.15, 0.35, 0.8, 0.55, "dark"), -- engine
			tri(-0.1, 0.8, 1.1, 1.35, "tl", "body"), -- tank
			bar(-0.2, 1.05, -1.75, 1.3, 0.26, "body"), -- seat and tail
			tri(-2.0, 0.95, -1.15, 1.35, "tr", "body"), -- tail cowl
			bar(1.9, 0, 1.2, 1.5, 0.2, "accent"), -- fork
			bar(1.2, 1.5, 0.95, 1.75, 0.14, "accent"), -- bars
			bar(1.55, 1.2, 2.5, 1.0, 0.13, "body"), -- front fender
			bar(-0.1, 0.2, -1.85, 0.8, 0.15, "dark"), -- exhaust
			box(1.55, 1.45, 0.2, 0.3, "light"), -- headlight
		}, rider(-0.5, 1.4, 1.0, 1.75, 0.1, 0.35)),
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
		-- A road bike with a fairing.
		shapes = add({
			bar(-1.9, 0, -0.2, 0.45, 0.24, "accent"), -- swing arm
			box(0.05, 0.3, 1.0, 0.65, "dark"), -- engine
			box(0.35, 1.0, 1.4, 0.55, "body"), -- tank
			tri(1.05, 0.25, 1.9, 1.55, "br", "body"), -- fairing
			tri(1.15, 1.5, 1.75, 2.0, "br", "glass"), -- screen
			bar(-0.35, 1.05, -1.6, 1.15, 0.3, "dark"), -- seat
			tri(-2.05, 0.85, -1.3, 1.3, "tr", "body"), -- tail
			bar(1.9, 0, 1.35, 1.45, 0.2, "accent"), -- fork
			bar(-0.2, 0.15, -2.1, 0.55, 0.2, "accent"), -- exhaust
			box(1.85, 0.95, 0.15, 0.25, "light"), -- headlight
		}, rider(-0.6, 1.4, 1.2, 1.6, 0.1, 0.4)),
	},
	{
		id = "ebike",
		name = "Volt Cruiser",
		rarity = "Common",
		price = PRICE.Common,
		body = { 40, 160, 60 },
		accent = { 0, 200, 255 },
		wheels = wheels({ x = -1.9, r = 1 }, W),
		shapes = add(bicycleFrame(), {
			box(0.75, 0.7, 0.9, 0.35, "accent", math.rad(52)), -- battery
			box(1.45, 1.55, 0.25, 0.25, "light"), -- headlight
			disc(-1.9, 0, 0.7, "accent"), -- hub motor
		}),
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
		shapes = add({
			box(-1.0, 0.45, 2.5, 0.75, "body"), -- rear tub
			tri(-2.25, 0.08, -1.6, 0.82, "br", "body"), -- rounded back
			bar(-1.9, 0.85, -1.9, 1.75, 0.13, "accent"), -- canopy posts
			bar(0.35, 0.85, 0.35, 1.75, 0.13, "accent"),
			bar(-2.05, 1.8, 0.55, 1.8, 0.16, "body"), -- canopy
			bar(0.2, 0.55, 1.9, -0.2, 0.24, "body"), -- front fork
			bar(0.55, 1.15, 1.0, 1.25, 0.13, "accent"), -- bars
			box(-1.15, 0.95, 0.9, 0.2, "dark"), -- seat
		}, rider(-0.95, 1.1, 0.95, 1.25, 0.6, 0.3)),
	},
	{
		id = "tractor",
		name = "Furrow",
		rarity = "Common",
		price = PRICE.Common,
		body = { 40, 150, 40 },
		accent = { 210, 170, 0 },
		wheels = wheels({ x = -1.55, r = 1.45 }, { x = 1.9, r = 0.7 }),
		solidWheels = true,
		shapes = {
			box(0.85, 0.35, 2.2, 0.95, "body"), -- hood
			tri(1.95, -0.12, 2.45, 0.82, "tl", "body"), -- grille slope
			box(-1.15, 0.4, 1.4, 1.1, "body"), -- cab base
			bar(-2.75, 1.2, -0.75, 1.2, 0.3, "body"), -- rear fender
			bar(-1.85, 0.95, -1.85, 2.3, 0.13, "accent"), -- cab frame
			bar(-0.45, 0.95, -0.45, 2.3, 0.13, "accent"),
			box(-1.15, 2.35, 1.7, 0.16, "accent"), -- roof
			box(-1.15, 1.65, 1.2, 1.1, "glass"),
			driver(-1.0, 1.7),
			bar(1.3, 0.8, 1.3, 1.9, 0.18, "dark"), -- exhaust
			box(1.3, 1.95, 0.3, 0.12, "dark"),
			box(2.35, 0.55, 0.15, 0.25, "light"),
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
		solidWheels = true,
		shapes = {
			box(0, 0.25, 4.7, 0.85, "body"), -- lower body
			disc(-1.9, 0.0, 1.9, "body"), -- wheel arches
			disc(1.9, 0.0, 1.9, "body"),
			box(-0.7, 1.05, 2.3, 0.8, "body"), -- cabin
			tri(0.45, 0.65, 1.6, 1.45, "bl", "body"), -- windscreen slope
			tri(0.5, 0.72, 1.4, 1.32, "bl", "glass"),
			box(-0.75, 1.05, 1.9, 0.55, "glass"),
			bar(-0.4, 0.78, -0.4, 1.32, 0.1, "body"), -- door pillar
			driver(0.1, 1.08),
			bar(-2.35, 0.65, 2.35, 0.65, 0.07, "accent"), -- trim line
			box(2.3, 0.45, 0.2, 0.25, "light"), -- headlight
			box(-2.35, 0.5, 0.15, 0.25, "accent"), -- tail light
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
		solidWheels = true,
		shapes = {
			box(0, 0.2, 5, 0.75, "body"),
			disc(-1.9, 0.0, 2.0, "body"),
			disc(1.9, 0.0, 2.0, "body"),
			box(-0.6, 0.9, 1.9, 0.65, "body"),
			tri(0.35, 0.57, 1.7, 1.22, "bl", "body"), -- raked windscreen
			tri(-2.2, 0.57, -1.55, 1.22, "br", "body"), -- fastback
			tri(0.4, 0.63, 1.4, 1.12, "bl", "glass"),
			box(-0.55, 0.92, 1.5, 0.45, "glass"),
			driver(0.0, 0.95),
			-- The symbol on the door: a four-point star in a ring.
			disc(-0.2, 0.2, 0.75, "accent"),
			box(-0.2, 0.2, 0.42, 0.42, "dark", math.rad(45)),
			box(-0.2, 0.2, 0.2, 0.62, "accent"),
			box(-0.2, 0.2, 0.62, 0.2, "accent"),
			box(2.45, 0.35, 0.15, 0.2, "light"),
			box(-2.45, 0.4, 0.12, 0.2, "accent"),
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
		shapes = add({
			bar(-2.7, 0, 0.6, 0.55, 0.26, "body"), -- long frame
			tri(-0.5, 0.65, 1.0, 1.3, "tl", "body"), -- teardrop tank
			bar(-2.0, 0.85, -0.7, 0.85, 0.3, "dark"), -- seat
			bar(-2.3, 0.9, -2.55, 1.8, 0.15, "accent"), -- sissy bar
			bar(-3.3, 0.95, -2.2, 1.15, 0.14, "body"), -- rear fender
			bar(2.9, -0.1, 1.25, 1.6, 0.18, "accent"), -- raked fork
			bar(1.25, 1.6, 0.75, 2.15, 0.14, "accent"), -- ape hangers
			box(0.1, 0.25, 0.9, 0.6, "dark"), -- engine
			bar(-0.3, 0.1, -2.9, 0.35, 0.16, "accent"), -- exhaust
			box(1.55, 1.4, 0.22, 0.32, "light"),
		}, rider(-1.3, 1.1, 0.8, 2.1, 1.0, 0.25)),
	},
	{
		id = "limo",
		name = "Grand Stretch",
		rarity = "Rare",
		price = PRICE.Rare,
		body = { 30, 30, 40 },
		accent = { 200, 200, 210 },
		wheels = wheels({ x = -3.0, r = 0.75 }, { x = 3.0, r = 0.75 }),
		solidWheels = true,
		shapes = {
			box(0, 0.25, 7.4, 0.85, "body"),
			disc(-3.0, 0.0, 1.9, "body"),
			disc(3.0, 0.0, 1.9, "body"),
			box(-0.7, 1.05, 5.0, 0.75, "body"),
			tri(1.8, 0.67, 2.9, 1.42, "bl", "body"),
			tri(-3.7, 0.67, -3.2, 1.42, "br", "body"),
			box(-2.2, 1.05, 1.0, 0.45, "glass"),
			box(-1.0, 1.05, 1.0, 0.45, "glass"),
			box(0.2, 1.05, 1.0, 0.45, "glass"),
			tri(1.15, 0.82, 2.65, 1.28, "bl", "glass"),
			driver(1.25, 1.05),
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
		solidWheels = true,
		shapes = {
			box(0.1, 0.45, 5.2, 0.9, "body"),
			disc(-1.9, 0.1, 2.2, "body"),
			disc(1.9, 0.1, 2.2, "body"),
			box(0.65, 1.35, 1.5, 0.9, "body"), -- cab
			tri(1.4, 0.9, 2.0, 1.8, "bl", "body"), -- windscreen slope
			box(0.75, 1.4, 1.1, 0.55, "glass"),
			driver(0.95, 1.4),
			bar(-2.5, 0.9, -2.5, 1.35, 0.14, "accent"), -- bed walls
			bar(-2.5, 1.35, -0.1, 1.35, 0.14, "accent"),
			box(2.65, 0.6, 0.15, 0.3, "light"),
			box(2.75, 0.15, 0.2, 0.3, "accent"), -- bumper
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
			box(0, 1.65, 4.6, 0.85, "body"),
			box(-0.35, 2.45, 1.9, 0.8, "body"),
			tri(0.6, 2.05, 1.3, 2.85, "bl", "body"),
			box(-0.3, 2.45, 1.5, 0.5, "glass"),
			driver(0.1, 2.45),
			bar(-2.0, 0.8, -0.6, 1.25, 0.25, "accent"), -- suspension
			bar(2.0, 0.8, 0.6, 1.25, 0.25, "accent"),
			bar(-2.0, 0.8, -1.2, 1.3, 0.12, "dark"),
			bar(2.0, 0.8, 1.2, 1.3, 0.12, "dark"),
			box(0, 1.05, 2.0, 0.2, "dark"),
			bar(-1.0, 2.9, 0.4, 2.9, 0.12, "accent"), -- roof lights
			box(2.35, 1.8, 0.15, 0.3, "light"),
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
		solidWheels = true,
		shapes = {
			box(-1.1, 1.4, 4.6, 2.1, "accent"), -- container
			bar(-3.4, 0.9, -3.4, 2.45, 0.1, "dark"),
			bar(-2.2, 0.35, -2.2, 2.45, 0.08, "dark"),
			bar(-1.0, 0.35, -1.0, 2.45, 0.08, "dark"),
			bar(0.2, 0.35, 0.2, 2.45, 0.08, "dark"),
			box(-0.5, 0.15, 6.0, 0.3, "dark"), -- chassis
			box(2.05, 0.9, 1.3, 1.7, "body"), -- cab
			tri(2.7, 0.9, 3.1, 1.75, "bl", "body"), -- sloped nose
			box(2.05, 1.95, 1.3, 0.35, "body"), -- roof fairing
			box(2.3, 1.25, 0.8, 0.6, "glass"),
			driver(2.3, 1.25),
			disc(2.3, 0.0, 1.8, "body"), -- arch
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
		solidWheels = true,
		shapes = {
			bar(-0.1, 0.75, 1.95, 0.75, 1.1, "body"), -- round boiler
			box(-1.45, 1.05, 1.5, 1.8, "body"), -- cab
			box(-1.45, 1.4, 0.8, 0.6, "glass"),
			driver(-1.35, 1.4),
			box(-1.45, 2.05, 1.9, 0.2, "accent"), -- cab roof
			bar(1.4, 1.2, 1.4, 2.0, 0.4, "dark"), -- chimney
			box(1.4, 2.15, 0.65, 0.15, "accent"),
			disc(0.5, 1.4, 0.5, "accent"), -- dome
			tri(2.0, -0.6, 2.6, 0.3, "tl", "accent"), -- cowcatcher
			bar(1.9, -0.05, -1.9, -0.05, 0.12, "accent"), -- coupling rod
			bar(-0.1, 0.75, 1.95, 0.75, 0.08, "accent"), -- boiler band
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
		solidWheels = true,
		shapes = {
			box(-0.4, 0.15, 4.2, 0.6, "body"),
			tri(1.7, -0.15, 2.7, 0.45, "bl", "body"), -- wedge nose
			disc(-1.9, -0.05, 1.8, "body"),
			disc(1.9, -0.05, 1.8, "body"),
			tri(0.0, 0.45, 1.7, 0.95, "bl", "body"), -- windscreen
			tri(-2.4, 0.45, 0.0, 0.95, "br", "body"), -- fastback
			tri(0.1, 0.5, 1.3, 0.85, "bl", "glass"),
			driver(-0.15, 0.75),
			bar(-2.75, 1.1, -1.9, 1.1, 0.12, "accent"), -- wing
			bar(-2.4, 1.1, -2.2, 0.55, 0.1, "accent"),
			bar(-2.5, -0.05, 2.4, -0.05, 0.07, "accent"), -- side stripe
			box(2.4, 0.25, 0.3, 0.1, "light"),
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
		solidWheels = true,
		shapes = {
			box(0, 0.2, 5.0, 0.7, "body"),
			disc(-1.9, 0.3, 1.9, "body"), -- rounded haunches
			disc(1.9, 0.25, 1.8, "body"),
			box(-0.6, 0.75, 1.6, 0.55, "body"),
			tri(0.2, 0.47, 1.4, 1.02, "bl", "body"),
			tri(-2.4, 0.47, -1.4, 1.02, "br", "body"),
			tri(0.25, 0.52, 1.15, 0.92, "bl", "glass"),
			box(-0.6, 0.78, 1.3, 0.35, "glass"),
			driver(-0.1, 0.8),
			bar(-2.5, 0.05, 2.5, 0.05, 0.1, "accent"),
			bar(1.2, 0.4, 2.3, 0.4, 0.08, "accent"), -- hood vent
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
		solidWheels = true,
		shapes = {
			box(-0.3, 0.3, 4.6, 0.8, "body"),
			tri(1.9, -0.1, 2.9, 0.7, "bl", "body"), -- long armoured nose
			bar(-2.2, 0.0, 2.6, 0.0, 0.5, "body"), -- skirt
			box(-0.5, 1.0, 1.4, 0.6, "body"),
			tri(0.2, 0.7, 1.6, 1.3, "bl", "body"),
			tri(0.25, 0.75, 1.3, 1.2, "bl", "glass"),
			driver(-0.2, 1.05),
			tri(-2.8, 0.7, -1.4, 1.75, "bl", "body"), -- tail fin
			bar(-2.75, 1.7, -2.75, 0.75, 0.12, "accent"),
			box(-2.7, 0.35, 0.3, 0.4, "accent"), -- jet exhaust glow
			bar(-2.6, -0.05, 2.6, -0.05, 0.08, "accent"),
			box(2.6, 0.45, 0.3, 0.1, "accent"), -- headlight strip
		},
	},
	-- Secret (unlocked by achievements; never sold or in loot boxes) -------------------
	{
		id = "gyro",
		name = "Gyro",
		rarity = "Secret",
		price = 0,
		body = { 30, 210, 160 },
		accent = { 190, 255, 235 },
		-- One big fat wheel under a wide deck that reaches out front and back.
		wheels = { { x = 0, r = 1.45 } },
		solidWheels = true,
		shapes = add({
			box(0, 2.05, 5.2, 0.32, "body"), -- deck
			tri(2.6, 1.89, 3.2, 2.21, "bl", "body"), -- nose
			tri(-3.2, 1.89, -2.6, 2.21, "br", "body"), -- tail
			bar(-1.5, 1.95, 0, 0.45, 0.24, "body"), -- fork arms down to the axle
			bar(1.5, 1.95, 0, 0.45, 0.24, "body"),
			bar(-1.55, 2.25, 1.55, 2.25, 0.12, "accent"), -- fender over the wheel
			tri(-2.7, 1.3, -2.0, 1.89, "tr", "accent"), -- stabiliser fins
			tri(2.0, 1.3, 2.7, 1.89, "tl", "accent"),
			bar(1.35, 2.2, 1.15, 3.15, 0.14, "accent"), -- bar post
			box(2.95, 2.05, 0.18, 0.2, "light"),
			box(-2.95, 2.05, 0.18, 0.2, "accent"),
		}, rider(-0.35, 2.95, 1.15, 3.15, 0.35, 2.3)),
	},
	{
		id = "nova",
		name = "Nova",
		rarity = "Secret",
		price = 0,
		body = { 255, 110, 30 },
		accent = { 255, 225, 120 },
		-- A rocket dragster: giant back wheel, tiny front wheel, glowing exhaust.
		wheels = wheels({ x = -1.9, r = 1.3 }, { x = 1.9, r = 0.45 }),
		solidWheels = true,
		shapes = {
			bar(-1.9, 0.3, 2.9, -0.45, 0.32, "body"), -- long low chassis
			tri(1.6, -0.6, 3.1, -0.15, "bl", "body"), -- needle nose
			box(-1.5, 1.95, 2.2, 0.6, "body"), -- rocket riding over the back wheel
			tri(-0.4, 1.65, 0.4, 2.25, "bl", "body"), -- rocket cone
			box(-2.75, 1.95, 0.3, 0.5, "light"), -- exhaust glow
			bar(-3.05, 1.95, -3.6, 1.95, 0.3, "accent"), -- flame
			bar(-1.0, 1.65, -0.5, 0.25, 0.14, "accent"), -- struts
			bar(-2.0, 1.65, -1.9, 0.9, 0.14, "accent"),
			box(0.1, 0.45, 1.0, 0.45, "dark"), -- cockpit
			tri(0.6, 0.25, 1.4, 0.8, "bl", "glass"),
			driver(0.1, 0.7),
			box(2.95, -0.35, 0.2, 0.1, "light"),
		},
	},
	{
		id = "specter",
		name = "Specter",
		rarity = "Secret",
		price = 0,
		body = { 170, 240, 255 },
		accent = { 110, 200, 255 },
		seeThrough = 0.55,
		-- A ghost bike: see-through, with wisps trailing off the back.
		wheels = wheels({ x = -1.9, r = 1 }, W),
		shapes = add({
			bar(-1.9, 0, -0.15, 0.45, 0.24, "accent"), -- swingarm
			bar(-0.15, 0.45, 1.05, 1.15, 0.26, "body"), -- frame
			tri(-0.15, 0.8, 1.15, 1.4, "tl", "body"), -- tank
			bar(-0.2, 1.1, -1.7, 1.35, 0.26, "body"), -- seat
			bar(1.9, 0, 1.2, 1.5, 0.2, "accent"), -- fork
			bar(1.2, 1.5, 0.95, 1.75, 0.14, "accent"),
			bar(-1.7, 1.35, -3.0, 1.75, 0.2, "body"), -- wisps
			bar(-1.5, 1.0, -3.3, 1.05, 0.14, "accent"),
			bar(-1.3, 0.6, -2.8, 0.25, 0.1, "body"),
			bar(1.55, 1.2, 2.45, 1.05, 0.13, "body"),
		}, rider(-0.5, 1.45, 1.0, 1.75, 0.1, 0.35)),
	},
	{
		id = "halo",
		name = "Halo",
		rarity = "Secret",
		price = 0,
		body = { 235, 240, 245 },
		accent = { 255, 215, 120 },
		-- An all-white sport bike with a golden ring floating over the rider.
		wheels = wheels({ x = -1.9, r = 1 }, W),
		shapes = add({
			bar(-1.9, 0, -0.15, 0.4, 0.22, "body"), -- swingarm
			tri(-0.3, 0.2, 1.6, 1.4, "br", "body"), -- front fairing
			box(0.4, 0.45, 1.3, 0.6, "body"),
			bar(-0.2, 1.1, -1.7, 1.35, 0.26, "body"), -- seat and tail
			tri(-2.1, 0.95, -1.1, 1.4, "tr", "body"),
			tri(-1.6, 1.4, -0.7, 2.1, "br", "accent"), -- little wing
			bar(1.9, 0, 1.25, 1.45, 0.2, "accent"), -- fork
			bar(1.25, 1.45, 0.95, 1.75, 0.14, "accent"),
			tri(1.0, 1.4, 1.6, 1.9, "bl", "glass"), -- screen
			box(1.7, 1.1, 0.2, 0.25, "light"),
		}, add(rider(-0.5, 1.4, 1.0, 1.75, 0.1, 0.35), {
			{ kind = "bar", x = -0.15, y = 3.05, x2 = 0.75, y2 = 3.05, t = 0.13, c = "accent", outline = false }, -- the halo
		})),
	},
	{
		id = "monarch",
		name = "Monarch",
		rarity = "Secret",
		price = 0,
		body = { 110, 40, 170 },
		accent = { 255, 200, 60 },
		-- A royal chariot (no horses): big spoked wheels, a curled gold-trimmed front and
		-- a crowned rider standing at the rail.
		wheels = wheels({ x = -1.9, r = 1.2 }, { x = 1.9, r = 1.2 }),
		shapes = add({
			box(0, 0.75, 4.6, 0.5, "body"), -- floor
			tri(1.2, 1.0, 2.7, 2.3, "br", "body"), -- curled front shield
			bar(2.7, 2.3, 2.95, 2.75, 0.2, "accent"), -- curl tip
			box(-2.15, 1.35, 0.3, 1.2, "body"), -- back rail
			bar(-2.15, 1.95, 1.4, 1.95, 0.1, "accent"), -- side rail
			bar(-2.3, 0.5, 2.3, 0.5, 0.1, "accent"), -- gold trim
			disc(0.4, 0.75, 0.5, "accent"), -- crest
			bar(1.3, 2.05, 1.9, 2.05, 0.1, "dark"), -- reins rail
			-- Crown on the rider's helmet.
			{ kind = "box", x = 0.55, y = 3.52, w = 0.55, h = 0.12, c = "accent", outline = false },
			{ kind = "bar", x = 0.32, y = 3.55, x2 = 0.32, y2 = 3.75, t = 0.08, c = "accent", outline = false },
			{ kind = "bar", x = 0.55, y = 3.55, x2 = 0.55, y2 = 3.82, t = 0.08, c = "accent", outline = false },
			{ kind = "bar", x = 0.78, y = 3.55, x2 = 0.78, y2 = 3.75, t = 0.08, c = "accent", outline = false },
		}, rider(-0.15, 2.05, 1.5, 2.05, 0.25, 1.05)),
	},
	{
		id = "rift",
		name = "Rift Racer",
		rarity = "Secret",
		price = 0,
		body = { 0, 220, 255 },
		accent = { 255, 40, 200 },
		-- An angular car that looks split, its magenta copy sliding out from the cyan.
		wheels = wheels({ x = -1.9, r = 0.8 }, { x = 1.9, r = 0.8 }),
		solidWheels = true,
		shapes = {
			box(-0.25, 0.45, 4.4, 0.35, "accent"), -- the glitch copy, offset
			tri(1.85, 0.3, 2.85, 0.7, "bl", "accent"),
			box(-0.4, 0.2, 4.4, 0.5, "body"),
			tri(1.8, -0.05, 2.8, 0.45, "bl", "body"), -- wedge nose
			tri(-0.1, 0.45, 1.6, 1.05, "bl", "body"), -- screen
			tri(-2.6, 0.45, -0.1, 1.05, "br", "body"), -- fastback
			tri(0.0, 0.5, 1.25, 0.95, "bl", "glass"),
			driver(-0.25, 0.8),
			bar(-1.4, 1.2, -0.2, 1.2, 0.1, "accent"), -- roof glitch slivers
			bar(-2.9, 0.75, -2.1, 0.75, 0.12, "accent"),
			bar(-2.7, 1.15, -2.1, 1.15, 0.12, "body"), -- split wing
			box(2.6, 0.3, 0.25, 0.1, "light"),
		},
	},
	{
		id = "trophy",
		name = "Trophy Kart",
		rarity = "Secret",
		price = 0,
		body = { 255, 195, 40 },
		accent = { 230, 60, 60 },
		-- A go-kart built round a giant trophy cup.
		wheels = wheels({ x = -1.9, r = 0.6 }, { x = 1.9, r = 0.6 }),
		solidWheels = true,
		shapes = add({
			bar(-2.3, -0.3, 2.5, -0.3, 0.3, "accent"), -- low frame
			tri(1.6, -0.45, 2.7, 0.15, "bl", "accent"), -- nose
			box(-1.7, 0.05, 1.1, 0.35, "body"), -- trophy base
			bar(-1.7, 0.2, -1.7, 0.75, 0.22, "body"), -- stem
			box(-1.7, 1.45, 1.3, 1.0, "body"), -- cup
			tri(-2.35, 0.75, -1.7, 0.95, "tr", "body"),
			tri(-1.7, 0.75, -1.05, 0.95, "tl", "body"),
			bar(-2.35, 1.7, -2.6, 1.3, 0.12, "body"), -- handles
			bar(-1.05, 1.7, -0.8, 1.3, 0.12, "body"),
			bar(-2.35, 1.95, -1.05, 1.95, 0.1, "accent"), -- rim stripe
			bar(0.9, 0.0, 1.2, 0.75, 0.1, "dark"), -- steering column
			bar(1.05, 0.75, 1.35, 0.65, 0.12, "dark"),
		}, rider(-0.35, 0.15, 1.2, 0.72, 1.6, -0.15)),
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
