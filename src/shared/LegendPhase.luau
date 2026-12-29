--!strict
-- What each legendary does while it phases: a small effect of its own, in the colours of its
-- wheel fire (shared/FireColors), on top of the usual flicker and afterimages. Mythics turn
-- into a whole spirit instead (shared/PhaseSpirit); these stay close to the car on purpose.
--  * spiral (Vortex GT): two threads of air corkscrew round it.
--  * train (Aurora Plume): a peacock's train of light opens behind it.
--  * cuts (Shadow Ronin): a sword flashes across it, stroke after stroke.
--  * lance (Sunlance): a spear of light on the nose, pushing bow waves aside.
--  * beat (Bassline): sound rolls off the back over jumping levels.
--  * burner (Cinder Rally): an afterburner.
--  * sand (Dune Baron): a dust devil chases it.
--  * chevrons (Violet Regent): its chevrons glide off the back.
--  * moon (Moonliner): a crescent moon goes round it.
--  * warp (Apogee): it flies through hoops of light, stars streaking by.
--  * petals (Sakura Drift): a flurry of petals sweeps round it.
--  * bloom (Medusa): a bell of light swims round it, its arms trailing.
--  * frost (Absolute Zero): a snowflake stands up behind it, turning by clicks, and
--    crystals split the air in front.
--  * wisps (Grim Sleigh): marsh lights follow it.
--  * sprinkles (Gingerdread): sugar sprinkles whirl out behind.
--  * thunder (Thunderhead): lightning strikes it from the sky, and each strike bursts out
--    of it as a jagged star.
--  * gate (Temple Colossus): a stone gate builds itself round it and lights up.
-- Everything is worked out from the time alone, relative to the ride, so it can't be outrun
-- or pile up. Pure maths so it can be tested headless; client/BikeView draws the strokes.

local Kit = require("./SpiritKit")
local Vehicles = require("./Vehicles")

export type Style = "spiral" | "lance" | "burner" | "sand" | "chevrons" | "moon" | "warp" | "petals" | "wisps" | "sprinkles" | "thunder" | "train" | "cuts" | "beat" | "bloom" | "frost" | "gate"
-- Tints: accent = the main colour of the ride's fire, fine = the colour of its tips,
-- bone = the main colour, white-hot.
export type Stroke = Kit.Stroke

export type State = {
	style: Style,
	strokes: { Stroke }, -- always the same number, in the same order
	shown: boolean, -- anything to draw this frame
	time: number,
	level: number, -- 0..1: how far it has come out
	reach: number, -- how far in front of (and behind) the ride's middle it is drawn
	headX: number?, -- smoothed direction of travel
	headY: number,
	lastX: number,
	lastY: number,
}

local LegendPhase = {}

-- By ride id; a recolor does what its ride does, in its own colours.
LegendPhase.STYLES = {
	vortex = "spiral",
	aurora = "train",
	shadow = "cuts",
	sunlance = "lance",
	riptide = "beat",
	cinder = "burner",
	dunebaron = "sand",
	regent = "chevrons",
	moonliner = "moon",
	apogee = "warp",
	sakura = "petals",
	medusa = "bloom",
	absolutezero = "frost",
	colossus = "gate",
	grimsleigh = "wisps",
	gingerdread = "sprinkles",
	thunderhead = "thunder",
} :: { [string]: Style }

LegendPhase.REACH = 7.5 -- studs from the ride's middle: nothing is ever drawn further out
LegendPhase.APPEAR = 7 -- per second
LegendPhase.LEAVE = 9

local PI, TAU = math.pi, 2 * math.pi
local MIDDLE = 0.25 -- height of the middle of a car, from the ride's own middle
local FAR = -0.35 -- depth of what is behind the car: hidden by its near side, but over the light it leaves
local TELEPORT = 20 -- a jump this long in one frame is a new run, not riding
local HEAD_FOLLOW = 12 -- per second: how fast it swings round to a new direction

function LegendPhase.styleOf(rideId: string): Style?
	return LegendPhase.STYLES[Vehicles.baseId(rideId)]
end

local function hash(i: number, k: number): number
	local v = math.sin(i * 91.17 + k * 47.31) * 24634.6345
	return v - math.floor(v)
end

-- 0 at both ends of 0..1 and 1 in the middle.
local function swell(u: number): number
	return math.sin(PI * math.clamp(u, 0, 1))
end

---------------------------------------------------------------------------------------
-- Drawing. Pens fill in the strokes one after another, off one sheet. A pen works in studs
-- from the ride's middle, x forward, y up, turned with the ride or with the way it is going.

type Sheet = { strokes: { Stroke }, n: number }
type Pen = {
	sheet: Sheet,
	x: number,
	y: number,
	c: number,
	s: number,
	z: number, -- how far in front "1" is
	level: number,
}

