--!strict
-- The PHASE button on phones: how it moves and what it looks like. Pure maths, like
-- shared/BarArt; client/PhasePadView feeds it touches and shows it with frames.
--
-- It charges (the ring round it fills), lights up when it's ready, sinks under the thumb,
-- goes off with a burst, and its ring runs empty while you phase. Pressed too early it
-- shakes its head and shows how much of the ring is missing.
--
-- Everything is drawn round (0, 0), in pixels; `r` is the button's radius.

local BarArt = require("./BarArt")

type Rgb = { number }
type Canvas = BarArt.Canvas

export type Look = {
	dark: Rgb, -- the cap while it charges
	color: Rgb, -- the light
	bright: Rgb, -- sparks and highlights
}

export type State = {
	r: number,
	t: number,
	fill: number, -- 0..1, the ring
	ready: number, -- 0..1, eases to 1 while it can be pressed
	phase: number, -- 0..1, eases to 1 while phasing
	full: boolean,
	phasing: boolean,
	held: boolean, -- a finger is on it
	pressed: boolean, -- a new press that no step has looked at yet
	hold: number, -- seconds the cap still stays down, so a quick tap is seen too
	touchX: number, -- where the finger is, in radiuses from the middle
	touchY: number,
	down: number, -- 0 = up, 1 = all the way in; a spring, so it goes past both
	speed: number,
	-- Seconds since each thing happened (large = long ago).
	sincePress: number,
	sinceReady: number,
	sinceFire: number,
	sinceDeny: number,
}

-- What a step set off, for the vibration.
export type Beat = string -- "press" | "ready" | "fire" | "deny"

local PhasePad = {}

PhasePad.MAX_SHAPES = 90
PhasePad.REACH = 2.1 -- nothing is drawn further out than this many radiuses

local LONG_AGO = 1e3
local TAU = math.pi * 2
local WHITE: Rgb = { 255, 255, 255 }
local WARN: Rgb = { 255, 95, 90 }
local INK: Rgb = { 3, 9, 13 }

local CAP = 0.8 -- radius of the part that moves
local RING = 0.93 -- radius of the ring
local PIECES = 30 -- in the ring
local TAP_SECONDS = 0.07
local DENY_SECONDS = 0.45
local BURST_SECONDS = 0.5
local SPARKS = 12
local LOW = 0.3 -- phase left when the ring starts blinking

local sin, cos, exp, max, min, clamp = math.sin, math.cos, math.exp, math.max, math.min, math.clamp
local put, dot, ring, line = BarArt.pen.put, BarArt.pen.dot, BarArt.pen.ring, BarArt.pen.line

function PhasePad.new(): State
	return {
		r = 0,
		t = 0,
		fill = 0,
		ready = 0,
		phase = 0,
		full = false,
		phasing = false,
		held = false,
		pressed = false,
		hold = 0,
		touchX = 0,
		touchY = 0,
		down = 0,
		speed = 0,
		sincePress = LONG_AGO,
		sinceReady = LONG_AGO,
		sinceFire = LONG_AGO,
		sinceDeny = LONG_AGO,
	}
end

-- A finger came down at (x, y), in radiuses from the middle.
function PhasePad.press(s: State, x: number, y: number)
	s.held = true
	s.pressed = true
	PhasePad.touch(s, x, y)
end

-- The finger moved.
function PhasePad.touch(s: State, x: number, y: number)
	local far = max(1, math.sqrt(x * x + y * y) / 0.5) -- keep its light on the cap
	s.touchX, s.touchY = x / far, y / far
end

function PhasePad.release(s: State)
	s.held = false
end

local function approach(from: number, to: number, rate: number, dt: number): number
	local v = from + (to - from) * (1 - exp(-rate * dt))
	return if math.abs(to - v) < 0.002 then to else v
end

