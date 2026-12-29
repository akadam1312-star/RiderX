--!strict
-- The bell of a jellyfish, for a ride that wears one as its roof (Medusa): a dome that is
-- round from every side, with ribs running down it, a clover of light under its skin and a
-- frilled, glowing rim that curls in underneath. Pure maths, like the rest of shared/RideMesh.

local MeshKit = require("./MeshKit")

type Rgb = MeshKit.Rgb

export type Bell = {
	x: number, -- the middle of its rim
	y: number,
	long: number, -- from there to its rim, along the ride and across it
	wide: number,
	tall: number,
	tilt: number, -- radians it leans forwards: they swim top first
	frills: number, -- scallops round its rim
}

local BellMesh = {}

local TAU = 2 * math.pi
local PER_FRILL = 8 -- points round each scallop
local ROWS = 26
local FLARE_FROM = 0.72 -- where, from top to rim, it starts to flare and frill

local WHITE: Rgb = { 1, 1, 1 }
local BLACK: Rgb = { 0, 0, 0 }

local smooth = MeshKit.smooth

local function mix(a: Rgb, b: Rgb, t: number): Rgb
	return { a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, a[3] + (b[3] - a[3]) * t }
end

-- How far out and how high its skin is, `v` of the way from the top to the rim.
local function profile(v: number): (number, number)
	local a = v * math.pi / 2
	return math.sin(a) ^ 0.86 + 0.07 * smooth(0.82, 1, v), math.cos(a) ^ 0.9
end

-- How deep the frill hangs at angle `a`: 0 between two scallops, 1 in the middle of one.
local function scallop(b: Bell, a: number): number
	return math.abs(math.sin(b.frills * a / 2)) ^ 0.7
end

-- Adds it to `mesh`, `z` studs across the ride, in shades of `c`.
function BellMesh.draw(mesh: MeshKit.Mesh, b: Bell, z: number, c: Rgb)
	local around = b.frills * PER_FRILL
	local ct, st = math.cos(b.tilt), math.sin(b.tilt)
	local rings: { { number } } = {}
	local paints: { { v: number, a: number, under: boolean } } = {}
	local function ring(v: number, out: number, up: number, hang: number, under: boolean)
		local one: { number } = {}
		for k = 0, around - 1 do
			local a = k / around * TAU
			local s = scallop(b, a)
			local r = out * (1 + 0.035 * hang * s)
			local x, y = b.long * r * math.cos(a), b.tall * up - 0.13 * hang * s
			table.insert(one, b.x + x * ct + y * st)
			table.insert(one, b.y - x * st + y * ct)
			table.insert(one, z + b.wide * r * math.sin(a))
			table.insert(paints, { v = v, a = a, under = under })
		end
		table.insert(rings, one)
	end
	for i = 0, ROWS do
		local v = math.max(0.012, i / ROWS)
		local out, up = profile(v)
		ring(v, out, up, smooth(FLARE_FROM, 1, v), false)
	end
	for _, p in { { 1.03, -0.015, 1 }, { 0.96, 0.04, 0.8 }, { 0.8, 0.16, 0.3 }, { 0.5, 0.24, 0 }, { 0.02, 0.27, 0 } } do
		ring(1, p[1], p[2], p[3], true)
	end

	-- `skin` asks for the paint at a place, so look it up by which point is there.
	local where: { [string]: { v: number, a: number, under: boolean } } = {}
	local n = 0
	for _, one in rings do
		for k = 1, #one, 3 do
			n += 1
			where[string.format("%.4f %.4f %.4f", one[k], one[k + 1], one[k + 2])] = paints[n]
		end
	end
	local deep, hot = mix(c, BLACK, 0.5), mix(c, WHITE, 0.6)
	MeshKit.skin(mesh, rings, {
		c = c,
		finish = "matte", -- it has a light of its own, no reflections
		soft = true,
		tint = function(x, y, pz)
			local at = where[string.format("%.4f %.4f %.4f", x, y, pz)]
			if not at then
				return c, nil
			elseif at.under then
				return deep, nil
			end
			local v = at.v
			if v > 0.965 then
				return hot, "lamp"
			end
			-- Lit from within: deep on its shoulders, brighter towards the rim.
			local paint = mix(mix(c, deep, smooth(0.1, 0.5, v)), mix(c, WHITE, 0.12), smooth(0.55, 0.96, v))
			-- Ribs down to the dips between the scallops.
			local rib = (1 - scallop(b, at.a)) ^ 1.5 * smooth(0.3, 0.7, v)
			paint = mix(paint, hot, 0.6 * rib)
			-- Four rings of light in its crown, like a moon jelly's.
			local px, pz2 = v * math.cos(at.a), v * math.sin(at.a)
			local near = math.huge
			for i = 0, 3 do
				local q = (i + 0.5) / 4 * TAU
				near = math.min(near, math.abs(math.sqrt((px - 0.36 * math.cos(q)) ^ 2 + (pz2 - 0.36 * math.sin(q)) ^ 2) - 0.19))
			end
			return mix(paint, hot, 0.95 * smooth(0.085, 0.015, near)), nil
		end,
	})
end

return BellMesh
