--!strict
-- The phase bar of the Clockwork skin: the inside of a very expensive watch. The fill is a
-- golden rack that rolls a pinion along and drives every wheel round it, so the works run
-- as you charge and race backwards as you spend it. The dial on the left goes from eleven
-- to midnight and strikes when the bar is full; on the right a balance wheel ticks.
-- See shared/BarArt for how bars are drawn.

local Pens = require("./BarPens")

type Rgb = { number }
type Canvas = Pens.Canvas
type State = Pens.State

local put, shade, box, dot, ring, line = Pens.put, Pens.shade, Pens.box, Pens.dot, Pens.ring, Pens.line
local mix, hash, life = Pens.mix, Pens.hash, Pens.life
local kick, lit, halo, gloss, shockwave = Pens.kick, Pens.lit, Pens.halo, Pens.gloss, Pens.shockwave
local sin, cos, max, min = math.sin, math.cos, math.max, math.min

local TAU = math.pi * 2
local WHITE: Rgb = { 255, 255, 255 }
local GOLD: Rgb, PALE: Rgb, BRONZE: Rgb, DARK: Rgb = { 236, 176, 74 }, { 255, 236, 176 }, { 134, 80, 30 }, { 52, 30, 16 }
local STEEL: Rgb, RUBY: Rgb, NIGHT: Rgb = { 34, 70, 190 }, { 255, 44, 92 }, { 11, 14, 34 }

-- A toothed wheel of radius `r`, turned by `a`. Each tooth and the one across from it are
-- one bar. `spokes` arms (each right across), lit from above by `on`.
local function gear(c: Canvas, x: number, y: number, r: number, teeth: number, a: number, spokes: number, from: Rgb, to: Rgb, hole: Rgb)
	local n = teeth / 2
	for i = 0, n - 1 do
		put(c, x, y, r * 2, r * 0.3, mix(from, to, 0.45), 1, r * 0.05, math.deg(a + i * math.pi / n))
	end
	shade(put(c, x, y, r * 1.66, r * 1.66, WHITE, 1, r), from, 1, to, 1, true)
	dot(c, x, y, r * 1.24, hole, 1)
	for i = 0, spokes - 1 do
		put(c, x, y, r * 1.36, r * 0.22, mix(from, to, 0.4), 1, 0, math.deg(a + i * math.pi / spokes))
	end
	dot(c, x, y, r * 0.52, mix(from, to, 0.2), 1)
end

-- A soft light, in fewer rings than the usual one: there are a lot of parts here.
local function light(c: Canvas, x: number, y: number, size: number, alpha: number)
	for i = 1, 3 do
		dot(c, x, y, size * (1.2 - 0.2 * i), GOLD, alpha * 0.3)
	end
end

-- Wheels behind the bar: where along it, how high, how big, teeth, spokes. Neighbours in a
-- cluster touch, so they turn opposite ways.
local WHEELS = {
	{ 0.115, -0.02, 0.92, 12, 3, 1 },
	{ 0.196, 0.1, 0.64, 10, 2, -1 },
	{ 0.43, 1.02, 0.9, 12, 3, -1 },
	{ 0.62, -0.04, 0.78, 12, 2, 1 },
	{ 0.87, 1.0, 0.94, 12, 3, -1 },
}