local function put(p: Pen, x: number, y: number, z: number, angle: number, len: number, width: number, alpha: number, tint: Kit.Tint, detail: boolean?): Stroke
	local sheet = p.sheet
	sheet.n += 1
	if not sheet.strokes[sheet.n] then
		local new: Stroke = { x = 0, y = 0, z = 0, angle = 0, len = 0.1, width = 0.1, alpha = 0, tint = tint, detail = detail == true }
		sheet.strokes[sheet.n] = new
	end
	local o = sheet.strokes[sheet.n]
	o.x, o.y, o.z = p.x + x * p.c - y * p.s, p.y + x * p.s + y * p.c, z * p.z
	o.angle = angle + math.atan2(p.s, p.c)
	o.len, o.width = math.max(len, 0.01), math.max(width, 0.01)
	local a = math.clamp(alpha, 0, 1) * p.level
	o.alpha = if a < 0.02 then 0 else a
	return o
end

local function line(p: Pen, ax: number, ay: number, bx: number, by: number, z: number, width: number, alpha: number, tint: Kit.Tint, detail: boolean?)
	local dx, dy = bx - ax, by - ay
	put(p, (ax + bx) / 2, (ay + by) / 2, z, math.atan2(dy, dx), math.sqrt(dx * dx + dy * dy) + width * 0.25, width, alpha, tint, detail)
end

local function dot(p: Pen, x: number, y: number, z: number, size: number, alpha: number, tint: Kit.Tint, detail: boolean?)
	put(p, x, y, z, 0, size, size, alpha, tint, detail).round = true
end

-- A long point from (x, y), forwards (dir 1) or backwards (-1), `half` high either side.
local function spike(p: Pen, x: number, y: number, z: number, dir: number, len: number, half: number, alpha: number, tint: Kit.Tint)
	-- Two right-angled triangles, back to back.
	local top = put(p, x + dir * len / 2, y + half / 2, z, 0, len, half, alpha, tint)
	top.tri = -dir
	local under = put(p, x + dir * len / 2, y - half / 2, z, PI, len, half, alpha, tint)
	under.tri = dir
end

---------------------------------------------------------------------------------------
-- The effects. Each gets the time and two pens: `body` turns with the ride, `air` points
-- the way it is going, whatever flips it does.

type Painter = (t: number, body: Pen, air: Pen) -> ()
local PAINT: { [Style]: Painter } = {}

PAINT.spiral = function(t: number, _: Pen, p: Pen)
	local n = 30
	for strand = 0, 1 do
		local px, py = 0, 0
		for i = 0, n do
			local u = i / n
			local turn = TAU * 1.5 * u - 9 * t + strand * PI
			local r = 0.75 + 0.75 * swell(u)
			local x, y = 3.6 - 8.8 * u, MIDDLE + r * math.sin(turn)
			if i > 0 then
				local near = math.cos(turn - TAU * 0.75 / n)
				local fade = swell((i - 0.5) / n)
				line(p, px, py, x, y, if near > 0 then 1 else FAR, 0.04 + 0.1 * fade, fade * (0.72 + 0.23 * near), if strand == 0 then "accent" else "fine")
			end
			px, py = x, y
		end
	end
end

PAINT.train = function(t: number, _: Pen, p: Pen)
	-- Two rows of feathers, swaying together, each with an eye on it.
	local n = 11
	for i = 0, n - 1 do
		local u = i / (n - 1)
		local long = if i % 2 == 0 then 5.1 else 4.1
		local a = PI - 0.25 - 1.45 * u + 0.05 * math.sin(3.2 * t - 5 * u)
		local shine = 0.75 + 0.25 * math.sin(6 * t - 7 * u)
		local fx, fy = -1.2, MIDDLE + 0.3
		local px, py = fx + 1.5 * math.cos(a), fy + 1.5 * math.sin(a)
		for k = 1, 4 do
			local v = k / 4
			local b = a + 0.13 * v * v
			local r = 1.5 + (long - 1.5) * v
			local x, y = fx + r * math.cos(b), fy + r * math.sin(b)
			line(p, px, py, x, y, FAR, 0.04 + 0.05 * v, (0.35 + 0.5 * v) * shine, if i % 2 == 0 then "accent" else "fine", k == 1)
			px, py = x, y
		end
		dot(p, px, py, FAR + 0.02, 0.95, 0.4 * shine, "fine", true)
		dot(p, px, py, FAR + 0.04, 0.6, 0.85 * shine, "accent")
		dot(p, px, py, FAR + 0.06, 0.25, shine, "bone")
	end
end

PAINT.cuts = function(t: number, p: Pen, air: Pen)
	-- Each cut is drawn from one end to the other and fades from where it began.
	local n = 9
	for cut = 0, 2 do
		local beat = t / 0.54 + cut / 3
		local roll, f = math.floor(beat) * 3 + cut, beat % 1
		local tilt = (0.2 + 0.4 * hash(roll, 1)) * (if roll % 2 == 0 then 1 else -1)
		local cx, cy = 1.6 * (hash(roll, 2) - 0.5), MIDDLE + 0.45 + 0.7 * hash(roll, 3)
		local half = 3.3 + 0.6 * hash(roll, 4)
		local c, s = math.cos(tilt), math.sin(tilt)
		local px, py = 0, 0
		for i = 0, n do
			local u = i / n
			local along, bow = half * (2 * u - 1), 0.55 * swell(u)
			local x, y = cx + along * c - bow * s, cy + along * s + bow * c
			if i > 0 then
				local mid = (i - 0.5) / n
				local age = f - 0.22 * mid
				local lit = if age <= 0 then 0 else math.min(1, age / 0.06) * math.max(0, 1 - age / 0.62) ^ 1.5
				local fat = swell(mid) ^ 0.7
				line(p, px, py, x, y, 1, 0.05 + 0.26 * fat, 0.55 * lit, "accent", true)
				line(p, px, py, x, y, 1.03, 0.03 + 0.09 * fat, lit, "bone")
			end
			px, py = x, y
		end
	end
	for i = 1, 10 do -- sparks off the steel
		local u = (t * (1.3 + 0.5 * hash(i, 1)) + hash(i, 2)) % 1
		put(air, -1.5 - 4.4 * u, MIDDLE + (hash(i, 3) - 0.4) * (0.6 + 2 * u), FAR, 0.5 * (0.4 - hash(i, 3)), 0.55 - 0.3 * u, 0.07, 0.9 * swell(u), if i % 2 == 0 then "accent" else "fine", i > 6)
	end
