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

local sin, cos, max, min, floor, abs = math.sin, math.cos, math.max, math.min, math.floor, math.abs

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
		s = { x = 0, y = 0, w = 0, h = 0, r = 0, g = 0, b = 0, alpha = 1, round = 0, rot = 0, ring = 0 }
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
	return s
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

local function line(c: Canvas, x0: number, y0: number, x1: number, y1: number, thickness: number, color: Rgb, alpha: number)
	local dx, dy = x1 - x0, y1 - y0
	local length = math.sqrt(dx * dx + dy * dy)
	-- A little longer than the gap, so joined lines have no notch at the corner.
	put(c, (x0 + x1) / 2, (y0 + y1) / 2, length + thickness * 0.8, thickness, color, alpha, thickness, math.deg(math.atan2(dy, dx)))
end

local function mix(a: Rgb, b: Rgb, t: number): Rgb
	return { a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, a[3] + (b[3] - a[3]) * t }
end

-- A steady random number 0..1 for a pair of whole numbers.
local function hash(i: number, j: number?): number
	local v = sin(i * 127.1 + (j or 0) * 311.7) * 43758.5453
	return v - floor(v)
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

-- The fill, darker at the start and brightest at its end. Each step covers everything
-- from its start to the end of the fill, so there are never gaps between them.
local function bands(c: Canvas, s: State, steps: number, inset: number, from: Rgb, to: Rgb)
	local x1 = inset + (s.w - inset * 2) * s.fill
	if x1 - inset < 0.5 then
		return
	end
	for i = 0, steps - 1 do
		local x0 = inset + (x1 - inset) * i / steps
		box(c, x0, inset, x1, s.h - inset, mix(from, to, if steps > 1 then i / (steps - 1) else 1), 1)
	end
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
	bands(c, s, 14, h * 0.1, mix({ 0, 95, 88 }, { 60, 220, 190 }, on), mix({ 0, 175, 150 }, BRIGHT, on * 0.7 + 0.3 * s.gain))
	-- Slanted streaks running towards the end of the fill, much faster in phase.
	local gap = h * 1.5
	local shift = (t * h * 2.2) % gap
	for i = 0, 11 do
		local x = i * gap + shift
		if inFill(s, x, h * 0.45) then
			put(c, x, h / 2, h * 0.28, h * 0.8, WHITE, 0.14 + 0.16 * on, 0, 24)
		end
	end
	for i = 1, 3 do
		put(c, w * i / 4, h / 2, max(1, h * 0.06), h * 0.8, { 0, 12, 14 }, 0.55)
	end
	-- The head: a hot edge with a light round it.
	if s.fill > 0.01 and s.fill < 0.995 then
		glow(c, head, h / 2, h * 1.9, BRIGHT, 0.22 + 0.3 * s.phase + 0.3 * s.gain)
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
-- Black goop with a violet rim. Spikes heave out of it, longer when it's ready, and
-- thrash in phase; drops fall off the bottom.
do
	local BLACK: Rgb, RIM: Rgb = { 13, 5, 22 }, { 112, 44, 190 }
	local TOP, BOTTOM = 8, 6

	-- A spike is two slanted sides that meet at the tip and a lump filling the middle.
	local function spike(c: Canvas, s: State, i: number, color: Rgb, grow: number)
		local top = i <= TOP
		local h, t = s.h, s.t
		local count = if top then TOP else BOTTOM
		local x = s.w * (((if top then i else i - TOP) - 0.5) / count + 0.05 * (hash(i) - 0.5))
		local base = if top then 0 else h
		local up = if top then -1 else 1
		-- Slow heaving, each at its own pace; in phase they whip about.
		local heave = 0.5 + 0.5 * sin(t * (1.3 + hash(i, 2)) + i * 2.1)
		local reach = (if top then 1 else 0.74) * (0.6 + 0.4 * hash(i, 3))
		local long = h * reach * (0.8 + 0.2 * heave + 0.35 * max(s.ready, s.phase) + 0.1 * kick(s))
		local lean = 0.12 * sin(t * 1.1 + i) + 0.22 * s.phase * sin(t * 13 + i * 1.7)
		local half = h * (0.42 + 0.2 * hash(i, 4)) * (1.06 - 0.12 * heave)
		local tipX, tipY = x + long * lean, base + up * long
		local side = half * 0.46
		line(c, x - half + side / 2, base, tipX, tipY, side + grow * 2, color, 1)
		line(c, x + half - side / 2, base, tipX, tipY, side + grow * 2, color, 1)
		put(c, x + long * lean * 0.33, base + up * long * 0.27, half * 0.85, long * 0.8, color, 1, half * 0.5, math.deg(lean) * -up)
	end

	art.goop = function(c: Canvas, s: State)
		local w, h, t = s.w, s.h, s.t
		local on = lit(s)
		local head = w * s.fill
		local rim = mix(RIM, { 205, 130, 255 }, on * 0.8)
		halo(c, s, { 130, 40, 255 }, 0.5 + 0.8 * on)
		local edge = h * 0.09
		for i = 1, TOP + BOTTOM do
			spike(c, s, i, rim, edge)
		end
		box(c, -h * 0.3 - edge, -h * 0.14 - edge, w + h * 0.3 + edge, h * 1.14 + edge, rim, 1, h * 0.5)
		for i = 1, TOP + BOTTOM do
			spike(c, s, i, BLACK, 0)
		end
		box(c, -h * 0.3, -h * 0.14, w + h * 0.3, h * 1.14, BLACK, 1, h * 0.45)
		-- Drops that let go of the bottom.
		for i = 1, 4 do
			local p, n = life(t, i, 1.7 - 0.7 * s.phase)
			local x = w * (0.1 + 0.8 * hash(i, n))
			local size = h * (0.2 + 0.12 * hash(i, n + 50)) * smooth(p * 5)
			dot(c, x, h * (1.12 + 0.95 * p * p), size + edge, rim, 1 - smooth((p - 0.75) * 4))
			dot(c, x, h * (1.12 + 0.95 * p * p), size, BLACK, 1 - smooth((p - 0.75) * 4))
		end
		-- The fill: glowing violet slime with bubbles.
		box(c, 0, h * 0.14, w, h * 0.86, { 32, 13, 50 }, 1, h * 0.3)
		local x1 = max(0, head)
		if x1 > 1 then
			local dark, light = mix({ 125, 30, 215 }, { 175, 80, 255 }, on), mix({ 190, 80, 255 }, { 245, 205, 255 }, on * 0.8 + 0.2 * s.gain)
			for i = 0, 5 do
				box(c, x1 * i / 6, h * 0.14, x1, h * 0.86, mix(dark, light, i / 5), 1, if i == 0 then h * 0.3 else 0)
			end
			for i = 1, 7 do
				local p, n = life(t, i + 20, 1.3)
				local x = w * hash(i, n + 9)
				if inFill(s, x, h * 0.25) then
					dot(c, x, h * (0.76 - 0.5 * p), h * 0.24 * sin(p * math.pi), { 250, 225, 255 }, 0.5)
				end
			end
			-- Blobs bulging at the end of the fill, inside the bar.
			if s.fill < 0.99 then
				for i = 1, 3 do
					local y = h * (0.1 + 0.2 * i)
					dot(c, x1, y + h * 0.1, h * (0.3 + 0.08 * sin(t * 5 + i * 2)), light, 1)
				end
			end
		end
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
		put(c, x, h / 2, h * 0.5, h * 1.24, { 66, 70, 82 }, 1, h * 0.1)
		put(c, x, h / 2, h * 0.5, h * 0.62, { 34, 36, 44 }, 1, h * 0.06)
		put(c, x + side * h * 0.16, h / 2, h * 0.18, h * 0.4, mix(RED, HOT, on), 1, h * 0.06)
	end
	-- The fill is one fat beam: red outside, white hot in the middle.
	bands(c, s, 5, h * 0.12, mix({ 165, 10, 24 }, { 255, 40, 50 }, on), mix({ 255, 45, 60 }, { 255, 120, 110 }, on))
	if head > h * 0.3 then
		local core = h * (0.18 + 0.05 * sin(t * 17) + 0.16 * s.phase + 0.1 * s.gain)
		box(c, h * 0.12, h / 2 - core, head, h / 2 + core, { 255, 135, 125 }, 0.75)
		box(c, h * 0.12, h / 2 - core / 2, head, h / 2 + core / 2, { 255, 235, 230 }, 1)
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
		-- Wood grain.
		for i = 0, 5 do
			local x = w * (i + 0.2 + 0.5 * hash(i)) / 6
			put(c, x, if i % 2 == 0 then -h * 0.08 else h * 1.08, h * 1.4, h * 0.05, { 58, 36, 20 }, 0.9, h)
		end
		bands(c, s, 10, h * 0.06, mix({ 62, 145, 40 }, { 130, 220, 70 }, on), mix({ 135, 215, 65 }, { 235, 255, 165 }, on * 0.7 + 0.3 * s.gain))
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
	local columns = 40
	local wide = w / columns
	local deep, shallow = mix({ 14, 100, 215 }, { 40, 150, 255 }, on), mix({ 40, 165, 245 }, { 150, 230, 255 }, on * 0.8 + 0.2 * s.gain)
	for i = 0, floor(columns / 2) - 1 do
		local x0 = i * wide * 2
		local x1 = min(x0 + wide * 2, head)
		if x1 > x0 + 0.5 then
			-- The far side of the water, a little higher and darker.
			box(c, x0, h - surface((x0 + x1) / 2, 2) - h * 0.1, x1 + 1, h, { 12, 74, 170 }, 1)
		end
	end
	for i = 0, columns - 1 do
		local x0 = i * wide
		local x1 = min(x0 + wide, head)
		if x1 > x0 + 0.5 then
			local top = h - surface((x0 + x1) / 2, 0)
			box(c, x0, top, x1 + 0.6, h, mix(deep, shallow, (i + 0.5) / columns / max(s.fill, 0.05)), 1)
			box(c, x0, top, x1 + 0.6, top + h * 0.1, FOAM, 0.85)
		end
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
-- Lava behind cracked rock. Flames stand on the part that's filled and roar in phase.
art.molten = function(c: Canvas, s: State)
	local w, h, t = s.w, s.h, s.t
	local on = lit(s)
	local head = w * s.fill
	local RED: Rgb, ORANGE: Rgb, YELLOW: Rgb = { 225, 48, 12 }, { 255, 130, 20 }, { 255, 225, 110 }
	halo(c, s, { 255, 80, 10 }, 0.35 + 0.8 * on)
	-- Flames: a red, an orange and a yellow tongue each, rooted behind the rock.
	local heat = 0.5 + 0.35 * s.ready + 0.5 * s.phase + 0.3 * kick(s)
	for layer = 1, 3 do
		local color = if layer == 1 then RED elseif layer == 2 then ORANGE else YELLOW
		for i = 1, 11 do
			local x = w * (i - 0.5) / 11
			local alive = smooth((head - x) / h + 0.6)
			local dance = 0.65 + 0.2 * sin(t * (7 + 3 * hash(i)) + i * 2.4) + 0.15 * sin(t * 15 + i * 5)
			local tall = h * heat * dance * (0.8 + 0.5 * hash(i, 2)) * alive * (1.12 - 0.27 * layer) * 1.35
			local lean = 7 * sin(t * 3 + i) - 16 * s.phase
			local size = h * (1.15 - 0.3 * layer) * (0.5 + 0.5 * alive)
			local a = math.rad(lean)
			tall = min(tall, h * 1.25)
			if alive > 0.05 then
				local length = tall + h * 0.35
				put(c, x + sin(a) * length / 2, h * 0.35 - cos(a) * length / 2, size, length, color, 0.92, size, lean)
				if layer < 3 then
					-- A thin tip, so it reads as a flame and not a bubble.
					local tip = min(length * 1.3, h * 1.7)
					put(c, x + sin(a) * tip / 2, h * 0.35 - cos(a) * tip / 2, size * 0.42, tip, color, 0.92, size, lean)
				end
			end
		end
	end
	trough(c, s, { 58, 42, 38 }, { 30, 14, 10 }, h * 0.18, h * 0.16)
	for i = 0, 7 do
		-- Rock plates on the frame, with light in the cracks between them.
		local x = w * (i + 0.5 * hash(i, 8)) / 8
		put(c, x + h * 0.8, if i % 2 == 0 then -h * 0.09 else h * 1.09, h * (1.1 + hash(i)), h * 0.16, { 88, 66, 60 }, 1, h * 0.05)
		put(c, x, if i % 2 == 0 then -h * 0.09 else h * 1.09, h * 0.12, h * 0.18, ORANGE, 0.3 + 0.7 * on)
	end
	bands(c, s, 11, h * 0.08, mix({ 205, 46, 10 }, { 250, 110, 20 }, on), mix({ 255, 150, 30 }, { 255, 240, 160 }, on * 0.8 + 0.2 * s.gain))
	-- Crust floating along on the lava.
	for i = 0, 7 do
		local x = (w * (i + hash(i)) / 8 + t * h * (0.5 + 2.5 * s.phase)) % w
		local half = h * (0.35 + 0.3 * hash(i, 4))
		if inFill(s, x + h * 0.35, half) then
			put(c, x, h * (0.3 + 0.42 * hash(i, 6)), half * 2, h * 0.17, { 120, 26, 8 }, 0.55, h * 0.06)
		end
	end
	if s.fill > 0.01 and s.fill < 0.99 then
		glow(c, head, h / 2, h * 1.5, YELLOW, 0.35)
		put(c, head - h * 0.08, h / 2, h * 0.16, h * 0.84, { 255, 250, 205 }, 0.95, h * 0.05)
	end
	-- Embers.
	for i = 1, 9 do
		local p, n = life(t, i + 80, 0.9 + 0.5 * hash(i))
		local x = head * hash(i, n) + h * 0.4 * sin(p * 5 + i)
		dot(c, x, -h * (0.2 + 1.15 * p), h * 0.14 * (1 - p * 0.6), mix(YELLOW, RED, p), (0.35 + 0.65 * on) * (1 - p) * min(1, s.fill * 8))
	end
	shockwave(c, s, ORANGE, h * 0.16)
