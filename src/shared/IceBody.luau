--!strict
-- The body of Absolute Zero: a car cut out of one block of ice. Every other ride is rounded and
-- polished (shared/MeshKit); this one is all flat facets, each a single tone with a bright bevel
-- round it, like a cut stone. Ice still grows out of its back, light sits in a crack along its
-- doors, and a frozen heart glows between the crystals.
--
-- shared/RideMesh calls this instead of rounding off the ride's drawing; shared/Vehicles has the
-- blocky version. Pure maths, body space as in shared/Vehicles: x forward, y up, z to the camera.

local MeshKit = require("./MeshKit")

type Mesh = MeshKit.Mesh
type Rgb = MeshKit.Rgb
type P = { number } -- x, y, z

export type Paint = {
	body: Rgb,
	deep: Rgb, -- the ice you look furthest into
	frost: Rgb, -- its palest
	glow: Rgb, -- the light in it
	dark: Rgb,
	glass: Rgb,
}

local IceBody = {}

local TAU = 2 * math.pi
local TOP = 0.9 -- the screen's bloom starts here: only lights are brighter
local KEY = { 0.33, 0.78, 0.53 } -- the main light, as in MeshKit
local BEVEL = 0.012 -- width of the bright edge round a facet, studs

local function mix(a: Rgb, b: Rgb, t: number): Rgb
	return { a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, a[3] + (b[3] - a[3]) * t }
end

local function lerp(a: P, b: P, t: number): P
	return mix(a, b, t)
end

-- The same for both sides of the car and for every recolor.
local function hash(x: number, y: number, z: number): number
	local v = math.sin(x * 12.9898 + y * 78.233 + math.abs(z) * 37.719) * 43758.5453
	return v - math.floor(v)
end

-- Facets ---------------------------------------------------------------------------------

type Brush = {
	mesh: Mesh,
	paint: Paint,
	-- What a facet's edge is painted like: nil for the usual pale bevel.
	edge: Rgb?,
	bevel: number,
	flat: Rgb?, -- one colour, whatever the light
	base: number, -- lifts (or lowers) every tone
	fade: ((p: P) -> number)?, -- 0..1: how far the ice there has run into its deep colour
}

local function emit(m: Mesh, a: P, b: P, c: P, ca: Rgb, cb: Rgb, cc: Rgb)
	local first = #m.pos // 3
	for i, p in { a, b, c } do
		local tone = if i == 1 then ca elseif i == 2 then cb else cc
		for axis = 1, 3 do
			table.insert(m.pos, p[axis])
			table.insert(m.col, math.clamp(tone[axis], 0, 1))
		end
	end
	table.insert(m.tri, first + 1)
	table.insert(m.tri, first + 2)
	table.insert(m.tri, first + 3)
end

