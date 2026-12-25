--!strict
-- Rothoof's phase spirit: a dead reindeer that claws its way up out of the ground behind the
-- car and gallops with it. Bare ribs with a sick light beating behind them, rotten hide in
-- tatters, a jaw hanging loose, one antler snapped and a string of Christmas lights caught in
-- the other. Its red nose lights the way through the fog. On the way out it drops its head,
-- charges, and falls to bones.
-- Pure maths, run by shared/PhaseSpirit.

local Kit = require("./SpiritKit")

type Line = Kit.Line
type State = Kit.State
type Stroke = Kit.Stroke
type Tint = Kit.Tint

local curve, rimOf, smooth, place, draw = Kit.curve, Kit.rimOf, Kit.smooth, Kit.place, Kit.draw

local ReindeerSpirit = {}

local SIZE = 1.02
local GROUND = -0.7
local Z = Kit.BACK_Z
local GAIT = 15 -- radians of its gallop a second

-- Everything is in studs with its feet on y = 0, x forward, before SIZE.
local WITHERS_X, WITHERS_Y = 2.0, 7.0
local CHEST_X, CHEST_Y = 3.5, 4.7
local POLL_X, POLL_Y = 6.1, 9.4 -- where the skull sits on the neck

local function piece(list: { Line }, l: Line)
	table.insert(list, l)
end

local BODY: { Line } = {}
do
	local b = BODY
	curve(b, { 2.0, 7.0, 0.4, 6.7, -1.8, 6.35, -4.2, 6.6, -6.0, 6.3, -7.0, 5.2 }, 2, 0.2, 0.95, "line") -- back and rump
	curve(b, { 3.5, 4.7, 2.7, 3.5, 1.2, 3.05 }, 2, 0.18, 0.9, "line") -- chest
	curve(b, { -3.0, 4.5, -4.3, 4.3, -5.2, 4.0 }, 2, 0.15, 0.8, "line") -- what's left of the belly
	curve(b, { -7.0, 5.2, -7.8, 5.6, -8.3, 6.4 }, 2, 0.16, 0.85, "bone") -- tail
	-- Spine: a row of knuckles along the back.
	for i = 0, 7 do
		local x = 1.3 - i * 0.95
		piece(b, { ax = x, ay = 6.72 - 0.1 * i % 0.3, bx = x - 0.5, by = 7.35 - 0.1 * i % 0.3, w = 0.17, a = 0.9, tint = "bone", detail = i % 2 == 1, jaw = false })
	end
end

-- Ribs, each a line of its own so that they can come apart.
local RIBS = 6
local RIB: { { Line } } = {}
for i = 1, RIBS do
	local x, list = 2.35 - i * 0.86, {}
	local low = 3.05 + 0.22 * i
	curve(list, { x + 0.35, 6.45, x - 0.35, 5.6, x - 0.3, 4.3, x + 0.4, low }, 1, 0.3, 0.95, "bone")
	RIB[i] = list
end

