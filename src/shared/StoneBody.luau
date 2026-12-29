--!strict
-- The smooth version of a ride built of stone (the Temple Colossus): a ruin on wheels.
-- shared/RideMesh paints every other ride like sheet metal, with bends and reflections. This
-- one is masonry instead: blocks with chipped edges and their own shade of stone, laid in
-- courses with open joints, the giant's face that is its nose, gold let into it, light in its
-- cracks and creepers over the top.
-- Pure maths, like the rest; the numbers follow the ride's drawing in shared/Vehicles.

local MeshKit = require("./MeshKit")

type Mesh = MeshKit.Mesh
type Rgb = MeshKit.Rgb
type P = { number }

export type Colors = {
	stone: Rgb,
	gold: Rgb,
	moss: Rgb,
	dark: Rgb,
	screen: Rgb,
	tail: Rgb,
}

local StoneBody = {}

local PI, TAU = math.pi, 2 * math.pi
local MOST = 0.88 -- stone never gets as bright as a lamp
local BEVEL = 0.028
local HALF = 1.06 -- half the width of the walls
local INNER = 0.52 -- and of what stands between the wheels

-- Where a driver sits: how far out the wall of the cabin is.
StoneBody.CABIN = 0.86

local smooth = MeshKit.smooth

local function hash(a: number, b: number, c: number): number
	local v = math.sin(a * 127.1 + b * 311.7 + c * 74.7) * 43758.5453
	return v - math.floor(v)
end

local function mix(a: Rgb, b: Rgb, t: number): Rgb
	return { a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, a[3] + (b[3] - a[3]) * t }
end

-- Blotches a hand or so across, 0..1.
local function blotch(x: number, y: number, z: number): number
	local v = math.sin(3.1 * x + 1.7 * y) * math.sin(2.3 * z + 1.9 * x + 4) + math.sin(5.3 * y - 2.9 * x + 1.3 * z) * 0.6
	return math.clamp(0.5 + v * 0.42, 0, 1)
end

-- Stone facing (nx, ny, nz): flat and dry, lit from above, with moss where rain would stay.
-- Both sides are lit alike, as on other rides.
local function paint(c: Rgb, moss: Rgb, mossy: number, lit: number, x: number, y: number, z: number, nx: number, ny: number, nz: number): Rgb
	local facing = 0.38 * nx + 0.74 * ny + 0.5 * math.abs(nz)
	local k = 0.36 + 0.88 * math.clamp((facing + 0.35) / 1.35, 0, 1) ^ 1.15 + 0.12 * ny
	k *= lit * (0.9 + 0.2 * hash(math.floor(x * 9), math.floor(y * 9), math.floor(z * 9)))
	k *= 1 - 0.3 * smooth(0.2, -0.5, y) -- the road keeps the light from its foot
	local green = mossy * math.clamp(0.25 + 0.95 * ny, 0, 1) * smooth(0.38, 0.72, blotch(x, y, z))
	local s = mix(c, moss, math.min(green, 0.9))
	return { math.min(MOST, s[1] * k), math.min(MOST, s[2] * k), math.min(MOST, s[3] * k) }
end

-- One flat face through three points, seen from the side away from (ox, oy, oz). `lit` = how
-- much light gets to each corner.
type Stone = { c: Rgb, moss: Rgb, mossy: number }
local function tri(mesh: Mesh, s: Stone, a: P, b: P, c: P, la: number, lb: number, lc: number, o: P)
	local ux, uy, uz = b[1] - a[1], b[2] - a[2], b[3] - a[3]
	local vx, vy, vz = c[1] - a[1], c[2] - a[2], c[3] - a[3]
	local nx, ny, nz = uy * vz - uz * vy, uz * vx - ux * vz, ux * vy - uy * vx
	local m = math.sqrt(nx * nx + ny * ny + nz * nz)
	if m < 1e-8 then
		return
	end
	nx, ny, nz = nx / m, ny / m, nz / m
	if nx * (a[1] - o[1]) + ny * (a[2] - o[2]) + nz * (a[3] - o[3]) < 0 then
		b, c, lb, lc = c, b, lc, lb
		nx, ny, nz = -nx, -ny, -nz
	end
	local first = #mesh.pos // 3
	for i, p in { a, b, c } do
		local l = if i == 1 then la elseif i == 2 then lb else lc
		local col = paint(s.c, s.moss, s.mossy, l, p[1], p[2], p[3], nx, ny, nz)
		for k = 1, 3 do
			table.insert(mesh.pos, p[k])
			table.insert(mesh.col, col[k])
		end
		table.insert(mesh.tri, first + i)
	end