-- One facet, facing away from `inside`.
local function facet(b: Brush, p: P, q: P, r: P, inside: P)
	local ux, uy, uz = q[1] - p[1], q[2] - p[2], q[3] - p[3]
	local vx, vy, vz = r[1] - p[1], r[2] - p[2], r[3] - p[3]
	local nx, ny, nz = uy * vz - uz * vy, uz * vx - ux * vz, ux * vy - uy * vx
	local area = math.sqrt(nx * nx + ny * ny + nz * nz)
	if area < 1e-5 then
		return
	end
	nx, ny, nz = nx / area, ny / area, nz / area
	local mx, my, mz = (p[1] + q[1] + r[1]) / 3, (p[2] + q[2] + r[2]) / 3, (p[3] + q[3] + r[3]) / 3
	if nx * (mx - inside[1]) + ny * (my - inside[2]) + nz * (mz - inside[3]) < 0 then
		q, r = r, q
		nx, ny, nz = -nx, -ny, -nz
	end
	local paint = b.paint
	local tones: { Rgb } = {}
	local flat = b.flat
	local roll = hash(mx, my, mz)
	local lit = math.clamp((nx * KEY[1] + ny * KEY[2] + math.abs(nz) * KEY[3] + 0.4) / 1.4, 0, 1)
	for i, at in { p, q, r } do
		if flat then
			tones[i] = flat
			continue
		end
		-- Light runs through it: each corner of a facet is a little different, and now and then
		-- a facet shows the dark inside or flashes white.
		local t = 0.06 + 0.72 * lit * lit + 0.26 * (roll - 0.5) + 0.34 * (hash(at[1] + mx, at[2] + my, at[3] + mz) - 0.5) + b.base
		if roll > 0.86 then
			t += 0.24
		elseif roll < 0.13 then
			t -= 0.2
		end
		t -= 0.16 * MeshKit.smooth(0.15, -0.45, at[2]) -- the road takes the light from below
		t = math.clamp(t, 0, 1)
		local own = paint.body
		local fade = b.fade
		if fade then
			own = mix(own, paint.deep, fade(at))
		end
		local c = if t < 0.5 then mix(mix(paint.deep, { 0, 0, 0 }, 0.25), own, t * 2) else mix(own, paint.frost, (t - 0.5) * 1.8)
		tones[i] = { math.min(TOP, c[1]), math.min(TOP, c[2]), math.min(TOP, c[3]) }
	end
	-- The bevel: a slimmer triangle inside, and a pale band round it.
	local la = math.sqrt((q[1] - r[1]) ^ 2 + (q[2] - r[2]) ^ 2 + (q[3] - r[3]) ^ 2)
	local lb = math.sqrt((p[1] - r[1]) ^ 2 + (p[2] - r[2]) ^ 2 + (p[3] - r[3]) ^ 2)
	local lc = math.sqrt((p[1] - q[1]) ^ 2 + (p[2] - q[2]) ^ 2 + (p[3] - q[3]) ^ 2)
	local around = la + lb + lc
	local radius = area / around -- of the circle that just fits in it
	local shrink = math.min(b.bevel / radius, 0.45)
	if shrink < 0.01 then
		emit(b.mesh, p, q, r, tones[1], tones[2], tones[3])
		return
	end
	local mid: P = { (la * p[1] + lb * q[1] + lc * r[1]) / around, (la * p[2] + lb * q[2] + lc * r[2]) / around, (la * p[3] + lb * q[3] + lc * r[3]) / around }
	local outer, inner = { p, q, r }, { lerp(p, mid, shrink), lerp(q, mid, shrink), lerp(r, mid, shrink) }
	emit(b.mesh, inner[1], inner[2], inner[3], tones[1], tones[2], tones[3])
	for i = 1, 3 do
		local j = i % 3 + 1
		local band = b.edge
		if not band then
			local pale = mix(mix(tones[i], tones[j], 0.5), paint.frost, 0.22 + 0.4 * lit)
			band = { math.min(TOP, pale[1]), math.min(TOP, pale[2]), math.min(TOP, pale[3]) }
		end
		local c = band :: Rgb
		emit(b.mesh, outer[i], outer[j], inner[j], c, c, c)
		emit(b.mesh, outer[i], inner[j], inner[i], c, c, c)
	end
end

local function brush(mesh: Mesh, paint: Paint, base: number?): Brush
	return { mesh = mesh, paint = paint, edge = nil, bevel = BEVEL, flat = nil, base = base or 0, fade = nil }
end

local function flipped(p: P): P
	return { p[1], p[2], -p[3] }
end

-- A crystal: six sides of uneven width, from `foot` to `tip`, with a long point on it.
-- `turn` rolls it round its own axis, `slant` puts its point off to one side.
local function crystal(b: Brush, foot: P, tip: P, r: number, turn: number, slant: number?)
	local ax, ay, az = tip[1] - foot[1], tip[2] - foot[2], tip[3] - foot[3]
	local len = math.sqrt(ax * ax + ay * ay + az * az)
	ax, ay, az = ax / len, ay / len, az / len
	-- Two directions square to it.
	local ux, uy, uz = -ay, ax, 0
	local m = math.max(1e-4, math.sqrt(ux * ux + uy * uy))
	ux, uy = ux / m, uy / m
	local wx, wy, wz = ay * uz - az * uy, az * ux - ax * uz, ax * uy - ay * ux
	local function ring(at: number, wide: number, lean: number): { P }
		local list: { P } = {}
		for i = 0, 5 do
			local a = turn + (i + (if i % 2 == 0 then 0.14 else -0.14)) / 6 * TAU
			local c, s = math.cos(a) * r * wide, math.sin(a) * r * wide
			local far = at * len + lean * r * math.cos(a - turn)
			table.insert(list, { foot[1] + ax * far + ux * c + wx * s, foot[2] + ay * far + uy * c + wy * s, foot[3] + az * far + uz * c + wz * s })
		end
		return list
	end
	local low, high = ring(0, 0.72, 0), ring(0.7, 1, slant or 0.5)
	local inside: P = lerp(foot, tip, 0.45)
	for i = 1, 6 do
		local j = i % 6 + 1
		facet(b, low[i], low[j], high[j], inside)
		facet(b, low[i], high[j], high[i], inside)
		facet(b, high[i], high[j], tip, inside)
	end