end

PAINT.lance = function(t: number, _: Pen, p: Pen)
	spike(p, 3.0, MIDDLE - 0.1, FAR, 1, 2.9 + 0.2 * math.sin(17 * t), 0.24, 0.6, "accent")
	spike(p, 3.0, MIDDLE - 0.1, FAR, 1, 2.1 + 0.15 * math.sin(17 * t + 1), 0.11, 1, "bone")
	local n = 8
	for wave = 0, 1 do
		local f = (1.5 * t + wave / 2) % 1
		for side = -1, 1, 2 do
			local px, py = 0, 0
			for i = 0, n do
				local u = i / n
				local x = 6.2 - 2.4 * f - 4.0 * u
				local y = MIDDLE - 0.1 + side * (1.1 + 1.0 * f) * math.sqrt(u)
				if i > 0 then
					local fade = 1 - (i - 0.5) / n
					line(p, px, py, x, y, FAR, 0.05 + 0.12 * fade, 0.95 * fade * swell(f), if wave == 0 then "accent" else "fine")
				end
				px, py = x, y
			end
		end
	end
end

PAINT.beat = function(t: number, _: Pen, p: Pen)
	-- Waves of sound, opening out behind it.
	local n = 9
	for wave = 0, 2 do
		local f = (1.6 * t + wave / 3) % 1
		local r = 0.9 + 3.1 * f
		local px, py = 0, 0
		for i = 0, n do
			local u = i / n
			local a = PI + 0.95 * (u - 0.5) * 2 * 0.75
			local x, y = -2.2 + r * math.cos(a), MIDDLE + 0.75 + r * math.sin(a)
			if i > 0 then
				local fade = swell((i - 0.5) / n) ^ 0.6
				line(p, px, py, x, y, FAR, 0.06 + 0.12 * fade * (1 - 0.5 * f), fade * swell(f) ^ 0.7, if wave == 0 then "bone" elseif wave == 1 then "accent" else "fine")
			end
			px, py = x, y
		end
	end
	-- Levels jumping up from behind the bodywork, in time.
	local kick = math.exp(-4 * (3.2 * t % 1))
	for i = 0, 12 do
		local x = 1.9 - 0.42 * i
		local up = 0.25 + 0.75 * math.abs(math.sin(4.1 * t + 1.9 * i) * math.sin(2.3 * t + 0.7 * i)) + 0.35 * kick * hash(i, 1)
		put(p, x, (if x < -0.75 then 1.95 else 1.15) + 0.6 * up, FAR, PI / 2, 1.2 * up, 0.24, 0.95, if i % 3 == 0 then "bone" elseif i % 3 == 1 then "accent" else "fine", i % 2 == 1)
	end
end

PAINT.burner = function(t: number, p: Pen, air: Pen)
	local x, y = -2.9, -0.05
	local function beat(k: number): number
		return 1 + 0.09 * math.sin(23 * t + k) + 0.06 * math.sin(37 * t + 2 * k)
	end
	spike(p, x, y, FAR, -1, 3.9 * beat(0), 0.68, 0.5, "fine")
	spike(p, x, y, FAR + 0.02, -1, 2.9 * beat(1), 0.44, 0.75, "accent")
	spike(p, x, y, FAR + 0.04, -1, 1.8 * beat(2), 0.22, 1, "bone")
	for i = 1, 3 do -- the knots of light in a jet
		local size = 0.27 - 0.05 * i
		put(p, x - (0.55 + 0.62 * i) * beat(1), y, FAR + 0.06, PI / 4, size, size, 0.95 - 0.2 * i, "bone")
	end
	for i = 1, 9 do
		local u = (t * (1.1 + 0.5 * hash(i, 1)) + hash(i, 2)) % 1
		local ex = -2.9 - 3.6 * u
		local ey = y + (hash(i, 3) - 0.4) * (0.4 + 1.9 * u) + 0.12 * math.sin(9 * t + i)
		put(air, ex, ey, FAR, 0.4 * (0.4 - hash(i, 3)), 0.3 - 0.12 * u, 0.1, 0.95 * swell(u), if i % 2 == 0 then "accent" else "bone", i > 5)
	end
end

