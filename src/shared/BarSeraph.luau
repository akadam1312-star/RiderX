--!strict
-- The phase bar of the Seraph skin: light in a frame of pearl and gold, between two wings.
-- They are folded when it's empty and open feather by feather as it fills. When it's full
-- a halo lights above it; in phase the wings beat and shed feathers of light.
-- See shared/BarArt for how bars are drawn.

local Pens = require("./BarPens")

type Rgb = { number }
type Canvas = Pens.Canvas
type State = Pens.State

local put, shade, dot, glow, ring, line = Pens.put, Pens.shade, Pens.dot, Pens.glow, Pens.ring, Pens.line
local mix, hash, life, smooth = Pens.mix, Pens.hash, Pens.life, Pens.smooth
local kick, lit, halo, gloss, shockwave = Pens.kick, Pens.lit, Pens.halo, Pens.gloss, Pens.shockwave
local sin, cos, max, min = math.sin, math.cos, math.max, math.min

local WHITE: Rgb = { 255, 255, 255 }
local GOLD: Rgb, PALE: Rgb, ROSE: Rgb, LILAC: Rgb = { 255, 200, 104 }, { 255, 244, 214 }, { 255, 158, 168 }, { 176, 160, 240 }
local PRIMARIES, SECONDARIES, COVERTS = 7, 5, 5

-- One wing. `side` is -1 left, 1 right; `open` 0 folded to 1 spread.
local function wing(c: Canvas, s: State, side: number, open: number, on: number)
	local h, t = s.h, s.t
	local rx, ry = if side < 0 then -h * 0.3 else s.w + h * 0.3, h * 0.62
	-- The arm: up and out to the wrist.
	local wx = rx + side * h * (0.12 + 0.86 * open)
	local wy = ry - h * (0.8 + 0.42 * open)
	local tint = mix(LILAC, ROSE, 0.4)
	-- A feather from x, y; `a` is how far round from straight down it points, outward.
	local function feather(x: number, y: number, a: number, long: number, wide: number, light: number)
		local ex, ey = x + side * sin(a) * long, y + cos(a) * long
		-- A shadow along its lower edge keeps it apart from the next.
		line(c, x, y + wide * 0.16, ex, ey + wide * 0.16, wide * 1.12, mix({ 92, 70, 138 }, { 214, 140, 120 }, on), 0.85)
		shade(line(c, x, y, ex, ey, wide, WHITE, 1), mix(tint, GOLD, 0.35 + 0.5 * on), 1, mix({ 236, 230, 255 }, WHITE, light), 1)
	end
	-- Long ones fan out from the wrist, the top one last so it lies over the rest.
	for i = 1, PRIMARIES do
		local u = (i - 1) / (PRIMARIES - 1)
		local flutter = 0.03 * sin(t * 2.2 + i * 0.7)
		local a = (0.06 + 0.12 * u) * (1 - open) + (0.28 + 1.84 * u) * open + flutter
		local long = h * (1.17 + 0.26 * sin(u * math.pi * 0.8)) * (0.8 + 0.2 * open)
		feather(wx, wy, a, long, h * (0.27 - 0.05 * u), 0.4 + 0.6 * u)
	end
	-- Shorter ones hang along the arm.
	for i = 1, SECONDARIES do
		local u = (i - 0.5) / SECONDARIES
		local x, y = wx + (rx - wx) * u, wy + (ry - wy) * u
		feather(x, y, (0.3 - 0.22 * u) * (0.3 + 0.7 * open), h * (1.18 - 0.42 * u), h * 0.27, 0.6)
	end
	-- Small round ones cover their roots.
	for i = 1, COVERTS do
		local u = (i - 1) / COVERTS
		local x, y = wx + (rx - wx) * u, wy + (ry - wy) * u
		local a = (0.9 - 0.6 * u) * (0.3 + 0.7 * open)
		shade(line(c, x, y, x + side * sin(a) * h * 0.4, y + cos(a) * h * 0.4, h * 0.3, WHITE, 1), mix(PALE, WHITE, on), 1, mix({ 226, 206, 236 }, PALE, 0.5 + 0.5 * on), 1)
	end
	line(c, rx, ry - h * 0.06, wx, wy - h * 0.04, h * 0.15, mix(GOLD, PALE, 0.3 + 0.7 * on), 1)
	dot(c, wx, wy - h * 0.03, h * 0.24, PALE, 1)
end

