--!strict
-- The phase bar of the Soul Reaper skin: a scythe with a tube of souls for a handle. They
-- crowd in as it charges and the skull's eyes light up. When it's full he laughs; when it
-- goes off the blade comes down and he swallows them, one after the other.
-- See shared/BarArt for how bars are drawn.

local Pens = require("./BarPens")

type Rgb = { number }
type Canvas = Pens.Canvas
type State = Pens.State

local put, shade, box, dot, ring, line = Pens.put, Pens.shade, Pens.box, Pens.dot, Pens.ring, Pens.line
local mix, hash, life = Pens.mix, Pens.hash, Pens.life
local lit, halo, shockwave = Pens.lit, Pens.halo, Pens.shockwave
local sin, cos, max, min = math.sin, math.cos, math.max, math.min

local WHITE: Rgb = { 255, 255, 255 }
local BONE: Rgb, SHADOW: Rgb, SOUL: Rgb, PALE: Rgb = { 238, 226, 196 }, { 126, 108, 84 }, { 70, 240, 150 }, { 214, 255, 226 }
local BLACK: Rgb, CLOTH: Rgb, IRON: Rgb = { 6, 12, 11 }, { 22, 34, 34 }, { 92, 104, 108 }

-- A soft green light, in fewer rings than the usual one: there's a lot to draw here.
local function light(c: Canvas, x: number, y: number, size: number, alpha: number)
	for i = 1, 3 do
		dot(c, x, y, size * (1.2 - 0.25 * i), SOUL, alpha * 0.36)
	end
end

-- A lost soul: a face with a tail behind it. `way` is 1 swimming right, -1 left.
local function soul(c: Canvas, x: number, y: number, size: number, way: number, alpha: number, t: number, wail: number)
	local wave = sin(t * 7 + x * 0.05) * 9
	shade(put(c, x - way * size * 0.85, y + size * 0.03, size * 1.9, size * 0.62, WHITE, alpha, size, wave), PALE, if way > 0 then 0 else 0.85 * alpha, PALE, if way > 0 then 0.85 * alpha else 0)
	dot(c, x, y, size, PALE, alpha)
	for side = -1, 1, 2 do
		put(c, x + way * size * 0.1 + side * size * 0.19, y - size * 0.1, size * 0.2, size * 0.28, BLACK, alpha, size)
	end
	put(c, x + way * size * 0.1, y + size * 0.24, size * 0.22, size * (0.16 + 0.2 * wail), BLACK, alpha, size)
end