end

-- The car ----------------------------------------------------------------------------------

-- Its edges, as rows of points from the tail to the nose: {x, y, z} for the near side, mirrored
-- for the far one. Rows are staggered, so the facets between them come out as rhombs and kites.
local SILL: { P } = { { -2.95, -0.12, 0.72 }, { -2.55, -0.4, 0.84 }, { -1.2, -0.43, 0.84 }, { -0.1, -0.45, 0.8 }, { 1.1, -0.43, 0.84 }, { 2.45, -0.42, 0.86 }, { 3.05, -0.36, 0.62 }, { 3.5, -0.3, 0 } }
local WAIST: { P } = { { -3.12, 0.22, 0.8 }, { -2.7, 0.06, 0.98 }, { -0.95, -0.02, 0.86 }, { 0.2, 0.1, 0.84 }, { 1.15, 0, 0.88 }, { 2.55, -0.08, 0.98 }, { 3.15, -0.16, 0.72 }, { 3.62, -0.2, 0 } }
local SHOULDER: { P } = { { -3.05, 0.66, 0.78 }, { -2.3, 0.72, 1.08 }, { -1.15, 0.6, 1.08 }, { -0.2, 0.5, 0.99 }, { 0.75, 0.54, 1 }, { 1.95, 0.56, 1.1 }, { 2.9, 0.22, 0.82 }, { 3.56, -0.1, 0 } }
local BELT: { P } = { { -2.85, 0.84, 0.5 }, { -2, 1, 0.8 }, { -1.35, 0.92, 0.86 }, { -0.35, 0.84, 0.86 }, { 0.6, 0.8, 0.84 }, { 1.6, 0.82, 0.76 }, { 2.5, 0.58, 0.58 }, { 3.3, 0.06, 0 } }
local ROOF: { P } = { { -2.8, 0.88, 0 }, { -2.05, 1.16, 0.4 }, { -1.05, 1.42, 0.54 }, { -0.35, 1.5, 0.56 }, { 0.12, 1.4, 0.54 }, { 1.35, 0.94, 0.42 }, { 2.25, 0.74, 0.26 }, { 3.2, 0.1, 0 } }
local SPINE: { P } = { { -2.8, 0.88, 0 }, { -2.1, 1.2, 0 }, { -1.1, 1.5, 0 }, { -0.3, 1.6, 0 }, { 0.2, 1.48, 0 }, { 1.2, 0.98, 0 }, { 2.35, 0.78, 0 }, { 3.2, 0.1, 0 } }

local ROWS = { SILL, WAIST, SHOULDER, BELT, ROOF, SPINE }
local WINDOWS = { [3] = true, [4] = true, [5] = true } -- between belt and roof, these are glass
local SCREEN = 5 -- between roof and spine, this one is the windscreen
local HEART: P = { -1.98, 1.2, 0 }