-- Move on by `dt` seconds. `fill` is the meter, or the phase time left while phasing.
-- `riding` is off between runs, when a press only means "go again".
function PhasePad.step(s: State, fill: number, full: boolean, phasing: boolean, riding: boolean, dt: number): Beat?
	local beat: Beat? = nil
	s.t += dt
	s.sincePress += dt
	s.sinceReady += dt
	s.sinceFire += dt
	s.sinceDeny += dt
	if s.pressed then
		s.pressed = false
		s.sincePress = 0
		s.hold = TAP_SECONDS
		beat = "press"
		if riding and not full and not phasing then
			s.sinceDeny = 0
			beat = "deny"
		end
	end
	if full and not s.full then
		s.sinceReady = 0
		beat = beat or "ready"
	end
	if phasing and not s.phasing then
		s.sinceFire = 0
		beat = "fire"
	end
	s.full, s.phasing = full, phasing

	s.fill = clamp(approach(s.fill, fill, 16, dt), 0, 1)
	s.ready = approach(s.ready, if full then 1 else 0, 14, dt)
	s.phase = approach(s.phase, if phasing then 1 else 0, 14, dt)

	-- In fast and firm, out with a bounce.
	local target = if s.held or s.hold > 0 then 1 else 0
	local stiff, damp = 700, 15
	if target == 1 then
		stiff, damp = 3200, 80
	end
	local left = min(dt, 0.1)
	while left > 0 do
		local h = min(left, 1 / 240)
		left -= h
		s.speed += ((target - s.down) * stiff - s.speed * damp) * h
		s.down += s.speed * h
	end
	if target == 0 and math.abs(s.down) < 0.002 and math.abs(s.speed) < 0.05 then
		s.down, s.speed = 0, 0
	end
	s.hold = max(0, s.hold - dt)
	return beat
end

-- Reduced Motion: keep what tells you something (ring, lights, cap in or out), drop the rest.
function PhasePad.calm(s: State)
	s.t = 0
	s.down = if s.held or s.hold > 0 then 1 else 0
	s.speed = 0
	s.sincePress, s.sinceReady, s.sinceFire = LONG_AGO, LONG_AGO, LONG_AGO
end

-- Where the cap is and how big, for the word on it: x, y in pixels, and a scale.
function PhasePad.cap(s: State): (number, number, number)
	local r = s.r
	local down = s.down
	local x, y = 0, r * (0.1 * down - 0.07)
	-- It leans towards the finger.
	x += s.touchX * r * 0.07 * clamp(down, 0, 1)
	y += s.touchY * r * 0.05 * clamp(down, 0, 1)
	-- "No": a quick shake that dies out.
	local d = s.sinceDeny
	if d < DENY_SECONDS then
		x += r * 0.13 * sin(d * 48) * (1 - d / DENY_SECONDS)
	end
	-- Humming with speed.
	x += r * 0.012 * s.phase * sin(s.t * 71)
	y += r * 0.012 * s.phase * sin(s.t * 83)
	local scale = 1 - 0.1 * down
	scale += 0.2 * exp(-6 * s.sinceReady) * cos(15 * s.sinceReady)
	scale += 0.14 * exp(-7 * s.sinceFire) * cos(13 * s.sinceFire)
	scale += 0.025 * s.ready * sin(s.t * 7)
	return x, y, scale
end

-- How strong the word is.
function PhasePad.word(s: State): number
	return 0.6 + 0.4 * max(s.ready, s.phase, clamp(s.down, 0, 1))
end

local function mix(a: Rgb, b: Rgb, t: number): Rgb
	return { a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, a[3] + (b[3] - a[3]) * t }
end

-- A disc that fades from `top` to `bottom`.
local function disc(c: Canvas, x: number, y: number, size: number, top: Rgb, a1: number, bottom: Rgb, a2: number)
	local s = put(c, x, y, size, size, top, 1, size)
	if s then
		s.alpha = a1
		s.grad = 2
		s.r2, s.g2, s.b2, s.alpha2 = bottom[1], bottom[2], bottom[3], a2
	end
end

-- A ring running outwards.
local function wave(c: Canvas, r: number, since: number, seconds: number, from: number, to: number, thick: number, color: Rgb)
	local p = since / seconds
	if p < 0 or p >= 1 then
		return
	end
	local out = r * (from + (to - from) * (1 - (1 - p) ^ 3))
	ring(c, 0, 0, out * 2, out * 2, color, (1 - p) * 0.85, r * thick * (1 - p), out)
end