local function skull(c: Canvas, s: State, on: number)
	local h, t = s.h, s.t
	-- How wide the jaw hangs: a laugh when it's ready, big bites in phase.
	local open = 0.08 + 0.16 * s.gain + s.ready * (1 - s.phase) * 0.22 * (0.5 + 0.5 * sin(t * 17)) + s.phase * 0.38 * (0.5 + 0.5 * sin(t * 13))
	local shake = h * 0.05 * (s.ready * (1 - s.phase) * sin(t * 17) + s.phase * sin(t * 31))
	local x, y = -h * 1.18, h * 0.28 + shake
	-- The hood, with a rim of green light round it and folds down the back.
	local rim = mix({ 40, 92, 76 }, SOUL, on * 0.8)
	for pass = 0, 1 do
		local g, color = if pass == 0 then h * 0.13 else 0, if pass == 0 then rim else CLOTH
		-- Tatters below, the hood, and its point.
		for i = -1, 1 do
			local low = h * (1.5 + 0.18 * i + 0.09 * sin(t * 2.3 + i * 1.6))
			put(c, x + h * (0.62 * i - 0.06), y + low / 2, h * 0.86 + g, low + g, color, 1, h * 0.34, -7 * i)
		end
		dot(c, x, y + h * 0.1, h * 2.46 + g, color, 1)
		put(c, x - h * 0.16, y - h * 0.5, h * 1.2 + g, h * 1.2 + g, color, 1, h * 0.24, 38)
	end
	dot(c, x + h * 0.1, y + h * 0.14, h * 1.98, BLACK, 1)
	-- Jaw first, the skull lies over it.
	local jawY = y + h * (0.74 + open)
	put(c, x + h * 0.12, jawY - h * 0.16, h * 0.8, h * 0.5, { 8, 40, 28 }, 1, h * 0.16)
	light(c, x + h * 0.12, jawY - h * 0.2, h * 0.9, (0.2 + 0.8 * on) * min(1, open * 4))
	shade(put(c, x + h * 0.12, jawY + h * 0.06, h * 0.92, h * 0.34, WHITE, 1, h * 0.16), BONE, 1, SHADOW, 1, true)
	for i = -1, 1 do
		put(c, x + h * (0.12 + 0.24 * i), jawY - h * 0.06, h * 0.05, h * 0.18, { 70, 58, 46 }, 1)
	end
	shade(put(c, x + h * 0.1, y - h * 0.08, h * 1.62, h * 1.5, WHITE, 1, h * 0.72), { 255, 250, 230 }, 1, { 176, 156, 124 }, 1, true)
	shade(put(c, x + h * 0.12, y + h * 0.5, h * 1.02, h * 0.56, WHITE, 1, h * 0.14), { 214, 198, 164 }, 1, { 158, 138, 108 }, 1, true)
	for i = -1, 2 do
		put(c, x + h * (0.0 + 0.24 * i), y + h * 0.68, h * 0.05, h * 0.22, { 70, 58, 46 }, 1)
	end
	-- Eyes: dark holes with a light in them that grows as it charges.
	local power = 0.35 + 0.35 * s.fill + 0.3 * on
	for side = -1, 1, 2 do
		local ex, ey = x + h * (0.12 + 0.37 * side), y + h * 0.06
		put(c, ex, ey, h * 0.52, h * 0.5, BLACK, 1, h * 0.22, 14 * side)
		light(c, ex, ey, h * (0.5 + 0.4 * on), power)
		dot(c, ex + h * 0.05, ey + h * 0.02, h * (0.12 + 0.1 * power), PALE, 1)
		put(c, x + h * (0.12 + 0.07 * side), y + h * 0.36, h * 0.09, h * 0.22, BLACK, 1, h, 22 * side)
		-- Fire out of them.
		if on > 0.1 then
			line(c, ex, ey - h * 0.1, ex - h * 0.12 + h * 0.07 * sin(t * 11 + side), ey - h * (0.5 + 0.1 * sin(t * 15 + side * 2)), h * 0.17, SOUL, 0.7 * on)
			line(c, ex - h * 0.1, ey - h * 0.42, ex - h * 0.26 + h * 0.12 * sin(t * 11 + side - 0.8), ey - h * 0.82, h * 0.09, PALE, 0.6 * on)
		end
	end
	-- A crack down the forehead.
	line(c, x + h * 0.34, y - h * 0.78, x + h * 0.24, y - h * 0.5, h * 0.045, { 96, 80, 62 }, 1)
	line(c, x + h * 0.24, y - h * 0.5, x + h * 0.36, y - h * 0.32, h * 0.045, { 96, 80, 62 }, 1)
end