end

local function quad(mesh: Mesh, s: Stone, a: P, b: P, c: P, d: P, la: number, lb: number, lc: number, ld: number, o: P)
	tri(mesh, s, a, b, c, la, lb, lc, o)
	tri(mesh, s, a, c, d, la, lc, ld, o)
end

-- The outline {x, y}, ... (anticlockwise, no dents) moved `by` inwards.
local function inset(poly: { P }, by: number): { P }
	local n = #poly
	local out: { P } = {}
	for i = 1, n do
		local a, b, c = poly[(i - 2) % n + 1], poly[i], poly[i % n + 1]
		local ux, uy = b[1] - a[1], b[2] - a[2]
		local vx, vy = c[1] - b[1], c[2] - b[2]
		local u, v = math.max(1e-6, math.sqrt(ux * ux + uy * uy)), math.max(1e-6, math.sqrt(vx * vx + vy * vy))
		local nx, ny = -uy / u - vy / v, ux / u + vx / v
		local k = 2 / math.max(0.6, nx * nx + ny * ny)
		out[i] = { b[1] + nx * k * by, b[2] + ny * k * by }
	end
	return out
end

-- Its corners cut off.
local function chipped(poly: { P }, by: number, seed: number): { P }
	local n = #poly
	local out: { P } = {}
	for i = 1, n do
		local a, b, c = poly[(i - 2) % n + 1], poly[i], poly[i % n + 1]
		for k, q in { a, c } do
			local dx, dy = q[1] - b[1], q[2] - b[2]
			local far = math.max(1e-6, math.sqrt(dx * dx + dy * dy))
			local cut = math.min(by * (0.6 + 1.5 * hash(seed, i, k) ^ 3), far * 0.35)
			table.insert(out, { b[1] + dx / far * cut, b[2] + dy / far * cut })
		end
	end
	return out
end

-- A block of stone with this side outline, from z0 to z1 across.
local function block(mesh: Mesh, s: Stone, outline: { P }, z0: number, z1: number, seed: number, bevel: number?)
	local b = bevel or BEVEL
	local poly = chipped(outline, b * 1.25, seed)
	local rim, flat = inset(poly, b), inset(poly, b + 0.055)
	local n = #poly
	local mx, my = 0, 0
	for _, p in poly do
		mx += p[1] / n
		my += p[2] / n
	end
	local o: P = { mx, my, (z0 + z1) / 2 }
	-- Every block came from another part of the quarry.
	local tone = 0.84 + 0.3 * hash(seed, 3, 1)
	local warm = 0.05 * (hash(seed, 5, 2) - 0.5)
	local own: Stone = { c = { s.c[1] * tone * (1 + warm), s.c[2] * tone, s.c[3] * tone * (1 - warm) }, moss = s.moss, mossy = s.mossy }
	for i = 1, n do
		local j = i % n + 1
		local p, q = poly[i], poly[j]
		-- The joint side: dark near the edge where the next block starts.
		quad(mesh, own, { p[1], p[2], z0 + b }, { q[1], q[2], z0 + b }, { q[1], q[2], z1 - b }, { p[1], p[2], z1 - b }, 0.95, 0.95, 0.95, 0.95, o)
		for _, z in { z0, z1 } do
			local back = if z == z0 then z + b else z - b
			local r, t = rim[i], rim[j]
			quad(mesh, own, { p[1], p[2], back }, { q[1], q[2], back }, { t[1], t[2], z }, { r[1], r[2], z }, 1.02, 1.02, 1.12, 1.12, o)
			local f, g = flat[i], flat[j]
			quad(mesh, own, { r[1], r[2], z }, { t[1], t[2], z }, { g[1], g[2], z }, { f[1], f[2], z }, 0.8, 0.8, 1, 1, o)
			tri(mesh, own, { f[1], f[2], z }, { g[1], g[2], z }, { mx, my, z }, 1, 1, 1.05, o)
		end
	end