function PhasePad.paint(c: Canvas, s: State, look: Look)
	c.count = 0
	local r = s.r
	if r < 1 then
		return
	end
	local t = s.t
	local breath = 0.5 + 0.5 * sin(t * 7)
	local lit = max(s.phase, s.ready * (0.8 + 0.2 * breath))
	local flash = max(exp(-9 * s.sinceFire), 0.7 * exp(-8 * s.sinceReady))
	local x, y, scale = PhasePad.cap(s)

	-- Light behind it.
	for i = 1, 4 do
		dot(c, 0, 0, r * 2 * (1 + 0.1 * i + 0.03 * i * breath * s.ready), look.color, 0.13 * lit + 0.1 * flash)
	end

	-- The socket it sits in.
	dot(c, 0, 0, r * 2, INK, 0.62)

	-- The ring: full pieces lit, the rest faint. Pressed too early, the missing part blinks.
	local warn = clamp(1 - s.sinceDeny / DENY_SECONDS, 0, 1)
	local blink = warn * (0.6 + 0.4 * cos(s.sinceDeny * 28))
	local low = if s.phasing and s.fill < LOW then 0.5 + 0.5 * cos(t * 30) else 1
	local on = mix(look.color, look.bright, 0.25 + 0.6 * max(lit, flash))
	local long, thick = r * RING * TAU / PIECES * 0.72, r * 0.1
	for i = 1, PIECES do
		local a = (i - 0.5) / PIECES * TAU
		local part = clamp(s.fill * PIECES - (i - 1), 0, 1)
		local color = if part > 0 then on else mix(WHITE, WARN, warn)
		local alpha = if part > 0 then (0.3 + 0.7 * part) * low else 0.13 + 0.87 * blink
		put(c, r * RING * sin(a), -r * RING * cos(a), long, thick, color, alpha, thick / 2, math.deg(a))
	end
	-- The end of the ring, so it's easy to see moving.
	if s.fill > 0.02 and s.fill < 0.99 then
		local a = s.fill * TAU
		local hx, hy = r * RING * sin(a), -r * RING * cos(a)
		dot(c, hx, hy, r * 0.34, look.color, 0.35)
		dot(c, hx, hy, r * 0.17, WHITE, 0.95)
	end
	-- Ready: two lights chase each other round.
	if s.ready > 0.05 then
		for k = 0, 1 do
			for i = 0, 3 do
				local a = t * 3.2 + k * math.pi - i * 0.16
				dot(c, r * RING * sin(a), -r * RING * cos(a), r * (0.17 - 0.03 * i), WHITE, s.ready * (0.95 - 0.22 * i))
			end
		end
	end

	-- The cap: a side that shows while it's up, then the top.
	local size = r * CAP * 2 * scale
	local depth = r * 0.11 * clamp(1 - s.down, 0, 1.3)
	local top = mix(mix(look.dark, WHITE, 0.16), mix(look.color, WHITE, 0.12), lit)
	local bottom = mix(look.dark, mix(look.color, INK, 0.42), lit)
	dot(c, x, y + depth, size, mix(bottom, INK, 0.55), 1)
	disc(c, x, y, size, mix(top, look.bright, flash * 0.8), 1, mix(bottom, look.bright, flash * 0.6), 1)
	-- Shine on the upper half, gone when it's pushed in.
	local shine = put(c, x, y - size * 0.24, size * 0.62, size * 0.34, WHITE, 1, size)
	if shine then
		shine.grad = 2
		shine.alpha = 0.3 * clamp(1 - 0.7 * s.down, 0, 1)
		shine.r2, shine.g2, shine.b2, shine.alpha2 = 255, 255, 255, 0
	end
	ring(c, x, y, size, size, look.bright, 0.25 + 0.45 * lit, r * 0.025, size / 2)
	-- Light under the finger.
	local under = clamp(s.down, 0, 1)
	if under > 0.02 then
		for i = 1, 3 do
			dot(c, x + s.touchX * r * 0.7, y + s.touchY * r * 0.7, r * 0.27 * i, look.bright, 0.17 * under)
		end
	end

	-- What flies off it.
	if s.sincePress < 0.35 then
		wave(c, r, s.sincePress, 0.35, 0.8, 1.3, 0.07, look.bright)
	end
	wave(c, r, s.sinceReady, BURST_SECONDS, 0.9, 1.75, 0.14, look.bright)
	wave(c, r, s.sinceFire, BURST_SECONDS, 0.8, 2, 0.22, look.bright)
	wave(c, r, s.sinceFire - 0.08, BURST_SECONDS, 0.8, 1.6, 0.12, look.color)
	local p = s.sinceFire / BURST_SECONDS
	if p < 1 then
		for i = 1, SPARKS do
			local a = (i + 0.35 * sin(i * 5.3)) / SPARKS * TAU
			local far = 0.85 + 0.2 * sin(i * 3.7)
			local tip = r * (1 + far * (1 - (1 - p) ^ 3))
			local tail = tip - r * 0.45 * (1 - p)
			line(c, tail * sin(a), -tail * cos(a), tip * sin(a), -tip * cos(a), r * 0.07 * (1 - p), look.bright, 1 - p)
		end
	end
	-- Phasing: streaks of speed whirl round it.
	if s.phase > 0.05 then
		for k = 0, 2 do
			for i = 0, 2 do
				local a = -t * 11 + k * TAU / 3 + i * 0.24
				local out = r * 1.17
				put(c, out * sin(a), -out * cos(a), r * 0.3, r * (0.07 - 0.015 * i), look.bright, s.phase * (0.85 - 0.27 * i), r, math.deg(a))
			end
		end
	end
end

return PhasePad
