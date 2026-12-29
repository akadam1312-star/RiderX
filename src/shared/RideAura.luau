--!strict
-- What the legendaries wear all the time, not only while phasing: a few little things that
-- come off the ride, in the colours of its wheel fire (shared/FireColors).
--  * coil (Vortex GT): a small whirl of air behind it.  * gems (Violet Regent): cut stones go round it.
--  * plumes (Aurora Plume): white feathers drift off it. * moon (Moonliner): a crescent and stars follow it.
--  * blades (Shadow Ronin): the glint of a sword, here     * petals (Sakura Drift): cherry blossom
--    and there, and sparks off it.                         falls from it.
--  * glints (Sunlance): sparkles run along it.          * souls (Grim Sleigh): little marsh lights.
--  * notes (Bassline): music comes out of it.           * icing (Gingerdread): sugar stars.
--  * embers (Cinder Rally) and grains (Dune Baron).   * orbits (Apogee): small planets go round it.
--  * storm (Thunderhead): a little thundercloud rains on whoever is behind, and strikes when
--    it lands a perfect flip.
--  * jellies (Medusa): little jellyfish swim after it through bubbles.
--  * rime (Absolute Zero): ice grows on it and snaps off, among snowflakes; a perfect landing
--    throws up a crown of crystals.
--  * relic (Temple Colossus): a broken stone wheel hangs behind it and turns in heavy clicks.
-- Those are small on purpose: at most SMALL strokes, close to the car.
--
-- One ride is the exception. Maple Drift, the Sakura's rare recolor, has the grandest aura in
-- the game, a whole autumn of it. It is built the way good auras are:
--  * something with a clear shape at the back: a crest of light with a wreath of maple leaves,
--    turning slowly behind the car like a low sun (behind the road too, so that reads on top);
--  * something that goes round it in depth: streaks of wind, leaves riding on them;
--  * something that streams away: a tail of leaves along the path it took, over a silk trail;
--  * light on the car itself: a golden edge with a gleam that runs round it.
-- It breathes: every few seconds a wave of gold goes out from the car and every leaf it
-- passes lights up. And it answers the rider: spinning whips the wind up, a flame chain and
-- the phase make all of it grow, a perfect landing bursts it open.
--
-- Pure maths so it can be tested headless; client/BikeView draws the strokes, client/AuraModels
-- makes the shapes.

local AuraShapes = require("./AuraShapes")
local FireColors = require("./FireColors")
local Kit = require("./SpiritKit")
local RideTrail = require("./RideTrail")
local Vehicles = require("./Vehicles")

export type Style =
	"coil" | "glints" | "embers" | "grains" | "gems" | "moon" | "orbits" | "petals" | "souls" | "icing" | "storm" | "plumes" | "blades" | "notes" | "jellies" | "rime" | "relic"
	| "maple"
export type Stroke = Kit.Stroke
-- One line of the ride's silhouette, in studs from its middle.
export type Edge = { x: number, y: number, angle: number, len: number }

export type State = {
	style: Style,
	strokes: { Stroke }, -- always the same number, in the same order
	shown: boolean,
	time: number,
	level: number, -- 0..1: how far it has come out
	reach: number, -- how far in front of (and behind) the ride's middle it is drawn
	edges: { Edge },
	flow: number, -- a clock that runs faster when the ride is wilder: what everything moves by
	turned: number, -- how far the winds have gone round, radians
	surge: number, -- 0..1: how wild it is: phasing, or a chain of flips
	whirl: number, -- 0..1: how fast it is spinning in the air
	speed: number, -- smoothed, studs a second
	lean: number, -- smoothed direction of the road under it
	flares: { { at: number, power: number } }, -- perfect landings
	-- Where it has been, a point every STEP studs, in a ring.
	px: { number },
	py: { number },
	pa: { number },
	newest: number,
	count: number,
	x: number?,
	y: number,
	angle: number,
}

local RideAura = {}

-- By ride id; a recolor wears what its ride wears, unless it has one of its own.
RideAura.STYLES = {
	vortex = "coil",
	aurora = "plumes",
	shadow = "blades",
	sunlance = "glints",
	riptide = "notes",
	cinder = "embers",
	dunebaron = "grains",
	regent = "gems",
	moonliner = "moon",
	apogee = "orbits",
	sakura = "petals",
	["sakura-maple"] = "maple",
	medusa = "jellies",
	absolutezero = "rime",
	colossus = "relic",
	grimsleigh = "souls",
	gingerdread = "icing",
	thunderhead = "storm",
} :: { [string]: Style }

RideAura.SMALL = 16 -- strokes in an ordinary legendary's
RideAura.REACH = 10 -- studs from the ride's middle: nothing of those is ever further out
RideAura.GRAND = 300 -- strokes in the maple's, for the biggest outline
RideAura.GRAND_LOW = 90 -- with low graphics
RideAura.GRAND_REACH = 26

local PI, TAU = math.pi, 2 * math.pi
local MIDDLE = 0.25 -- height of the middle of a car, from the ride's own middle
local STEP = 0.5
local POINTS = 56
local TELEPORT = 20
local BEHIND_TRACK = -2.7
local FLARE_LIFE = 1.1

function RideAura.styleOf(rideId: string): Style?
	return RideAura.STYLES[rideId] or RideAura.STYLES[Vehicles.baseId(rideId)]
end

-- The one that outshines the others: it does without its ride's phase effect.
function RideAura.isGrand(style: Style?): boolean
	return style == "maple"
end

type RGB = { number }
local MAPLE: { [string]: RGB } = {
	deep = { 150, 10, 24 },
	accent = { 232, 40, 20 },
	fine = { 255, 112, 16 },
	bone = { 255, 188, 58 },
	night = { 34, 4, 16 },
	hot = { 255, 240, 196 }, -- what the wave of light turns them to
}

-- A ride's paint as bare stone: its effects are cut from the same rock.
function RideAura.stone(rideId: string): RGB
	local spec = Vehicles.get(rideId)
	local c = if spec then spec.body else { 128, 128, 128 }
	local k = 0.86 * Vehicles.glowScale(c)
	return { c[1] * k, c[2] * k, c[3] * k }
end

-- The colours its strokes ask for, 0..255.
function RideAura.palette(rideId: string): { [string]: RGB }
	if RideAura.isGrand(RideAura.styleOf(rideId)) then
		return MAPLE
	end
	local fire = FireColors.get(rideId)
	local main, tip = if fire then fire.main else { 255, 255, 255 }, if fire then fire.tip else { 255, 255, 255 }
	local function pale(c: RGB, by: number): RGB
		return { c[1] + (255 - c[1]) * by, c[2] + (255 - c[2]) * by, c[3] + (255 - c[3]) * by }
	end
	if RideAura.styleOf(rideId) == "relic" then
		return { accent = main, fine = pale(tip, 0.15), bone = pale(main, 0.45), hot = pale(main, 0.9), hide = RideAura.stone(rideId) }
	end
	return { accent = main, fine = pale(tip, 0.15), bone = pale(main, 0.7), hot = pale(main, 0.9), deep = tip }
end

