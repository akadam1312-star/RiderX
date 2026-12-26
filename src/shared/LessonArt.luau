--!strict
-- The moving pictures on the tutorial's boards: a little bike acting out what to do, next
-- to the button to press, in time with each other. Pure maths, like shared/BarArt: a
-- picture looks at the time and writes shapes and words; client/LessonView shows them.
--
-- Positions are pixels on a sheet W by H, y down. Every picture is a loop: it must look
-- the same at 0 and at its length. Reduced Motion shows the moment in STILL instead.
-- To add a picture: a painter in PICTURES, its length and its still moment.

local BarArt = require("./BarArt")
local TapArt = require("./TapArt")
local WorldSkins = require("./WorldSkins")

type Rgb = { number }
type Canvas = BarArt.Canvas

export type Word = { x: number, y: number, size: number, text: string, color: Rgb, alpha: number }
export type Sheet = { canvas: Canvas, words: { Word }, touch: boolean, pal: WorldSkins.Palette }

local LessonArt = {}

LessonArt.W = 960
LessonArt.H = 250

local put, dot, ring, line = BarArt.pen.put, BarArt.pen.dot, BarArt.pen.ring, BarArt.pen.line
local sin, cos, pi = math.sin, math.cos, math.pi
local TAU = 2 * pi

local WHITE: Rgb = { 240, 248, 250 }
local GREY: Rgb = { 120, 138, 148 }
local GOLD: Rgb = { 255, 214, 110 }

local GROUND = 214 -- height of the ground line
local AXLE = 19 -- wheel radius
local LEFT, RIGHT = 262, 936 -- where the scene is; the button to press is left of it
local KEY_X = 128

local function word(s: Sheet, x: number, y: number, size: number, text: string, color: Rgb, alpha: number?)
	table.insert(s.words, { x = x, y = y, size = size, text = text, color = color, alpha = alpha or 1 })
end

local function ease(x: number): number
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

-- 0 before a, 1 after b.
local function ramp(x: number, a: number, b: number): number
	return math.clamp((x - a) / (b - a), 0, 1)
end

-- A finger coming down after a and off again before b.
local function dab(u: number, a: number, b: number): number
	return ease(math.min(ramp(u, a, a + 0.05), 1 - ramp(u, b - 0.05, b)))
end

-- The bike, with (x, y) the point between its wheels' hubs. `turn` is radians, nose up.
local SCALE = AXLE / 15
local function bike(s: Sheet, x: number, y: number, turn: number, color: Rgb, alpha: number)
	local c = s.canvas
	local cs, sn = cos(turn) * SCALE, sin(turn) * SCALE
	-- `along` forwards, `up` above the hubs.
	local function at(along: number, up: number): (number, number)
		return x + along * cs - up * sn, y - along * sn - up * cs
	end
	local function limb(a0: number, u0: number, a1: number, u1: number, thick: number, col: Rgb)
		local x0, y0 = at(a0, u0)
		local x1, y1 = at(a1, u1)
		line(c, x0, y0, x1, y1, thick * SCALE, col, alpha)
	end
	for side = -1, 1, 2 do
		local wx, wy = at(side * 26, 0)
		ring(c, wx, wy, 2 * AXLE - 9, 2 * AXLE - 9, WHITE, alpha, 6, AXLE)
	end
	limb(-26, 0, -4, 17, 7, color) -- frame
	limb(-4, 17, 18, 19, 9, color)
	limb(18, 19, 26, 0, 6, color)
	limb(-12, 20, -2, 42, 9, WHITE) -- rider
	limb(-2, 38, 17, 27, 6, WHITE)
	local hx, hy = at(4, 53)
	dot(c, hx, hy, 17 * SCALE, WHITE, alpha)
end

-- Speed lines trailing the bike.
local function streaks(s: Sheet, x: number, y: number, t: number, color: Rgb, alpha: number)
	for i = 0, 3 do
		local slide = (t * 2.6 + i * 0.37) % 1
		local long = 34 + 26 * ((i * 0.61) % 1)
		local x1 = x - 46 - slide * 46
		line(s.canvas, x1 - long, y + 12 - i * 17, x1, y + 12 - i * 17, 5, color, alpha * (1 - slide))
	end
end

local function ground(s: Sheet, x0: number, y0: number, x1: number, y1: number)
	line(s.canvas, x0, y0 + 4, x1, y1 + 4, 8, s.pal.crest, 1)
end

