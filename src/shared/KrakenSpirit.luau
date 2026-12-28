--!strict
-- What Kraken turns into while it phases: the beast itself, heaving up out of the deep behind
-- the car. A long, sleek head with rippling fins at its tip and thorns down its back, stripes
-- of light running up it, two burning eyes under a heavy brow, and eight arms that taper into
-- tight curls: some reach out ahead of the car, some stream along behind. When the phase ends the arms lash out ahead and it sinks out of sight.
-- Pure maths, run by shared/PhaseSpirit.

local Kit = require("./SpiritKit")

type State = Kit.State
type Tint = Kit.Tint

local smooth, place = Kit.smooth, Kit.place

local KrakenSpirit = {}

local Z = Kit.BACK_Z
local BUBBLES = 7
local SPRAY = 8
local MIDDLE = -2.6 -- it sits this far behind the ride

-- Arms, back to front: how long each is, how thick, the way it leaves the body (radians, 0 is
-- ahead), how far it turns on the way out and how far its tip winds up, and its depth.
type Arm = { long: number, thick: number, from: number, turn: number, curl: number, z: number, beat: number, far: boolean }
local ARMS: { Arm } = {
	{ long = 27, thick = 1.8, from = 2.75, turn = 0.55, curl = -6.0, z = -0.56, beat = 0.4, far = true },
	{ long = 23, thick = 1.7, from = 0.5, turn = 0.5, curl = 5.6, z = -0.54, beat = 2.3, far = true },
	{ long = 22, thick = 1.6, from = 2.3, turn = 0.35, curl = -5.6, z = -0.52, beat = 4.0, far = true },
	{ long = 24, thick = 1.7, from = -0.25, turn = 0.55, curl = 5.0, z = -0.5, beat = 5.2, far = true },
	{ long = 27, thick = 2.3, from = -2.7, turn = -0.6, curl = -5.4, z = 0.0, beat = 1.2, far = false },
	{ long = 25, thick = 2.4, from = -0.55, turn = 0.95, curl = 5.6, z = 0.05, beat = 3.1, far = false },
	{ long = 17, thick = 1.9, from = -2.35, turn = -1.25, curl = 4.6, z = 0.1, beat = 0.1, far = false },
	{ long = 17, thick = 1.9, from = -0.8, turn = 1.0, curl = 6.0, z = 0.15, beat = 4.7, far = false },
}
local JOINTS = 14
local JOINTS_FAR = 12
local SUCKERS = 8

-- The head, from between the arms to its tip: how far up (0..1), and how far it reaches
-- behind and in front of its middle there.
local LONG = 19
local HEAD = {
	{ 0, 2.3, 2.5 },
	{ 0.08, 3.4, 3.5 },
	{ 0.16, 3.9, 3.9 },
	{ 0.24, 4.1, 4.5 }, -- the brow
	{ 0.32, 4.1, 4.0 },
	{ 0.42, 4.4, 3.8 },
	{ 0.53, 4.4, 3.9 },
	{ 0.64, 4.0, 3.6 },
	{ 0.75, 3.1, 2.8 },
	{ 0.87, 1.8, 1.6 },
	{ 1, 0.04, 0.04 },
}
-- A fin: where along the head each of its ribs grows, how far that reaches, how far it sweeps back.
local FIN = {
	{ 0.99, 0.0, 0.0 },
	{ 0.93, 2.2, 0.0 },
	{ 0.86, 4.1, 0.045 },
	{ 0.79, 5.6, 0.12 },
	{ 0.71, 6.3, 0.23 },
	{ 0.63, 3.3, 0.17 },
	{ 0.55, 0.0, 0.03 },
}
local THORNS = 5
local STRIPES = 5