return function(c: Canvas, s: State)
	local w, h, t = s.w, s.h, s.t
	local on = lit(s)
	local head = w * s.fill
	halo(c, s, GOLD, 0.25 + 0.9 * on)
	-- Light standing up off the bar.
	for i = 1, 14 do
		local x = w * (i - 0.5) / 14 + h * 0.4 * sin(t * 0.7 + i * 1.8)
		local see = max(on, 0.4 * smooth((head - x) / h)) * (0.4 + 0.35 * sin(t * 1.9 + i * 2.4))
		if see > 0.02 then
			local tall = h * (0.7 + 0.6 * hash(i, 2))
			-- Slanting away from the middle, like light through a cloud.
			shade(put(c, x + (x / w - 0.5) * tall * 0.7, -tall / 2, h * (0.1 + 0.2 * hash(i)), tall, WHITE, 1, h, (x / w - 0.5) * 60), PALE, 0, PALE, see, true)
		end
	end
	-- They fold and open with the fill, and beat in phase.
	local open = smooth(max(s.fill, s.phase)) * (1 - 0.16 * s.phase * (0.5 + 0.5 * sin(t * 15))) + 0.02 * sin(t * 1.8)
	for side = -1, 1, 2 do
		wing(c, s, side, math.clamp(open, 0, 1), on)
	end
	-- Pearl with a line of gold inside.
	shade(put(c, w / 2, h / 2, w + h * 0.44, h * 1.44, WHITE, 1, h * 0.72), WHITE, 1, mix({ 176, 160, 206 }, { 255, 214, 170 }, on), 1, true)
	shade(put(c, w / 2, h / 2, w + h * 0.18, h * 1.18, WHITE, 1, h * 0.6), { 255, 222, 140 }, 1, { 198, 120, 48 }, 1, true)
	shade(put(c, w / 2, h / 2, w, h, WHITE, 1, h * 0.5), { 22, 12, 44 }, 1, { 58, 40, 96 }, 1, true)
	if head > 1 then
		local low, high = mix({ 240, 122, 140 }, { 255, 190, 140 }, on), mix({ 255, 214, 138 }, { 255, 252, 236 }, on * 0.8 + 0.2 * s.gain)
		local fat = min(h * 0.86, head)
		shade(put(c, head / 2, h / 2, head, fat, WHITE, 1, h * 0.43), low, 1, high, 1)
		-- Mother of pearl: soft colours sliding through each other.
		for i = 1, 6 do
			local size = h * (1.6 + 0.8 * hash(i, 3))
			local x = (w * i / 6 + t * h * (0.5 + 0.3 * hash(i))) % w
			if x - size / 2 > 0 and x + size / 2 < head - h * 0.4 then
				put(c, x, h * (0.42 + 0.16 * hash(i, 5)), size, h * 0.4, if i % 3 == 0 then { 160, 210, 255 } elseif i % 3 == 1 then { 255, 200, 240 } else { 220, 190, 255 }, 0.34, h, -8)
			end
		end
		gloss(c, s, h * 0.08, 0.8, { 190, 60, 90 }, h * 0.3)
		-- A gleam runs along it.
		local x = (t * 0.4 % 1) * w * 1.2 - w * 0.1
		if x > h * 0.6 and x < head - h * 0.8 then
			put(c, x, h / 2, h * 0.3, h * 0.84, WHITE, 0.5, 0, 24)
			put(c, x + h * 0.42, h / 2, h * 0.09, h * 0.84, WHITE, 0.5, 0, 24)
		end
	end
	-- A star leads the light.
	if s.fill > 0.02 and s.fill < 0.99 then
		glow(c, head, h / 2, h * (1.9 + 0.4 * s.gain), PALE, 0.4 + 0.3 * s.phase)
		local size = h * (1.5 + 0.16 * sin(t * 5) + 0.4 * s.gain)
		for k = 0, 1 do
			put(c, head, h / 2, size * (1 - 0.15 * k), h * 0.13, WHITE, 1, h, 90 + k * 90)
			put(c, head, h / 2, size * 0.62, h * 0.1, PALE, 0.9, h, 45 + k * 90)
		end
		dot(c, head, h / 2, h * 0.42, WHITE, 1)
	end
	-- A jewel where each wing grows out of the frame.
	for side = -1, 1, 2 do
		local x = if side < 0 then -h * 0.24 else w + h * 0.24
		shade(put(c, x, h / 2, h * 0.72, h * 0.72, WHITE, 1, h * 0.1, 45), { 255, 234, 170 }, 1, { 190, 112, 40 }, 1)
		put(c, x, h / 2, h * 0.44, h * 0.44, { 84, 150, 255 }, 1, h * 0.06, 45)
		dot(c, x - h * 0.06, h * 0.42, h * 0.13, WHITE, 0.95)
	end
	-- The halo comes down over the middle as it fills, and lights up.
	local there = smooth(s.fill * 1.4 - 0.25)
	local lamp = max(there, s.phase)
	if lamp > 0.05 then
		local y = -h * (0.82 + 0.14 * (1 - lamp) + 0.04 * sin(t * 2))
		local wide, tall = h * (3 + 0.5 * kick(s)), h * 0.5
		for i = 1, 3 do
			local out = h * 0.17 * i
			put(c, w / 2, y, wide + out, tall + out, GOLD, 0.14 * lamp * (0.4 + 0.9 * on), h)
		end
		put(c, w / 2, y, wide - h * 0.1, tall - h * 0.1, { 40, 26, 40 }, 0.75 * lamp, h)
		ring(c, w / 2, y, wide, tall, mix({ 214, 160, 84 }, { 255, 244, 196 }, 0.25 + 0.75 * on), lamp, h * 0.1, h)
		-- Light runs round the front of it.
		local a = sin(t * 2.6)
		put(c, w / 2 + a * wide * 0.32, y + tall / 2, h * 0.7, h * 0.12, WHITE, 0.9 * lamp, h)
	end
	-- Feathers: a few drift down when it's ready, a storm of them in phase.
	local shed = max(s.ready * 0.8, s.phase)
	if shed > 0.05 then
		for i = 1, 8 do
			local p, n = life(t, i, 1.5 - 0.7 * s.phase)
			local up = i % 2 == 0
			local x = w * (0.1 + 0.85 * hash(i, n)) - h * 2 * p * s.phase
			local y = if up then -h * (1.08 - 0.68 * p) else h * (1.4 + 0.55 * p)
			local a = shed * sin(p * math.pi)
			local turn = 28 * sin(p * 8 + i) - 30 * s.phase
			-- A broad vane tapering off, and the quill through it.
			shade(put(c, x, y, h * 0.62, h * 0.24, WHITE, 1, h, turn), WHITE, a, { 255, 226, 190 }, 0.55 * a)
			put(c, x + cos(math.rad(turn)) * h * 0.14, y + sin(math.rad(turn)) * h * 0.14, h * 0.8, h * 0.05, GOLD, a, h, turn)
		end
	end
	shockwave(c, s, PALE, h * 0.72)
end