local function spikes(s: Sheet, x: number, n: number)
	for i = 0, n - 1 do
		local cx = x + i * 34
		line(s.canvas, cx - 13, GROUND - 3, cx, GROUND - 38, 9, s.pal.spike, 1)
		line(s.canvas, cx + 13, GROUND - 3, cx, GROUND - 38, 9, s.pal.spike, 1)
	end
end

-- The thing to hold: a mouse, or a finger on a phone.
local function holdButton(s: Sheet, down: boolean, t: number)
	local c = s.canvas
	local ink = if down then s.pal.giver else GREY
	local y = 92
	if s.touch then
		ring(c, KEY_X, 72, 178, 104, WHITE, 0.9, 6, 16)
		if down then
			for i = 0, 1 do
				TapArt.ripple(c, KEY_X + 14, 62, 12, 42, (t * 1.3 + i * 0.5) % 1, 5, ink)
			end
		end
		TapArt.hand(c, KEY_X + 14, 62, 90, if down then 1 else 0, 1)
	else
		ring(c, KEY_X, y, 78, 120, WHITE, 0.9, 6, 38)
		put(c, KEY_X - 18, y - 32, 30, 46, ink, if down then 1 else 0.35, 13)
		line(c, KEY_X, y - 56, KEY_X, y - 10, 5, WHITE, 0.9)
		if down then
			for i = -1, 1 do
				local a = pi * 0.75 + i * 0.45
				local x0, y0 = KEY_X - 30 + cos(a) * 26, y - 40 - sin(a) * 26
				line(c, x0, y0, x0 + cos(a) * 14, y0 - sin(a) * 14, 5, ink, 1)
			end
		end
	end
	word(s, KEY_X, 206, 46, if down then "HOLD" else "LET GO", if down then s.pal.giver else WHITE)
end

-- The phase key, or the round PHASE button on a phone with a finger on it. `press` 0..1.
local function phaseButton(s: Sheet, press: number)
	local c = s.canvas
	local ink = s.pal.giver
	local lit = press > 0.5
	local text: Rgb = if lit then { 5, 9, 13 } else WHITE
	if s.touch then
		local y, size = 96, 156 - 12 * press
		TapArt.ripple(c, KEY_X, y, 78, 104, press, 6, ink)
		put(c, KEY_X, y, size, size, { 14, 24, 30 }, 1, size)
		put(c, KEY_X, y, size, size, ink, 0.12 + 0.88 * press, size)
		ring(c, KEY_X, y, size - 6, size - 6, if lit then WHITE else ink, 1, 5, size)
		word(s, KEY_X, y - 14, 40, "PHASE", text)
		TapArt.hand(c, KEY_X + 6, y + 28, 94, press, 1)
		return
	end
	local y = 116 + 9 * press
	put(c, KEY_X, 130, 206, 72, GREY, 0.45, 14)
	put(c, KEY_X, y, 206, 72, { 14, 24, 30 }, 1, 14)
	put(c, KEY_X, y, 206, 72, ink, 0.12 + 0.88 * press, 14)
	ring(c, KEY_X, y, 200, 66, if lit then WHITE else ink, 1, 5, 12)
	word(s, KEY_X, y, 46, "SPACE", text)
end

local function tick(s: Sheet, x: number, y: number, alpha: number)
	line(s.canvas, x - 24, y, x - 6, y + 19, 12, s.pal.giver, alpha)
	line(s.canvas, x - 6, y + 19, x + 28, y - 24, 12, s.pal.giver, alpha)
end

local function cross(s: Sheet, x: number, y: number, alpha: number)
	line(s.canvas, x - 21, y - 21, x + 21, y + 21, 12, s.pal.hazardMoving, alpha)
	line(s.canvas, x - 21, y + 21, x + 21, y - 21, 12, s.pal.hazardMoving, alpha)
end

-- Fades a rider in at the start of a loop and out at the end, so the jump back is hidden.
local function ends(u: number): number
	return math.min(ramp(u, 0, 0.06), 1 - ramp(u, 0.94, 1))
end

