--!strict
-- A pointing hand and the rings of a press, drawn with BarArt's pens. Used big on the
-- screen (client/TapView) and small on the tutorial's boards (shared/LessonArt).

local BarArt = require("./BarArt")

type Rgb = { number }
type Canvas = BarArt.Canvas

local TapArt = {}

local put, ring = BarArt.pen.put, BarArt.pen.ring

local SKIN: Rgb = { 244, 250, 252 }
local INK: Rgb = { 8, 16, 21 }
local CREASE: Rgb = { 150, 170, 180 }
local LEAN = math.rad(-16)
local COS, SIN = math.cos(LEAN), math.sin(LEAN)

-- The hand, fingertip at (0, 0) pointing up, in hand heights: x, y, w, h, corner, degrees.
local PARTS = {
	{ 0.15, 0.93, 0.34, 0.2, 0.05, 0 }, -- wrist
	{ -0.13, 0.62, 0.15, 0.36, 0.08, -38 }, -- thumb
	{ 0.46, 0.55, 0.14, 0.3, 0.07, 0 }, -- folded fingers
	{ 0.325, 0.5, 0.155, 0.34, 0.08, 0 },
	{ 0.17, 0.46, 0.165, 0.36, 0.08, 0 },
	{ 0.215, 0.68, 0.6, 0.38, 0.15, 0 }, -- palm
	{ 0, 0.27, 0.17, 0.68, 0.085, 0 }, -- pointing finger
}
local CREASES = { { 0.092, 0.5 }, { 0.248, 0.5 }, { 0.393, 0.54 } }

-- A hand `size` tall pressing at (x, y). `down` is 1 while it presses, 0 lifted off.
function TapArt.hand(c: Canvas, x: number, y: number, size: number, down: number, alpha: number)
	x += 0.1 * size * (1 - down)
	y += 0.17 * size * (1 - down)
	size *= 1.06 - 0.06 * down
	local function part(p: { number }, grow: number, color: Rgb)
		local px, py = p[1] * size, p[2] * size
		put(
			c,
			x + px * COS - py * SIN,
			y + px * SIN + py * COS,
			p[3] * size + grow,
			p[4] * size + grow,
			color,
			alpha,
			p[5] * size + grow / 2,
			math.deg(LEAN) + p[6]
		)
	end
	for _, p in PARTS do
		part(p, 0.075 * size, INK)
	end
	for _, p in PARTS do
		part(p, 0, SKIN)
	end
	for _, f in CREASES do
		part({ f[1], f[2], 0.018, 0.2, 0.01, 0 }, 0, CREASE)
	end
end

-- A ring going out from `r0` to `r1` as `p` goes from 0 to 1.
function TapArt.ripple(c: Canvas, x: number, y: number, r0: number, r1: number, p: number, thick: number, color: Rgb)
	if p <= 0 or p >= 1 then
		return
	end
	local r = r0 + (r1 - r0) * (1 - (1 - p) ^ 2)
	ring(c, x, y, 2 * r, 2 * r, color, 1 - p, thick, r)
end

return TapArt