PAINT.sand = function(t: number, _: Pen, p: Pen)
	-- The devil: one thread wound into a funnel, swaying after the car.
	local n = 54
	local px, py = 0, 0
	for i = 0, n do
		local u = i / n
		local a = TAU * 4.5 * u + 11 * t
		local r = 0.18 + 0.95 * u ^ 1.3
		local x = -4.8 + 0.4 * u + (0.05 + 0.25 * u) * math.sin(4 * t - 2.4 * u) + r * math.cos(a)
		local y = -0.85 + 2.5 * u - 0.24 * r * math.sin(a)
		if i > 0 then
			local near = math.sin(a - TAU * 2.25 / n)
			line(p, px, py, x, y, FAR, 0.09 + 0.03 * near, (0.62 + 0.33 * near) * (1 - 0.6 * u ^ 3), if u < 0.35 then "bone" elseif u < 0.75 then "accent" else "fine")
		end
		px, py = x, y
	end
	for i = 1, 14 do
		local u = hash(i, 1)
		local a = TAU * hash(i, 2) + t * (8 - 3 * u)
		local r = 0.5 + 1.0 * u
		dot(p, -4.8 + 0.4 * u + r * math.cos(a), -0.75 + 2.5 * u + 0.12 * math.sin(a), FAR, 0.1 + 0.07 * hash(i, 3), 0.65 + 0.3 * math.sin(a), if i % 3 == 0 then "bone" else "accent", i > 8)
	end
end

PAINT.chevrons = function(t: number, _: Pen, p: Pen)
	for i = 0, 4 do
		local f = (0.85 * t + i / 5) % 1
		local x = 1.6 - 7.4 * f
		local h = 1.45 - 0.75 * f
		local glow = swell(f) ^ 0.7
		for side = -1, 1, 2 do
			line(p, x, MIDDLE, x - 0.75 * h, MIDDLE + side * h, FAR, 0.17 - 0.06 * f, 0.95 * glow, "accent")
			line(p, x - 0.38, MIDDLE, x - 0.38 - 0.6 * h, MIDDLE + side * 0.8 * h, FAR, 0.07, 0.8 * glow, "fine", true)
		end
	end
end

PAINT.moon = function(t: number, _: Pen, p: Pen)
	local function orbit(a: number): (number, number)
		return 4.7 * math.cos(a), MIDDLE + 1.35 + 0.35 * math.cos(a) + 1.1 * math.sin(a)
	end
	local at = -3.6 * t
	local function depth(a: number): number
		return if math.sin(a) < 0 then 1 else FAR -- in front of the car on its way along the bottom
	end
	-- Its trail
	local n = 16
	local px, py = orbit(at + 0.16)
	for i = 1, n do
		local a = at + 0.16 + 0.12 * i
		local x, y = orbit(a)
		local left = 1 - (i - 0.5) / n
		line(p, px, py, x, y, depth(a), 0.03 + 0.1 * left, 0.8 * left, if i <= 6 then "accent" else "fine")
		px, py = x, y
	end
	-- A crescent: strokes round an arc, thick in the middle and pointed at the tips.
	local mx, my = orbit(at)
	local z = depth(at) * 1.03
	local parts, r = 18, 0.62
	local bend = 0.72 * PI
	for i = 1, parts do
		local a0 = PI + 0.35 + bend * (2 * (i - 1) / parts - 1)
		local a1 = a0 + 2 * bend / parts
		local fat = 0.03 + 0.3 * swell((i - 0.5) / parts) ^ 1.3
		local inner = r - fat / 2
		line(p, mx + inner * math.cos(a0), my + inner * math.sin(a0), mx + inner * math.cos(a1), my + inner * math.sin(a1), z, fat, 1, "bone")
	end
	for i = 1, 6 do
		local x, y = -4.4 + 1.7 * i + 0.5 * hash(i, 1), MIDDLE + (if i % 2 == 0 then 2.6 else 3.0) + 0.3 * hash(i, 2)
		dot(p, x - 1.4, y, FAR, 0.13 + 0.06 * hash(i, 3), 0.5 + 0.45 * math.sin(5 * t + 2.3 * i), "bone", i > 3)
	end
end

PAINT.warp = function(t: number, _: Pen, p: Pen)
	local mid = MIDDLE + 0.15
	-- Hoops it flies through: thrown out ahead of the nose, wide round the car, closing behind it.
	local n = 20
	for hoop = 1, 3 do
		local f = (1.15 * t + hoop / 3) % 1
		local open = swell(0.06 + 0.88 * f) ^ 0.7
		local tall = 0.25 + 1.75 * open
		local x = 4.7 - 9.4 * f
		local lit = swell(f) ^ 0.6
		local px, py = x + 0.3 * tall, mid
		for i = 1, n do
			local a = i / n * TAU
			local nx, ny = x + 0.3 * tall * math.cos(a), mid + tall * math.sin(a)
			-- Its back half passes in front of the car, its front half behind.
			local near = math.cos(a - PI / n) < 0
			line(p, px, py, nx, ny, if near then 1 else FAR, 0.1, lit * (if near then 0.95 else 0.9), if near then "bone" elseif hoop == 2 then "fine" else "accent", hoop == 3)
			px, py = nx, ny
		end
	end
	-- The bubble it sits in: two smooth lines from nose to tail.
	n = 14
	for side = -1, 1, 2 do
		local px, py = 0, 0
		for i = 0, n do
			local u = i / n
			local x, y = 5.4 - 10.8 * u, mid + side * 2.05 * swell(u) ^ 0.8
			if i > 0 then
				local v = (i - 0.5) / n
				local gleam = math.max(0, math.cos(TAU * (v - 1.15 * t))) ^ 6
				line(p, px, py, x, y, FAR, 0.04 + 0.07 * gleam, (0.3 + 0.65 * gleam) * swell(v) ^ 0.5, if side == 1 then "accent" else "fine", true)
			end
			px, py = x, y
		end
	end
	-- Stars drawn out into lines, parting round it.
	for i = 1, 16 do
		local u = (t * (1.3 + 0.4 * hash(i, 1)) + hash(i, 2)) % 1
		local high = if i % 4 == 0 then -0.6 - 0.25 * hash(i, 3) else 0.5 + 2 * hash(i, 3) -- not down on the road
		local long = 0.3 + 1.5 * swell(u)
		local x = 6.2 - 12.4 * u
		put(p, x, mid + high * (0.55 + 0.45 * swell(u)), FAR, 0, long, 0.06, swell(u) ^ 0.8, if i % 3 == 0 then "fine" else "bone", i > 8)
	end