-- A jump: rides up a ramp at `x0`, turns `flips` times and comes down on flat ground at
-- `x1`. Gives the place, the turn, and how far through the air it is (nil on the ground).
local function jump(u: number, x0: number, x1: number, top: number, flips: number): (number, number, number, number?)
	local ride = GROUND - AXLE
	local takeoff, land = 0.24, 0.8
	local lip = ride - 34
	if u < takeoff then
		local k = u / takeoff
		local x = LEFT + 30 + (x0 - LEFT - 30) * k
		local climb = ease(ramp(x, x0 - 90, x0 + 40)) * 2
		return x, ride - 34 * climb * ramp(x, x0 - 90, x0), 0.32 * ramp(x, x0 - 100, x0 - 20), nil
	elseif u < land then
		local a = (u - takeoff) / (land - takeoff)
		local y = lip + (ride - lip) * a - 4 * (lip - top) * a * (1 - a)
		-- Letting go doesn't stop the spin dead: it runs out just before the ground.
		local spun = if a < 0.7 then a / 0.7 * 0.9 else 0.9 + 0.1 * ease((a - 0.7) / 0.24)
		return x0 + (x1 - x0) * a, y, 0.32 + (TAU * flips - 0.32) * spun, a
	end
	local k = (u - land) / (1 - land)
	return x1 + (RIGHT - 30 - x1) * k, ride, 0, nil
end

local function arc(s: Sheet, x0: number, x1: number, top: number, color: Rgb, alpha: number)
	local lip, ride = GROUND - AXLE - 34, GROUND - AXLE
	for i = 1, 13 do
		local a = i / 14
		dot(s.canvas, x0 + (x1 - x0) * a, lip + (ride - lip) * a - 4 * (lip - top) * a * (1 - a), 6, color, alpha)
	end
end

local function kicker(s: Sheet, x: number)
	ground(s, LEFT, GROUND, x - 84, GROUND)
	ground(s, x - 84, GROUND, x + 14, GROUND - 38)
end

type Painter = (s: Sheet, u: number, t: number) -> ()
local PICTURES: { [string]: Painter } = {}

-- Hold: the ground rushes by. Let go: it slows down.
PICTURES.go = function(s: Sheet, u: number, t: number)
	local down = u < 0.66
	-- How far it has come: speeds up, then coasts, and lines up again at the end.
	local far = (if down then u * u / 0.66 else 0.66 + (u - 0.66) * (2 - 1.6 * (u - 0.66) / 0.34)) / 1.068
	holdButton(s, down, t)
	ground(s, LEFT, GROUND, RIGHT, GROUND)
	for i = 0, 6 do
		local x = LEFT + ((i / 7 - far * 3) % 1) * (RIGHT - LEFT)
		line(s.canvas, x, GROUND + 18, x - 24, GROUND + 32, 6, s.pal.crest, 0.6)
	end
	local fast = if down then ramp(u, 0.12, 0.5) else 1 - ramp(u, 0.66, 0.9)
	local x = 540 + 90 * ease(fast)
	streaks(s, x, GROUND - AXLE, t, WHITE, 0.8 * fast)
	bike(s, x, GROUND - AXLE, 0.1 * fast * (if down then 1 else 0), s.pal.track, 1)
end

PICTURES.flip = function(s: Sheet, u: number, t: number)
	local x0, x1 = 420, 790
	local x, y, turn, air = jump(u, x0, x1, 46, 1)
	holdButton(s, air == nil or air < 0.7, t)
	kicker(s, x0)
	ground(s, x1 - 60, GROUND, RIGHT, GROUND)
	arc(s, x0, x1, 46, WHITE, 0.3)
	bike(s, x, y, turn, s.pal.track, ends(u))
end

-- Two landings side by side: on both wheels, and on the nose.
PICTURES.land = function(s: Sheet, u: number, t: number)
	local fall = ramp(u, 0, 0.3)
	local hit = ramp(u, 0.3, 0.38)
	local show = 1 - ramp(u, 0.94, 1)
	local y = GROUND - AXLE - 120 * (1 - fall * fall)
	ground(s, 60, GROUND, 440, GROUND)
	ground(s, 520, GROUND, 900, GROUND)
	bike(s, 190, y, 0.35 * (1 - ease(fall)), s.pal.track, show)
	tick(s, 350, 110, hit * show)
	-- Nose first, further off the ground because it stands on its front wheel.
	bike(s, 650, y - 34, -1.25 - 0.25 * hit, s.pal.track, show * (1 - 0.45 * hit))
	if hit > 0 then
		for i = 0, 4 do
			local a = pi * (0.1 + 0.2 * i)
			local r = 26 + 30 * hit
			line(s.canvas, 668 + cos(a) * r, GROUND - 8 - sin(a) * r, 668 + cos(a) * (r + 18), GROUND - 8 - sin(a) * (r + 18), 6, s.pal.hazardMoving, show)
		end
	end
	cross(s, 810, 110, hit * show)
end

