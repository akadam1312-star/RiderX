--!strict
-- The phase bar of the Dragon Pearl skin. A jade dragon winds round a bar of red lacquer
-- after the burning pearl at the end of the fill: it comes out of the clouds on the left
-- and gets longer as you charge. When the bar is full it has the pearl. When it goes off,
-- the dragon races round and round the bar with its mane on fire.
-- See shared/BarArt for how bars are drawn.

local Pens = require("./BarPens")

type Rgb = { number }
type Canvas = Pens.Canvas
type State = Pens.State

local put, shade, dot, ring, line = Pens.put, Pens.shade, Pens.dot, Pens.ring, Pens.line
local mix, hash, life, smooth = Pens.mix, Pens.hash, Pens.life, Pens.smooth
local lit, halo, gloss, shockwave = Pens.lit, Pens.halo, Pens.gloss, Pens.shockwave
local sin, cos, max, min, abs = math.sin, math.cos, math.max, math.min, math.abs

local TAU = math.pi * 2
local WHITE: Rgb = { 255, 255, 255 }
local JADE: Rgb, DEEP: Rgb, MINT: Rgb, BELLY: Rgb = { 22, 176, 122 }, { 6, 84, 66 }, { 120, 240, 180 }, { 250, 226, 140 }
local GOLD: Rgb, PALE: Rgb, FIRE: Rgb = { 255, 198, 72 }, { 255, 246, 206 }, { 255, 110, 34 }

local PIECES = 32

-- How thick the body is, from tail (0) to neck (1), in bar heights.
local function girth(v: number): number
	return 0.1 + 0.46 * min(1, v * 2.4) ^ 0.8 - 0.1 * smooth((v - 0.8) / 0.2)
end

-- Where the body is at `v`, 0 the tail to 1 the neck.
local function spine(s: State, v: number): (number, number)
	local w, h, t = s.w, s.h, s.t
	-- Winding along the bar: behind it, over it, behind it, under it.
	local caught = s.ready * (1 - s.phase)
	local hx = w * s.fill - h * 1.15 + h * 1.85 * caught
	local x0 = -h * 1.5
	local x = x0 + (hx - x0) * v
	-- Pieces crowd together where it bends, so the bends are round.
	local turn = (x - hx) / h * 1.3 - t * 2.4
	x += h * 0.2 * sin(2 * turn) * smooth(v * 6) * smooth((hx - x) / (h * 1.6))
	local wave = h * 1.12 * sin(turn + 0.26 * sin(2 * turn)) * smooth(v * 6) * smooth((hx - x) / (h * 1.6))
	local neck = smooth((v - 1) * abs(hx - x0) / (h * 1.8) + 1)
	local y = h * 0.5 + wave * (1 - neck) + (-h * 0.56 + h * 0.38 * caught + h * 0.07 * sin(t * 3) - h * 0.5) * neck
	if s.phase <= 0 then
		return x, y
	end
	-- Racing round it, back outward: along the top, round the end, back along the bottom.
	local r = h * 1.08
	local lap = 2 * w + TAU * r
	local at = (t * h * 17 - (1 - v) * h * 19) % lap
	local lx, ly
	if at < w then
		lx, ly = at, h * 0.5 - r
	elseif at < w + math.pi * r then
		local a = (at - w) / r
		lx, ly = w + sin(a) * r, h * 0.5 - cos(a) * r
	elseif at < 2 * w + math.pi * r then
		lx, ly = w - (at - w - math.pi * r), h * 0.5 + r
	else
		local a = (at - 2 * w - math.pi * r) / r
		lx, ly = -sin(a) * r, h * 0.5 + cos(a) * r
	end
	local k = smooth(s.phase)
	return x + (lx - x) * k, y + (ly + h * 0.09 * sin(v * 26 - t * 12) - y) * k
end