-- The blade grows out of the right end and hangs over the bar, thin at its point. It comes
-- down when the bar goes off and in every bite after that.
local function blade(c: Canvas, s: State, on: number)
	local w, h, t = s.w, s.h, s.t
	local px, py = w + h * 0.95, h * 0.1
	local chop = 0.05 * sin(t * 1.3) + 0.05 * s.ready + 0.11 * s.phase * (0.5 + 0.5 * sin(t * 13))
	local ca, sa = cos(-chop), sin(-chop)
	local N = 8
	local xs: { number }, ys: { number } = {}, {}
	for i = 0, N do
		local u = i / N
		-- Up out of the end, over, and forward to the point.
		local bx, by = h * (0.95 * sin(u * 2.2) - 5.4 * u ^ 1.35), -h * (0.1 + 1.18 * sin(min(1, u * 1.55) * math.pi / 2) - 0.72 * u ^ 2.6)
		xs[i + 1], ys[i + 1] = px + bx * ca - by * sa, py + bx * sa + by * ca
	end
	local edge = mix({ 150, 190, 180 }, SOUL, 0.25 + 0.75 * on)
	-- Three runs over each other, each further in and thinner: the dark back, the bright
	-- face, and the cutting edge along the inside.
	local function run(inward: number, thick: number, least: number, color: Rgb)
		local function at(i: number): (number, number)
			local a, b = max(1, i - 1), min(N + 1, i + 1)
			local dx, dy = xs[b] - xs[a], ys[b] - ys[a]
			local len = max(1e-3, math.sqrt(dx * dx + dy * dy))
			local out = h * inward * (1 - ((i - 1) / N) ^ 1.7)
			return xs[i] + dy / len * out, ys[i] - dx / len * out
		end
		local ax, ay = at(1)
		for i = 1, N do
			local bx, by = at(i + 1)
			line(c, ax, ay, bx, by, h * (thick * (1 - ((i - 0.5) / N) ^ 1.7) + least), color, 1)
			ax, ay = bx, by
		end
	end
	run(0, 0.78, 0.05, { 58, 72, 76 })
	run(0.16, 0.42, 0.03, mix({ 176, 196, 194 }, PALE, on * 0.5))
	run(0.38, 0.04, 0.06 + 0.04 * on, edge)
	-- A glint runs along it.
	local g = (t * 0.45) % 1 * (N - 1)
	local i = math.floor(g) + 1
	local f = g + 1 - i
	local gx, gy = xs[i] + (xs[i + 1] - xs[i]) * f, ys[i] + (ys[i + 1] - ys[i]) * f
	for k = 0, 1 do
		put(c, gx, gy, h * 0.6 * sin(g / (N - 1) * math.pi), h * 0.07, WHITE, 0.9, h, k * 90 + 20)
	end
	-- What holds it: an iron collar with a bone knob.
	shade(put(c, w + h * 0.5, h * 0.5, h * 0.62, h * 1.5, WHITE, 1, h * 0.12), IRON, 1, { 26, 32, 36 }, 1, true)
	put(c, w + h * 0.5, h * 0.5, h * 0.2, h * 1.5, { 30, 38, 40 }, 1)
	for k = -1, 1, 2 do
		shade(put(c, w + h * 1.12, h * (0.5 + 0.3 * k), h * 0.78, h * 0.68, WHITE, 1, h), BONE, 1, SHADOW, 1, true)
	end
end