-- Along the flat and through whatever stands in the way, phasing as it goes.
local function through(s: Sheet, u: number, t: number)
	local phasing = u > 0.24 and u < 0.8
	phaseButton(s, dab(u, 0.2, 0.48))
	ground(s, LEFT, GROUND, RIGHT, GROUND)
	-- Quicker once phasing.
	local k = if u < 0.24 then u * 0.9 else 0.216 + (u - 0.24) * 1.0316
	local x = LEFT + 40 + (RIGHT - LEFT - 80) * k
	if phasing then
		streaks(s, x, GROUND - AXLE, t, s.pal.giver, 1)
		ring(s.canvas, x, GROUND - AXLE - 20, 128, 128, s.pal.giver, 0.75, 5, 64)
	end
	bike(s, x, GROUND - AXLE, 0, if phasing then s.pal.giver else s.pal.track, ends(u) * (if phasing then 0.8 else 1))
end

PICTURES.phase = function(s: Sheet, u: number, t: number)
	spikes(s, 610, 3)
	through(s, u, t)
end

-- The same ramp: a short hop without phase, a long flight with it.
PICTURES.fast = function(s: Sheet, u: number, t: number)
	local x0, x1 = 410, 840
	local x, y, turn, air = jump(u, x0, x1, 22, 2)
	phaseButton(s, dab(u, 0, 0.24))
	kicker(s, x0)
	ground(s, x1 - 50, GROUND, RIGHT, GROUND)
	arc(s, x0, 590, 128, GREY, 0.8)
	arc(s, x0, x1, 22, s.pal.giver, 0.7)
	if u > 0.04 and (air == nil or air < 0.5) and u < 0.8 then
		streaks(s, x, y, t, s.pal.giver, if air then 1 - air * 2 else 1)
	end
	bike(s, x, y, turn, if u > 0.04 and u < 0.8 then s.pal.giver else s.pal.track, ends(u))
end

-- Riding fills the bar a little, the block fills it at once.
PICTURES.block = function(s: Sheet, u: number, t: number)
	local got = u > 0.5
	local x = 60 + 840 * u
	local fill = if got then 1 else 0.12 + 0.3 * u / 0.5
	local c = s.canvas
	local flash = if got then 1 - ramp(u, 0.5, 0.7) else 0
	put(c, 480, 38, 520, 40, { 14, 24, 30 }, 1, 8)
	put(c, 226 + 254 * fill, 38, 508 * fill, 28, s.pal.giver, if got then 1 else 0.7, 5)
	ring(c, 480, 38, 520, 40, if got then s.pal.giver else GREY, 1, 4 + 5 * flash, 10)
	if got then
		word(s, 480, 38, 36, "FULL", { 5, 9, 13 })
	end
	ground(s, 60, GROUND, 900, GROUND)
	local bx = 60 + 840 * 0.5 + 34
	if not got then
		put(c, bx, GROUND - 38 + 4 * sin(t * 3), 40, 40, s.pal.giver, 1, 3, (t * 90) % 360)
	else
		ring(c, bx, GROUND - 38, 40 + 90 * (1 - flash), 40 + 90 * (1 - flash), s.pal.giver, flash, 6, 90)
	end
	bike(s, x, GROUND - AXLE, 0, s.pal.track, ends(u))
end

-- A point a flip, doubled by a flat landing.
PICTURES.points = function(s: Sheet, u: number, t: number)
	local x0, x1 = 250, 640
	-- `jump` starts its run-up at LEFT; shift it over, as this picture has no button.
	local shift = 150
	local x, y, turn, air = jump(u, x0 + shift, x1 + shift, 40, 2)
	kicker(s, x0 + shift)
	ground(s, x1 + shift - 60, GROUND, RIGHT, GROUND)
	arc(s, x0 + shift, x1 + shift, 40, WHITE, 0.3)
	bike(s, x, y, turn, s.pal.track, ends(u))
	local flips = if air == nil and u > 0.5 then 2 elseif air and turn > TAU * 1.93 then 2 elseif air and turn > TAU * 0.93 then 1 else 0
	local landed = air == nil and u > 0.5
	if flips > 0 then
		word(s, 130, 74, 92, `+{if landed then 4 else flips}`, if landed then GOLD else WHITE)
		word(s, 130, 150, 50, if landed then "FLAT = x2" elseif flips == 1 then "1 FLIP" else "2 FLIPS", if landed then GOLD else WHITE)
	end
end

-- Levels that bring something new -----------------------------------------------------

-- A point on a circle, as a ride goes round it: `a` radians past the bottom, anticlockwise.
local function rim(cx: number, cy: number, r: number, a: number): (number, number)
	return cx + r * sin(a), cy + r * cos(a)
end