-- The head at x, y looking along `a`, its back up (or outward, on its way round the bar).
local function dragonHead(c: Canvas, s: State, x: number, y: number, a: number, on: number)
	local h, t = s.h * (0.98 - 0.12 * s.phase), s.t
	local ca, sa = cos(a), sin(a)
	local deg = math.deg(a)
	-- f forward, u up, in bar heights.
	local function at(f: number, u: number): (number, number)
		return x + (f * ca + u * sa) * h, y + (f * sa - u * ca) * h
	end
	local function bone(f0: number, u0: number, f1: number, u1: number, thick: number, color: Rgb, alpha: number?): Pens.Shape?
		local ax, ay = at(f0, u0)
		local bx, by = at(f1, u1)
		return line(c, ax, ay, bx, by, thick * h, color, alpha or 1)
	end
	local function piece(f: number, u: number, long: number, tall: number, color: Rgb, round: number, turn: number?): Pens.Shape?
		local px, py = at(f, u)
		return put(c, px, py, long * h, tall * h, color, 1, round * h, deg - (turn or 0))
	end
	local open = 0.16 + 0.12 * sin(t * 4) * (1 - s.phase) + 0.28 * max(on, s.gain, s.phase)
	-- Mane: fire that streams back.
	local wild = 0.5 + 0.5 * max(on, s.phase)
	for i = 1, 5 do
		local u = 0.46 - 0.2 * i
		local sway = 0.12 * sin(t * (7 + 5 * s.phase) + i * 1.3)
		local long = (0.62 + 0.3 * hash(i, 3)) * (0.8 + 0.5 * wild)
		bone(-0.1, u * 0.7, -0.15 - long * 0.55, u * 1.1 + sway, 0.26, mix(FIRE, GOLD, hash(i, 5) * 0.6))
		bone(-0.12 - long * 0.5, u * 1.1 + sway, -0.2 - long, u * 1.2 + sway * 1.8, 0.13, mix(GOLD, PALE, 0.3 * on))
	end
	-- Antlers.
	for i = 0, 1 do
		local up = 0.26 + 0.05 * i
		local color = if i == 0 then { 190, 142, 74 } :: Rgb else PALE
		bone(0.05 - 0.12 * i, up, -0.42 - 0.1 * i, up + 0.3, 0.11, color)
		bone(-0.22 - 0.1 * i, up + 0.17, -0.26 - 0.12 * i, up + 0.42, 0.08, color)
	end
	-- Lower jaw with the red of the mouth behind it.
	piece(0.42, -0.12 - open * 0.3, 0.72, 0.16 + open * 0.5, { 150, 14, 30 }, 0.1, -open * 22)
	shade(piece(0.4, -0.24 - open * 0.55, 0.78, 0.17, WHITE, 0.09, -open * 48), JADE, 1, BELLY, 1, true)
	piece(0.62, -0.13 - open * 0.55, 0.07, 0.17, WHITE, 0.03, -open * 48)
	-- Skull, snout and nose.
	shade(piece(0.02, 0.08, 0.86, 0.74, WHITE, 0.37), MINT, 1, JADE, 1, true)
	shade(piece(0.5, 0.06, 0.84, 0.36, WHITE, 0.15), mix(JADE, MINT, 0.6), 1, DEEP, 1, true)
	shade(piece(0.84, 0.16, 0.3, 0.32, WHITE, 0.15), MINT, 1, JADE, 1, true)
	piece(0.9, 0.18, 0.08, 0.08, DEEP, 0.04)
	for i = 0, 2 do
		piece(0.5 + 0.17 * i, -0.15, 0.07, if i == 2 then 0.2 else 0.14, WHITE, 0.03)
	end
	-- Eye under a golden brow.
	local ex, ey = at(0.2, 0.2)
	dot(c, ex, ey, h * (0.4 + 0.25 * on), GOLD, 0.2 * on)
	piece(0.2, 0.19, 0.24, 0.2, { 255, 236, 120 }, 0.1)
	piece(0.23, 0.19, 0.07, 0.19, { 40, 6, 10 }, 0.035)
	bone(0.02, 0.4, 0.42, 0.27, 0.12, GOLD)
	-- Whiskers.
	for i = 0, 1 do
		local w0 = 0.16 * sin(t * 5 + i * 2)
		bone(0.84, 0.02 - 0.05 * i, 0.5 - 0.2 * i, -0.4 - 0.18 * i + w0 * 0.5, 0.06, GOLD)
		bone(0.5 - 0.2 * i, -0.4 - 0.18 * i + w0 * 0.5, -0.05 - 0.3 * i, -0.34 - 0.3 * i + w0, 0.045, GOLD)
	end