end

-- A petal: two slim leaves of light side by side, `fold` (0..1) closed as it turns over.
local function petal(p: Pen, x: number, y: number, z: number, angle: number, size: number, fold: number, alpha: number, tint: Kit.Tint, detail: boolean?)
	local c, sn = math.cos(angle), math.sin(angle)
	local half = 0.42 * size * (1 - 0.75 * fold)
	for side = -1, 1, 2 do
		-- Widest near the front: a short triangle there and a long one behind it.
		for dir = -1, 1, 2 do
			local len = if dir == 1 then 0.36 * size else 0.72 * size
			local along, up = dir * len / 2, side * half / 2
			local o = put(p, x + along * c - up * sn, y + along * sn + up * c, z, if side == 1 then angle else angle + PI, len, half, alpha, tint, detail)
			o.tri = if side == 1 then -dir else dir
		end
	end
end

PAINT.petals = function(t: number, _: Pen, p: Pen)
	-- Two winds wind round it, each a slim thread of light...
	local n = 14
	for wind = 0, 1 do
		local px, py = 0, 0
		for i = 0, n do
			local u = i / n
			local a = TAU * 0.95 * u - 5 * t + wind * PI
			local x, y = 3.9 - 8.6 * u, MIDDLE + 0.15 + (0.85 + 0.55 * swell(u)) * math.sin(a)
			if i > 0 then
				local fade = swell((i - 0.5) / n)
				line(p, px, py, x, y, if math.cos(a - TAU * 0.475 / n) > 0 then 1 else FAR, 0.03 + 0.05 * fade, 0.75 * fade, if wind == 0 then "accent" else "fine")
			end
			px, py = x, y
		end
	end
	-- ...and carry petals with them, turning over as they go.
	for i = 1, 16 do
		local u = (t * 0.85 + i / 16 + 0.03 * hash(i, 1)) % 1
		local wind = i % 2
		local a = TAU * 0.95 * u - 5 * t + wind * PI
		local r = 0.85 + 0.55 * swell(u) + 0.3 * (hash(i, 2) - 0.5)
		local x, y = 3.9 - 9.2 * u, MIDDLE + 0.15 + r * math.sin(a)
		local size = 0.62 + 0.34 * hash(i, 3)
		petal(p, x, y, if math.cos(a) > 0 then 1.02 else FAR, 0.8 * math.sin(3 * t + i) + PI * hash(i, 4), size, 0.5 + 0.5 * math.sin(6 * t + 2 * i), swell(u) ^ 0.45, if i % 3 == 0 then "bone" elseif i % 3 == 1 then "accent" else "fine", i > 9)
	end
end