end

-- An upright block, a little out of true.
local function brick(mesh: Mesh, s: Stone, x0: number, y0: number, x1: number, y1: number, z0: number, z1: number, seed: number)
	local function off(k: number): number
		return 0.022 * (hash(seed, k, 9) - 0.5)
	end
	local gap = 0.006
	block(mesh, s, {
		{ x0 + gap + off(1), y0 + gap },
		{ x1 - gap + off(2), y0 + gap + off(3) },
		{ x1 - gap + off(4), y1 - gap + off(5) },
		{ x0 + gap + off(6), y1 - gap + off(7) },
	}, z0 + 0.03 * hash(seed, 8, 1), z1 - 0.03 * hash(seed, 8, 2), seed)
end

-- A course of them along the ride; `cuts` are where one ends and the next begins. Two across.
local function course(mesh: Mesh, s: Stone, y0: number, y1: number, half: number, cuts: { number }, seed: number)
	for i = 2, #cuts do
		local split = 0.24 * (hash(seed, i, 4) - 0.5)
		brick(mesh, s, cuts[i - 1], y0, cuts[i], y1, split, half, seed + 7 * i)
		brick(mesh, s, cuts[i - 1], y0, cuts[i], y1, -half, split, seed + 7 * i + 3)
	end
end

-- The giant's head ----------------------------------------------------------------------

local NECK = 1.3 -- where it starts, and where its cheeks begin to come round to the front
local CHEEK = 2.56
local WHEEL_FRONT, WHEEL_TOP = 2.78, 0.7
local HEAD_LOW, HEAD_HIGH = -0.44, 1.3
-- How far forward it reaches at each height: {height, x, ...}: chin, lips, cheeks, brow.
local PROFILE = { -0.44, 3.0, -0.38, 3.14, -0.2, 3.19, -0.12, 3.11, -0.04, 3.15, 0.3, 3.17, 0.55, 3.13, 0.68, 3.05, 0.84, 3.09, 0.93, 3.24, 1.0, 3.22, 1.08, 3.13, 1.3, 3.0 }
local WIDTH = { -0.44, 0.4, -0.3, 0.56, 0, 0.7, 0.35, 0.8, 0.9, 0.86, 1.3, 0.82 }

