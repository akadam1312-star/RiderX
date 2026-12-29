--!strict
-- The moving pictures on the tutorial's boards: a little bike acting out what to do, next
-- to the button to press, in time with each other. Pure maths, like shared/BarArt: a
-- picture looks at the time and writes shapes and words; client/LessonView shows them.
--
-- Positions are pixels on a sheet W by H, y down. Every picture is a loop: it must look
-- the same at 0 and at its length. Reduced Motion shows the moment in STILL instead.
-- To add a picture: a painter in PICTURES, its length and its still moment.

local BarArt = require("./BarArt")
local Gamepad = require("./Gamepad")
local TapArt = require("./TapArt")
local WorldSkins = require("./WorldSkins")

type Rgb = { number }
type Canvas = BarArt.Canvas

export type Word = { x: number, y: number, size: number, text: string, color: Rgb, alpha: number }
-- What to draw as the thing to press: a mouse and keyboard, a finger (`touch`) or the buttons
-- of a controller (`pad`, their names).
export type Sheet = { canvas: Canvas, words: { Word }, touch: boolean, pad: Gamepad.Keys?, pal: WorldSkins.Palette }

local LessonArt = {}

LessonArt.W = 960
LessonArt.H = 250

local put, dot, ring, line = BarArt.pen.put, BarArt.pen.dot, BarArt.pen.ring, BarArt.pen.line
local shade = BarArt.pen.shade
local sin, cos, pi = math.sin, math.cos, math.pi
local TAU = 2 * pi

local WHITE: Rgb = { 240, 248, 250 }
local GREY: Rgb = { 120, 138, 148 }
local GOLD: Rgb = { 255, 214, 110 }
local INK: Rgb = { 14, 24, 30 }
local TYRE: Rgb = { 38, 48, 56 }
local METAL: Rgb = { 168, 184, 194 }
local DARK: Rgb = { 62, 76, 86 }
local SUIT: Rgb = { 104, 124, 138 }
local GLASS: Rgb = { 24, 40, 50 }
local LAMP: Rgb = { 255, 240, 190 }

local GROUND = 214 -- height of the ground line
local AXLE = 22 -- wheel radius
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

-- Darker (k under 1) or lighter (over 1), without making a new colour every frame.
local function tone(p: BarArt.Shape?, k: number)
	if p then
		if k <= 1 then
			p.r, p.g, p.b = p.r * k, p.g * k, p.b * k
		else
			p.r, p.g, p.b = p.r + (255 - p.r) * (k - 1), p.g + (255 - p.g) * (k - 1), p.b + (255 - p.b) * (k - 1)
		end
	end
end

-- The bike, with (x, y) the point between its wheels' hubs. `turn` is radians, nose up.
-- With `ghost` it's only its outline in one colour, for the afterimages of phase.
local SCALE = AXLE / 15
local function bike(s: Sheet, x: number, y: number, turn: number, color: Rgb, alpha: number, ghost: boolean?)
	if alpha <= 0.01 then
		return
	end
	local c = s.canvas
	local cs, sn = cos(turn) * SCALE, sin(turn) * SCALE
	-- `along` forwards, `up` above the hubs.
	local function at(along: number, up: number): (number, number)
		return x + along * cs - up * sn, y - along * sn - up * cs
	end
	local function limb(a0: number, u0: number, a1: number, u1: number, thick: number, col: Rgb): BarArt.Shape?
		local x0, y0 = at(a0, u0)
		local x1, y1 = at(a1, u1)
		return line(c, x0, y0, x1, y1, thick * SCALE, col, alpha)
	end
	if ghost then
		for side = -1, 1, 2 do
			local wx, wy = at(side * 26, 0)
			ring(c, wx, wy, 2 * AXLE - 6, 2 * AXLE - 6, color, alpha, 6, AXLE)
		end
		limb(-24, 25, 16, 24, 11, color)
		limb(-9, 32, 7, 46, 12, color)
		local hx, hy = at(14, 54)
		dot(c, hx, hy, 18 * SCALE, color, alpha)
		return
	end
	-- Wheels: tyre, rim and a pair of spokes that roll with the ground.
	for side = -1, 1, 2 do
		local wx, wy = at(side * 26, 0)
		dot(c, wx, wy, 2 * AXLE, TYRE, alpha)
		ring(c, wx, wy, 2 * AXLE - 12, 2 * AXLE - 12, WHITE, alpha, 4, AXLE)
		for i = 0, 1 do
			local a = x / AXLE - turn + i * pi / 2
			local ox, oy = cos(a) * (AXLE - 8), sin(a) * (AXLE - 8)
			line(c, wx - ox, wy - oy, wx + ox, wy + oy, 2, METAL, alpha)
		end
	end
	limb(-26, 0, -2, 7, 5, METAL) -- swing arm
	limb(26, 0, 15, 30, 5, METAL) -- fork
	limb(-3, 9, 7, 10, 15, DARK) -- engine
	limb(-27, 17, -4, 9, 5, METAL) -- exhaust
	limb(-14, 20, 6, 17, 10, color) -- side panel
	tone(limb(-34, 31, -20, 26, 5, color), 1.25) -- rear mudguard
	limb(-20, 27, 0, 25, 6, DARK) -- seat
	tone(limb(1, 23, 13, 27, 12, color), 1.25) -- tank
	tone(limb(2, 27, 11, 30, 3, color), 1.7) -- light on it
	tone(limb(17, 19, 36, 17, 5, color), 1.25) -- front mudguard
	limb(15, 30, 13, 37, 4, METAL) -- bars
	limb(20, 29, 22, 28, 7, LAMP)
	-- The rider, up on the pegs and leaning in.
	limb(-10, 32, 5, 27, 9, SUIT)
	limb(5, 27, -2, 9, 8, SUIT)
	limb(-3, 6, 5, 6, 7, WHITE) -- boot
	limb(-9, 33, 6, 47, 13, WHITE)
	limb(-7, 34, 4, 44, 4, color) -- stripe down the back
	tone(limb(6, 45, 6, 37, 6, WHITE), 0.82) -- arm
	tone(limb(6, 37, 13, 37, 6, WHITE), 0.82)
	local hx, hy = at(14, 54)
	dot(c, hx, hy, 19 * SCALE, WHITE, alpha)
	limb(17, 48, 21, 50, 5, WHITE) -- chin guard
	limb(17, 55, 21, 54, 7, GLASS)
	tone(limb(12, 63, 25, 61, 4, color), 1.25) -- peak