local HEAD: { Line } = {}
do
	local h = HEAD
	curve(h, { -0.4, 0.5, 0.5, 0.9, 1.5, 0.65, 2.6, 0.2, 3.7, 0.0 }, 2, 0.2, 1, "bone") -- brow and snout
	curve(h, { 4.2, -0.75, 3.0, -0.72, 1.9, -0.9, 1.2, -1.3, 0.3, -1.35, -0.5, -0.6, -0.4, 0.5 }, 1, 0.2, 0.95, "bone") -- upper jaw and cheek
	curve(h, { 0.95, 0.15, 1.3, 0.48, 1.75, 0.2, 1.55, -0.25, 1.1, -0.25, 0.95, 0.15 }, 1, 0.13, 0.9, "bone") -- eye socket
	for i, x in { 1.95, 2.35, 2.75, 3.5, 3.85 } do -- some teeth are missing
		piece(h, { ax = x, ay = -0.8, bx = x + 0.03, by = -1.2 - 0.08 * (i % 2), w = 0.17, a = 0.95, tint = "bone", detail = i % 2 == 0, jaw = false })
	end
	curve(h, { 0.3, -1.45, 1.4, -1.75, 2.7, -1.62, 3.8, -1.5 }, 1, 0.18, 0.95, "bone", false, true)
	curve(h, { 3.8, -1.5, 2.6, -2.1, 1.3, -2.2, 0.3, -1.45 }, 1, 0.2, 0.95, "bone", false, true)
	for i, x in { 1.8, 2.5, 3.5 } do
		piece(h, { ax = x, ay = -1.68, bx = x + 0.05, by = -1.3, w = 0.15, a = 0.95, tint = "bone", detail = i == 2, jaw = true })
	end
	curve(h, { -0.4, 0.35, -1.5, 0.55, -2.3, 0.1, -1.3, -0.05, -0.45, -0.1 }, 1, 0.14, 0.85, "line") -- ear
	-- The good antler.
	curve(h, { 0.35, 0.85, -0.8, 2.0, -2.4, 3.1, -3.4, 4.6, -3.2, 6.3, -2.2, 7.4 }, 2, 0.46, 1, "bone")
	curve(h, { -0.1, 1.3, 1.1, 1.9, 2.1, 1.95, 2.8, 2.7 }, 2, 0.3, 1, "bone")
	curve(h, { -1.3, 2.4, -0.7, 3.5, 0.1, 4.0, 0.4, 4.9 }, 2, 0.28, 1, "bone")
	curve(h, { -3.0, 3.8, -4.2, 4.2, -4.9, 5.1 }, 2, 0.24, 0.95, "bone")
	curve(h, { -3.45, 5.0, -2.3, 5.4, -1.5, 6.4 }, 2, 0.26, 1, "bone")
	-- The snapped one, behind it.
	curve(h, { 0.7, 0.85, 0.2, 2.3, -0.5, 3.4, -0.75, 4.3 }, 2, 0.32, 0.75, "line")
	curve(h, { 0.35, 1.9, 1.5, 2.7, 1.9, 3.7 }, 2, 0.22, 0.7, "line", true)
	piece(h, { ax = -0.75, ay = 4.3, bx = -0.2, by = 4.75, w = 0.13, a = 0.75, tint = "line", detail = false, jaw = false })
	piece(h, { ax = -0.7, ay = 4.2, bx = -1.05, by = 4.95, w = 0.13, a = 0.75, tint = "line", detail = false, jaw = false })
end
local HINGE_X, HINGE_Y = 0.35, -1.35
local EYE_X, EYE_Y = 1.32, 0.1
local NOSE_X, NOSE_Y = 4.15, -0.3

-- Upright strips of hide: { x, bottom, top, width }.
local BODY_FILL = {
	{ 2.7, 3.7, 6.7, 1.3 }, { 1.4, 3.1, 6.9, 1.3 }, { 0.1, 3.35, 6.7, 1.3 }, { -1.2, 3.8, 6.45, 1.3 },
	{ -2.5, 4.35, 6.4, 1.3 }, { -3.8, 4.35, 6.55, 1.3 }, { -5.1, 4.05, 6.5, 1.3 }, { -6.35, 4.6, 6.0, 1.2 },
}
local HEAD_FILL = { { -0.05, -1.05, 0.7, 0.75 }, { 0.65, -1.3, 0.88, 0.7 }, { 2.15, -0.85, 0.42, 0.75 }, { 2.85, -0.72, 0.15, 0.75 }, { 3.5, -0.72, 0.03, 0.65 } }
-- The light inside, between the ribs.
local HEART = { { 1.2, 3.9, 5.8, 0.75 }, { 0.45, 3.8, 6.0, 0.75 }, { -0.3, 3.95, 6.05, 0.75 }, { -1.05, 4.2, 5.9, 0.75 }, { -1.8, 4.5, 5.7, 0.75 } }