return function(c: Canvas, s: State)
	local w, h, t = s.w, s.h, s.t
	local on = lit(s)
	local head = w * s.fill
	halo(c, s, SOUL, 0.12 + 0.7 * on)
	-- A chain hangs under it, link by link: one from the front, the next from the side.
	local LINKS = 16
	for i = 1, LINKS do
		local u = (i - 0.5) / LINKS * 2 % 1
		local x = w * (i - 0.5) / LINKS
		local sway = sin(t * 1.7 + x / w * 5) * (0.05 + 0.1 * s.phase)
		local y = h * (1.08 + (2.5 + sway * 6) * u * (1 - u))
		local lean = math.deg(math.atan((1 - 2 * u) * 1.9))
		if i % 2 == 0 then
			ring(c, x, y, h * 0.44, h * 0.27, mix(IRON, SOUL, 0.35 * on), 1, h * 0.09, h)
			c.shapes[c.count].rot = lean
		else
			put(c, x, y, h * 0.5, h * 0.12, mix({ 140, 152, 154 }, SOUL, 0.35 * on), 1, h, lean)
		end
	end
	-- Two long bones with the tube between them.
	for k = 0, 1 do
		local y = if k == 0 then -h * 0.07 else h * 1.07
		shade(put(c, w / 2, y, w + h * 0.5, h * 0.32, WHITE, 1, h * 0.16), if k == 0 then { 255, 248, 226 } else { 206, 188, 154 }, 1, if k == 0 then { 158, 138, 108 } else { 88, 74, 58 }, 1, true)
	end
	box(c, -h * 0.05, -h * 0.02, w + h * 0.05, h * 1.02, { 30, 44, 42 }, 1, h * 0.1)
	shade(put(c, w / 2, h / 2, w, h * 0.92, WHITE, 1, h * 0.08), { 2, 6, 6 }, 1, { 12, 28, 26 }, 1, true)
	-- Souls: he drinks them out of the left end, so in phase they swim that way.
	if head > 1 then
		local low, high = mix({ 14, 116, 78 }, { 36, 196, 124 }, on), mix({ 60, 226, 140 }, { 176, 255, 206 }, on * 0.8 + 0.2 * s.gain)
		shade(put(c, head / 2, h / 2, head, h * 0.9, WHITE, 1, h * 0.08), low, 1, high, 1)
		shade(put(c, head / 2, h * 0.78, head, h * 0.36, WHITE, 1, h * 0.06), { 0, 40, 36 }, 0, { 0, 40, 36 }, 0.6, true)
		-- Currents running through it, toward where the souls are going.
		local way = if s.phase > 0.5 then -1 else 1
		for i = 1, 6 do
			local p = (t * (0.16 + 0.1 * hash(i)) * (if way < 0 then 4 else 1) + hash(i, 2)) % 1
			local x = w * (if way < 0 then 1 - p else p)
			local long = h * (1.5 + 1.3 * hash(i, 3))
			if x - long / 2 > 0 and x + long / 2 < head then
				local y = h * (0.14 + 0.68 * hash(i, 5)) + h * 0.04 * sin(t * 3 + i)
				shade(put(c, x, y, long, h * 0.1, WHITE, 1, h), PALE, if way > 0 then 0 else 0.7, PALE, if way > 0 then 0.7 else 0)
			end
		end
		for i = 1, 3 do
			local p = (t * (0.07 + 0.02 * i) * (if way < 0 then 6 else 1) + i / 3) % 1
			local x = w * (if way < 0 then 1 - p else p)
			local size = h * (0.5 + 0.1 * hash(i, 4))
			-- They come out of the dark and go back into it near the end of the fill.
			local see = min(1, x / h, (head - x) / h - 1)
			if see > 0 then
				soul(c, x, h * (0.48 + 0.1 * sin(t * 2.2 + i * 2)), size, way, 0.75 * see, t, s.phase)
			end
		end
	end
	-- The one in front.
	if s.fill > 0.02 and s.fill < 0.995 then
		light(c, head, h / 2, h * 1.9, 0.45 + 0.3 * s.phase + 0.3 * s.gain)
		soul(c, head - h * 0.08, h * (0.5 + 0.05 * sin(t * 5)), h * 0.86, if s.phase > 0.5 then -1 else 1, 1, t, max(s.phase, s.gain))
	end
	skull(c, s, on)
	blade(c, s, on)
	-- Wisps get away over the top.
	local loose = max(s.ready, s.phase)
	if loose > 0.05 then
		for i = 1, 5 do
			local p, n = life(t, i, 1.3 - 0.5 * s.phase)
			local x = w * (0.08 + 0.5 * hash(i, n)) + h * 0.25 * sin(p * 7 + i)
			local a = loose * sin(p * math.pi)
			local y = -h * (0.25 + 0.75 * p)
			shade(put(c, x, y + h * 0.18, h * 0.2, h * 0.6, WHITE, 1, h), PALE, 0.9 * a, SOUL, 0, true)
			dot(c, x, y, h * 0.26, PALE, a)
		end
	end
	shockwave(c, s, PALE, h * 0.2)
end