local function dial(c: Canvas, s: State, on: number)
	local h, t = s.h, s.t
	local x, y, r = -h * 1.12, h * 0.5, h * 1.28
	-- Light off the face as it strikes.
	light(c, x, y, r * (2.5 + 0.12 * on), 0.2 + 0.6 * on)
	shade(put(c, x, y, r * 2, r * 2, WHITE, 1, r), PALE, 1, BRONZE, 1, true)
	shade(put(c, x, y, r * 1.76, r * 1.76, WHITE, 1, r), DARK, 1, GOLD, 1, true)
	local face = mix({ 246, 236, 212 }, { 255, 252, 236 }, on)
	dot(c, x, y, r * 1.62, face, 1)
	-- Twelve marks: six bars across, cut off by the middle of the face.
	for i = 0, 5 do
		put(c, x, y, r * 1.5, r * (if i == 3 then 0.13 elseif i == 0 then 0.1 else 0.055), { 40, 34, 40 }, 1, 0, i * 30)
	end
	shade(put(c, x, y, r * 1.12, r * 1.12, WHITE, 1, r), mix({ 226, 212, 184 }, PALE, on), 1, face, 1, true)
	-- Midnight is a ruby.
	dot(c, x, y - r * 0.66, r * 0.2, RUBY, 1)
	-- It takes one turn of the long hand to fill up, and four to run down again.
	local shiver = 0.05 * s.ready * sin(t * 40) * (0.4 + kick(s))
	local long = TAU * s.fill * (1 + 3 * s.phase) + shiver
	local short = -TAU / 12 * (1 - s.fill) + shiver
	local function hand(a: number, reach: number, thick: number, alpha: number)
		line(c, x - sin(a) * r * 0.16, y + cos(a) * r * 0.16, x + sin(a) * r * reach, y - cos(a) * r * reach, r * thick, STEEL, alpha)
	end
	if s.phase > 0.05 then
		-- It turns too fast to follow.
		for i = 2, 1, -1 do
			hand(long + 0.26 * i, 0.68, 0.1, 0.42 * s.phase * (1 - i / 3.5))
		end
	end
	hand(short, 0.44, 0.17, 1)
	hand(long, 0.7, 0.1, 1)
	dot(c, x, y, r * 0.24, GOLD, 1)
	-- The glass catches the light.
	put(c, x - r * 0.3, y - r * 0.42, r * 0.62, r * 0.13, WHITE, 0.5, r, -36)
end

-- The balance wheel swings to and fro, and its spring breathes with it.
local function balance(c: Canvas, s: State, on: number)
	local h, t = s.h, s.t
	local x, y, r = s.w + h * 1.02, h * 0.5, h * 1.08
	local swing = sin(t * 7)
	local a = swing * (1.5 + 0.9 * on)
	light(c, x, y, r * 2.3, 0.14 + 0.45 * on)
	shade(put(c, x, y, r * 2, r * 2, WHITE, 1, r), GOLD, 1, DARK, 1, true)
	dot(c, x, y, r * 1.8, { 16, 18, 40 }, 1)
	for i = 1, 2 do
		local size = r * (0.36 + 0.32 * i * (1 + 0.1 * swing))
		ring(c, x + r * 0.03 * swing * i, y, size, size, { 120, 160, 255 }, 0.75, max(1, r * 0.035), size)
	end
	ring(c, x, y, r * 1.42, r * 1.42, PALE, 1, r * 0.13, r)
	put(c, x, y, r * 1.44, r * 0.13, GOLD, 1, 0, math.deg(a))
	put(c, x, y, r * 1.44, r * 0.13, GOLD, 1, 0, math.deg(a) + 90)
	-- Its weights.
	for i = 0, 3 do
		local b = a + (i + 0.5) * TAU / 4
		dot(c, x + cos(b) * r * 0.73, y + sin(b) * r * 0.73, r * 0.2, PALE, 1)
	end
	dot(c, x, y, r * 0.42, GOLD, 1)
	dot(c, x, y, r * 0.26, RUBY, 1)
	dot(c, x - r * 0.04, y - r * 0.05, r * 0.09, WHITE, 0.9)
end