local function track(s: Sheet, cx: number, cy: number, r: number, a0: number, a1: number, color: Rgb)
	local n = math.ceil((a1 - a0) / 0.3)
	for i = 0, n - 1 do
		local x0, y0 = rim(cx, cy, r, a0 + (a1 - a0) * i / n)
		local x1, y1 = rim(cx, cy, r, a0 + (a1 - a0) * (i + 1) / n)
		line(s.canvas, x0, y0, x1, y1, 8, color, 1)
	end
end

local function square(s: Sheet, x: number, y: number, size: number, turn: number, color: Rgb)
	ring(s.canvas, x, y, size, size, color, 1, 8, 4);
	s.canvas.shapes[s.canvas.count].rot = math.deg(turn)
end

-- Spikes that come and go: let go until they're down.
PICTURES.wait = function(s: Sheet, u: number, t: number)
	local up = 1 - ramp(u, 0.48, 0.56) + ramp(u, 0.94, 1)
	holdButton(s, u < 0.12 or u > 0.54, t)
	for i = 0, 2 do
		local x, y = 640 + i * 34, GROUND - 3 + 42 * (1 - up)
		line(s.canvas, x - 13, y, x, y - 36, 9, s.pal.hazardMoving, up)
		line(s.canvas, x + 13, y, x, y - 36, 9, s.pal.hazardMoving, up)
	end
	ground(s, LEFT, GROUND, RIGHT, GROUND)
	local x = LEFT + 40 + 220 * (1 - (1 - ramp(u, 0, 0.5)) ^ 2) + 376 * ramp(u, 0.54, 1) ^ 1.4
	bike(s, x, GROUND - AXLE, 0, s.pal.track, ends(u))
end

-- A platform going up and down: jump when it's level.
PICTURES.lift = function(s: Sheet, u: number, t: number)
	local ride = GROUND - AXLE
	-- Down at 0.65, when the bike comes across.
	local y = GROUND - 45 * (1 - cos(TAU * (u - 0.65)))
	holdButton(s, u < 0.1 or u > 0.45, t)
	ground(s, LEFT, GROUND, 480, GROUND)
	line(s.canvas, 560, y + 4, 730, y + 4, 9, s.pal.mover, 1)
	ground(s, 810, GROUND, RIGHT, GROUND)
	for side = -1, 1, 2 do -- which way it goes
		local ay = 128 + side * 62
		line(s.canvas, 770 - 12, ay - side * 12, 770, ay, 6, GREY, 1)
		line(s.canvas, 770 + 12, ay - side * 12, 770, ay, 6, GREY, 1)
	end
	line(s.canvas, 770, 70, 770, 186, 6, GREY, 1)
	local x = LEFT + 30 + 120 * (1 - (1 - ramp(u, 0, 0.42)) ^ 2) + 494 * ramp(u, 0.45, 1)
	local hop = 0
	for _, g in { { 480, 580 }, { 710, 820 } } do
		local a = ramp(x, g[1], g[2])
		hop += 4 * 34 * a * (1 - a)
	end
	local under = if x > 580 and x < 710 then math.min(ride, y - AXLE) else ride
	bike(s, x, under - hop, 0, s.pal.track, ends(u))
end

PICTURES.saw = function(s: Sheet, u: number, t: number)
	local c = s.canvas
	local x, y = 640, GROUND - 48
	for i = 0, 9 do
		local a = i / 10 * TAU + t * 5
		put(c, x + cos(a) * 42, y + sin(a) * 42, 20, 20, s.pal.hazardMoving, 1, 2, math.deg(a) + 45)
	end
	dot(c, x, y, 88, s.pal.hazardMoving, 1)
	dot(c, x, y, 60, { 8, 14, 18 }, 1)
	through(s, u, t)
end

PICTURES.square = function(s: Sheet, u: number, t: number)
	local x, y, turn = 640, GROUND - 58, t * 1.2
	for side = 0, 3 do
		for i = -1, 1 do
			local a = turn + side * pi / 2
			local along, out = i * 26, 46
			local px, py = x + cos(a) * out - sin(a) * along, y + sin(a) * out + cos(a) * along
			put(s.canvas, px, py, 17, 17, s.pal.hazardMoving, 1, 2, math.deg(a) + 45)
		end
	end
	square(s, x, y, 74, turn, s.pal.hazardMoving)
	through(s, u, t)
end