end

-- Thunder ----------------------------------------------------------------------------
-- A coil on each end. The fill crackles; when it's ready, arcs jump from coil to coil
-- over the top.
do
	-- A jagged line that takes a new shape a few times a second. It only ever changes
	-- shape, never flashes on and off, so it's easy on the eyes.
	local function bolt(c: Canvas, s: State, seed: number, x0: number, y0: number, x1: number, y1: number, jag: number, rise: number, steps: number, thick: number, color: Rgb, alpha: number)
		local frame = floor(s.t * 9 + seed * 0.37)
		local px, py = x0, y0
		for i = 1, steps do
			local u = i / steps
			local x = x0 + (x1 - x0) * u
			local y = y0 + (y1 - y0) * u - rise * sin(u * math.pi)
			if i < steps then
				y += (hash(i + seed * 13, frame) - 0.5) * 2 * jag
				x += (hash(i + seed * 29, frame) - 0.5) * (x1 - x0) / steps * 0.5
			end
			line(c, px, py, x, y, thick, color, alpha)
			px, py = x, y
		end
	end

	art.thunder = function(c: Canvas, s: State)
		local w, h, t = s.w, s.h, s.t
		local BLUE: Rgb, YELLOW: Rgb, PALE: Rgb = { 95, 125, 255 }, { 255, 222, 70 }, { 255, 250, 215 }
		local on = lit(s)
		local head = w * s.fill
		halo(c, s, BLUE, 0.3 + 0.8 * on)
		-- Coils: a stack of discs with a ball on top.
		for side = -1, 1, 2 do
			local x = if side < 0 then -h * 0.75 else w + h * 0.75
			put(c, x, h * 0.35, h * 0.22, h * 1.5, { 60, 66, 100 }, 1)
			for i = 0, 3 do
				put(c, x, h * (1.0 - 0.32 * i), h * (0.85 - 0.12 * i), h * 0.17, mix({ 92, 100, 150 }, YELLOW, on * 0.5 * i / 3), 1, h * 0.08)
			end
			glow(c, x, -h * 0.5, h * (0.9 + 0.7 * on), BLUE, 0.35 + 0.5 * on)
			dot(c, x, -h * 0.5, h * 0.52, mix({ 130, 140, 200 }, PALE, max(on, s.fill * 0.5)), 1)
		end
		trough(c, s, mix({ 58, 66, 112 }, { 150, 160, 255 }, on * 0.7), { 10, 12, 30 }, h * 0.1, h * 0.14)
		bands(c, s, 10, h * 0.1, mix({ 190, 130, 10 }, { 250, 200, 50 }, on), mix({ 255, 215, 60 }, PALE, on * 0.8 + 0.2 * s.gain))
		-- Lightning inside the fill, ending at its head.
		if head > h * 1.5 then
			bolt(c, s, 1, h * 0.3, h / 2, head - h * 0.2, h / 2, h * 0.26, 0, 9, h * 0.1, WHITE, 0.95)
			if s.phase > 0.05 then
				bolt(c, s, 2, h * 0.3, h / 2, head - h * 0.2, h / 2, h * 0.3, 0, 9, h * 0.07, BLUE, 0.8 * s.phase)
			end
		end
		if s.fill > 0.01 and s.fill < 0.99 then
			glow(c, head, h / 2, h * 1.7, YELLOW, 0.3 + 0.3 * s.phase)
			-- Small forks reaching for the empty side.
			for i = 1, 3 do
				local a = (hash(i, floor(t * 9)) - 0.5) * 1.9
				line(c, head, h / 2, head + cos(a) * h * 0.8, h / 2 + sin(a) * h * 0.8, h * 0.07, YELLOW, 0.8)
			end
			put(c, head - h * 0.07, h / 2, h * 0.14, h * 0.8, WHITE, 1, h * 0.05)
		end
		-- Arcs from coil to coil.
		local arc = max(s.ready, s.phase, kick(s))
		if arc > 0.05 then
			local x0, x1, y = -h * 0.75, w + h * 0.75, -h * 0.5
			bolt(c, s, 3, x0, y, x1, y, h * 0.3, h * 0.3, 14, h * 0.2, BLUE, 0.45 * arc)
			bolt(c, s, 3, x0, y, x1, y, h * 0.3, h * 0.3, 14, h * 0.08, PALE, arc)
			if s.phase > 0.05 then
				bolt(c, s, 4, x0, y, x1, y, h * 0.2, 0, 12, h * 0.06, YELLOW, s.phase)
			end
		else
			-- Charging: short sparks off each ball.
			for side = -1, 1, 2 do
				local x = if side < 0 then -h * 0.75 else w + h * 0.75
				local a = -math.pi / 2 + (hash(side + 5, floor(t * 6)) - 0.5) * 2.4
				bolt(c, s, 6 + side, x, -h * 0.5, x + cos(a) * h * 0.8, -h * 0.5 + sin(a) * h * 0.7, h * 0.12, 0, 3, h * 0.07, YELLOW, 0.3 + 0.6 * s.fill)
			end
		end
		shockwave(c, s, BLUE, h * 0.14)
	end
