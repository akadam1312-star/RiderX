--!strict
-- Every ride you can unlock, with its rarity, its price in shards and its look.
-- All rides share the same physics (wheels, size and handling): the look is cosmetic,
-- so no ride is better than another and runs stay fair.
--
-- Looks are plain data drawn by the client. Body space: x forward, y up, studs. The
-- physics wheels sit at x = +-1.9 with radius 1, so the ground is at y = -1. A visual
-- wheel of radius r is drawn centred at y = r - 1 so it still touches the ground.

local BellMesh = require("./BellMesh")
local Recolors = require("./Recolors")

-- Secret rides can't be bought or won from loot boxes: each comes with an achievement.
export type Rarity = "Common" | "Rare" | "Epic" | "Legendary" | "Mythic" | "Secret"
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
	-- Skins for the faces you see from the front: lit tops, shaded nose, windscreens.
	| "top"
	| "front"
	| "screen"
	-- The rider's darker torso and their visor.
	| "suit"
	| "visor"
export type RGB = { number }
-- Which corner of a "tri" holds the right angle (body space: r = forward, t = up).
export type Corner = "bl" | "br" | "tl" | "tr"

-- A curved arm or horn: x, y and how thick it is at each of its joints. Blocks show it as
-- short bars, the smooth version as one round tube.
export type Tube = { points: { number } }

export type Shape = {
	kind: "bar" | "box" | "disc" | "tri" | "ball",
	-- bar: from (x, y) to (x2, y2), thickness t, drawn with round ends. box: centre
	-- (x, y), size (w, h), turned by rot radians. disc: centre (x, y), radius w / 2;
	-- ball: the same, but round from every side.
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
	room: Room?, -- how far a driver's head may move before it leaves the window
	layer: number?, -- paint order, higher is nearer the camera (see `car`)
	onGhost: boolean?, -- drawn on ghosts even though it isn't part of the silhouette
	-- Most shapes run right across the ride. These two place one across its width
	-- instead (headlights, grilles, struts): studs from the middle, and how wide.
	z: number?,
	d: number?,
	flat: boolean?, -- a bar with square ends
	lit: boolean?, -- glows evenly, like a lamp, whatever its colour
	studs: boolean?, -- z and d are final, not to be widened with the ride (riders)
	narrow: number?, -- drawn this share of the ride's width (a car's cabin over its body)
	-- What the shape was cut from, for the smooth version of the ride (shared/RideMesh):
	tube: Tube?, -- one round curl that this piece was cut from
	loft: Loft?,
	plate: Ribbon?,
	form: Form?,
	role: Role?,
	pose: Pose?,
}

-- A side profile between two lines, before `hull` cuts it into boxes and triangles.
-- `sharp` keeps its corners and edges hard.
-- `soft` = how far its edges are rounded, on a body that looks grown rather than built.
-- `bell` = the smooth version is this dome instead (shared/BellMesh).
export type Loft = { c: ColorKey, top: { number }, bottom: { number }, sharp: boolean?, soft: number?, bell: BellMesh.Bell? }
-- A plate laid along a line, before it is cut into bars.
export type Ribbon = { c: ColorKey, on: { number }, from: number, to: number, lift: number }
-- How a car's body narrows: at the cabin, the nose and the tail.
export type Form = {
	belt: number, -- height of the window line
	sill: number, -- height of the body's lower edge between the wheels
	cabinBack: number,
	cabinFront: number,
	cabinWidth: number,
	tail: number, -- where the body ends
	nose: number,
	backWheel: number,
	frontWheel: number,
	round: boolean, -- an egg: round from every side
}
-- "window" and "glass" are the two halves of a car's window, "driver" whoever sits in it,
-- "figure" a piece of the rider on an open ride, "arch" the dark gap round a car's wheel.
export type Role = "window" | "glass" | "driver" | "figure" | "arch"
-- Where a rider's (or driver's) joints are.
export type Pose = {
	hip: { number },
	hand: { number },
	foot: { number },
	leg: number, -- how far out the legs are
}

export type Room = { back: number, front: number, up: number, down: number }

-- `w` is the tyre's width and `z` makes it a pair, one that far out on each side. Cars
-- leave both out: BikeView sizes their tyres from `wide`.
export type Wheel = { x: number, r: number, w: number?, z: number? }

-- What a ride turns into while it phases (shared/PhaseSpirit); mythics only.
export type Spirit = "shark" | "dragon" | "krampus" | "reindeer" | "phoenix" | "kraken"

-- What its wheels are like, seen from the side (the smooth version only).
export type RimStyle =
	"split" -- five split spokes
	| "mesh" -- ten thin ones, forking
	| "turbine" -- a fan
	| "star" -- five broad blades
	| "claw" -- hooked claws; mythics
	| "disc" -- nearly closed, with slots
	| "orbit" -- rings and planets
	| "steel" -- a work truck's
	| "bolt" -- jagged spokes, like lightning
	| "snow" -- a snowflake
	| "sunstone" -- a carved calendar stone

export type Leathers = Recolors.Leathers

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
	rim: RimStyle?, -- default split
	-- The smooth version's paint runs into this colour towards the tail and the sills.
	fade: RGB?,
	ice: boolean?, -- the smooth version is cut out of ice (shared/IceBody)
	-- Cars: drawn this many times wider than a bike (looks only). A real car is a bit under
	-- half as wide as it is long; much narrower and it looks stretched when it turns.
	wide: number?,
	stone: boolean?, -- its smooth version is masonry (shared/StoneBody), not bodywork
	noBox: boolean?, -- never in a loot box: only sold in the shop
	season: string?, -- only sold while this is on (shared/Season), and shown nowhere else until owned
	spirit: Spirit?,
	seeThrough: number?, -- 0..1: the body (not the wheels) is this transparent (ghost rides)
	recolorOf: string?, -- a recolor (shared/Recolors): the id of the ride it is a repaint of
	rims: RGB?, -- recolors: their wheels aren't the usual white
	leathers: Leathers?, -- what the rider wears, if not the usual grey
}

local Vehicles = {}

Vehicles.STARTER_ID = "phaser"

Vehicles.RARITY_ORDER = { "Common", "Rare", "Epic", "Legendary", "Mythic" } :: { Rarity }

-- Shop colours per rarity.
Vehicles.RARITY_COLORS = {
	Common = { 200, 210, 210 },
	Rare = { 60, 150, 255 },
	Epic = { 170, 80, 255 },
	Legendary = { 255, 190, 40 },
	Mythic = { 255, 60, 70 },
	Secret = { 255, 110, 220 },
} :: { [Rarity]: RGB }

-- The same as a number of ticks on a card, for anyone who can't tell the colours apart.
Vehicles.RARITY_PIPS = {
	Common = 1,
	Rare = 2,
	Epic = 3,
	Legendary = 4,
	Mythic = 5,
	Secret = 5,
} :: { [Rarity]: number }

-- How far across the ride a layer reaches (before Vehicle.wide). Each layer is a little
-- wider than the one before, so details sit proud of the panel behind them.
local LAYER_DEPTH = 0.9
local LAYER_STEP = 0.02
local MAX_LAYER = 14 -- the most layers a ride can have: all of them sit behind the wheels

function Vehicles.layerDepth(layer: number): number
	return LAYER_DEPTH + layer * LAYER_STEP
end

-- How deep a layered shape is drawn and how far from the middle, in studs, on a ride
-- `wide` times as wide as a bike. Only the body widens: the layers keep their small steps,
-- so details stay flush with the panels.
function Vehicles.across(shape: Shape, wide: number): (number, number)
	local layer = shape.layer or 1
	local depth = Vehicles.layerDepth(layer)
	if shape.studs then
		return shape.d or depth, shape.z or 0
	end
	local grow = (LAYER_DEPTH * wide + layer * LAYER_STEP) / depth * (shape.narrow or 1)
	return (shape.d or depth) * grow, (shape.z or 0) * grow
end

-- How far apart the outsides of a car's tyres are: just past its topmost layer.
function Vehicles.trackWidth(wide: number): number
	return LAYER_DEPTH * wide + MAX_LAYER * LAYER_STEP + 0.1
end

-- Rides are neon, so white or very bright paint glows far more than the rest. Paint brighter
-- than the knee is turned down part of the way: enough to stay under where the bloom starts
-- (0.9, server Main), while white still reads as white.
local GLOW_KNEE = 0.65
local GLOW_KEEP = 0.4 -- how much of the brightness above the knee is left

-- How bright paint looks when it glows, 0..1. Counts vivid colours as well as pale ones.
function Vehicles.brightness(paint: RGB): number
	local r, g, b = paint[1] / 255, paint[2] / 255, paint[3] / 255
	return (0.299 * r + 0.587 * g + 0.114 * b + math.max(r, g, b)) / 2
end

-- What to multiply a ride's colours by to keep its glow in check: 1 for most rides, lower
-- the brighter `paint` is.
function Vehicles.glowScale(paint: RGB): number
	local bright = Vehicles.brightness(paint)
	if bright <= GLOW_KNEE then
		return 1
	end
	return (GLOW_KNEE + (bright - GLOW_KNEE) * GLOW_KEEP) / bright
end

-- Price per rarity. Each level holds 5 shards (the tutorial too) and each shard can
-- only be banked once; stars, infinite runs and loot boxes add more. For
-- legendaries and mythics this is only where the price starts each hour: it climbs with
-- every sale (shared/Market).
local PRICE: { [Rarity]: number } = { Common = 2, Rare = 5, Epic = 10, Legendary = 250, Mythic = 800 }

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

-- A crouched rider: hips on the seat, hands on the bars, feet on the pegs. The helmet,
-- gloves and boots take the ride's accent colour. Riders are never copied into flip
-- outlines, but ghosts do show them. They fill layers 11 to 14, over the ride (see `car`).
-- Arms and legs come in pairs, with the legs `legZ` studs out to straddle the seat.
local ARM_Z = 0.33
local function rider(hipX: number, hipY: number, handX: number, handY: number, footX: number, footY: number, legZ: number?): { Shape }
	local leg = legZ or 0.36
	local shX, shY = hipX + 0.5, hipY + 0.72 -- shoulders lean toward the bars
	local kneeX, kneeY = (hipX + footX) / 2 + 0.45, (hipY + footY) / 2 + 0.2
	local elbowX, elbowY = (shX + handX) / 2, math.min(shY, handY) - 0.12
	local headX, headY = shX + 0.2, shY + 0.4
	local list: { Shape } = {}
	-- `z` > 0 makes one on each side.
	local function paint(layer: number, z: number, d: number, shapes: { Shape }, neck: { number }?)
		for _, side in if z > 0 then { -1, 1 } else { 0 } do
			for _, sh in shapes do
				local copy = table.clone(sh)
				copy.layer = layer
				copy.outline = false
				copy.onGhost = true
				copy.neck = neck
				copy.studs = true
				copy.z, copy.d = side * z, d
				table.insert(list, copy)
			end
		end
	end
	local neck = { shX + 0.05, shY + 0.1 }
	local pose: Pose = { hip = { hipX, hipY }, hand = { handX, handY }, foot = { footX, footY }, leg = leg }
	paint(11, 0, 0.48, { bar(hipX, hipY, shX, shY, 0.42, "suit") }) -- torso
	paint(12, leg, 0.26, {
		bar(hipX, hipY, kneeX, kneeY, 0.3, "rider"), -- thigh
		bar(kneeX, kneeY, footX, footY, 0.24, "rider"), -- shin
	})
	paint(12, ARM_Z, 0.19, {
		bar(shX, shY, elbowX, elbowY, 0.2, "rider"), -- upper arm
		bar(elbowX, elbowY, handX, handY, 0.18, "rider"), -- forearm
	})
	paint(13, leg, 0.28, { bar(footX - 0.04, footY, footX + 0.2, footY - 0.03, 0.2, "accent") }) -- boots
	paint(13, ARM_Z, 0.24, { disc(handX, handY, 0.24, "accent") }) -- gloves
	paint(11, 0, 2 * ARM_Z, { disc(handX, handY, 0.1, "dark") }) -- handlebar, hand to hand
	local helmet = disc(headX, headY, 0.66, "accent")
	helmet.kind = "ball"
	paint(13, 0, 0.66, { helmet }, neck)
	paint(13, 0, 0.36, { bar(headX, headY - 0.17, headX + 0.18, headY - 0.14, 0.26, "accent") }, neck) -- chin guard
	paint(14, 0, 0.56, { bar(headX + 0.1, headY + 0.07, headX + 0.27, headY + 0.05, 0.17, "visor") }, neck)
	for _, sh in list do
		sh.role, sh.pose = "figure", pose
	end
	return list
end

local function wheels(...: Wheel): { Wheel }
	return { ... }
end

-- Ride building -----------------------------------------------------------------------
-- Rides are painted in layers. Layers 1 and 2 are the silhouette (what flip outlines and
-- ghosts show); every later layer is a detail drawn on top, a little nearer the camera,
-- so nothing flickers against the panel behind it.