PAINT.bloom = function(t: number, _: Pen, p: Pen)
	-- One stroke of a jellyfish: a quick squeeze, then a long glide.
	local beat = t / 0.85
	local function squeeze(at: number): number
		local f = at % 1
		return if f < 0.3 then swell(f / 0.6) else swell(0.5 + (f - 0.3) / 1.4)
	end
	local now = squeeze(beat)
	-- The bell, nose first: a bright skin and a softer one inside it.
	local n = 16
	local open = 1.72 -- how far round it goes, radians either side
	for skin = 0, 1 do
		local long, tall = 3.9 + 0.45 * now - 0.5 * skin, 2.3 - 0.3 * now - 0.28 * skin
		local px, py = 0, 0
		for i = 0, n do
			local a = open * (2 * i / n - 1)
			local x, y = -0.1 + long * math.cos(a), MIDDLE + 0.1 + tall * math.sin(a) * (if a < 0 then 0.6 else 1) -- flatter where the road is
			if i > 0 then
				local rim = math.abs(2 * (i - 0.5) / n - 1)
				line(p, px, py, x, y, FAR, (if skin == 0 then 0.12 else 0.06) * (1 - 0.6 * rim ^ 3), (if skin == 0 then 0.9 else 0.55) * (1 - 0.8 * rim ^ 3), if skin == 1 then "fine" elseif rim < 0.25 then "bone" else "accent", skin == 1)
			end
			px, py = x, y
		end
	end
	-- Its arms stream back from the rim, and each stroke runs down them as a wave.
	local pieces = 9
	for k = 0, 5 do
		local up = 1 - 2 * k / 5
		local thick = if k % 2 == 0 then 0.07 else 0.15
		local long = if k % 2 == 0 then 5.6 else 4.6
		local function at(u: number): (number, number)
			local wave = math.sin(7.5 * u - TAU * beat + 1.1 * k)
			return -0.7 + 0.45 * now * (1 - u) - long * u, MIDDLE + 0.1 + (2 - 0.25 * now) * (if up < 0 then 0.6 else 1) * up * (1 - 0.42 * u) + (0.06 + 0.3 * u) * wave
		end
		local px, py = at(0)
		for i = 1, pieces do
			local u = i / pieces
			local x, y = at(u)
			local mid = u - 0.5 / pieces
			line(p, px, py, x, y, FAR, thick * (1 - 0.7 * mid), (0.95 - 0.65 * mid) * math.min(1, 5 * mid + 0.3), if k % 2 == 0 then "fine" else "accent", k == 2)
			px, py = x, y
		end
		-- A light runs down each.
		local f = (0.8 * t + 0.37 * k) % 1
		local x, y = at(f)
		dot(p, x, y, FAR + 0.03, 0.2 * (1 - 0.4 * f), swell(f) ^ 0.6, "bone", k % 2 == 1)
	end
	for i = 1, 8 do
		local f = (0.75 * t + i / 8) % 1
		local x = 1.8 - 6.2 * f + 0.5 * hash(i, 1)
		dot(p, x, MIDDLE + 1.7 * (hash(i, 2) - 0.35) + 1.1 * f + 0.1 * math.sin(6 * t + i), FAR, 0.12 + 0.1 * hash(i, 3), 0.75 * swell(f), if i % 2 == 0 then "bone" else "fine", i > 4)
	end
end

PAINT.frost = function(t: number, _: Pen, p: Pen)
	-- The snowflake, its middle just over the roof so the car doesn't hide it: straight lines only, and it never glides. It turns a sixth of the way
	-- round, locks, and pulses as it does.
	local beat = t / 0.6
	local turned = math.clamp((beat % 1 - 0.55) / 0.45, 0, 1)
	turned = turned * turned * (3 - 2 * turned)
	local turn = (math.floor(beat) + turned) * TAU / 6 + TAU / 12
	local lock = math.max(0, 1 - 4 * (beat % 1)) -- just after it has clicked home
	local cx, cy, r = 0.45, MIDDLE + 1.95, 2.85 + 0.2 * lock * p.level
	r *= 0.55 + 0.45 * p.level
	local function at(a: number, out: number): (number, number)
		return cx + r * out * math.cos(a), cy + r * out * math.sin(a)
	end
	for i = 0, 5 do
		local a = turn + i * TAU / 6
		local x0, y0 = at(a, 0.3)
		local x1, y1 = at(a, 1)
		line(p, x0, y0, x1, y1, FAR, 0.13, 0.95, "bone")
		for k = 1, 2 do
			local out, long = 0.5 + 0.23 * (k - 1), (0.34 - 0.12 * (k - 1)) * r
			local bx, by = at(a, out)
			for side = -1, 1, 2 do
				local b = a + side * TAU / 6
				line(p, bx, by, bx + long * math.cos(b), by + long * math.sin(b), FAR, 0.1, 0.9, if k == 1 then "accent" else "bone", k == 1)
			end
		end
		-- The plate in its middle, and a thin ring of six sides that lights up on each click.
		local hx, hy = at(a + TAU / 6, 0.3)
		line(p, x0, y0, hx, hy, FAR, 0.08, 0.8, "accent")
		local ox, oy = at(a, 0.86)
		local qx, qy = at(a + TAU / 6, 0.86)
		line(p, ox, oy, qx, qy, FAR, 0.05, 0.25 + 0.7 * lock, "fine", true)
	end
	-- Crystals on the nose, like the bow of an icebreaker: each grows and is swept away.
	for i = 1, 5 do
		local u = (1.7 * t + 0.4 * i) % 1
		local a = (i - 3) * 0.42
		local out = 3.55 - 0.35 * math.abs(i - 3) + 0.5 * u
		local size = (2.1 - 0.3 * math.abs(i - 3)) * (0.35 + 0.65 * math.min(1, 2.5 * u))
		petal(p, 0.55 + out * math.cos(a), MIDDLE - 0.15 + 0.62 * out * math.sin(a), FAR, a * 0.7, size, 0.82, swell(u) ^ 0.4, if i % 2 == 0 then "accent" else "bone", i == 1 or i == 5)
	end
	-- Splinters come off behind.
	for i = 1, 6 do
		local u = (1.2 * t + i / 6) % 1
		local y = MIDDLE + 1.7 * (hash(i, 1) - 0.4) * (0.6 + 0.6 * u)
		petal(p, -2.9 - 3.4 * u, y, FAR, PI + 0.5 * (hash(i, 2) - 0.5) + 1.2 * u * (if i % 2 == 0 then 1 else -1), 1 + 0.5 * hash(i, 3), 0.8, swell(u) ^ 0.5, if i % 3 == 0 then "bone" elseif i % 3 == 1 then "accent" else "fine", i > 3)
	end
