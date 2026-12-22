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
export type ColorKey =
	"body"
	| "accent"
	| "dark"
	| "light"
	| "glass"
	| "rider"
	-- Car paint, worked out from the ride's colours: a darker and a lighter body tone, a
	-- darker accent, tail lights and a dim under-car glow.
	| "shade"
	| "shine"
	| "shadeAccent"
	| "tail"
	| "glow"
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
	layer: number?, -- cars: paint order, higher is nearer the camera (see `car`)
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
	hub: ColorKey?, -- colour of the wheel spokes (default body)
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

-- Car building -----------------------------------------------------------------------
-- Cars are painted in layers. Layers 1 and 2 are the silhouette (what flip outlines and
-- ghosts show); every later layer is a detail drawn on top, a little nearer the camera,
-- so nothing flickers against the panel behind it.

-- A filled side profile between a `top` and a `bottom` line, each {x, y, x, y, ...} from
-- back to front over the same x range. Built from boxes and right triangles.
local function hull(c: ColorKey, top: { number }, bottom: { number }): { Shape }
	local function at(line: { number }, x: number): number
		for i = 3, #line, 2 do
			if x <= line[i] then
				local x0, y0 = line[i - 2], line[i - 1]
				return y0 + (line[i + 1] - y0) * (x - x0) / (line[i] - x0)
			end
		end
		return line[#line]
	end
	local xs: { number } = {}
	for _, line in { top, bottom } do
		for i = 1, #line, 2 do
			if not table.find(xs, line[i]) then
				table.insert(xs, line[i])
			end
		end
	end
	table.sort(xs)
	local list: { Shape } = {}
	for i = 2, #xs do
		local x0, x1 = xs[i - 1], xs[i]
		local t0, t1 = at(top, x0), at(top, x1)
		local b0, b1 = at(bottom, x0), at(bottom, x1)
		-- The slice is a box with a triangle above and below. Where the profile is too
		-- thin and slanted for that, it is cut at the middle of the thin part.
		local low, high = math.max(b0, b1), math.min(t0, t1)
		if high < low then
			local mid = (low + high) / 2
			low, high = mid, mid
		end
		if high - low > 0.001 then
			table.insert(list, box((x0 + x1) / 2, (low + high) / 2, x1 - x0, high - low, c))
		end
		local peak, dip = math.max(t0, t1), math.min(b0, b1)
		if peak - high > 0.005 then
			table.insert(list, tri(x0, high, x1, peak, if t0 > t1 then "bl" else "br", c))
		end
		if low - dip > 0.005 then
			table.insert(list, tri(x0, dip, x1, low, if b0 < b1 then "tl" else "tr", c))
		end
	end
	return list
end

-- Joined bars through {x, y, x, y, ...}.
local function line(c: ColorKey, t: number, points: { number }): { Shape }
	local list: { Shape } = {}
	for i = 3, #points, 2 do
		table.insert(list, bar(points[i - 2], points[i - 1], points[i], points[i + 1], t, c))
	end
	return list
end

-- A curved bar round (x, y), from angle a0 to a1 in degrees.
local function arc(c: ColorKey, t: number, x: number, y: number, r: number, a0: number, a1: number, pieces: number): { Shape }
	local points: { number } = {}
	for i = 0, pieces do
		local a = math.rad(a0 + (a1 - a0) * i / pieces)
		table.insert(points, x + r * math.cos(a))
		table.insert(points, y + r * math.sin(a))
	end
	return line(c, t, points)
end

-- A four-point star reaching r from its centre.
local function star(c: ColorKey, x: number, y: number, r: number): { Shape }
	local w = r * 0.32
	local list: { Shape } = {}
	for _, leg in { { r, w }, { w, r } } do
		local a, b = leg[1], leg[2]
		add(list, {
			tri(x, y, x + a, y + b, "bl", c),
			tri(x - a, y, x, y + b, "br", c),
			tri(x, y - b, x + a, y, "tl", c),
			tri(x - a, y - b, x, y, "tr", c),
		})
	end
	return list
end

type CarDef = {
	noArches: boolean?, -- wheels stand clear of the body
	under: { { Shape } }?, -- silhouette parts behind the body
	hull: { { Shape } },
	panels: { { Shape } }, -- each list is its own layer
	cabin: { top: { number }, bottom: { number } }?, -- window opening
	driver: { number }?, -- centre of the driver's helmet
	trim: { Shape }, -- pillars, seams and lights
	badge: { { Shape } }?,
}

local MAX_LAYER = 14 -- BikeView keeps this many in front of the body and behind the wheels

local function car(wheelList: { Wheel }, def: CarDef): { Shape }
	local shapes: { Shape } = {}
	local layer = 0
	local function paint(list: { Shape })
		layer += 1
		assert(layer <= MAX_LAYER, "too many layers")
		for _, sh in list do
			sh.layer = layer
			sh.outline = layer <= 2
			table.insert(shapes, sh)
		end
	end
	local function merge(lists: { { Shape } }?): { Shape }
		local all: { Shape } = {}
		for _, l in lists or {} do
			add(all, l)
		end
		return all
	end

	paint(merge(def.under))
	paint(merge(def.hull))
	for _, panel in def.panels do
		paint(panel)
	end
	if not def.noArches then
		-- Dark wheel wells, showing as a gap over the top of each tyre.
		local wells: { Shape } = {}
		for _, w in wheelList do
			table.insert(wells, disc(w.x, w.r - 1 + 0.07, 2 * w.r + 0.14, "dark"))
		end
		paint(wells)
	end
	local cabin = def.cabin
	if cabin then
		paint(hull("dark", cabin.top, cabin.bottom))
		local d = def.driver
		if d then
			local x, y = d[1], d[2]
			local helmet = disc(x, y, 0.4, "rider")
			local visor = box(x + 0.12, y + 0.02, 0.18, 0.13, "accent")
			helmet.neck = { x, y - 0.2 }
			visor.neck = helmet.neck
			paint({ helmet, box(x - 0.06, (y + cabin.bottom[2]) / 2, 0.3, math.max(0.05, y - cabin.bottom[2]), "rider") })
			paint({ visor })
		end
		paint(hull("glass", cabin.top, cabin.bottom))
	end
	paint(def.trim)
	for _, l in def.badge or {} do
		paint(l)
	end
	return shapes
end

local TRACTOR_WHEELS = wheels({ x = -1.55, r = 1.45 }, { x = 1.9, r = 0.7 })
local HATCH_WHEELS = wheels({ x = -1.9, r = 0.75 }, { x = 1.9, r = 0.75 })
local COUPE_WHEELS = wheels({ x = -1.9, r = 0.8 }, { x = 1.9, r = 0.8 })
local LIMO_WHEELS = wheels({ x = -3.0, r = 0.75 }, { x = 3.0, r = 0.75 })
local PICKUP_WHEELS = wheels({ x = -1.9, r = 0.9 }, { x = 1.9, r = 0.9 })
local MONSTER_WHEELS = wheels({ x = -2.0, r = 1.6 }, { x = 2.0, r = 1.6 })
local CARGO_WHEELS = wheels({ x = -2.7, r = 0.75 }, { x = -1.7, r = 0.75 }, { x = 2.3, r = 0.75 })
local SUPER_WHEELS = wheels({ x = -1.9, r = 0.75 }, { x = 1.9, r = 0.75 })
local GT_WHEELS = wheels({ x = -1.9, r = 0.78 }, { x = 1.9, r = 0.78 })
local SHADOW_WHEELS = wheels({ x = -1.9, r = 0.85 }, { x = 1.9, r = 0.85 })
local NOVA_WHEELS = wheels({ x = -1.9, r = 1.3 }, { x = 1.9, r = 0.45 })
local RIFT_WHEELS = wheels({ x = -1.9, r = 0.8 }, { x = 1.9, r = 0.8 })
local KART_WHEELS = wheels({ x = -1.9, r = 0.6 }, { x = 1.9, r = 0.6 })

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
		wheels = TRACTOR_WHEELS,
		solidWheels = true,
		hub = "accent",
		shapes = car(TRACTOR_WHEELS, {
			noArches = true,
			hull = {
				-- Rounded hood.
				hull("body", { -0.5, 0.85, 1.5, 0.82, 2.1, 0.72, 2.45, 0.5, 2.55, 0.2 }, { -0.5, -0.1, 2.3, -0.1, 2.55, 0.1 }),
				-- Cab, with a roof that overhangs.
				hull("body", { -1.9, 2.3, -0.5, 2.3, -0.25, 0.85 }, { -1.9, 0.1, -0.25, 0.1 }),
				hull("accent", { -2.25, 2.4, -2.05, 2.52, -0.4, 2.52, -0.1, 2.4 }, { -2.25, 2.3, -0.1, 2.3 }),
				{ bar(1.35, 0.8, 1.35, 1.85, 0.17, "accent"), bar(1.35, 1.85, 1.22, 2.05, 0.15, "accent") }, -- exhaust stack
				arc("body", 0.24, -1.55, 0.45, 1.6, 25, 160, 7), -- rear fender
			},
			panels = {
				hull("shade", { -0.3, 0.12, 2.5, 0.12 }, { -0.3, -0.1, 2.3, -0.1, 2.5, 0.08 }),
				{ bar(-0.2, 0.72, 2.0, 0.66, 0.07, "shine") },
			},
			cabin = { top = { -1.75, 2.18, -0.6, 2.18, -0.4, 1.0 }, bottom = { -1.75, 1.0, -0.4, 1.0 } },
			driver = { -0.95, 1.85 },
			trim = {
				bar(0.6, 0.5, 1.7, 0.47, 0.08, "dark"), -- hood vents
				bar(0.6, 0.32, 1.7, 0.3, 0.08, "dark"),
				bar(-0.2, 0.12, 2.3, 0.12, 0.07, "accent"),
				box(2.36, 0.4, 0.2, 0.2, "light"),
				box(-0.25, 2.2, 0.2, 0.14, "light"), -- work light
			},
		}),
	},
	{
		id = "hatchback",
		name = "Daily Driver",
		rarity = "Common",
		price = PRICE.Common,
		body = { 40, 90, 200 },
		accent = { 170, 180, 190 },
		wheels = HATCH_WHEELS,
		solidWheels = true,
		hub = "accent",
		-- A chunky little city car: tall round roof, short nose, roof spoiler.
		shapes = car(HATCH_WHEELS, {
			hull = {
				hull(
					"body",
					{ -2.85, 0.3, -2.77, 0.72, -2.4, 0.98, -1.95, 1.4, -1.6, 1.54, -0.7, 1.6, 0.1, 1.54, 0.55, 1.38, 1.3, 0.86, 2, 0.74, 2.67, 0.54, 2.9, 0.2 },
					{ -2.85, 0, -2.64, -0.4, 2.67, -0.4, 2.9, -0.1 }
				),
				{ bar(-2.64, 1.55, -1.7, 1.55, 0.12, "body") }, -- roof spoiler
			},
			panels = {
				hull("shade", { -2.8, -0.08, 2.86, -0.08 }, { -2.8, -0.15, -2.64, -0.4, 2.67, -0.4, 2.86, -0.15 }),
				{ bar(-2.48, 0.72, 1.3, 0.72, 0.06, "shine"), bar(1.3, 0.72, 2.48, 0.5, 0.06, "shine") },
			},
			cabin = {
				top = { -2.08, 0.9, -1.75, 1.34, -1.5, 1.42, -0.7, 1.46, 0.05, 1.41, 0.45, 1.27, 1.05, 0.86 },
				bottom = { -2.08, 0.84, 1.05, 0.82 },
			},
			driver = { 0.05, 1.1 },
			trim = {
				bar(-0.55, 0.84, -0.6, 1.46, 0.12, "body"), -- pillars
				bar(-1.5, 0.84, -1.6, 1.4, 0.1, "body"),
				bar(-0.55, 0.65, -0.5, -0.05, 0.04, "shade"), -- door
				bar(0.75, 0.65, 0.7, -0.05, 0.04, "shade"),
				bar(-0.4, 0.5, -0.15, 0.5, 0.07, "accent"), -- handle
				box(0.85, 0.88, 0.2, 0.14, "body"), -- mirror
				bar(-0.95, -0.3, 0.95, -0.3, 0.07, "accent"), -- glow strip
				bar(2.35, 0.46, 2.7, 0.34, 0.13, "light"),
				bar(-2.7, 0.62, -2.75, 0.38, 0.11, "tail"),
			},
		}),
	},
	-- Rare -----------------------------------------------------------------------------
	{
		id = "emblem",
		name = "Starline Coupe",
		rarity = "Rare",
		price = PRICE.Rare,
		body = { 150, 20, 60 },
		accent = { 255, 210, 90 },
		wheels = COUPE_WHEELS,
		solidWheels = true,
		hub = "accent",
		-- A classic long-nosed coupe: round haunches, a sweeping fastback and chrome.
		shapes = car(COUPE_WHEELS, {
			hull = {
				hull(
					"body",
					{ -3.05, 0.3, -2.97, 0.6, -2.6, 0.8, -1.9, 0.98, -1.4, 1.2, -0.9, 1.34, -0.4, 1.37, 0.05, 1.27, 0.65, 0.88, 1.2, 0.86, 1.9, 0.84, 2.68, 0.68, 3.05, 0.42, 3.13, 0.15 },
					{ -3.05, 0.05, -2.85, -0.35, 2.85, -0.35, 3.13, 0 }
				),
			},
			panels = {
				hull("shade", { -2.95, -0.02, 3.05, -0.02 }, { -2.95, -0.12, -2.85, -0.35, 2.85, -0.35, 3.05, -0.1 }),
				line("shine", 0.06, { -2.77, 0.62, -1.9, 0.78, -1.2, 0.72, 1.2, 0.72, 1.9, 0.74, 2.77, 0.56 }),
			},
			cabin = {
				top = { -1.75, 0.92, -1.3, 1.12, -0.85, 1.22, -0.4, 1.25, 0, 1.15, 0.45, 0.86 },
				bottom = { -1.75, 0.86, 0.45, 0.82 },
			},
			driver = { -0.35, 1.0 },
			trim = {
				bar(-0.95, 0.84, -1, 1.24, 0.1, "body"), -- pillar
				bar(-1.05, 0.05, 1.05, 0.05, 0.07, "accent"), -- chrome spear
				bar(-2.95, 0.02, -3.07, 0.12, 0.14, "accent"), -- bumpers
				bar(2.97, 0.0, 3.13, 0.12, 0.14, "accent"),
				bar(1, 0.5, 1, 0.25, 0.07, "dark"), -- side vents
				bar(0.82, 0.5, 0.82, 0.25, 0.07, "dark"),
				disc(2.85, 0.42, 0.24, "light"),
				disc(-2.87, 0.46, 0.18, "tail"),
			},
			-- The symbol on the door: a four-point star in a ring.
			badge = {
				{ disc(-0.2, 0.36, 0.62, "accent") },
				{ disc(-0.2, 0.36, 0.5, "dark") },
				star("accent", -0.2, 0.36, 0.26),
			},
		}),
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
		body = { 46, 43, 66 },
		accent = { 200, 200, 210 },
		wheels = LIMO_WHEELS,
		solidWheels = true,
		hub = "accent",
		shapes = car(LIMO_WHEELS, {
			hull = {
				hull(
					"body",
					{ -4.0, 0.3, -3.92, 0.62, -3.5, 0.78, -3.15, 0.9, -2.8, 1.28, -2.45, 1.4, 1.1, 1.42, 1.5, 1.32, 2.15, 0.88, 3.1, 0.8, 3.65, 0.66, 3.95, 0.4, 4.02, 0.1 },
					{ -4.0, 0.0, -3.85, -0.4, 3.8, -0.4, 4.02, -0.05 }
				),
				{ bar(-3.55, 0.75, -3.8, 1.25, 0.06, "accent") }, -- aerial
			},
			panels = {
				hull("shade", { -3.92, -0.08, 3.95, -0.08 }, { -3.92, -0.2, -3.85, -0.4, 3.8, -0.4, 3.95, -0.15 }),
				line("shine", 0.06, { -3.7, 0.66, -3.0, 0.72, 2.2, 0.72, 3.0, 0.68, 3.7, 0.52 }),
			},
			cabin = {
				top = { -2.95, 0.92, -2.65, 1.2, -2.4, 1.28, 1.05, 1.3, 1.4, 1.2, 1.9, 0.88 },
				bottom = { -2.95, 0.84, 1.9, 0.84 },
			},
			driver = { 1.0, 1.05 },
			trim = {
				bar(-2.0, 0.84, -2.0, 1.3, 0.13, "body"), -- pillars
				bar(-1.1, 0.84, -1.1, 1.3, 0.13, "body"),
				bar(-0.2, 0.84, -0.2, 1.3, 0.13, "body"),
				bar(0.65, 0.84, 0.65, 1.3, 0.13, "body"),
				bar(-1.1, 0.6, -1.1, 0.0, 0.04, "shade"), -- doors
				bar(-0.2, 0.6, -0.2, 0.0, 0.04, "shade"),
				bar(0.65, 0.6, 0.65, 0.0, 0.04, "shade"),
				bar(-2.05, 0.2, 2.05, 0.2, 0.08, "accent"), -- chrome line
				bar(-2.05, -0.3, 2.05, -0.3, 0.08, "glow"), -- light under the sills
				bar(-3.84, 0.05, -3.98, 0.12, 0.13, "accent"), -- bumpers
				bar(3.86, 0.0, 4.0, 0.08, 0.13, "accent"),
				bar(3.62, 0.5, 3.86, 0.38, 0.13, "light"),
				bar(-3.84, 0.52, -3.9, 0.32, 0.12, "tail"),
			},
		}),
	},
	{
		id = "pickup",
		name = "Workhorse",
		rarity = "Rare",
		price = PRICE.Rare,
		body = { 160, 90, 20 },
		accent = { 170, 175, 180 },
		wheels = PICKUP_WHEELS,
		solidWheels = true,
		hub = "accent",
		-- A lifted off-roader: open bed, roll bar with lamps, bull bar.
		shapes = car(PICKUP_WHEELS, {
			hull = {
				hull("body", { -3.05, 1.05, 1.3, 1.05, 2.48, 1, 2.9, 0.85, 3, 0.5 }, { -3.05, 0.1, -2.9, -0.1, 2.9, -0.1, 3, 0.1 }),
				hull("body", { -0.55, 1.75, -0.35, 1.92, 0.55, 1.92, 0.8, 1.8, 1.4, 1.05 }, { -0.55, 1, 1.4, 1 }),
				line("accent", 0.14, { -1.6, 1.05, -0.95, 1.85, -0.6, 1.85 }), -- roll bar
				line("accent", 0.13, { 2.95, 0.05, 3.2, 0.15, 3.2, 0.75, 2.95, 0.85 }), -- bull bar
			},
			panels = {
				hull("shade", { -3, 0.2, 2.98, 0.2 }, { -3, 0.05, -2.9, -0.1, 2.9, -0.1, 2.98, 0.1 }),
				{ bar(-3, 0.98, -0.6, 0.98, 0.1, "shade"), bar(1.3, 0.88, 2.64, 0.84, 0.06, "shine") }, -- bed rail, hood edge
			},
			cabin = {
				top = { -0.4, 1.68, -0.28, 1.78, 0.5, 1.78, 0.72, 1.68, 1.18, 1.1 },
				bottom = { -0.4, 1.08, 1.18, 1.08 },
			},
			driver = { 0.35, 1.42 },
			trim = {
				bar(0.02, 1.08, 0.02, 1.8, 0.1, "body"), -- pillar
				bar(0.02, 0.9, 0.02, 0.25, 0.04, "shade"), -- door
				bar(1.05, 0.9, 1, 0.25, 0.04, "shade"),
				bar(0.15, 0.8, 0.4, 0.8, 0.08, "accent"), -- handle
				bar(-0.95, 0.0, 0.95, 0.0, 0.13, "accent"), -- side step
				disc(-0.82, 1.98, 0.24, "light"), -- lamps
				box(2.8, 0.68, 0.18, 0.24, "light"),
				box(-2.98, 0.72, 0.12, 0.3, "tail"),
			},
		}),
	},
	-- Epic -----------------------------------------------------------------------------
	{
		id = "monster",
		name = "Crusher",
		rarity = "Epic",
		price = PRICE.Epic,
		body = { 200, 40, 160 },
		accent = { 230, 230, 60 },
		wheels = MONSTER_WHEELS,
		solidWheels = true,
		hub = "accent",
		-- A pickup body jacked up over huge tyres on a tube frame with coil shocks.
		shapes = car(MONSTER_WHEELS, {
			noArches = true,
			under = {
				line("accent", 0.2, { -2.0, 0.6, -0.8, 1.0, 0.8, 1.0, 2.0, 0.6 }), -- frame
				line("accent", 0.14, { -2.0, 0.6, -0.55, 1.7, 0, 1.0, 0.55, 1.7, 2.0, 0.6 }),
			},
			hull = {
				hull(
					"body",
					{ -2.95, 2.5, -2.8, 2.75, 1.0, 2.72, 2.2, 2.62, 2.75, 2.4, 2.9, 2.0 },
					{ -2.95, 2.1, -2.5, 1.8, -0.9, 1.55, 0.9, 1.55, 2.5, 1.8, 2.9, 1.9 }
				),
				hull("body", { -1.2, 2.75, -0.95, 3.4, -0.7, 3.5, 0.2, 3.5, 0.5, 3.36, 1.1, 2.72 }, { -1.2, 2.6, 1.1, 2.6 }),
				{ bar(-0.8, 3.62, 0.25, 3.62, 0.14, "accent") }, -- lamp rail
			},
			panels = {
				hull("shade", { -2.7, 2.0, -0.9, 1.78, 0.9, 1.78, 2.7, 2.0 }, { -2.7, 1.9, -0.9, 1.55, 0.9, 1.55, 2.7, 1.86 }),
				-- Lightning slash down the side.
				line("accent", 0.13, { -2.6, 2.45, -1.2, 2.2, -1.0, 2.42, 0.3, 2.1, 0.5, 2.36, 2.5, 2.12 }),
			},
			cabin = {
				top = { -1.0, 2.85, -0.82, 3.28, -0.62, 3.36, 0.15, 3.36, 0.4, 3.26, 0.88, 2.78 },
				bottom = { -1.0, 2.76, 0.88, 2.74 },
			},
			driver = { 0.05, 3.03 },
			trim = {
				bar(-0.35, 2.75, -0.35, 3.38, 0.11, "body"), -- pillar
				box(-0.65, 3.66, 0.2, 0.2, "light"), -- lamps
				box(-0.28, 3.66, 0.2, 0.2, "light"),
				box(0.1, 3.66, 0.2, 0.2, "light"),
				box(2.68, 2.2, 0.16, 0.26, "light"),
				box(-2.85, 2.4, 0.12, 0.26, "tail"),
			},
		}),
	},
	{
		id = "cargo",
		name = "Long Haul",
		rarity = "Epic",
		price = PRICE.Epic,
		body = { 200, 60, 30 },
		accent = { 60, 120, 200 },
		wheels = CARGO_WHEELS,
		solidWheels = true,
		-- A long-haul truck: ribbed container, sleeper cab with a wind deflector.
		shapes = car(CARGO_WHEELS, {
			hull = {
				hull("accent", { -3.5, 2.5, 0.85, 2.5 }, { -3.5, 0.4, 0.85, 0.4 }), -- container
				hull("body", { 1.05, 2.3, 1.4, 2.32, 2.0, 2.0, 2.4, 1.85, 2.85, 1.0, 3.15, 0.85, 3.25, 0.5 }, { 1.05, -0.1, 3.1, -0.35, 3.25, -0.2 }),
				{ bar(-3.4, 0.2, 1.2, 0.2, 0.3, "body") }, -- chassis
				{ bar(0.96, 0.6, 0.96, 2.35, 0.1, "accent") }, -- exhaust stack
			},
			panels = {
				{
					bar(-3.45, 2.38, 0.8, 2.38, 0.1, "shadeAccent"), -- container rails
					box(-1.325, 0.5, 4.35, 0.2, "shadeAccent"),
				},
				-- Ribs.
				{
					box(-2.95, 1.45, 0.08, 1.7, "shadeAccent"),
					box(-2.4, 1.45, 0.08, 1.7, "shadeAccent"),
					box(-1.85, 1.45, 0.08, 1.7, "shadeAccent"),
					box(-1.3, 1.45, 0.08, 1.7, "shadeAccent"),
					box(-0.75, 1.45, 0.08, 1.7, "shadeAccent"),
					box(-0.2, 1.45, 0.08, 1.7, "shadeAccent"),
					box(0.35, 1.45, 0.08, 1.7, "shadeAccent"),
				},
			},
			cabin = { top = { 1.7, 1.78, 2.28, 1.76, 2.62, 1.12 }, bottom = { 1.7, 1.1, 2.62, 1.1 } },
			driver = { 2.05, 1.42 },
			trim = {
				bar(1.55, 1.85, 1.55, 0.65, 0.04, "shade"), -- door
				bar(1.7, 0.9, 1.95, 0.9, 0.08, "light"), -- handle
				bar(1.15, 2.1, 1.8, 1.95, 0.07, "shine"),
				bar(-1.1, -0.02, 1.2, -0.02, 0.08, "accent"), -- side guard
				box(3.12, 0.55, 0.16, 0.24, "light"),
				box(-3.44, 0.3, 0.12, 0.24, "tail"),
				box(1.3, 2.36, 0.2, 0.1, "light"), -- marker lamp
			},
		}),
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
		wheels = SUPER_WHEELS,
		solidWheels = true,
		hub = "accent",
		-- An original mid-engined wedge: cab far forward, open side duct that spirals
		-- back to the engine, tall wing on swept struts.
		shapes = car(SUPER_WHEELS, {
			hull = {
				hull(
					"body",
					{ -2.95, 0.5, -2.85, 0.72, -1.9, 0.82, -1.1, 0.98, -0.5, 1.1, 0, 1.08, 0.5, 0.95, 1.2, 0.72, 1.9, 0.66, 2.56, 0.42, 3.05, 0.08, 3.25, -0.18 },
					{ -2.95, 0.1, -2.64, -0.3, -2, -0.45, 3, -0.45, 3.25, -0.25 }
				),
				hull("accent", { -3.3, 1.42, -3.05, 1.42, -1.9, 1.32 }, { -3.3, 1.32, -1.9, 1.24 }), -- wing
				{ bar(-2.56, 0.7, -2.9, 1.3, 0.11, "accent"), bar(-2, 0.75, -2.32, 1.28, 0.11, "accent") },
			},
			panels = {
				hull("shade", { -2.72, -0.15, 0.4, -0.2, 3.2, -0.24 }, { -2.72, -0.25, -2, -0.45, 3, -0.45, 3.2, -0.28 }),
				line("shine", 0.06, { -2.8, 0.62, -1.9, 0.72, -1.3, 0.7, 0.8, 0.62, 1.9, 0.56, 2.56, 0.3 }),
				hull("dark", { -1.05, 0.58, 0, 0.32, 0.35, 0.02 }, { -1.05, 0.1, -0.4, -0.02, 0.35, 0 }), -- side duct
			},
			cabin = { top = { -0.75, 0.86, -0.45, 1, 0, 0.98, 0.45, 0.86, 1.05, 0.68 }, bottom = { -0.75, 0.74, 1.05, 0.64 } },
			driver = { 0.0, 0.8 },
			trim = {
				bar(-0.95, 0.42, -0.25, 0.28, 0.07, "accent"), -- blades in the duct
				bar(-0.95, 0.24, 0, 0.13, 0.07, "accent"),
				bar(-1.65, 0.88, -1.25, 0.8, 0.06, "dark"), -- engine louvres
				bar(-1.45, 0.94, -1.05, 0.87, 0.06, "dark"),
				bar(-1, -0.36, 1, -0.36, 0.08, "accent"), -- glow strip
				bar(2.4, 0.36, 2.9, 0.12, 0.09, "light"),
				bar(-2.88, 0.6, -2.88, 0.36, 0.12, "tail"),
				bar(-2.8, 0.08, -2.92, 0.08, 0.16, "accent"), -- exhaust
			},
		}),
	},
	{
		id = "aurora",
		name = "Aurora V12",
		rarity = "Legendary",
		price = PRICE.Legendary,
		body = { 230, 230, 235 },
		accent = { 0, 190, 255 },
		wheels = GT_WHEELS,
		solidWheels = true,
		hub = "accent",
		-- A flowing grand tourer: one unbroken curve nose to tail, a glass teardrop and a
		-- ribbon of light that runs the whole side.
		shapes = car(GT_WHEELS, {
			hull = {
				hull(
					"body",
					{ -3.15, 0.42, -2.9, 0.62, -2.4, 0.8, -1.8, 0.88, -1.3, 1, -0.8, 1.14, -0.3, 1.18, 0.15, 1.1, 0.8, 0.82, 1.4, 0.8, 1.9, 0.78, 2.48, 0.64, 2.95, 0.36, 3.15, 0.02 },
					{ -3.15, 0.32, -2.9, -0.1, -2.48, -0.42, 2.85, -0.42, 3.15, -0.12 }
				),
			},
			panels = {
				hull("shade", { -2.85, -0.12, 0, -0.22, 3.08, -0.14 }, { -2.85, -0.16, -2.48, -0.42, 2.85, -0.42, 3.08, -0.18 }),
				line("accent", 0.09, { -2.9, 0.45, -2.16, 0.7, -1.6, 0.68, -1.1, 0.45, -0.4, 0.2, 0.4, 0.16, 1, 0.42, 1.5, 0.66, 2, 0.66, 2.72, 0.42 }),
			},
			cabin = {
				top = { -1.65, 0.82, -1.2, 0.93, -0.75, 1.04, -0.3, 1.07, 0.1, 1, 0.65, 0.76 },
				bottom = { -1.65, 0.76, -0.8, 0.66, 0.65, 0.72 },
			},
			driver = { -0.2, 0.86 },
			trim = {
				bar(-0.7, 0.68, -0.85, 1.04, 0.08, "body"), -- pillar
				bar(-1, -0.33, 1, -0.33, 0.07, "accent"), -- glow strip
				bar(2.56, 0.5, 2.96, 0.24, 0.08, "light"),
				bar(-3.1, 0.4, -2.85, 0.52, 0.1, "tail"),
				bar(-2.56, -0.22, -2.8, -0.18, 0.12, "accent"), -- exhaust
			},
		}),
	},
	{
		id = "shadow",
		name = "Shadow Interceptor",
		rarity = "Legendary",
		price = PRICE.Legendary,
		body = { 42, 40, 58 },
		accent = { 255, 90, 20 },
		wheels = SHADOW_WHEELS,
		solidWheels = true,
		hub = "accent",
		-- An original stealth coupe: flat facets, a chopped tail and hot orange seams.
		shapes = car(SHADOW_WHEELS, {
			hull = {
				hull(
					"body",
					{ -3.05, 0.85, -2.9, 1, -1.2, 1.32, -0.2, 1.38, 0.95, 0.9, 2.32, 0.76, 3.05, 0.4, 3.2, 0.1 },
					{ -3.05, 0.45, -2.72, -0.4, 2.72, -0.4, 3.2, 0 }
				),
			},
			panels = {
				hull("shade", { -2.85, 0, 0, 0.12, 3.12, 0 }, { -2.85, -0.1, -2.72, -0.4, 2.72, -0.4, 3.12, -0.06 }), -- lower armour
				hull("shine", { -2.85, 0.9, -1.9, 1.02, -1.1, 0.78, 0.95, 0.74, 2.24, 0.7 }, { -2.85, 0.86, -1.1, 0.7, 2.24, 0.64 }), -- shoulder facet
			},
			cabin = { top = { -1.35, 1, -1.1, 1.2, -0.25, 1.25, 0.6, 0.9 }, bottom = { -1.35, 0.9, 0.6, 0.86 } },
			driver = { -0.25, 1.02 },
			trim = {
				bar(-0.75, 0.88, -0.85, 1.22, 0.12, "body"), -- pillar
				bar(-1, 0.2, -0.3, 0.42, 0.07, "accent"), -- glowing seams
				bar(-0.3, 0.42, 0.6, 0.42, 0.07, "accent"),
				bar(0.6, 0.42, 1, 0.26, 0.07, "accent"),
				bar(-1, -0.3, 1, -0.3, 0.08, "accent"),
				bar(1.2, 0.78, 2.16, 0.68, 0.05, "accent"),
				bar(-2.96, 0.86, -2.92, 0.4, 0.12, "accent"), -- tail light bar
				bar(2.64, 0.52, 3.02, 0.3, 0.09, "accent"), -- headlight strip
				bar(-2.48, 0.62, -1.7, 0.74, 0.05, "dark"), -- louvres
			},
		}),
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
		wheels = NOVA_WHEELS,
		solidWheels = true,
		hub = "accent",
		shapes = car(NOVA_WHEELS, {
			noArches = true,
			under = {
				{ bar(-1.2, 1.7, -0.6, 0.3, 0.15, "accent"), bar(-0.3, 1.7, 0.1, 0.5, 0.13, "accent") }, -- rocket struts
				-- Flame: three tongues, longest in the middle.
				{
					tri(-3.75, 1.98, -2.85, 2.2, "br", "accent"),
					tri(-3.75, 1.76, -2.85, 1.98, "tr", "accent"),
				},
			},
			hull = {
				-- Long low chassis that tapers to a needle.
				hull("body", { -1.9, 0.55, -0.6, 0.6, 0.6, 0.42, 1.9, -0.05, 2.7, -0.35, 3.2, -0.55 }, { -1.9, 0.1, 0.5, -0.45, 3.2, -0.62 }),
				-- Rocket riding over the back wheel.
				hull("body", { -2.7, 2.22, -2.4, 2.32, -0.9, 2.34, -0.3, 2.24, 0.3, 2.08, 0.6, 1.98 }, { -2.7, 1.74, -2.4, 1.64, -0.9, 1.62, -0.3, 1.72, 0.3, 1.88, 0.6, 1.98 }),
				{ tri(-2.75, 2.28, -1.9, 2.85, "br", "body") }, -- fin
				{ box(-2.78, 1.98, 0.2, 0.42, "accent") }, -- nozzle
			},
			panels = {
				hull("shade", { -2.6, 1.82, -0.9, 1.8, 0.2, 1.88 }, { -2.6, 1.7, -2.4, 1.66, -0.9, 1.64, 0.2, 1.86 }),
				{
					bar(-2.35, 2.2, -0.6, 2.2, 0.06, "shine"),
					box(-0.55, 1.98, 0.14, 0.6, "accent"), -- bands
					box(-2.0, 1.98, 0.14, 0.66, "accent"),
					bar(0.6, 0.25, 2.6, -0.42, 0.07, "accent"),
				},
			},
			cabin = { top = { -0.45, 0.62, -0.3, 1.02, 0.1, 1.08, 0.5, 0.88, 1.1, 0.3 }, bottom = { -0.45, 0.4, 1.1, 0.2 } },
			driver = { 0.05, 0.74 },
			trim = {
				bar(-2.9, 1.98, -3.15, 1.98, 0.18, "light"), -- white-hot core
				bar(2.75, -0.45, 2.95, -0.52, 0.08, "light"),
			},
		}),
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
		wheels = RIFT_WHEELS,
		solidWheels = true,
		hub = "accent",
		shapes = car(RIFT_WHEELS, {
			-- The glitch copy, slipped up and back.
			under = {
				hull(
					"accent",
					{ -3.2, 0.72, -2.95, 0.98, -0.6, 1.34, 0, 1.32, 1.4, 0.95, 2.9, 0.45 },
					{ -3.2, 0.5, -2.85, 0.2, 2.9, 0.2 }
				),
			},
			hull = {
				hull(
					"body",
					{ -2.85, 0.55, -2.6, 0.82, -0.4, 1.18, 0.15, 1.16, 1.2, 0.8, 2, 0.7, 2.85, 0.32, 3.2, -0.1 },
					{ -2.85, 0.2, -2.45, -0.42, 2.85, -0.42, 3.2, -0.2 }
				),
			},
			panels = {
				hull("shade", { -2.75, -0.1, 0, 0, 3.13, -0.16 }, { -2.75, -0.12, -2.45, -0.42, 2.85, -0.42, 3.13, -0.22 }),
				-- The rift: a jagged magenta tear right through the car.
				line("accent", 0.13, { -0.95, 1.05, -0.6, 0.55, -0.95, 0.3, -0.5, -0.4 }),
				{
					bar(-3, 0.62, -2.22, 0.62, 0.09, "accent"), -- slices out of place
					bar(1.75, 0.55, 2.53, 0.4, 0.07, "accent"),
				},
			},
			cabin = { top = { -0.6, 0.98, -0.35, 1.08, 0.12, 1.06, 0.95, 0.78 }, bottom = { -0.45, 0.72, 0.95, 0.7 } },
			driver = { 0.05, 0.88 },
			trim = {
				bar(0.1, 0.35, 1, 0.25, 0.05, "shine"),
				bar(-0.2, -0.32, 1.05, -0.32, 0.08, "accent"),
				bar(2.53, 0.38, 2.91, 0.14, 0.09, "light"),
				bar(-2.75, 0.55, -2.75, 0.28, 0.11, "tail"),
			},
		}),
	},
	{
		id = "trophy",
		name = "Trophy Kart",
		rarity = "Secret",
		price = 0,
		body = { 255, 195, 40 },
		accent = { 230, 60, 60 },
		-- A go-kart built round a giant trophy cup.
		wheels = KART_WHEELS,
		solidWheels = true,
		shapes = add(car(KART_WHEELS, {
			noArches = true,
			hull = {
				-- Low tub with a kicked-up nose.
				hull(
					"accent",
					{ -2.5, 0.0, -2.3, 0.12, 0.2, 0.0, 1.1, 0.05, 1.7, 0.42, 2.3, 0.25, 2.85, -0.2 },
					{ -2.5, -0.2, -2.3, -0.45, 2.6, -0.45, 2.85, -0.3 }
				),
				-- The cup: flared bowl, stem and stepped base.
				hull("body", { -2.5, 2.05, -0.9, 2.05 }, { -2.5, 1.9, -2.3, 1.2, -2.0, 0.85, -1.7, 0.78, -1.4, 0.85, -1.1, 1.2, -0.9, 1.9 }),
				{ bar(-1.7, 0.4, -1.7, 0.85, 0.24, "body"), box(-1.7, 0.42, 0.75, 0.16, "body"), box(-1.7, 0.24, 1.15, 0.24, "body") },
				line("body", 0.12, { -2.4, 1.85, -2.85, 1.75, -2.8, 1.4, -2.3, 1.2 }), -- handles
				line("body", 0.12, { -1.0, 1.85, -0.55, 1.75, -0.6, 1.4, -1.1, 1.2 }),
				line("accent", 0.13, { 0.75, 0.1, 1.15, 0.72, 1.35, 0.66 }), -- steering
			},
			panels = {
				hull("shadeAccent", { -2.4, -0.25, 2.75, -0.25 }, { -2.4, -0.35, -2.3, -0.45, 2.6, -0.45, 2.75, -0.36 }),
				{
					bar(-2.2, 1.9, -2.0, 1.15, 0.12, "light"), -- gleam
					bar(-2.42, 2.0, -0.98, 2.0, 0.1, "shine"),
					bar(1.75, 0.28, 2.5, 0.0, 0.08, "body"),
				},
				star("accent", -1.6, 1.45, 0.38),
			},
			trim = {
				bar(-1.2, -0.33, 1.3, -0.33, 0.07, "body"),
				box(2.6, -0.1, 0.16, 0.12, "light"),
				bar(-0.75, 0.1, -0.95, 0.75, 0.2, "dark"), -- seat back
			},
		}), rider(-0.35, 0.15, 1.2, 0.72, 1.6, -0.15)),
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