-- Height of the line {x, y, x, y, ...} at x.
local function lineAt(points: { number }, x: number): number
	for i = 3, #points, 2 do
		if x <= points[i] then
			local x0, y0 = points[i - 2], points[i - 1]
			return y0 + (points[i + 1] - y0) * (x - x0) / (points[i] - x0)
		end
	end
	return points[#points]
end

-- A filled side profile between a `top` and a `bottom` line, each {x, y, x, y, ...} from
-- back to front over the same x range. Built from boxes and right triangles.
local function hull(c: ColorKey, top: { number }, bottom: { number }): { Shape }
	local at = lineAt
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
	-- A slice is a box with a triangle above and below. Where the profile is too thin and
	-- slanted for that, it is halved a few times and then stepped.
	local function slice(x0: number, x1: number, halvings: number)
		local t0, t1 = at(top, x0), at(top, x1)
		local b0, b1 = at(bottom, x0), at(bottom, x1)
		local low, high = math.max(b0, b1), math.min(t0, t1)
		if high < low - 0.02 and halvings > 0 then
			local mid = (x0 + x1) / 2
			slice(x0, mid, halvings - 1)
			slice(mid, x1, halvings - 1)
			return
		end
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
	for i = 2, #xs do
		slice(xs[i - 1], xs[i], 3)
	end
	local loft: Loft = { c = c, top = top, bottom = bottom }
	for _, sh in list do
		sh.loft = loft
	end
	return list
end

local function orb(c: ColorKey, x: number, y: number, d: number): Shape
	local sh = disc(x, y, d, c)
	sh.kind = "ball"
	return sh
end

-- A ringed planet r big, its ring reaching `out` from its middle and tipped by `tilt` degrees.
local function saturn(c: ColorKey, ring: ColorKey, x: number, y: number, r: number, out: number, tilt: number): { Shape }
	local ball = orb(c, x, y, 2 * r)
	ball.z, ball.d = 0, 2 * r
	local list = { ball }
	local dx, dy = out * math.cos(math.rad(tilt)), out * math.sin(math.rad(tilt))
	local cuts = 14
	for i = 1, cuts do -- a round plate, in strips across the ride
		local a, b = 2 * (i - 1) / cuts - 1, 2 * i / cuts - 1
		local strip = bar(x + a * dx, y + a * dy, x + b * dx, y + b * dy, 0.04, ring)
		strip.flat = true
		strip.z, strip.d = 0, 2 * out * math.sqrt(1 - ((a + b) / 2) ^ 2)
		table.insert(list, strip)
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

-- A horn that curls round (x, y): starts r0 out at angle a0 (degrees) and winds in to r1 at
-- a1, thinning from t0 to t1 on the way.
local function horn(c: ColorKey, x: number, y: number, r0: number, r1: number, a0: number, a1: number, t0: number, t1: number, pieces: number): { Shape }
	local list: { Shape } = {}
	local function at(i: number): (number, number)
		local u = i / pieces
		local a, r = math.rad(a0 + (a1 - a0) * u), r0 + (r1 - r0) * u
		return x + r * math.cos(a), y + r * math.sin(a)
	end
	local points: { number } = {}
	for i = 0, pieces do
		local px, py = at(i)
		table.insert(points, px)
		table.insert(points, py)
		table.insert(points, t0 + (t1 - t0) * i / pieces)
	end
	for i = 1, pieces do
		local ax, ay = at(i - 1)
		local bx, by = at(i)
		table.insert(list, bar(ax, ay, bx, by, t0 + (t1 - t0) * (i - 0.5) / pieces, c))
	end
	local tube: Tube = { points = points }
	for _, sh in list do
		sh.tube = tube
	end
	return list
end

-- An arm through {x, y, how thick, x, y, how thick, ...}.
local function arm(c: ColorKey, points: { number }): { Shape }
	local list: { Shape } = {}
	local tube: Tube = { points = points }
	for i = 4, #points, 3 do
		local sh = bar(points[i - 3], points[i - 2], points[i], points[i + 1], (points[i - 1] + points[i + 2]) / 2, c)
		sh.tube = tube
		table.insert(list, sh)
	end
	return list
end

-- A ring round (x, y), r across from its middle, thick at the bottom and fine at the top.
local function hoop(c: ColorKey, x: number, y: number, r: number, foot: number, top: number, pieces: number): { Shape }
	local points: { number } = {}
	for i = 0, pieces + 1 do -- the ends overlap: no seam
		local a = 2 * math.pi * i / pieces
		local high = (1 - math.cos(a)) / 2
		-- Its hole sits a little high, like a new moon's.
		local thick = foot + (top - foot) * high
		table.insert(points, x - (r - thick / 2) * math.sin(a))
		table.insert(points, y - (r - thick / 2) * math.cos(a))
		table.insert(points, thick)
	end
	return arm(c, points)
end

-- Suckers along the inside of a curl drawn by `horn`, shrinking with it.
local function suckers(c: ColorKey, x: number, y: number, r0: number, r1: number, a0: number, a1: number, size: number, count: number): { Shape }
	local list: { Shape } = {}
	for i = 1, count do
		local u = (i - 0.5) / count
		local a, r = math.rad(a0 + (a1 - a0) * u), r0 + (r1 - r0) * u
		local sh = disc(x + r * math.cos(a), y + r * math.sin(a), size * (1 - 0.65 * u), c)
		sh.kind = "ball"
		table.insert(list, sh)
	end
	return list
end

-- The pieces of a `hull`, with a softer body or a jellyfish's bell for the smooth version.
local function grown(list: { Shape }, soft: number?, bell: BellMesh.Bell?): { Shape }
	for _, sh in list do
		if sh.loft then
			sh.loft.soft, sh.loft.bell = soft, bell
		end
	end
	return list
end

-- A cherry blossom: five petals round a middle.
local function blossom(c: ColorKey, middle: ColorKey, x: number, y: number, r: number, turn: number): { Shape }
	local list: { Shape } = {}
	for i = 0, 4 do
		local a = math.rad(turn + 90 + i * 72)
		table.insert(list, bar(x + math.cos(a) * r * 0.42, y + math.sin(a) * r * 0.42, x + math.cos(a) * r * 0.62, y + math.sin(a) * r * 0.62, r * 0.62, c))
	end
	table.insert(list, disc(x, y, r * 0.42, middle))
	return list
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

local UPRIGHT = 0.12 -- studs

-- A plate cut to a convex outline {x, y, x, y, ...}, with hard corners.
local function shard(c: ColorKey, points: { number }): { Shape }
	local order: { { number } } = {}
	for i = 1, #points, 2 do
		table.insert(order, { points[i], points[i + 1] })
	end
	local function sort()
		table.sort(order, function(a: { number }, b: { number }): boolean
			return a[1] < b[1] or (a[1] == b[1] and a[2] < b[2])
		end)
	end
	sort()
	-- An end that is all but upright is made upright, or it would be too thin to be kept.
	local n = #order
	if n > 3 then
		for _, ends in { { order[1], order[2] }, { order[n - 1], order[n] } } do
			local across = ends[2][1] - ends[1][1]
			if across < UPRIGHT and across < math.abs(ends[2][2] - ends[1][2]) then
				local x = (ends[1][1] + ends[2][1]) / 2
				ends[1][1], ends[2][1] = x, x
			end
		end
		sort()
	end
	-- Its upper edge and its lower one, each from back to front.
	local function edge(side: number): { number }
		local line: { { number } } = {}
		for _, p in order do
			while #line > 1 do
				local a, b = line[#line - 1], line[#line]
				if side * ((b[1] - a[1]) * (p[2] - a[2]) - (b[2] - a[2]) * (p[1] - a[1])) < 0 then
					break
				end
				table.remove(line)
			end
			table.insert(line, p)
		end
		if #line > 2 and side > 0 and line[1][1] == line[2][1] then
			table.remove(line, 1)
		elseif #line > 2 and side < 0 and line[#line][1] == line[#line - 1][1] then
			table.remove(line)
		end
		local out: { number } = {}
		for _, p in line do
			table.insert(out, p[1])
			table.insert(out, p[2])
		end
		return out
	end
	local list = hull(c, edge(1), edge(-1))
	for _, sh in list do
		(sh.loft :: Loft).sharp = true
	end
	return list
end

-- A lightning bolt through {x, y, how wide, x, y, how wide, ...}: a tapering blade from each
-- corner to the next, each running on a little past its corner so that it ends in a barb.
-- Blocks show every blade as one bar.
local function bolt(c: ColorKey, points: { number }, barb: number?): { Shape }
	local list: { Shape } = {}
	for i = 4, #points, 3 do
		local ax, ay, at = points[i - 3], points[i - 2], points[i - 1]
		local bx, by, bt = points[i], points[i + 1], points[i + 2]
		local len = math.sqrt((bx - ax) ^ 2 + (by - ay) ^ 2)
		local ux, uy = (bx - ax) / len, (by - ay) / len
		local past = barb or 0.45
		local before, after = if i > 4 then past * at else 0, if i < #points - 2 then past * bt else 0
		ax, ay, bx, by = ax - ux * before, ay - uy * before, bx + ux * after, by + uy * after
		local nx, ny = -uy / 2, ux / 2
		local blade = shard(c, { ax + nx * at, ay + ny * at, ax - nx * at, ay - ny * at, bx + nx * bt, by + ny * bt, bx - nx * bt, by - ny * bt })
		local sh = bar(ax, ay, bx, by, math.max(0.04, (at + bt) / 2), c)
		sh.flat = true
		sh.loft = blade[1].loft
		table.insert(list, sh)
	end
	return list
end

local function lit(list: { Shape }): { Shape }
	for _, sh in list do
		sh.lit = true
	end
	return list
end

-- A long feather from (x, y) at angle `a` (degrees), slim at the quill and broad towards its
-- end: `eye` is one ring of the eye on it.
local function plume(c: ColorKey, x: number, y: number, a: number, length: number, broad: number): { Shape }
	local points: { number } = {}
	for _, at in { { 0, 0.16 }, { 0.3, 0.2 }, { 0.55, 0.36 }, { 0.72, 0.85 }, { 0.82, 1 }, { 0.92, 0.8 }, { 1, 0.2 } } do
		-- It bends over a little on the way, like a real one under its own weight.
		local turn = math.rad(a + 9 * at[1] * at[1])
		table.insert(points, x + length * at[1] * math.cos(turn))
		table.insert(points, y + length * at[1] * math.sin(turn))
		table.insert(points, broad * at[2])
	end
	return arm(c, points)
end

local function eye(c: ColorKey, x: number, y: number, a: number, length: number, size: number): { Shape }
	local turn = math.rad(a + 9 * 0.8 * 0.8)
	return { disc(x + 0.8 * length * math.cos(turn), y + 0.8 * length * math.sin(turn), size, c) }
end

-- Two narrow copies of each shape, one on each side of the ride, in place of one that
-- runs right across it: headlights, struts, tubes. `car` moves them out to their layer,
-- or only the share `out` of the way there (horns, teeth).
local PAIR_LEFT, PAIR_RIGHT = -1, 1
local function pair(list: { Shape }, d: number, out: number?): { Shape }
	local both: { Shape } = {}
	for _, side in { PAIR_LEFT, PAIR_RIGHT } do
		for _, sh in list do
			local copy = table.clone(sh)
			copy.z, copy.d = side * (out or 1), d
			table.insert(both, copy)
		end
	end
	return both
end

-- The same shapes, only `d` wide, down the middle of the ride.
local function slim(list: { Shape }, d: number): { Shape }
	for _, sh in list do
		sh.z, sh.d = 0, d
	end
	return list
end

-- The same shapes on one side only (-1 or 1), as far out as `pair` would put them.
local function onSide(side: number, list: { Shape }, d: number, out: number): { Shape }
	for _, sh in list do
		sh.z, sh.d = side * out, d
	end
	return list
end

-- One of each shape on each side of an open ride (see `bike`), z studs out and d deep.
local function sides(list: { Shape }, z: number, d: number): { Shape }
	local out: { Shape } = {}
	for _, side in { -1, 1 } do
		for _, sh in list do
			local copy = table.clone(sh)
			copy.z, copy.d, copy.studs = side * z, d, true
			table.insert(out, copy)
		end
	end
	return out
end

-- What you see from the front (and behind): thin plates laid on the outside of the body,
-- along part of the line {x, y, x, y, ...}. `from` and `to` are fractions of its length.
-- `z` and `d` place the plate across the ride (z > 0 makes one on each side) and `lift`
-- is how far it stands off the body.
type Plate = { c: ColorKey, on: { number }, from: number?, to: number?, z: number?, d: number?, lift: number? }

local SKIN_WIDTH = 0.85 -- a little narrower than the body, so its edge frames the plate
local SKIN_LIFT = 0.02

local function plate(p: Plate): { Shape }
	local on = p.on
	local total = 0
	for i = 3, #on, 2 do
		total += math.sqrt((on[i] - on[i - 2]) ^ 2 + (on[i + 1] - on[i - 1]) ^ 2)
	end
	local first, last = (p.from or 0) * total, (p.to or 1) * total
	local t = 2 * (p.lift or SKIN_LIFT)
	local z = p.z or 0
	local list: { Shape } = {}
	local walked = 0
	local whole: Ribbon = { c = p.c, on = on, from = p.from or 0, to = p.to or 1, lift = p.lift or SKIN_LIFT }
	for i = 3, #on, 2 do
		local x0, y0, x1, y1 = on[i - 2], on[i - 1], on[i], on[i + 1]
		local len = math.sqrt((x1 - x0) ^ 2 + (y1 - y0) ^ 2)
		local a, b = math.max(first - walked, 0) / len, math.min(last - walked, len) / len
		walked += len
		if b - a > 0.001 then
			for _, side in if z > 0 then { -1, 1 } else { 0 } do
				local sh = bar(x0 + (x1 - x0) * a, y0 + (y1 - y0) * a, x0 + (x1 - x0) * b, y0 + (y1 - y0) * b, t, p.c)
				sh.flat = true
				sh.plate = whole
				sh.z, sh.d = z * side, p.d or SKIN_WIDTH
				table.insert(list, sh)
			end
		end
	end
	return list
end

type CarDef = {
	noArches: boolean?, -- wheels stand clear of the body
	under: { { Shape } }?, -- silhouette parts behind the body
	hull: { { Shape } },
	panels: { { Shape } }, -- each list is its own layer
	cabin: { top: { number }, bottom: { number } }?, -- window opening
	cabinWidth: number?, -- share of the body's width (default CABIN_WIDTH; 1 for boxy cabs)
	driver: number?, -- how far along the window the driver sits
	seat: number?, -- how high their chin is over the window's bottom edge
	plates: { Plate }?, -- hood, windscreen, grille and lights, seen from the front
	trim: { Shape }, -- pillars, seams and lights
	badge: { { Shape } }?,
	round: boolean?, -- round from every side, like an egg
}

-- A car's cabin is narrower than its body, as on a real one. Everything above the window
-- line, near the cabin, is drawn at this share of the body's width.
local CABIN_WIDTH = 0.84
local WELL_WIDTH = 0.28
local CABIN_BEHIND, CABIN_AHEAD = 1.6, 0.8 -- how far past the windows the roof can reach

-- Boxes that cross height y, cut in two there.
local function cutAt(y: number, list: { Shape }): { Shape }
	local out: { Shape } = {}
	for _, sh in list do
		local h = sh.h or 0
		local low, high = sh.y - h / 2, sh.y + h / 2
		if sh.kind == "box" and not sh.rot and low < y - 0.01 and high > y + 0.06 then
			local upper = table.clone(sh)
			sh.y, sh.h = (low + y) / 2, y - low
			upper.y, upper.h = (y + high) / 2, high - y
			table.insert(out, upper)
		end
		table.insert(out, sh)
	end
	return out
end

local function narrowed(list: { Shape }, by: number): { Shape }
	for _, sh in list do
		sh.narrow = by
	end
	return list
end

-- Paints any ride, cars and bikes alike; bikes set noArches and add a rider().
local function car(wheelList: { Wheel }, def: CarDef): { Shape }
	local shapes: { Shape } = {}
	local layer = 0
	local cabin = def.cabin
	local cabinWidth = def.cabinWidth or CABIN_WIDTH
	local belt, cabinBack, cabinFront = math.huge, 0, 0
	if cabin and cabinWidth < 1 then
		local sill = cabin.bottom
		belt = -math.huge
		for i = 2, #sill, 2 do
			belt = math.max(belt, sill[i])
		end
		cabinBack, cabinFront = sill[1] - CABIN_BEHIND, sill[#sill - 1] + CABIN_AHEAD
	end
	-- Pulls in a shape that belongs to the cabin.
	local function tuck(sh: Shape)
		local x, y = (sh.x + (sh.x2 or sh.x)) / 2, (sh.y + (sh.y2 or sh.y)) / 2
		if y > belt + 0.05 and x > cabinBack and x < cabinFront then
			sh.narrow = cabinWidth
		end
	end
	local function paint(list: { Shape })
		layer += 1
		assert(layer <= MAX_LAYER, "too many layers")
		for _, sh in list do
			sh.layer = layer
			sh.outline = layer < 3
			local z, d = sh.z, sh.d
			if z and d and not sh.studs then
				sh.z = z * (Vehicles.layerDepth(layer) - d) / 2 -- a `pair` sits out at the sides
			end
			-- Paired struts (wings, roll bars) stand on the body, not the cabin.
			if layer >= 3 or not z then
				tuck(sh)
			end
			table.insert(shapes, sh)
		end
	end
	-- Silhouette pieces that cross get slightly different depths, later ones on top.
	local function paintSilhouette(lists: { { Shape } }?)
		local base = layer
		for i, list in lists or {} do
			layer = base + (i - 1) / 8
			paint(cutAt(belt, list))
		end
		layer = base + 1
	end
	paintSilhouette(def.under)
	paintSilhouette(def.hull)
	for _, panel in def.panels do
		paint(panel)
	end
	if not def.noArches then
		-- Dark wheel wells, showing as a gap over the top of each tyre.
		local wells: { Shape } = {}
		for _, w in wheelList do
			table.insert(wells, disc(w.x, w.r - 1 + 0.07, 2 * w.r + 0.14, "dark"))
		end
		for _, sh in wells do
			sh.role = "arch"
		end
		paint(pair(wells, WELL_WIDTH)) -- one per side: right across, they look like barrels
	end
	local trim: { Shape } = {}
	if cabin then
		local window = hull("dark", cabin.top, cabin.bottom)
		local glass = hull("glass", cabin.top, cabin.bottom)
		for i, sh in window do
			sh.role = "window"
			glass[i].role = "glass"
		end
		paint(narrowed(window, cabinWidth))
		paint(narrowed(glass, cabinWidth))
		local x = def.driver
		if x then
			-- The driver leans in the open window, with a helmet as big as it allows.
			local sill = lineAt(cabin.bottom, x)
			local function ceiling(at: number, r: number): number
				local half = r * 0.7
				return math.min(lineAt(cabin.top, at), lineAt(cabin.top, at - half) + r - half, lineAt(cabin.top, at + half) + r - half)
			end
			local size = 0.54
			while size > 0.3 and ceiling(x, size / 2) - 0.05 - size < sill - 0.04 do
				size -= 0.02
			end
			local r = size / 2
			local y = math.min(ceiling(x, r) - 0.05 - r, sill + (def.seat or 0.12) + r)
			local function reach(dir: number): number
				local far = 0
				while far < 0.3 do
					local at = x + dir * (far + 0.02)
					local ends = at + dir * r
					if ends < cabin.top[1] or ends > cabin.top[#cabin.top - 1] or ceiling(at, r) < y + r - 0.02 then
						break
					end
					far += 0.02
				end
				return far
			end
			local room: Room = { back = reach(-1), front = reach(1), up = 0.05, down = 0.08 }
			local helmet = disc(x, y, size, "accent")
			local visor = bar(x + r * 0.3, y + r * 0.12, x + r * 0.62, y + r * 0.06, r * 0.5, "visor")
			for _, sh in { helmet, visor } do
				sh.neck = { x, y - r * 0.8 }
				sh.room = room
			end
			local chest = box(x - 0.04, (y + sill) / 2, size * 0.75, math.max(0.05, y - sill), "suit")
			for _, sh in { chest, helmet, visor } do
				sh.role = "driver"
			end
			paint(narrowed({ chest }, cabinWidth))
			paint(narrowed({ helmet }, cabinWidth))
			paint(narrowed({ visor }, cabinWidth))
			-- The door's top edge, so a nodding head dips behind it.
			local under = table.clone(cabin.bottom)
			for i = 2, #under, 2 do
				under[i] -= 0.08
			end
			add(trim, hull("body", cabin.bottom, under))
		end
	end
	paint(add(trim, def.trim))
	for _, l in def.badge or {} do
		paint(l)
	end
	for _, p in def.plates or {} do
		for _, sh in plate(p) do
			sh.layer = 3
			sh.outline = false
			tuck(sh)
			table.insert(shapes, sh)
		end
	end
	local tail, nose = math.huge, -math.huge
	for _, lists in { def.hull, def.under or {} } do
		for _, list in lists do
			for _, sh in list do
				local loft = sh.loft
				if loft and not sh.z then
					tail = math.min(tail, loft.top[1])
					nose = math.max(nose, loft.top[#loft.top - 1])
				end
			end
		end
	end
	local sill = math.huge
	for _, list in def.hull do
		for _, sh in list do
			local loft = sh.loft
			if loft and not sh.z and loft.top[1] < 0 and loft.top[#loft.top - 1] > 0 then
				sill = math.min(sill, lineAt(loft.bottom, 0))
			end
		end
	end
	local form: Form = {
		belt = if belt == -math.huge then math.huge else belt,
		sill = if sill == math.huge then -0.4 else sill,
		cabinBack = cabinBack,
		cabinFront = cabinFront,
		cabinWidth = cabinWidth,
		tail = tail,
		nose = nose,
		backWheel = wheelList[1].x,
		frontWheel = wheelList[#wheelList].x,
		round = def.round == true,
	}
	for _, sh in shapes do
		sh.form = form
	end
	return shapes
end

-- Gives an open ride real depth. `car` paints every shape right across the ride, which
-- suits a car's body but turns a bike's tubes and forks into planks. Here a body `wide`
-- studs across keeps its panels, tubes are as deep as they are thick, forks and stays
-- split to pass either side of their wheel, and mudguards just cover it. Shapes that
-- already say where they go across the ride (`pair`, `slim`) are left alone.
local DETAIL_STEP = 0.02
local TOUCHES_WHEEL, OVER_WHEEL = 0.85, 1.3 -- of the wheel's radius

local function bike(wheelList: { Wheel }, wide: number, list: { Shape }): { Shape }
	-- The wheel this shape touches, and how close it gets to its axle, in wheel radii.
	local function nearest(sh: Shape): (Wheel?, number)
		local best, near = nil :: Wheel?, math.huge
		local ax, ay = sh.x, sh.y
		local dx, dy = (sh.x2 or ax) - ax, (sh.y2 or ay) - ay
		for _, w in wheelList do
			local wy = w.r - 1
			local len2 = dx * dx + dy * dy
			local t = if len2 > 0 then math.clamp(((w.x - ax) * dx + (wy - ay) * dy) / len2, 0, 1) else 0
			local far = math.sqrt((ax + dx * t - w.x) ^ 2 + (ay + dy * t - wy) ^ 2) / w.r
			if far < near then
				best, near = w, far
			end
		end
		return best, near
	end
	local out: { Shape } = {}
	for _, sh in list do
		local layer = sh.layer or 1
		sh.studs = true
		if sh.d then
			table.insert(out, sh)
			continue
		end
		local panel = wide + layer * DETAIL_STEP
		local w, near = nearest(sh)
		sh.z, sh.d = 0, panel
		if sh.kind == "bar" and w and layer < 3 then
			local t = sh.t or 0.2
			local tyre = 2 * (w.z or 0) + (w.w or 0)
			if near < TOUCHES_WHEEL then
				local d = math.min(t, 0.16)
				local other = table.clone(sh)
				sh.d, other.d = d, d
				sh.z = (tyre + d) / 2 + 0.03
				other.z = -(sh.z :: number)
				table.insert(out, other)
			elseif near < OVER_WHEEL and t < 0.13 then
				sh.d = tyre + 0.08 -- mudguard
			else
				sh.d = t
			end
		elseif sh.kind == "disc" and w and near < 0.1 then
			sh.d = (w.w or 0) + 0.12 -- hub motor
		end
		table.insert(out, sh)
	end
	return out
end

local BIKE_WHEELS = wheels({ x = -1.9, r = 1, w = 0.42 }, { x = 1.9, r = 1, w = 0.36 })
local BICYCLE_WHEELS = wheels({ x = -1.9, r = 1, w = 0.18 }, { x = 1.9, r = 1, w = 0.18 })
local EBIKE_WHEELS = wheels({ x = -1.9, r = 1, w = 0.26 }, { x = 1.9, r = 1, w = 0.26 })
local TRIKE_WHEELS = wheels({ x = -1.9, r = 0.85, w = 0.24, z = 0.86 }, { x = -1.1, r = 0.85, w = 0.24, z = 0.86 }, { x = 1.9, r = 0.8, w = 0.28 })
local CHOPPER_WHEELS = wheels({ x = -2.7, r = 1, w = 0.56 }, { x = 2.9, r = 0.9, w = 0.3 })
local TANDEM_WHEELS = wheels({ x = -2.6, r = 1, w = 0.18 }, { x = 2.6, r = 1, w = 0.18 })
local TRAIN_WHEELS =
	wheels({ x = -1.9, r = 0.55 }, { x = -0.65, r = 0.55 }, { x = 0.65, r = 0.55 }, { x = 1.9, r = 0.55 })
local GYRO_WHEELS = wheels({ x = 0, r = 1.45, w = 0.6 })
local CHARIOT_WHEELS = wheels({ x = -1.9, r = 1.2, w = 0.2, z = 0.82 }, { x = 1.9, r = 1.2, w = 0.2, z = 0.82 })
local CROWN_NECK = { 0.4, 2.87 } -- the monarch's neck, so the crown wobbles with the head

-- Worn by the rider, so painted with them: z studs from the middle and d deep.
local function worn(sh: Shape, z: number, d: number): Shape
	sh.layer, sh.z, sh.d = 13, z, d
	sh.studs, sh.outline, sh.onGhost = true, false, true
	return sh
end

local function crown(sh: Shape, z: number, d: number): Shape
	sh.neck = CROWN_NECK
	return worn(sh, z, d)
end

-- One piece of a ring floating over the rider.
local function halo(x: number, y: number, x2: number, y2: number, z: number, d: number): Shape
	return worn(bar(x, y, x2, y2, 0.08, "accent"), z, d)
end

local function finial(x: number, y: number, size: number, c: ColorKey?, z: number?): Shape
	local sh = disc(x, y, size, c or "accent")
	sh.kind, sh.z, sh.d, sh.studs = "ball", z or 0, size, true
	return sh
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
local DUNE_WHEELS = wheels({ x = -2.1, r = 1.2 }, { x = 2.1, r = 1.2 })
local REGENT_WHEELS = wheels({ x = -2.1, r = 0.82 }, { x = 2.1, r = 0.82 })
local DREAD_WHEELS = wheels({ x = -1.9, r = 0.95 }, { x = 1.9, r = 0.8 })
local WYRM_WHEELS = wheels({ x = -1.9, r = 0.85 }, { x = 1.9, r = 0.8 })
local ASH_WHEELS = wheels({ x = -1.9, r = 0.88 }, { x = 1.9, r = 0.8 })
local KRAKEN_WHEELS = wheels({ x = -1.9, r = 0.92 }, { x = 1.9, r = 0.82 })
-- The Aurora's train: which way each feather points and how long it is, the outer pairs and
-- the row down the middle.
local TRAIN_X, TRAIN_Y = -1.75, 0.75
local TRAIN_SIDES = { { 163, 2.0 }, { 138, 2.1 }, { 113, 2.1 }, { 88, 1.95 } }
local TRAIN_MIDDLE = { { 172, 2.8 }, { 151, 3.0 }, { 130, 3.1 }, { 109, 3.0 }, { 88, 2.75 }, { 67, 2.45 } }
local function train(list: { { number } }, draw: (a: number, length: number) -> { Shape }): { Shape }
	local out: { Shape } = {}
	for _, f in list do
		add(out, draw(f[1], f[2]))
	end
	return out
end
local function trainEyes(c: ColorKey, size: number): (a: number, length: number) -> { Shape }
	return function(a, length)
		return eye(c, TRAIN_X, TRAIN_Y, a, length, size)
	end
end
local function trainPlumes(a: number, length: number): { Shape }
	return plume("body", TRAIN_X, TRAIN_Y, a, length, 0.66)
end

-- The Moonliner's envelope: round and blunt in front, drawn out behind.
local AIRSHIP_BACK, AIRSHIP_LONG, AIRSHIP_Y = -3.9, 7.2, 1.84
local AIRSHIP_FAT, AIRSHIP_AT = 1.66, 0.62 -- how thick, and how far along that is
local function airshipAt(u: number): number
	if u < AIRSHIP_AT then
		return 0.12 + (AIRSHIP_FAT - 0.12) * math.sin(math.pi / 2 * u / AIRSHIP_AT) ^ 0.85
	end
	return math.max(0.05, AIRSHIP_FAT * math.sqrt(math.max(0, 1 - ((u - AIRSHIP_AT) / (1 - AIRSHIP_AT)) ^ 2.2)))
end
local function airship(): { Shape }
	local points: { number } = {}
	for i = 0, 26 do
		local u = math.sin(math.pi / 2 * i / 26) -- closer together where it curves most
		table.insert(points, AIRSHIP_BACK + AIRSHIP_LONG * u)
		table.insert(points, AIRSHIP_Y)
		table.insert(points, airshipAt(u))
	end
	return arm("body", points)
end
-- A glowing hoop round it.
local function rib(u: number): { Shape }
	local x, thick = AIRSHIP_BACK + AIRSHIP_LONG * u, airshipAt(u) + 0.05
	local list = arm("accent", { x - 0.045, AIRSHIP_Y, thick, x + 0.045, AIRSHIP_Y, thick })
	for _, sh in list do
		sh.flat = true
	end
	return list
end

local SAKURA_WHEELS = wheels({ x = -1.9, r = 0.8 }, { x = 1.9, r = 0.8 })
local APOGEE_WHEELS = wheels({ x = -1.9, r = 0.79 }, { x = 1.9, r = 0.79 })
local MEDUSA_WHEELS = wheels({ x = -1.9, r = 0.82 }, { x = 1.9, r = 0.8 })
local COLOSSUS_WHEELS = wheels({ x = -1.9, r = 0.84 }, { x = 1.9, r = 0.8 })
local SLEIGH_WHEELS = wheels({ x = -1.9, r = 0.82 }, { x = 1.9, r = 0.82 })
local ROT_WHEELS = wheels({ x = -1.9, r = 0.85 }, { x = 1.9, r = 0.8 })
local STORM_WHEELS = wheels({ x = -2.1, r = 1.05, w = 0.56 }, { x = 2.15, r = 0.95, w = 0.4 })
local ZERO_WHEELS = wheels({ x = -1.9, r = 0.84 }, { x = 1.9, r = 0.8 })
local GINGER_WHEELS = wheels({ x = -1.9, r = 0.76 }, { x = 1.9, r = 0.76 })
local KRAMPUS_WHEELS = wheels({ x = -1.9, r = 1 }, { x = 1.9, r = 0.85 })
local NOVA_WHEELS = wheels({ x = -1.9, r = 1.3 }, { x = 1.9, r = 0.45 })
local RIFT_WHEELS = wheels({ x = -1.9, r = 0.8 }, { x = 1.9, r = 0.8 })
local KART_WHEELS = wheels({ x = -1.9, r = 0.6 }, { x = 1.9, r = 0.6 })
local EGG_WHEELS = wheels({ x = -1.75, r = 0.62 }, { x = 1.75, r = 0.62 })

local LIST: { Vehicle } = {
	-- Common ---------------------------------------------------------------------------
	{
		id = "phaser",
		name = "Phaser",
		rarity = "Common",
		price = 0,
		body = { 0, 130, 155 },
		accent = { 0, 190, 200 },
		wheels = BIKE_WHEELS,
		hub = "accent",
		-- A neon stunt bike: high sharp tail, slim tank, long beak over the front wheel.
		shapes = add(bike(BIKE_WHEELS, 0.44, car(BIKE_WHEELS, {
			noArches = true,
			under = {
				{ bar(-1.9, 0, -0.1, 0.35, 0.22, "accent"), bar(1.9, 0, 1.2, 1.55, 0.2, "accent"), bar(1.2, 1.55, 0.95, 1.78, 0.14, "accent") },
				line("shade", 0.2, { -0.1, 0.35, 0.75, 0.1, 1.15, 1.2 }), -- cradle
				pair(line("shade", 0.18, { 0.4, 0.05, -0.5, 0.3, -1.5, 0.95, -2.25, 1.2 }), 0.16), -- exhaust, swept up
			},
			hull = {
				hull(
					"body",
					{ -2.45, 1.62, -1.6, 1.42, -0.9, 1.24, -0.35, 1.22, 0.2, 1.46, 0.75, 1.52, 1.25, 1.32, 1.5, 1.28, 2.7, 1.12 },
					{ -2.45, 1.56, -1.5, 1.14, -0.5, 0.92, 0.3, 0.72, 0.85, 0.72, 1.3, 1.08, 2.7, 1.08 }
				),
			},
			panels = {
				{ box(0.2, 0.42, 0.75, 0.55, "dark") }, -- engine
				{
					bar(-0.05, 0.55, 0.45, 0.55, 0.06, "accent"), -- cooling fins
					bar(-0.05, 0.42, 0.45, 0.42, 0.06, "accent"),
					bar(-0.05, 0.29, 0.45, 0.29, 0.06, "accent"),
					bar(-1.6, 1.37, -0.3, 1.2, 0.12, "dark"), -- seat
				},
			},
			trim = {
				bar(0.1, 0.92, 1.05, 1.15, 0.08, "accent"), -- tank flash
				bar(-2.2, 1.45, -1.3, 1.17, 0.06, "accent"),
				bar(1.42, 1.4, 1.52, 1.62, 0.16, "light"),
				bar(-2.4, 1.52, -2.25, 1.46, 0.09, "tail"),
			},
		})), rider(-0.5, 1.4, 1.0, 1.75, 0.1, 0.35)),
	},
	{
		id = "bicycle",
		name = "Pedal Pusher",
		rarity = "Common",
		price = PRICE.Common,
		body = { 0, 150, 120 },
		accent = { 160, 170, 170 },
		wheels = BICYCLE_WHEELS,
		hub = "accent",
		-- A town bike: curved mudguards, chain and pedals, a basket up front.
		shapes = add(bike(BICYCLE_WHEELS, 0.26, car(BICYCLE_WHEELS, {
			noArches = true,
			under = {
				line("accent", 0.1, { -1.9, 0.12, 0.15, 0.24 }), -- chain, top and bottom
				line("accent", 0.1, { -1.9, -0.12, 0.15, -0.24 }),
			},
			hull = {
				{
					bar(-1.9, 0, -0.35, 1.2, 0.13, "body"), -- stays
					bar(-1.9, 0, 0.15, 0, 0.13, "body"),
					bar(0.15, 0, -0.42, 1.4, 0.17, "body"), -- seat tube
					bar(-0.3, 1.1, 1.25, 1.28, 0.17, "body"), -- top tube
					bar(0.15, 0, 1.3, 1.1, 0.2, "body"), -- down tube
					bar(1.18, 1.6, 1.4, 0.95, 0.2, "body"), -- head tube
				},
				line("body", 0.14, { 1.4, 0.95, 1.6, 0.5, 1.9, 0 }), -- curved fork
				arc("body", 0.1, -1.9, 0, 1.13, 50, 165, 6), -- mudguards
				arc("body", 0.1, 1.9, 0, 1.13, 35, 125, 5),
				line("accent", 0.12, { 1.18, 1.6, 1.08, 1.92, 1.32, 1.95 }), -- bars
				slim(hull("accent", { 1.5, 1.95, 2.45, 1.95 }, { 1.5, 1.55, 1.65, 1.35, 2.3, 1.35, 2.45, 1.55 }), 0.7), -- basket
			},
			panels = {
				slim({
					bar(1.62, 1.8, 2.35, 1.8, 0.05, "dark"), -- weave
					bar(1.62, 1.6, 2.35, 1.6, 0.05, "dark"),
					bar(1.8, 1.45, 1.8, 1.9, 0.05, "dark"),
					bar(2.13, 1.45, 2.13, 1.9, 0.05, "dark"),
				}, 0.74),
				{ disc(0.15, 0, 0.5, "accent") }, -- chainring
				{ disc(0.15, 0, 0.26, "dark"), bar(-0.8, 1.48, -0.15, 1.45, 0.17, "shade") }, -- saddle
			},
			trim = {
				bar(0.0, 0.3, 0.3, -0.3, 0.08, "light"), -- cranks
				box(-2.95, 0.45, 0.12, 0.2, "tail"),
			},
		})), rider(-0.45, 1.55, 1.2, 1.9, 0.3, -0.1)),
	},
	{
		id = "motorbike",
		name = "Torque",
		rarity = "Common",
		price = PRICE.Common,
		body = { 170, 50, 50 },
		accent = { 160, 170, 170 },
		wheels = BIKE_WHEELS,
		hub = "accent",
		-- A sport bike: full fairing down to the belly, bubble screen, stubby exhaust.
		shapes = add(bike(BIKE_WHEELS, 0.5, car(BIKE_WHEELS, {
			noArches = true,
			under = {
				{ bar(-1.9, 0, -0.2, 0.4, 0.24, "accent"), bar(1.9, 0, 1.35, 1.4, 0.2, "accent"), bar(1.35, 1.4, 1.15, 1.62, 0.14, "accent") },
				pair(line("accent", 0.24, { -0.3, 0.0, -1.0, 0.1, -1.5, 0.5 }), 0.22), -- exhaust can
			},
			hull = {
				-- Fairing, tank and nose in one.
				hull(
					"body",
					{ -0.6, 0.95, -0.35, 1.18, 0.2, 1.45, 0.7, 1.48, 1.2, 1.38, 1.7, 1.3, 2.1, 1.05 },
					{ -0.6, 0.9, -0.3, 0.1, 0.0, -0.3, 0.7, -0.3, 1.1, 0.2, 1.5, 0.8, 2.1, 0.98 }
				),
				hull("body", { -2.35, 1.72, -1.5, 1.5, -0.4, 1.15 }, { -2.35, 1.66, -1.4, 1.2, -0.4, 0.85 }), -- tail
				arc("body", 0.12, 1.9, 0, 1.13, 50, 130, 5), -- front fender
			},
			panels = {
				hull("shade", { -0.42, 0.42, 0.3, 0.35, 1.18, 0.42 }, { -0.42, 0.42, -0.3, 0.12, 0.0, -0.28, 0.7, -0.28, 1.18, 0.4 }),
				hull("glass", { 1.0, 1.75, 1.3, 1.68, 1.72, 1.32 }, { 1.0, 1.42, 1.72, 1.3 }), -- screen
				{ bar(-1.4, 1.42, -0.45, 1.14, 0.14, "dark") }, -- seat
			},
			trim = {
				bar(-0.2, 0.95, 0.9, 1.05, 0.09, "accent"), -- stripe
				bar(0.9, 1.05, 1.45, 0.98, 0.09, "accent"),
				bar(0.15, 0.62, 0.6, 0.72, 0.07, "dark"), -- vents
				bar(0.1, 0.45, 0.55, 0.55, 0.07, "dark"),
				bar(1.72, 1.17, 1.98, 1.07, 0.11, "light"),
				bar(-2.28, 1.64, -2.1, 1.56, 0.1, "tail"),
			},
		})), rider(-0.6, 1.4, 1.2, 1.6, 0.1, 0.4)),
	},
	{
		id = "ebike",
		name = "Volt Cruiser",
		rarity = "Common",
		price = PRICE.Common,
		body = { 40, 160, 60 },
		accent = { 0, 200, 255 },
		wheels = EBIKE_WHEELS,
		hub = "accent",
		-- An electric cruiser: one thick swooping frame with a glowing battery in it.
		shapes = add(bike(EBIKE_WHEELS, 0.38, car(EBIKE_WHEELS, {
			noArches = true,
			under = {
				{ bar(-1.9, 0, 0.1, 0.05, 0.18, "shade"), bar(-1.9, 0, -0.45, 1.0, 0.14, "shade") },
				{ disc(-1.9, 0, 0.7, "accent") }, -- hub motor
				slim({ bar(-2.75, 1.32, -0.9, 1.32, 0.1, "accent") }, 0.5), { bar(-2.3, 1.3, -1.95, 0.2, 0.07, "accent") }, -- rack
			},
			hull = {
				-- Low-slung frame.
				hull(
					"body",
					{ -0.65, 1.3, -0.35, 1.3, -0.1, 0.75, 0.3, 0.6, 0.8, 0.95, 1.2, 1.55, 1.4, 1.55 },
					{ -0.65, 1.1, -0.3, 0.3, 0.05, -0.2, 0.4, -0.2, 1.0, 0.45, 1.4, 1.1 }
				),
				line("body", 0.17, { 1.35, 1.3, 1.65, 0.5, 1.9, 0 }), -- fork
				arc("body", 0.1, -1.9, 0, 1.14, 50, 165, 6),
				arc("body", 0.1, 1.9, 0, 1.14, 35, 125, 5),
				line("accent", 0.13, { 1.3, 1.5, 1.12, 1.92, 1.38, 1.95 }), -- bars
			},
			panels = {
				{ bar(0.42, 0.18, 1.0, 0.88, 0.26, "dark") }, -- battery bay
				{
					bar(0.42, 0.18, 0.52, 0.3, 0.15, "accent"), -- charge cells
					bar(0.66, 0.47, 0.76, 0.59, 0.15, "accent"),
					bar(0.9, 0.76, 1.0, 0.88, 0.15, "accent"),
				},
				{ bar(-0.85, 1.45, -0.15, 1.42, 0.2, "shade"), disc(0.15, -0.02, 0.34, "accent") },
			},
			trim = {
				disc(1.58, 1.5, 0.28, "light"),
				bar(-2.8, 1.2, -2.8, 1.05, 0.12, "tail"),
			},
		})), rider(-0.45, 1.55, 1.2, 1.9, 0.3, -0.1)),
	},
	{
		id = "trike",
		name = "Tri-Rider",
		rarity = "Common",
		price = PRICE.Common,
		body = { 200, 150, 0 },
		accent = { 225, 80, 45 },
		-- Two rear wheels (one behind the other in side view) and one at the front.
		wheels = TRIKE_WHEELS,
		hub = "light",
		shapes = add(bike(TRIKE_WHEELS, 1.4, car(TRIKE_WHEELS, {
			noArches = true,
			under = {
				sides({ bar(-2.15, 0.9, -2.25, 2.62, 0.1, "light"), bar(0.5, 0.75, 0.75, 2.55, 0.1, "light") }, 0.62, 0.1), -- canopy posts
			},
			hull = {
				-- Curved tub that sweeps down to a footwell.
				hull(
					"body",
					{ -2.5, 1.35, -2.2, 1.3, -1.7, 0.95, -0.3, 0.9, 0.05, 0.5, 0.6, 0.5, 0.95, 0.95, 1.15, 0.95 },
					{ -2.5, 1.2, -2.3, 0.4, -1.9, 0.08, 0.7, 0.02, 1.15, 0.7 }
				),
				{ bar(1.05, 0.85, 1.9, -0.2, 0.2, "body"), bar(1.05, 0.85, 0.95, 1.25, 0.13, "body") }, -- fork
				arc("body", 0.12, 1.9, -0.2, 0.95, 40, 130, 5),
				hull("body", { -2.6, 2.65, -2.0, 2.85, -0.7, 2.93, 0.5, 2.85, 1.1, 2.6 }, { -2.6, 2.58, 1.1, 2.53 }), -- canopy
			},
			panels = {
				{
					bar(-1.9, 2.62, -1.9, 2.8, 0.14, "light"), -- canopy stripes
					bar(-1.2, 2.62, -1.2, 2.84, 0.14, "light"),
					bar(-0.5, 2.62, -0.5, 2.85, 0.14, "light"),
					bar(0.2, 2.62, 0.2, 2.82, 0.14, "light"),
				},
				hull("shade", { -2.3, 0.45, 0.85, 0.32 }, { -2.3, 0.42, -1.9, 0.1, 0.7, 0.04, 0.85, 0.3 }),
				{ bar(-1.55, 1.0, -0.5, 0.97, 0.18, "dark") }, -- seat
			},
			trim = {
				bar(-2.2, 0.75, -0.3, 0.68, 0.08, "light"),
				disc(1.25, 1.02, 0.26, "light"),
				bar(-2.4, 1.15, -2.36, 0.9, 0.11, "tail"),
			},
		})), rider(-0.95, 1.1, 0.95, 1.25, 0.6, 0.3, 0.22)),
	},
	{
		id = "tractor",
		name = "Furrow",
		rarity = "Common",
		price = PRICE.Common,
		body = { 40, 150, 40 },
		accent = { 210, 170, 0 },
		wheels = TRACTOR_WHEELS,
		rim = "steel",
		solidWheels = true,
		wide = 2.0,
		hub = "accent",
		shapes = car(TRACTOR_WHEELS, {
			noArches = true,
			hull = {
				-- Rounded hood.
				hull("body", { -0.5, 0.85, 1.5, 0.82, 2.1, 0.72, 2.45, 0.5, 2.55, 0.2 }, { -0.5, -0.1, 2.3, -0.1, 2.55, 0.1 }),
				-- Cab, with a roof that overhangs.
				hull("body", { -1.9, 2.3, -0.5, 2.3, -0.25, 0.85 }, { -1.9, 0.1, -0.25, 0.1 }),
				hull("accent", { -2.25, 2.4, -2.05, 2.52, -0.4, 2.52, -0.1, 2.4 }, { -2.25, 2.3, -0.1, 2.3 }),
				slim({ bar(1.35, 0.8, 1.35, 1.85, 0.17, "accent"), bar(1.35, 1.85, 1.22, 2.05, 0.15, "accent") }, 0.14), -- exhaust stack
				arc("body", 0.24, -1.55, 0.45, 1.6, 25, 160, 7), -- rear fender
			},
			panels = {
				hull("shade", { -0.3, 0.12, 2.5, 0.12 }, { -0.3, -0.1, 2.3, -0.1, 2.5, 0.08 }),
				{ bar(-0.2, 0.72, 2.0, 0.66, 0.07, "shine") },
			},
			cabin = { top = { -1.75, 2.18, -0.6, 2.18, -0.4, 1.0 }, bottom = { -1.75, 1.0, -0.4, 1.0 } },
			driver = -0.95,
			seat = 0.62,
			trim = add({
				bar(0.6, 0.5, 1.7, 0.47, 0.08, "dark"), -- hood vents
				bar(0.6, 0.32, 1.7, 0.3, 0.08, "dark"),
				bar(-0.2, 0.12, 2.3, 0.12, 0.07, "accent"),
			}, pair({
				box(2.36, 0.4, 0.2, 0.2, "light"),
				box(-0.25, 2.2, 0.2, 0.14, "light"), -- work light
			}, 0.26)),
			plates = {
				{ c = "top", on = { -0.25, 0.85, 1.5, 0.82, 2.1, 0.72, 2.45, 0.5 } },
				{ c = "shine", on = { -0.25, 0.85, 1.5, 0.82, 2.1, 0.72 }, d = 0.22, lift = 0.035 }, -- hood ridge
				{ c = "screen", on = { -0.47, 2.2, -0.29, 1.05 }, d = 0.72 }, -- windscreen
				{ c = "accent", on = { 2.45, 0.5, 2.55, 0.2, 2.55, 0.1, 2.3, -0.1 }, to = 0.8, d = 0.56, lift = 0.03 }, -- grille
				{ c = "dark", on = { 2.45, 0.5, 2.55, 0.2, 2.55, 0.1, 2.3, -0.1 }, from = 0.07, to = 0.73, d = 0.46, lift = 0.045 },
				{ c = "accent", on = { 2.45, 0.5, 2.55, 0.2, 2.55, 0.1, 2.3, -0.1 }, to = 0.75, z = 0.08, d = 0.035, lift = 0.06 },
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
		rim = "split",
		fade = { 20, 34, 120 },
		solidWheels = true,
		wide = 2.2,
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
			driver = 0.05,
			trim = add({
				bar(-0.55, 0.84, -0.6, 1.46, 0.12, "body"), -- pillars
				bar(-1.5, 0.84, -1.6, 1.4, 0.1, "body"),
				bar(-0.55, 0.65, -0.5, -0.05, 0.04, "shade"), -- door
				bar(0.75, 0.65, 0.7, -0.05, 0.04, "shade"),
				bar(-0.4, 0.5, -0.15, 0.5, 0.07, "accent"), -- handle
				box(0.85, 0.88, 0.2, 0.14, "body"), -- mirror
				bar(-0.95, -0.3, 0.95, -0.3, 0.07, "accent"), -- glow strip
			}, pair({
				bar(2.35, 0.46, 2.7, 0.34, 0.13, "light"),
				bar(-2.7, 0.62, -2.75, 0.38, 0.11, "tail"),
			}, 0.26)),
			plates = {
				{ c = "top", on = { -1.6, 1.54, -0.7, 1.6, 0.1, 1.54, 0.55, 1.38 } }, -- roof
				{ c = "screen", on = { 0.55, 1.38, 1.3, 0.86 }, from = 0.06, to = 0.96, d = 0.76 }, -- windscreen
				{ c = "screen", on = { -2.4, 0.98, -1.95, 1.4 }, from = 0.05, to = 0.95, d = 0.7 },
				{ c = "top", on = { 1.3, 0.86, 2, 0.74, 2.67, 0.54 } }, -- hood
				{ c = "front", on = { 2.67, 0.54, 2.9, 0.2, 2.9, -0.1, 2.67, -0.4 } }, -- nose
				{ c = "dark", on = { 2.67, 0.54, 2.9, 0.2, 2.9, -0.1, 2.67, -0.4 }, from = 0.13, to = 0.32, d = 0.4, lift = 0.035 }, -- grille
				{ c = "accent", on = { 2.67, 0.54, 2.9, 0.2, 2.9, -0.1, 2.67, -0.4 }, from = 0.2, to = 0.25, d = 0.4, lift = 0.05 },
				{ c = "dark", on = { 2.67, 0.54, 2.9, 0.2, 2.9, -0.1, 2.67, -0.4 }, from = 0.55, to = 0.8, d = 0.66, lift = 0.035 }, -- intake
				{ c = "light", on = { 2.67, 0.54, 2.9, 0.2, 2.9, -0.1, 2.67, -0.4 }, from = 0.06, to = 0.3, z = 0.41, d = 0.26, lift = 0.05 }, -- headlights
				{ c = "light", on = { 2.67, 0.54, 2.9, 0.2, 2.9, -0.1, 2.67, -0.4 }, from = 0.6, to = 0.7, z = 0.25, d = 0.1, lift = 0.05 }, -- fog lights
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
		rim = "mesh",
		fade = { 70, 8, 60 },
		solidWheels = true,
		wide = 2.2,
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
			driver = -0.35,
			trim = add({
				bar(-0.95, 0.84, -1, 1.24, 0.1, "body"), -- pillar
				bar(-1.05, 0.05, 1.05, 0.05, 0.07, "accent"), -- chrome spear
				bar(-2.95, 0.02, -3.07, 0.12, 0.14, "accent"), -- bumpers
				bar(2.97, 0.0, 3.13, 0.12, 0.14, "accent"),
				bar(1, 0.5, 1, 0.25, 0.07, "dark"), -- side vents
				bar(0.82, 0.5, 0.82, 0.25, 0.07, "dark"),
			}, pair({
				disc(2.85, 0.42, 0.24, "light"),
				disc(-2.87, 0.46, 0.18, "tail"),
			}, 0.26)),
			plates = {
				{ c = "top", on = { -1.4, 1.2, -0.9, 1.34, -0.4, 1.37, 0.05, 1.27 } }, -- roof
				{ c = "screen", on = { 0.05, 1.27, 0.65, 0.88 }, from = 0.06, to = 0.96, d = 0.74 }, -- windscreen
				{ c = "screen", on = { -2.3, 0.88, -1.9, 0.98, -1.4, 1.2 }, from = 0.1, to = 0.92, d = 0.66 },
				{ c = "top", on = { 0.65, 0.88, 1.2, 0.86, 1.9, 0.84, 2.68, 0.68 } }, -- hood
				{ c = "shine", on = { 0.75, 0.88, 1.2, 0.86, 1.9, 0.84, 2.68, 0.68 }, d = 0.12, lift = 0.035 }, -- crease
				{ c = "front", on = { 2.68, 0.68, 3.05, 0.42, 3.13, 0.15, 3.13, 0, 2.85, -0.35 } }, -- nose
				{ c = "accent", on = { 2.68, 0.68, 3.05, 0.42, 3.13, 0.15, 3.13, 0, 2.85, -0.35 }, from = 0.2, to = 0.62, d = 0.46, lift = 0.035 }, -- chrome grille
				{ c = "dark", on = { 2.68, 0.68, 3.05, 0.42, 3.13, 0.15, 3.13, 0, 2.85, -0.35 }, from = 0.24, to = 0.58, d = 0.4, lift = 0.05 },
				{ c = "accent", on = { 2.68, 0.68, 3.05, 0.42, 3.13, 0.15, 3.13, 0, 2.85, -0.35 }, from = 0.22, to = 0.6, z = 0.07, d = 0.025, lift = 0.06 },
				{ c = "light", on = { 2.68, 0.68, 3.05, 0.42, 3.13, 0.15, 3.13, 0, 2.85, -0.35 }, from = 0.2, to = 0.42, z = 0.41, d = 0.26, lift = 0.05 }, -- headlights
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
		wheels = CHOPPER_WHEELS,
		hub = "accent",
		shapes = add(bike(CHOPPER_WHEELS, 0.44, car(CHOPPER_WHEELS, {
			noArches = true,
			under = {
				{ bar(2.9, -0.1, 1.3, 1.55, 0.17, "accent"), bar(2.75, -0.1, 1.15, 1.55, 0.08, "accent") }, -- long fork
				sides(line("accent", 0.13, { 1.25, 1.55, 1.15, 2.35, 0.8, 2.12 }), 0.33, 0.12), -- ape hangers
				sides(line("accent", 0.13, { -2.2, 0.95, -2.6, 1.95, -2.75, 1.95 }), 0.2, 0.1), -- sissy bar
				sides(line("accent", 0.17, { 0.3, 0.05, -0.5, -0.15, -3.3, -0.05 }), 0.42, 0.15), -- twin pipes
				sides(line("accent", 0.17, { 0.1, 0.25, -0.6, 0.1, -3.1, 0.2 }), 0.42, 0.15),
			},
			hull = {
				line("body", 0.2, { -2.7, 0, -1.3, 0.7, 0.2, 0.95, 1.25, 1.5 }), -- backbone
				line("body", 0.17, { -1.3, 0.7, -0.6, -0.05, 0.8, 0.0, 1.2, 1.4 }), -- cradle
				hull("body", { -0.55, 1.02, -0.1, 1.28, 0.5, 1.48, 0.95, 1.5, 1.2, 1.4 }, { -0.55, 0.95, 0.2, 0.88, 1.2, 1.3 }), -- teardrop tank
				slim(arc("body", 0.2, -2.7, 0, 1.18, 45, 165, 7), 0.66), -- fat rear fender
			},
			panels = {
				{ disc(0.1, 0.35, 0.72, "dark"), bar(0.15, 0.4, 0.5, 0.88, 0.32, "dark"), bar(0.05, 0.4, -0.35, 0.8, 0.32, "dark") }, -- V-twin
				{
					bar(0.22, 0.68, 0.48, 0.5, 0.05, "accent"), -- fins
					bar(0.32, 0.82, 0.58, 0.64, 0.05, "accent"),
					bar(-0.38, 0.6, -0.14, 0.8, 0.05, "accent"),
					bar(-0.26, 0.48, -0.02, 0.68, 0.05, "accent"),
					disc(0.1, 0.3, 0.3, "accent"),
				},
				{ bar(-1.95, 1.05, -1.0, 0.92, 0.22, "shade"), bar(-1.0, 0.92, -0.6, 1.0, 0.18, "shade") }, -- seat
			},
			trim = {
				bar(-0.2, 1.08, 0.75, 1.32, 0.07, "accent"), -- tank flame
				bar(0.1, 1.05, 0.55, 1.12, 0.05, "accent"),
				disc(1.55, 1.52, 0.32, "light"),
				box(-3.82, 0.4, 0.14, 0.2, "tail"),
			},
		})), rider(-1.3, 1.1, 0.8, 2.1, 1.0, 0.25)),
	},
	{
		id = "limo",
		name = "Grand Stretch",
		rarity = "Rare",
		price = PRICE.Rare,
		body = { 46, 43, 66 },
		accent = { 200, 200, 210 },
		wheels = LIMO_WHEELS,
		rim = "turbine",
		solidWheels = true,
		wide = 2.2,
		hub = "accent",
		shapes = car(LIMO_WHEELS, {
			hull = {
				hull(
					"body",
					{ -4.0, 0.3, -3.92, 0.62, -3.5, 0.78, -3.15, 0.9, -2.8, 1.28, -2.45, 1.4, 1.1, 1.42, 1.5, 1.32, 2.15, 0.88, 3.1, 0.8, 3.65, 0.66, 3.95, 0.4, 4.02, 0.1 },
					{ -4.0, 0.0, -3.85, -0.4, 3.8, -0.4, 4.02, -0.05 }
				),
				slim({ bar(-3.55, 0.75, -3.8, 1.25, 0.06, "accent") }, 0.05), -- aerial
			},
			panels = {
				hull("shade", { -3.92, -0.08, 3.95, -0.08 }, { -3.92, -0.2, -3.85, -0.4, 3.8, -0.4, 3.95, -0.15 }),
				line("shine", 0.06, { -3.7, 0.66, -3.0, 0.72, 2.2, 0.72, 3.0, 0.68, 3.7, 0.52 }),
			},
			cabin = {
				top = { -2.95, 0.92, -2.65, 1.2, -2.4, 1.28, 1.05, 1.3, 1.4, 1.2, 1.9, 0.88 },
				bottom = { -2.95, 0.84, 1.9, 0.84 },
			},
			driver = 1.0,
			trim = add({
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
			}, pair({
				bar(3.62, 0.5, 3.86, 0.38, 0.13, "light"),
				bar(-3.84, 0.52, -3.9, 0.32, 0.12, "tail"),
			}, 0.26)),
			plates = {
				{ c = "top", on = { -2.45, 1.4, 1.1, 1.42, 1.5, 1.32 } }, -- roof
				{ c = "screen", on = { 1.5, 1.32, 2.15, 0.88 }, from = 0.06, to = 0.96, d = 0.74 }, -- windscreen
				{ c = "screen", on = { -3.15, 0.9, -2.8, 1.28 }, from = 0.06, to = 0.96, d = 0.7 },
				{ c = "top", on = { 2.15, 0.88, 3.1, 0.8, 3.65, 0.66 } }, -- hood
				{ c = "shine", on = { 2.2, 0.88, 3.1, 0.8, 3.65, 0.66 }, d = 0.08, lift = 0.035 },
				{ c = "front", on = { 3.65, 0.66, 3.95, 0.4, 4.02, 0.1, 4.02, -0.05, 3.8, -0.4 } }, -- nose
				{ c = "accent", on = { 3.65, 0.66, 3.95, 0.4, 4.02, 0.1, 4.02, -0.05, 3.8, -0.4 }, from = 0.02, to = 0.6, d = 0.44, lift = 0.035 }, -- tall chrome grille
				{ c = "dark", on = { 3.65, 0.66, 3.95, 0.4, 4.02, 0.1, 4.02, -0.05, 3.8, -0.4 }, from = 0.07, to = 0.56, d = 0.37, lift = 0.05 },
				{ c = "accent", on = { 3.65, 0.66, 3.95, 0.4, 4.02, 0.1, 4.02, -0.05, 3.8, -0.4 }, from = 0.05, to = 0.58, z = 0.065, d = 0.03, lift = 0.06 },
				{ c = "accent", on = { 3.65, 0.66, 3.95, 0.4, 4.02, 0.1, 4.02, -0.05, 3.8, -0.4 }, from = 0.05, to = 0.58, z = 0.13, d = 0.03, lift = 0.06 },
				{ c = "light", on = { 3.65, 0.66, 3.95, 0.4, 4.02, 0.1, 4.02, -0.05, 3.8, -0.4 }, from = 0.08, to = 0.36, z = 0.41, d = 0.26, lift = 0.05 }, -- headlights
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
		rim = "steel",
		solidWheels = true,
		wide = 2.3,
		hub = "accent",
		-- A lifted off-roader: open bed, roll bar with lamps, bull bar.
		shapes = car(PICKUP_WHEELS, {
			hull = {
				hull("body", { -3.05, 1.05, 1.3, 1.05, 2.48, 1, 2.9, 0.85, 3, 0.5 }, { -3.05, 0.1, -2.9, -0.1, 2.9, -0.1, 3, 0.1 }),
				hull("body", { -0.55, 1.75, -0.35, 1.92, 0.55, 1.92, 0.8, 1.8, 1.4, 1.05 }, { -0.55, 1, 1.4, 1 }),
				pair(line("accent", 0.14, { -1.6, 1.05, -0.95, 1.85, -0.6, 1.85 }), 0.1), -- roll bar
				pair(line("accent", 0.13, { 2.95, 0.05, 3.2, 0.15, 3.2, 0.75, 2.95, 0.85 }), 0.09), -- bull bar
			},
			panels = {
				hull("shade", { -3, 0.2, 2.98, 0.2 }, { -3, 0.05, -2.9, -0.1, 2.9, -0.1, 2.98, 0.1 }),
				{ bar(-3, 0.98, -0.6, 0.98, 0.1, "shade"), bar(1.3, 0.88, 2.64, 0.84, 0.06, "shine") }, -- bed rail, hood edge
			},
			cabin = {
				top = { -0.4, 1.68, -0.28, 1.78, 0.5, 1.78, 0.72, 1.68, 1.18, 1.1 },
				bottom = { -0.4, 1.08, 1.18, 1.08 },
			},
			driver = 0.35,
			trim = add({
				bar(3.2, 0.2, 3.2, 0.2, 0.12, "accent"), -- bull bar rails
				bar(3.2, 0.68, 3.2, 0.68, 0.1, "accent"),
				bar(-0.95, 1.85, -0.9, 1.85, 0.13, "accent"), -- roll bar top
				bar(0.02, 1.08, 0.02, 1.8, 0.1, "body"), -- pillar
				bar(0.02, 0.9, 0.02, 0.25, 0.04, "shade"), -- door
				bar(1.05, 0.9, 1, 0.25, 0.04, "shade"),
				bar(0.15, 0.8, 0.4, 0.8, 0.08, "accent"), -- handle
				bar(-0.95, 0.0, 0.95, 0.0, 0.13, "accent"), -- side step
			}, pair({
				disc(-0.82, 1.98, 0.24, "light"), -- lamps
				box(2.8, 0.68, 0.18, 0.24, "light"),
				box(-2.98, 0.72, 0.12, 0.3, "tail"),
			}, 0.26)),
			plates = {
				{ c = "top", on = { -0.35, 1.92, 0.55, 1.92, 0.8, 1.8 } }, -- roof
				{ c = "screen", on = { 0.8, 1.8, 1.4, 1.05 }, from = 0.06, to = 0.94, d = 0.76 }, -- windscreen
				{ c = "screen", on = { -0.55, 1.1, -0.55, 1.75 }, from = 0.1, d = 0.7 },
				{ c = "dark", on = { -2.95, 1.05, -0.6, 1.05 }, d = 0.74 }, -- open bed
				{ c = "top", on = { 1.4, 1.05, 2.48, 1, 2.9, 0.85 } }, -- hood
				{ c = "shine", on = { 1.5, 1.05, 2.48, 1, 2.8, 0.88 }, z = 0.2, d = 0.08, lift = 0.035 },
				{ c = "front", on = { 2.9, 0.85, 3, 0.5, 3, 0.1, 2.9, -0.1 } }, -- nose
				{ c = "dark", on = { 2.9, 0.85, 3, 0.5, 3, 0.1, 2.9, -0.1 }, from = 0.1, to = 0.62, d = 0.48, lift = 0.035 }, -- grille
				{ c = "accent", on = { 2.9, 0.85, 3, 0.5, 3, 0.1, 2.9, -0.1 }, from = 0.2, to = 0.26, d = 0.48, lift = 0.05 },
				{ c = "accent", on = { 2.9, 0.85, 3, 0.5, 3, 0.1, 2.9, -0.1 }, from = 0.34, to = 0.4, d = 0.48, lift = 0.05 },
				{ c = "accent", on = { 2.9, 0.85, 3, 0.5, 3, 0.1, 2.9, -0.1 }, from = 0.48, to = 0.54, d = 0.48, lift = 0.05 },
				{ c = "light", on = { 2.9, 0.85, 3, 0.5, 3, 0.1, 2.9, -0.1 }, from = 0.1, to = 0.36, z = 0.41, d = 0.26, lift = 0.05 }, -- headlights
				{ c = "accent", on = { 2.9, 0.85, 3, 0.5, 3, 0.1, 2.9, -0.1 }, from = 0.74, to = 1, d = 0.9, lift = 0.06 }, -- bumper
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
		rim = "steel",
		fade = { 90, 20, 150 },
		solidWheels = true,
		wide = 2.4,
		hub = "accent",
		-- A pickup body jacked up over huge tyres on a tube frame with coil shocks.
		shapes = car(MONSTER_WHEELS, {
			noArches = true,
			under = {
				pair(line("accent", 0.2, { -2.0, 0.6, -0.8, 1.0, 0.8, 1.0, 2.0, 0.6 }), 0.12), -- frame
				pair(line("accent", 0.14, { -2.0, 0.6, -0.55, 1.7, 0, 1.0, 0.55, 1.7, 2.0, 0.6 }), 0.1),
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
			driver = 0.05,
			trim = add({
				bar(-0.35, 2.75, -0.35, 3.38, 0.11, "body"), -- pillar
			}, pair({
				box(-0.65, 3.66, 0.2, 0.2, "light"), -- lamps
				box(-0.28, 3.66, 0.2, 0.2, "light"),
				box(0.1, 3.66, 0.2, 0.2, "light"),
				box(2.68, 2.2, 0.16, 0.26, "light"),
				box(-2.85, 2.4, 0.12, 0.26, "tail"),
			}, 0.26)),
			plates = {
				{ c = "top", on = { -0.95, 3.4, -0.7, 3.5, 0.2, 3.5, 0.5, 3.36 } }, -- roof
				{ c = "screen", on = { 0.5, 3.36, 1.1, 2.72 }, from = 0.06, to = 0.94, d = 0.76 }, -- windscreen
				{ c = "screen", on = { -1.2, 2.75, -0.95, 3.4 }, from = 0.1, to = 0.94, d = 0.7 },
				{ c = "dark", on = { -2.7, 2.75, -1.25, 2.74 }, d = 0.72 }, -- open bed
				{ c = "top", on = { 1.1, 2.72, 2.2, 2.62, 2.75, 2.4 } }, -- hood
				{ c = "accent", on = { 1.1, 2.72, 2.2, 2.62, 2.75, 2.4 }, z = 0.12, d = 0.1, lift = 0.035 }, -- twin stripes
				{ c = "front", on = { 2.75, 2.4, 2.9, 2.0, 2.9, 1.9, 2.5, 1.8 } }, -- nose
				{ c = "dark", on = { 2.75, 2.4, 2.9, 2.0, 2.9, 1.9, 2.5, 1.8 }, from = 0.08, to = 0.56, d = 0.46, lift = 0.035 }, -- grille with teeth
				{ c = "accent", on = { 2.75, 2.4, 2.9, 2.0, 2.9, 1.9, 2.5, 1.8 }, from = 0.08, to = 0.56, z = 0.05, d = 0.04, lift = 0.05 },
				{ c = "accent", on = { 2.75, 2.4, 2.9, 2.0, 2.9, 1.9, 2.5, 1.8 }, from = 0.08, to = 0.56, z = 0.15, d = 0.04, lift = 0.05 },
				{ c = "light", on = { 2.75, 2.4, 2.9, 2.0, 2.9, 1.9, 2.5, 1.8 }, from = 0.1, to = 0.4, z = 0.41, d = 0.26, lift = 0.05 }, -- headlights
				{ c = "accent", on = { 2.75, 2.4, 2.9, 2.0, 2.9, 1.9, 2.5, 1.8 }, from = 0.6, to = 0.78, d = 0.88, lift = 0.06 }, -- bumper
				{ c = "light", on = { 0.3, 3.56, 0.3, 3.74 }, z = 0.1, d = 0.13, lift = 0.05 }, -- roof lamps
				{ c = "light", on = { 0.3, 3.56, 0.3, 3.74 }, z = 0.3, d = 0.13, lift = 0.05 },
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
		rim = "steel",
		fade = { 120, 20, 40 },
		solidWheels = true,
		wide = 2.4,
		-- A long-haul truck: ribbed container, sleeper cab with a wind deflector.
		shapes = car(CARGO_WHEELS, {
			hull = {
				hull("accent", { -3.5, 2.5, 0.85, 2.5 }, { -3.5, 0.4, 0.85, 0.4 }), -- container
				hull("body", { 1.05, 2.3, 1.4, 2.32, 2.0, 2.0, 2.4, 1.85, 2.85, 1.0, 3.15, 0.85, 3.25, 0.5 }, { 1.05, -0.1, 3.1, -0.35, 3.25, -0.2 }),
				{ bar(-3.4, 0.2, 1.2, 0.2, 0.3, "body") }, -- chassis
				pair({ bar(0.96, 0.6, 0.96, 2.35, 0.1, "accent") }, 0.08), -- exhaust stack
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
			cabinWidth = 1,
			cabin = { top = { 1.7, 1.78, 2.28, 1.76, 2.62, 1.12 }, bottom = { 1.7, 1.1, 2.62, 1.1 } },
			driver = 2.05,
			trim = add({
				bar(1.55, 1.85, 1.55, 0.65, 0.04, "shade"), -- door
				bar(1.15, 2.1, 1.8, 1.95, 0.07, "shine"),
				bar(-1.1, -0.02, 1.2, -0.02, 0.08, "accent"), -- side guard
			}, pair({
				bar(1.7, 0.9, 1.95, 0.9, 0.08, "light"), -- handle
				box(3.12, 0.55, 0.16, 0.24, "light"),
				box(-3.44, 0.3, 0.12, 0.24, "tail"),
				box(1.3, 2.36, 0.2, 0.1, "light"), -- marker lamp
			}, 0.26)),
			plates = {
				{ c = "shadeAccent", on = { 0.87, 0.4, 0.87, 2.5 }, d = 0.9 }, -- container end
				{ c = "top", on = { 1.05, 2.3, 1.4, 2.32, 2.0, 2.0 } }, -- wind deflector
				{ c = "shine", on = { 1.4, 2.32, 2.0, 2.0 }, z = 0.2, d = 0.06, lift = 0.035 },
				{ c = "top", on = { 2.0, 2.0, 2.4, 1.85 } },
				{ c = "screen", on = { 2.4, 1.85, 2.85, 1.0 }, from = 0.06, to = 0.94, d = 0.78 }, -- windscreen
				{ c = "front", on = { 2.85, 1.0, 3.15, 0.85, 3.25, 0.5, 3.25, -0.2, 3.1, -0.35 } }, -- nose
				{ c = "light", on = { 2.85, 1.0, 3.15, 0.85, 3.25, 0.5, 3.25, -0.2, 3.1, -0.35 }, from = 0.3, to = 0.84, d = 0.52, lift = 0.035 }, -- tall grille
				{ c = "dark", on = { 2.85, 1.0, 3.15, 0.85, 3.25, 0.5, 3.25, -0.2, 3.1, -0.35 }, from = 0.33, to = 0.81, d = 0.45, lift = 0.05 },
				{ c = "light", on = { 2.85, 1.0, 3.15, 0.85, 3.25, 0.5, 3.25, -0.2, 3.1, -0.35 }, from = 0.42, to = 0.45, d = 0.45, lift = 0.06 },
				{ c = "light", on = { 2.85, 1.0, 3.15, 0.85, 3.25, 0.5, 3.25, -0.2, 3.1, -0.35 }, from = 0.55, to = 0.58, d = 0.45, lift = 0.06 },
				{ c = "light", on = { 2.85, 1.0, 3.15, 0.85, 3.25, 0.5, 3.25, -0.2, 3.1, -0.35 }, from = 0.68, to = 0.71, d = 0.45, lift = 0.06 },
				{ c = "light", on = { 2.85, 1.0, 3.15, 0.85, 3.25, 0.5, 3.25, -0.2, 3.1, -0.35 }, from = 0.36, to = 0.52, z = 0.41, d = 0.26, lift = 0.05 }, -- headlights
				{ c = "accent", on = { 2.85, 1.0, 3.15, 0.85, 3.25, 0.5, 3.25, -0.2, 3.1, -0.35 }, from = 0.86, to = 1, d = 0.9, lift = 0.06 }, -- bumper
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
		wheels = TRAIN_WHEELS,
		solidWheels = true,
		wide = 2.1,
		hub = "accent",
		shapes = car(TRAIN_WHEELS, {
			noArches = true,
			under = {
				hull("shade", { -2.5, 0.2, 2.35, 0.2 }, { -2.5, -0.15, 2.35, -0.15 }), -- running gear
				hull("accent", { 2.2, 0.15, 2.5, 0.05, 3.0, -0.75 }, { 2.2, -0.8, 3.0, -0.8 }), -- cowcatcher
			},
			hull = {
				hull("body", { -0.6, 1.35, 1.95, 1.35, 2.2, 1.2, 2.3, 0.95 }, { -0.6, 0.15, 2.05, 0.15, 2.3, 0.45 }), -- boiler
				hull("body", { -2.4, 1.95, -0.6, 1.95 }, { -2.4, 0.1, -0.6, 0.1 }), -- cab
				hull("accent", { -2.7, 1.98, -2.2, 2.16, -1.5, 2.22, -0.8, 2.16, -0.3, 1.98 }, { -2.7, 1.9, -0.3, 1.9 }), -- cab roof
				slim(hull("accent", { 1.25, 2.3, 1.95, 2.3 }, { 1.25, 2.2, 1.42, 1.3, 1.78, 1.3, 1.95, 2.2 }), 0.4), -- flared funnel
				slim(hull("accent", { 0.15, 1.35, 0.25, 1.6, 0.5, 1.7, 0.75, 1.6, 0.85, 1.35 }, { 0.15, 1.3, 0.85, 1.3 }), 0.42), -- dome
			},
			panels = {
				hull("shade", { -0.55, 0.45, 2.25, 0.45 }, { -0.55, 0.17, 2.03, 0.17, 2.25, 0.4 }),
				{
					bar(0.0, 1.3, 0.0, 0.2, 0.08, "accent"), -- boiler bands
					bar(0.95, 1.3, 0.95, 0.2, 0.08, "accent"),
					bar(1.85, 1.3, 1.85, 0.2, 0.08, "accent"),
					bar(0.15, 1.18, 1.7, 1.18, 0.06, "shine"),
					bar(-2.25, 0.35, -0.75, 0.35, 0.07, "accent"),
					bar(-2.25, 0.8, -0.75, 0.8, 0.07, "accent"),
				},
			},
			cabinWidth = 1,
			cabin = { top = { -2.05, 1.68, -1.95, 1.76, -1.05, 1.76, -0.95, 1.68 }, bottom = { -2.05, 0.98, -0.95, 0.98 } },
			driver = -1.4,
			trim = add({
				bar(-2.0, 0.55, -1.0, 0.55, 0.05, "shade"),
				bar(2.45, -0.05, 2.35, -0.7, 0.05, "dark"), -- cowcatcher slats
				bar(2.6, -0.2, 2.55, -0.7, 0.05, "dark"),
			}, pair({
				box(-2.42, 0.6, 0.1, 0.22, "tail"),
			}, 0.26)),
			plates = {
				{ c = "top", on = { -0.6, 1.35, 1.95, 1.35, 2.2, 1.2 } }, -- boiler
				{ c = "shade", on = { 2.2, 1.2, 2.3, 0.95, 2.3, 0.45, 2.05, 0.15 }, d = 0.8 }, -- smokebox door
				{ c = "accent", on = { 2.3, 1.0, 2.3, 0.4 }, d = 0.42, lift = 0.04 },
				{ c = "front", on = { 2.3, 0.94, 2.3, 0.46 }, d = 0.34, lift = 0.055 },
				{ c = "accent", on = { 2.3, 0.74, 2.3, 0.66 }, d = 0.34, lift = 0.07 },
				{ c = "accent", on = { 2.24, 1.2, 2.24, 1.58 }, d = 0.32, lift = 0.09 }, -- lamp
				{ c = "light", on = { 2.32, 1.25, 2.32, 1.53 }, d = 0.24, lift = 0.05 },
				{ c = "screen", on = { -0.6, 1.45, -0.6, 1.8 }, z = 0.22, d = 0.26 }, -- cab windows
				{ c = "dark", on = { 2.2, 0.15, 2.5, 0.05, 3.0, -0.75 }, from = 0.36, to = 0.94, z = 0.1, d = 0.07 }, -- cowcatcher slats
				{ c = "dark", on = { 2.2, 0.15, 2.5, 0.05, 3.0, -0.75 }, from = 0.36, to = 0.94, z = 0.28, d = 0.07 },
				{ c = "tail", on = { 2.35, 0.18, 2.35, 0.02 }, d = 0.88, lift = 0.09 }, -- buffer beam
			},
		}),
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
		rim = "turbine",
		fade = { 110, 6, 50 },
		solidWheels = true,
		wide = 2.4,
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
				pair({ bar(-2.56, 0.7, -2.9, 1.3, 0.11, "accent"), bar(-2, 0.75, -2.32, 1.28, 0.11, "accent") }, 0.07),
			},
			panels = {
				hull("shade", { -2.72, -0.15, 0.4, -0.2, 3.2, -0.24 }, { -2.72, -0.25, -2, -0.45, 3, -0.45, 3.2, -0.28 }),
				line("shine", 0.06, { -2.8, 0.62, -1.9, 0.72, -1.3, 0.7, 0.8, 0.62, 1.9, 0.56, 2.56, 0.3 }),
				hull("dark", { -1.05, 0.58, 0, 0.32, 0.35, 0.02 }, { -1.05, 0.1, -0.4, -0.02, 0.35, 0 }), -- side duct
			},
			cabin = { top = { -0.75, 0.86, -0.45, 1, 0, 0.98, 0.45, 0.86, 1.05, 0.68 }, bottom = { -0.75, 0.74, 1.05, 0.64 } },
			driver = 0.0,
			trim = add({
				bar(-0.95, 0.42, -0.25, 0.28, 0.07, "accent"), -- blades in the duct
				bar(-0.95, 0.24, 0, 0.13, 0.07, "accent"),
				bar(-1.65, 0.88, -1.25, 0.8, 0.06, "dark"), -- engine louvres
				bar(-1.45, 0.94, -1.05, 0.87, 0.06, "dark"),
				bar(-1, -0.36, 1, -0.36, 0.08, "accent"), -- glow strip
				bar(-2.8, 0.08, -2.92, 0.08, 0.16, "accent"), -- exhaust
			}, pair({
				bar(2.4, 0.36, 2.9, 0.12, 0.09, "light"),
				bar(-2.88, 0.6, -2.88, 0.36, 0.12, "tail"),
			}, 0.26)),
			plates = {
				{ c = "top", on = { -1.1, 0.98, -0.5, 1.1, 0, 1.08 } }, -- roof
				{ c = "screen", on = { 0, 1.08, 0.5, 0.95, 1.2, 0.72 }, from = 0.05, to = 0.97, d = 0.74 }, -- windscreen
				{ c = "top", on = { 1.2, 0.72, 1.9, 0.66, 2.56, 0.42 } }, -- hood
				{ c = "dark", on = { 1.2, 0.72, 1.9, 0.66, 2.56, 0.42 }, from = 0.3, to = 0.85, z = 0.17, d = 0.14, lift = 0.03 }, -- hood vents
				{ c = "front", on = { 2.56, 0.42, 3.05, 0.08, 3.25, -0.18, 3.25, -0.25, 3, -0.45 } }, -- nose
				{ c = "accent", on = { 2.56, 0.42, 3.05, 0.08, 3.25, -0.18, 3.25, -0.25, 3, -0.45 }, to = 0.62, d = 0.09, lift = 0.035 }, -- centre blade
				{ c = "light", on = { 2.56, 0.42, 3.05, 0.08, 3.25, -0.18, 3.25, -0.25, 3, -0.45 }, from = 0.04, to = 0.42, z = 0.41, d = 0.26, lift = 0.04 }, -- slanted headlights
				{ c = "dark", on = { 2.56, 0.42, 3.05, 0.08, 3.25, -0.18, 3.25, -0.25, 3, -0.45 }, from = 0.5, to = 0.94, z = 0.25, d = 0.34, lift = 0.035 }, -- twin intakes
				{ c = "accent", on = { 2.56, 0.42, 3.05, 0.08, 3.25, -0.18, 3.25, -0.25, 3, -0.45 }, from = 0.94, to = 1, d = 0.9, lift = 0.06 }, -- splitter
			},
		}),
	},
	{
		id = "aurora",
		name = "Aurora Plume",
		rarity = "Legendary",
		price = PRICE.Legendary,
		body = { 230, 230, 235 },
		accent = { 0, 190, 255 },
		wheels = GT_WHEELS,
		rim = "mesh",
		fade = { 70, 130, 235 },
		solidWheels = true,
		wide = 2.4,
		hub = "accent",
		-- A white peacock: its train stands up in a fan over the tail, an eye glowing on every
		-- feather, and a slender neck with a little crown rises off the nose.
		shapes = car(GT_WHEELS, {
			under = {
				slim(train(TRAIN_MIDDLE, trainPlumes), 0.05),
				slim(train(TRAIN_MIDDLE, trainEyes("accent", 0.5)), 0.07),
				slim(train(TRAIN_MIDDLE, trainEyes("dark", 0.32)), 0.08),
				slim(train(TRAIN_MIDDLE, trainEyes("light", 0.15)), 0.09),
			},
			hull = {
				hull(
					"body",
					{ -3.15, 0.42, -2.9, 0.66, -2.4, 0.86, -1.8, 0.94, -1.3, 1.04, -0.8, 1.16, -0.3, 1.2, 0.15, 1.12, 0.8, 0.82, 1.4, 0.76, 1.9, 0.78, 2.4, 0.68, 2.85, 0.4, 3.1, 0.02 },
					{ -3.15, 0.32, -2.9, -0.1, -2.48, -0.42, 2.8, -0.42, 3.1, -0.12 }
				),
				pair(train(TRAIN_SIDES, trainPlumes), 0.05, 0.5),
				pair(train(TRAIN_SIDES, trainEyes("accent", 0.5)), 0.07, 0.5),
				pair(train(TRAIN_SIDES, trainEyes("dark", 0.32)), 0.08, 0.5),
				pair(train(TRAIN_SIDES, trainEyes("light", 0.15)), 0.09, 0.5),
				slim(arm("body", { 2.1, 0.62, 0.5, 2.5, 0.78, 0.44, 2.78, 1.05, 0.32, 2.82, 1.35, 0.25, 2.8, 1.62, 0.25, 2.92, 1.8, 0.33, 3.08, 1.82, 0.26 }), 0.12), -- neck
				slim(arm("accent", { 3.05, 1.82, 0.17, 3.24, 1.78, 0.1, 3.42, 1.68, 0.03 }), 0.05), -- beak
				slim(add({ -- crown
					bar(2.86, 1.9, 2.62, 2.2, 0.035, "accent"),
					bar(2.89, 1.92, 2.8, 2.28, 0.035, "accent"),
					bar(2.93, 1.92, 2.98, 2.28, 0.035, "accent"),
				}, { disc(2.62, 2.2, 0.12, "accent"), disc(2.8, 2.28, 0.12, "accent"), disc(2.98, 2.28, 0.12, "accent") }), 0.04),
			},
			panels = {
				hull("shade", { -2.85, -0.12, 0, -0.22, 3.04, -0.14 }, { -2.85, -0.16, -2.48, -0.42, 2.8, -0.42, 3.04, -0.18 }),
				-- A folded wing along the door, feather under feather.
				add(
					hull("accent", { -1.05, 0.62, -0.2, 0.58, 0.6, 0.44, 0.98, 0.2 }, { -1.05, 0.56, -0.2, 0.42, 0.6, 0.26, 0.98, 0.16 }),
					add(
						hull("accent", { -1.0, 0.36, -0.2, 0.34, 0.5, 0.2, 0.96, 0.04 }, { -1.0, 0.31, -0.2, 0.2, 0.5, 0.06, 0.96, 0 }),
						hull("accent", { -0.98, 0.1, -0.2, 0.1, 0.4, 0, 0.94, -0.12 }, { -0.98, 0.06, -0.2, -0.02, 0.4, -0.12, 0.94, -0.16 })
					)
				),
			},
			cabin = {
				top = { -1.5, 0.9, -1.2, 0.96, -0.75, 1.06, -0.3, 1.09, 0.1, 1.02, 0.65, 0.76 },
				bottom = { -1.5, 0.76, -0.8, 0.7, 0.65, 0.72 },
			},
			driver = -0.2,
			trim = add({
				bar(-0.7, 0.72, -0.85, 1.06, 0.08, "body"), -- pillar
				bar(-1, -0.33, 1, -0.33, 0.07, "accent"), -- glow strip
			}, pair({
				bar(2.5, 0.5, 2.88, 0.24, 0.08, "light"),
				bar(-3.1, 0.4, -2.85, 0.54, 0.1, "tail"),
			}, 0.26)),
			plates = {
				{ c = "front", on = { -1.3, 1.04, -0.8, 1.16, -0.3, 1.2, 0.15, 1.12 }, d = 0.7 }, -- roof
				{ c = "screen", on = { 0.15, 1.12, 0.8, 0.82 }, from = 0.04, to = 0.97, d = 0.76 }, -- windscreen
				{ c = "accent", on = { 0.8, 0.82, 1.4, 0.76, 1.9, 0.78, 2.4, 0.68 }, z = 0.2, d = 0.05, lift = 0.03 }, -- hood lines
				{ c = "front", on = { 2.4, 0.68, 2.85, 0.4, 3.1, 0.02, 3.1, -0.12, 2.8, -0.42 } }, -- nose
				{ c = "light", on = { 2.4, 0.68, 2.85, 0.4, 3.1, 0.02 }, from = 0.12, to = 0.5, z = 0.38, d = 0.24, lift = 0.05 }, -- headlights
				{ c = "accent", on = { 2.4, 0.68, 2.85, 0.4, 3.1, 0.02 }, from = 0.56, to = 0.64, d = 0.8, lift = 0.045 }, -- light bar
				{ c = "dark", on = { 3.1, 0.02, 3.1, -0.12, 2.8, -0.42 }, from = 0.1, to = 0.85, z = 0.24, d = 0.26, lift = 0.035 }, -- intakes either side of the breast
			},
		}),
	},
	{
		id = "shadow",
		name = "Shadow Ronin",
		rarity = "Legendary",
		price = PRICE.Legendary,
		body = { 42, 40, 58 },
		accent = { 255, 90, 20 },
		wheels = SHADOW_WHEELS,
		rim = "claw",
		fade = { 120, 34, 10 },
		solidWheels = true,
		wide = 2.4,
		hub = "accent",
		-- A masterless samurai: the roof is a helmet with great horns and a flared neck guard, laced
		-- plates hang down the doors, two swords ride on its back and its banner flies behind.
		shapes = car(SHADOW_WHEELS, {
			under = {
				slim(line("dark", 0.09, { -2.75, 0.9, -2.85, 3.3 }), 0.06), -- banner pole
				slim(line("dark", 0.07, { -2.75, 3.22, -3.75, 3.18 }), 0.05),
				slim(hull("accent", { -3.72, 3.14, -2.86, 3.18 }, { -3.72, 1.5, -3.5, 1.68, -3.2, 1.48, -2.8, 1.62 }), 0.03), -- banner
				slim({ disc(-3.29, 2.55, 0.6, "dark") }, 0.045),
				slim({ bar(-3.44, 2.63, -3.14, 2.63, 0.07, "accent"), bar(-3.38, 2.46, -3.2, 2.46, 0.07, "accent") }, 0.055), -- and its crest
			},
			hull = {
				hull(
					"body",
					{ -3.0, 0.7, -2.8, 0.92, -1.9, 1.0, -1.35, 1.24, -0.8, 1.46, -0.2, 1.46, 0.2, 1.3, 0.95, 0.9, 1.6, 0.86, 2.32, 0.76, 2.9, 0.5, 3.15, 0.12 },
					{ -3.0, 0.4, -2.72, -0.4, 2.72, -0.4, 3.15, -0.02 }
				),
				-- Neck guard: plates that step down and out behind the cabin.
				hull("shade", { -1.75, 1.3, -1.15, 1.46, -0.75, 1.54 }, { -1.75, 1.22, -1.15, 1.32, -0.75, 1.36 }),
				hull("shade", { -2.15, 1.08, -1.5, 1.24, -1.05, 1.34 }, { -2.15, 1.0, -1.5, 1.1, -1.05, 1.16 }),
				pair({ bar(-1.75, 1.25, -1.15, 1.38, 0.05, "accent"), bar(-2.15, 1.03, -1.5, 1.17, 0.05, "accent") }, 0.04, 1.02),
				-- Horns, off the brow of the helmet.
				pair(arm("accent", { 0.1, 1.36, 0.16, 0.5, 1.58, 0.2, 0.74, 1.94, 0.22, 0.74, 2.36, 0.19, 0.52, 2.74, 0.12, 0.2, 3.0, 0.02 }), 0.07, 0.42),
				slim({ disc(0.2, 1.52, 0.42, "accent") }, 0.1), -- the crest between them
				-- Two swords in their sheaths, hilts forward.
				pair(arm("dark", { -3.85, 0.82, 0.1, -3.1, 1.05, 0.16, -2.2, 1.36, 0.17, -1.5, 1.64, 0.17 }), 0.08, 0.72),
				pair(arm("accent", { -1.43, 1.67, 0.13, -1.03, 1.86, 0.13, -0.66, 2.06, 0.14 }), 0.08, 0.72),
				pair({ bar(-1.55, 1.82, -1.39, 1.5, 0.07, "light"), bar(-3.88, 0.8, -3.7, 0.86, 0.14, "accent"), bar(-2.62, 1.22, -2.5, 0.8, 0.09, "accent"), bar(-2.1, 1.4, -1.98, 0.9, 0.09, "accent") }, 0.12, 0.74),
			},
			panels = {
				hull("shade", { -2.8, 0, 0, 0.04, 3.05, 0 }, { -2.8, -0.1, -2.72, -0.4, 2.72, -0.4, 3.05, -0.06 }), -- lower armour
				-- Plates laced together down the door, each row wider than the one above.
				hull("shade", { -0.72, 0.72, 0.62, 0.7 }, { -0.76, 0.48, 0.66, 0.46 }),
				hull("shine", { -0.82, 0.46, 0.74, 0.44 }, { -0.86, 0.22, 0.78, 0.2 }),
				hull("shade", { -0.92, 0.2, 0.86, 0.18 }, { -0.96, -0.06, 0.9, -0.08 }),
			},
			cabin = { top = { -1.2, 1.1, -0.8, 1.26, -0.25, 1.28, 0.6, 0.9 }, bottom = { -1.2, 0.9, 0.6, 0.86 } },
			driver = -0.28,
			trim = add({
				bar(-0.75, 0.88, -0.85, 1.24, 0.1, "body"), -- pillar
				bar(-0.76, 0.47, 0.68, 0.45, 0.05, "accent"), -- lacing
				bar(-0.86, 0.21, 0.79, 0.19, 0.05, "accent"),
				bar(-0.96, -0.07, 0.9, -0.09, 0.05, "accent"),
				bar(-0.5, 0.64, -0.5, 0.54, 0.045, "accent"),
				bar(-0.05, 0.64, -0.05, 0.54, 0.045, "accent"),
				bar(0.4, 0.62, 0.4, 0.52, 0.045, "accent"),
				bar(-0.28, 0.38, -0.28, 0.28, 0.045, "accent"),
				bar(0.17, 0.38, 0.17, 0.28, 0.045, "accent"),
				bar(-0.5, 0.12, -0.5, 0.02, 0.045, "accent"),
				bar(-0.05, 0.12, -0.05, 0.02, 0.045, "accent"),
				bar(0.4, 0.1, 0.4, 0, 0.045, "accent"),
				bar(-1, -0.3, 1, -0.3, 0.07, "accent"),
				bar(-2.92, 0.72, -2.88, 0.4, 0.12, "tail"),
			}, pair({
				bar(2.5, 0.58, 2.92, 0.36, 0.09, "accent"), -- eyes
			}, 0.26)),
			plates = {
				{ c = "top", on = { -0.8, 1.46, -0.2, 1.46 } }, -- roof
				{ c = "screen", on = { 0.2, 1.3, 0.95, 0.9 }, from = 0.04, to = 0.97, d = 0.74 }, -- windscreen
				{ c = "top", on = { 0.95, 0.9, 1.6, 0.86, 2.32, 0.76 } }, -- hood
				{ c = "accent", on = { 0.95, 0.9, 1.6, 0.86, 2.32, 0.76 }, from = 0.1, d = 0.07, lift = 0.05 }, -- ridge
				{ c = "dark", on = { 0.95, 0.9, 1.6, 0.86, 2.32, 0.76 }, from = 0.25, to = 0.8, z = 0.22, d = 0.16, lift = 0.035 }, -- vents
				{ c = "front", on = { 2.32, 0.76, 2.9, 0.5, 3.15, 0.12, 3.15, -0.02, 2.72, -0.4 } }, -- nose
				{ c = "accent", on = { 2.32, 0.76, 2.9, 0.5, 3.15, 0.12 }, from = 0.24, to = 0.6, z = 0.36, d = 0.26, lift = 0.045 }, -- eyes of the mask
				{ c = "dark", on = { 2.9, 0.5, 3.15, 0.12, 3.15, -0.02, 2.72, -0.4 }, from = 0.2, to = 0.9, d = 0.64, lift = 0.035 }, -- and its snarl
				{ c = "light", on = { 3.15, 0.12, 3.15, -0.02, 2.72, -0.4 }, from = 0, to = 0.24, z = 0.08, d = 0.07, lift = 0.05 }, -- teeth
				{ c = "light", on = { 3.15, 0.12, 3.15, -0.02, 2.72, -0.4 }, from = 0, to = 0.24, z = 0.2, d = 0.07, lift = 0.05 },
				{ c = "accent", on = { 2.9, 0.5, 3.15, 0.12, 3.15, -0.02, 2.72, -0.4 }, from = 0.2, to = 0.85, z = 0.34, d = 0.06, lift = 0.055 }, -- whiskers
			},
		}),
	},
	-- The next six are sold only in the hourly legendary market (noBox: see Progression.reward).
	{
		id = "sunlance",
		name = "Sunlance",
		rarity = "Legendary",
		price = PRICE.Legendary,
		noBox = true,
		body = { 255, 180, 0 },
		accent = { 255, 70, 60 },
		wheels = SUPER_WHEELS,
		rim = "star",
		fade = { 245, 80, 20 },
		solidWheels = true,
		wide = 2.4,
		hub = "accent",
		-- An endurance prototype: a bubble cabin on a flat deck, humps over the wheels and a
		-- tall fin running back to a full-width wing.
		shapes = car(SUPER_WHEELS, {
			under = {
				slim(hull("accent", { -3.1, 1.5, -2.2, 1.46, -0.9, 1.06 }, { -3.1, 0.5, -2.2, 0.5, -0.9, 0.5 }), 0.1), -- fin
			},
			hull = {
				hull(
					"body",
					{ -3.2, 0.42, -2.7, 0.62, -2.2, 0.74, -1.6, 0.74, -1.0, 0.56, 1.0, 0.5, 1.5, 0.7, 2.1, 0.7, 2.6, 0.42, 3.2, -0.05, 3.35, -0.25 },
					{ -3.2, 0.1, -2.8, -0.35, -2.4, -0.45, 3.1, -0.45, 3.35, -0.35 }
				),
				hull("body", { -1.15, 0.6, -0.7, 1.02, -0.2, 1.16, 0.3, 1.08, 1.05, 0.52 }, { -1.15, 0.45, 1.05, 0.45 }), -- bubble
				hull("accent", { -3.45, 1.56, -2.75, 1.5 }, { -3.45, 1.44, -2.75, 1.42 }), -- wing
			},
			panels = {
				hull("shade", { -2.9, -0.05, 0.8, -0.12, 3.25, -0.26 }, { -2.9, -0.24, -2.4, -0.45, 3.1, -0.45, 3.25, -0.36 }),
				add(line("accent", 0.12, { -2.9, 0.3, -1.0, 0.3, 1.0, 0.22, 2.8, 0.06 }), line("shine", 0.05, { -2.6, 0.56, -1.6, 0.62, -1.0, 0.44 })),
				hull("dark", { -1.05, 0.14, 0.7, 0.08 }, { -1.05, -0.12, 0.7, -0.06 }), -- side tunnel
			},
			cabin = { top = { -0.6, 0.94, -0.2, 1.05, 0.25, 0.98, 0.82, 0.6 }, bottom = { -0.6, 0.6, 0.82, 0.56 } },
			driver = -0.05,
			trim = add({
				disc(-1.35, 0.42, 0.34, "light"), -- race number roundel
				bar(-1, -0.36, 1, -0.36, 0.08, "accent"),
				bar(-2.95, 0.02, -3.08, 0.02, 0.16, "dark"), -- exhaust
			}, pair({
				bar(2.5, 0.36, 2.95, 0.04, 0.1, "light"),
				bar(-3.12, 0.4, -3.12, 0.16, 0.12, "tail"),
			}, 0.26)),
			plates = {
				{ c = "top", on = { -0.7, 1.02, -0.2, 1.16, 0.3, 1.08 }, d = 0.6 },
				{ c = "screen", on = { 0.3, 1.08, 1.05, 0.52 }, from = 0.05, to = 0.95, d = 0.74 }, -- windscreen
				{ c = "accent", on = { 1.0, 0.5, 1.5, 0.7, 2.1, 0.7, 2.6, 0.42 }, d = 0.18, lift = 0.03 }, -- stripe
				{ c = "front", on = { 2.6, 0.42, 3.2, -0.05, 3.35, -0.25, 3.35, -0.35, 3.1, -0.45 } }, -- nose
				{ c = "accent", on = { 2.6, 0.42, 3.2, -0.05 }, d = 0.18, lift = 0.035 },
				{ c = "light", on = { 2.6, 0.42, 3.2, -0.05 }, from = 0.1, to = 0.42, z = 0.4, d = 0.24, lift = 0.045 }, -- stacked headlights
				{ c = "light", on = { 2.6, 0.42, 3.2, -0.05 }, from = 0.52, to = 0.7, z = 0.4, d = 0.24, lift = 0.045 },
				{ c = "dark", on = { 2.6, 0.42, 3.2, -0.05, 3.35, -0.25 }, from = 0.62, to = 0.96, z = 0.17, d = 0.2, lift = 0.035 }, -- intakes
			},
		}),
	},
	{
		id = "riptide",
		name = "Bassline",
		rarity = "Legendary",
		price = PRICE.Legendary,
		noBox = true,
		body = { 20, 90, 255 },
		accent = { 90, 255, 230 },
		wheels = GT_WHEELS,
		rim = "disc",
		fade = { 215, 20, 160 },
		solidWheels = true,
		wide = 2.3,
		hub = "accent",
		-- A boombox on wheels: a wall of speakers where the boot was, a carrying handle and an
		-- aerial on top, and the song's levels jumping along the doors.
		shapes = car(GT_WHEELS, {
			under = {
				pair(line("dark", 0.13, { -2.95, 2.0, -2.82, 2.42, -1.2, 2.42, -1.02, 2.0 }), 0.1, 0.55), -- handle
				slim(line("accent", 0.17, { -2.6, 2.42, -1.42, 2.42 }), 0.62), -- its grip
				onSide(1, line("light", 0.045, { -1.15, 2.05, -2.95, 3.05 }), 0.04, 0.8), -- aerial
				onSide(1, { disc(-2.98, 3.07, 0.15, "accent") }, 0.1, 0.8),
			},
			hull = {
				hull(
					"body",
					{ -3.1, 0.7, -2.6, 0.8, -1.2, 0.95, -0.7, 1.34, -0.1, 1.4, 0.35, 1.28, 1.0, 0.84, 1.7, 0.8, 2.4, 0.7, 2.85, 0.46, 3.05, 0.12 },
					{ -3.1, 0.0, -2.9, -0.36, -2.6, -0.42, 2.8, -0.42, 3.05, -0.2 }
				),
				hull("shade", { -3.3, 1.94, -3.2, 2.06, -0.85, 2.06, -0.75, 1.94 }, { -3.3, 0.72, -3.2, 0.62, -0.85, 0.62, -0.75, 0.72 }), -- speaker box
				hull("accent", { -3.24, 2.08, -0.81, 2.08 }, { -3.24, 2.0, -0.81, 2.0 }),
			},
			panels = {
				{ disc(-2.62, 1.32, 1.12, "accent"), disc(-1.43, 1.32, 1.12, "accent") }, -- speakers: rim,
				{ disc(-2.62, 1.32, 0.98, "dark"), disc(-1.43, 1.32, 0.98, "dark") }, -- cone,
				{ disc(-2.62, 1.32, 0.62, "shine"), disc(-1.43, 1.32, 0.62, "shine") },
				{ disc(-2.62, 1.32, 0.5, "dark"), disc(-1.43, 1.32, 0.5, "dark") },
				{ disc(-2.62, 1.32, 0.26, "accent"), disc(-1.43, 1.32, 0.26, "accent") }, -- and cap
			},
			cabinWidth = 0.9,
			cabin = {
				top = { -0.68, 1.12, -0.5, 1.23, -0.1, 1.27, 0.28, 1.17, 0.82, 0.84 },
				bottom = { -0.68, 0.84, 0.82, 0.78 },
			},
			driver = 0.02,
			trim = add({
				-- Levels: a row of bars, some louder than others.
				bar(-0.88, -0.14, -0.88, 0.12, 0.1, "accent"),
				bar(-0.7, -0.14, -0.7, 0.34, 0.1, "accent"),
				bar(-0.52, -0.14, -0.52, 0.56, 0.1, "accent"),
				bar(-0.34, -0.14, -0.34, 0.38, 0.1, "accent"),
				bar(-0.16, -0.14, -0.16, 0.2, 0.1, "accent"),
				bar(0.02, -0.14, 0.02, 0.44, 0.1, "accent"),
				bar(0.2, -0.14, 0.2, 0.62, 0.1, "accent"),
				bar(0.38, -0.14, 0.38, 0.42, 0.1, "accent"),
				bar(0.56, -0.14, 0.56, 0.24, 0.1, "accent"),
				bar(0.74, -0.14, 0.74, 0.34, 0.1, "accent"),
				bar(0.92, -0.14, 0.92, 0.08, 0.1, "accent"),
				bar(-1, -0.33, 1, -0.33, 0.08, "accent"), -- glow strip
			}, pair({
				bar(2.45, 0.54, 2.8, 0.36, 0.08, "light"),
				bar(-3.02, 0.5, -3.02, 0.16, 0.12, "tail"),
			}, 0.26)),
			plates = {
				{ c = "top", on = { -0.7, 1.34, -0.1, 1.4, 0.35, 1.28 } }, -- roof
				{ c = "screen", on = { 0.35, 1.28, 1.0, 0.84 }, from = 0.04, to = 0.96, d = 0.74 }, -- windscreen
				{ c = "top", on = { 1.0, 0.84, 1.7, 0.8, 2.4, 0.7 } }, -- hood
				-- Piano keys down the middle of the hood.
				{ c = "light", on = { 1.0, 0.84, 1.7, 0.8, 2.4, 0.7 }, from = 0.12, to = 0.92, d = 0.3, lift = 0.035 },
				{ c = "dark", on = { 1.0, 0.84, 1.7, 0.8, 2.4, 0.7 }, from = 0.2, to = 0.27, d = 0.2, lift = 0.05 },
				{ c = "dark", on = { 1.0, 0.84, 1.7, 0.8, 2.4, 0.7 }, from = 0.35, to = 0.42, d = 0.2, lift = 0.05 },
				{ c = "dark", on = { 1.0, 0.84, 1.7, 0.8, 2.4, 0.7 }, from = 0.58, to = 0.65, d = 0.2, lift = 0.05 },
				{ c = "dark", on = { 1.0, 0.84, 1.7, 0.8, 2.4, 0.7 }, from = 0.73, to = 0.8, d = 0.2, lift = 0.05 },
				{ c = "front", on = { 2.4, 0.7, 2.85, 0.46, 3.05, 0.12, 3.05, -0.2, 2.8, -0.42 } }, -- nose
				{ c = "light", on = { 2.4, 0.7, 2.85, 0.46, 3.05, 0.12 }, from = 0.2, to = 0.56, z = 0.36, d = 0.26, lift = 0.05 }, -- headlights
				{ c = "dark", on = { 2.85, 0.46, 3.05, 0.12, 3.05, -0.2, 2.8, -0.42 }, from = 0.22, to = 0.85, d = 0.8, lift = 0.035 }, -- a grille with levels of its own
				{ c = "accent", on = { 3.05, 0.12, 3.05, -0.2, 2.8, -0.42 }, from = 0.1, to = 0.75, d = 0.07, lift = 0.05 },
				{ c = "accent", on = { 3.05, 0.12, 3.05, -0.2, 2.8, -0.42 }, from = 0.35, to = 0.75, z = 0.14, d = 0.07, lift = 0.05 },
				{ c = "accent", on = { 3.05, 0.12, 3.05, -0.2, 2.8, -0.42 }, from = 0.2, to = 0.75, z = 0.28, d = 0.07, lift = 0.05 },
			},
		}),
	},
	{
		id = "cinder",
		name = "Cinder Rally",
		rarity = "Legendary",
		price = PRICE.Legendary,
		noBox = true,
		body = { 255, 95, 15 },
		accent = { 235, 235, 235 },
		wheels = SHADOW_WHEELS,
		rim = "split",
		fade = { 190, 15, 45 },
		solidWheels = true,
		wide = 2.4,
		hub = "accent",
		-- A rally monster: a boxy hatch with swollen arches, a roof scoop, a two-storey wing
		-- and a rack of night lamps on the nose.
		shapes = car(SHADOW_WHEELS, {
			under = {
				pair({ bar(-2.35, 0.9, -2.75, 1.75, 0.12, "dark"), bar(-1.95, 1.2, -2.35, 1.75, 0.12, "dark") }, 0.08),
				hull("accent", { -3.05, 1.92, -2.0, 1.82 }, { -3.05, 1.78, -2.0, 1.72 }), -- top wing
				hull("accent", { -2.95, 1.44, -2.3, 1.38 }, { -2.95, 1.34, -2.3, 1.3 }), -- lower wing
			},
			hull = {
				hull(
					"body",
					{ -2.75, 0.75, -2.6, 0.95, -1.3, 0.98, 1.0, 0.86, 2.5, 0.66, 2.75, 0.42 },
					{ -2.75, -0.1, -2.6, -0.4, 2.6, -0.4, 2.75, -0.2 }
				),
				hull("body", { -2.4, 0.95, -1.95, 1.5, -1.6, 1.56, -0.1, 1.56, 0.2, 1.48, 1.0, 0.86 }, { -2.4, 0.8, 1.0, 0.8 }), -- cabin
				hull("body", { -0.75, 1.55, -0.3, 1.78, -0.1, 1.76, 0.0, 1.55 }, { -0.75, 1.5, 0.0, 1.5 }), -- roof scoop
			},
			panels = {
				hull("shade", { -2.65, -0.1, 2.68, -0.14 }, { -2.65, -0.34, -2.6, -0.4, 2.6, -0.4, 2.68, -0.28 }),
				add(
					hull("accent", { -2.7, 0.7, -0.6, 0.42, 0.6, 0.12 }, { -2.7, 0.42, -0.6, 0.16, 0.6, 0.08 }), -- slash
					line("shine", 0.06, { 1.0, 0.72, 2.4, 0.54 })
				),
				-- Box arches.
				pair(add(arc("shade", 0.16, -1.9, -0.15, 1.0, 12, 168, 6), arc("shade", 0.16, 1.9, -0.15, 1.0, 12, 168, 6)), 0.12),
			},
			cabinWidth = 0.92,
			cabin = { top = { -2.0, 1.32, -1.8, 1.42, -0.15, 1.42, 0.1, 1.36, 0.68, 0.94 }, bottom = { -2.0, 0.98, 0.68, 0.92 } },
			driver = -0.35,
			trim = add({
				bar(-0.95, 0.95, -0.95, 1.45, 0.12, "body"), -- pillar
				bar(-0.95, 0.75, -0.95, -0.05, 0.04, "shade"), -- door
				bar(0.45, 0.8, 0.45, -0.05, 0.04, "shade"),
				disc(-0.25, 0.42, 0.42, "light"), -- number plate
				bar(-2.68, -0.2, -2.86, -0.2, 0.15, "tail"), -- spitting exhaust
			}, pair({
				box(2.64, 0.4, 0.14, 0.24, "light"),
				box(-2.7, 0.55, 0.1, 0.28, "tail"),
			}, 0.26)),
			plates = {
				{ c = "top", on = { -1.6, 1.56, -0.1, 1.56, 0.2, 1.48 } }, -- roof
				{ c = "dark", on = { -0.1, 1.76, 0.0, 1.55 }, from = 0.1, to = 0.85, d = 0.4, lift = 0.03 }, -- scoop mouth
				{ c = "screen", on = { 0.2, 1.48, 1.0, 0.86 }, from = 0.06, to = 0.94, d = 0.78 }, -- windscreen
				{ c = "top", on = { 1.0, 0.86, 2.5, 0.66 } }, -- hood
				{ c = "dark", on = { 1.0, 0.86, 2.5, 0.66 }, from = 0.3, to = 0.7, z = 0.18, d = 0.16, lift = 0.035 }, -- vents
				{ c = "front", on = { 2.5, 0.66, 2.75, 0.42, 2.75, -0.2, 2.6, -0.4 } }, -- nose
				{ c = "dark", on = { 2.75, 0.42, 2.75, -0.2 }, from = 0.05, to = 0.45, d = 0.86, lift = 0.03 }, -- grille
				{ c = "light", on = { 2.75, 0.42, 2.75, -0.2 }, from = 0.08, to = 0.42, z = 0.42, d = 0.2, lift = 0.05 }, -- headlights
				{ c = "light", on = { 2.75, 0.62, 2.75, 0.3 }, z = 0.09, d = 0.13, lift = 0.09 }, -- night lamps
				{ c = "light", on = { 2.75, 0.62, 2.75, 0.3 }, z = 0.25, d = 0.13, lift = 0.09 },
				{ c = "accent", on = { 2.75, -0.05, 2.75, -0.2, 2.6, -0.4 }, d = 0.9, lift = 0.05 }, -- bumper
			},
		}),
	},
	{
		id = "dunebaron",
		name = "Dune Baron",
		rarity = "Legendary",
		price = PRICE.Legendary,
		noBox = true,
		body = { 215, 165, 95 },
		accent = { 40, 200, 170 },
		wheels = DUNE_WHEELS,
		rim = "steel",
		fade = { 160, 70, 60 },
		solidWheels = true,
		wide = 2.4,
		hub = "accent",
		-- A desert raider on tall tyres: long suspension arms, a cage over the back, two spare
		-- wheels and a lamp bar on the roof.
		shapes = car(DUNE_WHEELS, {
			noArches = true,
			under = {
				pair(line("dark", 0.14, { -2.1, 0.2, -1.2, 0.75, 1.1, 0.7, 2.1, 0.2 }), 0.12), -- arms
				pair(line("accent", 0.13, { -2.1, 0.25, -1.75, 1.35 }), 0.1), -- shocks
				pair(line("accent", 0.13, { 2.1, 0.25, 1.75, 1.15 }), 0.1),
			},
			hull = {
				hull(
					"body",
					{ -2.7, 1.3, -2.5, 1.5, -1.0, 1.52, 1.0, 1.42, 2.2, 1.2, 2.75, 0.85 },
					{ -2.7, 1.1, -1.3, 0.35, 1.3, 0.3, 2.5, 0.65, 2.75, 0.75 }
				),
				hull("body", { -1.1, 1.5, -0.8, 2.2, -0.55, 2.28, 0.3, 2.24, 1.1, 1.42 }, { -1.1, 1.4, 1.1, 1.35 }), -- cabin
				pair(line("accent", 0.11, { -2.5, 1.5, -1.9, 2.1, -0.8, 2.2 }), 0.09), -- cage
				pair(line("accent", 0.09, { -1.9, 2.1, -1.5, 1.5 }), 0.09),
			},
			panels = {
				hull("shade", { -1.7, 0.72, -1.2, 0.62, 1.2, 0.56, 1.9, 0.62 }, { -1.7, 0.57, -1.3, 0.35, 1.3, 0.3, 1.9, 0.48 }),
				add(line("accent", 0.12, { -2.4, 1.25, -0.9, 1.05, 0.9, 1.02, 2.3, 0.98 }), line("shine", 0.06, { -2.3, 1.4, -1.0, 1.42, 1.0, 1.32 })),
				{ disc(-1.95, 1.72, 0.92, "dark"), disc(-1.95, 1.72, 0.42, "accent") }, -- spare wheel
			},
			cabin = { top = { -0.85, 1.95, -0.55, 2.13, 0.22, 2.1, 0.8, 1.52 }, bottom = { -0.85, 1.54, 0.8, 1.48 } },
			driver = -0.1,
			trim = add({
				bar(-0.35, 1.5, -0.4, 2.12, 0.1, "body"), -- pillar
				bar(-0.55, 0.78, -0.55, 0.45, 0.05, "dark"), -- vents
				bar(-0.35, 0.78, -0.35, 0.45, 0.05, "dark"),
				bar(-0.15, 0.78, -0.15, 0.45, 0.05, "dark"),
				bar(-0.4, 2.4, 0.2, 2.38, 0.1, "dark"), -- lamp rail
			}, pair({
				box(2.52, 0.95, 0.16, 0.2, "light"),
				box(-2.6, 1.28, 0.1, 0.2, "tail"),
			}, 0.26)),
			plates = {
				{ c = "top", on = { -0.55, 2.28, 0.3, 2.24 } }, -- roof
				{ c = "light", on = { 0.26, 2.3, 0.26, 2.5 }, z = 0.1, d = 0.14, lift = 0.05 }, -- roof lamps
				{ c = "light", on = { 0.26, 2.3, 0.26, 2.5 }, z = 0.3, d = 0.14, lift = 0.05 },
				{ c = "screen", on = { 0.3, 2.24, 1.1, 1.42 }, from = 0.06, to = 0.94, d = 0.76 }, -- windscreen
				{ c = "top", on = { 1.0, 1.42, 2.2, 1.2 }, from = 0.1 }, -- hood
				{ c = "accent", on = { 1.0, 1.42, 2.2, 1.2, 2.75, 0.85 }, from = 0.1, d = 0.2, lift = 0.035 },
				{ c = "front", on = { 2.2, 1.2, 2.75, 0.85, 2.75, 0.75, 2.5, 0.65 } }, -- nose
				{ c = "light", on = { 2.2, 1.2, 2.75, 0.85 }, from = 0.35, to = 0.8, z = 0.38, d = 0.22, lift = 0.05 }, -- headlights
				{ c = "dark", on = { 2.75, 0.85, 2.75, 0.75, 2.5, 0.65, 1.9, 0.48 }, from = 0.1, d = 0.6, lift = 0.04 }, -- skid plate
			},
		}),
	},
	{
		id = "regent",
		name = "Violet Regent",
		rarity = "Legendary",
		price = PRICE.Legendary,
		noBox = true,
		body = { 125, 40, 215 },
		accent = { 255, 205, 95 },
		wheels = REGENT_WHEELS,
		rim = "mesh",
		fade = { 50, 20, 130 },
		solidWheels = true,
		wide = 2.4,
		hub = "accent",
		-- A stately grand coupe: an endless hood, gold chevrons across the nose, side pipes and a boat tail.
		shapes = car(REGENT_WHEELS, {
			hull = {
				hull(
					"body",
					{ -3.3, 0.3, -2.9, 0.62, -2.2, 0.86, -1.4, 0.94, 0.4, 0.94, 2.3, 0.86, 2.85, 0.74, 3.0, 0.5 },
					{ -3.3, 0.18, -2.95, -0.2, -2.6, -0.4, 2.8, -0.4, 3.0, -0.2 }
				),
				hull("body", { -2.3, 0.84, -1.8, 1.24, -1.3, 1.44, -0.7, 1.46, -0.3, 1.38, 0.3, 0.92 }, { -2.3, 0.75, 0.3, 0.75 }), -- low cabin set far back
			},
			panels = {
				hull("shade", { -2.9, 0.0, 0, -0.06, 2.95, -0.04 }, { -2.9, -0.24, -2.6, -0.4, 2.8, -0.4, 2.95, -0.25 }),
				-- A sweeping two-tone line over the front wheel and down the door.
				line("accent", 0.09, { 2.85, 0.42, 2.4, 0.66, 1.8, 0.7, 1.2, 0.56, 0.4, 0.22, -0.4, 0.1, -1.0, 0.22, -1.5, 0.6, -2.2, 0.66, -2.95, 0.42 }),
			},
			cabin = { top = { -1.75, 1.08, -1.28, 1.29, -0.72, 1.32, -0.35, 1.25, 0.06, 0.95 }, bottom = { -1.75, 0.96, 0.06, 0.94 } },
			driver = -0.62,
			trim = add({
				bar(-1.12, 0.95, -1.2, 1.33, 0.09, "body"), -- pillar
				bar(-1.7, 0.86, 0.3, 0.86, 0.05, "accent"), -- window line
				bar(-1.0, -0.24, 1.0, -0.24, 0.13, "accent"), -- side pipe
				bar(0.5, 0.72, 0.5, 0.5, 0.05, "dark"), -- hood louvres
				bar(0.7, 0.74, 0.7, 0.54, 0.05, "dark"),
				bar(0.9, 0.76, 0.9, 0.6, 0.05, "dark"),
			}, pair({
				disc(2.72, 0.5, 0.26, "light"),
				bar(-3.15, 0.36, -2.95, 0.52, 0.1, "tail"),
			}, 0.26)),
			plates = {
				{ c = "top", on = { -1.3, 1.44, -0.7, 1.46, -0.3, 1.38 } }, -- roof
				{ c = "screen", on = { -0.3, 1.38, 0.3, 0.92 }, from = 0.05, to = 0.95, d = 0.76 }, -- windscreen
				{ c = "top", on = { 0.4, 0.94, 2.3, 0.86, 2.85, 0.74 }, d = 0.6 }, -- hood
				{ c = "accent", on = { 0.4, 0.94, 2.3, 0.86, 2.85, 0.74 }, d = 0.05, lift = 0.05 }, -- hood spear
				{ c = "front", on = { 2.85, 0.74, 3.0, 0.5, 3.0, -0.2, 2.8, -0.4 } }, -- nose
				{ c = "dark", on = { 3.0, 0.46, 3.0, -0.08 }, d = 0.5, lift = 0.035 }, -- low, wide mouth
				{ c = "accent", on = { 3.0, 0.46, 3.0, 0.38 }, d = 0.5, lift = 0.055 }, -- gold bars, each narrower than the last
				{ c = "accent", on = { 3.0, 0.26, 3.0, 0.18 }, d = 0.36, lift = 0.055 },
				{ c = "accent", on = { 3.0, 0.06, 3.0, -0.02 }, d = 0.2, lift = 0.055 },
				{ c = "light", on = { 3.0, 0.52, 3.0, 0.2 }, z = 0.36, d = 0.2, lift = 0.05 }, -- headlights
				{ c = "accent", on = { 3.0, -0.18, 2.8, -0.4 }, from = 0.05, to = 0.5, d = 0.92, lift = 0.05 }, -- bumper
			},
		}),
	},
	{
		id = "moonliner",
		name = "Moonliner",
		rarity = "Legendary",
		price = PRICE.Legendary,
		noBox = true,
		body = { 165, 180, 200 },
		accent = { 130, 110, 255 },
		wheels = GT_WHEELS,
		rim = "disc",
		fade = { 80, 60, 190 },
		solidWheels = true,
		wide = 2.4,
		hub = "accent",
		-- An airship that came down to the road: a silver envelope with glowing seams, fins and a
		-- propeller at the tail, and the car for a gondola hanging underneath.
		shapes = car(GT_WHEELS, {
			under = {
				pair(line("dark", 0.08, { -1.9, 0.7, -1.55, 1.3 }), 0.06, 0.6), -- struts
				pair(line("dark", 0.08, { 1.5, 0.7, 1.15, 1.3 }), 0.06, 0.6),
				slim(hull("accent", { -3.95, 3.2, -3.4, 3.12, -2.4, 2.3 }, { -3.95, 1.95, -3.5, 1.9, -2.4, 1.9 }), 0.05), -- top fin
				slim(hull("accent", { -3.95, 1.75, -3.5, 1.8, -2.5, 1.8 }, { -3.95, 0.72, -3.4, 0.8, -2.5, 1.4 }), 0.05), -- under it
				hull("accent", { -3.9, 1.9, -3.4, 1.92, -2.4, 1.94 }, { -3.9, 1.82, -3.4, 1.8, -2.4, 1.78 }), -- fins either side
				slim({ bar(-4.12, 1.86, -3.8, 1.86, 0.12, "dark") }, 0.05),
				slim({ bar(-4.14, 1.86, -4.2, 2.62, 0.11, "light"), bar(-4.14, 1.86, -4.08, 1.1, 0.11, "light") }, 0.05), -- propeller
			},
			hull = {
				hull(
					"body",
					{ -3.0, 0.2, -2.6, 0.56, -1.8, 0.74, -1.3, 0.9, 0.9, 0.9, 1.4, 0.74, 2.2, 0.68, 2.7, 0.42, 2.95, 0.05 },
					{ -3.0, 0.0, -2.7, -0.42, 2.7, -0.42, 2.95, -0.15 }
				),
				slim(airship(), 0.72),
				slim(add(add(rib(0.36), rib(0.52)), add(rib(0.7), rib(0.86))), 0.74),
			},
			panels = {
				hull("shade", { -2.85, -0.12, 0, -0.16, 2.88, -0.1 }, { -2.85, -0.3, -2.7, -0.42, 2.7, -0.42, 2.88, -0.24 }),
				line("accent", 0.07, { -2.75, 0.34, -1.2, 0.36, 1.2, 0.36, 2.6, 0.3 }),
			},
			cabinWidth = 1,
			cabin = { top = { -1.2, 0.78, 0.85, 0.78 }, bottom = { -1.25, 0.42, 0.98, 0.42 } },
			driver = 0.1,
			trim = add({
				bar(-0.6, 0.42, -0.6, 0.8, 0.08, "body"), -- pillars
				bar(-0.95, -0.33, 0.95, -0.33, 0.07, "accent"),
			}, pair({
				disc(2.5, 0.36, 0.26, "light"),
				bar(-2.86, 0.1, -2.7, 0.28, 0.1, "tail"),
			}, 0.26)),
			plates = {
				{ c = "screen", on = { 0.9, 0.9, 1.4, 0.74 }, from = 0.06, to = 0.96, d = 0.76 }, -- windscreen
				{ c = "front", on = { 2.2, 0.68, 2.7, 0.42, 2.95, 0.05, 2.95, -0.15, 2.7, -0.42 } }, -- nose
				{ c = "accent", on = { 1.4, 0.74, 2.2, 0.68, 2.7, 0.42, 2.95, 0.05 }, d = 0.08, lift = 0.05 },
				{ c = "light", on = { 2.2, 0.68, 2.7, 0.42, 2.95, 0.05 }, from = 0.3, to = 0.7, z = 0.32, d = 0.22, lift = 0.05 }, -- headlights
				{ c = "dark", on = { 2.95, 0.05, 2.95, -0.15, 2.7, -0.42 }, from = 0.05, to = 0.85, d = 0.6, lift = 0.035 },
			},
		}),
	},
	{
		id = "absolutezero",
		name = "Absolute Zero",
		rarity = "Legendary",
		price = PRICE.Legendary,
		noBox = true,
		body = { 98, 170, 230 },
		accent = { 90, 245, 255 },
		wheels = ZERO_WHEELS,
		rim = "snow",
		fade = { 20, 62, 160 },
		ice = true,
		solidWheels = true,
		wide = 2.4,
		hub = "accent",
		-- A car cut out of one block of ice: no curve anywhere, only facets, with crystals still
		-- growing out of its back. This is the blocky version; shared/IceBody has the real one.
		shapes = car(ZERO_WHEELS, {
			under = {
				slim(hull("accent", { -3.35, 2.75, -2.95, 2.62, -1.2, 1.1 }, { -3.35, 2.71, -3.1, 2.24, -1.7, 0.8, -1.2, 0.8 }), 0.34), -- the great crystal
				slim(hull("shine", { -2.3, 2.42, -2.05, 2.36, -0.9, 1.1 }, { -2.3, 2.38, -2.24, 2.02, -1.3, 0.9, -0.9, 0.9 }), 0.3),
				pair(hull("shine", { -3.7, 1.95, -3.25, 1.98, -1.7, 0.9 }, { -3.7, 1.91, -3.35, 1.56, -2.1, 0.6, -1.7, 0.6 }), 0.24, 0.6),
				pair(hull("body", { -3.85, 1.36, -3.4, 1.4, -2, 0.8 }, { -3.85, 1.32, -3.45, 1.02, -2.2, 0.4, -2, 0.4 }), 0.2, 0.35),
			},
			hull = {
				hull(
					"body",
					{ -3.12, 0.22, -3.05, 0.66, -2.8, 0.88, -2.05, 1.18, -1.05, 1.48, -0.3, 1.58, 0.2, 1.46, 1.3, 0.97, 2.3, 0.77, 3.2, 0.12, 3.62, -0.2 },
					{ -3.12, 0.18, -2.55, -0.4, -0.1, -0.45, 2.45, -0.42, 3.05, -0.36, 3.62, -0.24 }
				),
			},
			panels = {
				-- Facets, dark ones and pale ones.
				{
					tri(-3.0, 0.1, -1.15, 0.6, "tr", "shade"),
					tri(-1.15, -0.4, -0.1, 0.06, "bl", "shade"),
					tri(-0.1, -0.42, 1.12, 0.08, "br", "shade"),
					tri(0.75, 0.0, 2.55, 0.52, "bl", "shade"),
					tri(2.45, -0.36, 3.3, -0.1, "bl", "shade"),
				},
				{
					tri(-2.3, 0.72, -1.35, 0.94, "br", "shine"),
					tri(-1.15, 0.52, -0.2, 0.78, "tl", "shine"),
					tri(-0.2, 0.5, 0.7, 0.76, "tr", "shine"),
					tri(0.75, 0.54, 1.9, 0.76, "tl", "shine"),
					tri(2.0, 0.1, 2.85, 0.5, "tl", "shine"),
				},
				line("accent", 0.1, { -1.02, 0.44, -0.62, 0.2, -0.34, 0.34, 0.05, 0.02, 0.32, 0.2, 0.72, 0.04, 1.04, 0.3 }), -- light in a crack
			},
			cabin = { top = { -1.35, 0.94, -1.05, 1.36, -0.35, 1.44, 0.12, 1.34, 1.1, 0.88 }, bottom = { -1.35, 0.9, -0.35, 0.84, 1.1, 0.82 } },
			driver = -0.3,
			trim = add({
				tri(-0.6, -0.72, -0.35, -0.42, "tr", "shine"), -- icicles
				tri(0.05, -0.62, 0.25, -0.42, "tr", "shine"),
				tri(0.5, -0.68, 0.72, -0.42, "tr", "shine"),
			}, pair({
				bar(2.5, 0.54, 3.05, 0.2, 0.09, "light"),
				bar(-3.08, 0.6, -3.06, 0.36, 0.12, "accent"),
			}, 0.26)),
			plates = {
				{ c = "screen", on = { 0.2, 1.46, 1.3, 0.97 }, from = 0.04, to = 0.97, d = 0.74 }, -- windscreen
				{ c = "top", on = { 1.3, 0.97, 2.3, 0.77 }, z = 0.24, d = 0.4 }, -- a bonnet of two facets
				{ c = "shine", on = { 1.3, 0.97, 2.3, 0.77, 3.2, 0.12 }, d = 0.08, lift = 0.035 }, -- and the edge between them
				{ c = "front", on = { 2.3, 0.77, 3.2, 0.12, 3.62, -0.2, 3.05, -0.36 } }, -- nose
				{ c = "light", on = { 2.3, 0.77, 3.2, 0.12 }, from = 0.25, to = 0.8, z = 0.36, d = 0.16, lift = 0.045 }, -- eyes
			},
		}),
	},
	{
		id = "sakura",
		name = "Sakura Drift",
		rarity = "Legendary",
		price = PRICE.Legendary,
		body = { 240, 92, 148 },
		accent = { 255, 214, 226 },
		wheels = SAKURA_WHEELS,
		rim = "star",
		fade = { 92, 26, 124 },
		solidWheels = true,
		wide = 2.45,
		hub = "accent",
		-- A street drifter with bolted-on hips, a black bonnet and a wing as wide as the car,
		-- with blossoms blowing down its doors.
		shapes = car(SAKURA_WHEELS, {
			under = {
				hull("dark", { -3.1, 0.02, -2.6, 0.02 }, { -3.1, -0.1, -2.6, -0.42 }), -- diffuser
				hull("dark", { 2.5, -0.24, 3.22, -0.3 }, { 2.5, -0.44, 3.22, -0.38 }), -- splitter
			},
			hull = {
				hull(
					"body",
					{ -3.05, 0.6, -2.9, 0.86, -2.3, 0.92, -1.55, 0.98, -1.0, 1.28, -0.4, 1.36, 0.15, 1.3, 0.95, 0.88, 1.7, 0.84, 2.4, 0.74, 2.9, 0.5, 3.08, 0.14 },
					{ -3.05, 0.2, -2.75, -0.34, -1, -0.42, 2.85, -0.42, 3.08, -0.18 }
				),
				hull("body", { -3.4, 1.72, -3.2, 1.78, -2.35, 1.66 }, { -3.4, 1.66, -3.2, 1.68, -2.35, 1.6 }), -- wing
				pair(hull("accent", { -3.5, 1.96, -2.9, 1.9, -2.25, 1.74 }, { -3.5, 1.52, -2.9, 1.46, -2.25, 1.5 }), 0.03, 1.02), -- its end plates
				pair({ bar(-2.95, 1.66, -2.55, 0.9, 0.09, "dark"), bar(-2.55, 1.64, -2.3, 0.9, 0.07, "dark") }, 0.06, 0.5), -- struts
			},
			panels = {
				hull("dark", { -1.1, -0.2, 1.12, -0.2 }, { -1.1, -0.42, 1.12, -0.42 }), -- side skirt
				hull("shade", { -1.25, 0.62, -0.75, 0.52, -0.45, 0.4 }, { -1.25, 0.12, -0.75, 0.2, -0.45, 0.36 }), -- side intake
			},
			cabin = {
				top = { -1.5, 0.96, -0.98, 1.16, -0.4, 1.24, 0.1, 1.18, 0.7, 0.86 },
				bottom = { -1.5, 0.84, -0.5, 0.8, 0.7, 0.8 },
			},
			driver = -0.12,
			trim = add({
				bar(-0.72, 0.82, -0.85, 1.2, 0.08, "body"), -- pillar
				bar(-1, -0.3, 1.02, -0.3, 0.05, "accent"), -- glow strip
				bar(-3.02, -0.18, -2.75, -0.16, 0.16, "accent"), -- one fat exhaust
				bar(0.98, 0.52, 0.72, 0.46, 0.05, "dark"), -- vents behind the front wheel
				bar(0.96, 0.4, 0.72, 0.34, 0.05, "dark"),
				bar(0.94, 0.28, 0.74, 0.22, 0.05, "dark"),
			}, pair({
				bar(2.5, 0.62, 2.86, 0.44, 0.09, "light"),
				bar(-3.02, 0.62, -2.96, 0.42, 0.12, "tail"),
			}, 0.26)),
			badge = {
				add(blossom("accent", "tail", 0.12, 0.3, 0.3, 0), blossom("accent", "tail", -0.42, 0.06, 0.18, 30)),
				{ -- loose petals
					bar(-0.3, 0.56, -0.22, 0.58, 0.07, "accent"),
					bar(-0.82, 0.02, -0.74, -0.02, 0.07, "accent"),
					bar(-0.98, 0.3, -0.92, 0.35, 0.06, "accent"),
					bar(0.42, 0.02, 0.48, -0.03, 0.07, "accent"),
				},
			},
			plates = {
				{ c = "top", on = { -1.0, 1.28, -0.4, 1.36, 0.15, 1.3 }, d = 0.7 }, -- roof
				{ c = "screen", on = { 0.15, 1.3, 0.95, 0.88 }, from = 0.04, to = 0.96, d = 0.76 }, -- windscreen
				{ c = "screen", on = { -1.55, 0.98, -1.0, 1.28 }, from = 0.08, to = 0.95, d = 0.66 }, -- back window
				{ c = "dark", on = { 0.95, 0.88, 1.7, 0.84, 2.4, 0.74 }, from = 0.12, to = 0.94, d = 0.5, lift = 0.05 }, -- black bonnet with ribs
				{ c = "accent", on = { 2.4, 0.74, 2.9, 0.5, 3.08, 0.14 }, from = 0.42, to = 0.5, d = 0.3, lift = 0.05 },
				{ c = "front", on = { 2.4, 0.74, 2.9, 0.5, 3.08, 0.14, 3.08, -0.18, 2.85, -0.42 } }, -- nose
				{ c = "light", on = { 2.4, 0.74, 2.9, 0.5, 3.08, 0.14 }, from = 0.12, to = 0.56, z = 0.36, d = 0.24, lift = 0.05 }, -- headlights
				{ c = "dark", on = { 3.08, 0.14, 3.08, -0.18, 2.85, -0.42 }, from = 0.06, to = 0.86, d = 0.62, lift = 0.04 }, -- mouth
				{ c = "accent", on = { 3.08, 0.14, 3.08, -0.18, 2.85, -0.42 }, from = 0.2, to = 0.6, z = 0.41, d = 0.09, lift = 0.05 }, -- fangs of light
				{ c = "tail", on = { -3.05, 0.6, -2.9, 0.86 }, from = 0.2, to = 0.7, d = 0.84, lift = 0.05 }, -- light across the tail
			},
		}),
	},
	{
		id = "apogee",
		name = "Apogee",
		rarity = "Legendary",
		price = PRICE.Legendary,
		noBox = true,
		body = { 40, 54, 158 },
		accent = { 150, 225, 255 },
		wheels = APOGEE_WHEELS,
		rim = "orbit",
		fade = { 112, 26, 140 },
		solidWheels = true,
		wide = 2.4,
		hub = "accent",
		-- A starship for the road: one smooth shell with a canopy from bonnet to tail, a slot in
		-- its side that you can see the stars through, and a hoop over the tail with a little
		-- ringed planet hanging in the middle of it.
		shapes = car(APOGEE_WHEELS, {
			under = {
				slim(hoop("body", -2.62, 1.38, 0.72, 0.4, 0.09, 28), 0.26),
			},
			hull = {
				hull(
					"body",
					{ -3.3, 0.3, -3.0, 0.62, -2.4, 0.84, -1.6, 1.02, -0.8, 1.2, -0.1, 1.26, 0.6, 1.16, 1.3, 1.0, 2.0, 0.86, 2.6, 0.57, 3.1, 0.14, 3.32, -0.16 },
					{ -3.3, 0.14, -2.85, -0.28, -2.3, -0.42, 2.9, -0.42, 3.32, -0.26 }
				),
			},
			panels = {
				hull("accent", { -1.12, 0.12, -0.5, 0.36, 0.2, 0.42, 0.7, 0.36, 1.12, 0.2 }, { -1.12, 0.1, -0.6, -0.08, 0.1, -0.14, 0.7, -0.04, 1.12, 0.18 }), -- rim of the slot
				hull("dark", { -1.02, 0.12, -0.5, 0.31, 0.2, 0.37, 0.68, 0.31, 1.02, 0.2 }, { -1.02, 0.1, -0.6, -0.03, 0.1, -0.09, 0.68, 0.01, 1.02, 0.18 }),
			},
			cabin = {
				top = { -1.9, 0.82, -0.8, 1.08, -0.1, 1.14, 0.6, 1.02, 1.25, 0.84 },
				bottom = { -1.9, 0.76, -0.4, 0.66, 1.25, 0.74 },
			},
			driver = 0.1,
			trim = add({
				bar(-1, -0.33, 1, -0.33, 0.06, "accent"),
			}, saturn("accent", "light", -2.62, 1.52, 0.2, 0.36, 17)), -- a ringed planet in the hoop
			badge = {
				{ -- a constellation
					bar(-0.66, 0.1, -0.28, 0.2, 0.022, "accent"),
					bar(-0.28, 0.2, 0.08, 0.06, 0.022, "accent"),
					bar(0.08, 0.06, 0.36, 0.24, 0.022, "accent"),
					bar(0.36, 0.24, 0.72, 0.16, 0.022, "accent"),
				},
				{
					disc(-0.66, 0.1, 0.09, "light"),
					disc(-0.28, 0.2, 0.12, "light"),
					disc(0.08, 0.06, 0.08, "light"),
					disc(0.36, 0.24, 0.14, "light"),
					disc(0.72, 0.16, 0.08, "light"),
				},
			},
			plates = {
				{ c = "screen", on = { -1.6, 1.02, -0.8, 1.2, -0.1, 1.26, 0.6, 1.16, 1.3, 1.0, 2.0, 0.86 }, from = 0.04, to = 0.84, d = 0.62 }, -- one pane from bonnet to tail
				{ c = "front", on = { 2.6, 0.57, 3.1, 0.14, 3.32, -0.16, 3.32, -0.26, 2.9, -0.42 } }, -- nose
				{ c = "light", on = { 2.6, 0.57, 3.1, 0.14, 3.32, -0.16 }, from = 0.4, to = 0.48, d = 0.92, lift = 0.05 }, -- a blade of light across it
				{ c = "screen", on = { 2.6, 0.57, 3.1, 0.14, 3.32, -0.16 }, from = 0.5, to = 0.8, d = 0.84, lift = 0.025 }, -- a visor under it
				{ c = "accent", on = { 3.32, -0.16, 3.32, -0.26, 2.9, -0.42 }, from = 0.5, to = 0.62, d = 0.8, lift = 0.05 },
				{ c = "accent", on = { -3.3, 0.3, -3.0, 0.62 }, from = 0.4, to = 0.6, d = 0.92, lift = 0.05 }, -- and one across the tail
				{ c = "dark", on = { -2.85, -0.28, -3.3, 0.14 }, from = 0.12, to = 0.9, d = 0.78, lift = 0.03 }, -- the engine: two long jets
				{ c = "accent", on = { -2.85, -0.28, -3.3, 0.14 }, from = 0.36, to = 0.64, z = 0.22, d = 0.3, lift = 0.05 },
			},
		}),
	},
	{
		id = "thunderhead",
		name = "Thunderhead",
		rarity = "Legendary",
		price = PRICE.Legendary,
		noBox = true,
		body = { 30, 34, 72 },
		accent = { 255, 224, 60 },
		wheels = STORM_WHEELS,
		rim = "bolt",
		fade = { 78, 26, 160 },
		hub = "accent",
		leathers = { rider = { 40, 44, 74 }, suit = { 26, 28, 50 }, visor = { 255, 232, 120 }, pads = { 62, 56, 122 } },
		-- The only legendary on two wheels: a thundercloud somebody struck. Everything is a
		-- jagged splinter: the fork and the swing arm are bolts, so are the tail blades, and
		-- the engine is a ball of lightning held in black claws.
		shapes = add(bike(STORM_WHEELS, 0.5, car(STORM_WHEELS, {
			noArches = true,
			under = {
				sides(lit(bolt("accent", { 1.12, 1.66, 0.13, 1.74, 0.94, 0.2, 1.4, 0.84, 0.16, 2.19, -0.12, 0.1 })), 0.33, 0.1), -- fork
				sides(lit(bolt("accent", { -0.3, 0.2, 0.12, -1.12, 0.0, 0.2, -0.95, 0.4, 0.16, -2.16, -0.01, 0.1 })), 0.42, 0.1), -- swing arm
				-- The tail: bolts thrown out behind, over a black one.
				sides(lit(bolt("accent", { -0.9, 1.3, 0.12, -2.0, 1.66, 0.2, -1.86, 1.96, 0.17, -3.5, 2.72, 0.02 })), 0.2, 0.09),
				slim(bolt("body", { -0.7, 1.32, 0.34, -2.35, 1.5, 0.34, -2.1, 1.84, 0.28, -3.85, 2.08, 0.02 }), 0.26),
				slim(lit(bolt("accent", { -1.5, 1.22, 0.1, -2.35, 1.36, 0.12, -2.25, 1.56, 0.1, -3.3, 1.6, 0.02 })), 0.1),
				lit({ finial(0.12, 0.56, 0.9, "accent") }), -- the engine
			},
			hull = {
				-- Belly, tank and beak: splinters of black cloud.
				shard("body", { -1.0, 0.3, -0.55, -0.34, 0.6, -0.46, 1.08, -0.1, 0.9, 0.18, -0.5, 0.1 }),
				shard("body", { -0.85, 1.32, -0.35, 1.0, 0.8, 0.94, 1.35, 1.2, 0.95, 1.8, 0.4, 1.86, -0.15, 1.56 }),
				slim(shard("body", { 0.7, 1.78, 0.85, 1.12, 1.7, 1.06, 3.05, 0.96, 1.6, 1.62 }), 0.36),
				slim(add(shard("body", { 1.0, 1.2, 1.35, 0.72, 1.75, 1.15 }), shard("body", { 1.0, 1.72, 1.5, 1.6, 0.55, 2.3 })), 0.14), -- barbs: chin and screen
				sides(bolt("body", { 0.62, 1.25, 0.24, 0.86, 0.74, 0.24, 0.62, 0.62, 0.2, 0.8, -0.05, 0.16 }), 0.4, 0.12), -- claws round the engine
				sides(bolt("body", { -0.45, 1.25, 0.24, -0.66, 0.76, 0.24, -0.42, 0.66, 0.2, -0.58, 0.0, 0.16 }), 0.4, 0.12),
			},
			panels = {
				{ bar(-0.95, 1.44, -0.2, 1.48, 0.16, "dark") }, -- seat
			},
			trim = pair({ bar(-2.0, 1.52, -2.16, 1.56, 0.1, "tail") }, 0.08),
			badge = {
				sides(lit(bolt("light", { -0.18, 0.86, 0.04, 0.26, 0.66, 0.13, 0.02, 0.54, 0.13, 0.42, 0.24, 0.03 }, 0.2)), 0.45, 0.05), -- lightning inside the engine
				sides(lit(bolt("accent", { -0.5, 1.2, 0.02, 0.62, 1.62, 0.12, 0.5, 1.26, 0.12, 1.28, 1.44, 0.02 }, 0.3)), 0.31, 0.06), -- struck across the tank
				sides(lit(bolt("accent", { 1.3, 1.16, 0.04, 1.98, 1.32, 0.11, 1.86, 1.12, 0.1, 2.8, 1.04, 0.03 }, 0.2)), 0.21, 0.06), -- the beak
				sides(lit(bolt("accent", { -0.8, 0.14, 0.02, 0.2, 0.0, 0.1, 0.1, -0.2, 0.09, 0.9, -0.14, 0.02 }, 0.3)), 0.31, 0.06), -- and the belly
			},
			plates = {
				{ c = "light", on = { 1.6, 1.62, 3.05, 0.96 }, from = 0.42, to = 0.72, z = 0.085, d = 0.14, lift = 0.03 }, -- slit eyes
			},
		})), rider(-0.6, 1.52, 1.05, 1.86, -0.5, 0.25)),
	},
	{
		id = "medusa",
		name = "Medusa",
		rarity = "Legendary",
		price = PRICE.Legendary,
		noBox = true,
		body = { 16, 44, 92 },
		accent = { 255, 82, 98 },
		wheels = MEDUSA_WHEELS,
		rim = "turbine",
		fade = { 8, 118, 128 },
		solidWheels = true,
		wide = 2.45,
		hub = "accent",
		-- A jellyfish from the deep, swimming along as a car: a glowing bell with a frilled rim
		-- for a roof, long arms streaming back from under it, and a smooth dark body with rows
		-- of little lights. Nothing on it is straight.
		shapes = car(MEDUSA_WHEELS, {
			under = {
				-- Its arms: the thick frilly ones in the middle, thin ones round them.
				slim(arm("accent", { -0.9, 1.36, 0.3, -1.6, 1.5, 0.3, -2.1, 1.42, 0.2, -2.55, 1.5, 0.25, -3.0, 1.68, 0.15, -3.45, 1.7, 0.17, -3.95, 1.58, 0.08, -4.4, 1.66, 0.04 }), 0.24),
				pair(arm("accent", { -0.9, 1.3, 0.24, -1.6, 1.3, 0.24, -2.1, 1.2, 0.15, -2.6, 1.22, 0.2, -3.05, 1.36, 0.11, -3.5, 1.36, 0.13, -3.95, 1.24, 0.06, -4.25, 1.28, 0.03 }), 0.16, 0.42),
				pair(arm("shadeAccent", { -0.8, 1.3, 0.1, -1.6, 1.42, 0.1, -2.2, 1.6, 0.09, -2.8, 1.56, 0.08, -3.4, 1.74, 0.06, -3.9, 1.98, 0.05, -4.3, 1.96, 0.03 }), 0.07, 0.7),
				pair(arm("shadeAccent", { -0.8, 1.24, 0.1, -1.6, 1.14, 0.1, -2.2, 1.12, 0.09, -2.7, 1.0, 0.08, -3.2, 1.06, 0.06, -3.7, 0.94, 0.05, -4.05, 1.0, 0.03 }), 0.07, 0.84),
			},
			hull = {
				grown(hull(
					"body",
					{ -3.2, 0.4, -2.95, 0.68, -2.4, 0.88, -1.75, 0.94, -1.35, 1.06, -0.6, 1.28, 0.1, 1.24, 0.75, 0.96, 1.4, 0.88, 2.0, 0.86, 2.55, 0.72, 2.95, 0.48, 3.18, 0.2, 3.24, -0.02 },
					{ -3.2, 0.22, -2.8, -0.32, -1, -0.42, 2.7, -0.42, 3.1, -0.32, 3.24, -0.14 }
				), 0.24),
				slim(grown(hull(
					"accent",
					{ -1.95, 1.26, -1.75, 1.56, -1.3, 1.84, -0.7, 1.98, -0.1, 1.9, 0.4, 1.64, 0.75, 1.26, 0.85, 0.98 },
					{ -1.95, 1.16, -1.3, 1.16, -0.5, 1.12, 0.3, 1.02, 0.85, 0.9 }
				), nil, { x = -0.55, y = 1.2, long = 1.36, wide = 1.12, tall = 0.86, tilt = 0.1, frills = 16 }), 1),
			},
			panels = {
				hull("shade", { -2.8, -0.04, -1, -0.16, 0.8, -0.14, 3.1, -0.1 }, { -2.8, -0.2, -2.6, -0.4, 2.7, -0.42, 3.1, -0.24 }),
				-- Two of its arms lie along the doors.
				add(
					pair(arm("accent", { -1.12, 0.52, 0.1, -0.85, 0.3, 0.1, -0.45, 0.15, 0.09, 0, 0.17, 0.08, 0.4, 0.31, 0.07, 0.72, 0.42, 0.06, 0.98, 0.36, 0.05, 1.0, 0.18, 0.04, 0.88, 0.14, 0.03 }), 0.06, 1.05),
					pair(arm("accent", { -1.08, 0.3, 0.06, -0.8, 0.1, 0.06, -0.4, -0.02, 0.05, 0.05, 0.02, 0.05, 0.42, 0.13, 0.04, 0.68, 0.18, 0.03 }), 0.05, 1.05)
				),
			},
			cabin = {
				top = { -1.2, 0.98, -0.65, 1.14, 0.05, 1.13, 0.62, 0.95 },
				bottom = { -1.2, 0.76, -0.4, 0.68, 0.62, 0.74 },
			},
			driver = -0.2,
			trim = add({
				bar(-1, -0.32, 1, -0.32, 0.07, "accent"), -- glow strip
				-- Lights along its side, like a fish of the deep has.
				disc(-0.84, -0.1, 0.12, "light"),
				disc(-0.56, -0.17, 0.105, "light"),
				disc(-0.28, -0.2, 0.09, "light"),
				disc(-0.02, -0.18, 0.08, "light"),
				disc(0.22, -0.13, 0.07, "light"),
				disc(0.44, -0.07, 0.06, "light"),
			}, pair({
				bar(-3.12, 0.44, -3.1, 0.28, 0.1, "tail"),
			}, 0.26)),
			badge = {
				-- Eyes, and smaller lights running up from them.
				add(add(
					pair({ finial(2.78, 0.54, 0.3, "light") }, 0.3, 0.72),
					pair({ finial(2.46, 0.72, 0.14, "light") }, 0.14, 0.66)
				), pair({ finial(2.2, 0.79, 0.1, "light") }, 0.1, 0.62)),
			},
			plates = {
				{ c = "screen", on = { 0.1, 1.24, 0.75, 0.96 }, from = 0.04, to = 0.96, d = 0.76 }, -- windscreen
				{ c = "front", on = { 2.55, 0.72, 2.95, 0.48, 3.18, 0.2, 3.24, -0.02, 3.24, -0.14, 3.1, -0.32, 2.7, -0.42 } }, -- nose
				{ c = "accent", on = { 0.95, 0.93, 1.4, 0.88, 2.0, 0.86, 2.55, 0.72, 2.95, 0.48, 3.18, 0.2 }, d = 0.05, lift = 0.04 }, -- veins over the bonnet
				{ c = "accent", on = { 1.2, 0.9, 1.4, 0.88, 2.0, 0.86, 2.55, 0.72 }, to = 0.9, z = 0.2, d = 0.035, lift = 0.04 },
				{ c = "dark", on = { 3.24, -0.02, 3.24, -0.14, 3.1, -0.32, 2.7, -0.42 }, from = 0.05, to = 0.7, d = 0.5, lift = 0.03 }, -- mouth
			},
		}),
	},
	{
		id = "colossus",
		name = "Temple Colossus",
		rarity = "Legendary",
		price = PRICE.Legendary,
		noBox = true,
		body = { 146, 134, 110 },
		accent = { 255, 184, 48 },
		wheels = COLOSSUS_WHEELS,
		rim = "sunstone",
		fade = { 70, 104, 42 }, -- its moss
		solidWheels = true,
		stone = true,
		wide = 2.4,
		hub = "accent",
		-- An old temple that got up and drove off: a giant's stone face for a nose, a pillared
		-- hall with a stepped roof for a cabin, and a broken pyramid behind. shared/StoneBody
		-- builds the smooth one, to the same measures.
		shapes = car(COLOSSUS_WHEELS, {
			hull = {
				hull("body", { -3.28, 0.96, 1.3, 0.92, 2.4, 0.9 }, { -3.28, -0.36, -3.1, -0.42, 2.4, -0.42 }),
				-- The face: chin, lips, nose and brow.
				hull(
					"body",
					{ 1.28, 1.2, 3.0, 1.3, 3.12, 1.16, 3.24, 0.98, 3.34, 0.62, 3.48, 0.36 },
					{ 1.28, 0.8, 1.6, -0.44, 3.0, -0.44, 3.18, -0.3, 3.24, 0.22, 3.48, 0.3 }
				),
				{
					box(2.1, 1.3, 1.36, 0.2, "body"), -- headdress
					box(2.07, 1.47, 0.9, 0.18, "body"),
					box(-0.15, 1.59, 2.3, 0.18, "body"), -- roof
					box(-0.18, 1.76, 1.7, 0.18, "body"),
					box(-0.15, 1.93, 1.04, 0.18, "body"),
					box(-2.27, 1.09, 1.32, 0.24, "body"), -- the steps at the back
					box(-2.06, 1.31, 0.9, 0.22, "body"),
					box(-0.4, 1.2, 2.28, 0.64, "body"), -- the hall
				},
				slim({ disc(-0.15, 2.2, 0.5, "accent") }, 0.2), -- the sun on the roof
			},
			panels = {
				{
					box(0.03, -0.28, 2.0, 0.3, "shade"), -- the courses of the wall
					box(-3.05, -0.2, 0.4, 0.36, "shade"),
					box(-0.8, 0.1, 0.36, 0.42, "shade"),
					box(0.86, 0.1, 0.36, 0.42, "shade"),
					box(-2.27, 1.0, 1.32, 0.05, "shade"),
					box(-0.18, 1.68, 1.7, 0.05, "shade"),
				},
				{
					bar(-1.26, 1.585, 0.94, 1.585, 0.07, "accent"),
					bar(1.34, 1.2, 2.8, 1.2, 0.07, "accent"),
					bar(1.34, 0.92, 2.3, 0.92, 0.05, "accent"),
					disc(0.02, 0.2, 0.84, "shade"),
				},
			},
			cabin = { top = { -1.3, 1.48, 0.54, 1.48 }, bottom = { -1.3, 0.94, 0.54, 0.94 } },
			cabinWidth = 0.8,
			driver = 0.06,
			trim = add({
				bar(-0.62, 0.94, -0.62, 1.5, 0.2, "body"), -- pillar
				bar(0.56, 0.36, 0.72, 0.6, 0.04, "accent"), -- cracks full of light
				bar(0.72, 0.6, 0.92, 0.84, 0.03, "accent"),
				bar(-0.5, 0.04, -0.82, -0.28, 0.04, "accent"),
				disc(2.3, 0.84, 0.36, "accent"), -- ear
			}, pair({
				bar(2.78, 0.71, 3.1, 0.7, 0.14, "light"), -- eyes
				box(-3.26, 0.56, 0.08, 0.14, "tail"),
			}, 0.26)),
			badge = {
				add({ disc(0.02, 0.2, 0.5, "accent") }, {
					bar(0.02, -0.22, 0.02, 0.62, 0.06, "accent"),
					bar(-0.4, 0.2, 0.44, 0.2, 0.06, "accent"),
					bar(-0.28, -0.1, 0.32, 0.5, 0.05, "accent"),
					bar(-0.28, 0.5, 0.32, -0.1, 0.05, "accent"),
				}),
				{ disc(0.02, 0.2, 0.26, "light") },
			},
			plates = {
				{ c = "top", on = { -1.3, 1.68, 1.0, 1.68 }, d = 0.86 }, -- roof
				{ c = "screen", on = { 0.72, 1.5, 1.02, 0.92 }, from = 0.04, to = 0.96, d = 0.74 }, -- windscreen
				{ c = "front", on = { 3.12, 1.16, 3.24, 0.98, 3.34, 0.62 }, d = 0.7 }, -- brow
				{ c = "accent", on = { 3.0, 1.3, 3.12, 1.16 }, d = 0.72, lift = 0.05 },
				{ c = "light", on = { 3.24, 0.98, 3.34, 0.62 }, from = 0.4, to = 0.8, z = 0.3, d = 0.24, lift = 0.05 }, -- eyes
				{ c = "dark", on = { 3.22, 0.12, 3.19, 0.04 }, d = 0.4, lift = 0.05 }, -- mouth
			},
		}),
	},
	-- Mythic (a rare guest in the legendary market, and a very rare loot box prize) -----
	{
		id = "dreadwake",
		name = "Dreadwake",
		rarity = "Mythic",
		price = PRICE.Mythic,
		body = { 36, 34, 44 },
		accent = { 255, 25, 60 },
		spirit = "shark",
		wheels = DREAD_WHEELS,
		rim = "claw",
		fade = { 110, 6, 30 },
		solidWheels = true,
		wide = 2.4,
		hub = "accent",
		-- An original night prowler, shaped like something from the deep sea: a very long
		-- hood, the cab pushed back against a burning jet, one tall fin down the spine,
		-- slashed gills and a jaw full of teeth.
		shapes = car(DREAD_WHEELS, {
			under = {
				slim(hull("shade", { -3.72, 0.98, -2.7, 1.08 }, { -3.72, 0.12, -2.7, 0 }), 0.42), -- jet nozzle
			},
			hull = {
				hull(
					"body",
					{ -3.2, 0.72, -2.95, 1.02, -2.3, 1.16, -1.7, 1.16, -1.35, 1.42, -0.8, 1.48, -0.1, 1.08, 1.2, 0.86, 1.9, 0.9, 2.5, 0.74, 3.2, 0.36, 3.65, -0.02 },
					{ -3.2, 0.3, -2.85, -0.4, 2.8, -0.42, 3.4, -0.36, 3.65, -0.1 }
				),
				-- One shark's fin on the spine: bowed in front, hollow behind.
				slim(
					hull(
						"body",
						{ -2.95, 2.34, -2.7, 2.28, -2.35, 2.1, -2.0, 1.84, -1.65, 1.52, -1.4, 1.3 },
						{ -2.95, 2.3, -2.68, 1.95, -2.55, 1.6, -2.5, 1.1, -1.4, 1.1 }
					),
					0.06
				),
			},
			panels = {
				hull("shade", { -2.95, 0, 0, 0.02, 3.4, -0.14 }, { -2.95, -0.16, -2.85, -0.4, 2.8, -0.42, 3.4, -0.3 }), -- lower armour
				hull("shine", { -2.9, 0.92, -2.3, 1.04, -1.6, 0.98, -0.1, 0.84, 1.2, 0.74, 1.9, 0.79, 2.5, 0.62, 3.2, 0.26 }, { -2.9, 0.86, -2.3, 0.95, -1.6, 0.9, -0.1, 0.77, 1.2, 0.67, 1.9, 0.72, 2.5, 0.55, 3.2, 0.21 }), -- shoulder edge
			},
			cabin = { top = { -1.6, 1.12, -1.3, 1.32, -0.85, 1.36, -0.25, 1.06 }, bottom = { -1.6, 1.0, -0.25, 0.92 } },
			driver = -0.92,
			trim = add(add({
				-- Gills: three slashes, each shorter than the last.
				bar(0.98, 0.56, 0.62, -0.08, 0.1, "accent"),
				bar(0.66, 0.52, 0.36, 0, 0.09, "accent"),
				bar(0.36, 0.48, 0.12, 0.08, 0.08, "accent"),
				bar(-0.95, -0.31, 1.05, -0.31, 0.07, "accent"), -- glow strip
				bar(-0.85, 0.72, 0.02, 0.62, 0.05, "accent"), -- door seam
			}, pair({
				bar(2.62, 0.52, 3.22, 0.24, 0.1, "accent"), -- eyes
				bar(-3.1, 0.7, -2.94, 0.42, 0.11, "tail"),
			}, 0.26)), add(slim({
				bar(-2.88, 2.3, -2.7, 2.26, 0.07, "accent"), -- fin edge
				bar(-2.7, 2.26, -2.35, 2.08, 0.07, "accent"),
				bar(-2.35, 2.08, -2.0, 1.82, 0.07, "accent"),
				bar(-2.0, 1.82, -1.62, 1.48, 0.07, "accent"),
			}, 0.1), add(slim({
				bar(-3.74, 0.86, -3.74, 0.24, 0.12, "accent"), -- jet fire: two plates make it round
			}, 0.2), slim({
				bar(-3.74, 0.73, -3.74, 0.37, 0.12, "accent"),
			}, 0.32)))),
			badge = {
				add(slim({ bar(-3.79, 0.71, -3.79, 0.39, 0.12, "light") }, 0.09), slim({ bar(-3.79, 0.62, -3.79, 0.48, 0.12, "light") }, 0.16)), -- its white-hot heart
			},
			plates = {
				{ c = "top", on = { -1.35, 1.42, -0.8, 1.48 } }, -- roof
				{ c = "screen", on = { -0.8, 1.48, -0.1, 1.08 }, from = 0.05, to = 0.97, d = 0.72 }, -- windscreen
				{ c = "top", on = { -0.1, 1.08, 1.2, 0.86, 1.9, 0.9, 2.5, 0.74, 3.2, 0.36 }, from = 0.03, d = 0.3, lift = 0.05 }, -- hood ridge
				{ c = "dark", on = { -0.1, 1.08, 1.2, 0.86, 1.9, 0.9 }, from = 0.2, to = 0.85, z = 0.27, d = 0.13, lift = 0.03 }, -- hood vents
				{ c = "accent", on = { -0.1, 1.08, 1.2, 0.86, 1.9, 0.9, 2.5, 0.74, 3.2, 0.36 }, from = 0.05, to = 0.98, d = 0.035, lift = 0.065 }, -- vein down the ridge
				{ c = "front", on = { 2.5, 0.74, 3.2, 0.36, 3.65, -0.02, 3.65, -0.1, 3.4, -0.36 } }, -- nose
				{ c = "accent", on = { 2.5, 0.74, 3.2, 0.36, 3.65, -0.02 }, from = 0.3, to = 0.62, z = 0.42, d = 0.24, lift = 0.05 }, -- eyes, slanting inwards
				{ c = "accent", on = { 2.5, 0.74, 3.2, 0.36, 3.65, -0.02 }, from = 0.5, to = 0.66, z = 0.24, d = 0.16, lift = 0.05 },
				{ c = "dark", on = { 3.2, 0.36, 3.65, -0.02, 3.65, -0.1, 3.4, -0.36 }, from = 0.42, to = 1, d = 0.74, lift = 0.035 }, -- jaw
				{ c = "light", on = { 3.2, 0.36, 3.65, -0.02, 3.65, -0.1, 3.4, -0.36 }, from = 0.42, to = 0.72, z = 0.3, d = 0.05, lift = 0.05 }, -- teeth
				{ c = "light", on = { 3.2, 0.36, 3.65, -0.02, 3.65, -0.1, 3.4, -0.36 }, from = 0.42, to = 0.64, z = 0.18, d = 0.05, lift = 0.05 },
				{ c = "light", on = { 3.2, 0.36, 3.65, -0.02, 3.65, -0.1, 3.4, -0.36 }, from = 0.42, to = 0.6, z = 0.07, d = 0.05, lift = 0.05 },
			},
		}),
	},
	{
		id = "jadewyrm",
		name = "Jade Wyrm",
		rarity = "Mythic",
		price = PRICE.Mythic,
		body = { 14, 135, 88 },
		accent = { 255, 196, 60 },
		spirit = "dragon",
		wheels = WYRM_WHEELS,
		rim = "claw",
		fade = { 4, 50, 70 },
		solidWheels = true,
		wide = 2.4,
		hub = "accent",
		-- A dragon that became a car: horns, folded wings, a spiked back, a barbed tail
		-- and fire glowing in an open mouth.
		shapes = car(WYRM_WHEELS, {
			under = {
				slim(line("body", 0.3, { -2.7, 0.72, -3.3, 0.86, -3.68, 1.25, -3.72, 1.7 }), 0.13), -- tail
				slim(hull("accent", { -4.02, 1.66, -3.72, 2.3, -3.42, 1.66 }, { -4.02, 1.6, -3.72, 1.74, -3.42, 1.6 }), 0.08), -- barb
				hull("body", { 1.9, 0, 3.1, -0.16, 3.34, -0.12 }, { 1.9, -0.42, 2.9, -0.42, 3.34, -0.24 }), -- lower jaw
			},
			hull = {
				hull(
					"body",
					{ -3.0, 0.62, -2.6, 0.94, -1.9, 1.06, -1.3, 1.18, -0.8, 1.36, -0.25, 1.36, 0.55, 0.98, 1.2, 0.84, 1.9, 0.92, 2.4, 0.84, 2.9, 0.52, 3.3, 0.5, 3.55, 0.26 },
					{ -3.0, 0.3, -2.7, -0.4, 2.2, -0.42, 2.45, 0.1, 3.5, 0.08, 3.55, 0.14 }
				),
				slim({ -- spikes down the back
					tri(-2.75, 0.85, -2.4, 1.28, "br", "accent"),
					tri(-2.25, 0.95, -1.88, 1.46, "br", "accent"),
					tri(-1.72, 1.02, -1.32, 1.62, "br", "accent"),
					tri(-1.15, 1.2, -0.75, 1.74, "br", "accent"),
				}, 0.05),
				pair(hull("accent", { 0.95, 1.72, 1.35, 1.42, 1.9, 1.08, 2.35, 0.86 }, { 0.95, 1.7, 1.35, 1.28, 1.8, 0.86, 2.35, 0.7 }), 0.06, 0.6), -- horns
				-- Folded wings, swept back over the rear wheels.
				pair(hull("shade", { -2.75, 1.86, -1.9, 1.42, -0.75, 0.82 }, { -2.75, 1.8, -2.5, 1.36, -2.2, 1.24, -1.85, 0.94, -1.5, 0.88, -0.75, 0.62 }), 0.05),
				pair({
					bar(-2.75, 1.84, -1.9, 1.42, 0.09, "accent"), -- wing bones
					bar(-1.9, 1.42, -0.75, 0.76, 0.09, "accent"),
					bar(-1.55, 1.2, -2.22, 1.24, 0.05, "accent"),
					bar(-1.1, 0.95, -1.8, 0.94, 0.05, "accent"),
				}, 0.06, 1.03),
			},
			panels = {
				hull("accent", { -1.3, -0.18, 1.4, -0.18 }, { -1.3, -0.41, 1.4, -0.42 }), -- belly plates
				-- Scales: overlapping rows of points along the flank.
				{
					tri(-0.95, 0.42, -0.6, 0.66, "tr", "shade"),
					tri(-0.6, 0.42, -0.25, 0.66, "tr", "shade"),
					tri(-0.25, 0.42, 0.1, 0.66, "tr", "shade"),
					tri(0.1, 0.42, 0.45, 0.66, "tr", "shade"),
					tri(0.45, 0.42, 0.8, 0.66, "tr", "shade"),
					tri(-0.75, 0.16, -0.4, 0.4, "tr", "shine"),
					tri(-0.4, 0.16, -0.05, 0.4, "tr", "shine"),
					tri(-0.05, 0.16, 0.3, 0.4, "tr", "shine"),
					tri(0.3, 0.16, 0.65, 0.4, "tr", "shine"),
					tri(0.65, 0.16, 1.0, 0.4, "tr", "shine"),
					tri(-0.6, -0.1, -0.25, 0.14, "tr", "shade"),
					tri(-0.25, -0.1, 0.1, 0.14, "tr", "shade"),
					tri(0.1, -0.1, 0.45, 0.14, "tr", "shade"),
					tri(0.45, -0.1, 0.8, 0.14, "tr", "shade"),
				},
			},
			cabin = { top = { -1.05, 1.04, -0.75, 1.22, -0.25, 1.24, 0.42, 0.94 }, bottom = { -1.05, 0.84, 0.42, 0.8 } },
			driver = -0.35,
			trim = add({
				bar(-0.5, -0.18, -0.5, -0.38, 0.04, "shadeAccent"), -- gaps between belly plates
				bar(0, -0.18, 0, -0.38, 0.04, "shadeAccent"),
				bar(0.5, -0.18, 0.5, -0.38, 0.04, "shadeAccent"),
			}, pair({
				bar(2.5, 0.7, 2.8, 0.51, 0.11, "light"), -- eyes
				bar(-2.94, 0.6, -2.84, 0.3, 0.12, "tail"),
			}, 0.26)),
			plates = {
				{ c = "top", on = { -0.8, 1.36, -0.25, 1.36 } }, -- roof
				{ c = "screen", on = { -0.25, 1.36, 0.55, 0.98 }, from = 0.05, to = 0.97, d = 0.74 }, -- windscreen
				{ c = "top", on = { 0.55, 0.98, 1.2, 0.84, 1.9, 0.92, 2.4, 0.84 }, d = 0.4 }, -- brow
				{ c = "accent", on = { 0.55, 0.98, 1.2, 0.84, 1.9, 0.92, 2.4, 0.84, 2.9, 0.52, 3.3, 0.5 }, from = 0.05, d = 0.08, lift = 0.04 }, -- ridge to the snout
				{ c = "front", on = { 2.4, 0.84, 2.9, 0.52, 3.3, 0.5, 3.55, 0.26, 3.55, 0.14 } }, -- snout
				{ c = "light", on = { 2.4, 0.84, 2.9, 0.52 }, from = 0.2, to = 0.9, z = 0.34, d = 0.2, lift = 0.05 }, -- eyes
				{ c = "accent", on = { 1.9, 0.92, 2.4, 0.84, 2.9, 0.52 }, from = 0.36, to = 0.56, z = 0.33, d = 0.24, lift = 0.07 }, -- heavy brows
				{ c = "dark", on = { 3.3, 0.5, 3.55, 0.26 }, from = 0.15, to = 0.7, z = 0.14, d = 0.1, lift = 0.05 }, -- nostrils
				{ c = "accent", on = { 2.36, 0.1, 2.36, -0.3 }, d = 0.7, lift = 0.1 }, -- fire in the throat
				{ c = "light", on = { 3.5, 0.12, 3.44, -0.08 }, z = 0.34, d = 0.06, lift = 0.04 }, -- fangs
				{ c = "light", on = { 3.4, 0.1, 3.36, -0.04 }, z = 0.16, d = 0.05, lift = 0.04 },
				{ c = "accent", on = { 3.34, -0.12, 3.34, -0.24, 2.9, -0.42 }, d = 0.6, lift = 0.03 }, -- chin
			},
		}),
	},
	{
		id = "ashborn",
		name = "Ashborn",
		rarity = "Mythic",
		price = PRICE.Mythic,
		body = { 190, 18, 30 },
		accent = { 255, 176, 32 },
		spirit = "phoenix",
		wheels = ASH_WHEELS,
		rim = "turbine",
		fade = { 255, 112, 8 },
		solidWheels = true,
		wide = 2.4,
		hub = "accent",
		-- A phoenix that landed as a car: a hooked golden beak, wings folded back over the rear
		-- wheels feather by feather, a crest on the roof and long burning tail plumes.
		shapes = car(ASH_WHEELS, {
			under = {
				slim(hull("accent", { -4.45, 1.92, -3.9, 1.72, -3.2, 1.3, -2.5, 0.92 }, { -4.45, 1.88, -3.85, 1.4, -3.2, 0.88, -2.5, 0.5 }), 0.07), -- tail plumes
				pair(hull("body", { -4.15, 1.3, -3.5, 1.14, -2.6, 0.82 }, { -4.15, 1.26, -3.45, 0.82, -2.6, 0.42 }), 0.06, 0.3),
				pair(hull("accent", { -3.95, 0.72, -3.4, 0.7, -2.7, 0.56 }, { -3.95, 0.68, -3.35, 0.42, -2.7, 0.16 }), 0.06, 0.62),
			},
			hull = {
				hull(
					"body",
					{ -3.0, 0.62, -2.6, 0.92, -2.0, 1.06, -1.4, 1.16, -0.9, 1.34, -0.3, 1.35, 0.5, 0.98, 1.2, 0.84, 1.9, 0.9, 2.5, 0.76, 3.1, 0.44, 3.5, 0.06 },
					{ -3.0, 0.3, -2.7, -0.38, 2.75, -0.42, 3.3, -0.28, 3.5, -0.06 }
				),
				slim(hull("accent", { 2.5, 0.82, 3.1, 0.56, 3.6, 0.16, 3.78, -0.3 }, { 2.5, 0.7, 3.1, 0.3, 3.5, -0.08, 3.78, -0.34 }), 0.17), -- beak
				pair(hull("body", { -2.95, 2.3, -2.3, 1.92, -1.6, 1.36, -0.95, 0.8 }, { -2.95, 2.26, -2.32, 1.56, -1.65, 1.0, -0.95, 0.66 }), 0.05, 0.94), -- wing feathers
				pair(hull("accent", { -3.3, 1.82, -2.6, 1.52, -1.75, 1.08, -0.95, 0.74 }, { -3.3, 1.78, -2.6, 1.2, -1.75, 0.8, -0.95, 0.6 }), 0.05, 0.98),
				pair(hull("body", { -3.45, 1.34, -2.7, 1.16, -1.8, 0.9, -0.95, 0.68 }, { -3.45, 1.3, -2.7, 0.9, -1.8, 0.66, -0.95, 0.52 }), 0.05, 1.02),
				slim(add(hull("accent", { -2.15, 2.0, -1.5, 1.72, -0.65, 1.32 }, { -2.15, 1.96, -1.5, 1.46, -0.65, 1.2 }), hull("accent", { -2.0, 1.56, -1.4, 1.4, -0.75, 1.24 }, { -2.0, 1.53, -1.4, 1.24, -0.75, 1.14 })), 0.05), -- crest
			},
			panels = {
				hull("shade", { -2.7, -0.1, 0, -0.2, 3.2, -0.14 }, { -2.7, -0.18, -2.6, -0.4, 2.75, -0.42, 3.2, -0.24 }),
				-- Fire licking back along the doors from the front wheels.
				add(
					hull("accent", { -1.0, 0.56, -0.35, 0.5, 0.35, 0.42, 0.98, 0.06 }, { -1.0, 0.54, -0.35, 0.38, 0.3, 0.2, 0.98, -0.02 }),
					add(
						hull("accent", { -0.8, 0.24, -0.1, 0.24, 0.5, 0.14, 0.96, -0.08 }, { -0.8, 0.22, -0.1, 0.1, 0.5, -0.04, 0.96, -0.16 }),
						hull("accent", { -0.95, -0.02, -0.2, 0.02, 0.45, -0.04, 0.96, -0.18 }, { -0.95, -0.04, -0.2, -0.1, 0.45, -0.16, 0.96, -0.24 })
					)
				),
			},
			cabin = { top = { -1.1, 1.04, -0.8, 1.2, -0.28, 1.23, 0.38, 0.94 }, bottom = { -1.1, 0.84, 0.38, 0.8 } },
			driver = -0.36,
			trim = add({
				bar(-0.95, -0.3, 1.02, -0.3, 0.07, "accent"), -- glow strip
			}, pair({
				bar(-2.95, 2.28, -2.3, 1.9, 0.05, "accent"), -- edges of the top feather
				bar(-2.3, 1.9, -1.6, 1.34, 0.05, "accent"),
				bar(-1.6, 1.34, -0.95, 0.78, 0.05, "accent"),
				bar(-3.45, 1.32, -2.7, 1.14, 0.045, "accent"),
				bar(-2.7, 1.14, -1.8, 0.88, 0.045, "accent"),
			}, 0.05, 0.95)),
			badge = {
				pair({
					bar(2.42, 0.68, 2.86, 0.42, 0.1, "light"), -- eyes
					bar(-2.96, 0.58, -2.84, 0.3, 0.12, "tail"),
				}, 0.26),
			},
			plates = {
				{ c = "top", on = { -0.9, 1.34, -0.3, 1.35 } }, -- roof
				{ c = "screen", on = { -0.3, 1.35, 0.5, 0.98 }, from = 0.05, to = 0.97, d = 0.74 }, -- windscreen
				{ c = "accent", on = { 0.5, 0.98, 1.2, 0.84, 1.9, 0.9, 2.5, 0.76 }, from = 0.06, d = 0.1, lift = 0.04 }, -- ridge down to the beak
				{ c = "accent", on = { 0.5, 0.98, 1.2, 0.84, 1.9, 0.9 }, from = 0.45, to = 1, z = 0.24, d = 0.06, lift = 0.035 },
				{ c = "dark", on = { 0.5, 0.98, 1.2, 0.84, 1.9, 0.9 }, from = 0.12, to = 0.4, z = 0.22, d = 0.14, lift = 0.03 }, -- vents
				{ c = "front", on = { 2.5, 0.76, 3.1, 0.44, 3.5, 0.06, 3.5, -0.06, 3.3, -0.28 } }, -- nose
				{ c = "light", on = { 1.9, 0.9, 2.5, 0.76, 3.1, 0.44 }, from = 0.5, to = 0.86, z = 0.33, d = 0.2, lift = 0.05 }, -- eyes
				{ c = "accent", on = { 1.9, 0.9, 2.5, 0.76, 3.1, 0.44 }, from = 0.4, to = 0.54, z = 0.33, d = 0.28, lift = 0.07 }, -- brows
				{ c = "dark", on = { 3.1, 0.44, 3.5, 0.06, 3.5, -0.06, 3.3, -0.28 }, from = 0.3, to = 0.96, z = 0.3, d = 0.24, lift = 0.035 }, -- intakes beside the beak
			},
		}),
	},
	{
		id = "kraken",
		name = "Kraken",
		rarity = "Mythic",
		price = PRICE.Mythic,
		body = { 50, 30, 122 },
		accent = { 38, 236, 214 },
		spirit = "kraken",
		wheels = KRAKEN_WHEELS,
		rim = "claw",
		fade = { 116, 12, 112 },
		solidWheels = true,
		wide = 2.45,
		hub = "accent",
		-- Something from the bottom of the sea wearing a car: a great swept-back mantle over the
		-- engine, burning eyes, arms curling off the nose and out of the back, and rows of
		-- glowing suckers.
		shapes = car(KRAKEN_WHEELS, {
			under = {
				pair(horn("shade", -3.5, 1.3, 0.98, 0.14, -62, -400, 0.4, 0.07, 16), 0.16, 0.62), -- arms out of the back
				pair(suckers("accent", -3.5, 1.3, 0.9, 0.12, -110, -390, 0.17, 10), 0.07, 0.72),
				slim(horn("body", -3.5, 0.72, 0.72, 0.1, 60, -330, 0.32, 0.06, 14), 0.13),
				pair(horn("body", 3.36, 0.16, 0.56, 0.09, -160, 200, 0.3, 0.06, 14), 0.13, 0.74), -- and off the nose
				pair(suckers("accent", 3.36, 0.16, 0.5, 0.08, -110, 180, 0.13, 8), 0.05, 0.82),
				pair(horn("shade", 3.3, -0.06, 0.36, 0.07, -150, 190, 0.2, 0.05, 12), 0.09, 0.26),
			},
			hull = {
				hull(
					"body",
					{ -3.35, 1.3, -3.1, 1.62, -2.6, 1.78, -2.0, 1.76, -1.4, 1.6, -0.85, 1.46, -0.25, 1.4, 0.5, 1.0, 1.2, 0.84, 1.9, 0.9, 2.5, 0.76, 3.0, 0.42, 3.22, 0.04 },
					{ -3.35, 1.16, -3.0, 0.42, -2.75, -0.38, 2.75, -0.42, 3.22, -0.16 }
				),
				pair(hull("shade", { -3.75, 2.22, -3.2, 2.2, -2.5, 1.94, -1.7, 1.56 }, { -3.75, 2.18, -3.25, 1.78, -2.5, 1.5, -1.7, 1.42 }), 0.05, 0.5), -- fins on the mantle
				pair({
					bar(-3.75, 2.2, -3.2, 2.2, 0.06, "accent"),
					bar(-3.2, 2.2, -2.5, 1.94, 0.06, "accent"),
					bar(-2.5, 1.94, -1.7, 1.54, 0.06, "accent"),
				}, 0.06, 0.5),
			},
			panels = {
				hull("shade", { -2.75, -0.06, 0, -0.2, 3.05, -0.14 }, { -2.75, -0.16, -2.65, -0.4, 2.75, -0.42, 3.05, -0.24 }),
				-- An arm lying along the doors.
				pair(arm("shade", { -1.25, 0.4, 0.3, -0.98, 0.24, 0.29, -0.7, 0.13, 0.27, -0.3, 0.13, 0.23, 0.1, 0.3, 0.19, 0.42, 0.4, 0.15, 0.72, 0.38, 0.12, 0.88, 0.22, 0.09, 0.78, 0.07, 0.07, 0.64, 0.13, 0.05 }), 0.1, 1.09),
			},
			cabin = { top = { -1.05, 1.1, -0.75, 1.26, -0.25, 1.27, 0.42, 0.96 }, bottom = { -1.05, 0.84, 0.42, 0.8 } },
			driver = -0.35,
			trim = add({
				disc(-1.0, 0.25, 0.15, "accent"), -- its suckers
				disc(-0.8, 0.17, 0.14, "accent"),
				disc(-0.58, 0.13, 0.13, "accent"),
				disc(-0.36, 0.13, 0.12, "accent"),
				disc(-0.14, 0.18, 0.11, "accent"),
				disc(0.06, 0.28, 0.1, "accent"),
				disc(0.27, 0.37, 0.09, "accent"),
				disc(0.46, 0.4, 0.075, "accent"),
				disc(0.64, 0.4, 0.06, "accent"),
				bar(-0.92, -0.3, 1.02, -0.3, 0.07, "accent"), -- glow strip
				-- Spots of light on the mantle.
				disc(-2.62, 1.42, 0.2, "accent"),
				disc(-2.2, 1.46, 0.15, "accent"),
				disc(-1.86, 1.38, 0.11, "accent"),
				disc(-2.92, 1.24, 0.13, "accent"),
			}, pair({
				bar(-3.1, 0.86, -2.96, 0.5, 0.12, "tail"),
			}, 0.26)),
			badge = {
				pair({ bar(2.4, 0.66, 2.82, 0.42, 0.14, "light") }, 0.26), -- eyes
			},
			plates = {
				{ c = "screen", on = { -0.25, 1.4, 0.5, 1.0 }, from = 0.05, to = 0.97, d = 0.74 }, -- windscreen
				{ c = "accent", on = { -3.1, 1.62, -2.6, 1.78, -2.0, 1.76, -1.4, 1.6, -0.85, 1.46 }, from = 0.05, d = 0.06, lift = 0.04 }, -- veins
				{ c = "accent", on = { 0.5, 1.0, 1.2, 0.84, 1.9, 0.9, 2.5, 0.76, 3.0, 0.42 }, from = 0.05, to = 0.8, z = 0.14, d = 0.045, lift = 0.04 },
				{ c = "dark", on = { 0.5, 1.0, 1.2, 0.84, 1.9, 0.9 }, from = 0.16, to = 0.6, z = 0.3, d = 0.13, lift = 0.03 }, -- gills
				{ c = "front", on = { 2.5, 0.76, 3.0, 0.42, 3.22, 0.04, 3.22, -0.16, 2.75, -0.42 } }, -- nose
				{ c = "accent", on = { 1.9, 0.9, 2.5, 0.76, 3.0, 0.42 }, from = 0.46, to = 0.92, z = 0.33, d = 0.26, lift = 0.06 }, -- burning eyes
				{ c = "dark", on = { 1.9, 0.9, 2.5, 0.76, 3.0, 0.42 }, from = 0.64, to = 0.74, z = 0.33, d = 0.2, lift = 0.09 }, -- slit pupils
				{ c = "dark", on = { 3.0, 0.42, 3.22, 0.04, 3.22, -0.16, 2.75, -0.42 }, from = 0.2, to = 0.86, d = 0.56, lift = 0.035 }, -- beak
				{ c = "light", on = { 3.0, 0.42, 3.22, 0.04, 3.22, -0.16 }, from = 0.36, to = 0.7, z = 0.18, d = 0.05, lift = 0.05 },
				{ c = "light", on = { 3.0, 0.42, 3.22, 0.04, 3.22, -0.16 }, from = 0.36, to = 0.8, z = 0.06, d = 0.05, lift = 0.05 },
			},
		}),
	},
	-- Christmas (only in the legendary market, and only around Christmas: shared/Season) ---
	-- The dark side of it: folklore and nightmares, but no blood.
	{
		id = "grimsleigh",
		name = "Grim Sleigh",
		rarity = "Legendary",
		price = PRICE.Legendary,
		noBox = true,
		season = "christmas",
		body = { 150, 14, 28 },
		accent = { 125, 255, 95 },
		wheels = SLEIGH_WHEELS,
		solidWheels = true,
		wide = 2.4,
		hub = "accent",
		-- A sleigh that came back wrong: a curling prow, runners that glow like marsh
		-- light, a scythe standing up behind and a sack with something looking out of it.
		shapes = car(SLEIGH_WHEELS, {
			under = {
				slim(line("shade", 0.13, { -2.75, 0.7, -2.95, 1.5, -3.0, 2.72 }), 0.07), -- scythe pole
				slim(hull("accent", { -3.2, 2.72, -2.7, 2.86, -2.1, 2.84, -1.5, 2.62, -1.05, 2.22 }, { -3.2, 2.58, -2.7, 2.6, -2.1, 2.54, -1.5, 2.4, -1.05, 2.2 }), 0.06), -- blade
			},
			hull = {
				hull( -- the sack
					"shade",
					{ -2.95, 1.05, -2.75, 1.62, -2.35, 1.92, -1.9, 1.86, -1.55, 1.5, -1.3, 1.0 },
					{ -2.95, 0.7, -1.3, 0.7 }
				),
				hull(
					"body",
					{ -3.45, 1.32, -3.2, 1.12, -2.6, 0.92, -1.5, 0.98, -1.1, 1.3, -0.5, 1.42, 0.05, 1.36, 0.8, 0.86, 1.6, 0.8, 2.3, 0.72, 2.9, 0.82, 3.25, 1.12 },
					{ -3.45, 1.2, -3.15, 0.3, -2.8, -0.4, 2.3, -0.42, 2.85, -0.1, 3.15, 0.5, 3.25, 1.04 }
				),
				slim(line("accent", 0.12, { 3.2, 1.08, 3.32, 1.4, 3.2, 1.66, 2.96, 1.68, 2.84, 1.5, 2.96, 1.38 }), 0.12), -- the prow curls over
				pair(line("accent", 0.09, { -3.1, -0.62, 2.5, -0.62, 3.1, -0.46, 3.45, -0.1, 3.42, 0.24, 3.2, 0.3 }), 0.05), -- runners
			},
			panels = {
				hull("shade", { -2.95, 0, 0, 0.04, 2.8, 0 }, { -2.95, -0.1, -2.8, -0.4, 2.3, -0.42, 2.8, -0.12 }),
				-- Scrollwork along the side, and its bells.
				add(line("accent", 0.07, { -3.2, 0.95, -2.6, 0.72, -1.4, 0.74, -0.9, 0.62, 0.9, 0.6, 2.2, 0.52, 2.9, 0.62 }), {
					disc(-0.75, 0.38, 0.2, "accent"),
					disc(-0.2, 0.34, 0.2, "accent"),
					disc(0.35, 0.34, 0.2, "accent"),
					disc(0.9, 0.38, 0.2, "accent"),
				}),
			},
			cabin = { top = { -1.15, 1.14, -0.9, 1.26, -0.45, 1.32, 0.02, 1.26, 0.6, 0.9 }, bottom = { -1.15, 0.86, 0.6, 0.8 } },
			driver = -0.45,
			trim = add({
				bar(-2.3, 1.42, -2.12, 1.34, 0.1, "accent"), -- eyes in the sack
				bar(-1.92, 1.34, -1.74, 1.42, 0.1, "accent"),
				bar(-0.95, -0.31, 0.95, -0.31, 0.07, "accent"),
			}, pair({
				disc(2.72, 0.5, 0.26, "light"),
				bar(-3.28, 1.02, -3.14, 0.66, 0.11, "tail"),
			}, 0.26)),
			plates = {
				{ c = "top", on = { -1.1, 1.3, -0.5, 1.42, 0.05, 1.36 } }, -- roof
				{ c = "screen", on = { 0.05, 1.36, 0.8, 0.86 }, from = 0.05, to = 0.95, d = 0.74 }, -- windscreen
				{ c = "top", on = { 0.8, 0.86, 1.6, 0.8, 2.3, 0.72 }, d = 0.6 }, -- hood
				{ c = "dark", on = { 0.8, 0.86, 1.6, 0.8, 2.3, 0.72 }, from = 0.2, to = 0.8, z = 0.16, d = 0.1, lift = 0.04 }, -- vents
				{ c = "front", on = { 3.25, 1.04, 3.15, 0.5, 2.85, -0.1, 2.3, -0.42 }, from = 0.05 }, -- prow
				{ c = "accent", on = { 3.25, 1.04, 3.15, 0.5, 2.85, -0.1, 2.3, -0.42 }, from = 0.1, to = 0.8, d = 0.06, lift = 0.05 }, -- keel
				{ c = "light", on = { 3.25, 1.04, 3.15, 0.5, 2.85, -0.1 }, from = 0.3, to = 0.55, z = 0.32, d = 0.2, lift = 0.05 }, -- headlights
				{ c = "dark", on = { 3.15, 0.5, 2.85, -0.1 }, from = 0.4, to = 0.95, z = 0.2, d = 0.24, lift = 0.035 }, -- grille
			},
		}),
	},
	{
		id = "rothoof",
		name = "Rothoof",
		rarity = "Mythic",
		price = PRICE.Mythic,
		noBox = true,
		season = "christmas",
		body = { 82, 96, 66 },
		accent = { 170, 255, 50 },
		spirit = "reindeer",
		wheels = ROT_WHEELS,
		rim = "claw",
		fade = { 40, 34, 60 },
		solidWheels = true,
		wide = 2.4,
		hub = "accent",
		-- The reindeer that was buried and got up again: a mouldy hide sewn back together,
		-- bare ribs with a sick light behind them, a jaw hanging loose, one eye gone, one
		-- antler snapped, a string of Christmas lights still caught in them, and a red nose.
		shapes = car(ROT_WHEELS, {
			under = {
				hull("shade", { 1.95, 0, 2.7, -0.24, 3.3, -0.3, 3.55, -0.24 }, { 1.95, -0.42, 2.7, -0.62, 3.3, -0.62, 3.55, -0.44 }), -- the jaw, off its hinge
				slim(line("light", 0.14, { -2.75, 0.8, -3.15, 1.05, -3.3, 1.3, -3.6, 1.36 }), 0.14), -- tail bone, broken
			},
			hull = {
				hull(
					"body",
					{ -3.0, 0.6, -2.7, 0.95, -2.0, 1.16, -1.3, 1.3, -0.8, 1.46, -0.2, 1.42, 0.55, 1.0, 1.2, 0.94, 1.8, 1.1, 2.3, 1.02, 2.75, 0.62, 3.3, 0.52, 3.6, 0.3 },
					{ -3.0, 0.3, -2.75, -0.4, 2.2, -0.42, 2.5, 0.06, 3.5, 0.06, 3.6, 0.14 }
				),
				-- The good antler: a heavy beam sweeping back, up and forwards again.
				onSide(1, add(line("light", 0.2, { 1.3, 0.95, 0.95, 1.4, 0.4, 1.78, -0.25, 2.02, -0.9, 2.3 }), add(line("light", 0.15, { -0.9, 2.3, -1.35, 2.62, -1.55, 3.0 }), {
					bar(1.02, 1.32, 1.5, 1.5, 0.14, "light"),
					bar(1.5, 1.5, 1.85, 1.86, 0.1, "light"),
					bar(0.4, 1.78, 0.62, 2.3, 0.14, "light"),
					bar(0.62, 2.3, 0.95, 2.62, 0.1, "light"),
					bar(-0.25, 2.02, -0.12, 2.6, 0.13, "light"),
					bar(-0.12, 2.6, 0.12, 2.98, 0.09, "light"),
					bar(-0.9, 2.3, -0.75, 2.8, 0.11, "light"),
					bar(-1.22, 2.52, -1.8, 2.62, 0.09, "light"),
				})), 0.09, 0.74),
				-- The other one, snapped off short.
				onSide(-1, add(line("light", 0.2, { 1.3, 0.95, 0.95, 1.4, 0.4, 1.78, 0.05, 1.92 }), {
					bar(1.02, 1.32, 1.5, 1.5, 0.14, "light"),
					bar(1.5, 1.5, 1.72, 1.92, 0.1, "light"),
					bar(0.4, 1.78, 0.5, 2.12, 0.14, "light"),
					tri(-0.28, 1.88, 0.06, 2.04, "br", "light"),
				}), 0.09, 0.74),
				-- The lights: a wire sagging from tine to tine and dragged along behind.
				onSide(1, line("dark", 0.05, { 1.8, 1.82, 1.4, 1.84, 0.95, 2.1, 0.7, 2.38, 0.35, 2.26, -0.1, 2.55, -0.45, 2.4, -0.8, 2.62, -1.3, 2.42, -1.75, 2.6, -2.2, 2.2, -2.7, 2.16, -3.2, 1.84 }), 0.04, 0.8),
				slim({ -- mane and spine
					tri(-2.7, 0.82, -2.3, 1.24, "br", "light"),
					tri(-2.2, 0.98, -1.85, 1.42, "br", "light"),
					tri(-1.7, 1.1, -1.35, 1.56, "br", "light"),
				}, 0.09),
			},
			panels = {
				hull("dark", { -0.98, 0.5, -0.7, 0.62, -0.45, 0.56, -0.1, 0.68, 0.25, 0.58, 0.6, 0.66, 1.02, 0.46 }, { -0.98, 0.0, -0.75, -0.2, -0.4, -0.16, 0.0, -0.32, 0.45, -0.2, 0.7, -0.3, 1.02, -0.05 }), -- torn hide
				{ -- a sick light inside
					bar(-0.7, 0.18, 0.78, 0.18, 0.24, "accent"),
				},
				{ -- ribs, bowed; the last one snapped
					bar(-0.62, 0.6, -0.76, 0.22, 0.1, "light"),
					bar(-0.76, 0.22, -0.56, -0.2, 0.1, "light"),
					bar(-0.22, 0.66, -0.36, 0.22, 0.1, "light"),
					bar(-0.36, 0.22, -0.16, -0.26, 0.1, "light"),
					bar(0.18, 0.64, 0.04, 0.22, 0.1, "light"),
					bar(0.04, 0.22, 0.24, -0.26, 0.1, "light"),
					bar(0.58, 0.64, 0.48, 0.34, 0.1, "light"),
				},
			},
			cabin = { top = { -1.05, 1.16, -0.75, 1.32, -0.22, 1.32, 0.42, 0.98 }, bottom = { -1.05, 0.9, 0.42, 0.86 } },
			driver = -0.38,
			trim = add(add({
				bar(-2.42, 0.92, -1.62, 1.1, 0.04, "dark"), -- a seam over the haunch, and its stitches
				bar(-2.3, 1.02, -2.22, 0.84, 0.05, "light"),
				bar(-2.08, 1.07, -2.0, 0.89, 0.05, "light"),
				bar(-1.86, 1.12, -1.78, 0.94, 0.05, "light"),
			}, {
				bar(1.05, 0.78, 1.42, 0.86, 0.04, "dark"), -- another down the neck
				bar(1.12, 0.88, 1.16, 0.7, 0.05, "light"),
				bar(1.3, 0.92, 1.34, 0.74, 0.05, "light"),
			}), pair({
				disc(2.36, 0.66, 0.4, "dark"), -- eye socket
				bar(-2.95, 0.58, -2.86, 0.3, 0.12, "tail"),
			}, 0.26)),
			badge = {
				add(pair({
					bar(2.62, 0.04, 2.6, -0.12, 0.06, "light"), -- what's left of its teeth
					bar(2.8, 0.04, 2.8, -0.08, 0.06, "light"),
					bar(3.18, 0.04, 3.2, -0.14, 0.06, "light"),
					bar(2.95, -0.28, 2.94, -0.14, 0.06, "light"),
					bar(3.35, -0.3, 3.38, -0.16, 0.06, "light"),
					bar(2.35, -0.02, 2.62, -0.3, 0.08, "accent"), -- slime strung between the jaws
					bar(2.98, 0.02, 3.02, -0.3, 0.06, "accent"),
				}, 0.08, 0.96), { -- bulbs on the wire
					finial(1.6, 1.78, 0.2, "tail", 0.8),
					finial(1.16, 1.92, 0.2, "accent", 0.8),
					finial(0.5, 2.24, 0.2, "tail", 0.8),
					finial(0.12, 2.36, 0.2, "accent", 0.8),
					finial(-0.45, 2.34, 0.2, "tail", 0.8),
					finial(-1.05, 2.46, 0.2, "accent", 0.8),
					finial(-1.98, 2.34, 0.2, "tail", 0.8),
					finial(-2.45, 2.12, 0.2, "accent", 0.8),
					finial(-2.95, 1.94, 0.2, "tail", 0.8),
				}),
				add(onSide(1, { disc(2.38, 0.66, 0.26, "accent") }, 0.26, 1), { finial(2.56, 0.84, 0.34, "accent", 0.62), finial(3.52, 0.42, 0.46, "tail") }), -- the eye it still has, and the red nose
			},
			plates = {
				{ c = "top", on = { -0.8, 1.46, -0.2, 1.42 } }, -- roof
				{ c = "screen", on = { -0.2, 1.42, 0.55, 1.0 }, from = 0.05, to = 0.97, d = 0.74 }, -- windscreen
				{ c = "top", on = { 0.55, 1.0, 1.2, 0.94, 1.8, 1.1, 2.3, 1.02 }, d = 0.4 }, -- brow
				{ c = "light", on = { 1.8, 1.1, 2.3, 1.02, 2.75, 0.62, 3.3, 0.52 }, from = 0.12, d = 0.24, lift = 0.04 }, -- hide worn through to the bone
				{ c = "front", on = { 2.3, 1.02, 2.75, 0.62, 3.3, 0.52, 3.6, 0.3, 3.6, 0.14 }, from = 0.6 }, -- muzzle
				{ c = "dark", on = { 2.3, 1.02, 2.75, 0.62 }, from = 0.05, to = 0.95, z = 0.34, d = 0.28, lift = 0.045 }, -- sockets
				{ c = "shade", on = { 1.8, 1.1, 2.3, 1.02, 2.4, 0.93 }, from = 0.5, z = 0.33, d = 0.34, lift = 0.1 }, -- heavy brows
				{ c = "light", on = { 3.55, 0.1, 3.5, -0.1 }, z = 0.3, d = 0.07, lift = 0.04 }, -- front teeth
				{ c = "light", on = { 3.55, 0.1, 3.52, -0.04 }, z = 0.12, d = 0.06, lift = 0.04 },
				{ c = "accent", on = { 2.3, -0.02, 2.3, -0.36 }, d = 0.6, lift = 0.1 }, -- light in the throat
			},
		}),
	},
	{
		id = "gingerdread",
		name = "Gingerdread",
		rarity = "Legendary",
		price = PRICE.Legendary,
		noBox = true,
		season = "christmas",
		body = { 142, 78, 34 },
		accent = { 240, 228, 222 },
		wheels = GINGER_WHEELS,
		rim = "star",
		fade = { 80, 24, 40 },
		solidWheels = true,
		wide = 2.3,
		hub = "accent",
		-- A gingerbread house that got hungry: a crooked roof heavy with icing, candy cane
		-- stacks, red eyes for headlights and a grille piped into a row of fangs.
		shapes = car(GINGER_WHEELS, {
			under = {
				pair({ -- candy canes
					bar(-2.55, 0.9, -2.7, 2.7, 0.17, "accent"),
					bar(-2.7, 2.7, -2.92, 2.94, 0.17, "accent"),
					bar(-2.92, 2.94, -3.18, 2.84, 0.17, "accent"),
					bar(-3.18, 2.84, -3.22, 2.6, 0.17, "accent"),
				}, 0.09, 0.75),
				pair({
					bar(-2.585, 1.32, -2.6, 1.5, 0.2, "tail"), -- their stripes
					bar(-2.625, 1.8, -2.64, 1.98, 0.2, "tail"),
					bar(-2.665, 2.28, -2.68, 2.46, 0.2, "tail"),
					bar(-2.76, 2.77, -2.86, 2.88, 0.2, "tail"),
					bar(-3.02, 2.9, -3.12, 2.86, 0.2, "tail"),
				}, 0.104, 0.75),
			},
			hull = {
				hull(
					"body",
					{ -2.95, 1.2, -2.35, 1.3, -2.2, 1.32, -1.0, 2.2, 0.25, 1.36, 0.95, 0.98, 1.9, 0.92, 2.5, 0.84, 2.85, 0.66 },
					{ -2.95, -0.3, -2.8, -0.42, 2.7, -0.42, 2.85, -0.3 }
				),
				-- Icing on the roof, thick, with drips.
				hull(
					"accent",
					{ -2.42, 1.24, -1.0, 2.36, 0.5, 1.36 },
					{ -2.42, 1.08, -2.2, 1.1, -2.05, 1.4, -1.8, 1.34, -1.7, 1.66, -1.4, 1.66, -1.3, 1.92, -1.0, 2.02, -0.75, 1.86, -0.6, 1.5, -0.45, 1.66, -0.1, 1.42, 0.05, 1.18, 0.2, 1.3, 0.5, 1.16 }
				),
			},
			panels = {
				hull("shade", { -2.85, -0.08, 2.8, -0.08 }, { -2.85, -0.34, -2.75, -0.41, 2.65, -0.41, 2.8, -0.32 }),
				add(line("accent", 0.07, { -2.85, 0.1, -2.6, 0.2, -2.35, 0.1, -2.1, 0.2, -1.85, 0.1, -1.6, 0.2, -1.35, 0.1, -1.1, 0.2, -0.85, 0.1, -0.6, 0.2, -0.35, 0.1, -0.1, 0.2, 0.15, 0.1, 0.4, 0.2, 0.65, 0.1, 0.9, 0.2, 1.15, 0.1, 1.4, 0.2, 1.65, 0.1, 1.9, 0.2, 2.15, 0.1, 2.4, 0.2, 2.7, 0.1 }), {
					box(-1.85, 0.72, 0.62, 0.56, "dark"), -- the window nobody should look in
				}),
				{
					bar(-2.04, 0.78, -1.92, 0.7, 0.09, "tail"), -- eyes behind it
					bar(-1.78, 0.7, -1.66, 0.78, 0.09, "tail"),
					bar(1.35, 0.66, 1.35, 0.66, 0.2, "tail"), -- gumdrops
					bar(1.75, 0.63, 1.75, 0.63, 0.2, "accent"),
					bar(2.15, 0.6, 2.15, 0.6, 0.2, "tail"),
				},
			},
			cabinWidth = 1,
			cabin = { top = { -1.2, 1.24, -0.55, 1.3, 0.12, 1.2, 0.78, 0.86 }, bottom = { -1.2, 0.5, 0.78, 0.5 } },
			driver = -0.3,
			trim = add({
				bar(-0.42, 0.48, -0.42, 1.28, 0.08, "accent"), -- piped window frame
				bar(-1.24, 0.47, 0.82, 0.47, 0.08, "accent"),
				bar(-1.24, 0.47, -1.24, 1.26, 0.08, "accent"),
				bar(-1.85, 0.44, -1.85, 1.0, 0.05, "accent"),
			}, pair({
				bar(2.5, 0.62, 2.78, 0.5, 0.15, "tail"), -- eyes
				bar(-2.93, 0.9, -2.93, 0.55, 0.11, "tail"),
			}, 0.26)),
			badge = { slim({ box(-0.1, 1.98, 0.36, 0.5, "shade") }, 0.4) }, -- chimney
			plates = {
				{ c = "screen", on = { 0.32, 1.33, 0.95, 0.98 }, from = 0.05, to = 0.95, d = 0.74 }, -- windscreen
				{ c = "top", on = { 0.95, 0.98, 1.9, 0.92, 2.5, 0.84, 2.85, 0.66 }, from = 0.04, to = 0.9 }, -- hood
				{ c = "accent", on = { 0.95, 0.98, 1.9, 0.92, 2.5, 0.84, 2.85, 0.66 }, from = 0.05, to = 0.95, z = 0.4, d = 0.06, lift = 0.045 }, -- piping
				{ c = "front", on = { 2.85, 0.66, 2.85, -0.3, 2.7, -0.42 } }, -- nose
				{ c = "tail", on = { 2.85, 0.66, 2.85, 0.4 }, from = 0.1, to = 0.8, z = 0.3, d = 0.24, lift = 0.05 }, -- eyes
				{ c = "accent", on = { 2.85, 0.7, 2.85, 0.6 }, z = 0.26, d = 0.36, lift = 0.09 }, -- brows
				{ c = "dark", on = { 2.85, 0.34, 2.85, -0.26 }, d = 0.78, lift = 0.035 }, -- maw
				{ c = "accent", on = { 2.85, 0.34, 2.85, -0.02 }, z = 0.33, d = 0.1, lift = 0.055 }, -- icing fangs
				{ c = "accent", on = { 2.85, 0.34, 2.85, 0.14 }, z = 0.2, d = 0.1, lift = 0.055 },
				{ c = "accent", on = { 2.85, 0.34, 2.85, 0.06 }, z = 0.07, d = 0.1, lift = 0.055 },
				{ c = "accent", on = { 2.85, -0.06, 2.85, -0.26 }, z = 0.2, d = 0.1, lift = 0.055 },
			},
		}),
	},
	{
		id = "krampus",
		name = "Krampus",
		rarity = "Mythic",
		price = PRICE.Mythic,
		noBox = true,
		season = "christmas",
		body = { 44, 33, 32 },
		accent = { 255, 105, 15 },
		spirit = "krampus",
		wheels = KRAMPUS_WHEELS,
		rim = "claw",
		fade = { 90, 24, 10 },
		solidWheels = true,
		wide = 2.4,
		hub = "accent",
		-- The one who comes for the naughty list: great curling horns, a shaggy back, a
		-- bundle of birch switches, chains and bells, and embers burning in a jaw of teeth.
		shapes = car(KRAMPUS_WHEELS, {
			under = {
				slim(add(add(line("shine", 0.09, { -2.6, 0.8, -3.7, 1.9 }), line("shine", 0.09, { -2.6, 0.8, -3.45, 2.2 })), line("shine", 0.09, { -2.6, 0.8, -3.1, 2.36 })), 0.05), -- birch switches
				hull("body", { 1.9, 0, 3.2, -0.14, 3.6, -0.02 }, { 1.9, -0.42, 3.2, -0.42, 3.6, -0.2 }), -- jaw
			},
			hull = {
				hull(
					"body",
					{ -3.2, 0.7, -2.85, 1.0, -2.2, 1.2, -1.5, 1.28, -0.95, 1.5, -0.3, 1.48, 0.45, 1.06, 1.1, 0.96, 1.8, 1.06, 2.35, 0.96, 2.85, 0.6, 3.35, 0.5, 3.6, 0.3 },
					{ -3.2, 0.3, -2.9, -0.4, 2.2, -0.42, 2.5, 0.12, 3.5, 0.14, 3.6, 0.22 }
				),
				slim({ -- shaggy back, each tuft leaning into the wind
					tri(-3.35, 0.85, -2.75, 1.42, "br", "shade"),
					tri(-2.9, 1.0, -2.3, 1.62, "br", "shade"),
					tri(-2.4, 1.1, -1.75, 1.76, "br", "shade"),
					tri(-1.85, 1.2, -1.2, 1.86, "br", "shade"),
				}, 0.34),
				-- Ram's horns: out of the brow, up, back and round into a curl.
				pair(horn("shine", 0.1, 1.78, 0.98, 0.4, -42, 250, 0.36, 0.17, 14), 0.13, 0.9),
				pair(horn("accent", 0.1, 1.78, 0.4, 0.2, 250, 400, 0.15, 0.07, 6), 0.06, 0.88),
			},
			panels = {
				hull("shade", { -2.95, 0, 0, 0.02, 2.2, -0.05 }, { -2.95, -0.16, -2.85, -0.4, 2.15, -0.41, 2.2, -0.3 }),
				-- Chains slung along the side, with bells on.
				add(line("shine", 0.09, { -0.98, 0.62, -0.7, 0.42, -0.35, 0.3, 0, 0.26, 0.35, 0.3, 0.7, 0.42, 0.98, 0.62 }), {
					disc(-0.7, 0.42, 0.17, "shine"),
					disc(-0.35, 0.3, 0.17, "shine"),
					disc(0.35, 0.3, 0.17, "shine"),
					disc(0.7, 0.42, 0.17, "shine"),
				}),
				{
					disc(0, 0.1, 0.3, "accent"), -- bells
					disc(-0.55, 0.18, 0.2, "accent"),
					disc(0.55, 0.18, 0.2, "accent"),
				},
				{ bar(-0.07, 0.04, 0.07, 0.04, 0.05, "dark") },
			},
			cabin = { top = { -1.2, 1.18, -0.9, 1.36, -0.32, 1.36, 0.32, 1.02 }, bottom = { -1.2, 0.94, 0.32, 0.9 } },
			driver = -0.5,
			trim = add({
				bar(-0.95, -0.31, 1.0, -0.31, 0.07, "accent"), -- embers under the sill
				bar(-0.95, 0.78, 1.0, 0.76, 0.045, "accent"),
				tri(2.62, -0.08, 2.76, 0.14, "tl", "light"), -- fangs
				tri(2.9, -0.02, 3.02, 0.15, "tl", "light"),
				tri(3.16, -0.08, 3.3, 0.16, "tl", "light"),
			}, pair({
				bar(2.36, 0.74, 2.76, 0.52, 0.13, "accent"), -- eyes
				bar(-3.1, 0.68, -2.96, 0.38, 0.11, "tail"),
			}, 0.26)),
			plates = {
				{ c = "top", on = { -0.95, 1.5, -0.3, 1.48 } }, -- roof
				{ c = "screen", on = { -0.3, 1.48, 0.45, 1.06 }, from = 0.05, to = 0.97, d = 0.74 }, -- windscreen
				{ c = "top", on = { 0.45, 1.06, 1.1, 0.96, 1.8, 1.06, 2.35, 0.96 }, d = 0.36 }, -- brow
				{ c = "accent", on = { 0.45, 1.06, 1.1, 0.96, 1.8, 1.06, 2.35, 0.96, 2.85, 0.6, 3.35, 0.5 }, from = 0.05, d = 0.035, lift = 0.05 }, -- a crack of fire down the snout
				{ c = "front", on = { 2.35, 0.96, 2.85, 0.6, 3.35, 0.5, 3.6, 0.3, 3.6, 0.22 } }, -- snout
				{ c = "accent", on = { 2.35, 0.96, 2.85, 0.6 }, from = 0.25, to = 0.8, z = 0.4, d = 0.24, lift = 0.05 }, -- eyes, slanting in
				{ c = "accent", on = { 2.35, 0.96, 2.85, 0.6 }, from = 0.55, to = 0.85, z = 0.24, d = 0.12, lift = 0.05 },
				{ c = "shine", on = { 1.8, 1.06, 2.35, 0.96, 2.85, 0.6 }, from = 0.36, to = 0.6, z = 0.32, d = 0.3, lift = 0.08 }, -- heavy brows
				{ c = "dark", on = { 3.35, 0.5, 3.6, 0.3 }, from = 0.2, to = 0.75, z = 0.15, d = 0.1, lift = 0.05 }, -- nostrils
				{ c = "accent", on = { 2.42, 0.12, 2.42, -0.3 }, d = 0.72, lift = 0.1 }, -- fire in the throat
				{ c = "light", on = { 3.55, 0.18, 3.5, -0.08 }, z = 0.36, d = 0.07, lift = 0.04 }, -- tusks
				{ c = "light", on = { 3.5, 0.16, 3.46, 0.0 }, z = 0.2, d = 0.05, lift = 0.04 },
				{ c = "light", on = { 3.5, 0.16, 3.46, 0.02 }, z = 0.07, d = 0.05, lift = 0.04 },
				{ c = "accent", on = { 3.6, -0.02, 3.6, -0.2, 3.2, -0.42 }, from = 0.3, d = 0.3, lift = 0.03 }, -- beard of embers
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
		-- One big fat wheel inside a spinning-top frame, with a winged deck on top that
		-- reaches out front and back.
		wheels = GYRO_WHEELS,
		solidWheels = true,
		hub = "accent",
		shapes = add(bike(GYRO_WHEELS, 0.8, car(GYRO_WHEELS, {
			noArches = true,
			under = {
				-- Stabiliser pods hanging off the wing tips, with their hover glow.
				hull("accent", { -3.0, 1.75, -2.2, 1.85 }, { -3.0, 1.2, -2.75, 1.05, -2.4, 1.05, -2.2, 1.25 }),
				hull("accent", { 2.2, 1.85, 3.0, 1.75 }, { 2.2, 1.25, 2.4, 1.05, 2.75, 1.05, 3.0, 1.2 }),
				{ bar(1.35, 2.2, 1.15, 3.12, 0.13, "accent"), bar(1.0, 3.12, 1.3, 3.18, 0.13, "accent") }, -- bar post
			},
			hull = {
				slim(arc("body", 0.26, 0, 0.45, 1.68, 12, 168, 12), 0.7), -- gyro ring over the wheel
				-- Winged deck: thick over the wheel, tapering to upswept tips.
				hull(
					"body",
					{ -3.4, 2.42, -2.6, 2.2, -1.6, 2.18, -1.2, 2.3, 1.2, 2.3, 1.6, 2.18, 2.6, 2.2, 3.4, 2.42 },
					{ -3.4, 2.36, -2.5, 1.8, -1.2, 1.7, 1.2, 1.7, 2.5, 1.8, 3.4, 2.36 }
				),
			},
			panels = {
				hull("shade", { -2.5, 1.95, -1.2, 1.88, 1.2, 1.88, 2.5, 1.95 }, { -2.5, 1.82, -1.2, 1.72, 1.2, 1.72, 2.5, 1.82 }),
				{
					bar(-3.1, 2.24, -2.5, 2.07, 0.09, "accent"),
					bar(-2.5, 2.07, 2.5, 2.07, 0.09, "accent"),
					bar(2.5, 2.07, 3.1, 2.24, 0.09, "accent"),
					bar(-2.75, 1.6, -2.45, 1.6, 0.08, "dark"), -- pod vents
					bar(-2.75, 1.42, -2.45, 1.42, 0.08, "dark"),
					bar(2.45, 1.6, 2.75, 1.6, 0.08, "dark"),
					bar(2.45, 1.42, 2.75, 1.42, 0.08, "dark"),
				},
			},
			trim = {
				bar(-2.7, 1.12, -2.45, 1.12, 0.12, "light"), -- hover glow
				bar(2.45, 1.12, 2.7, 1.12, 0.12, "light"),
				disc(0, 2.0, 0.42, "dark"), -- power core
				bar(3.05, 2.32, 3.25, 2.37, 0.09, "light"),
				bar(-3.25, 2.37, -3.05, 2.32, 0.09, "tail"),
			},
			badge = { { disc(0, 2.0, 0.26, "light") } },
		})), rider(-0.35, 2.95, 1.15, 3.15, 0.35, 2.35, 0.24)),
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
		rim = "star",
		fade = { 200, 20, 60 },
		solidWheels = true,
		wide = 1.9,
		hub = "accent",
		shapes = car(NOVA_WHEELS, {
			noArches = true,
			under = {
				pair({ bar(-1.2, 1.7, -0.6, 0.3, 0.15, "accent"), bar(-0.3, 1.7, 0.1, 0.5, 0.13, "accent") }, 0.1), -- rocket struts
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
				slim({ tri(-2.75, 2.28, -1.9, 2.85, "br", "body") }, 0.1), -- fin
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
			cabinWidth = 1,
			cabin = { top = { -0.45, 0.62, -0.3, 1.02, 0.1, 1.08, 0.5, 0.88, 1.1, 0.3 }, bottom = { -0.45, 0.4, 1.1, 0.2 } },
			driver = 0.05,
			trim = add({

			}, pair({
				bar(-2.9, 1.98, -3.15, 1.98, 0.18, "light"), -- white-hot core
				bar(2.75, -0.45, 2.95, -0.52, 0.08, "light"),
			}, 0.26)),
			plates = {
				{ c = "screen", on = { 0.12, 1.08, 0.5, 0.9, 1.1, 0.32 }, d = 0.74 }, -- windscreen
				{ c = "top", on = { 1.1, 0.25, 1.9, -0.05, 2.7, -0.35, 3.2, -0.55 } }, -- nose
				{ c = "accent", on = { 1.1, 0.25, 1.9, -0.05, 2.7, -0.35, 3.2, -0.55 }, d = 0.14, lift = 0.035 }, -- stripe
				{ c = "light", on = { 1.9, -0.05, 2.7, -0.35, 3.2, -0.55 }, from = 0.62, to = 0.88, z = 0.32, d = 0.16, lift = 0.04 }, -- headlights
				{ c = "accent", on = { -0.3, 2.24, 0.3, 2.08, 0.6, 1.98 }, from = 0.35 }, -- rocket tip
				{ c = "shadeAccent", on = { -0.3, 1.72, 0.3, 1.88, 0.6, 1.98 }, from = 0.35 },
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
		seeThrough = 0.45,
		-- A ghost bike: see-through, hollow-eyed, its tail torn into trailing wisps.
		wheels = BIKE_WHEELS,
		rim = "turbine",
		hub = "accent",
		shapes = add(bike(BIKE_WHEELS, 0.46, car(BIKE_WHEELS, {
			noArches = true,
			under = {
				{ bar(-1.9, 0, -0.1, 0.45, 0.2, "accent"), bar(1.9, 0, 1.25, 1.45, 0.18, "accent"), bar(1.25, 1.45, 0.95, 1.75, 0.13, "accent") },
				line("accent", 0.12, { -1.4, 0.85, -2.3, 0.72, -3.0, 0.9, -3.6, 0.8 }), -- loose wisps
				line("accent", 0.09, { -1.6, 1.75, -2.4, 1.95, -3.0, 1.85, -3.5, 2.05 }),
			},
			hull = {
				-- Shroud: hooded front, body, then three torn tails.
				hull(
					"body",
					{ -0.6, 1.25, 0.1, 1.42, 0.7, 1.52, 1.3, 1.55, 1.8, 1.3, 2.1, 0.95 },
					{ -0.6, 0.55, -0.1, 0.2, 0.5, 0.1, 1.0, 0.45, 1.5, 0.75, 2.1, 0.9 }
				),
				hull("body", { -3.7, 1.52, -2.7, 1.55, -1.6, 1.38, -0.6, 1.25 }, { -3.7, 1.5, -2.6, 1.32, -1.6, 1.12, -0.6, 0.98 }),
				hull("body", { -3.1, 1.16, -2.2, 1.18, -1.5, 1.05, -0.6, 0.98 }, { -3.1, 1.14, -2.1, 1.0, -1.4, 0.82, -0.6, 0.72 }),
				hull("body", { -2.4, 0.42, -1.6, 0.6, -0.6, 0.72 }, { -2.4, 0.4, -1.5, 0.42, -0.6, 0.5 }),
			},
			panels = {
				hull("dark", { 1.3, 1.25, 1.65, 1.2, 1.85, 1.02 }, { 1.3, 1.1, 1.5, 0.98, 1.85, 1.0 }), -- hollow eye
				{ bar(1.5, 1.1, 1.64, 1.08, 0.09, "light") },
			},
			trim = {
				bar(0.0, 0.5, 0.45, 0.38, 0.07, "light"), -- ribs
				bar(-0.05, 0.72, 0.6, 0.6, 0.07, "light"),
				bar(-0.05, 0.94, 0.75, 0.84, 0.07, "light"),
			},
		})), rider(-0.5, 1.45, 1.0, 1.75, 0.1, 0.35)),
	},
	{
		id = "halo",
		name = "Halo",
		rarity = "Secret",
		price = 0,
		body = { 235, 240, 245 },
		accent = { 255, 215, 120 },
		-- An all-white sport bike with feathered golden wings and a ring over the rider.
		wheels = BIKE_WHEELS,
		rim = "turbine",
		hub = "accent",
		shapes = add(bike(BIKE_WHEELS, 0.5, car(BIKE_WHEELS, {
			noArches = true,
			under = {
				{ bar(-1.9, 0, -0.1, 0.4, 0.22, "accent"), bar(1.9, 0, 1.3, 1.4, 0.18, "accent"), bar(1.3, 1.4, 0.95, 1.75, 0.13, "accent") },
			},
			hull = {
				-- Smooth pearl body, nose to tail.
				hull(
					"body",
					{ -2.3, 1.6, -1.5, 1.42, -0.7, 1.22, -0.2, 1.24, 0.4, 1.48, 0.9, 1.5, 1.5, 1.38, 2.0, 1.12, 2.25, 0.85 },
					{ -2.3, 1.54, -1.4, 1.14, -0.6, 0.75, -0.3, 0.15, 0.1, -0.12, 0.7, -0.12, 1.1, 0.4, 1.6, 0.8, 2.25, 0.82 }
				),
				-- Three feathers, longest on top.
				sides({ bar(-1.0, 1.4, -2.0, 2.05, 0.28, "accent"), bar(-2.0, 2.05, -2.85, 2.48, 0.16, "accent") }, 0.38, 0.1),
				sides({ bar(-1.0, 1.25, -2.0, 1.66, 0.26, "accent"), bar(-2.0, 1.66, -2.85, 1.92, 0.15, "accent") }, 0.38, 0.1),
				sides({ bar(-1.0, 1.1, -1.9, 1.28, 0.24, "accent"), bar(-1.9, 1.28, -2.65, 1.36, 0.14, "accent") }, 0.38, 0.1),
			},
			panels = {
				hull("shade", { -0.42, 0.35, 0.3, 0.2, 1.0, 0.35 }, { -0.42, 0.34, -0.3, 0.17, 0.1, -0.1, 0.7, -0.1, 1.0, 0.27 }),
				sides({
					bar(-2.6, 2.35, -1.4, 1.66, 0.05, "body"), -- feather quills
					bar(-2.6, 1.84, -1.4, 1.42, 0.05, "body"),
					bar(-2.4, 1.33, -1.4, 1.18, 0.05, "body"),
				}, 0.38, 0.14),
				hull("glass", { 0.95, 1.85, 1.25, 1.75, 1.75, 1.3 }, { 0.95, 1.48, 1.75, 1.26 }),
			},
			trim = {
				bar(-0.35, 0.85, 0.5, 0.98, 0.09, "accent"), -- gold line
				bar(0.5, 0.98, 1.5, 0.98, 0.09, "accent"),
				bar(1.85, 1.08, 2.12, 0.92, 0.11, "light"),
				bar(-1.5, 1.38, -0.65, 1.18, 0.1, "accent"), -- seat
			},
		})), add(rider(-0.5, 1.4, 1.0, 1.75, 0.1, 0.35), {
			-- The halo: a flat ring, tipped toward you.
			halo(-0.05, 3.12, 0.65, 3.12, -0.32, 0.1),
			halo(-0.2, 3.04, -0.05, 3.1, -0.17, 0.3),
			halo(0.65, 3.1, 0.8, 3.04, -0.17, 0.3),
			halo(-0.2, 3.04, -0.05, 2.98, 0.17, 0.3),
			halo(0.65, 2.98, 0.8, 3.04, 0.17, 0.3),
			halo(-0.05, 2.96, 0.65, 2.96, 0.32, 0.1),
		})),
	},
	{
		id = "monarch",
		name = "Monarch",
		rarity = "Secret",
		price = 0,
		body = { 110, 40, 170 },
		accent = { 255, 200, 60 },
		-- A royal chariot (no horses): big spoked wheels, a swept gold-trimmed body and a
		-- crowned rider at the rail.
		wheels = CHARIOT_WHEELS,
		rim = "mesh",
		hub = "accent",
		shapes = add(bike(CHARIOT_WHEELS, 1.3, car(CHARIOT_WHEELS, {
			noArches = true,
			under = {
				{ bar(-2.35, 1.8, -2.45, 3.5, 0.09, "accent") }, -- banner pole
				slim(hull("shine", { -3.5, 3.2, -3.2, 3.36, -2.8, 3.3, -2.45, 3.4 }, { -3.5, 2.75, -3.2, 2.92, -2.8, 2.82, -2.45, 2.8 }), 0.06), -- banner
			},
			hull = {
				-- Boat-shaped body, high at both ends.
				hull(
					"body",
					{ -2.75, 2.2, -2.3, 1.95, -1.6, 1.45, -0.6, 1.2, 0.8, 1.25, 1.6, 1.65, 2.3, 2.35, 2.75, 2.65 },
					{ -2.75, 2.1, -2.5, 1.2, -1.9, 0.6, -0.8, 0.35, 0.9, 0.35, 1.9, 0.75, 2.5, 1.7, 2.75, 2.55 }
				),
				-- Gold rim along the top edge, curling at the front.
				slim(line("accent", 0.13, { -2.75, 2.2, -2.3, 1.95, -1.6, 1.45, -0.6, 1.2, 0.8, 1.25, 1.6, 1.65, 2.3, 2.35, 2.75, 2.65, 3.05, 2.6, 3.1, 2.35, 2.9, 2.25 }), 1.42),
				sides({ bar(1.35, 1.5, 1.45, 2.05, 0.1, "accent") }, 0.45, 0.1), slim({ bar(1.3, 2.05, 1.65, 2.05, 0.12, "accent") }, 1), -- rail
			},
			panels = {
				hull("shade", { -2.2, 0.95, -0.8, 0.62, 0.9, 0.62, 2.1, 1.1 }, { -2.2, 0.92, -1.9, 0.65, -0.8, 0.37, 0.9, 0.37, 1.9, 0.78, 2.1, 1.08 }),
				line("accent", 0.06, { -2.1, 1.0, -0.8, 0.66, 0.9, 0.66, 2.0, 1.1 }),
				{ disc(0.05, 0.85, 0.66, "accent") }, -- crest
				{ disc(0.05, 0.85, 0.52, "shade") },
				star("accent", 0.05, 0.85, 0.25),
			},
			trim = {
				disc(-1.35, 0.98, 0.16, "light"), -- jewels
				disc(1.35, 1.05, 0.16, "light"),
				finial(-2.45, 3.55, 0.2),
				bar(2.5, 2.2, 2.6, 2.4, 0.1, "light"),
				bar(-2.55, 1.9, -2.45, 1.6, 0.1, "tail"),
			},
		})), add(rider(-0.15, 2.05, 1.5, 2.05, 0.25, 1.1, 0.22), {
			-- Crown on the rider's helmet.
			crown(box(0.55, 3.5, 0.56, 0.14, "accent"), 0, 0.56),
			crown({ kind = "tri", x = 0.34, y = 3.68, w = 0.14, h = 0.24, corner = "bl", c = "accent" }, -0.24, 0.08),
			crown({ kind = "tri", x = 0.34, y = 3.68, w = 0.14, h = 0.24, corner = "bl", c = "accent" }, 0.24, 0.08),
			crown({ kind = "tri", x = 0.48, y = 3.72, w = 0.14, h = 0.32, corner = "br", c = "accent" }, -0.24, 0.08),
			crown({ kind = "tri", x = 0.48, y = 3.72, w = 0.14, h = 0.32, corner = "br", c = "accent" }, 0.24, 0.08),
			crown({ kind = "tri", x = 0.62, y = 3.72, w = 0.14, h = 0.32, corner = "bl", c = "accent" }, -0.24, 0.08),
			crown({ kind = "tri", x = 0.62, y = 3.72, w = 0.14, h = 0.32, corner = "bl", c = "accent" }, 0.24, 0.08),
			crown({ kind = "tri", x = 0.76, y = 3.68, w = 0.14, h = 0.24, corner = "br", c = "accent" }, -0.24, 0.08),
			crown({ kind = "tri", x = 0.76, y = 3.68, w = 0.14, h = 0.24, corner = "br", c = "accent" }, 0.24, 0.08),
		})),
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
		rim = "claw",
		fade = { 90, 40, 220 },
		solidWheels = true,
		wide = 2.4,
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
			driver = 0.05,
			trim = add({
				bar(0.1, 0.35, 1, 0.25, 0.05, "shine"),
				bar(-0.2, -0.32, 1.05, -0.32, 0.08, "accent"),
			}, pair({
				bar(2.53, 0.38, 2.91, 0.14, 0.09, "light"),
				bar(-2.75, 0.55, -2.75, 0.28, 0.11, "tail"),
			}, 0.26)),
			plates = {
				{ c = "screen", on = { 0.05, 1.33, 1.4, 0.97 }, from = 0.04, to = 0.85, d = 0.74 }, -- windscreen
				{ c = "shadeAccent", on = { 1.4, 0.95, 2.9, 0.45 }, from = 0.05, to = 0.95 }, -- hood
				{ c = "front", on = { 2.0, 0.7, 2.85, 0.32, 3.2, -0.1, 3.2, -0.2, 2.85, -0.42 }, from = 0.45 }, -- nose
				{ c = "accent", on = { 2.62, 0.42, 2.85, 0.32, 3.2, -0.1, 3.2, -0.2, 2.85, -0.42 }, z = 0.04, d = 0.06, lift = 0.05 }, -- the split
				{ c = "light", on = { 2.0, 0.7, 2.85, 0.32, 3.2, -0.1, 3.2, -0.2, 2.85, -0.42 }, from = 0.48, to = 0.66, z = 0.41, d = 0.26, lift = 0.045 }, -- headlights
				{ c = "dark", on = { 2.0, 0.7, 2.85, 0.32, 3.2, -0.1, 3.2, -0.2, 2.85, -0.42 }, from = 0.74, to = 0.96, z = 0.26, d = 0.32, lift = 0.035 }, -- twin intakes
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
		rim = "mesh",
		fade = { 225, 110, 20 },
		solidWheels = true,
		wide = 1.8,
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
			trim = add({
				bar(-1.2, -0.33, 1.3, -0.33, 0.07, "body"),
				bar(-0.75, 0.1, -0.95, 0.75, 0.2, "dark"), -- seat back
			}, pair({
				box(2.6, -0.1, 0.16, 0.12, "light"),
			}, 0.26)),
			plates = {
				{ c = "body", on = { 1.7, 0.42, 2.3, 0.25, 2.85, -0.2, 2.85, -0.3, 2.6, -0.45 }, to = 0.62, d = 0.2, lift = 0.03 }, -- nose stripe
				{ c = "shadeAccent", on = { 1.7, 0.42, 2.3, 0.25, 2.85, -0.2, 2.85, -0.3, 2.6, -0.45 }, from = 0.62 },
				{ c = "light", on = { 1.7, 0.42, 2.3, 0.25, 2.85, -0.2, 2.85, -0.3, 2.6, -0.45 }, from = 0.36, to = 0.54, z = 0.3, d = 0.18, lift = 0.045 }, -- headlights
				{ c = "dark", on = { 1.7, 0.42, 2.3, 0.25, 2.85, -0.2, 2.85, -0.3, 2.6, -0.45 }, from = 0.66, to = 0.9, d = 0.5, lift = 0.035 }, -- grille
			},
		}), rider(-0.35, 0.15, 1.2, 0.72, 1.6, -0.15, 0.24)),
	},
	{
		id = "tandem",
		name = "Plus One",
		rarity = "Secret",
		price = 0,
		body = { 235, 88, 78 },
		accent = { 80, 215, 200 },
		-- A bicycle for two, for riding with friends. The wheels are drawn wider apart
		-- than the physics wheels, like the chopper's.
		wheels = TANDEM_WHEELS,
		hub = "accent",
		shapes = add(add(bike(TANDEM_WHEELS, 0.26, car(TANDEM_WHEELS, {
			noArches = true,
			under = {
				line("accent", 0.1, { -2.6, 0.12, -1.0, 0.24 }), -- chain to the back pedals
				line("accent", 0.1, { -2.6, -0.12, -1.0, -0.24 }),
				line("accent", 0.1, { -1.0, 0.24, 0.95, 0.24 }), -- and on to the front ones
				line("accent", 0.1, { -1.0, -0.24, 0.95, -0.24 }),
			},
			hull = {
				{
					bar(-2.6, 0, -1.62, 1.2, 0.13, "body"), -- stays
					bar(-2.6, 0, -1.0, 0, 0.13, "body"),
					bar(-1.0, 0, -1.7, 1.4, 0.17, "body"), -- seat tubes
					bar(0.95, 0, 0.27, 1.4, 0.17, "body"),
					bar(-1.0, 0, 0.95, 0, 0.2, "body"), -- between the pedals
					bar(-1.58, 1.12, 1.95, 1.28, 0.17, "body"), -- top tube
					bar(-1.0, 0, 0.36, 1.15, 0.14, "body"), -- brace
					bar(0.95, 0, 2.0, 1.1, 0.2, "body"), -- down tube
					bar(1.88, 1.6, 2.1, 0.95, 0.2, "body"), -- head tube
				},
				line("body", 0.14, { 2.1, 0.95, 2.3, 0.5, 2.6, 0 }), -- curved fork
				arc("body", 0.1, -2.6, 0, 1.13, 50, 165, 6), -- mudguards
				arc("body", 0.1, 2.6, 0, 1.13, 35, 125, 5),
				line("accent", 0.12, { 1.88, 1.6, 1.78, 1.92, 2.02, 1.95 }), -- bars
				line("accent", 0.12, { 0.3, 1.3, -0.12, 1.62, -0.25, 1.92 }), -- the back rider's, off the front seat
			},
			panels = {
				{ disc(-1.0, 0, 0.5, "accent"), disc(0.95, 0, 0.5, "accent") }, -- chainrings
				{
					disc(-1.0, 0, 0.26, "dark"),
					disc(0.95, 0, 0.26, "dark"),
					bar(-2.08, 1.48, -1.43, 1.45, 0.17, "shade"), -- saddles
					bar(-0.1, 1.48, 0.55, 1.45, 0.17, "shade"),
				},
			},
			trim = {
				bar(-1.15, 0.3, -0.85, -0.3, 0.08, "light"), -- cranks
				bar(0.8, 0.3, 1.1, -0.3, 0.08, "light"),
				box(-3.65, 0.45, 0.12, 0.2, "tail"),
				disc(2.2, 1.55, 0.26, "light"), -- lamp
			},
		})), rider(-1.73, 1.55, -0.2, 1.93, -0.85, -0.1)), rider(0.25, 1.55, 1.9, 1.9, 1.1, -0.1)),
	},
	{
		id = "oddball",
		name = "Oddball",
		rarity = "Secret",
		price = 0,
		body = { 245, 240, 225 },
		accent = { 255, 90, 190 },
		-- A painted egg on wheels: a bubble car with a zigzag band and spots, and a
		-- round window up top for the driver. Found by hunting the menu's secrets.
		wheels = EGG_WHEELS,
		solidWheels = true,
		wide = 2.4,
		hub = "accent",
		shapes = car(EGG_WHEELS, {
			round = true,
			hull = {
				hull(
					"body",
					{ -2.6, 1.1, -2.5, 1.54, -2.3, 1.84, -2.0, 2.1, -1.6, 2.31, -1.1, 2.47, -0.5, 2.55, 0.1, 2.54, 0.7, 2.46, 1.3, 2.29, 1.8, 2.07, 2.2, 1.81, 2.45, 1.54, 2.6, 1.1 },
					{ -2.6, 1.1, -2.5, 0.66, -2.3, 0.36, -2.0, 0.1, -1.6, -0.11, -1.1, -0.27, -0.5, -0.33, 0.1, -0.33, 0.7, -0.26, 1.3, -0.09, 1.8, 0.13, 2.2, 0.39, 2.45, 0.66, 2.6, 1.1 }
				),
			},
			panels = {
				-- Shadow along the belly.
				hull(
					"shade",
					{ -2.3, 0.44, -1.6, 0.1, -0.5, -0.02, 0.7, 0.04, 1.8, 0.3, 2.2, 0.52 },
					{ -2.3, 0.36, -1.6, -0.11, -0.5, -0.33, 0.7, -0.26, 1.8, 0.13, 2.2, 0.39 }
				),
				add(line("accent", 0.13, { -2.35, 0.8, -1.95, 1.05, -1.55, 0.8, -1.15, 1.05, -0.75, 0.8, -0.35, 1.05, 0.05, 0.8, 0.45, 1.05, 0.85, 0.8, 1.25, 1.05, 1.65, 0.8, 2.05, 1.05, 2.4, 0.82 }), {
					disc(-1.55, 0.35, 0.24, "accent"), -- spots
					disc(-0.55, 0.22, 0.2, "accent"),
					disc(0.55, 0.24, 0.24, "accent"),
					disc(1.55, 0.42, 0.2, "accent"),
					disc(-1.95, 1.55, 0.22, "accent"),
					disc(-1.4, 1.85, 0.18, "accent"),
				}),
				line("shine", 0.07, { -2.05, 1.85, -1.6, 2.12, -1.15, 2.27 }), -- gleam on the shell
			},
			cabinWidth = 1,
			cabin = {
				top = { -0.9, 2.21, -0.5, 2.25, 0.1, 2.24, 0.7, 2.16, 1.1, 2.06, 1.4, 1.94 },
				bottom = { -0.9, 1.32, 1.4, 1.32 },
			},
			driver = 0.35,
			trim = add({
				bar(-0.95, 1.3, 1.45, 1.3, 0.08, "accent"), -- window rim
				bar(-0.9, -0.2, 0.9, -0.2, 0.07, "accent"), -- glow strip
			}, pair({
				bar(2.38, 1.05, 2.55, 1.2, 0.13, "light"),
				bar(-2.55, 1.0, -2.5, 1.3, 0.11, "tail"),
			}, 0.26)),
			plates = {
				{ c = "screen", on = { 1.3, 2.29, 1.8, 2.07, 2.2, 1.81 }, from = 0.04, to = 0.9, d = 0.66 }, -- windscreen
				{ c = "accent", on = { 2.2, 1.81, 2.45, 1.54, 2.6, 1.1 }, from = 0.15, to = 0.55 }, -- painted nose band
				{ c = "light", on = { 2.45, 1.54, 2.6, 1.1 }, from = 0.25, to = 0.8, z = 0.27, d = 0.22, lift = 0.045 }, -- headlights
				{ c = "dark", on = { 2.6, 1.1, 2.45, 0.66, 2.2, 0.39 }, from = 0.15, to = 0.6, d = 0.4, lift = 0.035 }, -- mouth
			},
		}),
	},
}

local byId: { [string]: Vehicle } = {}
for _, v in LIST do
	assert(byId[v.id] == nil, `duplicate vehicle id {v.id}`)
	byId[v.id] = v
end
assert(byId[Vehicles.STARTER_ID], "starter vehicle missing")

-- Every ride, without the recolors: those are listed apart, so that nothing that goes through
-- the rides (the shop, box odds, totals) counts one as a ride of its own by accident.
Vehicles.LIST = LIST

local recolors: { Vehicle } = {}
local recolorByRide: { [string]: Vehicle } = {}
for _, v in LIST do
	local paint = Recolors.BY_RIDE[v.id]
	if paint then
		local r = table.clone(v)
		r.id = `{v.id}-{paint.key}`
		r.name = paint.name
		r.body, r.accent, r.rims = paint.body, paint.accent, paint.rims
		r.fade = paint.fade
		r.leathers = paint.leathers or v.leathers
		r.recolorOf = v.id
		assert(byId[r.id] == nil, `duplicate vehicle id {r.id}`)
		byId[r.id] = r
		recolorByRide[v.id] = r
		table.insert(recolors, r)
	end
end
Vehicles.RECOLORS = recolors

-- The recolor of a ride, if it has one.
function Vehicles.recolorOf(id: string): Vehicle?
	return recolorByRide[id]
end

-- The ride an id is a recolor of, or the id itself.
function Vehicles.baseId(id: string): string
	local v = byId[id]
	return v and v.recolorOf or id
end

-- Any ride or recolor.
function Vehicles.get(id: string): Vehicle?
	return byId[id]
end

return Vehicles