-- The silk that trails behind the maple the whole time (client/Wake).
RideAura.SILK = {
	strands = {
		{ y = 0.72, half = 0.03, weave = "wave", swing = 0.42, long = 15, at = 0, life = 0.17, clear = 0.05, white = 0.45, ends = 0, color = "main", detail = false },
		{ y = 0.72, half = 0.012, weave = "wave", swing = 0.42, long = 15, at = 0, span = 0.17, life = 0.17, clear = 0.4, white = 0, ends = 0, color = "tip", detail = false },
		{ y = 0.5, half = 0.025, weave = "wave", swing = 0.4, long = 19, at = 0.5, life = 0.14, clear = 0.15, white = 0.25, ends = 0, color = "main", detail = false },
		{ y = 0.5, half = 0.012, weave = "wave", swing = 0.4, long = 19, at = 0.5, span = 0.15, life = 0.14, clear = 0.45, white = 0, ends = 0, color = "main", detail = true },
	},
	mote = nil,
} :: RideTrail.Style

---------------------------------------------------------------------------------------

local function hash(i: number, k: number): number
	local v = math.sin(i * 91.17 + k * 47.31) * 24634.6345
	return v - math.floor(v)
end

local function swell(u: number): number
	return math.sin(PI * math.clamp(u, 0, 1))
end

local smooth = Kit.smooth

-- Gone at both ends of its life, full in between.
local function live(u: number, fadeIn: number, fadeOut: number): number
	return math.min(smooth(u / fadeIn), smooth((1 - u) / fadeOut))
end

-- The ride's place and turn `d` studs back along the way it came.
local function past(s: State, d: number): (number, number, number)
	local x, y, a = s.x or 0, s.y, s.angle
	local left = d
	for i = 0, s.count - 1 do
		local k = (s.newest - 1 - i) % POINTS + 1
		local nx, ny, na = s.px[k], s.py[k], s.pa[k]
		local dx, dy = nx - x, ny - y
		local far = math.sqrt(dx * dx + dy * dy)
		if far >= left and far > 0 then
			local t = left / far
			return x + dx * t, y + dy * t, a + (na - a) * t
		end
		left -= far
		x, y, a = nx, ny, na
	end
	-- It hasn't come that far yet.
	return x - math.cos(s.lean) * left, y - math.sin(s.lean) * left, a
end

type Sheet = { s: State, n: number }

local function take(p: Sheet, tint: Kit.Tint, detail: boolean?): Stroke
	p.n += 1
	local o = p.s.strokes[p.n]
	if not o then
		o = { x = 0, y = 0, z = 0, angle = 0, len = 0.1, width = 0.1, alpha = 0, tint = tint, detail = detail == true } :: Stroke
		p.s.strokes[p.n] = o
	end
	return o
end

local function light(p: Sheet, o: Stroke, alpha: number)
	local a = math.clamp(alpha, 0, 1) * p.s.level
	o.alpha = if a < 0.02 then 0 else a
end

-- One of shared/AuraShapes, `size` from its middle to its edge.
local function shape(p: Sheet, name: AuraShapes.Name, tint: Kit.Tint, x: number, y: number, z: number, size: number, angle: number, alpha: number, detail: boolean?): Stroke
	local o = take(p, tint, detail)
	o.shape = name
	o.x, o.y, o.z, o.angle = x, y, z, angle
	o.len = math.max(size, 0.01)
	o.width = o.len
	light(p, o, alpha)
	return o
end

local function dot(p: Sheet, tint: Kit.Tint, x: number, y: number, z: number, size: number, alpha: number, detail: boolean?)
	local o = take(p, tint, detail)
	o.round = true
	o.x, o.y, o.z = x, y, z
	o.len, o.width = size, size
	light(p, o, alpha)
end

-- Something that comes off the ride at (ox, oy) on it and is left behind: where it is `u` of
-- the way through its life, `length` studs back at the end of it. It rises by `lift`.
local function shed(s: State, u: number, ox: number, oy: number, length: number, lift: number): (number, number)
	local x, y, a = past(s, length * u ^ 1.25)
	local c, sn = math.cos(a), math.sin(a)
	return x + ox * c - oy * sn, y + ox * sn + oy * c + lift * u
end

-- How far things are left behind: they blow away further the faster it goes.
local function wake(s: State, short: number, long: number): number
	return short + (long - short) * math.clamp(s.speed / 100, 0, 1)
end

-- Which life the `i`th of `n` is on, and how far through it is.
local function turnOf(s: State, i: number, n: number, life: number): (number, number)
	local beat = s.flow / life + i / n
	return beat % 1, math.floor(beat) * n + i
end

type Painter = (s: State, p: Sheet, x: number, y: number) -> ()
local PAINT: { [Style]: Painter } = {}

function PAINT.coil(s, p)
	local far = -0.4 * s.reach
	for i = 1, 4 do
		local u = (i - 1) / 3
		local x, y = shed(s, 1, -2.75, 0.2, 0.4 + wake(s, 0.5, 1.1) * i, 0)
		local o = shape(p, "swoosh", if i % 2 == 0 then "fine" else "accent", x, y, far, 1.3 - 0.22 * i, s.lean, 0.85 - 0.4 * u, i == 4)
		o.turnY = 1.05 -- seen half from the side
		o.roll = -9 * s.flow - 1.9 * i
	end
	for i = 1, 5 do
		local u, roll = turnOf(s, i, 5, 0.9)
		local a = TAU * hash(roll, 1) - 9 * u
		local x, y = shed(s, u, -2.6, 0.2 + 0.75 * (1 - 0.4 * u) * math.sin(a), wake(s, 1.6, 4.5), 0)
		shape(p, "star", "bone", x, y, far, 0.17, 0, 0.8 * live(u, 0.2, 0.5), i > 3)
	end
end