local BACK_RIM = rimOf({ 6.0, 10.0, 4.9, 9.6, 3.7, 8.6, 2.8, 7.6, 2.0, 7.2, 0.4, 6.9, -1.8, 6.6, -4.2, 6.8, -6.0, 6.5, -7.1, 5.3 }, false)
local HALO = { 0.18, 0.08 }
local BAND = 0.55

local NECK = 5 -- strokes along each edge of the neck
local MANE = 5
local TATTERS = 4
local WIRE = 20
local FOG = 4
local FOG_STROKES = 5
local BEAM = 5

-- Its legs: where each joins on, how far into its stride it is, and whether it's a hind one.
local LEGS = {
	{ x = 2.6, y = 4.6, beat = 0, hind = false, near = true },
	{ x = 2.2, y = 4.7, beat = 0.75, hind = false, near = false },
	{ x = -5.0, y = 4.9, beat = 3.5, hind = true, near = true },
	{ x = -5.4, y = 5.0, beat = 4.25, hind = true, near = false },
}

-- Draws it for this frame. Strokes are made as they're first asked for, and every frame asks
-- for the same ones in the same order.
function ReindeerSpirit.step(s: State)
	local strokes, n = s.strokes, 0
	local function put(tint: Tint, detail: boolean, ax: number, ay: number, bx: number, by: number, z: number, width: number, alpha: number, square: boolean?)
		n += 1
		if not strokes[n] then
			local new: Stroke = { x = 0, y = 0, z = 0, angle = 0, len = 0.1, width = 0.1, alpha = 0, tint = tint, detail = detail }
			strokes[n] = new
		end
		draw(strokes[n], ax, ay, bx, by, z, width, alpha, square)
	end
	local function glow(tint: Tint, detail: boolean, x: number, y: number, z: number, size: number, alpha: number)
		put(tint, detail, x, y, x, y, z, size, alpha, true)
		strokes[n].round = true
	end

	local out = smooth(s.appear)
	local gone = s.leave
	local fade = smooth(s.appear * 1.8) * (1 - smooth((gone - 0.4) / 0.6))
	local charge = smooth(gone * 1.6)
	local apart = smooth((gone - 0.3) / 0.7) -- how far it has fallen to bones
	local solid = math.min(0.4 * s.solid, 0.82)
	local beat = s.time * GAIT
	local pulse = 0.5 + 0.5 * math.sin(s.time * 7)

	-- It comes up out of the ground front first, then rocks with its gallop.
	local surge = -4 * (1 - out) + 10 * charge
	local sink = -9 * (1 - out) - 3 * gone * gone + 0.35 * math.sin(beat + 1)
	local pitch = 0.5 * (1 - out) + 0.06 * math.sin(beat) - 0.1 * charge
	local pc, ps = math.cos(pitch), math.sin(pitch)

	-- The bones are stiff, so they stand in a frame along the path; only what hangs off them bends.
	local ox, oy = place(s, 1 + surge, 0)
	local fx, fy = place(s, 7 + surge, 0)
	local kx, ky = place(s, -7 + surge, 0)
	local dx, dy = fx - kx, fy - ky
	local m = math.max(math.sqrt(dx * dx + dy * dy), 1e-4)
	dx, dy = dx / m, dy / m
	local function stand(x: number, y: number): (number, number)
		return ox + dx * (x - 1) - dy * y * s.side, oy + dy * (x - 1) + dx * y * s.side
	end
	-- A point of the body, rocked about its hips.
	local function at(x: number, y: number): (number, number)
		local rx, ry = x + 5, y - 5
		return stand((-5 + rx * pc - ry * ps) * SIZE, (5 + rx * ps + ry * pc) * SIZE + GROUND + sink)
	end
	-- The same with the wind in it: `loose` is how much it gives.
	local function blown(x: number, y: number, loose: number, seed: number): (number, number)
		return at(x - 0.5 * loose * (1 + charge), y + 0.32 * loose * math.sin(s.time * 11 - loose * 1.7 + seed))
	end
	local function strip(tint: Tint, f: { number }, move: (number, number) -> (number, number), z: number, alpha: number)
		local ax, ay = move(f[1], f[2])
		local bx, by = move(f[1], f[3])
		put(tint, true, ax, ay, bx, by, z, f[4] * SIZE, alpha, true)
	end

	-- Fog along the ground, streaming past in long curls.
	for i = 1, FOG do
		local r1, r2 = (i * 0.61803) % 1, (i * 0.7549) % 1
		local x = 19 - ((r1 + s.time * (0.5 + 0.35 * r2)) % 1) * 42
		local edge = smooth((20 - math.abs(x + 2)) / 8)
		local long = 6 + 4 * r1
		local ax, ay = 0, 0
		for j = 0, FOG_STROKES do
			local u = j / FOG_STROKES
			local bx, by = place(s, x + long * (0.5 - u), 0.1 + 2.2 * r2 + 1.1 * u * r1 + 0.4 * math.sin(s.time * 3 + i * 2 - u * 4))
			if j > 0 then
				local thick = math.sin(math.pi * (j - 0.5) / FOG_STROKES)
				put("mist", true, ax, ay, bx, by, Z - 0.35 - 0.01 * i, 0.08 + 0.42 * thick, fade * edge * 0.34 * thick, true)
			end
			ax, ay = bx, by
		end
	end

	-- Glow along its back.
	for h, strength in HALO do
		local function around(i: number): (number, number)
			local p = BACK_RIM[i]
			local far = 2 * BAND * (h - 0.5) * (0.95 + 0.3 * math.sin(s.time * 6 + p[1] * 0.7))
			return at(p[1] + p[3] * far, p[2] + p[4] * far)
		end
		local ax, ay = around(1)
		for i = 2, #BACK_RIM do
			local bx, by = around(i)
			put("halo", true, ax, ay, bx, by, Z - 0.15, 2 * BAND * SIZE, 1.5 * strength * s.density * fade * (1 - apart), true)
			ax, ay = bx, by
		end
	end

	-- Legs. Far ones first; in the charge they stretch out into a leap.
	for i, leg in LEGS do
		local phi = beat + leg.beat
		local see = fade * (if leg.near then 1 else 0.55)
		local z = Z + (if leg.near then 0.1 else -0.12)
		local detail = not leg.near
		local swing, fold = math.sin(phi), 0.5 + 0.5 * math.cos(phi) -- folded while it comes forward
		local a1, a2, a3
		if leg.hind then
			a1 = -0.3 + 0.55 * swing
			a2 = a1 + 0.3 - 0.95 * (1 - fold) * 0.55
			a3 = a2 - 0.35 - 0.3 * fold
			a1, a2, a3 = a1 + (-0.95 - a1) * charge, a2 + (-1.2 - a2) * charge, a3 + (-1.6 - a3) * charge
		else
			a1 = 0.2 + 0.7 * swing
			a2 = a1 - 0.1 - 1.15 * fold
			a3 = a2 - 0.2 - 0.6 * fold
			a1, a2, a3 = a1 + (1.0 - a1) * charge, a2 + (0.85 - a2) * charge, a3 + (0.5 - a3) * charge
		end
		-- When it falls apart, each leg goes its own way.
		local lx, ly = leg.x + apart * (if leg.hind then -2.5 else 1.5), leg.y - apart * (1.5 + i % 2)
		local l1, l2, l3 = 2.35, 2.05, 0.75
		local ex, ey = lx + l1 * math.sin(a1), ly - l1 * math.cos(a1)
		local wx, wy = ex + l2 * math.sin(a2), ey - l2 * math.cos(a2)
		local hx, hy = wx + l3 * math.sin(a3), wy - l3 * math.cos(a3)
		-- Hide on the thigh, bare bone below.
		local px, py = math.cos(a1), math.sin(a1)
		for side = -1, 1, 2 do
			local ax, ay = at(lx + px * 0.95 * side, ly + py * 0.95 * side + 0.5)
			local mx, my = at((lx + ex) / 2 + px * 0.62 * side, (ly + ey) / 2 + py * 0.62 * side)
			local bx, by = at(ex + px * 0.24 * side, ey + py * 0.24 * side)
			put("line", detail, ax, ay, mx, my, z, 0.2, 0.9 * see)
			put("line", detail, mx, my, bx, by, z, 0.2, 0.9 * see)
		end
		local jx, jy = at(lx, ly)
		local qx, qy = at(ex, ey)
		local rx, ry = at(wx, wy)
		local tx, ty = at(hx, hy)
		put("fill", true, jx, jy, qx, qy, z - 0.04, 1.15 * SIZE, solid * see, true)
		put("bone", false, qx, qy, rx, ry, z + 0.02, 0.34, 0.95 * see)
		if leg.near then -- knuckles
			glow("bone", true, qx, qy, z + 0.03, 0.56, 0.95 * see)
			glow("bone", true, rx, ry, z + 0.03, 0.46, 0.95 * see)
		end
		put("bone", detail, rx, ry, tx, ty, z + 0.02, 0.28, 0.95 * see)
		local cx, cy = at(hx + 0.55 * math.cos(a3), hy + 0.55 * math.sin(a3) - 0.1)
		put("accent", false, tx, ty, cx, cy, z + 0.04, 0.46, see)
		-- Cold fire off the hoof, brightest as it strikes the ground.
		local strike = smooth(-math.cos(phi)) * (1 - charge) + 0.5 * charge
		glow("accent", true, tx, ty, z - 0.05, 1.7 + 0.8 * strike, (0.1 + 0.26 * strike) * see)
		for j = 1, 2 do
			local lick = 0.75 + 0.25 * math.sin(s.time * 21 + j * 2.1 + i)
			local bx, by = at(hx - (0.5 + 0.55 * j) * lick, hy + 0.25 + 0.42 * j * lick)
			put("accent", j > 1 or detail, tx, ty, bx, by, z, 0.3 - 0.05 * j, (0.35 + 0.5 * strike) * see * (1 - 0.2 * j))
		end
	end

	-- Hide, the light behind the ribs, and the ribs.
	for _, f in BODY_FILL do
		strip("fill", f, at, Z - 0.1, solid * fade * (1 - apart))
	end
	for i, f in HEART do
		strip("accent", f, at, Z - 0.05, (0.3 + 0.32 * pulse) * (1 - 0.1 * math.abs(i - 2)) * fade * (1 - 0.6 * apart))
	end
	for _, l in BODY do
		local ax, ay = at(l.ax, l.ay)
		local bx, by = at(l.bx, l.by)
		put(l.tint, l.detail, ax, ay, bx, by, Z, l.w * 1.35, l.a * fade * (1 - 0.7 * apart))
	end
	for i, list in RIB do
		local ox2, oy2 = apart * (i - 3.5) * -0.9, apart * (1.8 * math.sin(i * 2.3))
		for _, l in list do
			local ax, ay = at(l.ax + ox2, l.ay + oy2)
			local bx, by = at(l.bx + ox2, l.by + oy2)
			put(l.tint, l.detail, ax, ay, bx, by, Z + 0.05, l.w * 1.25, l.a * fade)
		end
	end
	-- Rags hanging from the belly.
	for i = 1, TATTERS do
		local x = 2.2 - i * 1.5
		local y, long = 3.1 + 0.28 * i, 0.55 + 0.35 * (i * 0.618 % 1)
		local ax, ay = at(x, y)
		for j = 1, 2 do
			local bx, by = blown(x - 0.25 * j, y - long * j, j, i * 1.9)
			put("line", i % 2 == 0, ax, ay, bx, by, Z + 0.02, 0.34 - 0.12 * j, 0.7 * fade * (1 - apart))
			ax, ay = bx, by
		end
	end

	-- The head swings against the gallop, and goes down for the charge.
	local nod = -0.28 - 0.1 * math.sin(beat - 0.6) + 0.45 * (1 - out) - 0.62 * charge
	local px, py = POLL_X + 0.9 * charge + apart * 1.5, POLL_Y + 0.22 * math.sin(beat - 0.3) - 2.6 * charge
	local hc, hs = math.cos(nod), math.sin(nod)
	local function skull(x: number, y: number): (number, number)
		return at(px + x * hc - y * hs, py + x * hs + y * hc)
	end
	-- The neck between them: hide over the top, a ragged mane below, bones showing through.
	local function bend(x0: number, y0: number, x1: number, y1: number, sag: number, u: number): (number, number)
		local v = math.sin(math.pi * u) * sag
		return x0 + (x1 - x0) * u + 0.6 * v, y0 + (y1 - y0) * u - v
	end
	local nx, ny = px - 0.35 * hc - 0.5 * hs, py - 0.35 * hs + 0.5 * hc -- top of the neck
	local tx, ty = px + 0.2 * hc + 1.3 * hs, py + 0.2 * hs - 1.3 * hc -- throat
	local whole = fade * (1 - apart)
	local ax, ay = at(WITHERS_X, WITHERS_Y)
	local bx, by = at(CHEST_X, CHEST_Y)
	for i = 1, NECK do
		local u = i / NECK
		local cx, cy = at(bend(WITHERS_X, WITHERS_Y, nx, ny, 0.45, u))
		put("line", false, ax, ay, cx, cy, Z, 0.26, 0.95 * whole)
		ax, ay = cx, cy
		cx, cy = at(bend(CHEST_X, CHEST_Y, tx, ty, 0.35, u))
		put("line", false, bx, by, cx, cy, Z, 0.23, 0.9 * whole)
		bx, by = cx, cy
		local v = (i - 0.5) / NECK
		local gx, gy = at(bend(WITHERS_X, WITHERS_Y, nx, ny, 0.45, v))
		local ux, uy = at(bend(CHEST_X, CHEST_Y, tx, ty, 0.35, v))
		put("fill", true, gx, gy, ux, uy, Z - 0.1, 1.12, solid * whole, true)
		put("bone", true, gx * 0.72 + ux * 0.28, gy * 0.72 + uy * 0.28, gx * 0.42 + ux * 0.58, gy * 0.42 + uy * 0.58, Z + 0.03, 0.4, 0.85 * fade)
	end
	for i = 1, MANE do
		local u = (i - 0.5) / MANE
		local x, y = bend(CHEST_X, CHEST_Y, tx, ty, 0.35, u)
		local cx, cy = at(x, y)
		for j = 1, 2 do
			local ex, ey = blown(x - 0.3 * j, y - (0.75 + 0.25 * (i % 2)) * j, j * 0.9, i * 1.3)
			put("line", i % 2 == 0, cx, cy, ex, ey, Z + 0.04, 0.4 - 0.14 * j, 0.8 * whole)
			cx, cy = ex, ey
		end
	end

	local open = 0.2 + 0.09 * math.sin(beat * 0.5) + 0.35 * charge + 0.6 * apart
	local jc, js = math.cos(-open), math.sin(-open)
	local function jaw(x: number, y: number): (number, number)
		local rx, ry = x - HINGE_X, y - HINGE_Y
		return HINGE_X + rx * jc - ry * js, HINGE_Y + rx * js + ry * jc
	end
	for _, f in HEAD_FILL do
		local x0, y0 = skull(f[1], f[2])
		local x1, y1 = skull(f[1], f[3])
		put("fill", true, x0, y0, x1, y1, Z + 0.06, f[4] * SIZE, math.min(solid * 1.4, 0.85) * fade, true)
	end
	for _, l in HEAD do
		local x0, y0, x1, y1 = l.ax, l.ay, l.bx, l.by
		if l.jaw then
			x0, y0 = jaw(x0, y0)
			x1, y1 = jaw(x1, y1)
		end
		x0, y0 = skull(x0, y0)
		x1, y1 = skull(x1, y1)
		put(l.tint, l.detail, x0, y0, x1, y1, Z + (if l.tint == "line" then 0.02 else 0.12), l.w * 1.3, l.a * fade)
	end

	-- The lights: looped from tine to tine, then flying out behind on what's left of the wire.
	local ends = { { 2.8, 2.7 }, { 0.4, 4.9 }, { -1.5, 6.4 }, { -4.9, 5.1 } }
	local wx, wy = skull(ends[1][1], ends[1][2])
	for i = 1, WIRE do
		local cx, cy
		local f = i / 4
		if f <= 3 then
			local k = math.min(math.floor(f), 2)
			local u = f - k
			local p, q = ends[k + 1], ends[k + 2]
			cx, cy = skull(p[1] + (q[1] - p[1]) * u, p[2] + (q[2] - p[2]) * u - 0.75 * math.sin(math.pi * u) * (1 + 0.25 * math.sin(beat + k)))
		else
			local u = (i - 12) / (WIRE - 12)
			local x, y = px + ends[4][1] * hc - ends[4][2] * hs, py + ends[4][1] * hs + ends[4][2] * hc
			cx, cy = at(x - 8.5 * u - 2 * charge * u, y - 0.9 * u + 1.25 * u * math.sin(s.time * 9 - 5.5 * u))
		end
		put("fine", i % 2 == 0, wx, wy, cx, cy, Z + 0.16, 0.1, 0.8 * fade)
		if i % 2 == 0 then
			-- They take turns, like the real thing.
			local tint: Tint = if i % 4 == 0 then "accent" else "ember"
			local lit = 0.35 + 0.65 * smooth(0.5 + 0.9 * math.sin(s.time * 6 + (if i % 4 == 0 then 0 else math.pi)))
			glow(tint, false, cx, cy, Z + 0.2, 0.6, (0.45 + 0.55 * lit) * fade)
			glow(tint, true, cx, cy, Z + 0.17, 1.5, 0.3 * lit * fade)
		end
		wx, wy = cx, cy
	end

	-- The nose, and the light it throws ahead.
	local rx, ry = skull(NOSE_X, NOSE_Y)
	local bright = 0.86 + 0.14 * math.sin(s.time * 13) + 0.2 * charge
	for i = 1, BEAM do
		local u = (i - (BEAM + 1) / 2) / BEAM
		local reach = 9 * (1 - 0.6 * u * u)
		local a = -nod - 0.12 + 0.62 * u -- level, whatever the head does
		local ex, ey = skull(NOSE_X + reach * math.cos(a), NOSE_Y + reach * math.sin(a))
		put("ember", i % 2 == 0, rx, ry, ex, ey, Z - 0.2, 1.2, 0.12 * (1 - 1.4 * math.abs(u)) * bright * fade * out, true)
	end
	glow("ember", true, rx, ry, Z + 0.13, 4.6 * bright, 0.09 * fade)
	glow("ember", true, rx, ry, Z + 0.15, 3.0 * bright, 0.17 * fade)
	glow("ember", false, rx, ry, Z + 0.17, 2.0 * bright, 0.32 * fade)
	glow("ember", false, rx, ry, Z + 0.2, 1.25, fade)
	local gx, gy = skull(NOSE_X + 0.16, NOSE_Y + 0.2)
	glow("bone", true, gx, gy, Z + 0.22, 0.3, 0.85 * fade)

	s.eyeX, s.eyeY = skull(EYE_X, EYE_Y)
	s.eyeAlpha = smooth(s.appear * 2.4) * (1 - smooth((gone - 0.4) / 0.6))
	glow("accent", false, s.eyeX, s.eyeY, Z + 0.2, 0.62, s.eyeAlpha)
end

-- Its strokes, none of them showing yet.
function ReindeerSpirit.build(s: State)
	for i = 1, Kit.SPINE_POINTS do
		s.spineX[i], s.spineY[i] = Kit.SPINE_AHEAD - i, 0
	end
	ReindeerSpirit.step(s)
	for _, o in s.strokes do
		o.alpha = 0
	end
	s.eyeAlpha = 0
	table.clear(s.spineX)
	table.clear(s.spineY)
end

return ReindeerSpirit