end

-- 8-Bit ------------------------------------------------------------------------------
-- Twenty blocks, green to pink, and a pixel guy who runs along the top of them.
do
	-- Two frames of the runner: runs of pixels as {row, first column, last column}.
	local BODY = { { 0, 2, 5 }, { 1, 1, 6 }, { 2, 1, 2 }, { 2, 4, 4 }, { 2, 6, 6 }, { 3, 1, 6 }, { 4, 2, 5 } }
	local LEGS = {
		{ { 5, 1, 2 }, { 5, 5, 6 } },
		{ { 5, 3, 4 } },
	}
	local BLOCKS = 20
	local RAMP: { Rgb } = { { 70, 225, 90 }, { 185, 235, 60 }, { 255, 215, 50 }, { 255, 135, 60 }, { 255, 85, 170 } }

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
		-- The runner, on top of the frame at the end of the fill.
		local size = h * 0.17
		local step = floor(t * (8 + 8 * s.phase)) % 2 + 1
		local jump = if s.ready > 0.5 then floor(abs(sin(t * 6)) * 3) * size * 0.5 else 0
		local left = math.clamp(floor(w * s.fill / px) * px - size * 4, 0, w - size * 8)
		local top = -px * 2 - size * 6 - jump
		local skin: Rgb = if s.phase > 0.5 then { 255, 255, 255 } else { 90, 235, 255 }
		local function sprite(dx: number, color: Rgb, alpha: number)
			for _, list in { BODY, LEGS[step] } do
				for _, run in list do
					box(c, left + dx + run[2] * size, top + run[1] * size, left + dx + (run[3] + 1) * size, top + (run[1] + 1) * size, color, alpha)
				end
			end
		end
		if s.phase > 0.05 then
			-- Colours split apart in phase.
			sprite(-size * 1.5, { 255, 40, 120 }, 0.7 * s.phase)
			sprite(size * 1.5, { 60, 120, 255 }, 0.7 * s.phase)
		end
		sprite(0, skin, 1)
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
		for i = 0, 11 do
			box(c, max(h * 0.08, x1 * i / 12), h * 0.08, max(h * 0.08, x1), h * 0.92, mix(from, to, i / 11), 1, if i == 0 then h * 0.42 else 0)
		end
		for i = 1, 8 do
			local x = (w * hash(i, 1) + t * h * (0.35 + 0.3 * hash(i, 2)) * (1 + 5 * s.phase)) % w
			local size = h * (0.35 + 0.3 * hash(i, 6))
			if inFill(s, x + size * 0.4, size) then
				put(c, x, h * (0.35 + 0.3 * hash(i, 7)), size * 2, size, if i % 2 == 0 then { 255, 190, 235 } else { 150, 165, 255 }, 0.3, size)
			end
		end
	end
	-- Comet.
	if s.fill > 0.02 and s.fill < 0.995 then
		for i = 1, 3 do
			local long = min(head, h * (0.9 + 0.8 * i))
			put(c, head - long / 2, h / 2, long, h * (0.42 - 0.1 * i), PALE, 0.35, h)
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
	dot(c, px, py, size, { 100, 60, 190 }, 1)
	dot(c, px - size * 0.06, py - size * 0.06, size * 0.84, { 160, 90, 225 }, 1)
	put(c, px - size * 0.08, py - size * 0.16, size * 0.62, size * 0.13, { 235, 160, 240 }, 0.8, size, -14)
	put(c, px, py + size * 0.04, size * 2, size * 0.13, mix({ 255, 200, 120 }, PALE, on * 0.6), 1, size, -14)
	put(c, px - size * 0.02, py + size * 0.17, size * 0.8, size * 0.1, { 120, 70, 200 }, 0.9, size, -14)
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
