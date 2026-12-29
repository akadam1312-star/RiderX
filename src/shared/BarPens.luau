--!strict
-- What every phase bar is drawn with: plain and faded shapes, lights, and the motion the
-- painters share. Used by shared/BarArt and the bars in files of their own (BarClockwork,
-- BarReaper, BarSeraph, BarDragon). Pure.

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

export type Painter = (Canvas, State) -> ()

local BURST_SECONDS = 0.55
local WHITE: Rgb = { 255, 255, 255 }

local sin, max, min, floor = math.sin, math.max, math.min, math.floor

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

return {
	BURST_SECONDS = BURST_SECONDS,
	put = put,
	shade = shade,
	box = box,
	dot = dot,
	glow = glow,
	ring = ring,
	line = line,
	mix = mix,
	hash = hash,
	wander = wander,
	life = life,
	smooth = smooth,
	kick = kick,
	trough = trough,
	inFill = inFill,
	shockwave = shockwave,
	halo = halo,
	gloss = gloss,
	beam = beam,
	groove = groove,
	pulse = pulse,
	lit = lit,
}