-- Twinkles: each comes and goes where it is and drifts off.
local function twinkles(s: State, p: Sheet, n: number, name: AuraShapes.Name, size: number, lift: number, tints: { Kit.Tint }, up: number?)
	for i = 1, n do
		local u, roll = turnOf(s, i, n, 1.5)
		local ox = -2.7 + 4.2 * hash(roll, 1)
		local oy = 0.55 + 0.75 * swell((ox + 3.2) / 5.2) + 0.25 * hash(roll, 2) + (up or 0)
		local x, y = shed(s, u, ox, oy, wake(s, 0.2, 4), lift * (0.6 + 0.6 * hash(roll, 3)))
		x += 0.12 * math.sin(4 * s.flow + 2 * i)
		local gleam = 0.7 + 0.3 * math.sin(11 * s.flow + 2.4 * i)
		shape(p, name, tints[roll % #tints + 1], x, y, -0.4 * s.reach, size * (0.7 + 0.6 * hash(roll, 4)) * gleam, 0, live(u, 0.15, 0.45) * gleam, i > n * 0.6)
	end
end

-- Leaves and petals turn over as they fall.
local function tumble(o: Stroke, t: number, k: number)
	o.turnX = 2.3 * t * (0.6 + 0.6 * hash(k, 11)) + TAU * hash(k, 12)
	o.turnY = 0.7 * math.sin(1.7 * t + 5 * hash(k, 13))
end

function PAINT.plumes(s, p)
	for i = 1, 8 do
		local u, roll = turnOf(s, i, 8, 2)
		local x, y = shed(s, u, -3.6 + 2.2 * hash(roll, 1), 0.9 + 1.5 * hash(roll, 2), wake(s, 0.8, 5.5), -0.9)
		-- It rocks from side to side on its way down.
		local rock = math.sin(5 * u + roll)
		x += 0.4 * u * rock
		local o = shape(p, "feather", if i % 3 == 0 then "accent" else "bone", x, y, -0.4 * s.reach, 0.68 + 0.2 * hash(roll, 3), s.lean + PI + 0.7 * rock + 0.8 * (hash(roll, 4) - 0.5), live(u, 0.08, 0.3), i > 5)
		o.heat = 0.3
		o.turnX = 0.7 * math.sin(4 * u + 3 * roll)
	end
	twinkles(s, p, 7, "star", 0.34, 0.9, { "bone", "accent", "fine" })
end

function PAINT.blades(s, p)
	local x0, y0, a = past(s, 0)
	local c, sn = math.cos(a), math.sin(a)
	for i = 1, 4 do
		local u, roll = turnOf(s, i, 4, 1.7)
		local v = math.clamp(u / 0.3, 0, 1) -- a quick cut, then a rest
		local tilt = (0.35 + 0.5 * hash(roll, 1)) * (if roll % 2 == 0 then 1 else -1)
		local slide = 1.4 * (v - 0.5)
		local ox = -1.6 + 3.4 * hash(roll, 2) + slide * math.cos(tilt)
		local oy = 0.5 + 0.9 * hash(roll, 3) + slide * math.sin(tilt)
		local o = shape(p, "slash", if i % 2 == 0 then "bone" else "accent", x0 + ox * c - oy * sn, y0 + ox * sn + oy * c, s.reach * (if i % 2 == 0 then 1.05 else -0.4), 0.5 + 0.85 * swell(v), a + tilt, swell(v) ^ 0.5, i == 4)
		o.heat = 0.6 * swell(v)
	end
	for i = 1, 9 do
		local u, roll = turnOf(s, i, 9, 0.75)
		local x, y = shed(s, u, -2.8 + 1.2 * hash(roll, 1), -0.1 + 1.1 * hash(roll, 2), wake(s, 1, 5), 1.1 * (hash(roll, 3) - 0.35))
		local o = take(p, if roll % 3 == 0 then "bone" elseif roll % 3 == 1 then "accent" else "fine", i > 5)
		o.x, o.y, o.z, o.angle, o.len, o.width = x, y, -0.4 * s.reach, s.lean + 0.7 * (0.35 - hash(roll, 3)), 0.5 * (1 - 0.5 * u), 0.07
		light(p, o, live(u, 0.1, 0.6))
	end
end

function PAINT.glints(s, p)
	local x0, y0, a = past(s, 0)
	local c, sn = math.cos(a), math.sin(a)
	-- A gleam runs along the bodywork from the tail to the nose, then waits.
	local u = (s.flow / 2.2) % 1 * 2.4
	local ox = -2.9 + 5.8 * u
	local oy = 0.45 + 0.8 * swell((ox + 2.9) / 5.2)
	local gleam = shape(p, "star", "bone", x0 + ox * c - oy * sn, y0 + ox * sn + oy * c, s.reach + 0.1, 0.75 * swell(u), a + 0.4 * u, swell(u) ^ 0.6)
	gleam.heat = 0.5
	twinkles(s, p, 8, "star", 0.4, 0.7, { "bone", "accent", "accent" })
end

function PAINT.notes(s, p)
	-- Everything on it keeps time: two beats a second.
	local beat = math.exp(-5 * (2 * s.flow % 1))
	for i = 1, 6 do
		local u, roll = turnOf(s, i, 6, 1.5)
		local x, y = shed(s, u, -3 + 2.4 * hash(roll, 1), 1.9 + 0.5 * hash(roll, 2), wake(s, 0.8, 5.5), 1.2)
		y += 0.22 * math.sin(7 * u + 2 * roll)
		local o = shape(p, "note", if i % 3 == 0 then "bone" elseif i % 3 == 1 then "accent" else "fine", x, y, -0.4 * s.reach, (0.4 + 0.14 * hash(roll, 3)) * (1 + 0.2 * beat), 0.3 * math.sin(6 * u + roll), live(u, 0.15, 0.4), i > 4)
		o.heat = 0.5 * beat
	end
	-- Sound going out from both speakers.
	local x0, y0, a = past(s, 0)
	local c, sn = math.cos(a), math.sin(a)
	for i = 1, 4 do
		local u = (2 * s.flow + (if i > 2 then 0.5 else 0)) % 1
		local ox = if i % 2 == 0 then -2.62 else -1.43
		shape(p, "ring", if i > 2 then "accent" else "bone", x0 + ox * c - 1.32 * sn, y0 + ox * sn + 1.32 * c, s.reach + 0.05, 0.3 + 0.55 * u, 0, 0.9 * live(u, 0.15, 0.7), i > 2)
	end
	for i = 1, 5 do
		local u, roll = turnOf(s, i, 5, 0.9)
		local x, y = shed(s, u, -2.8, 0.2 + 1.4 * hash(roll, 1), wake(s, 0.8, 5), 0.4)
		dot(p, if i % 2 == 0 then "bone" else "accent", x, y, -0.4 * s.reach, 0.13, 0.9 * live(u, 0.15, 0.5), i > 3)
	end
end

function PAINT.embers(s, p)
	for i = 1, 12 do
		local u, roll = turnOf(s, i, 12, 1.05)
		local x, y = shed(s, u, -2.9 + 1.6 * hash(roll, 1), 0.1 + 0.8 * hash(roll, 2), wake(s, 0.7, 5), 1.7 * (0.4 + 0.6 * hash(roll, 3)))
		x += 0.2 * math.sin(6 * u + roll)
		local lit = live(u, 0.12, 0.6)
		if i <= 6 then
			local o = shape(p, "flame", if roll % 2 == 0 then "accent" else "fine", x, y, -0.4 * s.reach, 0.46 * (1 - 0.6 * u), s.lean + math.clamp(s.speed / 100, 0, 1) * 1.1 + 0.3 * math.sin(7 * u + i), lit, i > 4)
			o.heat = 0.6 * (1 - u) ^ 2
		else
			dot(p, "bone", x, y, -0.4 * s.reach, 0.11 * (1 - 0.5 * u), lit, i > 9)
		end
	end
end

function PAINT.grains(s, p)
	for i = 1, 16 do
		local u, roll = turnOf(s, i, 16, 0.95)
		-- Thrown up in a curl behind the back wheel.
		local curl = 2.6 * u + 0.5 * hash(roll, 1)
		local x, y = shed(s, u, -2.3, -0.55, wake(s, 1, 4.6), 0)
		local r = 0.25 + 0.95 * u
		x -= r * math.sin(curl) * 0.7
		y += r * (1 - math.cos(curl)) * (0.5 + 0.4 * hash(roll, 2))
		local lit = live(u, 0.1, 0.55)
		if i > 13 then
			shape(p, "star", "bone", x, y, -0.4 * s.reach, 0.22, 0, lit, true)
		else
			dot(p, if roll % 3 == 0 then "fine" else "accent", x, y, -0.4 * s.reach, 0.13 + 0.12 * hash(roll, 3), lit, i > 8)
		end
	end
end

-- A point of a circle `r` wide lying round the car, its far side `tilt` higher than level.
local function around(s: State, a: number, r: number, tilt: number, lean: number): (number, number, number)
	local x, up = r * math.cos(a), r * math.sin(a) * math.sin(tilt)
	local c, sn = math.cos(lean), math.sin(lean)
	return (s.x or 0) + x * c - up * sn, s.y + MIDDLE + x * sn + up * c, -r * math.sin(a) * math.cos(tilt)
end

function PAINT.gems(s, p)
	for i = 1, 5 do
		local a = -1.5 * s.flow + i / 5 * TAU
		local x, y, z = around(s, a, 3.5, 0.3, s.lean)
		local o = shape(p, "gem", if i % 2 == 0 then "fine" else "accent", x, y + 0.3 + 0.1 * math.sin(2.4 * s.flow + 2 * i), 0.6 * z, 0.42, 0.12 * math.sin(2 * s.flow + i), if z > 0 then 0.95 else 0.7)
		o.turnY = 0.9 * math.sin(1.9 * s.flow + i)
		local shine = 0.8 * math.max(0, math.sin(2.1 * s.flow + 1.3 * i)) ^ 12
		o.heat = shine
		-- A twinkle on each as it catches the light.
		shape(p, "star", "bone", x + 0.12, y + 0.45, 0.6 * z + 0.1, 0.45 * shine, 0, shine, i > 3)
	end
end

function PAINT.moon(s, p)
	local x, y = shed(s, 1, -4.1, 3.3, wake(s, 0.3, 1.2), 0) -- off the airship's tail
	y += 0.12 * math.sin(1.9 * s.flow)
	shape(p, "crescent", "bone", x, y, -0.4 * s.reach, 0.46, 0.5 + 0.12 * math.sin(1.3 * s.flow), 0.95)
	twinkles(s, p, 9, "star", 0.4, 0.6, { "bone", "accent", "fine" }, 1.4)
end

-- Three planets on orbits of their own, each drawing a piece of its path behind it. A perfect
-- landing throws them wide for a moment.
local PLANETS = {
	{ shape = "saturn", tint = "bone", r = 3.7, rate = 1.15, tilt = 0.3, size = 0.62, at = 0, tail = 5 },
	{ shape = "globe", tint = "fine", r = 3.1, rate = 1.7, tilt = 0.42, size = 0.3, at = 2.4, tail = 5 },
	{ shape = "globe", tint = "accent", r = 4.4, rate = 0.85, tilt = 0.22, size = 0.22, at = 4.3, tail = 0 },
}
local ARC = 0.17 -- radians of its path in each piece of a tail

function PAINT.orbits(s, p)
	local flare = 0
	for _, f in s.flares do
		local age = s.time - f.at
		flare = math.max(flare, f.power * smooth(age / 0.16) * smooth(1 - age / FLARE_LIFE))
	end
	for i, w in PLANETS do
		local a = w.at - w.rate * s.flow
		local r = w.r * (1 + 0.3 * flare)
		local function at(b: number): (number, number, number)
			local x, y, z = around(s, b, r, w.tilt, s.lean + 0.1)
			return x, y + 0.7, 0.6 * z
		end
		local x, y, z = at(a)
		local o = shape(p, w.shape :: AuraShapes.Name, w.tint :: Kit.Tint, x, y, z, w.size * (1 + 0.1 * z / r), s.lean + 0.35, 1)
		o.heat = 0.08 + 0.5 * flare
		for k = 1, w.tail do
			local x0, y0 = at(a + ARC * (k - 0.7))
			local x1, y1, z1 = at(a + ARC * (k + 0.3))
			local left = 1 - (k - 1) / w.tail
			local l = take(p, if i == 2 then "fine" else "accent", k > 2)
			l.x, l.y, l.z = (x0 + x1) / 2, (y0 + y1) / 2, z1 - 0.1
			l.angle, l.len, l.width = math.atan2(y1 - y0, x1 - x0), math.sqrt((x1 - x0) ^ 2 + (y1 - y0) ^ 2) + 0.06, 0.02 + 0.06 * left
			light(p, l, 0.8 * left)
		end
	end
	twinkles(s, p, 3, "star", 0.36, 0.6, { "bone", "fine" })
end

function PAINT.petals(s, p)
	for i = 1, 12 do
		local u, roll = turnOf(s, i, 12, 1.5)
		local x, y = shed(s, u, -2.9 + 4 * hash(roll, 1), 0.5 + 0.7 * hash(roll, 2), wake(s, 0.8, 6), 0.5 - 1.1 * u)
		x += 0.35 * u * math.sin(5 * u + roll)
		y += 0.22 * math.sin(6 * u + 2 * roll)
		local o = shape(p, "petal", if roll % 3 == 0 then "bone" elseif roll % 3 == 1 then "accent" else "fine", x, y, -0.4 * s.reach, 0.42 + 0.2 * hash(roll, 3), 5 * u * (if roll % 2 == 0 then 1 else -1) + roll, live(u, 0.12, 0.35), i > 7)
		tumble(o, 3 * u, roll)
	end
end

function PAINT.souls(s, p)
	for i = 1, 3 do
		local x, y = shed(s, 1, -2.6 - 0.35 * i, 0.15 + 0.55 * i, wake(s, 0.2, 0.8) * i, 0)
		y += 0.2 * math.sin(2.3 * s.flow + 2.1 * i)
		x += 0.12 * math.sin(1.7 * s.flow + 1.3 * i)
		local size = 0.46 - 0.05 * i + 0.03 * math.sin(9 * s.flow + i)
		local bend = math.clamp(s.speed / 100, 0, 1) * 1.15 + s.lean + 0.15 * math.sin(5 * s.flow + i)
		shape(p, "flame", "accent", x, y, -0.45 * s.reach, size, bend, 0.75)
		local heart = shape(p, "flame", "bone", x + 0.03, y - 0.06, -0.4 * s.reach, size * 0.5, bend, 0.95)
		heart.heat = 0.4
	end
	for i = 1, 6 do
		local u, roll = turnOf(s, i, 6, 1.1)
		local x, y = shed(s, u, -2.8, 0.3 + 1.2 * hash(roll, 1), wake(s, 0.8, 4), 0.7)
		dot(p, if i % 2 == 0 then "accent" else "fine", x, y, -0.4 * s.reach, 0.1, 0.85 * live(u, 0.2, 0.5), i > 3)
	end
end

-- Clear of the arms the ride itself trails: over them, and under them.
local PLACES = { { -3.5, 2.75 }, { -4.2, 0.35 }, { -5.5, 1.9 } }

function PAINT.jellies(s, p)
	local fast = math.clamp(s.speed / 100, 0, 1)
	-- They swim top first: upwards when the ride stands still, after it when it goes.
	for i = 1, 3 do
		local beat = (s.flow / 1.15 + 0.37 * i) % 1
		-- A quick squeeze that shoots it on, then a long glide in which it opens again.
		local squeeze = if beat < 0.28 then smooth(beat / 0.28) else 1 - smooth((beat - 0.28) / 0.72)
		local size = 0.86 - 0.12 * i
		local x, y = shed(s, 1, PLACES[i][1] + 0.3 * squeeze, PLACES[i][2], wake(s, 0, 0.5) * i, 0)
		y += 0.16 * math.sin(1.3 * s.flow + 2.2 * i) + 0.12 * squeeze * (1 - fast)
		local way = s.lean - (0.35 + 0.85 * fast) + 0.12 * math.sin(1.1 * s.flow + 2 * i)
		local far = -(0.4 + 0.05 * i) * s.reach
		local arms = shape(p, "arms", if i == 2 then "accent" else "fine", x, y, far - 0.05, size * (1.5 - 0.2 * squeeze), way + 0.16 * math.sin(2.6 * s.flow + 2 * i - 1), 0.85, i == 3)
		arms.turnY = 0.6 * math.sin(1.9 * s.flow + i)
		local bell = shape(p, "jelly", if i == 2 then "fine" else "accent", x, y, far, size, way, 0.95, i == 3)
		bell.turnY = 0.25 + 0.65 * squeeze -- narrower as it squeezes
		bell.heat = 0.1 + 0.45 * squeeze
	end
	for i = 1, 6 do
		local u, roll = turnOf(s, i, 6, 1.5)
		local x, y = shed(s, u, -2.8 + 3.4 * hash(roll, 1), 0.4 + 0.9 * hash(roll, 2), wake(s, 0.2, 4.2), 1.5)
		x += 0.12 * math.sin(7 * u + roll)
		shape(p, "bubble", if roll % 2 == 0 then "bone" else "fine", x, y, -0.4 * s.reach, (0.13 + 0.12 * hash(roll, 3)) * (0.7 + 0.5 * u), 0, 0.9 * live(u, 0.15, 0.2), i > 3)
	end
	-- Specks that light up one after another, the way the sea glows at night.
	for i = 1, 4 do
		local u, roll = turnOf(s, i, 4, 1.2)
		local x, y = shed(s, u, -3 + 3.6 * hash(roll, 1), 0.3 + 1.3 * hash(roll, 2), wake(s, 0.2, 4), 0.3)
		dot(p, "bone", x, y, -0.4 * s.reach, 0.12, swell(u) ^ 2, i > 2)
	end
end

function PAINT.icing(s, p)
	for i = 1, 13 do
		local u, roll = turnOf(s, i, 13, 1.25)
		local x, y = shed(s, u, -2.8 + 3 * hash(roll, 1), 0.6 + 0.6 * hash(roll, 2), wake(s, 0.8, 5.5), 0.5 - 1.2 * u)
		local lit = live(u, 0.12, 0.35)
		local tint: Kit.Tint = if roll % 3 == 0 then "bone" elseif roll % 3 == 1 then "accent" else "fine"
		local spin = 6 * u * (if roll % 2 == 0 then 1 else -1) + roll
		if i <= 7 then
			shape(p, "candy", tint, x, y, -0.4 * s.reach, 0.36 + 0.12 * hash(roll, 3), spin, lit, i > 5)
		else
			local o = take(p, tint, i > 10)
			o.x, o.y, o.z, o.angle, o.len, o.width = x, y, -0.4 * s.reach, spin, 0.28, 0.1
			light(p, o, lit)
		end
	end
end

-- The cloud stays upright and follows along like a kite, whatever flips the ride does.
function PAINT.storm(s, p)
	local x, y = shed(s, 1, 0, 0, wake(s, 2.3, 3.4), 0)
	y = s.y + 0.55 * (y - s.y) + 3.35 + 0.1 * math.sin(1.7 * s.flow)
	local far = -0.4 * s.reach
	local blow = 0.35 * math.clamp(s.speed / 100, 0, 1) -- the wind leans on the rain
	-- It strikes by itself now and then, and at once on a perfect landing.
	local beat = s.flow / 1.9
	local u, roll = beat % 1 * 1.9 / 0.42, math.floor(beat)
	for _, f in s.flares do
		if s.time - f.at < 0.6 then
			u, roll = (s.time - f.at) / 0.6, 2 * math.floor(7 * f.at) + 1
		end
	end
	-- Two flashes, the second one weaker.
	local flash = if u < 1 then math.max(smooth(u / 0.12) * smooth((0.42 - u) / 0.2), 0.7 * smooth((u - 0.42) / 0.1) * smooth((1 - u) / 0.45)) else 0
	local lining = shape(p, "lining", "accent", x, y, far - 0.12, 1.32 + 0.05 * flash, 0, 0.95)
	lining.heat = flash
	local cloud = shape(p, "cloud", "deep", x, y, far, 1.32, 0, 1)
	cloud.heat = 0.55 * flash
	for i = 1, 2 do
		local on = (roll + i) % 2 == 0
		local o = shape(p, "fork", "bone", x + (if i == 1 then -0.35 else 0.4), y - 1.7, far - 0.05, 1.4, (if i == 1 then -0.12 else 0.1) - blow, if on then flash else 0)
		o.turnY = if i == 1 then 0 else PI
		o.heat = 0.6 * flash
	end
	for i = 1, 8 do
		local v, drop = turnOf(s, i, 8, 0.55)
		local fall = 2.9 * v
		local o = take(p, if i % 2 == 0 then "fine" else "bone", i > 4)
		o.x, o.y, o.z = x - 0.95 + 1.9 * hash(drop, 1) - blow * fall * 1.4, y - 0.5 - fall, far - 0.02
		o.angle = PI / 2 - math.atan(1.4 * blow)
		o.len, o.width = 0.42, 0.045
		light(p, o, 0.75 * live(v, 0.12, 0.25))
	end
	-- Sparks where it strikes.
	for i = 1, 4 do
		local v = math.clamp(u, 0, 1)
		local a = 0.35 + 0.8 * (i - 1)
		shape(p, "star", "bone", x + 1.3 * v * math.cos(a) - blow * 2, y - 3.05 + 0.9 * v * math.sin(a), far, 0.34 * (1 - 0.6 * v), 0, if u < 1 then live(v, 0.1, 0.6) else 0, i > 2)
	end
end

-- Where ice grows on the car: {x, y, which way it points}.
local GROWTHS = { { -3.05, 0.75, 2.75 }, { -0.9, 1.42, 2.1 }, { -2.45, 1.05, 2.45 }, { 1.75, 0.72, 1.95 } }

function PAINT.rime(s, p)
	local far = -0.4 * s.reach
	for i, g in GROWTHS do
		-- It shoots up in steps, stands a moment, snaps off and is left behind.
		local u, roll = turnOf(s, i, #GROWTHS, 1.7)
		local grow = math.min(1, u / 0.34)
		local step = (math.floor(grow * 3) + smooth((grow * 3 % 1) / 0.35)) / 3
		local size = 0.62 * math.min(step, 1) * (0.85 + 0.35 * hash(roll, 1))
		local off = math.clamp((u - 0.5) / 0.5, 0, 1)
		local way = g[3] + 0.3 * (hash(roll, 2) - 0.5)
		local x, y = shed(s, off, g[1] + size * math.cos(way), g[2] + size * math.sin(way), wake(s, 0.6, 5.5), -1.3 * off)
		local spin = (if roll % 2 == 0 then 7 else -7) * off
		local a = select(3, past(s, wake(s, 0.6, 5.5) * off ^ 1.25))
		local o = shape(p, "shard", if i % 2 == 0 then "fine" else "bone", x, y, far, size, a + way + spin, live(u, 0.06, 0.22), i > 2)
		o.heat = 0.8 * (1 - smooth(math.abs(u - 0.46) / 0.07)) -- a flash as it snaps
	end
	for i = 1, 5 do
		local u, roll = turnOf(s, i, 5, 1.6)
		local x, y = shed(s, u, -2.6 + 3.6 * hash(roll, 1), 0.7 + 0.9 * hash(roll, 2), wake(s, 0.7, 5.5), 0.4 - 1.2 * u)
		x += 0.2 * math.sin(4 * u + roll)
		-- Snowflakes turn like clockwork: a sixth of the way round, then they wait.
		local beat = 3 * u + hash(roll, 3)
		local clicks = math.floor(beat) + smooth((beat % 1) / 0.4)
		local o = shape(p, "flake", if i % 2 == 0 then "bone" else "accent", x, y, far, 0.4 + 0.24 * hash(roll, 4), clicks * PI / 3 * (if roll % 2 == 0 then 1 else -1), live(u, 0.12, 0.35), i > 3)
		o.turnY = 0.5 * math.sin(3 * u + roll)
	end
	-- A perfect landing: a crown of crystals stands up behind the car, then flies apart.
	local since, power = 99, 0
	for _, f in s.flares do
		if s.time - f.at < since then
			since, power = s.time - f.at, f.power
		end
	end
	local u = math.clamp(since / 0.75, 0, 1)
	for i = 1, 7 do
		local a = s.lean + PI * (i - 0.5) / 7
		local tall = (if i % 2 == 0 then 1.48 else 1.1) * power
		local up = math.clamp(since / 0.09 - 0.25 * math.abs(i - 4) / 3, 0, 1)
		local size = tall * up * (1 + 0.25 * swell(math.clamp(since / 0.22, 0, 1))) / 1.25 * (1 - 0.35 * u ^ 3)
		local r = 0.9 + size + 3.2 * math.max(0, u - 0.35) ^ 1.5
		local o = shape(p, "shard", if i % 2 == 0 then "bone" else "fine", (s.x or 0) + 1.5 * r * math.cos(a), s.y + 0.2 + r * math.sin(a), far - 0.05 * i, size, a, if u < 1 then up * smooth((1 - u) / 0.5) else 0, i % 2 == 1)
		o.heat = 0.7 * (1 - u) ^ 3
	end
end

-- A heavy wheel that turns a step at a time, a day of its calendar each: it swings over, lands
-- with a jolt and its signs light up. A perfect landing knocks the pieces apart, and they
-- snap together again.
function PAINT.relic(s, p)
	local far = -0.4 * s.reach
	local beat = s.flow / 0.95
	local f = beat % 1
	local swing = math.clamp(f / 0.34, 0, 1)
	local turn = -(math.floor(beat) + swing * swing * (3 - 2 * swing)) * TAU / 10
	local since = math.max(0, f - 0.34) * 0.95 -- seconds since it landed
	local jolt = if f > 0.34 then math.exp(-9 * since) else 0
	local knock = 0
	for _, flare in s.flares do
		local u = math.clamp((s.time - flare.at) / 0.8, 0, 1)
		knock = math.max(knock, flare.power * smooth(u / 0.2) * (1 - smooth((u - 0.45) / 0.4)))
	end
	local cx, cy = shed(s, 1, 0, 0, wake(s, 0.1, 1), 0)
	-- Upright to the road, whatever the car does.
	local c, sn = math.cos(s.lean), math.sin(s.lean)
	cx, cy = cx - 1.7 * c - 1.72 * sn, cy - 1.7 * sn + 1.72 * c
	cy += 0.06 * math.sin(1.7 * s.time)
	-- While it phases, the stones are in the gate (shared/LegendPhase).
	local here = 1 - smooth((s.surge - 0.65) / 0.25)
	for i = 1, 5 do
		local a = turn + i / 5 * TAU
		local loose = 0.05 + 0.035 * math.sin(1.9 * s.time + 2.3 * i) + 0.09 * jolt + 1.05 * knock + 0.12 * s.surge
		local x, y = cx + loose * math.cos(a), cy + loose * math.sin(a)
		local skew = 0.05 * math.sin(1.3 * s.time + 1.9 * i) + 0.5 * knock * (if i % 2 == 0 then 1 else -1)
		local rock = shape(p, "arcstone", "hide", x, y, far, 1.46, a + skew, here)
		rock.heat = 0.12 * jolt
		-- One sign after another is the brightest.
		local lit = if (math.floor(beat) + 2 * i) % 5 == 0 then 1 else 0.3
		local sign = shape(p, "arcsign", "accent", x, y, far + 0.01, 1.46, a + skew, here)
		sign.heat = math.clamp(lit * jolt + knock + 0.4 * s.surge, 0, 1)
	end
	for i = 1, 6 do
		-- Crumbs, shaken loose.
		local u, roll = turnOf(s, i, 6, 1.1)
		local x, y = shed(s, u, -2.9 + 2.2 * hash(roll, 1), 0.7 + 1.5 * hash(roll, 2), wake(s, 0.5, 5.5), 0.5 * u - 2 * u * u)
		local o = shape(p, "chunk", if i % 3 == 0 then "accent" else "hide", x, y, far, 0.13 + 0.12 * hash(roll, 3), roll + 6 * u, live(u, 0.1, 0.3), true)
		tumble(o, 3 * u, roll)
	end
end

-- The maple ---------------------------------------------------------------------------

local BREATH = 4.2 -- seconds from one wave of light to the next
local WAVE_OUT = 11 -- studs a second it goes out at
local LEAF_TINTS: { Kit.Tint } = { "accent", "fine", "bone", "accent", "deep", "fine" }

-- How lit up something `far` studs from the car is by the waves passing it, 0..1.
local function warmth(s: State, far: number): number
	local function bump(age: number, speed: number): number
		local d = (far - age * speed) / 1.7
		return math.exp(-d * d) * math.clamp(1.3 - 0.75 * age, 0, 1)
	end
	local heat = 0.85 * bump(s.time % BREATH, WAVE_OUT)
	for _, f in s.flares do
		heat = math.max(heat, f.power * bump(s.time - f.at, 1.8 * WAVE_OUT))
	end
	return math.min(heat, 1)
end

function PAINT.maple(s, p, x, y)
	local wild = math.max(s.surge, 0.75 * s.whirl)
	local flare, sinceFlare = 0, 99
	for _, f in s.flares do
		local age = s.time - f.at
		flare = math.max(flare, f.power * smooth(age / 0.16) * (1 - age / FLARE_LIFE) ^ 2)
		sinceFlare = math.min(sinceFlare, age)
	end
	local breath = s.time % BREATH
	local pulse = math.max(math.exp(-3 * breath) * smooth(breath / 0.12), flare)

	-- The crest. It hangs back a little as the car speeds up, like something heavy.
	local cx = x - 0.012 * s.speed * math.cos(s.lean)
	local cy = y + 1.75 + 0.1 * math.sin(1.4 * s.time)
	local size = (4.9 + 0.12 * math.sin(1.9 * s.time)) * (1 + 0.24 * s.surge + 0.14 * pulse)
	local glow = 0.72 + 0.14 * s.surge + 0.25 * pulse
	local sway, nod = 0.32 * math.sin(0.8 * s.time), 0.2 * math.sin(1.1 * s.time + 1)
	local function crest(name: AuraShapes.Name, tint: Kit.Tint, back: number, scale: number, turn: number, alpha: number, heat: number, tilt: number, detail: boolean?)
		local o = shape(p, name, tint, cx, cy, BEHIND_TRACK - back, size * scale, turn, alpha, detail)
		o.turnY, o.turnX, o.heat = sway * tilt, nod * tilt, heat
	end
	-- A low sun behind it, bright round the edge and dark where the car is: which way up the car
	-- is has to be plain to see in the middle of a flip.
	local lit = 1 + 0.5 * pulse
	dot(p, "accent", cx, cy, BEHIND_TRACK - 1.5, 2 * size * 0.77, 0.62 * lit)
	dot(p, "deep", cx, cy, BEHIND_TRACK - 1.45, 2 * size * 0.71, 0.6, true)
	dot(p, "night", cx, cy, BEHIND_TRACK - 1.4, 2 * size * 0.67, 0.68)
	dot(p, "night", cx, cy, BEHIND_TRACK - 1.35, 2 * size * 0.58, 0.75)
	crest("rays", "fine", 1.3, 1.32 + 0.12 * pulse, 0.12 * s.flow, 0.6 * glow + 0.3 * pulse, 0.5 * pulse, 0)
	crest("wreath", "bone", 0.4, 1, -0.32 * s.flow, 1.4 * glow, 0.12 + 0.6 * pulse, 1)
	crest("dial", "bone", 0.8, 0.7, 0.55 * s.flow, 0.9 * glow, 0.6 * pulse, -1.3)
	crest("emblem", "bone", 0.6, 0.66, PI / 2 + 0.07 * math.sin(0.9 * s.time), 1.25 * glow * (1 - 0.55 * s.whirl), 0.6 * pulse, 1.6)
	-- A hoop that turns about it like the rings of an old star globe.
	local hoop = shape(p, "ring", "bone", cx, cy, BEHIND_TRACK - 0.5, size * 1.12, 0.35 * math.sin(0.5 * s.time), 0.75 * glow, true)
	hoop.turnY, hoop.turnX, hoop.heat = 0.9 * s.flow, 0.5, 0.3 + 0.5 * pulse

	-- The wave of light: a thin circle that opens out of the car.
	local out = math.max(0, 1 - breath / 0.85)
	local wave = shape(p, "ring", "bone", x, y + MIDDLE, BEHIND_TRACK, 1.5 + WAVE_OUT * breath * (1 - 0.25 * breath), 0, if breath < 0.85 then 0.55 * out * smooth(breath / 0.1) else 0)
	wave.heat = 0.5 * out
	local burst = shape(p, "ring", "bone", x, y + MIDDLE, BEHIND_TRACK + 0.1, 1.5 + 13 * (1 - (1 - math.clamp(sinceFlare / FLARE_LIFE, 0, 1)) ^ 3), 0, math.clamp(1.2 * flare, 0, 1))
	burst.heat = 0.35

	-- The winds: each a streak lying round the car, tipped its own way.
	local winds = {
		{ r = 4.3, tilt = 0.14, lean = 0.1, rate = 1, tint = "bone", alpha = 0.95 },
		{ r = 3.8, tilt = 0.18, lean = -0.14, rate = 1.22, tint = "accent", alpha = 0.9 },
		{ r = 5, tilt = 0.09, lean = -0.04, rate = 0.8, tint = "fine", alpha = 0.7 },
	}
	for i, w in winds do
		local roll = -s.turned * w.rate - 2.2 * i
		local r = w.r * (1 + 0.28 * wild + 0.35 * flare)
		local lean = s.lean + w.lean
		-- Held up a little, so its near side doesn't lie over the road.
		local lift = 0.25 + 0.4 * (r / w.r - 1)
		local o = shape(p, "swoosh", w.tint :: Kit.Tint, x, y + MIDDLE + lift, 0, r, lean, w.alpha * (0.9 + 0.1 * wild), i == 3)
		o.turnX, o.turnY, o.roll = w.tilt - PI / 2, 0, roll
		o.heat = 0.15 + 0.3 * wild + 0.4 * pulse
		-- Leaves ride on it, close behind its head.
		for k = 1, 4 do
			local a = roll + 0.12 + 0.62 * (k - 1) + 0.1 * math.sin(2 * s.time + 3 * k + i)
			local lx, ly, lz = around(s, a, r * (1 + 0.05 * math.sin(3 * s.time + 2 * k + i)), w.tilt, lean)
			local id = 10 * i + k
			local leaf = shape(p, "leaf", LEAF_TINTS[(id * 5) % 6 + 1], lx, ly + lift + 0.3 * math.max(0, lz / r) + 0.12 * math.sin(2.6 * s.time + id), lz, (0.86 - 0.08 * k) * (1 + 0.25 * wild) * (if lz > 0 then 1 - 0.3 * lz / r else 1), 1.4 * s.flow + id, if lz > 0 then 1 else 0.85, k > 2)
			tumble(leaf, 1.3 * s.flow, id)
			leaf.heat = 0.9 * warmth(s, r)
		end
	end

	-- The tail: leaves let go of along the way it came, spreading out as they fall behind.
	local length = wake(s, 2.6, 15) * (1 + 0.3 * wild)
	for i = 1, 26 do
		local u, roll = turnOf(s, i, 26, 1.25)
		local ox, oy = -2.4 + 1.8 * hash(roll, 1), 0.2 + 1.1 * hash(roll, 2)
		local lx, ly = shed(s, u, ox, oy, length, 0)
		-- They wind round the line of it, wider and wider.
		local swirl = TAU * (hash(roll, 3) + 0.9 * u * (if roll % 2 == 0 then 1 else -1))
		local wide = 0.25 + (1.15 + 0.5 * wild) * u
		ly += wide * math.sin(swirl) + 0.5 * u
		lx += 0.5 * wide * math.cos(swirl)
		local big = (0.52 + 0.5 * hash(roll, 4) ^ 2) * (1 - 0.35 * u) * (1 + 0.2 * wild)
		local leaf = shape(p, "leaf", LEAF_TINTS[roll % 6 + 1], lx, ly, -0.5 * s.reach - 0.6 * hash(roll, 5), big, 6 * u * (if roll % 2 == 0 then 1 else -1) + roll, live(u, 0.08, 0.4), i > 12)
		tumble(leaf, 5 * u, roll)
		leaf.heat = math.max(0.45 * (1 - u) ^ 4, 0.9 * warmth(s, 2.5 + length * u))
	end

	-- Gold dust rising through all of it.
	for i = 1, 14 do
		local u, roll = turnOf(s, i, 14, 1.9)
		local dx, dy = shed(s, u, -3.4 + 6.8 * hash(roll, 1), -0.2 + 1.2 * hash(roll, 2), wake(s, 0.1, 5), 2.6 * (0.5 + 0.5 * hash(roll, 3)))
		dx += 0.25 * math.sin(3 * s.time + roll)
		local gleam = 0.65 + 0.35 * math.sin(10 * s.time + 2.3 * i)
		if i <= 6 then
			shape(p, "star", "bone", dx, dy, -0.45 * s.reach, 0.5 * gleam, 0, live(u, 0.2, 0.5) * gleam, i > 3).heat = 0.5
		else
			dot(p, if i % 2 == 0 then "bone" else "fine", dx, dy, -0.45 * s.reach, 0.15, 0.9 * live(u, 0.2, 0.5) * gleam, i > 9)
		end
	end

	-- While it is wild, a storm of leaves closes round it.
	for i = 1, 16 do
		local a = -1.6 * s.turned + i / 16 * TAU + 0.5 * hash(i, 1)
		local r = 5.2 + 2.6 * hash(i, 2) + 2.4 * (1 - s.surge)
		local up = 1.7 * (hash(i, 3) - 0.3) + 0.4 * math.sin(3 * s.time + i)
		local lx, ly, lz = around(s, a, r, 0.42, s.lean)
		local leaf = shape(p, "leaf", LEAF_TINTS[i % 6 + 1], lx, ly + up + 1.5 + 1.6 * math.max(0, lz / r), 0.5 * lz, 0.6 + 0.4 * hash(i, 4), 3 * s.flow + i, 0.95 * smooth(1.4 * s.surge - 0.4 * hash(i, 5)), i > 7)
		tumble(leaf, 2 * s.flow, i)
		leaf.heat = 0.9 * warmth(s, r)
	end

	-- A perfect landing throws leaves out all round it.
	for i = 1, 18 do
		local u = math.clamp(sinceFlare / FLARE_LIFE, 0, 1)
		local a = PI * (i - 0.5) / 18 + 0.12 * (hash(i, 6) - 0.5) -- upwards only: the road is below
		local r = 2 + (5.5 + 3.5 * hash(i, 7)) * (1 - (1 - u) ^ 2.6)
		local lx, ly = x + r * math.cos(a), y + MIDDLE + 0.85 * r * math.sin(a) - 2.5 * u * u
		local leaf = shape(p, "leaf", LEAF_TINTS[i % 6 + 1], lx, ly, -0.6 * s.reach, 0.75 + 0.4 * hash(i, 8), a + 5 * u, if u < 1 then live(u, 0.05, 0.45) else 0, i % 2 == 0)
		tumble(leaf, 7 * u, i)
		leaf.heat = 0.5 * (1 - u) ^ 2
	end

	-- Light on the car: a thin gold edge, and a gleam that runs round it.
	local c, sn = math.cos(s.angle), math.sin(s.angle)
	local run = (s.flow / 2.4) % 1
	local n = #s.edges
	for i, e in s.edges do
		local behind = (run - i / n) % 1
		local gleam = math.exp(-14 * behind) + 0.35 * pulse
		local o = take(p, "bone", true)
		o.x, o.y, o.z = x + e.x * c - e.y * sn, y + e.x * sn + e.y * c, s.reach + 0.05
		o.angle, o.len, o.width = s.angle + e.angle, e.len + 0.05, 0.05
		o.heat = math.min(1, gleam)
		light(p, o, 0.3 + 0.7 * gleam)
	end
end

---------------------------------------------------------------------------------------

local function paint(s: State)
	local sheet: Sheet = { s = s, n = 0 }
	PAINT[s.style](s, sheet, s.x or 0, s.y)
end

-- `reach` = how far in front of the ride's middle its near side is; `edges` = its silhouette,
-- for a grand one.
function RideAura.new(style: Style, reach: number, edges: { Edge }?): State
	local s: State = {
		style = style,
		strokes = {},
		shown = false,
		time = 0,
		level = 0,
		reach = reach,
		edges = edges or {},
		flow = 0,
		turned = 0,
		surge = 0,
		whirl = 0,
		speed = 0,
		lean = 0,
		flares = {},
		px = table.create(POINTS, 0) :: { number },
		py = table.create(POINTS, 0) :: { number },
		pa = table.create(POINTS, 0) :: { number },
		newest = 0,
		count = 0,
		x = nil,
		y = 0,
		angle = 0,
	}
	paint(s) -- lays out every stroke, unseen
	return s
end

function RideAura.reset(s: State)
	s.level, s.surge, s.whirl, s.speed = 0, 0, 0, 0
	s.shown = false
	s.count = 0
	s.x = nil
	table.clear(s.flares)
	for _, o in s.strokes do
		o.alpha = 0
	end
end

-- A perfect landing after this many flips.
function RideAura.flare(s: State, flips: number)
	if #s.flares > 2 then
		table.remove(s.flares, 1)
	end
	table.insert(s.flares, { at = s.time, power = math.min(0.75 + 0.1 * flips, 1) })
end

local function follow(from: number, to: number, rate: number, dt: number): number
	return from + (to - from) * (1 - math.exp(-rate * dt))
end

local function wrap(a: number): number
	return (a + PI) % TAU - PI
end

-- The ride is at (x, y), turned by `angle`. `wild` 0..1 = phasing or on a chain of flips.
function RideAura.step(s: State, x: number, y: number, angle: number, wild: number, dt: number)
	local ox, oy = s.x, s.y
	local dx, dy = if ox then x - ox else 0, y - oy
	local far = math.sqrt(dx * dx + dy * dy)
	if not ox or far > TELEPORT then
		s.count = 0
		s.lean = wrap(angle)
		s.angle = angle
		far = 0
	else
		-- Never the long way round.
		local turn = wrap(angle - s.angle)
		s.angle += turn
		if dt > 0 then
			s.speed = follow(s.speed, far / dt, 5, dt)
			s.whirl = follow(s.whirl, smooth((math.abs(turn) / dt - 2.5) / 5), 6, dt)
		end
		if far > 0.05 then
			local way = math.atan2(dy, dx)
			s.lean += wrap(way - s.lean) * (1 - math.exp(-8 * dt))
		end
	end
	s.x, s.y = x, y
	local k = s.newest
	local gone = if s.count > 0 then math.sqrt((x - s.px[k]) ^ 2 + (y - s.py[k]) ^ 2) else math.huge
	if gone >= STEP then
		s.newest = s.newest % POINTS + 1
		s.count = math.min(s.count + 1, POINTS)
		s.px[s.newest], s.py[s.newest], s.pa[s.newest] = x, y, s.angle
	end
	s.time += dt
	s.level = follow(s.level, 1, 4, dt)
	s.surge = follow(s.surge, wild, if wild > s.surge then 7 else 2.5, dt)
	local rate = 1 + 0.9 * math.max(s.surge, s.whirl)
	s.flow += rate * dt
	s.turned += 2.6 * rate * dt
	for i = #s.flares, 1, -1 do
		if s.time - s.flares[i].at > FLARE_LIFE then
			table.remove(s.flares, i)
		end
	end
	s.shown = true
	paint(s)
end

return RideAura