-- The face at height y, `a` radians round from straight ahead (0) to the side (half a turn's
-- half); `out` studs off its surface.
local function face(a: number, y: number, out: number): P
	local reach, wide = MeshKit.lineAt(PROFILE, y) + out, MeshKit.lineAt(WIDTH, y) + out
	local c, s = math.cos(a), math.sin(a)
	local x = CHEEK + (reach - CHEEK) * math.max(c, 0) ^ 0.72
	local z = wide * math.sign(s) * math.abs(s) ^ 0.86
	local side = math.abs(a)
	-- The nose: a long wedge from the brow down, with wide nostrils.
	local down = math.clamp((0.95 - y) / 0.63, 0, 1)
	local nose = smooth(0.24, 0.36, y) * smooth(1, 0.93, y)
	local broad = 0.13 + 0.17 * down ^ 2
	x += nose * (0.05 + 0.27 * down) * smooth(broad + 0.13, broad - 0.02, side)
	-- Lips: two rolls, with a dark line between them.
	local lip = smooth(0.62, 0.3, side)
	x += lip * 0.13 * math.max(0, 1 - ((y - 0.17) / 0.075) ^ 2)
	x += lip * 0.11 * math.max(0, 1 - ((y - 0.01) / 0.075) ^ 2)
	-- The brow juts out over the sockets.
	local e = ((side - 0.88) / 0.56) ^ 2 + ((y - 0.7) / 0.17) ^ 2
	local socket = 0.13 * smooth(1.25, 0.55, e)
	x -= socket * math.max(c, 0)
	z -= socket * s
	-- A groove from the nose to the corner of the mouth, and under the cheekbone.
	local fold = math.exp(-((side - 0.5 - 0.5 * (0.35 - y)) / 0.06) ^ 2) * smooth(-0.1, 0.05, y) * smooth(0.45, 0.3, y)
	x -= 0.045 * fold
	if y < WHEEL_TOP and x < WHEEL_FRONT then
		z = math.sign(z) * math.min(math.abs(z), INNER) -- room for the wheel
	end
	return { x, y, z }
end

local function head(mesh: Mesh, s: Stone, gold: Rgb)
	local rows, cols = 58, 60
	local rings: { { P } } = {}
	for j = 0, rows do
		local y = HEAD_LOW + (HEAD_HIGH - HEAD_LOW) * j / rows
		local ring: { P } = {}
		local back = face(PI / 2, y, 0)
		table.insert(ring, { NECK, y, -back[3] })
		for i = 0, cols do
			table.insert(ring, face(-PI / 2 + PI * i / cols, y, 0))
		end
		table.insert(ring, { NECK, y, back[3] })
		rings[j] = ring
	end
	-- Hollows are dark: how far a point lies behind the ones a little up, down and round.
	local function lit(j: number, i: number): number
		local p = rings[j][i]
		local a, b = rings[math.max(0, j - 3)][i], rings[math.min(rows, j + 3)][i]
		local c, d = rings[j][math.max(2, i - 3)], rings[j][math.min(cols + 2, i + 3)]
		local deep = (a[1] + b[1] + c[1] + d[1]) / 4 - p[1]
		return math.clamp(1.06 - 6 * deep, 0.42, 1.3)
	end
	local first, across = #mesh.pos // 3, cols + 3
	for j = 0, rows do
		for i = 1, across do
			local p = rings[j][i]
			local u, v = rings[j][math.max(1, i - 1)], rings[j][math.min(across, i + 1)]
			local a, b = rings[math.max(0, j - 1)][i], rings[math.min(rows, j + 1)][i]
			local ux, uy, uz = b[1] - a[1], b[2] - a[2], b[3] - a[3]
			local vx, vy, vz = v[1] - u[1], v[2] - u[2], v[3] - u[3]
			local nx, ny, nz = uy * vz - uz * vy, uz * vx - ux * vz, ux * vy - uy * vx
			local m = math.max(1e-9, math.sqrt(nx * nx + ny * ny + nz * nz))
			local c = paint(s.c, s.moss, s.mossy, lit(j, i), p[1], p[2], p[3], nx / m, ny / m, nz / m)
			for k = 1, 3 do
				table.insert(mesh.pos, p[k])
				table.insert(mesh.col, c[k])
			end
			if j > 0 and i > 1 then
				local here = first + j * across + i
				local under = here - across
				for _, n in { under - 1, here, under, under - 1, here - 1, here } do
					table.insert(mesh.tri, n)
				end
			end
		end
	end
	for _, j in { 0, rows } do -- lid and floor
		for i = 2, #rings[j] do
			tri(mesh, s, rings[j][i - 1], rings[j][i], { 2.2, rings[j][1][2], 0 }, 0.9, 0.9, 1, { 2.2, 0.4, 0 })
		end
	end

	-- Something laid on the face: `edge` gives its lower and upper side at each angle.
	local function inlay(from: number, to: number, out: number, look: MeshKit.LookOf, edge: (u: number) -> (number, number))
		local pieces = 22
		local slices: { { number } } = {}
		for i = 0, pieces do
			local u = i / pieces
			local a = from + (to - from) * u
			local low, high = edge(u)
			local ring: { number } = {}
			for k, step in { { 0, -0.04 }, { 0, out }, { 0.5, out + 0.012 }, { 1, out }, { 1, -0.04 } } do
				local p = face(a, low + (high - low) * step[1] + k * 1e-5, step[2])
				for n = 1, 3 do
					table.insert(ring, p[n])
				end
			end
			table.insert(slices, ring)
		end
		MeshKit.skin(mesh, slices, look)
	end
	local metal: MeshKit.LookOf = { c = gold, finish = "metal" }
	for side = -1, 1, 2 do
		-- Heavy eyes, wide enough round the side of the face to be seen from there.
		inlay(side * 0.44, side * 1.45, 0.045, { c = mix(gold, { 1, 1, 1 }, 0.35), finish = "lamp" }, function(u)
			local open = 0.1 * math.sin(PI * math.clamp(u, 0.02, 0.98)) ^ 0.7
			return 0.685 - open * 0.7, 0.695 + open
		end)
		-- War paint under them.
		inlay(side * 0.62, side * 1.4, 0.012, metal, function(u)
			return 0.44 - 0.03 * u, 0.475 - 0.02 * u
		end)
	end
	-- A band of gold over the brow.
	inlay(-PI / 2 + 0.02, PI / 2 - 0.02, 0.04, metal, function()
		return 1.06, 1.17
	end)