-- From one turning cube to the next, landing when a side is flat.
PICTURES.cubes = function(s: Sheet, u: number, t: number)
	local spots = { { 380, 114 }, { 600, 130 }, { 820, 146 } }
	local size = 84
	-- Three equal hops a loop; the cubes make a quarter turn in one, so they're always flat
	-- when the bike comes down.
	local step = u * 3
	local n = math.floor(step)
	local a = step - n
	for _, p in spots do
		square(s, p[1], p[2] + 40, size, (step - 0.12) * pi / 2, s.pal.mover)
	end
	local from = if n == 0 then { 190, 110 } else spots[n]
	local to = spots[n + 1]
	local k = ramp(a, 0.24, 1)
	local x = from[1] + (to[1] - from[1]) * k
	local y = from[2] + (to[2] - from[2]) * k - 30 * 4 * k * (1 - k)
	bike(s, x, y + 40 - size / 2 - 4 - AXLE, 0, s.pal.track, ends(u))
end

PICTURES.loop = function(s: Sheet, u: number, t: number)
	local cx, r = 600, 96
	local cy = GROUND - r
	holdButton(s, true, t)
	ground(s, LEFT, GROUND, RIGHT, GROUND)
	track(s, cx, cy + 4, r, 0, TAU, s.pal.crest)
	local x, y, turn = cx, GROUND - AXLE, 0
	if u < 0.25 then
		x = LEFT + 30 + (cx - LEFT - 30) * u / 0.25
	elseif u < 0.75 then
		turn = TAU * (u - 0.25) / 0.5
		x, y = rim(cx, cy, r - AXLE, turn)
	else
		x = cx + (RIGHT - 30 - cx) * (u - 0.75) / 0.25
	end
	bike(s, x, y, turn, s.pal.track, ends(u))
end

-- Round the outside of a disc while holding, off along the rim on letting go.
PICTURES.disc = function(s: Sheet, u: number, t: number)
	local cx, cy, r = 520, 174, 64
	local hold = u < 0.62
	holdButton(s, hold, t)
	ring(s.canvas, cx, cy, 2 * r - 8, 2 * r - 8, s.pal.mover, 1, 8, r)
	for i = 0, 2 do
		local a = i / 3 * pi + t * 2
		line(s.canvas, cx - cos(a) * (r - 8), cy - sin(a) * (r - 8), cx + cos(a) * (r - 8), cy + sin(a) * (r - 8), 4, s.pal.moverHalo, 1)
	end
	ground(s, 770, GROUND, RIGHT, GROUND)
	-- Angle from straight up, clockwise: from the left side, over the top.
	local a0, a1 = -1.5, 0.35
	local a = a0 + (a1 - a0) * math.min(u / 0.62, 1)
	local x, y = cx + sin(a) * (r + AXLE), cy - cos(a) * (r + AXLE)
	local turn = -a
	if not hold then
		local k = ramp(u, 0.62, 0.92)
		x += 250 * k
		y += (GROUND - AXLE - y) * k * k
		turn *= 1 - k
		x += 60 * ramp(u, 0.92, 1)
	end
	bike(s, x, y, turn, s.pal.track, ends(u))
end

-- Up a wall that bends right over.
PICTURES.curve = function(s: Sheet, u: number, t: number)
	local cx, r = 690, 96
	local cy = GROUND - r
	local top = pi * 1.12
	holdButton(s, true, t)
	ground(s, LEFT, GROUND, cx, GROUND)
	track(s, cx, cy + 4, r, 0, top, s.pal.crest)
	local x, y, turn = 0, GROUND - AXLE, 0
	if u < 0.4 then
		x = LEFT + 30 + (cx - LEFT - 30) * u / 0.4
	else
		turn = top * 0.97 * (u - 0.4) / 0.6
		x, y = rim(cx, cy, r - AXLE, turn)
	end
	bike(s, x, y, turn, s.pal.track, ends(u))
end

-- Planks that drop away behind the bike.
PICTURES.crumble = function(s: Sheet, u: number, t: number)
	holdButton(s, true, t)
	local x = LEFT + 30 + (RIGHT - LEFT - 60) * u
	ground(s, LEFT, GROUND - 40, 390, GROUND - 40)
	ground(s, 820, GROUND - 40, RIGHT, GROUND - 40)
	for i = 0, 5 do
		local px = 436 + i * 68
		local fall = math.max(0, x - px - 60) / 100
		local gone = ramp(u, 0.92, 1) -- they grow back for the next loop
		local alpha = math.max(1 - fall / 1.1, gone)
		local y = GROUND - 36 + (if gone > 0 then 0 else 60 * fall * fall)
		put(s.canvas, px, y, 58, 10, s.pal.crumbleCrest, alpha, 3, if gone > 0 then 0 else 24 * fall * (if i % 2 == 0 then 1 else -1))
	end
	bike(s, x, GROUND - 40 - AXLE, 0, s.pal.track, ends(u))