function KrakenSpirit.colors(body: { number }, accent: { number }): { [Tint]: { number } }
	local function mix(a: { number }, b: { number }, t: number): { number }
		return { a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, a[3] + (b[3] - a[3]) * t }
	end
	local white, black = { 1, 1, 1 }, { 0, 0, 0 }
	-- A black one stays black, with only its edges lit: more would turn it brown.
	local dark = math.max(body[1], body[2], body[3]) < 0.3
	local hide = if dark then mix(body, black, 0.25) else body
	return {
		deep = mix(hide, black, 0.52),
		hide = mix(hide, white, 0.04),
		sheen = if dark then mix(accent, black, 0.12) else mix(mix(hide, white, 0.2), accent, 0.35),
		skinDark = mix(hide, black, 0.28),
		skin = if dark then mix(hide, accent, 0.12) else mix(mix(hide, white, 0.14), accent, 0.12),
		belly = if dark then { accent[1] * 0.55, accent[2] * 0.28, accent[3] * 0.3 } else mix(mix(hide, white, 0.18), accent, 0.1),
		fire = accent,
		fireDark = mix(accent, black, 0.45),
		hot = mix(accent, white, 0.65),
		claw = mix(accent, white, 0.35),
		accent = accent,
		halo = mix(hide, accent, 0.35),
		mist = mix(hide, accent, 0.4),
		mote = mix(accent, white, 0.3),
	}
end