type Spike = { foot: P, tip: P, r: number, turn: number }
-- What grows out of its back: {foot, tip, how thick, how it is rolled}.
local CRYSTALS: { Spike } = {
	{ foot = { -1.55, 0.95, 0.1 }, tip = { -3.35, 2.75, 0.12 }, r = 0.33, turn = 0.2 },
	{ foot = { -1.25, 1.1, -0.18 }, tip = { -2.3, 2.42, -0.34 }, r = 0.23, turn = 0.9 },
	{ foot = { -1.95, 0.85, 0.42 }, tip = { -3.6, 2.02, 0.72 }, r = 0.25, turn = 0.5 },
	{ foot = { -1.95, 0.85, -0.42 }, tip = { -3.75, 1.86, -0.78 }, r = 0.26, turn = 1.3 },
	{ foot = { -1.45, 0.95, 0.5 }, tip = { -2.35, 1.95, 0.86 }, r = 0.17, turn = 0.1 },
	{ foot = { -1.5, 0.95, -0.5 }, tip = { -2.5, 1.85, -0.9 }, r = 0.17, turn = 0.7 },
	{ foot = { -2.35, 0.7, 0.2 }, tip = { -3.85, 1.38, 0.3 }, r = 0.2, turn = 0.4 },
	{ foot = { -2.35, 0.7, -0.25 }, tip = { -3.8, 1.3, -0.3 }, r = 0.18, turn = 1 },
	{ foot = { -0.95, 1.3, 0.06 }, tip = { -1.6, 2.02, 0.1 }, r = 0.14, turn = 0.6 },
}
-- Smaller ones on both sides: on the arches, the sills and the nose.
local SPLINTERS: { Spike } = {
	{ foot = { -2.3, 0.72, 0.98 }, tip = { -3.02, 1.24, 1.12 }, r = 0.13, turn = 0.3 },
	{ foot = { -2.62, 0.5, 1 }, tip = { -3.35, 0.78, 1.12 }, r = 0.12, turn = 0.8 },
	{ foot = { 1.6, 0.66, 1.02 }, tip = { 0.86, 1.02, 1.12 }, r = 0.1, turn = 0.5 },
	{ foot = { -0.7, -0.22, 0.76 }, tip = { -0.98, -0.62, 0.9 }, r = 0.09, turn = 0.4 },
	{ foot = { -0.2, -0.2, 0.74 }, tip = { -0.45, -0.72, 0.87 }, r = 0.1, turn = 0.9 },
	{ foot = { 0.34, -0.22, 0.75 }, tip = { 0.14, -0.6, 0.88 }, r = 0.085, turn = 0.2 },
	{ foot = { 0.8, -0.2, 0.77 }, tip = { 0.57, -0.68, 0.9 }, r = 0.09, turn = 0.6 },
	{ foot = { 2.7, -0.3, 0.55 }, tip = { 3.55, -0.42, 0.72 }, r = 0.12, turn = 0.3 },
	{ foot = { 2.8, -0.3, 0.2 }, tip = { 3.9, -0.4, 0.26 }, r = 0.13, turn = 0.7 },
}

-- How far out its side is at (x, y): where the driver has to stay inside.
function IceBody.side(x: number, y: number): number
	local function on(row: { P }): (number, number)
		for i = 2, #row do
			if x <= row[i][1] or i == #row then
				local t = math.clamp((x - row[i - 1][1]) / (row[i][1] - row[i - 1][1]), 0, 1)
				local p = lerp(row[i - 1], row[i], t)
				return p[2], p[3]
			end
		end
		return 0, 0
	end
	local wasY, wasZ = on(ROWS[1])
	for k = 2, #ROWS do
		local rowY, rowZ = on(ROWS[k])
		if y <= rowY then
			return wasZ + (rowZ - wasZ) * math.clamp((y - wasY) / math.max(1e-3, rowY - wasY), 0, 1)
		end
		wasY, wasZ = rowY, rowZ
	end
	return wasZ
end