end

-- A turning bar: wait while it's down, go under while it's up.
PICTURES.bar = function(s: Sheet, u: number, t: number)
	local c = s.canvas
	local cx, cy, long = 640, 92, 96
	-- Upright at 0.25 and flat from the middle of the go.
	local turn = pi / 2 + pi * math.min(1, u / 0.5) * 0.5 + pi * ramp(u, 0.85, 1) * 0.5
	holdButton(s, u < 0.12 or u > 0.46, t)
	ground(s, LEFT, GROUND, RIGHT, GROUND)
	line(c, cx - cos(turn) * long, cy - sin(turn) * long, cx + cos(turn) * long, cy + sin(turn) * long, 12, s.pal.spinBar, 1)
	for i = -4, 4 do
		if i ~= 0 then
			put(c, cx + cos(turn) * i * 22, cy + sin(turn) * i * 22, 19, 19, s.pal.spinBar, 1, 2, math.deg(turn) + 45)
		end
	end
	dot(c, cx, cy, 30, s.pal.spinBar, 1)
	local x = LEFT + 40 + 210 * (1 - (1 - ramp(u, 0, 0.45)) ^ 2) + 386 * ramp(u, 0.46, 1)
	bike(s, x, GROUND - AXLE, 0, s.pal.track, ends(u))
end

local function zone(s: Sheet, x0: number, x1: number, y0: number, y1: number)
	local w, h = x1 - x0, y1 - y0
	put(s.canvas, x0 + w / 2, y0 + h / 2, w, h, s.pal.zone, 0.16, 6)
	ring(s.canvas, x0 + w / 2, y0 + h / 2, w, h, s.pal.zone, 0.8, 4, 8)
end

-- A long slow jump, drifting through the zone.
PICTURES.float = function(s: Sheet, u: number, t: number)
	zone(s, 250, 740, 16, 226)
	ground(s, 60, GROUND, 150, GROUND)
	ground(s, 150, GROUND, 236, GROUND - 38)
	ground(s, 770, GROUND, 900, GROUND)
	for i = 0, 5 do -- specks hanging in it
		dot(s.canvas, 300 + i * 78, 60 + ((i * 67) % 130) + 8 * sin(TAU * u + i), 8, s.pal.zone, 0.7)
	end
	local x, y, turn = 0, 0, 0
	if u < 0.12 then
		local k = u / 0.12
		x, y, turn = 90 + 130 * k, GROUND - AXLE - 32 * k * k, 0.3 * k
	elseif u < 0.92 then
		local a = (u - 0.12) / 0.8
		x = 220 + 600 * a
		y = GROUND - AXLE - 32 * (1 - a) - 4 * 84 * a * (1 - a)
		turn = 0.3 + (TAU * 2 - 0.3) * ease(math.min(1, a * 1.05))
	else
		x, y = 820 + 60 * (u - 0.92) / 0.08, GROUND - AXLE
	end
	bike(s, x, y, turn, s.pal.track, ends(u))
end

-- Air that pushes up, over the spikes, onto a higher ledge.
PICTURES.updraft = function(s: Sheet, u: number, t: number)
	zone(s, 330, 640, 16, 200)
	for i = 0, 2 do
		for j = 0, 1 do
			local y = 176 - ((u * 2 + i / 3 + j / 6) % 1) * 130
			local x = 420 + j * 130
			local alpha = 0.9 * math.min(1, (176 - y) / 30, (y - 40) / 30)
			line(s.canvas, x - 18, y + 14, x, y, 7, s.pal.zone, alpha)
			line(s.canvas, x + 18, y + 14, x, y, 7, s.pal.zone, alpha)
		end
	end
	ground(s, 60, GROUND - 40, 300, GROUND - 40)
	spikes(s, 350, 9)
	ground(s, 660, 128, 900, 128)
	local x = 90 + 780 * u
	local y = GROUND - 40 - AXLE
	if x > 300 then
		local a = ramp(x, 300, 700)
		y = y + 6 * sin(pi * math.min(1, a / 0.5)) * (if a < 0.5 then 1 else 0) - ease(ramp(a, 0.4, 0.86)) * 86 + ease(ramp(a, 0.86, 1)) * 40
	end
	if x >= 700 then
		y = 128 - AXLE
	end
	bike(s, x, y, 0, s.pal.track, ends(u))
end