end

PAINT.wisps = function(t: number, _: Pen, p: Pen)
	for k = 0, 3 do
		local x = -2.9 - 0.75 * k + 0.35 * math.sin(2.3 * t + 1.9 * k)
		local y = MIDDLE + 0.35 + 0.95 * math.sin(2.4 * k + 0.6) + 0.35 * math.sin(3.1 * t + 1.7 * k)
		local lit = 0.85 + 0.15 * math.sin(7 * t + 2.1 * k)
		local n = 6
		local px, py = x, y
		for i = 1, n do
			local nx = x - 0.32 * i
			local ny = y + 0.05 * i * math.sin(0.9 * i - 8 * t + k) + 0.03 * i
			local left = 1 - (i - 1) / n
			line(p, px, py, nx, ny, FAR, 0.05 + 0.2 * left, 0.75 * left * lit, if i <= 3 then "accent" else "fine", k == 3)
			px, py = nx, ny
		end
		dot(p, x, y, FAR + 0.02, 0.62, 0.35 * lit, "accent", true)
		dot(p, x, y, FAR + 0.04, 0.32, lit, "bone")
	end
end

PAINT.sprinkles = function(t: number, _: Pen, p: Pen)
	local TINTS: { Kit.Tint } = { "accent", "fine", "bone" }
	for i = 1, 30 do
		local u = (t * (0.9 + 0.35 * hash(i, 1)) + hash(i, 2)) % 1
		local a = TAU * hash(i, 3) - 5 * u
		local r = (0.35 + 1.25 * u) * (0.6 + 0.4 * hash(i, 4))
		local x, y = -1.8 - 4.4 * u, MIDDLE + 0.1 + r * math.sin(a)
		if i <= 20 then
			local spin = TAU * hash(i, 5) + t * (5 + 4 * hash(i, 6)) * (if i % 2 == 0 then 1 else -1)
			put(p, x, y, FAR, spin, 0.42, 0.15, swell(u) ^ 0.5, TINTS[i % 3 + 1], i > 13)
		else
			dot(p, x, y, FAR, 0.13, 0.8 * swell(u), "bone", true)
		end
	end
end

PAINT.thunder = function(t: number, _: Pen, p: Pen)
	local EVERY = 0.34 -- seconds between strikes; each lasts twice that
	for k = 0, 1 do
		local beat = t / (2 * EVERY) + k / 2
		local u, roll = beat % 1, math.floor(beat) * 2 + k
		-- A flash, a flicker and a fade.
		local flash = math.min(1, 14 * u) * (1 - u) ^ 1.2 * (0.78 + 0.22 * math.cos(TAU * 4 * u))
		local side = if roll % 2 == 0 then 1 else -1
		local n = 6
		local foot = 0.6 * side - 0.5
		local px, py = foot, 1.1
		local function corner(i: number): (number, number)
			local up = i / n
			return foot + side * 1.5 * up + (if i % 2 == 0 then 0.55 else -0.55) * (0.6 + 0.8 * hash(roll, i)), 1.1 + 5.3 * up
		end
		for i = 1, n do
			local x, y = corner(i)
			local thin = 1 - 0.6 * i / n
			line(p, px, py, x, y, FAR, 0.6 * thin, 0.6 * flash, "fine", true)
			line(p, px, py, x, y, FAR + 0.03, 0.28 * thin, flash, "bone")
			if i == 2 or i == 4 then
				-- A branch that gives up half-way.
				local way = if hash(roll, 20 + i) < 0.5 then -1 else 1
				local bx, by = x + way * (0.7 + 0.4 * hash(roll, 30 + i)), y - 0.35
				line(p, x, y, bx, by, FAR + 0.02, 0.14, 0.9 * flash, "accent")
				line(p, bx, by, bx + 0.2 * way, by - 1.0, FAR + 0.02, 0.08, 0.8 * flash, "accent", true)
			end
			px, py = x, y
		end
		-- The jagged star it bursts into, long points and short ones.
		local points = 11
		local v = math.min(1, u / 0.6) -- it is gone before the next one
		local out = 1 - (1 - v) ^ 2.2
		local glow = math.min(1, 10 * u) * (1 - v) ^ 0.8
		local function at(i: number): (number, number)
			local a = (i / (2 * points)) * TAU + 0.5 * roll
			local r = if i % 2 == 0 then 2.1 + 2.4 * out + 0.7 * hash(roll, 50 + i % (2 * points)) else 1.5 + 1.9 * out
			return -0.2 + 1.15 * r * math.cos(a), MIDDLE + 0.75 + 0.85 * r * math.sin(a)
		end
		local qx, qy = at(0)
		for i = 1, 2 * points do
			local x, y = at(i)
			line(p, qx, qy, x, y, FAR - 0.1, 0.06 + 0.16 * (1 - v), 0.9 * glow, if i % 4 < 2 then "accent" else "fine")
			qx, qy = x, y
		end
	end
end

local GATE_WIDE, GATE_TALL, GATE_FOOT = 4.15, 2.5, 1.02 -- half its span, its arch, and where that starts
local GATE_ARCH, GATE_PILLAR = 9, 2 -- stones in each