end

-- The bike phasing: lit up, with afterimages behind it.
local function phantom(s: Sheet, x: number, y: number, turn: number, dx: number, dy: number, alpha: number)
	bike(s, x - 2 * dx, y - 2 * dy, turn, s.pal.giver, 0.16 * alpha, true)
	bike(s, x - dx, y - dy, turn, s.pal.giver, 0.34 * alpha, true)
	local cx, cy = x - sin(turn) * 32, y - cos(turn) * 32
	for i = 1, 5 do
		dot(s.canvas, cx, cy, 230 - 36 * i, s.pal.giver, 0.054 * alpha)
	end
	bike(s, x, y, turn, s.pal.giver, alpha)
end

-- An arrow bending round the way the bike turns, `far` of the way round (0..1).
local function turnArrow(s: Sheet, x: number, y: number, far: number, alpha: number)
	local r = 78
	local cx, cy = x, y
	local a1 = -0.5 - 4.4 * math.max(far, 0.12)
	local n = 7
	local x0, y0 = cx + cos(-0.5) * r, cy + sin(-0.5) * r
	for i = 1, n do
		local a = -0.5 + (a1 + 0.5) * i / n
		local x1, y1 = cx + cos(a) * r, cy + sin(a) * r
		line(s.canvas, x0, y0, x1, y1, 7, s.pal.giver, alpha * (0.25 + 0.75 * i / n))
		x0, y0 = x1, y1
	end
	-- Its head, along the circle at the end.
	for side = -1, 1, 2 do
		local a = a1 - pi / 2 + pi + side * 0.62
		line(s.canvas, x0, y0, x0 + cos(a) * 24, y0 + sin(a) * 24, 7, s.pal.giver, alpha)
	end
end

-- Dust thrown up by a landing, `k` 0..1 after it.
local function dust(s: Sheet, x: number, k: number)
	if k <= 0 or k >= 1 then
		return
	end
	for i = -2, 2 do
		if i ~= 0 then
			dot(s.canvas, x + i * (20 + 24 * k), GROUND - 6 - 16 * k * (3 - math.abs(i)), 12 + 12 * k, WHITE, 0.45 * (1 - k))
		end
	end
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

-- Track: a bright top edge on solid ground that fades out downwards.
local DEEP = 34
local function ground(s: Sheet, x0: number, y0: number, x1: number, y1: number)
	-- A slope is made of upright slices, down to where the flat ground beside it fades out.
	local n = if y0 == y1 then 1 else math.ceil(math.abs(x1 - x0) / 13)
	local wide = (x1 - x0) / n
	local floor = math.max(y0, y1) + DEEP
	for i = 0, n - 1 do
		local top = y0 + (y1 - y0) * (i + 0.5) / n + 4
		local slice = put(s.canvas, x0 + wide * (i + 0.5), (top + floor) / 2, wide, floor - top, s.pal.crest, 1)
		shade(slice, s.pal.crest, 0.42, s.pal.crest, 0, true)
	end
	line(s.canvas, x0, y0 + 4, x1, y1 + 4, 8, s.pal.crest, 1)