-- The track that never ends, scrolling by under the bike: hills, a ramp, a gap and a flip
-- over it, faded out on both sides. For the TRY INFINITE card.
do
	local LAP = 1240 -- pixels of track that come round again and again
	local LIP, EDGE, DOWN = 800, 965, 1005 -- the ramp's end, where the ground goes on, where the bike lands
	local FLOOR = GROUND + 8
	local CLIMB = 46 -- how high the ramp goes
	local BIKE_X = 360
	local FADE = 190

	local function height(w: number): number
		w = w % LAP
		if w < 640 then
			return FLOOR - 21 * (1 - cos(TAU * w / 320))
		elseif w < 900 then -- carries on past its end, for the front wheel
			local k = (w - 640) / (LIP - 640)
			return FLOOR - CLIMB * k * k
		end
		return FLOOR
	end

	PICTURES.endless = function(s: Sheet, u: number, t: number)
		local at = u * LAP
		local function seen(x: number): number
			return ease(math.min(x - 10, LessonArt.W - 10 - x) / FADE)
		end
		local step = 31
		-- Pieces keep their place on the track, so they don't crawl along it.
		local first = math.ceil((at - BIKE_X + 12) / step) * step
		for w = first, first + 930, step do
			local x = w - at + BIKE_X
			local here = w % LAP
			if x + step > LessonArt.W - 12 or (here > LIP - step + 1 and here < EDGE) then
				continue
			end
			line(s.canvas, x, height(w) + 4, x + step, height(here + step) + 4, 8, s.pal.crest, seen(x + step / 2))
		end
		local reach = 26 * SCALE
		if at < LIP or at >= DOWN then
			local back, front = height(at - reach), height(at + reach)
			bike(s, BIKE_X, (back + front) / 2 - AXLE, math.atan2(back - front, 2 * reach), s.pal.track, 1)
		else
			local a = (at - LIP) / (DOWN - LIP)
			local back, front = height(LIP - reach), height(LIP + reach)
			local lip, turn = (back + front) / 2, math.atan2(back - front, 2 * reach)
			local y = lip + (FLOOR - lip) * a - 4 * 72 * a * (1 - a)
			bike(s, BIKE_X, y - AXLE, turn + (TAU - turn) * a, s.pal.giver, 1)
		end
		-- Speed lines, except in the air, where they would cross the turning bike.
		local calm = if at < LIP then ramp(LIP - at, 0, 60) else ramp(at, DOWN, DOWN + 60)
		streaks(s, BIKE_X - 6, height(at) - AXLE - 8, t, WHITE, 0.55 * calm)
	end
end

-- Seconds a loop takes.
local LENGTH: { [string]: number } = {
	go = 2.6,
	flip = 2.4,
	land = 2.2,
	phase = 2.1,
	fast = 2.6,
	block = 2.0,
	points = 2.8,
	wait = 2.8,
	lift = 2.8,
	saw = 2.1,
	square = 2.1,
	cubes = 3,
	loop = 2.4,
	disc = 2.6,
	curve = 2.4,
	crumble = 2.4,
	bar = 2.8,
	float = 3.4,
	updraft = 2.8,
	endless = 3.6,
}
-- The moment that says it best, as a share of the loop.
local STILL: { [string]: number } = {
	go = 0.5,
	flip = 0.45,
	land = 0.7,
	phase = 0.42,
	fast = 0.45,
	block = 0.55,
	points = 0.86,
	wait = 0.4,
	lift = 0.55,
	saw = 0.42,
	square = 0.42,
	cubes = 0.5,
	loop = 0.45,
	disc = 0.4,
	curve = 0.75,
	crumble = 0.6,
	bar = 0.6,
	float = 0.5,
	updraft = 0.5,
	endless = 0.71,
}

function LessonArt.sheet(touch: boolean): Sheet
	return { canvas = BarArt.canvas(), words = {}, touch = touch, pal = WorldSkins.get("").palette }
end

function LessonArt.has(picture: string): boolean
	return PICTURES[picture] ~= nil and LENGTH[picture] ~= nil and STILL[picture] ~= nil
end

function LessonArt.length(picture: string): number
	return LENGTH[picture]
end

-- Draw `picture` as it is `t` seconds in, in the colours of the GUI skin `skin`. With
-- `still` it's the one moment that says it best.
function LessonArt.paint(s: Sheet, picture: string, skin: string, t: number, still: boolean?)
	s.canvas.count = 0
	table.clear(s.words)
	s.pal = WorldSkins.get(skin).palette
	local length = LENGTH[picture]
	local time = if still then (STILL[picture] :: number) * length else t
	PICTURES[picture](s, (time % length) / length, time)
end

return LessonArt
