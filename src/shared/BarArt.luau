--!strict
-- Draws the phase bar for every GUI skin. Pure maths: a painter looks at the time and
-- the meter and writes a list of plain shapes (rectangles, pills, circles, rings) onto a
-- canvas; client/PhaseBar shows them with frames. Nothing here keeps state, so the shop
-- previews, the tests and the game all get the same picture.
--
-- Positions are pixels from the bar's top left corner. The bar itself is `w` by `h`;
-- effects may reach outside it, up to BarArt.REACH bar heights, and no further, so they
-- stay clear of the text around the bar.
--
-- The rule every skin follows: the fill is always clearly brighter than the empty part,
-- and nothing covers the point where it ends (tests/BarArt.spec measures this).

local HudSkins = require("./HudSkins")

type Rgb = { number }

export type Shape = {
	x: number, -- centre
	y: number,
	w: number,
	h: number,
	r: number, -- colour, 0..255
	g: number,
	b: number,
	alpha: number, -- 1 = solid
	round: number, -- corner radius in pixels
	rot: number, -- degrees
	ring: number, -- line thickness of a hollow shape, 0 = filled
	-- A filled shape can fade from the colour above to a second one: 0 = plain, 1 = left to
	-- right, 2 = top to bottom (both before it's turned by `rot`).
	grad: number,
	r2: number,
	g2: number,
	b2: number,
	alpha2: number,
}

export type Canvas = { shapes: { Shape }, count: number }

export type State = {
	w: number,
	h: number,
	t: number, -- seconds, any start
	fill: number, -- 0..1
	ready: number, -- 0..1, eases to 1 while the meter is full
	phase: number, -- 0..1, eases to 1 while phasing
	burst: number, -- seconds since it last filled up or went off (large = long ago)
	gain: number, -- 0..1, jumps up when a phase block tops it up, then fades
	full: boolean, -- what the meter said last step
	phasing: boolean,
}

type Painter = (Canvas, State) -> ()

local BarArt = {}

-- How far effects may reach past the bar, in bar heights.
BarArt.REACH = { side = 2.8, up = 1.5, down = 1.3 }
BarArt.MAX_SHAPES = 140

local BURST_SECONDS = 0.55
local TAU = math.pi * 2
local WHITE: Rgb = { 255, 255, 255 }

local sin, cos, max, min, floor, ceil, abs = math.sin, math.cos, math.max, math.min, math.floor, math.ceil, math.abs

function BarArt.canvas(): Canvas
	return { shapes = {}, count = 0 }
end

-- Tools -----------------------------------------------------------------------------

-- A filled shape by its centre. Shapes are reused, so drawing makes no garbage.
local function put(c: Canvas, x: number, y: number, w: number, h: number, color: Rgb, alpha: number, round: number?, rot: number?): Shape?
	if alpha <= 0.01 or w <= 0 or h <= 0 then
		return nil
	end
	local n = c.count + 1
	c.count = n
	local s = c.shapes[n]
	if not s then
		s = { x = 0, y = 0, w = 0, h = 0, r = 0, g = 0, b = 0, alpha = 1, round = 0, rot = 0, ring = 0, grad = 0, r2 = 0, g2 = 0, b2 = 0, alpha2 = 1 }
		c.shapes[n] = s
	end
	s.x, s.y = x, y
	-- Thinner than a pixel can vanish on a phone.
	s.w, s.h = max(1, w), max(1, h)
	s.r, s.g, s.b = color[1], color[2], color[3]
	s.alpha = min(1, alpha)
	s.round = max(0, min(round or 0, s.w / 2, s.h / 2))
	s.rot = rot or 0
	s.ring = 0
	s.grad = 0
	return s
end

-- Make a filled shape fade from one colour and strength to another, along its length or
-- (`down`) from top to bottom. One faded shape does the work of a row of plain ones.
local function shade(s: Shape?, from: Rgb, alpha: number, to: Rgb, alpha2: number, down: boolean?)
	if s then
		s.r, s.g, s.b, s.alpha = from[1], from[2], from[3], math.clamp(alpha, 0, 1)
		s.r2, s.g2, s.b2, s.alpha2 = to[1], to[2], to[3], math.clamp(alpha2, 0, 1)
		s.grad = if down then 2 else 1
	end
end

-- A filled rectangle by its edges.
local function box(c: Canvas, x0: number, y0: number, x1: number, y1: number, color: Rgb, alpha: number, round: number?)
	put(c, (x0 + x1) / 2, (y0 + y1) / 2, x1 - x0, y1 - y0, color, alpha, round)
end

local function dot(c: Canvas, x: number, y: number, size: number, color: Rgb, alpha: number)
	put(c, x, y, size, size, color, alpha, size)
end

-- A soft light: see-through circles inside each other, enough of them to blend.
local function glow(c: Canvas, x: number, y: number, size: number, color: Rgb, alpha: number)
	for i = 1, 5 do
		dot(c, x, y, size * (1.18 - 0.18 * i), color, alpha * 0.24)
	end
end

local function ring(c: Canvas, x: number, y: number, w: number, h: number, color: Rgb, alpha: number, thickness: number, round: number)
	local s = put(c, x, y, w, h, color, alpha, round)
	if s then
		s.ring = max(1, thickness)
	end
end

local function line(c: Canvas, x0: number, y0: number, x1: number, y1: number, thickness: number, color: Rgb, alpha: number): Shape?
	local dx, dy = x1 - x0, y1 - y0
	local length = math.sqrt(dx * dx + dy * dy)
	-- A little longer than the gap, so joined lines have no notch at the corner.
	return put(c, (x0 + x1) / 2, (y0 + y1) / 2, length + thickness * 0.8, thickness, color, alpha, thickness, math.deg(math.atan2(dy, dx)))
end

-- The same pens for other drawings (shared/LessonArt).
BarArt.pen = { put = put, box = box, dot = dot, ring = ring, line = line, shade = shade }

local function mix(a: Rgb, b: Rgb, t: number): Rgb
	return { a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, a[3] + (b[3] - a[3]) * t }
end

-- A steady random number 0..1 for a pair of whole numbers.
local function hash(i: number, j: number?): number
	local v = sin(i * 127.1 + (j or 0) * 311.7) * 43758.5453
	return v - floor(v)
end

-- A smooth random walk between -1 and 1 as `v` grows; each `i` takes its own way.
local function wander(i: number, v: number): number
	local n = floor(v)
	local f = v - n
	local a, b = hash(i, n), hash(i, n + 1)
	return (a + (b - a) * f * f * (3 - 2 * f)) * 2 - 1
end

-- Particle `i` of a stream: how far through its life it is (0..1) and which life it is
-- on, so each life can start somewhere new.
local function life(t: number, i: number, seconds: number): (number, number)
	local v = t / seconds + hash(i, 7)
	local n = floor(v)
	return v - n, n
end

local function smooth(x: number): number
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

-- 1 just after filling up or going off, easing to 0.
local function kick(s: State): number
	local p = math.clamp(1 - s.burst / BURST_SECONDS, 0, 1)
	return p * p
end

-- The frame, then the dark empty part.
local function trough(c: Canvas, s: State, frame: Rgb, empty: Rgb, border: number, round: number)
	box(c, -border, -border, s.w + border, s.h + border, frame, 1, round + border)
	box(c, 0, 0, s.w, s.h, empty, 1, round)
end

-- A see-through mark inside the fill, left out where it would poke out of it.
local function inFill(s: State, x: number, half: number): boolean
	return x - half >= 0 and x + half <= s.w * s.fill
end

-- The outline that swells off the bar when it fills up or goes off.
local function shockwave(c: Canvas, s: State, color: Rgb, round: number)
	local p = s.burst / BURST_SECONDS
	if p >= 1 then
		return
	end
	local out = s.h * 1.05 * (1 - (1 - p) ^ 3)
	ring(c, s.w / 2, s.h / 2, s.w + out * 2, s.h + out * 2, color, (1 - p) * 0.8, s.h * 0.12 * (1 - p), round + out)
end

-- A soft light behind the whole bar.
local function halo(c: Canvas, s: State, color: Rgb, strength: number)
	for i = 1, 5 do
		local out = s.h * 0.15 * i
		box(c, -out, -out, s.w + out, s.h + out, color, strength * 0.075, out + s.h * 0.3)
	end
end

-- What makes the fill look like glass or metal and not a flat strip: light along its top
-- that fades down, shade along its bottom that fades up.
local function gloss(c: Canvas, s: State, inset: number, strength: number, dark: Rgb, round: number?)
	local x1 = inset + (s.w - inset * 2) * s.fill
	if x1 - inset < 1 then
		return
	end
	local h = s.h - inset * 2
	local mid, wide = (inset + x1) / 2, x1 - inset
	shade(put(c, mid, inset + h * 0.23, wide, h * 0.46, WHITE, 1, round), WHITE, 0.5 * strength, WHITE, 0.06 * strength, true)
	shade(put(c, mid, inset + h * 0.76, wide, h * 0.48, WHITE, 1, round), dark, 0, dark, 0.5 * strength, true)
end

-- The fill as one shape that brightens towards its end.
local function beam(c: Canvas, s: State, inset: number, from: Rgb, to: Rgb, round: number?)
	local x1 = inset + (s.w - inset * 2) * s.fill
	if x1 - inset >= 0.5 then
		shade(put(c, (inset + x1) / 2, s.h / 2, x1 - inset, s.h - inset * 2, WHITE, 1, round), from, 1, to, 1)
	end
end

-- Shade under the upper lip of the empty part, so it reads as a groove.
local function groove(c: Canvas, s: State, color: Rgb, round: number)
	shade(put(c, s.w / 2, s.h * 0.24, s.w, s.h * 0.48, WHITE, 1, round), { 0, 0, 0 }, 0.6, color, 0, true)
end

local function pulse(s: State): number
	return 0.5 + 0.5 * sin(s.t * 6)
end

-- How lit up the whole bar is: off while charging, breathing when ready, on in phase.
local function lit(s: State): number
	return max(s.phase, s.ready * (0.55 + 0.45 * pulse(s)))
end

local art: { [string]: Painter } = {}

-- Classic -----------------------------------------------------------------------------
-- The original teal bar with a charge running through it, a bright head and side brackets
-- that snap outwards when it's ready.
art[""] = function(c: Canvas, s: State)
	local w, h, t = s.w, s.h, s.t
	local TEAL: Rgb, BRIGHT: Rgb = { 0, 190, 155 }, { 200, 255, 245 }
	local on = lit(s)
	local head = w * s.fill
	halo(c, s, TEAL, on + 0.5 * s.gain)
	trough(c, s, mix({ 0, 120, 105 }, BRIGHT, on * 0.7), { 6, 20, 24 }, h * 0.08, h * 0.2)
	groove(c, s, { 6, 20, 24 }, h * 0.2)
	-- Marks waiting in the empty part; the charge runs over them.
	for i = 1, 15 do
		put(c, w * i / 16, h / 2, max(1, h * 0.05), h * (if i % 4 == 0 then 0.7 else 0.26), TEAL, if i % 4 == 0 then 0.5 else 0.3)
	end
	beam(c, s, h * 0.1, mix({ 0, 84, 84 }, { 40, 205, 180 }, on), mix({ 0, 205, 170 }, BRIGHT, on * 0.75 + 0.25 * s.gain), h * 0.1)
	-- Arrows running towards the end of the fill, brighter as they near it, much faster in
	-- phase.
	local gap = h * 1.3
	local shift = (t * h * (1.6 + 4 * s.phase)) % gap
	for i = 0, floor(w / gap) do
		local x = i * gap + shift
		if inFill(s, x, h * 0.5) and x < head - h * 0.6 then
			local a = (0.12 + 0.5 * (x / head) ^ 2) * (0.75 + 0.25 * on) * min(1, (x - h * 0.4) / h)
			for k = -1, 1, 2 do
				put(c, x, h * (0.5 + 0.17 * k), h * 0.52, h * 0.13, BRIGHT, a, h, -42 * k)
			end
		end
	end
	gloss(c, s, h * 0.1, 0.8, { 0, 30, 40 }, h * 0.1)
	-- When it's ready a shine sweeps across.
	if s.ready > 0.05 then
		local x = (t * 0.55 % 1) * w * 1.3 - w * 0.15
		if inFill(s, x, h * 0.9) then
			put(c, x, h / 2, h * 0.5, h * 0.8, WHITE, 0.5 * s.ready, 0, 0)
			put(c, x - h * 0.45, h / 2, h * 0.14, h * 0.8, WHITE, 0.4 * s.ready, 0, 0)
		end
	end
	-- The head: a hot edge with a light round it.
	if s.fill > 0.01 and s.fill < 0.995 then
		glow(c, head, h / 2, h * 2, BRIGHT, 0.26 + 0.3 * s.phase + 0.3 * s.gain)
		-- A streak of light trailing off it both ways.
		shade(put(c, max(head / 2, head - h * 1.1), h / 2, min(head, h * 2.2), h * 0.22, WHITE, 1, h), BRIGHT, 0, WHITE, 0.9)
		put(c, head - h * 0.08, h / 2, h * 0.16, h * 1.12, WHITE, 0.95, h * 0.08)
	end
	-- Side brackets.
	local out = h * (0.42 + 0.3 * s.ready + 0.12 * on * sin(t * 9) + 1.1 * kick(s))
	for side = -1, 1, 2 do
		local x = if side < 0 then -out else w + out
		local color = mix(TEAL, BRIGHT, on)
		put(c, x, h / 2, h * 0.14, h * 1.1, color, 0.9, h * 0.07)
		put(c, x - side * h * 0.12, -h * 0.02, h * 0.3, h * 0.12, color, 0.9, h * 0.06)
		put(c, x - side * h * 0.12, h * 1.02, h * 0.3, h * 0.12, color, 0.9, h * 0.06)
	end
	-- Sparks thrown off the head while it drains.
	if s.phase > 0.05 then
		for i = 1, 12 do
			local p, n = life(t, i, 0.4 + 0.25 * hash(i))
			local a = (hash(i, n) - 0.5) * 2
			dot(c, min(w + h * 2, head + h * 2.6 * p), h / 2 + a * h * 1.1 * p, h * 0.2 * (1 - p), BRIGHT, s.phase * (1 - p))
		end
	end
	shockwave(c, s, BRIGHT, h * 0.2)
end

-- Dark Goop --------------------------------------------------------------------------
-- Black slime that has swallowed the bar and is spilling off it: strands ooze off the
-- bottom, stretch, and let go of a drop; feelers curl up out of the top, longer when it's
-- ready, and whip about in phase. Everything wet has a shine on it.
do
	local BLACK: Rgb, RIM: Rgb, SHINE: Rgb = { 13, 5, 22 }, { 112, 44, 190 }, { 205, 165, 255 }
	local FEELERS, STRANDS = 5, 6

	-- A strand's life: it oozes out slowly, thins as it stretches, then the drop lets go
	-- and what's left springs back. Returns where it hangs, how long it is, how far the
	-- drop has fallen (0 while it still hangs) and the drop's size.
	local function strand(s: State, i: number): (number, number, number, number)
		local h = s.h
		local p = life(s.t * (1 + 0.8 * s.phase), i + 3, 3.4 + 2.2 * hash(i, 5))
		local x = s.w * ((i - 0.5) / STRANDS + 0.07 * (hash(i, 1) - 0.5))
		local full = h * (0.62 + 0.24 * hash(i, 2) + 0.1 * max(s.ready, s.phase))
		local size = h * (0.3 + 0.12 * hash(i, 4))
		if p < 0.72 then
			return x, full * (0.35 + 0.65 * smooth(p / 0.72) ^ 1.6), 0, size * (0.7 + 0.3 * smooth(p / 0.6))
		end
		local q = (p - 0.72) / 0.28
		-- Springs back past its rest and settles.
		return x, full * (0.35 + 0.65 * math.exp(-q * 7) * cos(q * 9)), q, size
	end

	-- A feeler is a wide foot narrowing to a neck, then a thin end that lags behind and
	-- hooks over, with a bead of slime on it.
	local function feeler(s: State, i: number): (number, number, number, number, number, number)
		local h, t = s.h, s.t
		local x = s.w * ((i - 0.5) / FEELERS + 0.08 * (hash(i, 11) - 0.5))
		local up = max(s.ready, s.phase)
		local pace = t * (1.2 + 0.6 * hash(i, 12)) + i * 2.1
		local long = h * (0.62 + 0.22 * hash(i, 13) + 0.1 * sin(pace) + 0.28 * up + 0.12 * kick(s))
		local sway = 0.3 * sin(pace * 0.8) + 0.3 * s.phase * sin(t * 9 + i * 1.7)
		local hook = 0.5 * sin(pace * 0.8 - 1.1) + 0.45 * s.phase * sin(t * 9 + i * 1.7 - 1.2) + 0.35 * (if hash(i, 14) > 0.5 then 1 else -1)
		return x, h * (0.46 + 0.2 * hash(i, 15)), x + long * sway * 0.4, -long * 0.56, x + long * (sway * 0.7 + hook * 0.55), -long
	end

	-- The whole slime in one colour, `grow` bigger all round. Drawn once for the rim and
	-- once in black on top, so the rim runs round the outside of all of it as one piece.
	local function slime(c: Canvas, s: State, color: Rgb, grow: number)
		local w, h, t = s.w, s.h, s.t
		local g = grow * 2
		for i = 1, FEELERS do
			local x, half, nx, ny, tx, ty = feeler(s, i)
			local thick = h * 0.26
			line(c, x - half, h * 0.04, nx - h * 0.02, ny, thick + g, color, 1)
			line(c, x + half, h * 0.04, nx + h * 0.02, ny, thick + g, color, 1)
			local bx, by = nx * 0.72 + tx * 0.28 - (tx - nx) * 0.12, ny * 0.5 + ty * 0.5
			line(c, x, 0, nx, ny, half * 0.9 + g, color, 1)
			line(c, nx, ny, bx, by, h * 0.29 + g, color, 1)
			line(c, bx, by, tx, ty, h * 0.19 + g, color, 1)
		end
		for i = 1, STRANDS do
			local x, long, fell, size = strand(s, i)
			-- A fat, slower lobe hangs either side, so it looks poured and not stuck on.
			for side = -1, 1, 2 do
				local k = i * 2 + side
				local low = h * (1.27 + 0.26 * hash(k, 21) + 0.05 * sin(t * 0.9 + k * 1.3) + 0.08 * min(1, long / h))
				local wide = h * (0.4 + 0.16 * hash(k, 22))
				put(c, x + side * h * (0.3 + 0.1 * hash(k, 23)), (h * 0.7 + low) / 2, wide + g, low - h * 0.7 + g, color, 1, h)
			end
			local tip = h * 1.1 + long
			line(c, x, h, x, tip, h * (0.28 - 0.1 * min(1, long / h)) + g, color, 1)
			if fell == 0 then
				dot(c, x, tip, size + g, color, 1)
			elseif fell < 0.8 then
				local y = min(h * 2.08, tip + h * 0.25 + h * 2.6 * fell * fell)
				local gone = 1 - smooth((y / h - 1.75) * 3.2)
				put(c, x, y - size * 0.35, size * 0.5 + g, size * 1.1 + g, color, gone, size)
				dot(c, x, y, size + g, color, gone)
			end
		end
		-- The body, sagging over both ends.
		box(c, -h * 0.3 - grow, -h * 0.16 - grow, w + h * 0.3 + grow, h * 1.16 + grow, color, 1, h * 0.55)
		for side = -1, 1, 2 do
			local x = if side < 0 then -h * 0.22 else w + h * 0.22
			local sag = h * (0.16 + 0.07 * sin(t * 1.1 + side))
			put(c, x, h * 0.72 + sag / 2, h * 0.74 + g, h * 1.1 + sag + g, color, 1, h)
		end
	end

	art.goop = function(c: Canvas, s: State)
		local w, h, t = s.w, s.h, s.t
		local on = lit(s)
		local head = w * s.fill
		halo(c, s, { 130, 40, 255 }, 0.5 + 0.8 * on)
		slime(c, s, mix(RIM, { 205, 130, 255 }, on * 0.8), h * 0.08)
		slime(c, s, BLACK, 0)
		-- Wet shine: a streak up each feeler, a glint on each drop, and light inside the
		-- drops that hang under the filled part.
		for i = 1, FEELERS do
			local x, half, nx, ny = feeler(s, i)
			line(c, (x - half + nx) / 2, ny * 0.45, nx - h * 0.07, ny * 1.05, h * 0.07, SHINE, 0.55 + 0.3 * on)
		end
		for i = 1, STRANDS do
			local x, long, fell, size = strand(s, i)
			if fell == 0 then
				local y = h * 1.1 + long
				if x < head then
					dot(c, x, y, size * 0.72, { 160, 60, 245 }, 0.9)
				end
				dot(c, x - size * 0.16, y - size * 0.16, size * 0.3, { 235, 215, 255 }, 0.9)
			end
		end
		-- The window, and glowing slime in it.
		box(c, 0, h * 0.12, w, h * 0.88, { 32, 13, 50 }, 1, h * 0.3)
		if head > 1 then
			local dark, light = mix({ 125, 30, 215 }, { 175, 80, 255 }, on), mix({ 200, 90, 255 }, { 245, 205, 255 }, on * 0.8 + 0.2 * s.gain)
			shade(put(c, head / 2, h / 2, head, h * 0.76, WHITE, 1, h * 0.3), dark, 1, light, 1)
			-- A wet shine along the top of it.
			shade(put(c, head / 2, h * 0.27, max(1, head - h * 0.4), h * 0.18, WHITE, 1, h), WHITE, 0.15, WHITE, 0.5)
			local p, n = life(t, 21, 1.5)
			local x = w * hash(1, n + 9)
			if inFill(s, x, h * 0.25) then
				dot(c, x, h * (0.78 - 0.45 * p), h * 0.26 * sin(p * math.pi), { 250, 225, 255 }, 0.5)
			end
			-- It creeps forward in fat lobes.
			if s.fill < 0.99 and head > h * 0.5 then
				for i = 1, 3 do
					local y = h * (0.07 + 0.215 * i)
					local out = h * 0.09 * (1 + sin(t * 2.6 + i * 2.2))
					put(c, head + out - h * 0.25, y, h * 0.62, h * 0.3, light, 1, h)
				end
			end
		end
		-- Runs of black slime creeping over the top edge of the window, into it.
		for i = 1, 5 do
			local x = w * (i - 0.5 + 0.8 * (hash(i, 31) - 0.5)) / 5
			local low = h * (0.25 + 0.08 * sin(t * (0.7 + 0.5 * hash(i, 32)) + i * 1.9))
			put(c, x, low / 2 - h * 0.05, h * (0.22 + 0.18 * hash(i, 33)), low + h * 0.1, BLACK, 1, h)
		end
		shade(put(c, w * 0.3, -h * 0.02, w * 0.44, h * 0.09, SHINE, 1, h), SHINE, 0.6 + 0.3 * on, SHINE, 0)
		shockwave(c, s, { 190, 110, 255 }, h * 0.5)
	end
end

-- Laser Sight ------------------------------------------------------------------------
-- A gunmetal bar with an emitter on each end. The sights reach further as it charges; at
-- full they lock on. A scope rides the end of the fill.
art.laser = function(c: Canvas, s: State)
	local w, h, t = s.w, s.h, s.t
	local RED: Rgb, HOT: Rgb = { 255, 32, 48 }, { 255, 225, 215 }
	local on = lit(s)
	local head = w * s.fill
	local flick = 0.85 + 0.15 * sin(t * 21)
	halo(c, s, RED, 0.25 + 0.7 * on)
	-- The sights: a beam out of each side with a dot at its end, and two thin ones that
	-- sweep up and down.
	for side = -1, 1, 2 do
		local x0 = if side < 0 then -h * 0.45 else w + h * 0.45
		local length = min(h * 1.85, h * (0.6 + 1.0 * s.fill * (1 - s.phase) + 0.45 * s.ready + 1.3 * s.phase))
		local x1 = x0 + side * length
		local thick = h * (0.09 + 0.12 * on + 0.15 * kick(s))
		line(c, x0, h / 2, x1, h / 2, thick * 3.2, RED, 0.22 * flick)
		line(c, x0, h / 2, x1, h / 2, thick * 1.7, RED, 0.75 * flick)
		line(c, x0, h / 2, x1, h / 2, thick * 0.7, HOT, 0.95)
		glow(c, x1, h / 2, h * (0.5 + 0.3 * on), RED, 0.9)
		dot(c, x1, h / 2, h * (0.14 + 0.06 * on), WHITE, 1)
		local sweep = 0.42 * sin(t * (1.6 + 5 * s.phase)) * (1 - 0.6 * s.ready) + 0.2 * s.ready
		for k = -1, 1, 2 do
			local a = sweep * k + 0.12 * k
			local far = length * 0.95
			line(c, x0, h / 2 + k * h * 0.28, x0 + side * far * cos(a), h / 2 + k * h * 0.28 + far * sin(a), h * 0.055, RED, 0.35 + 0.45 * on)
		end
	end
	trough(c, s, mix({ 52, 56, 66 }, { 150, 60, 66 }, on * 0.6), { 22, 7, 10 }, h * 0.12, h * 0.08)
	-- Emitters.
	for side = -1, 1, 2 do
		local x = if side < 0 then -h * 0.25 else w + h * 0.25
		shade(put(c, x, h / 2, h * 0.5, h * 1.24, WHITE, 1, h * 0.1), { 128, 134, 152 }, 1, { 40, 42, 52 }, 1, true)
		put(c, x, h / 2, h * 0.5, h * 0.62, { 34, 36, 44 }, 1, h * 0.06)
		put(c, x + side * h * 0.16, h / 2, h * 0.18, h * 0.4, mix(RED, HOT, on), 1, h * 0.06)
	end
	-- The fill is one fat beam: red outside, white hot in the middle.
	groove(c, s, { 22, 7, 10 }, h * 0.08)
	beam(c, s, h * 0.12, mix({ 120, 4, 18 }, { 235, 26, 40 }, on), mix({ 255, 40, 56 }, { 255, 110, 100 }, on))
	if head > h * 0.3 then
		local core = h * (0.18 + 0.05 * sin(t * 17) + 0.16 * s.phase + 0.1 * s.gain)
		-- The heart of it swells out of nothing towards the scope.
		local x0 = h * 0.12
		local mid, wide = (x0 + head) / 2, head - x0
		shade(put(c, mid, h / 2 - core * 0.75, wide, core * 1.5, WHITE, 1), { 255, 120, 110 }, 0, { 255, 150, 140 }, 0.85, true)
		shade(put(c, mid, h / 2 + core * 0.75, wide, core * 1.5, WHITE, 1), { 255, 150, 140 }, 0.85, { 255, 120, 110 }, 0, true)
		shade(put(c, mid, h / 2, wide, core * 0.9, WHITE, 1, h), { 255, 160, 150 }, 0.8, { 255, 245, 240 }, 1)
		-- Pulses racing down it.
		for i = 1, 3 do
			local p = life(t * (1 + 2 * s.phase), i, 1.1)
			local long = min(h * 1.6, wide * 0.4)
			shade(put(c, x0 + long / 2 + (wide - long) * p, h / 2, long, core * 1.5, WHITE, 1, h), WHITE, 0, WHITE, 0.75 * sin(p * math.pi))
		end
	end
	-- Range marks.
	for i = 1, 9 do
		put(c, w * i / 10, h * 0.9, max(1, h * 0.05), h * (if i == 5 then 0.3 else 0.16), { 255, 190, 185 }, 0.6)
	end
	-- The scope: loose and turning while charging, tight when it locks.
	local size = h * (1.75 - 0.45 * s.ready + 0.35 * kick(s) + 0.1 * sin(t * 3))
	local x = math.clamp(head, 0, w)
	ring(c, x, h / 2, size, size, HOT, 0.9, h * 0.08, size)
	local spin = t * (0.8 + 5 * s.phase) * (1 - s.ready)
	for i = 0, 3 do
		local a = spin + i * TAU / 4
		local dx, dy = cos(a), sin(a)
		line(c, x + dx * size * 0.36, h / 2 + dy * size * 0.36, x + dx * size * 0.62, h / 2 + dy * size * 0.62, h * 0.09, HOT, 0.95)
	end
	glow(c, x, h / 2, h * 0.7, HOT, 0.5 + 0.4 * on)
	shockwave(c, s, RED, h * 0.1)
end

-- Overgrown --------------------------------------------------------------------------
-- A wooden planter. Vines and leaves grow along it as the meter fills, flowers open when
-- it's ready, and petals blow off in phase.
do
	local PETALS: { Rgb } = { { 255, 150, 205 }, { 255, 235, 140 }, { 235, 170, 255 }, { 255, 170, 130 } }
	local FLOWERS = { { 0.1, -0.24 }, { 0.37, 1.2 }, { 0.62, -0.26 }, { 0.9, 1.18 } }

	-- The vine's height at `x`: two of them, winding round the top and bottom edge.
	local function vineY(s: State, x: number, row: number): number
		local h = s.h
		local y = sin(x / h * 1.15 + row * 2 + 0.15 * sin(s.t * 1.4)) * h * 0.17
		return if row == 0 then y - h * 0.06 else h * 1.06 + y
	end

	local function leaf(c: Canvas, x: number, y: number, size: number, angle: number, color: Rgb)
		if size < 1 then
			return
		end
		local a = math.rad(angle)
		local cx, cy = x + cos(a) * size * 0.5, y + sin(a) * size * 0.5
		-- A long thin pill through a short fat one makes a pointed leaf, with a light vein.
		put(c, cx, cy, size * 1.05, size * 0.22, color, 1, size, angle)
		put(c, cx, cy, size * 0.78, size * 0.46, color, 1, size, angle)
		put(c, cx, cy, size * 0.7, size * 0.09, mix(color, { 225, 255, 150 }, 0.55), 1, size, angle)
	end

	art.nature = function(c: Canvas, s: State)
		local w, h, t = s.w, s.h, s.t
		local on = lit(s)
		local head = w * s.fill
		halo(c, s, { 120, 220, 70 }, 0.9 * on)
		trough(c, s, { 92, 60, 34 }, { 20, 26, 14 }, h * 0.16, h * 0.26)
		-- Light on the top board, shadow on the bottom one.
		shade(put(c, w / 2, -h * 0.08, w, h * 0.15, WHITE, 1, h * 0.06), { 150, 104, 62 }, 1, { 98, 64, 36 }, 1, true)
		shade(put(c, w / 2, h * 1.08, w, h * 0.15, WHITE, 1, h * 0.06), { 84, 54, 30 }, 1, { 46, 28, 16 }, 1, true)
		groove(c, s, { 20, 26, 14 }, h * 0.1)
		-- Wood grain.
		for i = 0, 5 do
			local x = w * (i + 0.2 + 0.5 * hash(i)) / 6
			put(c, x, if i % 2 == 0 then -h * 0.08 else h * 1.08, h * 1.4, h * 0.05, { 58, 36, 20 }, 0.9, h)
		end
		beam(c, s, h * 0.06, mix({ 44, 128, 42 }, { 104, 208, 66 }, on), mix({ 150, 226, 66 }, { 235, 255, 165 }, on * 0.7 + 0.3 * s.gain), h * 0.12)
		gloss(c, s, h * 0.06, 0.75, { 10, 60, 20 }, h * 0.12)
		-- Sunlight drifting through the fill.
		for i = 1, 6 do
			local p, n = life(t, i, 3)
			local x = w * hash(i, n)
			if inFill(s, x, h * 0.2) then
				dot(c, x, h * (0.8 - 0.6 * p), h * 0.16, { 250, 255, 200 }, 0.7 * sin(p * math.pi))
			end
		end
		if s.fill > 0.01 and s.fill < 0.99 then
			put(c, head - h * 0.06, h / 2, h * 0.14, h * 0.88, { 240, 255, 190 }, 0.95, h * 0.06)
		end
		-- Vines, as far as the meter has got. In phase they stay grown.
		local grown = max(s.fill, s.phase, 0.06) * w
		local step = w / 13
		for row = 0, 1 do
			for i = 0, 12 do
				local x0 = i * step
				local x1 = min(x0 + step, grown)
				if x1 > x0 + 1 then
					line(c, x0, vineY(s, x0, row), x1, vineY(s, x1, row), h * 0.12, if row == 0 then { 62, 130, 44 } else { 44, 104, 38 }, 1)
				end
			end
			for i = 0, 7 do
				local x = w * (i + 0.25 + 0.4 * row) / 8
				local size = h * (0.62 + 0.22 * hash(i, row)) * smooth((grown - x) / (h * 2))
				local up = if (i + row) % 3 == 0 then -1 else 1
				local out = if row == 0 then -48 * up else 48 * up
				local sway = 9 * sin(t * (1.8 + 9 * s.phase) + i * 1.3)
				-- Leaves never point across the bar: those that would are flipped outwards.
				if row == 0 and out > 0 then
					out = -132
				elseif row == 1 and out < 0 then
					out = 132
				end
				leaf(c, x, vineY(s, x, row), size, out + sway, if i % 2 == 0 then { 84, 176, 56 } else { 58, 146, 52 })
			end
		end
		-- Flowers.
		local bloom = max(smooth(s.ready), s.phase) * (1 + 0.3 * kick(s))
		for i, f in FLOWERS do
			local size = h * (0.16 + 0.24 * bloom) * smooth((grown - w * f[1]) / h + 0.5)
			if size > 1 then
				local x, y = w * f[1], h * f[2]
				local turn = t * (0.5 + 4 * s.phase) + i
				for k = 0, 4 do
					local a = turn + k * TAU / 5
					dot(c, x + cos(a) * size * 0.72, y + sin(a) * size * 0.72, size * 0.95, PETALS[i], 1)
				end
				dot(c, x, y, size * 0.8, if i == 2 then { 255, 150, 60 } else { 255, 225, 90 }, 1)
			end
		end
		-- Loose petals.
		local blow = max(s.phase, 0.7 * s.ready)
		for i = 1, 8 do
			local p, n = life(t, i + 40, 1.6 - 0.8 * s.phase)
			local x = w * hash(i, n) + h * p * (0.5 + 1.5 * s.phase)
			local y = h * (-0.5 + 1.7 * p) + h * 0.2 * sin(p * 9 + i)
			-- They pass behind the bar, not over the fill.
			local clear = if y > -h * 0.1 and y < h * 1.1 then 0 else 1
			put(c, x, y, h * 0.24, h * 0.13, PETALS[i % 4 + 1], blow * sin(p * math.pi) * clear, h, p * 300 + i * 40)
		end
		shockwave(c, s, { 200, 255, 130 }, h * 0.26)
	end
end

-- Tidal ------------------------------------------------------------------------------
-- A glass tank. The fill is water with a moving surface and a wave breaking at its front;
-- when it's ready it slops over the top.
art.water = function(c: Canvas, s: State)
	local w, h, t = s.w, s.h, s.t
	local FOAM: Rgb = { 228, 250, 255 }
	local on = lit(s)
	local head = w * s.fill
	halo(c, s, { 30, 130, 255 }, 0.2 + 0.7 * on)
	-- The surface: how far above the bottom the water stands at `x`.
	local wild = max(s.ready * 0.8, s.phase)
	local function surface(x: number, layer: number): number
		local u = x / h
		local wave = sin(u * 0.9 - t * (3 + 3 * s.phase) + layer * 1.9) * 0.6 + sin(u * 1.7 + t * 2.1 + layer) * 0.4
		local level = h * (0.84 + (0.1 + 0.16 * wild) * wave + 0.2 * wild + 0.35 * kick(s))
		-- The breaking wave at the front.
		if s.fill < 0.99 then
			local d = (head - x) / h
			level += h * (0.5 + 0.12 * sin(t * 4)) * math.exp(-(d - 0.5) * (d - 0.5) * 1.1) * min(1, head / (h * 2))
		end
		return level
	end
	-- Tank: the glass is behind the water, its rim in front.
	trough(c, s, mix({ 70, 130, 170 }, { 170, 225, 255 }, on), { 5, 20, 44 }, h * 0.1, h * 0.12)
	local deep, shallow = mix({ 10, 82, 200 }, { 36, 140, 255 }, on), mix({ 44, 176, 248 }, { 150, 230, 255 }, on * 0.8 + 0.2 * s.gain)
	-- The body of the water is one shape. Its surface is strokes laid along the wave, so it's
	-- a smooth line and not a row of steps: a dark swell behind, the water, foam on top.
	local fat = h * 0.4
	local x0, x1 = fat * 0.45, head - fat * 0.45
	local function crest(steps: number, layer: number, lift: number, thick: number, from: Rgb, to: Rgb, alpha: number)
		local ax, ay = x0, h - surface(x0, layer) + lift
		for i = 1, steps do
			local bx = x0 + (x1 - x0) * i / steps
			local by = h - surface(bx, layer) + lift
			local color = mix(from, to, (i - 0.5) / steps)
			-- Where the wave stands high, fill in under the stroke, down to the body.
			local under = (ay + by) / 2
			if thick == fat and under < h * 0.45 then
				box(c, ax - 0.5, under, bx + 0.5, h * 0.5, color, alpha)
			end
			if thick == fat and (i == 1 or i == steps) then
				-- Square off the round ends against the glass and the front.
				local out = if i == 1 then 0 else head
				local at = if i == 1 then ax else bx
				box(c, min(out, at), if i == 1 then ay else by, max(out, at), h * 0.5, color, alpha)
			end
			line(c, ax, ay, bx, by, thick, color, alpha)
			ax, ay = bx, by
		end
	end
	if x1 > x0 then
		local steps = max(3, ceil(22 * s.fill))
		crest(ceil(steps / 2), 2, h * 0.12, fat, { 10, 62, 156 }, { 16, 92, 190 }, 1)
		crest(steps, 0, fat / 2, fat, deep, shallow, 1)
		shade(put(c, head / 2, h * 0.71, head, h * 0.58, WHITE, 1, h * 0.08), deep, 1, shallow, 1)
		-- Darker toward the bottom, as deep water is.
		shade(put(c, head / 2, h * 0.7, head, h * 0.6, WHITE, 1, h * 0.08), { 2, 30, 110 }, 0, { 2, 30, 110 }, 0.55, true)
		crest(steps, 0, h * 0.05, h * 0.11, mix(FOAM, shallow, 0.45), FOAM, 0.95)
	elseif head > 0.5 then
		box(c, 0, h * 0.2, head, h, shallow, 1)
	end
	-- Foam where the wave breaks.
	if s.fill > 0.02 and s.fill < 0.99 then
		for i = 1, 6 do
			local x = head - h * 0.17 * (i - 1)
			if x > 0 then
				dot(c, x, h - surface(x, 0) + h * 0.05 * sin(t * 9 + i * 2), h * (0.32 - 0.03 * i), FOAM, 0.95)
			end
		end
		put(c, head - h * 0.05, h * 0.5, h * 0.1, h, FOAM, 0.9, h * 0.05)
	end
	for i = 1, 8 do
		local p, n = life(t, i, 1.2 + hash(i))
		local x = w * hash(i, n) + h * 0.08 * sin(p * 12)
		if inFill(s, x, h * 0.2) then
			dot(c, x, h * (0.95 - 0.7 * p), h * (0.1 + 0.1 * hash(i, 3)), FOAM, 0.6 * (1 - p))
		end
	end
	-- Drops thrown up: off the front in phase, all along the top when ready.
	local splash = max(s.phase, s.ready * 0.8, kick(s))
	if splash > 0.05 then
		for i = 1, 14 do
			local p, n = life(t, i + 60, 0.65 + 0.3 * hash(i))
			local side = (hash(i, n) - 0.5) * 2
			local x = if s.phase > 0.5 then head + side * h * 1.6 * p else w * hash(i, n + 5) + side * h * 0.7 * p
			local y = -h * 0.1 - h * (0.6 + 0.6 * hash(i, n + 11)) * 4 * p * (1 - p)
			dot(c, math.clamp(x, -h, w + h), y, h * (0.12 + 0.12 * hash(i, 5)), mix(shallow, FOAM, 0.5), splash * (1 - p * p))
		end
	end
	-- Shine on the glass.
	box(c, h * 0.3, h * 0.1, w - h * 0.3, h * 0.17, WHITE, 0.16, h)
	shockwave(c, s, { 150, 220, 255 }, h * 0.12)
end

-- Molten -----------------------------------------------------------------------------
-- A stone channel with lava running along it. Currents weave through the lava, thick
-- tongues of it spill over the lower edge, cool dark and let go of a burning drop, and a
-- fire stands on the part that's filled. In phase the fire leans back and roars.
do
	local RED: Rgb, ORANGE: Rgb, YELLOW: Rgb, HOT: Rgb = { 226, 44, 10 }, { 255, 128, 18 }, { 255, 222, 95 }, { 255, 250, 205 }
	local CRUST: Rgb = { 74, 20, 10 }
	local FLAMES, SPILLS = 7, 4

	-- One tongue of fire: a string of strokes, each thinner than the one below, along a
	-- line that waves from its foot to its tip. The wave travels upwards, so the fire
	-- climbs instead of wagging. Bright ones hold a yellow flame with a white hot heart.
	local AT, WIDTH = { 0, 0.24, 0.48, 0.74, 1 }, { 1, 0.8, 0.54, 0.28 }
	local function flame(c: Canvas, s: State, i: number, x: number, tall: number, wide: number, back: boolean)
		local pace = s.t * (6 + 2 * hash(i, 21)) + i * 2.4
		local foot = s.h * 0.05
		local function bend(u: number): number
			return x + wide * 0.42 * u * sin(pace - u * 3.6) - tall * 0.55 * u * u * s.phase
		end
		local function strokes(from: number, count: number, size: number, high: number, low: Rgb, top: Rgb, alpha: number, last: number)
			for k = from, count do
				local u0, u1 = AT[k] * high, AT[k + 1] * high
				local a, b = AT[k], if k == count then 1 else AT[k + 1]
				shade(line(c, bend(u0), foot - tall * u0, bend(u1), foot - tall * u1, wide * size * WIDTH[k], WHITE, 1), mix(low, top, a), alpha, mix(low, top, b), if k == count then last else alpha)
			end
		end
		if back then
			strokes(2, 4, 1.15, 1, { 196, 34, 12 }, { 120, 14, 14 }, 0.8, 0.3)
		else
			strokes(1, 4, 1, 1, { 255, 112, 14 }, { 226, 40, 12 }, 1, 0.8)
			strokes(1, 2, 0.66, 0.95, { 255, 214, 80 }, { 255, 150, 30 }, 1, 0.7)
			strokes(1, 1, 0.34, 1, HOT, YELLOW, 1, 0.6)
		end
	end

	art.molten = function(c: Canvas, s: State)
		local w, h, t = s.w, s.h, s.t
		local on = lit(s)
		local head = w * s.fill
		halo(c, s, { 255, 80, 10 }, 0.35 + 0.8 * on)
		-- The fire. Dark tongues at the back, bright ones in front, all rooted behind the
		-- stone. They grow out of nothing where the lava arrives.
		local heat = 0.95 + 0.22 * s.ready + 0.27 * s.phase + 0.2 * kick(s)
		for pass = 1, 2 do
			local back = pass == 1
			if not back then
				-- A bed of low fire joins them up.
				shade(put(c, head / 2, -h * 0.35, head - h * 0.2, h * 0.7, WHITE, 1), RED, 0, ORANGE, 0.6, true)
			end
			local count = if back then FLAMES - 1 else FLAMES
			for i = 1, count do
				local x = w * (i - (if back then 0 else 0.5) + 0.3 * (hash(i, pass) - 0.5)) / FLAMES
				local alive = smooth((head - x) / (h * 1.2) + 0.5)
				if alive > 0.08 then
					local k = i + pass * 20
					local surge = 0.82 + 0.25 * wander(k, t * 3.2)
					local tall = min(h * 1.4, h * heat * surge * (if i % 2 == 0 then 1.25 else 0.9) * (0.9 + 0.3 * hash(k, 3)) * alive * (if back then 1.12 else 1) + h * 0.1)
					flame(c, s, k, x, tall, h * (0.7 + 0.3 * hash(k, 4)) * (0.5 + 0.5 * alive) * (if back then 1.15 else 1), back)
				end
			end
		end
		-- Licks of fire that tear off and burn out.
		for i = 1, 2 do
			local p, n = life(t, i + 60, 0.75)
			local x = head * hash(i, n) - h * (0.2 + 1.1 * s.phase) * p
			local size = h * 0.3 * (1 - p) * min(1, s.fill * 6) * (0.5 + 0.5 * on)
			put(c, x, -h * (0.65 + 0.65 * p), size * 0.55, size * 1.3, mix(ORANGE, RED, p), 1 - p, size, 14 * sin(t * 6 + i) - 30 * s.phase)
		end
		-- Spills, behind the lower edge of the stone. A tongue creeps down, glowing at its
		-- root and darker the further it gets; its drop falls burning with a trail, and the
		-- tongue cools to crust and draws back.
		for i = 1, SPILLS do
			local x = w * (i - 0.5 + 0.5 * (hash(i, 41) - 0.5)) / SPILLS
			local alive = smooth((head - x) / h + 0.3)
			local p = life(t * (1 + 0.6 * s.phase), i + 40, 2.8 + 1.6 * hash(i, 42))
			local wide = h * (0.36 + 0.2 * hash(i, 43))
			local out = if p < 0.6 then smooth(p / 0.6) else 1 - 0.75 * smooth((p - 0.6) / 0.4)
			local long = h * (0.2 + (0.4 + 0.3 * hash(i, 44)) * out) * alive
			if alive > 0.05 then
				local cool = smooth((p - 0.55) * 4)
				local tip = mix(RED, CRUST, cool)
				local y0, y1 = h, h * 1.16 + long
				put(c, x, h * 1.15, wide * 1.45, h * 0.32, mix(YELLOW, ORANGE, 0.35 + 0.65 * cool), 1, h)
				shade(line(c, x, y0, x, y1, wide, WHITE, 1), mix(YELLOW, ORANGE, cool), 1, tip, 1)
				shade(line(c, x - wide * 0.12, y0, x - wide * 0.12, y1 - wide * 0.1, wide * 0.36, WHITE, 1), HOT, 1, ORANGE, 0.9 * (1 - cool))
				if p > 0.6 and p < 0.92 then
					local q = (p - 0.6) / 0.32
					local y = min(h * 2.12, h * 1.2 + h * 0.6 * alive + h * 1.4 * q * q)
					local size = wide * 0.62 * (1 - 0.35 * q)
					local fade = 1 - smooth((q - 0.7) * 3.3)
					shade(line(c, x, y - h * (0.15 + 0.4 * q), x, y, size * 0.7, WHITE, 1), RED, 0, ORANGE, fade)
					dot(c, x, y, size, ORANGE, fade)
					dot(c, x, y, size * 0.5, HOT, fade)
				end
			end
		end
		-- The stone channel, its plates, and light in the cracks.
		trough(c, s, { 58, 42, 38 }, { 30, 14, 10 }, h * 0.18, h * 0.16)
		for i = 0, 3 do
			local x = w * (i + 0.5 * hash(i, 8)) / 4
			local y = if i % 2 == 0 then -h * 0.09 else h * 1.09
			put(c, min(x + h, w - h), y, h * (1.4 + hash(i)), h * 0.14, { 92, 69, 62 }, 1, h * 0.05)
			put(c, x, y, h * 0.12, h * 0.18, ORANGE, 0.3 + 0.7 * on)
		end
		if head > h * 0.3 then
			local from, to = mix({ 196, 36, 8 }, { 246, 98, 16 }, on), mix({ 255, 158, 32 }, { 255, 238, 150 }, on * 0.8 + 0.2 * s.gain)
			shade(put(c, head / 2, h / 2, head, h * 0.88, WHITE, 1, h * 0.12), from, 1, to, 1)
			-- Two currents weaving along the channel, the way syrup folds. The wave runs
			-- forward and changes shape as it goes.
			for row = 1, 2 do
				local pieces = if row == 1 then 10 else 7
				local step = w / pieces
				local speed = (0.9 + 0.5 * row) * (1 + 2 * s.phase)
				local function current(x: number): number
					local u = x / h
					return h * (0.5 + (if row == 1 then -0.14 else 0.15) + 0.12 * sin(u * 0.62 - t * speed + row * 2) + 0.05 * sin(u * 1.15 - t * speed * 1.5 + row))
				end
				local color = if row == 1 then mix({ 255, 186, 60 }, HOT, on) else mix({ 172, 26, 6 }, { 238, 92, 16 }, on)
				for i = 0, pieces - 1 do
					local x0, x1 = max(h * 0.2, i * step), min((i + 1) * step, head - h * 0.15)
					if x1 > x0 + 1 then
						local fat = h * (0.18 + 0.035 * sin((x0 + x1) / h * 0.7 - t * speed * 0.8 + row * 3))
						line(c, x0, current(x0), x1, current(x1), fat, color, 1)
					end
				end
			end
			-- Rafts of crust riding on it, tipping as they go.
			for i = 0, 2 do
				local x = (w * (i + hash(i)) / 3 + t * h * (0.45 + 2.2 * s.phase)) % w
				local half = h * (0.24 + 0.22 * hash(i, 4))
				if inFill(s, x + h * 0.35, half) then
					put(c, x, h * (0.3 + 0.42 * hash(i, 6)), half * 2, h * 0.16, CRUST, 0.6, h * 0.07, 7 * sin(t * 1.4 + i * 2))
				end
			end
			-- The front rolls over itself in fat lobes.
			if s.fill < 0.99 then
				glow(c, head, h / 2, h * 1.6, ORANGE, 0.4)
				for i = 1, 3 do
					local y = h * (0.02 + 0.24 * i)
					local reach = h * 0.1 * (1 + sin(t * 2.2 + i * 2.1))
					put(c, head + reach - h * 0.27, y, h * 0.6, h * 0.33, to, 1, h)
				end
				put(c, head - h * 0.12, h / 2, h * 0.2, h * 0.66, HOT, 0.9, h)
			end
		end
		-- Embers.
		for i = 1, 2 do
			local p, n = life(t, i + 80, 0.9 + 0.5 * hash(i))
			local x = head * hash(i, n) + h * 0.4 * sin(p * 5 + i) - h * 1.2 * s.phase * p
			dot(c, x, -h * (0.3 + 1.1 * p), h * 0.12 * (1 - p * 0.6), mix(YELLOW, RED, p), (0.4 + 0.6 * on) * (1 - p) * min(1, s.fill * 8))
		end
		shockwave(c, s, ORANGE, h * 0.16)
	end
end

-- Thunder ----------------------------------------------------------------------------
-- A Tesla coil on each end. They hum and rattle harder the more charge there is, and
-- lightning feels its way out of each towards the other; when the meter is full the two
-- ends meet and stay joined.
do
	-- The path of the last bolt, reused by everything drawn along it.
	local pathX: { number }, pathY: { number } = {}, {}

	-- Lightning that writhes instead of blinking: every corner of it wanders on its own,
	-- smoothly, so it's always moving and never flashes. `tie` is how firmly the far end
	-- is held (0 = it whips about freely).
	local function bolt(s: State, seed: number, x0: number, y0: number, x1: number, y1: number, jag: number, steps: number, tie: number)
		local pace = s.t * (9 + 5 * s.phase)
		local gap = (x1 - x0) / steps
		for i = 0, steps do
			local u = i / steps
			local loose = min(1, u * 5) * min(1, (1 - u) * 5 * tie + (1 - tie))
			local zig = if i % 2 == 0 then 1 else -1
			local slow = wander(seed * 7 + 3, s.t * 1.7 + u * 3)
			pathX[i + 1] = x0 + gap * i + 0.38 * gap * loose * wander(seed * 31 + i, pace)
			pathY[i + 1] = y0 + (y1 - y0) * u + jag * loose * (0.42 * zig * (0.6 + 0.4 * wander(seed * 17 + i, pace * 0.7)) + 0.55 * wander(seed * 53 + i, pace * 0.8) + 0.45 * slow)
		end
	end

	-- Draw the path, thinning towards its far end by `taper`.
	local function trace(c: Canvas, steps: number, thick: number, color: Rgb, alpha: number, taper: number)
		for i = 1, steps do
			local thin = 1 - taper * (i - 0.5) / steps
			line(c, pathX[i], pathY[i], pathX[i + 1], pathY[i + 1], thick * thin, color, alpha)
		end
	end

	art.thunder = function(c: Canvas, s: State)
		local w, h, t = s.w, s.h, s.t
		local BLUE: Rgb, YELLOW: Rgb, PALE: Rgb = { 95, 125, 255 }, { 255, 222, 70 }, { 240, 244, 255 }
		local COPPER: Rgb, STEEL: Rgb = { 196, 104, 52 }, { 150, 162, 205 }
		local on = lit(s)
		local head = w * s.fill
		local power = max(on, s.fill * 0.6)
		halo(c, s, BLUE, 0.3 + 0.8 * on)
		-- Where the rings on top of the coils are, rattling.
		local shake = h * (0.012 + 0.03 * s.fill + 0.05 * on + 0.1 * kick(s))
		local ringY = -h * 0.62
		for side = -1, 1, 2 do
			local jx, jy = shake * wander(side + 5, t * 24), shake * 0.7 * wander(side + 9, t * 27)
			local tilt = 40 * shake / h * wander(side + 13, t * 19)
			local x = (if side < 0 then -h * 1.05 else w + h * 1.05) + jx
			-- Feet: a plinth that doesn't move, and a fat copper winding on it.
			shade(put(c, x - jx, h * 1.24, h * 1.3, h * 0.24, WHITE, 1, h * 0.06), { 78, 84, 122 }, 1, { 34, 38, 64 }, 1, true)
			shade(put(c, x, h * 1.0 + jy, h * 0.94, h * 0.34, WHITE, 1, h * 0.12), { 236, 150, 86 }, 1, { 120, 54, 26 }, 1)
			put(c, x, h * 0.95 + jy, h * 0.94, h * 0.05, { 92, 40, 20 }, 0.8)
			put(c, x, h * 1.06 + jy, h * 0.94, h * 0.05, { 92, 40, 20 }, 0.8)
			-- The tall winding, lit from the left, with its turns.
			local top, foot = ringY + h * 0.1, h * 0.86
			shade(put(c, x, (top + foot) / 2 + jy, h * 0.38, foot - top, WHITE, 1, h * 0.05), mix({ 238, 158, 96 }, PALE, 0.3 * on), 1, mix(COPPER, { 96, 42, 26 }, 0.6), 1)
			for i = 1, 6 do
				-- A pulse of light climbs the turns.
				local climb = max(0, sin(t * (3 + 5 * on) - i * 0.9)) ^ 3 * power
				put(c, x, foot + (top - foot) * (i - 0.3) / 6 + jy, h * 0.42, h * 0.055, mix({ 104, 46, 24 }, { 190, 205, 255 }, climb), 0.95, 0, tilt)
			end
			-- The ring on top: brushed steel with a shine, in a cloud of light.
			glow(c, x, ringY + jy, h * (1.25 + 0.25 * on), BLUE, 0.25 + 0.55 * power)
			shade(put(c, x, ringY + jy, h * 1.16, h * 0.42, WHITE, 1, h, tilt), mix({ 226, 232, 255 }, WHITE, on), 1, mix({ 74, 82, 128 }, STEEL, on), 1, true)
			put(c, x, ringY - h * 0.08 + jy, h * 0.72, h * 0.07, WHITE, 0.85, h, tilt)
			-- Little hairs of lightning feeling about on the outside.
			for k = 1, 2 do
				local a = 0.9 * wander(side + k * 3, t * 2.3) + (if k == 1 then -0.75 else 0.35)
				local far = h * (0.35 + 0.35 * power) * (0.75 + 0.25 * wander(side + k * 5, t * 6))
				local bx, by = x + side * h * 0.5, ringY + jy
				bolt(s, 20 + side + k * 4, bx, by, bx + side * cos(a) * far, max(-h * 1.3, by + sin(a) * far), h * 0.16, 3, 0)
				trace(c, 3, h * 0.075, mix(BLUE, PALE, 0.6), 0.5 + 0.5 * power, 0.6)
			end
		end
		trough(c, s, mix({ 58, 66, 112 }, { 150, 160, 255 }, on * 0.7), { 10, 12, 30 }, h * 0.1, h * 0.14)
		if head > 1 then
			local from, to = mix({ 190, 125, 10 }, { 250, 196, 45 }, on), mix({ 255, 212, 60 }, { 255, 248, 200 }, on * 0.8 + 0.2 * s.gain)
			shade(put(c, head / 2, h / 2, head, h * 0.84, WHITE, 1, h * 0.08), from, 1, to, 1)
		end
		gloss(c, s, h * 0.08, 0.5, { 110, 50, 0 }, h * 0.08)
		-- Lightning inside the fill, ending at its head.
		if head > h * 1.5 then
			bolt(s, 1, h * 0.2, h / 2, head - h * 0.1, h / 2, h * 0.32, 9, 1)
			trace(c, 9, h * 0.24, { 255, 240, 150 }, 0.45, 0)
			trace(c, 9, h * 0.09, WHITE, 1, 0)
		end
		if s.fill > 0.01 and s.fill < 0.99 then
			glow(c, head, h / 2, h * 1.7, YELLOW, 0.3 + 0.3 * s.phase)
			-- Small forks reaching for the empty side.
			for i = 1, 2 do
				local a = (i - 1.5) * 0.9 + 0.5 * wander(i + 70, t * 5)
				bolt(s, 40 + i, head, h / 2, head + cos(a) * h * 0.95, h / 2 + sin(a) * h * 0.5, h * 0.16, 3, 0)
				trace(c, 3, h * 0.08, YELLOW, 0.9, 0.6)
			end
			put(c, head - h * 0.07, h / 2, h * 0.14, h * 0.8, WHITE, 1, h * 0.05)
		end
		-- The big arc. While charging, each coil's half reaches as far as the meter has got;
		-- once full (and all through phase) they are one bolt.
		local x0, x1, y = -h * 0.6, w + h * 0.6, ringY - h * 0.05
		local joined = max(s.ready, s.phase)
		if joined > 0.5 then
			local steps = 15
			bolt(s, 3, x0, y, x1, y, h * 0.42, steps, 1)
			trace(c, steps, h * (0.3 + 0.08 * on), BLUE, 0.4, 0)
			trace(c, steps, h * (0.1 + 0.03 * on), PALE, 1, 0)
			-- Forks off it, and a knot of charge racing across.
			local knot = (t * (0.9 + 0.8 * s.phase)) % 1 * steps
			local k = floor(knot)
			local f = knot - k
			local kx, ky = pathX[k + 1] + (pathX[k + 2] - pathX[k + 1]) * f, pathY[k + 1] + (pathY[k + 2] - pathY[k + 1]) * f
			local forks = { 4, 8, 12 }
			local fx, fy = {}, {}
			for i, at in forks do
				fx[i], fy[i] = pathX[at], pathY[at]
			end
			dot(c, kx, ky, h * 0.42, { 150, 175, 255 }, 0.6)
			dot(c, kx, ky, h * 0.24, WHITE, 1)
			for i = 1, #forks do
				local way = if i % 2 == 0 then -1 else 1
				local far = h * (1.1 + 0.4 * wander(i + 90, t * 3))
				bolt(s, 50 + i, fx[i], fy[i], fx[i] + way * far, fy[i] + h * (0.28 + 0.14 * wander(i + 95, t * 4)), h * 0.18, 3, 0)
				trace(c, 3, h * 0.075, mix(BLUE, PALE, 0.55), 0.9, 0.65)
			end
			if s.phase > 0.05 then
				bolt(s, 4, x0, y, x1, y + h * 0.1, h * 0.34, 9, 1)
				trace(c, 9, h * 0.065, YELLOW, s.phase, 0)
			end
		elseif s.fill > 0.03 then
			local reach = (x1 - x0) * (0.06 + 0.4 * s.fill)
			for side = -1, 1, 2 do
				local from = if side < 0 then x0 else x1
				bolt(s, 5 + side, from, y, from - side * reach, y + h * 0.08 * wander(side + 60, t * 3), h * 0.36, 8, 0)
				trace(c, 8, h * 0.24, BLUE, 0.4, 0.7)
				trace(c, 8, h * 0.09, PALE, 0.95, 0.7)
			end
		end
		shockwave(c, s, BLUE, h * 0.14)
	end
end

-- 8-Bit ------------------------------------------------------------------------------
-- Twenty blocks, green to pink, and a pixel guy who lives on top of them. He runs along
-- the end of the fill hopping for coins; when the meter is full he lands a backflip, puts
-- his shades on and dances; in phase he pulls a wheelie on a pixel bike, trailing a rainbow.
do
	-- Pictures are runs of pixels as {row, first column, last column, colour}, on a grid of
	-- 8 by 8 for him and 13 by 5 for the bike.
	type Run = { number }
	local SKIN, DARK, LIGHT, PINK, RED, GREY = 1, 2, 3, 4, 5, 6
	local HEAD: { Run } = {
		{ 0, 2, 5, SKIN }, { 1, 1, 6, SKIN }, { 2, 1, 6, SKIN }, { 3, 1, 6, SKIN }, { 4, 1, 6, SKIN }, { 5, 2, 5, SKIN },
	}
	local EYES: { Run } = { { 2, 3, 3, DARK }, { 2, 5, 5, DARK }, { 3, 3, 3, DARK }, { 3, 5, 5, DARK } }
	local SHADES: { Run } = { { 2, 1, 7, PINK }, { 3, 2, 3, PINK }, { 3, 5, 6, PINK }, { 2, 3, 3, LIGHT }, { 2, 6, 6, LIGHT } }
	local LEGS: { { Run } } = {
		{ { 6, 1, 2, SKIN }, { 6, 5, 6, SKIN }, { 7, 0, 1, SKIN }, { 7, 6, 7, SKIN } },
		{ { 6, 2, 3, SKIN }, { 6, 4, 5, SKIN }, { 7, 3, 4, SKIN } },
		{ { 6, 2, 2, SKIN }, { 6, 5, 5, SKIN }, { 7, 2, 3, SKIN }, { 7, 5, 6, SKIN } }, -- standing
	}
	local ARMS: { { Run } } = {
		{ { 0, 0, 0, SKIN }, { 1, 0, 0, SKIN }, { 4, 7, 7, SKIN }, { 5, 7, 7, SKIN } }, -- left up, right down
		{ { 0, 7, 7, SKIN }, { 1, 7, 7, SKIN }, { 4, 0, 0, SKIN }, { 5, 0, 0, SKIN } },
		{ { 0, 0, 0, SKIN }, { 1, 0, 0, SKIN }, { 0, 7, 7, SKIN }, { 1, 7, 7, SKIN } }, -- both up
	}
	local BIKE: { Run } = {
		{ 0, 9, 10, LIGHT }, { 1, 1, 4, RED }, { 1, 9, 9, GREY }, { 2, 3, 9, RED }, { 3, 4, 8, RED },
		{ 2, 0, 2, GREY }, { 3, 0, 0, GREY }, { 3, 2, 2, GREY }, { 4, 0, 2, GREY },
		{ 2, 10, 12, GREY }, { 3, 10, 10, GREY }, { 3, 12, 12, GREY }, { 4, 10, 12, GREY },
	}
	local COLORS: { Rgb } = { { 90, 235, 255 }, { 16, 14, 34 }, { 255, 255, 255 }, { 255, 70, 150 }, { 255, 90, 50 }, { 205, 210, 230 } }
	local BLOCKS, COINS = 20, 7
	local RAMP: { Rgb } = { { 70, 225, 90 }, { 185, 235, 60 }, { 255, 215, 50 }, { 255, 135, 60 }, { 255, 85, 170 } }

	-- Draw a picture with its grid's corner at `x`, `y`, turned `turn` degrees around the
	-- point `px`, `py` of the grid.
	local function picture(c: Canvas, runs: { Run }, x: number, y: number, size: number, turn: number, px: number, py: number, dy: number?)
		local a = math.rad(turn)
		local ca, sa = cos(a), sin(a)
		for _, run in runs do
			local gx, gy = ((run[2] + run[3] + 1) / 2 - px) * size, (run[1] + 0.5 + (dy or 0) - py) * size
			put(c, x + px * size + gx * ca - gy * sa, y + py * size + gx * sa + gy * ca, (run[3] - run[2] + 1) * size, size * 1.08, COLORS[run[4]], 1, 0, turn)
		end
	end

	art.arcade = function(c: Canvas, s: State)
		local w, h, t = s.w, s.h, s.t
		local on = lit(s)
		local px = h / 8 -- one "pixel"
		-- Everything steps instead of sliding.
		local tick = floor(t * 10)
		halo(c, s, { 255, 60, 190 }, 0.7 * on)
		-- Frame with its corner pixels missing.
		local frame = mix({ 225, 225, 240 }, { 255, 235, 80 }, if s.ready > 0.5 and tick % 6 < 3 then 1 else 0)
		box(c, -px, -px * 2, w + px, -px, frame, 1)
		box(c, -px, h + px, w + px, h + px * 2, frame, 1)
		box(c, -px * 2, -px, -px, h + px, frame, 1)
		box(c, w + px, -px, w + px * 2, h + px, frame, 1)
		box(c, -px, -px, w + px, h + px, { 20, 12, 34 }, 1)
		local cell = w / BLOCKS
		local shown = s.fill * BLOCKS
		for i = 0, BLOCKS - 1 do
			local part = math.clamp(shown - i, 0, 1)
			if part > 0 then
				local u = i / (BLOCKS - 1) * (#RAMP - 1)
				local k = min(#RAMP - 1, floor(u) + 1)
				local color = mix(RAMP[k], RAMP[k + 1], u - (k - 1))
				-- Ready: a lit block marches along. Phase: they all flicker towards white.
				if s.ready > 0.5 and (i - tick) % 5 == 0 then
					color = mix(color, WHITE, 0.75)
				elseif s.phase > 0.5 then
					color = mix(color, WHITE, 0.25 + 0.35 * hash(i, tick))
				end
				local x0, x1 = i * cell + px * 0.5, i * cell + px * 0.5 + (cell - px) * part
				box(c, x0, 0, x1, h, color, 1)
				box(c, x0, 0, x1, px, WHITE, 0.45)
				box(c, x0, h - px, x1, h, { 0, 0, 0 }, 0.3)
			end
		end

		local floorY = -px * 2
		local head = floor(w * s.fill / px) * px
		if s.phase > 0.3 then
			-- The wheelie. The bike rears up in steps, about its back wheel.
			local left = math.clamp(head - px * 9, 0, w - px * 11)
			local rear = -8 * (1 + floor(1.5 + 1.5 * sin(t * 5)))
			for i = 0, 4 do
				for k = 0, 2 do
					-- The rainbow ripples like a flag, one pixel at a time.
					local x1 = left - k * px * 5
					local x0 = max(-px * 2, x1 - px * 5)
					if x1 > x0 then
						local lift = (k + floor(t * 9)) % 2 * px * 0.5
						local y = floorY - px * (4.5 - i * 0.8) - lift
						box(c, x0, y, x1 + px, y + px * 0.8, RAMP[#RAMP - i], 1 - 0.28 * k)
					end
				end
			end
			local y = floorY - px * 5
			local jolt = floor(t * 14) % 2 * -0.3
			picture(c, BIKE, left, y, px, rear, 1.5, 4.5)
			-- He rides in the saddle, so his grid sits three pixels in and five up.
			local a = math.rad(rear)
			local gx, gy = (3 + 4 - 1.5) * px, (-1.6 + jolt - 4.5) * px
			local cx, cy = left + 1.5 * px + gx * cos(a) - gy * sin(a), y + 4.5 * px + gx * sin(a) + gy * cos(a)
			local gridX, gridY = cx - 3.4 * px, max(-h * BarArt.REACH.up + px * 0.4, cy - 2.8 * px)
			picture(c, HEAD, gridX, gridY, px * 0.85, rear, 4, 3)
			picture(c, SHADES, gridX, gridY, px * 0.85, rear, 4, 3)
		else
			local left = math.clamp(head - px * 4, 0, w - px * 8)
			local turn, jump, legs, arms = 0, 0, LEGS[3], nil :: { Run }?
			local shades = 0 -- rows they are still above his eyes
			local flipped = false
			if s.ready > 0.5 then
				local since = s.burst
				if since < 0.6 then
					-- The backflip, a quarter turn at a time.
					turn = -90 * (floor(since / 0.15) % 4)
					jump = floor(sin(since / 0.6 * math.pi) * 2 + 0.5)
					shades = -1
				else
					shades = if since < 0.9 then floor((0.9 - since) / 0.1) else 0
					local beat = floor(t * 6)
					local bar = floor(t * 6 / 8) % 4
					if since < 1.1 or bar == 0 or bar == 2 then
						-- Arms up, left and right.
						arms = ARMS[beat % 2 + 1]
						jump = beat % 2
						legs = LEGS[if beat % 2 == 0 then 3 else 1]
					elseif bar == 1 then
						-- Head spin.
						turn = 180
						flipped = true
						legs = LEGS[beat % 2 + 1]
					else
						-- Star jumps.
						arms = if beat % 2 == 0 then ARMS[3] else nil
						legs = LEGS[if beat % 2 == 0 then 1 else 3]
						jump = beat % 2 * 2
					end
				end
			else
				shades = -1
				legs = LEGS[floor(t * 8) % 2 + 1]
				-- Coins ahead of him; he hops for each one, and it pops up as he takes it.
				for i = 1, COINS do
					local x = floor(w * (i - 0.25) / COINS / px) * px
					local d = (x - (left + px * 4)) / (px * 7)
					if abs(d) < 1 then
						jump = max(jump, floor((1 - d * d) * 2 + 0.5))
					end
					if d > 0 then
						local thin = (tick + i) % 6
						local wide = px * (if thin == 0 then 1 elseif thin == 1 or thin == 5 then 2 else 3)
						put(c, x, floorY - px * 5, wide, px * 4, { 255, 200, 40 }, 1)
						if wide > px then
							put(c, x - px * 0.5, floorY - px * 5, px * 0.9, px * 2, { 255, 245, 170 }, 1)
						end
					elseif d > -1.6 then
						-- Four sparks where it was.
						local out = px * (2 + floor(-d * 4))
						for k = 0, 3 do
							put(c, x + (if k % 2 == 0 then -out else out), max(-h * 1.4, floorY - px * 5 + (if k < 2 then -out else out) * 0.7), px, px, { 255, 235, 110 }, 1)
						end
					end
				end
			end
			local y = floorY - px * 8 - jump * px
			picture(c, HEAD, left, y, px, turn, 4, 4)
			picture(c, legs, left, y, px, turn, 4, 4)
			if arms then
				picture(c, arms, left, y, px, turn, 4, 4)
			end
			if shades >= 0 then
				-- They drop from above; upside down there's no room for that.
				picture(c, SHADES, left, y, px, turn, 4, 4, if flipped then 0 else -min(shades, 1))
			else
				picture(c, EYES, left, y, px, turn, 4, 4)
			end
		end
		-- Square sparks.
		local pop = max(kick(s), s.phase, 0.6 * s.ready)
		for i = 1, 10 do
			local p, n = life(t, i, 0.7)
			local stepped = floor(p * 6) / 6
			local x = w * hash(i, n)
			local up = hash(i, n + 3) > 0.45
			local y = if up then -h * (0.35 + 0.9 * stepped) else h * (1.35 + 0.7 * stepped)
			put(c, x, y, px * 1.3, px * 1.3, RAMP[i % #RAMP + 1], if p < 0.8 then pop else 0)
		end
		shockwave(c, s, { 255, 235, 80 }, -h * 2) -- square corners
	end
end

-- Cosmos -----------------------------------------------------------------------------
-- Stars behind, a nebula filling up, a comet at its head, and a ringed planet on the
-- left whose moon goes round faster and faster.
art.cosmos = function(c: Canvas, s: State)
	local w, h, t = s.w, s.h, s.t
	local PINK: Rgb, VIOLET: Rgb, BLUE: Rgb, PALE: Rgb = { 255, 105, 205 }, { 130, 65, 235 }, { 70, 130, 255 }, { 255, 238, 252 }
	local on = lit(s)
	local head = w * s.fill
	halo(c, s, { 150, 60, 255 }, 0.3 + 0.8 * on)
	-- Stars around the bar.
	for i = 1, 14 do
		local up = i % 2 == 0
		local twinkle = 0.35 + 0.65 * abs(sin(t * (0.8 + hash(i)) + i * 1.7))
		local size = h * (0.07 + 0.08 * hash(i, 3)) * (1 + 0.6 * on)
		dot(c, w * (i - 0.3) / 14, if up then -h * (0.3 + 0.8 * hash(i, 5)) else h * (1.3 + 0.7 * hash(i, 5)), size, PALE, twinkle)
	end
	trough(c, s, mix({ 74, 50, 140 }, { 190, 150, 255 }, on), { 11, 7, 28 }, h * 0.09, h * 0.5)
	for i = 1, 9 do
		local x = w * (i - 0.5 + 0.6 * (hash(i, 9) - 0.5)) / 9
		dot(c, x, h * (0.25 + 0.5 * hash(i, 4)), h * 0.08, PALE, 0.35 + 0.25 * sin(t * 2 + i * 2))
	end
	-- Nebula: violet into pink, with clouds drifting through it.
	local x1 = head
	if x1 > 1 then
		local from, to = mix(VIOLET, { 175, 120, 255 }, on), mix(PINK, { 255, 215, 240 }, on * 0.8 + 0.2 * s.gain)
		beam(c, s, h * 0.08, from, to, h * 0.42)
		for i = 1, 8 do
			local x = (w * hash(i, 1) + t * h * (0.35 + 0.3 * hash(i, 2)) * (1 + 5 * s.phase)) % w
			local size = h * (0.35 + 0.3 * hash(i, 6))
			if inFill(s, x + size * 0.4, size) then
				-- A puff in two layers, soft at its edge.
				local y, color = h * (0.38 + 0.24 * hash(i, 7)), if i % 2 == 0 then { 255, 190, 235 } else { 150, 165, 255 }
				put(c, x, y, size * 2, size, color, 0.2, size)
				put(c, x + size * 0.1, y - size * 0.05, size * 1.2, size * 0.6, color, 0.22, size)
			end
		end
	end
	gloss(c, s, h * 0.08, 0.6, { 40, 0, 90 }, h * 0.3)
	-- Stars caught in it.
	for i = 1, 6 do
		local x = w * (i - 0.5 + 0.5 * (hash(i, 14) - 0.5)) / 6
		if inFill(s, x, h * 0.4) then
			local size = h * (0.3 + 0.3 * abs(sin(t * (1 + hash(i, 15)) + i * 2)))
			for k = 0, 1 do
				put(c, x, h * (0.3 + 0.4 * hash(i, 16)), size, h * 0.07, WHITE, 0.85, h, k * 90)
			end
		end
	end
	-- Comet.
	if s.fill > 0.02 and s.fill < 0.995 then
		for i = 1, 3 do
			local long = min(head, h * (1.2 + 1.3 * i))
			shade(put(c, head - long / 2, h / 2, long, h * (0.72 - 0.17 * i), WHITE, 1, h), PALE, 0, WHITE, 0.6)
		end
		glow(c, head, h / 2, h * 1.8, PALE, 0.35 + 0.3 * s.phase)
		dot(c, head - h * 0.1, h / 2, h * 0.7, WHITE, 1)
	end
	-- Planet, ring behind and in front, and its moon.
	local px, py = -h * 0.95, h * 0.5
	local size = h * (1.35 + 0.1 * on)
	local turn = t * (0.9 + 1.6 * s.ready + 5 * s.phase)
	local mx, my = cos(turn) * h * 1.35, sin(turn) * h * 0.45
	local function moon()
		dot(c, px + mx, py + my, h * 0.3, { 215, 220, 255 }, 1)
	end
	if sin(turn) < 0 then
		moon()
	end
	glow(c, px, py, size * 1.5, PINK, 0.25 + 0.4 * on)
	-- The ring goes all the way round: its far half, the planet, then its near half.
	local ringColor, dusk, dawn = mix({ 255, 200, 120 }, PALE, on * 0.6), { 74, 34, 160 }, { 236, 150, 240 }
	local tilt = math.rad(-14)
	local function half(from: number, color: Rgb)
		local ax, ay = 0, 0
		for i = 0, 8 do
			local a = from + math.pi * i / 8
			local ex, ey = cos(a) * size, sin(a) * size * 0.24
			local bx, by = px + ex * cos(tilt) - ey * sin(tilt), py + ex * sin(tilt) + ey * cos(tilt)
			if i > 0 then
				line(c, ax, ay, bx, by, size * 0.11, color, 1)
			end
			ax, ay = bx, by
		end
	end
	half(math.pi, mix(ringColor, dusk, 0.45))
	shade(put(c, px, py, size, size, WHITE, 1, size, -14), dawn, 1, dusk, 1, true)
	put(c, px - size * 0.08, py - size * 0.22, size * 0.62, size * 0.1, { 255, 205, 248 }, 0.75, size, -14)
	put(c, px + size * 0.05, py + size * 0.33, size * 0.62, size * 0.08, { 50, 20, 124 }, 0.7, size, -14)
	half(0, ringColor)
	if sin(turn) >= 0 then
		moon()
	end
	-- Shooting stars when it's ready or in phase.
	local show = max(s.ready * 0.8, s.phase)
	for i = 1, 6 do
		local p, n = life(t, i + 30, 1.1 - 0.5 * s.phase)
		local x = w * (hash(i, n) * 0.8 + 0.3 * p)
		local up = i % 2 == 0
		local y = if up then -h * (0.35 + 0.7 * hash(i, n + 4)) else h * (1.4 + 0.55 * hash(i, n + 4))
		put(c, x, y, h * 1.3 * sin(p * math.pi), h * 0.08, if up then PALE else BLUE, show * sin(p * math.pi), h)
	end
	shockwave(c, s, { 225, 160, 255 }, h * 0.5)
end

-- Silent Night -----------------------------------------------------------------------
-- A candy cane in a snowed-in frame, with holly and a bell on each end. As the meter
-- fills, snow piles up on top, icicles grow and the string of lights comes on bulb by
-- bulb. When it's ready the lights chase each other and the bells ring; in phase the snow
-- blows off and a sleigh flies over.
do
	local RED: Rgb, GOLD: Rgb, SNOW: Rgb, SHADE: Rgb = { 226, 30, 46 }, { 255, 190, 70 }, { 250, 253, 255 }, { 158, 194, 232 }
	local PINE: Rgb, LEAF: Rgb = { 18, 74, 48 }, { 52, 142, 78 }
	local BULBS: { Rgb } = { { 255, 66, 62 }, { 255, 198, 64 }, { 70, 222, 112 }, { 90, 172, 255 } }
	local DRIFTS, ICICLES, LIGHTS, SWAGS = 10, 7, 10, 4

	-- The string of lights hangs under the bar in swags.
	local function wireY(s: State, x: number): number
		local u = x / s.w * SWAGS % 1
		return s.h * (1.2 + 1.35 * u * (1 - u) + 0.03 * sin(s.t * 1.6 + x / s.h))
	end

	-- A reindeer at full gallop, its middle at `x`, `y`; `m` is about its height.
	local function reindeer(c: Canvas, x: number, y: number, m: number, t: number, alpha: number, lead: boolean)
		local COAT: Rgb, DARK: Rgb = { 176, 118, 70 }, { 112, 70, 42 }
		local kick1, kick2 = sin(t), sin(t + 1.9)
		line(c, x - m * 0.26, y + m * 0.08, x - m * (0.42 + 0.14 * kick1), y + m * 0.44, m * 0.09, DARK, alpha)
		line(c, x - m * 0.2, y + m * 0.08, x - m * (0.18 - 0.16 * kick2), y + m * 0.46, m * 0.09, COAT, alpha)
		line(c, x + m * 0.22, y + m * 0.08, x + m * (0.42 + 0.12 * kick2), y + m * 0.4, m * 0.09, DARK, alpha)
		line(c, x + m * 0.18, y + m * 0.08, x + m * (0.26 - 0.16 * kick1), y + m * 0.46, m * 0.09, COAT, alpha)
		put(c, x, y, m * 0.72, m * 0.3, COAT, alpha, m)
		line(c, x + m * 0.26, y - m * 0.02, x + m * 0.42, y - m * 0.32, m * 0.17, COAT, alpha)
		put(c, x + m * 0.52, y - m * 0.34, m * 0.32, m * 0.17, COAT, alpha, m, 14)
		line(c, x + m * 0.42, y - m * 0.42, x + m * 0.3, y - m * 0.72, m * 0.07, { 232, 206, 160 }, alpha)
		line(c, x + m * 0.37, y - m * 0.56, x + m * 0.52, y - m * 0.7, m * 0.06, { 232, 206, 160 }, alpha)
		if lead then
			dot(c, x + m * 0.68, y - m * 0.31, m * 0.34, { 255, 60, 50 }, 0.35 * alpha)
			dot(c, x + m * 0.68, y - m * 0.31, m * 0.15, { 255, 70, 60 }, alpha)
		end
	end

	local function sleigh(c: Canvas, x: number, y: number, m: number, t: number, alpha: number)
		-- Reins, then the team in front.
		line(c, x + m * 0.3, y - m * 0.12, x + m * 2.5, y - m * 0.08, m * 0.05, GOLD, 0.8 * alpha)
		reindeer(c, x + m * 1.4, y + m * 0.05 * sin(t * 0.5), m, t, alpha, false)
		reindeer(c, x + m * 2.5, y - m * 0.06 + m * 0.05 * sin(t * 0.5 + 1), m, t + 1.2, alpha, true)
		-- The sack, him, the sleigh and its runner.
		dot(c, x - m * 0.4, y - m * 0.24, m * 0.6, { 150, 96, 52 }, alpha)
		put(c, x + m * 0.08, y - m * 0.2, m * 0.42, m * 0.5, { 206, 24, 38 }, alpha, m)
		dot(c, x + m * 0.12, y - m * 0.46, m * 0.28, { 255, 206, 170 }, alpha)
		put(c, x + m * 0.15, y - m * 0.36, m * 0.3, m * 0.22, SNOW, alpha, m)
		line(c, x + m * 0.08, y - m * 0.6, x - m * 0.14, y - m * 0.68, m * 0.16, { 222, 30, 44 }, alpha)
		dot(c, x - m * 0.24, y - m * 0.68, m * 0.13, SNOW, alpha)
		shade(put(c, x - m * 0.05, y + m * 0.14, m * 1.2, m * 0.38, WHITE, alpha, m * 0.17), { 240, 46, 58 }, alpha, { 150, 12, 28 }, alpha, true)
		line(c, x - m * 0.6, y - m * 0.18, x - m * 0.56, y + m * 0.12, m * 0.14, { 226, 36, 50 }, alpha)
		put(c, x - m * 0.05, y, m * 1.14, m * 0.07, GOLD, alpha, m)
		line(c, x - m * 0.66, y + m * 0.45, x + m * 0.6, y + m * 0.45, m * 0.08, GOLD, alpha)
		line(c, x + m * 0.6, y + m * 0.45, x + m * 0.76, y + m * 0.24, m * 0.08, GOLD, alpha)
	end

	-- Holly over a bell that swings from the end of the bar.
	local function ends(c: Canvas, s: State, side: number, on: number)
		local h, t = s.h, s.t
		local x = if side < 0 then -h * 0.42 else s.w + h * 0.42
		local swing = 0.1 * sin(t * 2 + side) + 0.5 * on * sin(t * 9 + side) + 0.6 * kick(s) * sin(t * 24)
		local dx, dy = -sin(swing), cos(swing)
		local top = h * 0.42
		local function at(along: number): (number, number)
			return x + dx * h * along, top + dy * h * along
		end
		local turn = math.deg(swing)
		local cx, cy = at(1.24)
		dot(c, cx, cy, h * 0.26, { 176, 108, 24 }, 1)
		cx, cy = at(0.62)
		shade(put(c, cx, cy, h * 0.72, h * 0.8, WHITE, 1, h * 0.36, turn), { 255, 226, 130 }, 1, { 208, 126, 26 }, 1)
		cx, cy = at(0.86)
		shade(put(c, cx, cy, h * 0.78, h * 0.42, WHITE, 1, h * 0.08, turn), { 255, 226, 130 }, 1, { 208, 126, 26 }, 1)
		cx, cy = at(1.07)
		put(c, cx, cy, h * 1.04, h * 0.17, { 255, 208, 96 }, 1, h, turn)
		cx, cy = at(0.66)
		put(c, cx - h * 0.18, cy, h * 0.1, h * 0.5, { 255, 250, 220 }, 0.8, h, turn)
		for i, a in { 200, 340, 270 } do
			local r = math.rad(a + 3 * sin(t * 1.3 + i))
			local lx, ly = x + cos(r) * h * 0.5, h * 0.2 + sin(r) * h * 0.42
			put(c, lx, ly, h * 0.96, h * 0.42, if i == 3 then LEAF else { 34, 112, 62 }, 1, h, math.deg(r))
		end
		for i, q in { { -0.2, 0.22 }, { 0.2, 0.24 }, { 0, -0.04 } } do
			dot(c, x + q[1] * h, h * q[2], h * 0.36, mix(RED, { 255, 90, 84 }, 0.6 * on), 1)
		end
	end

	art.christmas = function(c: Canvas, s: State)
		local w, h, t = s.w, s.h, s.t
		local on = lit(s)
		local head = w * s.fill
		local calm = 1 - s.phase -- the snow is gone while phasing
		halo(c, s, GOLD, 0.15 + 0.85 * on)
		-- Icicles, longest where the bar has been full for longest.
		if calm > 0.05 then
			for i = 1, ICICLES do
				local x = w * (i - 0.5 + 0.5 * (hash(i, 2) - 0.5)) / ICICLES
				local long = h * (0.6 + 0.6 * hash(i, 5)) * (0.45 + 0.55 * smooth((head - x) / (h * 3))) * calm
				local wide = h * (0.16 + 0.08 * hash(i, 8))
				shade(put(c, x, h * 1.05 + long * 0.3, wide, long * 0.6 + h * 0.1, WHITE, 1, wide / 2), { 236, 247, 255 }, 0.95, SHADE, 0.9, true)
				shade(put(c, x, h * 1.05 + long * 0.65, wide * 0.5, long * 0.75, WHITE, 1, wide / 2), SHADE, 0.9, { 214, 236, 255 }, 0.7, true)
			end
		end
		-- Snow on top: drifts that swell as the fill passes under them. Their feet are behind
		-- the bar.
		if calm > 0.05 then
			for i = 1, DRIFTS do
				local x = w * (i - 0.5) / DRIFTS + h * 0.5 * (hash(i, 3) - 0.5)
				local deep = 0.35 + 0.65 * smooth((head - x) / (h * 2) + 0.5)
				local top = h * (0.16 + (0.22 + 0.34 * hash(i, 4)) * deep * calm)
				local wide = w / DRIFTS * (1.2 + 0.4 * hash(i, 6))
				local x0, x1 = max(-h * 0.1, x - wide / 2), min(w + h * 0.1, x + wide / 2)
				shade(put(c, (x0 + x1) / 2, (h * 0.9 - top) / 2, x1 - x0, top + h * 0.9, WHITE, 1, h), SNOW, 1, { 90, 130, 180 }, 1, true)
			end
		end
		trough(c, s, PINE, { 6, 24, 26 }, h * 0.15, h * 0.3)
		-- The candy cane: red with white stripes winding along it.
		if head > 1 then
			local low, high = mix({ 172, 14, 32 }, { 232, 40, 54 }, on), mix({ 240, 48, 60 }, { 255, 120, 112 }, 0.6 * on + 0.4 * s.gain)
			shade(put(c, head / 2, h / 2, head, h, WHITE, 1, h * 0.2), low, 1, high, 1)
			local gap = h * 1.65
			local shift = (t * h * (0.5 + 3 * s.phase)) % gap
			for i = 0, ceil(w / gap) do
				local x = i * gap + shift
				local room = min(x, head - x) / h - 0.42
				if room > 0 then
					local a = min(1, room * 3)
					put(c, x, h / 2, h * 0.36, h * 1.16, SNOW, a, 0, 26)
					if room > 0.5 and calm > 0.5 then
						put(c, x + h * 0.5, h / 2, h * 0.09, h * 1.08, SNOW, 0.85 * min(1, (room - 0.5) * 3) * calm, 0, 26)
					end
				end
			end
			shade(put(c, head / 2, h * 0.27, head, h * 0.3, WHITE, 1, h * 0.12), WHITE, 0.28, WHITE, 0, true)
			shade(put(c, head / 2, h * 0.8, head, h * 0.4, WHITE, 1, h * 0.12), { 90, 0, 24 }, 0, { 90, 0, 24 }, 0.45, true)
		end
		-- The frame's edges, over the ends of the stripes.
		local rim = mix({ 34, 112, 66 }, GOLD, 0.8 * on)
		box(c, 0, -h * 0.15, w, 0, rim, 1)
		box(c, 0, h, w, h * 1.15, mix(PINE, GOLD, 0.6 * on), 1)
		-- A star rides the end of the fill.
		if s.fill > 0.01 and s.fill < 0.99 then
			glow(c, head, h / 2, h * (1.7 + 0.5 * s.gain), GOLD, 0.35 + 0.3 * s.phase)
			local size = h * (1.25 + 0.12 * sin(t * 5) + 0.4 * s.gain)
			for k = 0, 1 do
				put(c, head, h / 2, size, h * 0.14, { 255, 236, 170 }, 1, h, k * 90)
				put(c, head, h / 2, size * 0.6, h * 0.12, { 255, 236, 170 }, 0.9, h, 45 + k * 90)
			end
			dot(c, head, h / 2, h * 0.36, WHITE, 1)
		end
		-- A ledge of snow along the top edge, in front of the drifts.
		if calm > 0.05 then
			local thick = h * 0.24 * calm
			shade(put(c, w / 2, -h * 0.13, w + h * 0.3, thick, WHITE, 1, h), SNOW, 1, SHADE, 1, true)
		end
		-- The lights: dark until the fill gets there, then on; chasing once it's ready.
		local reach = max(s.fill, s.phase) * w
		local steps = SWAGS * 3
		for i = 0, steps - 1 do
			local x0, x1 = w * i / steps, w * (i + 1) / steps
			line(c, x0, wireY(s, x0 + 0.01), x1, wireY(s, x1 - 0.01), h * 0.07, { 30, 96, 60 }, 1)
		end
		local chase = max(s.ready, s.phase)
		for i = 1, LIGHTS do
			local x = w * (i - 0.5) / LIGHTS
			local y = wireY(s, x) + h * 0.16
			local color = BULBS[i % #BULBS + 1]
			local power = smooth((reach - x) / h + 0.5) * (1 - 0.55 * chase * (0.5 - 0.5 * sin(t * (5 + 7 * s.phase) - i * TAU / 3)))
			dot(c, x, y, h * 0.92, color, 0.2 * power)
			dot(c, x, y, h * 0.62, color, 0.3 * power)
			put(c, x, y, h * 0.27, h * 0.38, mix(mix(color, { 12, 20, 24 }, 0.72), mix(color, WHITE, 0.25), power), 1, h)
		end
		for side = -1, 1, 2 do
			ends(c, s, side, max(on, s.phase))
		end
		if s.phase > 0.05 then
			-- The sleigh crosses from left to right, over and over, on a trail of gold dust.
			local p = (t / 2.1) % 1
			local m = h * 0.78
			local x = -h * 1.2 + (w - h * 0.6) * p
			local y = -h * (0.62 + 0.14 * sin(p * TAU))
			local a = s.phase * smooth(p * 9) * smooth((1 - p) * 9)
			for i = 1, 6 do
				local q = life(t, i, 0.7)
				dot(c, max(-h * 2, x - m * 0.5 - h * 2.6 * q), y + h * (0.2 + 0.35 * (hash(i, 2) - 0.5) + 0.2 * q), h * 0.17 * (1 - q), if i % 3 == 0 then SNOW else GOLD, a * (1 - q))
			end
			sleigh(c, x, y, m, t * 13, a)
		elseif s.ready > 0.05 then
			-- Glints on the snow.
			for i = 1, 5 do
				local p, n = life(t, i + 30, 1.3)
				local x, size = w * hash(i, n), h * 0.62 * sin(p * math.pi)
				for k = 0, 1 do
					put(c, x, -h * (0.3 + 0.3 * hash(i, n + 3)), size, h * 0.07, { 255, 240, 190 }, s.ready * sin(p * math.pi), h, k * 90)
				end
			end
		end
		-- The snow going up in powder as it goes off.
		if s.burst < BURST_SECONDS and s.phase > 0 then
			local p = s.burst / BURST_SECONDS
			for i = 1, 5 do
				dot(c, w * (i - 0.5) / 5 + h * (hash(i, 4) - 0.5) * 2 * p, -h * (0.2 + 0.8 * p * hash(i, 9)), h * (0.3 + 0.35 * p), SNOW, 0.7 * (1 - p))
			end
		end
		shockwave(c, s, { 255, 224, 150 }, h * 0.3)
	end
end

-- Paint -----------------------------------------------------------------------------

function BarArt.paint(canvas: Canvas, skinId: string, state: State)
	canvas.count = 0
	local painter = art[skinId] or art[HudSkins.CLASSIC]
	painter(canvas, state)
end

function BarArt.has(skinId: string): boolean
	return art[skinId] ~= nil
end

-- Where the bar's smoothed state goes next, `dt` seconds on. `target` is the meter (or
-- the phase time left, while phasing).
function BarArt.step(s: State, target: number, full: boolean, phasing: boolean, dt: number)
	local function approach(from: number, to: number, rate: number): number
		local v = from + (to - from) * (1 - math.exp(-rate * dt))
		return if abs(to - v) < 0.002 then to else v
	end
	s.t += dt
	s.burst = if (full and not s.full) or (phasing and not s.phasing) then 0 else s.burst + dt
	s.full, s.phasing = full, phasing
	s.gain = approach(s.gain, 0, 4)
	if target > s.fill + 0.08 and not phasing then
		s.gain = 1
	end
	s.fill = math.clamp(approach(s.fill, target, 14), 0, 1)
	s.ready = approach(s.ready, if full then 1 else 0, 12)
	s.phase = approach(s.phase, if phasing then 1 else 0, 12)
end

function BarArt.newState(): State
	return { w = 0, h = 0, t = 0, fill = 0, ready = 0, phase = 0, burst = 1e3, gain = 0, full = false, phasing = false }
end

-- A looping demo for shop previews: charge, a top-up, ready, phase. Returns what the
-- meter would read, whether it's full and whether it's phasing.
BarArt.DEMO_SECONDS = 6.4

function BarArt.demo(t: number): (number, boolean, boolean)
	t %= BarArt.DEMO_SECONDS
	if t < 2.4 then
		return 0.7 * t / 2.4, false, false
	elseif t < 4.6 then
		return 1, true, false -- a phase block fills the rest
	elseif t < 6 then
		return 1 - (t - 4.6) / 1.4, false, true
	end
	return 0, false, false
end

return BarArt