end

-- A pointed ray out from (x, y), from r0 to r1 at angle `a`.
local function ray(mesh: Mesh, x: number, y: number, a: number, r0: number, r1: number, wide: number, z: number, deep: number, look: MeshKit.LookOf)
	MeshKit.loft(mesh, {
		{ s = r0, low = -wide / 2, high = wide / 2, w = deep / 2 },
		{ s = r1, low = -0.012, high = 0.012, w = deep / 4 },
	}, { x = x, y = y, a = a, z = z }, 0.012, look)
end

---------------------------------------------------------------------------------------

-- Paints the whole body. `wheels` aren't drawn here; there is room left for them.
function StoneBody.paint(mesh: Mesh, glass: Mesh, colors: Colors)
	local stone: Stone = { c = colors.stone, moss = colors.moss, mossy = 1 }
	local bare: Stone = { c = colors.stone, moss = colors.moss, mossy = 0.35 }
	local shade: Stone = { c = mix(colors.stone, colors.dark, 0.55), moss = colors.moss, mossy = 0.3 }
	local metal: MeshKit.LookOf = { c = colors.gold, finish = "metal" }
	local deep: MeshKit.LookOf = { c = mix(colors.gold, { 0, 0, 0 }, 0.55), finish = "metal" }
	local glow: MeshKit.LookOf = { c = mix(colors.gold, { 1, 1, 1 }, 0.25), finish = "lamp" }
	local black: MeshKit.LookOf = { c = colors.dark, finish = "matte" }

	-- What everything stands on, between the wheels.
	block(mesh, shade, { { -2.9, -0.34 }, { 1.5, -0.34 }, { 1.5, 0.76 }, { -2.9, 0.76 } }, -INNER, INNER, 1)

	-- The wall between the wheels, three courses high.
	course(mesh, bare, -0.44, -0.12, HALF + 0.04, { -0.98, -0.34, 0.4, 1.04 }, 11)
	course(mesh, bare, -0.12, 0.34, HALF, { -0.99, -0.62, 0.66, 1.05 }, 23)
	course(mesh, stone, 0.34, 0.76, HALF, { -0.99, -0.5, 0.54, 1.04 }, 37)
	-- The tail, and the lintels over the wheels.
	course(mesh, bare, -0.4, 0.02, HALF - 0.04, { -3.24, -2.84 }, 41)
	course(mesh, bare, 0.02, 0.38, HALF - 0.02, { -3.22, -2.84 }, 43)
	course(mesh, bare, 0.38, 0.76, HALF - 0.04, { -3.2, -2.83 }, 47)
	course(mesh, stone, 0.76, 0.98, HALF + 0.05, { -3.3, -2.5, -1.75, -0.95 }, 53)
	course(mesh, stone, 0.76, 0.9, HALF + 0.05, { -0.95, -0.2, 0.62, 1.3 }, 59)
	course(mesh, stone, 0.7, 0.9, HALF, { 1.3, 2.36 }, 61)

	-- The stepped back, a block of it gone and another about to follow.
	course(mesh, stone, 0.98, 1.2, 0.92, { -2.92, -2.36, -1.62 }, 67)
	course(mesh, stone, 1.2, 1.42, 0.78, { -2.5, -2.02, -1.62 }, 71)
	block(mesh, stone, { { -2.3, 1.44 }, { -1.86, 1.42 }, { -1.84, 1.62 }, { -2.14, 1.66 } }, -0.1, 0.6, 73)
	block(mesh, stone, { { -3.18, 1.0 }, { -2.98, 1.0 }, { -2.94, 1.12 }, { -3.1, 1.17 } }, 0.3, 0.72, 79)
	block(mesh, stone, { { -3.2, 1.0 }, { -2.96, 0.99 }, { -3.0, 1.2 }, { -3.16, 1.12 } }, -0.8, -0.35, 83)
	-- A flight of golden stairs up the middle of it.
	for i = 0, 4 do
		MeshKit.box(mesh, -3.12 + 0.3 * i, 0.93 + 0.12 * i, 0.3, 0.13, 0, -0.05, 0.42, if i % 2 == 0 then metal else deep)
	end

	-- The temple: pillars with golden feet and heads...
	for _, x in { -1.42, -0.62, 0.66 } do
		for side = -1, 1, 2 do
			local z = side * 0.86
			brick(mesh, bare, x - 0.12, 0.9, x + 0.12, 1.5, z - 0.12, z + 0.12, 90 + x * 10 + side)
			MeshKit.box(mesh, x, 0.945, 0.31, 0.07, 0, z, 0.31, metal)
			MeshKit.box(mesh, x, 1.45, 0.33, 0.08, 0, z, 0.33, metal)
			-- A number cut into it: a bar and one to three dots.
			local n = if x < -1 then 1 elseif x < 0 then 2 else 3
			MeshKit.bar(mesh, x - 0.055, 1.06, x + 0.055, 1.06, 0.045, z + side * 0.115, 0.02, true, glow)
			for k = 1, n do
				MeshKit.disc(mesh, x, 1.08 + 0.085 * k, 0.055, z + side * 0.115, 0.02, glow)
			end
		end
	end
	-- ...dark between them...
	MeshKit.box(mesh, -0.4, 1.2, 2.2, 0.6, 0, 0, 0.3, black)
	MeshKit.box(mesh, -1.5, 1.2, 0.16, 0.6, 0, 0, 1.6, black)
	for side = -1, 1, 2 do
		MeshKit.box(glass, -0.38, 1.2, 1.9, 0.56, 0, side * 0.8, 0.02, { c = colors.screen, finish = "gloss" })
	end
	MeshKit.ribbon(mesh, { 0.72, 1.52, 1.02, 0.9 }, 0.02, 0.98, 0, 1.58, 0.03, { c = colors.screen, finish = "gloss" })
	for _, z in { -0.8, 0, 0.8 } do
		MeshKit.bar(mesh, 0.75, 1.5, 1.04, 0.9, 0.06, z, 0.06, true, metal)
	end
	-- ...and a stepped roof, broken off at the back.
	course(mesh, stone, 1.5, 1.67, HALF + 0.02, { -1.3, -0.42, 0.34, 0.98 }, 101)
	block(mesh, stone, { { -1.72, 1.56 }, { -1.32, 1.5 }, { -1.31, 1.67 }, { -1.56, 1.65 } }, 0.18, HALF, 103)
	block(mesh, stone, { { -1.58, 1.5 }, { -1.32, 1.5 }, { -1.31, 1.67 }, { -1.44, 1.67 } }, -HALF, 0.14, 107)
	course(mesh, stone, 1.67, 1.85, 0.84, { -1.02, -0.3, 0.66 }, 109)
	course(mesh, stone, 1.85, 2.02, 0.58, { -0.66, 0.02, 0.36 }, 113)
	block(mesh, stone, { { -1.24, 1.68 }, { -1.04, 1.67 }, { -1.03, 1.83 }, { -1.12, 1.78 } }, -0.6, 0.5, 127)
	for side = -1, 1, 2 do
		MeshKit.bar(mesh, -1.28, 1.585, 0.94, 1.585, 0.05, side * (HALF + 0.015), 0.03, true, metal)
		for i = 0, 6 do
			MeshKit.box(mesh, -1.12 + 0.33 * i, 1.585, 0.11, 0.11, PI / 4, side * (HALF + 0.022), 0.035, metal)
		end
	end
	-- The sun rising over it.
	MeshKit.disc(mesh, -0.15, 2.1, 0.58, 0, 0.16, metal)
	MeshKit.disc(mesh, -0.15, 2.1, 0.44, 0, 0.2, deep)
	MeshKit.disc(mesh, -0.15, 2.1, 0.3, 0, 0.24, glow)
	for i = 0, 8 do
		local a = i / 8 * PI
		ray(mesh, -0.15, 2.1, a, 0.27, if i % 2 == 0 then 0.52 else 0.42, 0.15, 0, 0.12, metal)
	end

	-- The giant and its headdress.
	head(mesh, { c = mix(colors.stone, { 1, 1, 1 }, 0.06), moss = colors.moss, mossy = 0.55 }, colors.gold)
	course(mesh, stone, 0.9, 1.06, 0.98, { 1.24, 2.52 }, 131)
	course(mesh, stone, 1.06, 1.22, 0.95, { 1.3, 2.58 }, 137)
	course(mesh, stone, 1.22, 1.4, 0.8, { 1.42, 2.1, 2.9 }, 139)
	course(mesh, stone, 1.4, 1.56, 0.56, { 1.62, 2.52 }, 149)
	for side = -1, 1, 2 do
		for i, y in { 0.9, 1.06, 1.22 } do
			MeshKit.bar(mesh, 1.3, y, 2.5, y, 0.045, side * (1.0 - 0.02 * i), 0.03, true, metal)
		end
		-- An ear, hung with gold.
		MeshKit.disc(mesh, 2.3, 0.84, 0.4, side * 0.96, 0.2, metal)
		MeshKit.disc(mesh, 2.3, 0.84, 0.27, side * 0.98, 0.22, deep)
		MeshKit.disc(mesh, 2.3, 0.84, 0.14, side * 1.0, 0.22, glow)
	end
	-- The jewel on its brow.
	MeshKit.ball(mesh, 3.09, 1.16, 0, 0.09, 0.17, 0.17, metal, 18)
	MeshKit.ball(mesh, 3.14, 1.16, 0, 0.09, 0.1, 0.1, glow, 14)

	for side = -1, 1, 2 do
		local wall = side * (HALF + 0.012)
		-- The sun stone in the wall.
		local x, y = 0.02, 0.2
		MeshKit.disc(mesh, x, y, 0.98, wall, 0.05, { c = mix(colors.stone, colors.dark, 0.4), finish = "matte" })
		for i = 0, 11 do
			local a = i / 12 * TAU + PI / 12
			ray(mesh, x, y, a, 0.25, if i % 2 == 0 then 0.47 else 0.38, 0.15, wall + side * 0.02, 0.05, metal)
		end
		MeshKit.disc(mesh, x, y, 0.56, wall + side * 0.02, 0.06, metal)
		MeshKit.disc(mesh, x, y, 0.42, wall + side * 0.03, 0.06, deep)
		MeshKit.disc(mesh, x, y, 0.25, wall + side * 0.05, 0.06, glow)
		-- Cracks, mended with light.
		for _, crack in {
			{ 0.52, 0.32, 0.64, 0.44, 0.7, 0.6, 0.86, 0.7, 0.92, 0.88 },
			{ -0.46, 0.06, -0.6, -0.02, -0.66, -0.2, -0.82, -0.3 },
			{ -0.44, 0.4, -0.58, 0.5, -0.6, 0.64, -0.74, 0.74 },
			{ 0.62, 0.0, 0.76, -0.06, 0.8, -0.22, 0.92, -0.3 },
			{ -3.08, 0.6, -3.0, 0.42, -3.06, 0.2, -2.94, 0.06, -2.96, -0.16 },
			{ -2.86, 0.92, -2.66, 0.86, -2.52, 0.94, -2.34, 0.84, -2.2, 0.88 },
		} do
			for k = 3, #crack, 2 do
				local thin = 0.042 * (1 - 0.6 * k / #crack)
				MeshKit.bar(mesh, crack[k - 2], crack[k - 1], crack[k], crack[k + 1], thin, side * (HALF + if crack[1] < -2 then 0.035 else 0.012), 0.05, false, glow)
			end
		end
		-- Fires at the back.
		MeshKit.box(mesh, -3.22, 0.56, 0.1, 0.17, 0, side * 0.72, 0.36, deep)
		MeshKit.box(mesh, -3.25, 0.56, 0.1, 0.1, 0, side * 0.72, 0.28, { c = colors.tail, finish = "lamp" })

		-- Creepers hang from the roof and the headdress.
		for v, vine in {
			{ -1.1, 1.68, 1.06, 0.62 },
			{ -0.24, 1.68, 1.09, 0.4 },
			{ 0.9, 1.68, 1.08, 0.5 },
			{ -2.62, 0.98, 1.12, 0.36 },
			{ -1.24, 0.98, 1.12, 0.55 },
			{ 1.5, 1.22, 1.0, 0.42 },
		} do
			local joints: { MeshKit.Joint } = {}
			local leafy: MeshKit.LookOf = { c = colors.moss, finish = "cloth" }
			local bright: MeshKit.LookOf = { c = mix(colors.moss, { 1, 1, 0.5 }, 0.22), finish = "cloth" }
			for k = 0, 4 do
				local u = k / 4
				local vx = vine[1] + 0.07 * math.sin(3 * u + v + side)
				local vy = vine[2] + 0.05 * (1 - u) - vine[4] * u
				local vz = side * (vine[3] - 0.14 * (1 - u) ^ 3 + 0.02)
				table.insert(joints, { x = vx, y = vy, z = vz, r = 0.022 * (1 - 0.6 * u), side = 0.022 * (1 - 0.6 * u) })
				if k > 0 then
					for w = -1, 1, 2 do
						local a = -PI / 2 + w * 0.95
						local len = 0.12 * (1.15 - 0.5 * u)
						MeshKit.bar(mesh, vx, vy, vx + len * math.cos(a), vy + len * math.sin(a), 0.07 * (1.1 - 0.4 * u), vz + side * 0.02, 0.03, false, if (k + w) % 3 == 0 then bright else leafy)
					end
				end
			end
			MeshKit.limb(mesh, joints, leafy, 5)
		end
	end
end

return StoneBody