end

-- One solid spike standing at (x, y), with light on its left side.
local function spike(s: Sheet, x: number, y: number, color: Rgb, alpha: number)
	local c = s.canvas
	tone(line(c, x, y - 8, x, y - 26, 13, color, alpha), 1.1)
	tone(line(c, x - 8, y - 5, x + 8, y - 5, 12, color, alpha), 1.1)
	tone(line(c, x + 11, y - 4, x, y - 42, 8, color, alpha), 1.1)
	tone(line(c, x - 11, y - 4, x, y - 42, 8, color, alpha), 1.45)
end

local function spikes(s: Sheet, x: number, n: number)
	for i = 0, n - 1 do
		spike(s, x + i * 34, GROUND, s.pal.spike, 1)
	end
end

-- A round button of a controller with its name on it.
local function padButton(s: Sheet, y: number, name: string, press: number)
	local c = s.canvas
	local ink = s.pal.giver
	local lit = press > 0.5
	if lit then
		for i = 1, 4 do
			dot(c, KEY_X, y, 124 + 13 * i, ink, 0.09)
		end
	end
	dot(c, KEY_X, y + 9, 128, DARK, 1)
	local top = y - 5 + 9 * press
	dot(c, KEY_X, top, 124, INK, 1)
	dot(c, KEY_X, top, 124, ink, 0.12 + 0.88 * press)
	ring(c, KEY_X, top, 118, 118, if lit then WHITE else ink, 1, 5, 118)
	word(s, KEY_X, top, if #name > 2 then 28 else 70, name, if lit then { 5, 9, 13 } else WHITE)
end

-- The thing to hold: a mouse, a finger on a phone, or a controller's button.
local function holdButton(s: Sheet, down: boolean, t: number)
	local c = s.canvas
	local ink = if down then s.pal.giver else GREY
	local y = 92
	local pad = s.pad
	if pad then
		padButton(s, y, pad.hold, if down then 1 else 0)
	elseif s.touch then
		ring(c, KEY_X, 72, 178, 104, WHITE, 0.9, 6, 16)
		if down then
			for i = 0, 1 do
				TapArt.ripple(c, KEY_X + 14, 62, 12, 42, (t * 1.3 + i * 0.5) % 1, 5, ink)
			end
		end
		TapArt.hand(c, KEY_X + 14, 62, 90, if down then 1 else 0, 1)
	else
		if down then
			for i = 1, 5 do
				dot(c, KEY_X - 18, y - 28, 46 + 20 * i, ink, 0.06)
			end
		end
		put(c, KEY_X, y + 5, 88, 130, { 0, 0, 0 }, 0.35, 44) -- shadow
		shade(put(c, KEY_X, y, 86, 128, WHITE, 1, 43), WHITE, 1, METAL, 1, true)
		put(c, KEY_X - 19, y - 32, 32, 52, ink, if down then 1 else 0.45, 15)
		put(c, KEY_X + 19, y - 32, 32, 52, WHITE, 1, 15)
		put(c, KEY_X, y - 34, 11, 28, INK, 1, 6) -- wheel
		put(c, KEY_X, y - 37, 5, 9, METAL, 1, 3)
		line(c, KEY_X - 32, y + 2, KEY_X + 32, y + 2, 2, GREY, 0.6)
		if down then
			for i = -1, 1 do
				local a = pi * 0.75 + i * 0.45
				local x0, y0 = KEY_X - 28 + cos(a) * 32, y - 38 - sin(a) * 32
				line(c, x0, y0, x0 + cos(a) * 15, y0 - sin(a) * 15, 6, ink, 1)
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
	local pad = s.pad
	if pad then
		padButton(s, 112, pad.phase, press)
		return
	end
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
	-- A key cap: its sides, and the top that goes down into them.
	local y = 112 + 11 * press
	if lit then
		for i = 1, 4 do
			put(c, KEY_X, 122, 212 + 11 * i, 84 + 11 * i, ink, 0.09, 16 + 6 * i)
		end
	end
	put(c, KEY_X, 128, 214, 84, DARK, 1, 16)
	put(c, KEY_X, y, 206, 72, INK, 1, 14)
	shade(put(c, KEY_X, y, 206, 72, ink, 1, 14), ink, 0.42 + 0.58 * press, ink, 0.1 + 0.8 * press, true)
	ring(c, KEY_X, y, 200, 66, if lit then WHITE else ink, 1, 4, 12)
	word(s, KEY_X, y, 46, "SPACE", text)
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
	if air then
		local cx, cy = x - sin(turn) * 32, y - cos(turn) * 32
		turnArrow(s, cx, cy, math.min(1, air / 0.85), math.min(1, air / 0.12, (0.92 - air) / 0.12))
	end
	dust(s, x1 + 10, ramp(u, 0.8, 0.95))
	bike(s, x, y, turn, s.pal.track, ends(u))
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
		streaks(s, x - 60, GROUND - AXLE, t, s.pal.giver, 1)
		phantom(s, x, GROUND - AXLE, 0, 30, 0, 1)
	else
		bike(s, x, GROUND - AXLE, 0, s.pal.track, ends(u))
	end
end

PICTURES.phase = function(s: Sheet, u: number, t: number)
	spikes(s, 610, 3)
	through(s, u, t)
end

-- The same ramp: a short hop without phase, a long flight with it.
PICTURES.fast = function(s: Sheet, u: number, t: number)
	local x0, x1 = 410, 840
	local x, y, turn, air = jump(u, x0, x1, 54, 2)
	phaseButton(s, dab(u, 0, 0.24))
	kicker(s, x0)
	ground(s, x1 - 50, GROUND, RIGHT, GROUND)
	arc(s, x0, 590, 138, GREY, 0.8)
	arc(s, x0, x1, 54, s.pal.giver, 0.7)
	if u > 0.04 and (air == nil or air < 0.5) and u < 0.8 then
		streaks(s, x - 30, y, t, s.pal.giver, if air then 1 - air * 2 else 1)
	end
	dust(s, x1 + 10, ramp(u, 0.8, 0.95))
	if u > 0.04 and u < 0.8 then
		phantom(s, x, y, turn, 20, if air then -10 * (1 - 2 * air) else -7, ends(u))
	else
		bike(s, x, y, turn, s.pal.track, ends(u))
	end
end

-- A point a flip, doubled by a flat landing.
PICTURES.points = function(s: Sheet, u: number, t: number)
	local x0, x1 = 250, 640
	-- `jump` starts its run-up at LEFT; shift it over, as this picture has no button.
	local shift = 150
	local x, y, turn, air = jump(u, x0 + shift, x1 + shift, 58, 2)
	kicker(s, x0 + shift)
	ground(s, x1 + shift - 60, GROUND, RIGHT, GROUND)
	arc(s, x0 + shift, x1 + shift, 58, WHITE, 0.3)
	dust(s, x1 + shift + 10, ramp(u, 0.8, 0.95))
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
	put(s.canvas, x, y, size, size, color, 0.22, 4, math.deg(turn))
	ring(s.canvas, x, y, size, size, color, 1, 8, 4);
	s.canvas.shapes[s.canvas.count].rot = math.deg(turn)
end

-- Spikes that come and go: let go until they're down.
PICTURES.wait = function(s: Sheet, u: number, t: number)
	local up = 1 - ramp(u, 0.48, 0.56) + ramp(u, 0.94, 1)
	holdButton(s, u < 0.12 or u > 0.54, t)
	for i = 0, 2 do
		local x, y = 640 + i * 34, GROUND - 3 + 42 * (1 - up)
		spike(s, x, y + 3, s.pal.hazardMoving, up)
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
		square(s, p[1], p[2] + 47, size, (step - 0.12) * pi / 2, s.pal.mover)
	end
	local from = if n == 0 then { 190, 110 } else spots[n]
	local to = spots[n + 1]
	local k = ramp(a, 0.24, 1)
	local x = from[1] + (to[1] - from[1]) * k
	local y = from[2] + (to[2] - from[2]) * k - 30 * 4 * k * (1 - k)
	bike(s, x, y + 47 - size / 2 - 4 - AXLE, 0, s.pal.track, ends(u))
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
	local cx, cy, long = 640, 70, 84
	-- Upright at 0.25 and flat from the middle of the go.
	local turn = pi / 2 + pi * math.min(1, u / 0.5) * 0.5 + pi * ramp(u, 0.85, 1) * 0.5
	holdButton(s, u < 0.12 or u > 0.46, t)
	ground(s, LEFT, GROUND, RIGHT, GROUND)
	line(c, cx - cos(turn) * long, cy - sin(turn) * long, cx + cos(turn) * long, cy + sin(turn) * long, 12, s.pal.spinBar, 1)
	for i = -4, 4 do
		if i ~= 0 then
			put(c, cx + cos(turn) * i * 19, cy + sin(turn) * i * 19, 19, 19, s.pal.spinBar, 1, 2, math.deg(turn) + 45)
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
	phase = 2.1,
	fast = 2.6,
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
	phase = 0.42,
	fast = 0.45,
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