end

local function clouds(c: Canvas, s: State, on: number)
	local h, t = s.h, s.t
	-- Curled clouds, as on old silk, that the dragon comes out of.
	for i, q in { { -1.75, 0.95, 0.95 }, { -0.45, 1.12, 0.8 }, { -1.1, 0.72, 1.3 }, { -1.3, 1.3, 0.9 } } do
		local x = h * (q[1] + 0.05 * sin(t * 1.1 + i * 2))
		local y, size = h * q[2], h * q[3]
		dot(c, x, y, size * 1.12, mix({ 176, 104, 40 }, GOLD, on), 1)
		shade(put(c, x, y, size, size, WHITE, 1, size), { 255, 250, 236 }, 1, { 236, 166, 132 }, 1, true)
		ring(c, x + size * 0.05, y + size * 0.04, size * 0.46, size * 0.46, mix({ 206, 120, 74 }, GOLD, on), 1, h * 0.06, size)
	end
end

return function(c: Canvas, s: State)
	local w, h, t = s.w, s.h, s.t
	local on = lit(s)
	local head = w * s.fill
	halo(c, s, { 255, 120, 50 }, 0.15 + 0.85 * on)
	-- The body, tail first. What's behind the bar isn't drawn.
	local px, py = spine(s, 0)
	local ax = 1
	local ay = 0
	for i = 1, PIECES do
		local v = i / PIECES
		local x, y = spine(s, v)
		local dx, dy = x - px, y - py
		local len = math.sqrt(dx * dx + dy * dy)
		local thick = h * girth(v)
		local hidden = max(abs(py - h * 0.5), abs(y - h * 0.5)) + thick / 2 < h * 0.6 and px > 0 and x < w
		if len > 0.01 then
			ax, ay = dx / len, dy / len
		end
		if not hidden and len < h * 4 then
			local mx, my = (px + x) / 2, (py + y) / 2
			-- A fin along its back every other piece; in phase they burn.
			if i % 2 == 0 and v < 0.95 then
				local up = thick * 0.5
				put(c, mx + ay * up, my - ax * up, thick * 0.55, thick * 0.55, mix(FIRE, GOLD, 0.3 + 0.7 * max(on, s.phase)), 1, thick * 0.08, math.deg(math.atan2(ay, ax)) + 38)
			end
			-- Dark jade over a golden belly, with light along the scales.
			shade(line(c, px, py, x, y, thick, WHITE, 1), mix(JADE, DEEP, if i % 2 == 0 then 0.5 else 0.1), 1, BELLY, 1, true)
			if v > 0.12 and i % 2 == 1 then
				local up = thick * 0.2
				put(c, mx + ay * up, my - ax * up, min(len * 0.9, thick * 0.9), thick * 0.22, MINT, 0.75, thick, math.deg(math.atan2(ay, ax)))
			end
		end
		px, py = x, y
	end
	-- Red lacquer edged with gold.
	shade(put(c, w / 2, h / 2, w + h * 0.36, h * 1.36, WHITE, 1, h * 0.24), { 255, 222, 130 }, 1, { 158, 88, 24 }, 1, true)
	shade(put(c, w / 2, h / 2, w + h * 0.24, h * 1.24, WHITE, 1, h * 0.18), { 226, 40, 46 }, 1, { 110, 8, 20 }, 1, true)
	shade(put(c, w / 2, h / 2, w, h, WHITE, 1, h * 0.1), { 16, 3, 8 }, 1, { 50, 12, 20 }, 1, true)
	-- Studs along the empty part.
	for i = 1, 9 do
		if w * i / 10 > head + h * 0.5 then
			dot(c, w * i / 10, h / 2, h * 0.14, GOLD, 0.4)
		end
	end
	if head > 1 then
		local low, high = mix({ 214, 40, 26 }, { 255, 122, 36 }, on), mix({ 255, 176, 50 }, { 255, 240, 170 }, on * 0.8 + 0.2 * s.gain)
		shade(put(c, head / 2, h / 2, head, h * 0.92, WHITE, 1, h * 0.1), low, 1, high, 1)
		gloss(c, s, h * 0.05, 0.75, { 110, 8, 10 }, h * 0.1)
		-- Curls of flame drifting toward the pearl.
		for i = 1, 4 do
			local x = (w * i / 4 + t * h * (1.1 + 0.5 * hash(i))) % w
			local size = h * (0.42 + 0.2 * hash(i, 2))
			if x > size and x < head - h then
				local y = h * (0.36 + 0.3 * hash(i, 3))
				shade(put(c, x - size * 0.8, y + size * 0.14, size * 2, size * 0.3, WHITE, 1, h), PALE, 0, PALE, 0.65)
				ring(c, x, y, size * 0.5, size * 0.5, PALE, 0.7, h * 0.07, h)
			end
		end
	end
	clouds(c, s, on)
	-- The pearl burns at the end of the fill until it's caught.
	local caught = s.ready * (1 - s.phase)
	local bx, by = math.clamp(head, 0, w) + h * 1.72 * caught, h * (0.5 - 0.02 * caught)
	if s.fill > 0.01 then
		for i = 1, 3 do
			dot(c, bx, by, h * (1.6 + 0.35 * on + 0.15 * s.gain) * (1.25 - 0.25 * i), GOLD, 0.16 + 0.1 * on)
		end
		for i = 1, 3 do
			local lick = 0.12 * sin(t * 12 + i * 2.1)
			line(c, bx - h * 0.1, by + h * (0.2 * i - 0.4), bx - h * (0.62 + lick), by + h * (0.3 * i - 0.68 - lick), h * 0.2, mix(FIRE, GOLD, 0.35 * i - 0.2), 0.9)
		end
		shade(put(c, bx, by, h * 0.7, h * 0.7, WHITE, 1, h), WHITE, 1, { 255, 190, 150 }, 1, true)
		dot(c, bx - h * 0.1, by - h * 0.12, h * 0.2, WHITE, 1)
	end
	-- The head last, over everything.
	local nx, ny = spine(s, 1)
	local bax, bay = spine(s, 1 - 0.7 / PIECES)
	local race = smooth(s.phase)
	local toward = math.atan2(by - ny, bx - nx) * 0.45
	local along = math.atan2(ny - bay, nx - bax)
	dragonHead(c, s, nx, ny, toward + (along - toward) * race, on)
	-- Sparks: off the pearl while it's held, all along the dragon's way in phase.
	local fire = max(s.ready * 0.8, s.phase)
	if fire > 0.05 then
		for i = 1, 3 do
			local p, n = life(t, i, 0.8)
			local up = i % 2 == 0
			local x = w * hash(i, n)
			local y = if up then -h * (0.2 + 1.05 * p) else h * (1.2 + 0.9 * p)
			dot(c, x + h * 0.3 * sin(p * 6 + i), y, h * 0.2 * (1 - p), if i % 3 == 0 then PALE else GOLD, fire * (1 - p))
		end
	end
	shockwave(c, s, GOLD, h * 0.24)
end