return function(c: Canvas, s: State)
	local w, h, t = s.w, s.h, s.t
	local on = lit(s)
	local head = w * s.fill
	halo(c, s, GOLD, 0.2 + 0.8 * on)
	-- The rack drives everything: this is how far it has run.
	local run = h * 0.5 * t + head * 1.6
	for _, q in WHEELS do
		local r = h * q[3]
		gear(c, w * q[1], h * q[2], r, q[4], q[6] * run / r, q[5], mix(GOLD, PALE, 0.7 * on), BRONZE, NIGHT)
	end
	-- The case: polished on top, in shadow below, and a groove of midnight blue.
	local b = h * 0.15
	shade(put(c, w / 2, h / 2, w + b * 2, h + b * 2, WHITE, 1, h * 0.2), mix(PALE, WHITE, 0.5 * on), 1, mix(BRONZE, GOLD, on * 0.5), 1, true)
	box(c, -h * 0.04, -h * 0.04, w + h * 0.04, h * 1.04, DARK, 1, h * 0.1)
	shade(put(c, w / 2, h / 2, w, h, WHITE, 1, h * 0.08), { 5, 6, 18 }, 1, { 24, 30, 66 }, 1, true)
	-- Minute marks waiting for the rack.
	for i = 1, 11 do
		local x = w * i / 12
		if x > head then
			put(c, x, h * 0.5, max(1, h * 0.06), h * (if i % 3 == 0 then 0.6 else 0.26), GOLD, 0.45)
		end
	end
	if head > 1 then
		local low, high = mix({ 170, 98, 22 }, { 236, 164, 52 }, on), mix({ 255, 204, 88 }, { 255, 244, 196 }, on * 0.8 + 0.2 * s.gain)
		shade(put(c, head / 2, h / 2, head, h * 0.92, WHITE, 1, h * 0.06), low, 1, high, 1)
		gloss(c, s, h * 0.05, 0.9, { 96, 44, 6 }, h * 0.06)
		-- Engraving that turns with the light.
		for i = 1, 9 do
			local x = w * (i - 0.4) / 9.6
			if x < head - h * 0.8 then
				shade(put(c, x, h * 0.5, h * 0.15, h * 0.62, WHITE, 1, 0, 32), { 120, 62, 10 }, 0.5, { 255, 246, 206 }, 0.3 + 0.6 * max(0, sin(t * 2 - i * 0.7)) ^ 4)
			end
		end
	end
	-- The pinion rolls along at the end of the fill.
	if s.fill > 0.01 and s.fill < 0.995 then
		light(c, head, h / 2, h * 1.8, 0.4 + 0.35 * s.phase + 0.3 * s.gain)
		local r = h * 0.6
		for i = 0, 3 do
			put(c, head, h / 2, r * 2, r * 0.34, { 255, 226, 140 }, 1, r * 0.08, math.deg(head / r) + i * 45)
		end
		shade(put(c, head, h / 2, r * 1.5, r * 1.5, WHITE, 1, r), WHITE, 1, GOLD, 1, true)
		dot(c, head, h / 2, r * 0.62, RUBY, 1)
		dot(c, head - r * 0.1, h / 2 - r * 0.12, r * 0.2, WHITE, 0.9)
	end
	dial(c, s, on)
	balance(c, s, on)
	-- Midnight: rings of sound off the dial, and gold dust in the air.
	if s.ready > 0.05 and s.phase < 0.5 then
		for i = 0, 1 do
			local p = (t * 0.9 + i * 0.5) % 1
			local size = h * (2.6 + 0.6 * p)
			ring(c, -h * 1.12, h * 0.5, size, size, PALE, 0.8 * (1 - p) * s.ready, h * 0.07 * (1 - p), size)
		end
	end
	local dust = max(s.ready * 0.8, s.phase)
	if dust > 0.05 then
		for i = 1, 4 do
			local p, n = life(t, i, 0.9 - 0.3 * s.phase)
			local up = i % 2 == 0
			local y = if up then -h * (0.2 + 1.1 * p) else h * (1.2 + 0.9 * p)
			local size = h * 0.34 * sin(p * math.pi)
			for k = 0, 1 do
				put(c, w * hash(i, n), y, size, h * 0.06, PALE, dust * sin(p * math.pi), h, k * 90)
			end
		end
	end
	-- Sparks where the teeth bite, while it runs back.
	if s.phase > 0.05 and s.fill < 0.995 then
		for i = 1, 4 do
			local p, n = life(t, i + 20, 0.35)
			local a = (hash(i, n) - 0.5) * 2.4
			local x, y = head + h * (0.5 + 1.7 * p) * cos(a), h * 0.5 + h * (0.5 + 1.2 * p) * sin(a)
			put(c, min(x, w + h * 2.3), y, h * 0.4 * (1 - p), h * 0.08, { 255, 214, 120 }, s.phase * (1 - p), h, math.deg(a))
		end
	end
	shockwave(c, s, PALE, h * 0.2)
end