function KrakenSpirit.step(s: State)
	local pen = Kit.pen(s)
	local line, dot, tri = pen.line, pen.dot, pen.tri
	local time = s.time
	local out = smooth(s.appear)
	local shown = smooth(s.appear * 3) * (1 - smooth((s.leave - 0.55) / 0.45))
	local slam = smooth(s.leave * 1.25)
	local surge = 5 * slam
	local stand = Kit.stand(s, 0, 9)

	-- The head: it leans back, bends in the wind and heaves with its breath. `on(u, o)` = `u`
	-- (0..1) of the way up it, `o` studs in front of its middle.
	local breath = 0.5 + 0.5 * math.sin(time * 2.6)
	local rise = 4.6 - 15 * (1 - out) - 10 * s.leave * s.leave + 0.35 * math.sin(time * 2.1)
	local tall = LONG * (0.8 + 0.2 * out)
	local rings = #HEAD
	local hx, hy, ha = table.create(rings, 0), table.create(rings, 0), table.create(rings, 0)
	hx[1], hy[1] = MIDDLE + 0.9 + surge * 0.6, rise - 2.2
	for i, h in HEAD do
		local u = h[1]
		ha[i] = 1.62 + 0.62 * u * u + 0.05 * math.sin(time * 1.7) + 0.26 * u * math.sin(time * 2.3 - 2.4 * u) - 0.35 * slam
		if i > 1 then
			local step = tall * (u - HEAD[i - 1][1])
			hx[i] = hx[i - 1] + math.cos(ha[i]) * step
			hy[i] = hy[i - 1] + math.sin(ha[i]) * step
		end
	end
	local function ringAt(u: number): (number, number)
		local i = 1
		while i < rings - 1 and HEAD[i + 1][1] < u do
			i += 1
		end
		return i, (u - HEAD[i][1]) / (HEAD[i + 1][1] - HEAD[i][1])
	end
	-- How far it reaches there: `side` -1 = behind, 1 = in front.
	local function wide(u: number, side: number): number
		local i, t = ringAt(u)
		local k = if side < 0 then 2 else 3
		return (HEAD[i][k] + (HEAD[i + 1][k] - HEAD[i][k]) * t) * (1 + 0.06 * breath * (1 - u))
	end
	local function on(u: number, o: number): (number, number)
		local i, t = ringAt(u)
		local x, y = hx[i] + (hx[i + 1] - hx[i]) * t, hy[i] + (hy[i + 1] - hy[i]) * t
		local a = ha[i] + (ha[i + 1] - ha[i]) * math.clamp(t, 0, 1)
		return stand(x + math.sin(a) * o, y - math.cos(a) * o)
	end
	local function face(tint: Tint, detail: boolean, z: number, u1: number, o1: number, u2: number, o2: number, u3: number, o3: number, alpha: number?)
		local ax, ay = on(u1, o1)
		local bx, by = on(u2, o2)
		local cx, cy = on(u3, o3)
		tri(tint, detail, ax, ay, bx, by, cx, cy, z, (alpha or 1) * shown)
	end
	local function seam(tint: Tint, detail: boolean, z: number, u1: number, o1: number, u2: number, o2: number, width: number, alpha: number?)
		local ax, ay = on(u1, o1)
		local bx, by = on(u2, o2)
		line(tint, detail, ax, ay, bx, by, z, width, (alpha or 1) * shown)
	end

	local gx, gy = on(0.3, 0)
	for i = 1, 6 do
		dot("halo", true, gx, gy, Z - 0.7 - 0.02 * i, 10 + 2.8 * i + breath, 0.036 * s.density * shown)
	end

	-- Fins at the tip that ripple like a ray's, the far one first.
	for side = -1, 1, 2 do
		local near = side == 1
		local pu, po, qu, qo = 0, 0, 0, 0
		for i, f in FIN do
			local u0, o0 = f[1], side * wide(f[1], side) * 0.8
			local wave = math.sin(time * 5 - 0.9 * i + side)
			local reach = f[2] * (1 + 0.1 * wave)
			local u1, o1 = u0 - f[3] - 0.012 * f[2] / 6 * wave, o0 + side * reach
			-- Folded: every other panel is in shade.
			local tint: Tint = if not near then "deep" elseif i % 2 == 0 then "hide" else "skinDark"
			if i > 1 then
				if i > 2 then
					face(tint, false, Z - 0.42, pu, po, qu, qo, u1, o1)
				end
				if i < #FIN then
					face(tint, false, Z - 0.42, pu, po, u0, o0, u1, o1)
				end
				seam(if near then "sheen" else "fireDark", not near, Z - 0.39, qu, qo, u1, o1, 0.2)
				if i < #FIN then -- the rib that holds it
					seam(if near then "fire" else "fireDark", true, Z - 0.4, u0, o0, u0 + (u1 - u0) * 0.92, o0 + (o1 - o0) * 0.92, 0.13, 0.65)
				end
			end
			pu, po, qu, qo = u0, o0, u1, o1
		end
	end
	-- Thorns down the back of it, hooked towards the tip.
	for i = 1, THORNS do
		local u = 0.1 + 0.088 * i
		local long = 2.5 - 0.22 * i + 0.12 * math.sin(time * 5 - i)
		local w0, w1 = wide(u - 0.04, -1) * 0.95, wide(u + 0.03, -1) * 0.95
		face("fireDark", false, Z - 0.38, u - 0.04, -w0, u + 0.03, -w1, u + 0.085, -w0 - long)
		face("sheen", true, Z - 0.37, u - 0.005, -(w0 + w1) / 2, u + 0.03, -w1, u + 0.085, -w0 - long)
	end
	-- Its body, rounded by going from dark at the back to lit at the front.
	for i = 1, rings - 1 do
		local u0, u1 = HEAD[i][1], HEAD[i + 1][1]
		local b0, b1, f0, f1 = wide(u0, -1), wide(u1, -1), wide(u0, 1), wide(u1, 1)
		local function band(tint: Tint, detail: boolean, z: number, l0: number, r0: number, l1: number, r1: number)
			face(tint, detail, z, u0, l0, u0, r0, u1, l1)
			if i < rings - 1 then
				face(tint, detail, z, u0, r0, u1, r1, u1, l1)
			end
		end
		band("deep", false, Z - 0.36, -b0, f0, -b1, f1)
		band("hide", false, Z - 0.32, -b0 * 0.06, f0 * 0.97, -b1 * 0.06, f1 * 0.97)
		seam("sheen", false, Z - 0.26, u0, f0 * 0.96, u1, f1 * 0.96, 0.34 - 0.18 * u0)
		seam("fireDark", true, Z - 0.26, u0, -b0 * 0.98, u1, -b1 * 0.98, 0.18)
	end
	for i = 1, rings - 2, 2 do -- two more shades, in longer pieces
		local u0, u1 = HEAD[i][1], HEAD[i + 2][1]
		local b0, b1, f0, f1 = wide(u0, -1), wide(u1, -1), wide(u0, 1), wide(u1, 1)
		face("skinDark", true, Z - 0.34, u0, -b0 * 0.52, u0, 0, u1, -b1 * 0.52)
		face("skinDark", true, Z - 0.34, u0, 0, u1, 0, u1, -b1 * 0.52)
		face("skin", true, Z - 0.3, u0, f0 * 0.5, u0, f0 * 0.9, u1, f1 * 0.5)
		face("skin", true, Z - 0.3, u0, f0 * 0.9, u1, f1 * 0.9, u1, f1 * 0.5)
	end
	-- Stripes of light across it, bent like arrowheads, that run up to the tip in waves.
	for i = 1, STRIPES do
		local u = 0.34 + 0.105 * (i - 1)
		local lit = math.max(0, math.sin(time * 5 - 0.95 * i)) ^ 2
		local size = 1 - 0.09 * i
		local b, f = wide(u, -1), wide(u, 1)
		local thick = (0.46 + 0.22 * lit) * size / LONG
		local see = 0.45 + 0.55 * lit
		local mid = f * 0.12
		face("fire", false, Z - 0.24, u + 0.045 + thick, mid, u + 0.045 - thick, mid, u - 0.03, -b * 0.75, see)
		face("fire", false, Z - 0.24, u + 0.045 + thick, mid, u + 0.045 - thick, mid, u - 0.02, f * 0.82, see)
		face("hot", true, Z - 0.22, u + 0.045 + thick * 0.6, mid, u + 0.012, -b * 0.26, u + 0.017, f * 0.42, lit)
	end

	-- Arms: rows of tapering pieces with round joints, lit along the back and with suckers along
	-- the inside of the curl.
	for i, a in ARMS do
		-- They come up one after the other.
		local up = smooth((s.appear * 1.55 - 0.06 * i) / 1.05)
		local far = a.far
		local joints = if far then JOINTS_FAR else JOINTS
		local long = a.long * (0.46 + 0.54 * up)
		local z = Z + a.z
		local x, y = MIDDLE + surge * 0.6 + 1.3 * math.cos(a.from), rise - 1.5 + 0.7 * math.sin(a.from)
		local angle = a.from + 0.1 * math.sin(time * 2.2 + a.beat)
		local xs: { number }, ys: { number }, as: { number } = { x }, { y }, { angle }
		for j = 1, joints do
			local u = (j - 0.5) / joints
			local step = long / joints * (1.62 - 1.24 * u) -- shorter ones where it winds up
			local bend = a.turn * (1 - u) * 2 + a.curl * 3 * u * u * (1 - 0.75 * slam) + 1.5 * math.sin(time * 3.2 + a.beat - u * 4.5) * (0.3 + 0.7 * u)
			angle += bend / joints
			x += math.cos(angle) * step
			y += math.sin(angle) * step
			xs[j + 1], ys[j + 1], as[j + 1] = x, y, angle
		end
		local function thick(j: number): number
			return a.thick * ((1 - (j - 1) / joints) ^ 0.9 * 0.93 + 0.07)
		end
		local inner = if a.curl > 0 then 1 else -1
		-- A point beside joint `j`, `o` of its thickness towards the inside.
		local function beside(j: number, o: number): (number, number)
			local k = math.min(math.floor(j), joints)
			local t = j - k
			-- Halfway between the pieces either side, or the edge would have steps in it.
			local a0, a1 = (as[k] + as[math.min(k + 1, joints + 1)]) / 2, (as[k + 1] + as[math.min(k + 2, joints + 1)]) / 2
			local ang = a0 + (a1 - a0) * t
			local w = thick(j) * o * inner
			return stand(xs[k] + (xs[k + 1] - xs[k]) * t - math.sin(ang) * w, ys[k] + (ys[k + 1] - ys[k]) * t + math.cos(ang) * w)
		end
		local skin: Tint = if far then "deep" else "hide"
		local px, py = beside(1, 0)
		local rx, ry = beside(1, -0.46)
		local sx, sy = beside(1, 0.22)
		if not far then -- a round end, where it leaves the body
			dot(skin, false, px, py, z, thick(1), shown)
		end
		for j = 1, joints do
			local w = thick(j + 1)
			local qx, qy = beside(j + 1, 0)
			-- A little longer than from joint to joint, so no light shows at the outside of a bend.
			local ox, oy = (qx - px) * 0.05, (qy - py) * 0.05
			line(skin, false, px - ox, py - oy, qx + ox, qy + oy, z, (thick(j) + w) / 2, shown, not far)
			if not far then
				dot(skin, true, qx, qy, z, w, shown)
				local tx, ty = beside(j + 1, 0.22)
				line("skinDark", true, sx, sy, tx, ty, z + 0.015, w * 0.52, shown)
				sx, sy = tx, ty
			end
			local ex, ey = beside(j + 1, -0.46)
			line(if far then "fireDark" else "sheen", far, rx, ry, ex, ey, z + 0.03, if far then 0.08 + 0.08 * w else 0.1 + 0.13 * w, shown)
			px, py, rx, ry = qx, qy, ex, ey
		end
		local count = if far then SUCKERS - 2 else SUCKERS
		for k = 1, count do
			local j = 1 + joints * (0.16 + 0.78 * (k - 0.5) / count)
			local cx, cy = beside(j, 0.34)
			local w = thick(j)
			local lit = 0.65 + 0.35 * math.sin(time * 6 - k * 0.9 + a.beat)
			dot(if far then "fireDark" else "fire", far or k % 2 == 0, cx, cy, z + 0.045, 0.52 * w, lit * shown)
			if not far then
				dot("deep", true, cx, cy, z + 0.06, 0.24 * w, shown)
			end
		end
	end

	-- Two slanting eyes, the far one half round the corner, under a brow like a ledge.
	for e = 1, 0, -1 do
		local k = if e == 1 then 0.72 else 1
		local ou, oo = 0.165 + 0.004 * e, 0.35 + 3.05 * e
		local function eye(x: number, y: number): (number, number)
			return on(ou + y * k / LONG, oo + x * k)
		end
		local function part(tint: Tint, detail: boolean, z: number, x1: number, y1: number, x2: number, y2: number, x3: number, y3: number, alpha: number)
			local ax, ay = eye(x1, y1)
			local bx, by = eye(x2, y2)
			local cx, cy = eye(x3, y3)
			tri(tint, detail, ax, ay, bx, by, cx, cy, z, alpha * shown)
		end
		local blaze = 0.92 + 0.08 * math.sin(time * 12)
		local cx, cy = eye(0, -0.15)
		-- The socket, the glow, and the eye itself: a long slit, high at the back.
		part("deep", false, Z - 0.13, -2.3, 1.2, 2.2, -0.5, 0.2, -1.6, 1)
		dot("fire", true, cx, cy, Z - 0.12, 4.4 * k * blaze, 0.16 * shown)
		dot("fire", true, cx, cy, Z - 0.115, 3.0 * k * blaze, 0.18 * shown)
		part("fire", false, Z - 0.1, -1.85, 0.85, 1.85, -0.5, -0.7, -0.75, 1)
		part("fire", false, Z - 0.1, 1.85, -0.5, -0.7, -0.75, 0.6, -1.05, 1)
		part("hot", true, Z - 0.09, -1.2, 0.45, 1.35, -0.48, -0.1, -0.72, 0.95)
		local ax, ay = eye(0.12, 0.2)
		local bx, by = eye(0.02, -0.9)
		line("deep", false, ax, ay, bx, by, Z - 0.08, 0.3 * k, shown)
		-- The brow.
		part("skinDark", false, Z - 0.07, -2.6, 1.25, 2.4, -0.45, 1.9, 0.95, 1)
		part("skinDark", false, Z - 0.07, -2.6, 1.25, 1.9, 0.95, -1.5, 2.0, 1)
		local lx, ly = eye(-2.5, 1.25)
		local nx, ny = eye(2.4, -0.42)
		line("sheen", false, lx, ly, nx, ny, Z - 0.05, 0.22 * k, shown)
		if e == 0 then
			s.eyeX, s.eyeY, s.eyeAlpha = cx, cy, shown
		end
	end

	-- Spray where they break the road, and bubbles rising.
	for i = 1, SPRAY do
		local t = (time * 1.6 + i * 0.37) % 1
		local dir = if i % 2 == 0 then 1 else -1
		local x = -11 + 3.1 * ((i * 3) % SPRAY) + surge + dir * (0.6 + 1.9 * t)
		local ax, ay = place(s, x, -0.7 + 6 * t - 6.4 * t * t)
		local bx, by = place(s, x + dir * 0.5, -0.7 + 6 * (t + 0.14) - 6.4 * (t + 0.14) ^ 2)
		line("mote", i > 3, ax, ay, bx, by, Z + 0.16, 0.3 * (1 - t) + 0.05, 0.85 * math.sin(math.pi * t) * shown)
	end
	for i = 1, BUBBLES do
		local r1, r2 = (i * 0.61803) % 1, (i * 0.7549) % 1
		local t = (time * (0.45 + 0.35 * r1) + r2) % 1
		local x, y = place(s, 13 - 27 * r1 - 5 * t, -0.8 + 13 * t + 0.4 * math.sin(time * 5 + i * 2))
		local size = (0.35 + 0.55 * r2) * (0.5 + 0.5 * t)
		local see = math.min(1, 5 * t) * (1 - t) * shown
		dot("mote", i % 2 == 0, x, y, Z - 0.05, size, 0.75 * see)
		dot("deep", true, x + 0.08 * size, y - 0.08 * size, Z - 0.03, size * 0.66, 0.7 * see)
	end
end

return KrakenSpirit