-- Paints the whole body into `mesh`, its windows and clearest ice into `glass`.
-- `wheels` = {x, y, r, x, y, r, ...}; `track` = how far apart the outsides of its tyres are.
function IceBody.paint(mesh: Mesh, glass: Mesh, paint: Paint, wheels: { number }, track: number)
	local ice = brush(mesh, paint)
	ice.fade = function(p: P)
		return 0.85 * MeshKit.smooth(0.2, -3, p[1] + 0.5 * p[2])
	end
	local pane = brush(glass, paint, 0.15)
	pane.edge = paint.frost
	local lamp = brush(mesh, paint)
	lamp.edge, lamp.bevel = mix(paint.glow, paint.frost, 0.7), 0.03
	lamp.flat = paint.glow
	local black = brush(mesh, paint)
	black.flat, black.bevel = mix(paint.dark, paint.deep, 0.25), 0

	for _, side in { 1, -1 } do
		local function at(p: P): P
			return if side == 1 then p else flipped(p)
		end
		for k = 1, #ROWS - 1 do
			local low, high = ROWS[k], ROWS[k + 1]
			for i = 1, #low - 1 do
				local a, b, c, d = low[i], low[i + 1], high[i + 1], high[i]
				local inside: P = { (a[1] + c[1]) / 2, 0.2, 0 }
				local use = ice
				if k == 4 and WINDOWS[i] then
					use = pane
				elseif k == 5 and i == SCREEN then
					use = brush(mesh, paint, -0.12)
					use.paint = table.clone(paint)
					use.paint.body = mix(paint.dark, paint.glass, 0.6)
					use.paint.deep = paint.dark
				end
				a, b, c, d = at(a), at(b), at(c), at(d)
				if (i + k) % 2 == 0 then
					facet(use, a, b, c, inside)
					facet(use, a, c, d, inside)
				else
					facet(use, a, b, d, inside)
					facet(use, b, c, d, inside)
				end
			end
		end
		-- Underneath, and the flat cut at the back with a light in it.
		for i = 1, #SILL - 1 do
			local a, b = at(SILL[i]), at(SILL[i + 1])
			facet(black, a, b, { b[1], b[2], 0 }, { a[1], 1, 0 })
			facet(black, a, { b[1], b[2], 0 }, { a[1], a[2], 0 }, { a[1], 1, 0 })
		end
		local back: P = { -2.92, 0.36, 0 }
		local rear = { at(SILL[1]), at(WAIST[1]), at(SHOULDER[1]), at(BELT[1]), SPINE[1] }
		for i = 1, #rear - 1 do
			facet(ice, rear[i], rear[i + 1], back, { -2, 0.3, 0 })
		end
		facet(ice, { rear[1][1], rear[1][2], 0 }, rear[1], back, { -2, 0.3, 0 })
		facet(lamp, at({ -3.16, 0.56, 0.72 }), at({ -3.1, 0.36, 0.74 }), at({ -3.0, 0.5, 0.12 }), { -2, 0.4, 0 })

		-- Headlights: long slivers of light in a dark cut, and one below them.
		local out: P = { 2, 0, 0 }
		facet(black, at({ 2.42, 0.63, 0.72 }), at({ 3.02, 0.26, 0.76 }), at({ 3.36, 0.06, 0.24 }), out)
		facet(black, at({ 2.42, 0.63, 0.72 }), at({ 3.36, 0.06, 0.24 }), at({ 2.72, 0.54, 0.44 }), out)
		facet(lamp, at({ 2.56, 0.6, 0.73 }), at({ 3.02, 0.32, 0.74 }), at({ 3.34, 0.12, 0.3 }), out)

		-- The crack along its doors, with light in it: a jagged line that narrows both ways.
		local crack = { { -1.02, 0.44, 0.03 }, { -0.62, 0.2, 0.07 }, { -0.34, 0.34, 0.05 }, { 0.05, 0.02, 0.085 }, { 0.32, 0.2, 0.05 }, { 0.72, 0.04, 0.06 }, { 1.04, 0.3, 0.02 } }
		for i = 1, #crack - 1 do
			local p, q = crack[i], crack[i + 1]
			local zp, zq = IceBody.side(p[1], p[2]) + 0.03, IceBody.side(q[1], q[2]) + 0.03
			local a, b = at({ p[1], p[2] - p[3], zp }), at({ q[1], q[2] - q[3], zq })
			local c, d = at({ q[1], q[2] + q[3], zq }), at({ p[1], p[2] + p[3], zp })
			local mid: P = { p[1], p[2], 0 }
			facet(lamp, a, b, c, mid)
			facet(lamp, a, c, d, mid)
		end

		-- A mirror: one splinter.
		crystal(ice, at({ 0.86, 0.78, 0.72 }), at({ 0.52, 1.0, 1.24 }), 0.1, 0.3)

		for _, s in SPLINTERS do
			crystal(ice, at(s.foot), at(s.tip), s.r, s.turn)
		end

		-- Dark inside, seen through the windows.
		local hall = { { -1.5, 0.7 }, { 1.4, 0.7 }, { 0.3, 1.4 }, { -1.05, 1.42 } }
		local function wall(p: { number }): P
			return { p[1], p[2], 0.09 * side }
		end
		facet(black, wall(hall[1]), wall(hall[2]), wall(hall[3]), { 0, 1, 0 })
		facet(black, wall(hall[1]), wall(hall[3]), wall(hall[4]), { 0, 1, 0 })
	end

	-- The heart, and what grows round it.
	local bright = brush(mesh, paint)
	bright.flat, bright.edge, bright.bevel = paint.glow, mix(paint.glow, { 1, 1, 1 }, 0.75), 0.03
	crystal(bright, { HEART[1] + 0.3, HEART[2] - 0.3, 0.34 }, { HEART[1] - 0.5, HEART[2] + 0.62, 0.4 }, 0.12, 0.3)
	crystal(bright, { HEART[1] + 0.2, HEART[2] - 0.3, -0.3 }, { HEART[1] - 0.42, HEART[2] + 0.75, -0.42 }, 0.11, 0.7)
	for i, s in CRYSTALS do
		local own = brush(mesh, paint, 0.06)
		local far = math.sqrt((s.tip[1] - s.foot[1]) ^ 2 + (s.tip[2] - s.foot[2]) ^ 2)
		-- Deep and lit from within at the foot, pale at the point.
		own.fade = function(p: P)
			local d = math.sqrt((p[1] - s.foot[1]) ^ 2 + (p[2] - s.foot[2]) ^ 2) / far
			return 1 - MeshKit.smooth(0.05, 0.85, d)
		end
		crystal(own, s.foot, s.tip, s.r, s.turn)
		if i <= 4 then
			-- Clear ice still forming round the big ones.
			local clear = brush(glass, paint, 0.2)
			clear.bevel = 0.02
			clear.edge = paint.frost
			crystal(clear, lerp(s.foot, s.tip, 0.05), lerp(s.foot, s.tip, 0.8), s.r * 1.5, s.turn + 0.5, 1)
		end
	end

	-- Arches: a fan of blocks round each wheel, none quite like the next.
	local outer, inner = track / 2 + 0.02, 0.5
	for w = 1, #wheels, 3 do
		local x, y, r = wheels[w], wheels[w + 1], wheels[w + 2]
		for _, side in { 1, -1 } do
			local dark = 12
			for i = 1, dark do -- the hollow behind the tyre
				local a, b = (i - 1) / dark * TAU / 2, i / dark * TAU / 2
				local far, z = r + 0.09, side * 1.13
				facet(black, { x, y, z }, { x + far * math.cos(a), y + far * math.sin(a), z }, { x + far * math.cos(b), y + far * math.sin(b), z }, { x, y, 0 })
			end
			local blocks = 5
			for i = 1, blocks do
				local a0, a1 = math.rad(-4 + (i - 1) / blocks * 188), math.rad(-4 + i / blocks * 188)
				local tall = 0.2 + 0.13 * hash(i, w, 3)
				local function p(a: number, far: number, z: number): P
					return { x + far * math.cos(a), y + far * math.sin(a), z * side }
				end
				local n0, n1 = p(a0, r + 0.06, outer), p(a1, r + 0.06, outer)
				local t0, t1 = p(a0, r + tall * 0.9, outer - 0.07), p(a1, r + tall, outer - 0.07)
				local peak = p((a0 + a1) / 2, r + tall + 0.05, outer - 0.03)
				local d0, d1 = p(a0, r + tall * 0.9, inner), p(a1, r + tall, inner)
				local mid = p((a0 + a1) / 2, r + 0.1, 0.8)
				facet(ice, n0, n1, peak, mid)
				facet(ice, n0, peak, t0, mid)
				facet(ice, n1, t1, peak, mid)
				facet(ice, t0, peak, d0, mid)
				facet(ice, peak, d1, d0, mid)
				facet(ice, peak, t1, d1, mid)
				facet(black, n0, n1, p(a1, r + 0.06, inner), p((a0 + a1) / 2, r + 0.5, 0.8))
				facet(black, n0, p(a1, r + 0.06, inner), p(a0, r + 0.06, inner), p((a0 + a1) / 2, r + 0.5, 0.8))
			end
		end
	end
end

return IceBody