PAINT.gate = function(t: number, _: Pen, p: Pen)
	-- Every so often a light runs up both sides, and meets in the keystone with a thud.
	local run = (t / 1.05) % 1
	local thud = math.exp(-5 * ((run - 0.62) % 1)) * (if run > 0.62 or t > 0.62 then 1 else 0)
	local function stone(x: number, y: number, angle: number, size: number, step: number, last: boolean)
		-- From the ground up they fly in and lock.
		local u = math.clamp(2.1 * p.level - 1.05 * step, 0, 1)
		local e = 1 - (1 - u) ^ 3
		local far = math.max(math.sqrt(x * x + (y - 0.6) ^ 2), 0.1)
		local out = 1.7 * (1 - e) + 0.1 * thud
		local px, py = x + x / far * out, y + (y - 0.6) / far * out
		local turn = angle + 1.1 * (1 - e) * (if x < 0 then 1 else -1)
		local rock = put(p, px, py, FAR, turn, size, size, u * 1.2, "hide")
		rock.shape = "block"
		local near = (step - 1.6 * run) / 0.13
		local sign = put(p, px, py, FAR + 0.01, turn, size, size, u * 1.2, "accent", not last and step > 0 and step % 0.5 < 0.2)
		sign.shape = "blocksign"
		sign.heat = math.clamp(math.exp(-near * near) + (if last then 1 else 0.5) * thud, 0, 1)
	end
	local steps = GATE_PILLAR + (GATE_ARCH - 1) / 2
	for side = -1, 1, 2 do
		for i = 1, GATE_PILLAR do
			stone(side * GATE_WIDE, -0.92 + 0.97 * (i - 0.5), 0, 0.62, (i - 1) / steps, false)
		end
	end
	for i = 1, GATE_ARCH do
		local a = PI * (i - 0.5) / GATE_ARCH
		local x, y = GATE_WIDE * math.cos(a), GATE_FOOT + GATE_TALL * math.sin(a)
		local way = math.atan2(math.sin(a) / GATE_TALL, math.cos(a) / GATE_WIDE) - PI / 2
		local middle = (GATE_ARCH + 1) / 2
		stone(x, y, way, if i == middle then 0.78 else 0.6, (GATE_PILLAR + middle - 1 - math.abs(i - middle)) / steps, i == middle)
	end
	-- Dust comes out of the joints.
	for i = 1, 10 do
		local u = (t * (0.9 + 0.4 * hash(i, 1)) + hash(i, 2)) % 1
		local a = PI * hash(i, 3)
		local x, y = GATE_WIDE * math.cos(a), GATE_FOOT + GATE_TALL * math.sin(a)
		dot(p, x - 0.9 * u, y - 0.3 - 1.4 * u * u, FAR, 0.13 - 0.05 * u, 0.85 * swell(u), if i % 2 == 0 then "bone" else "accent", i > 4)
	end
end

---------------------------------------------------------------------------------------

local function paint(s: State, x: number, y: number, angle: number)
	local sheet: Sheet = { strokes = s.strokes, n = 0 }
	local function pen(c: number, sn: number): Pen
		return { sheet = sheet, x = x, y = y, c = c, s = sn, z = s.reach, level = s.level }
	end
	PAINT[s.style](s.time, pen(math.cos(angle), math.sin(angle)), pen(s.headX or 1, s.headY))
end

-- `reach` = how far in front of the ride's middle its near side is.
function LegendPhase.new(style: Style, reach: number): State
	local s: State = {
		style = style,
		strokes = {},
		shown = false,
		time = 0,
		level = 0,
		reach = reach,
		headX = nil,
		headY = 0,
		lastX = 0,
		lastY = 0,
	}
	paint(s, 0, 0, 0) -- lays out every stroke, unseen
	return s
end

function LegendPhase.reset(s: State)
	s.level = 0
	s.shown = false
	s.headX = nil
	for _, o in s.strokes do
		o.alpha = 0
	end
end

-- The ride is at (x, y), turned by `angle`.
function LegendPhase.step(s: State, x: number, y: number, angle: number, phasing: boolean, dt: number)
	local dx, dy = x - s.lastX, y - s.lastY
	s.lastX, s.lastY = x, y
	if not phasing and s.level == 0 then
		s.shown = false
		s.headX = nil
		return
	end
	local far = math.sqrt(dx * dx + dy * dy)
	local hx = s.headX
	if not hx then
		s.headX, s.headY = math.cos(angle), math.sin(angle)
		if far > 0.05 and far < TELEPORT then
			s.headX, s.headY = dx / far, dy / far
		end
	elseif far > 0.05 and far < TELEPORT then
		local k = 1 - math.exp(-HEAD_FOLLOW * dt)
		local nx, ny = hx + (dx / far - hx) * k, s.headY + (dy / far - s.headY) * k
		local m = math.sqrt(nx * nx + ny * ny)
		if m > 0.05 then
			s.headX, s.headY = nx / m, ny / m
		end
	end
	s.time += dt
	local want = if phasing then 1 else 0
	s.level += (want - s.level) * (1 - math.exp(-(if phasing then LegendPhase.APPEAR else LegendPhase.LEAVE) * dt))
	if not phasing and s.level < 0.03 then
		LegendPhase.reset(s)
		return
	end
	s.shown = true
	paint(s, x, y, angle)
end

return LegendPhase
