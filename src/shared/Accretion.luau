--!strict
-- The black hole of the win animation, drawn in strokes (shared/Ink): a black shadow, a
-- hard ring of light round it, and a disc of glowing gas seen almost from its edge. The
-- hole bends the light of the disc's far side up over the top and under the bottom, which
-- is the halo round the shadow. One side is brighter: the gas there comes toward you.

local Ink = require("./Ink")

local Accretion = {}

Accretion.TILT = -0.2 -- how the disc leans
Accretion.FLAT = 0.13 -- how thin it looks from here
Accretion.REACH = 3.6 -- its outer edge, in shadow radii

local TAU = 2 * math.pi
-- Radius, width, strength and colour of each band of the halo and of the disc.
local HALO: { { any } } = {
	{ 1.16, 0.1, 0.8, "hot" },
	{ 1.27, 0.1, 0.72, "warm" },
	{ 1.38, 0.1, 0.52, "warm" },
	{ 1.5, 0.11, 0.4, "violet" },
	{ 1.64, 0.12, 0.26, "violet" },
	{ 1.8, 0.13, 0.15, "violet" },
	{ 2.0, 0.14, 0.07, "violet" },
}
local DISC: { { any } } = {
	{ 1.5, 0.12, 0.95, "hot" },
	{ 2.0, 0.16, 0.6, "warm" },
	{ 2.6, 0.18, 0.36, "violet" },
	{ 3.2, 0.16, 0.18, "violet" },
}
local GAS = 46 -- streaks whirling in the disc

-- Draw it `r` studs big at (x, y). `spin` is how far it has turned (radians; keep adding to
-- it), `spread` how far the disc is out: 0 = not there, 1 = full.
function Accretion.draw(line: Ink.Line, x: number, y: number, z: number, r: number, spin: number, spread: number, detail: boolean)
	if r < 0.02 or spread <= 0 then
		return
	end
	local segments = if detail then 36 else 22
	local c, s = math.cos(Accretion.TILT), math.sin(Accretion.TILT)
	local front, back = z + r + 0.2, z - r - 0.2
	Ink.ring(line, x, y, front, r * 1.05, r * 1.05, 0, r * 0.075, math.min(1, spread * 1.5), "hot", segments)
	for b, band in HALO do
		if not detail and b % 2 == 0 then
			continue
		end
		local rad = r * (1 + (band[1] - 1) * spread)
		local px, py = x + rad, y
		for i = 1, segments do
			local a = i / segments * TAU
			local qx, qy = x + math.cos(a) * rad, y + math.sin(a) * rad
			local gas = 0.72 + 0.28 * math.sin(3 * a - spin * (1.6 - 0.12 * b) + b * 0.7)
			local toward = 1 - 0.38 * math.cos(a)
			line(px, py, qx, qy, z - 0.1 * b, r * band[2] * spread * (if detail then 1 else 1.8), math.min(0.95, band[3] * gas * toward * spread), band[4])
			px, py = qx, qy
		end
	end
	local function place(a: number, rad: number): (number, number)
		local ex, ey = math.cos(a) * rad, math.sin(a) * rad * Accretion.FLAT
		return x + ex * c - ey * s, y + ex * s + ey * c
	end
	for b, band in DISC do
		local rad = r * band[1] * (0.35 + 0.65 * spread)
		local px, py = place(0, rad)
		for i = 1, segments do
			local a = i / segments * TAU
			local qx, qy = place(a, rad)
			local gas = 0.75 + 0.25 * math.sin(2 * a - spin * (1.5 - 0.2 * b) + b)
			local toward = 1 - 0.35 * math.cos(a)
			-- The far half passes behind the shadow.
			local depth = if math.sin(a - math.pi / segments) < 0 then front + 0.1 - 0.02 * b else back
			line(px, py, qx, qy, depth, r * band[2] * spread, math.min(0.98, band[3] * gas * toward * spread), band[4])
			px, py = qx, qy
		end
	end
	for i = 1, if detail then GAS else GAS // 3 do
		local far = Ink.hash(i, 1)
		local rad = 1.35 + (Accretion.REACH - 1.35) * far
		local a = Ink.hash(i, 2) * TAU + spin * 2.4 / rad ^ 1.5
		local long = 0.25 + 0.3 * Ink.hash(i, 3)
		rad *= r * (0.35 + 0.65 * spread)
		local ax, ay = place(a, rad)
		local bx, by = place(a + long, rad)
		local depth = if math.sin(a + long / 2) < 0 then front + 0.2 else back + 0.1
		line(ax, ay, bx, by, depth, r * 0.055, math.min(1, (0.95 - 0.55 * far) * spread * (1 - 0.3 * math.cos(a))), if far < 0.55 then "hot" else "warm")
	end
end

-- Where something is on its way in: it starts at (dx, dy) from the hole and circles down
-- into it. `u` runs 0..1. Also returns which way it points and how much it is drawn out.
function Accretion.fall(dx: number, dy: number, u: number, turns: number): (number, number, number, number)
	local e = math.clamp(u, 0, 1) ^ 1.8
	local r0 = math.sqrt(dx * dx + dy * dy)
	local r = r0 * (1 - e)
	local a = math.atan2(dy, dx) + turns * TAU * e * e
	-- Its path: mostly inward at first, then round and round.
	local round = math.atan2(turns * 2 * e, 1)
	return math.cos(a) * r, math.sin(a) * r, a + math.pi - round, 1 + 3 * e * (1 - e) * 2
end

return Accretion
