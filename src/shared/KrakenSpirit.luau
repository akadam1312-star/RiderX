--!strict
-- What Kraken turns into while it phases: the beast itself, heaving up out of the deep behind
-- the car. A long spiked head with fins like an arrowhead, light pulsing up it, two
-- burning eyes under heavy brows, and eight arms, two of them with hooked clubs: some
-- reach out ahead and curl round the car, some stream along behind. When the phase ends the
-- arms lash out ahead and it sinks out of sight.
-- Pure maths, run by shared/PhaseSpirit.

local Kit = require("./SpiritKit")

type State = Kit.State
type Tint = Kit.Tint

local smooth, place = Kit.smooth, Kit.place

local KrakenSpirit = {}

local Z = Kit.BACK_Z
local JOINTS = 12
local SUCKERS = 7
local BUBBLES = 12
local SPRAY = 8
local MIDDLE = -2.6 -- it sits this far behind the ride

-- Arms, back to front: how long each is, how thick, the way it leaves the body (radians, 0 is
-- ahead), how far it turns on the way out and how tightly its tip curls, and its depth. The
-- ones behind stream along the way it came.
local ARMS = {
	{ long = 23, thick = 1.7, from = -2.9, turn = -0.5, curl = -3.2, z = -0.52, beat = 0.4, far = true, club = true },
	{ long = 15, thick = 1.7, from = 0.25, turn = 0.9, curl = 3.4, z = -0.5, beat = 2.3, far = true, club = false },
	{ long = 16, thick = 1.6, from = 2.75, turn = 0.3, curl = 3.6, z = -0.48, beat = 4.0, far = true, club = false },
	{ long = 15, thick = 1.6, from = -0.75, turn = -0.2, curl = 4.2, z = -0.46, beat = 5.2, far = true, club = false },
	{ long = 24, thick = 2.1, from = -2.45, turn = -0.75, curl = 3.0, z = 0.0, beat = 1.2, far = false, club = true },
	{ long = 17, thick = 2.2, from = -0.35, turn = 0.9, curl = 3.7, z = 0.06, beat = 3.1, far = false, club = false },
	{ long = 14, thick = 1.8, from = -2.05, turn = -0.6, curl = -4.4, z = 0.12, beat = 0.1, far = false, club = false },
	{ long = 14, thick = 1.8, from = -1.05, turn = 0.75, curl = 4.6, z = 0.18, beat = 4.7, far = false, club = false },
}

-- The head, from between the arms to its tip: how wide it is either side of its middle.
local LONG = 18.5
local WIDE = { 2.6, 4.0, 4.55, 4.35, 3.95, 3.8, 3.65, 3.2, 2.45, 1.4, 0.05 }
local RINGS = #WIDE - 1
-- Rings of light on it: how far up (0..1), how far to the front (of its width), how big.
local SPOTS = { 0.36, -0.42, 1.25, 0.47, -0.5, 1.0, 0.57, -0.45, 0.8, 0.66, -0.35, 0.62, 0.74, -0.2, 0.45, 0.4, 0.02, 0.6, 0.52, 0.05, 0.5, 0.3, -0.72, 0.6 }
local SPIKES = 6

function KrakenSpirit.colors(body: { number }, accent: { number }): { [Tint]: { number } }
	local function mix(a: { number }, b: { number }, t: number): { number }
		return { a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, a[3] + (b[3] - a[3]) * t }
	end
	local white, black = { 1, 1, 1 }, { 0, 0, 0 }
	-- A black one stays black, with only its edges lit: more would turn it brown.
	local dark = math.max(body[1], body[2], body[3]) < 0.3
	local hide = if dark then mix(body, white, 0.05) else body
	return {
		deep = mix(hide, black, 0.52),
		hide = mix(hide, white, 0.04),
		sheen = if dark then mix(accent, black, 0.12) else mix(mix(hide, white, 0.2), accent, 0.35),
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

	-- The head: a long blade of a thing that leans back, bends in the wind and heaves with
	-- its breath. `on(u, o)` = `u` (0..1) of the way up it, `o` studs in front of its middle.
	local breath = 0.5 + 0.5 * math.sin(time * 2.6)
	local rise = 4.9 - 15 * (1 - out) - 10 * s.leave * s.leave + 0.35 * math.sin(time * 2.1)
	local tall = LONG * (0.8 + 0.2 * out)
	local hx, hy, ha = table.create(RINGS + 1, 0), table.create(RINGS + 1, 0), table.create(RINGS + 1, 0)
	hx[1], hy[1] = MIDDLE + 0.9 + surge * 0.6, rise - 2.4
	for i = 1, RINGS + 1 do
		local u = (i - 1) / RINGS
		ha[i] = 1.7 + 0.5 * u + 0.05 * math.sin(time * 1.7) + 0.3 * u * math.sin(time * 2.3 - 2.4 * u) - 0.35 * slam
		if i > 1 then
			hx[i] = hx[i - 1] + math.cos(ha[i]) * tall / RINGS
			hy[i] = hy[i - 1] + math.sin(ha[i]) * tall / RINGS
		end
	end
	local function wide(u: number): number
		local f = math.clamp(u, 0, 1) * RINGS
		local i = math.min(math.floor(f), RINGS - 1)
		return (WIDE[i + 1] + (WIDE[i + 2] - WIDE[i + 1]) * (f - i)) * (1 + 0.06 * breath * (1 - u))
	end
	local function on(u: number, o: number): (number, number)
		local f = u * RINGS
		local i = math.clamp(math.floor(f), 0, RINGS - 1)
		local t = f - i
		local x, y = hx[i + 1] + (hx[i + 2] - hx[i + 1]) * t, hy[i + 1] + (hy[i + 2] - hy[i + 1]) * t
		local a = ha[i + 1] + (ha[i + 2] - ha[i + 1]) * math.clamp(t, 0, 1)
		return stand(x + math.sin(a) * o, y - math.cos(a) * o)
	end
	local function face(tint: Tint, detail: boolean, z: number, u1: number, o1: number, u2: number, o2: number, u3: number, o3: number)
		local ax, ay = on(u1, o1)
		local bx, by = on(u2, o2)
		local cx, cy = on(u3, o3)
		tri(tint, detail, ax, ay, bx, by, cx, cy, z, shown)
	end
	local function seam(tint: Tint, detail: boolean, z: number, u1: number, o1: number, u2: number, o2: number, width: number, alpha: number?)
		local ax, ay = on(u1, o1)
		local bx, by = on(u2, o2)
		line(tint, detail, ax, ay, bx, by, z, width, (alpha or 1) * shown)
	end

	local gx, gy = on(0.3, 0)
	for i = 1, 6 do
		dot("halo", true, gx, gy, Z - 0.66 - 0.02 * i, 10 + 2.8 * i + breath, 0.036 * s.density * shown)
	end

	-- Fins at the tip, swept like an arrowhead, beating slowly. The far one first.
	for side = -1, 1, 2 do
		local tint: Tint = if side == 1 then "hide" else "deep"
		local edge: Tint = if side == 1 then "sheen" else "fireDark"
		local flap = 0.7 * math.sin(time * 4.2 + side)
		local tip, notch = side * (7.0 + flap), side * (4.7 + 0.5 * flap)
		face(tint, false, Z - 0.4, 1.0, 0, 0.7, tip, 0.8, side * wide(0.8) * 0.8)
		face(tint, false, Z - 0.4, 0.7, tip, 0.8, side * wide(0.8) * 0.8, 0.66, notch)
		face(tint, false, Z - 0.4, 0.66, notch, 0.8, side * wide(0.8) * 0.8, 0.56, side * wide(0.56) * 0.9)
		seam(edge, false, Z - 0.37, 1.0, 0, 0.7, tip, 0.26)
		seam(edge, true, Z - 0.37, 0.7, tip, 0.66, notch, 0.18)
		seam(edge, true, Z - 0.37, 0.66, notch, 0.56, side * wide(0.56) * 0.9, 0.18)
		for k = 1, 2 do -- the rays that hold it
			seam(edge, true, Z - 0.38, 0.86 - 0.06 * k, side * wide(0.82), 0.78 - 0.05 * k, tip * (0.86 - 0.12 * k), 0.12, 0.7)
		end
	end
	-- Spikes down the back of it.
	for i = 1, SPIKES do
		local u = 0.19 + 0.066 * i
		local long = 2.3 - 0.2 * i + 0.15 * math.sin(time * 5 - i)
		face("hide", false, Z - 0.36, u - 0.03, -wide(u - 0.03) * 0.94, u + 0.03, -wide(u + 0.03) * 0.94, u + 0.075, -wide(u) - long)
		seam("fire", true, Z - 0.35, u + 0.03, -wide(u + 0.03) * 0.96, u + 0.075, -wide(u) - long, 0.12, 0.9)
	end
	-- Its body: dark, with a broad lit front and a rim that catches the light.
	for i = 1, RINGS do
		local u0, u1 = (i - 1) / RINGS, i / RINGS
		local w0, w1 = wide(u0), wide(u1)
		face("deep", false, Z - 0.34, u0, -w0, u0, w0, u1, -w1)
		if i < RINGS then
			face("deep", false, Z - 0.34, u0, w0, u1, w1, u1, -w1)
		end
		-- The lit part narrows towards the tip and is never a straight line.
		local l0, l1 = w0 * (0.1 - 0.15 * math.sin(3 * u0 + 0.4)), w1 * (0.1 - 0.15 * math.sin(3 * u1 + 0.4))
		face("hide", false, Z - 0.3, u0, l0, u0, w0 * 0.96, u1, l1)
		if i < RINGS then
			face("hide", false, Z - 0.3, u0, w0 * 0.96, u1, w1 * 0.96, u1, l1)
		end
		seam("sheen", false, Z - 0.26, u0, w0 * 0.95, u1, w1 * 0.95, 0.3 - 0.14 * u0)
		seam("fireDark", true, Z - 0.26, u0, -w0 * 0.97, u1, -w1 * 0.97, 0.2)
		-- A soft highlight beside the rim, and two veins of light that pulse to the tip.
		if i > 1 and i < RINGS then
			face("belly", true, Z - 0.28, u0, w0 * 0.58, u0, w0 * 0.8, u1, w1 * 0.58)
			face("belly", true, Z - 0.28, u0, w0 * 0.8, u1, w1 * 0.8, u1, w1 * 0.58)
		end
		if i > 2 then
			local pulse = math.max(0, math.sin(time * 5 - 9 * u0)) ^ 2
			seam("fire", false, Z - 0.23, u0, l0, u1, l1, (0.16 + 0.12 * pulse) * (1.15 - 0.6 * u0), 0.5 + 0.5 * pulse)
			seam(if pulse > 0.5 then "hot" else "fire", true, Z - 0.23, u0, w0 * 0.42, u1, w1 * 0.42, 0.1 + 0.05 * pulse, 0.3 + 0.6 * pulse)
		end
	end
	-- Rings of light on its skin, going on and off in waves.
	for i = 1, #SPOTS // 3 do
		local u = SPOTS[i * 3 - 2]
		local x, y = on(u, SPOTS[i * 3 - 1] * wide(u))
		local r = SPOTS[i * 3]
		local lit = 0.55 + 0.45 * math.sin(time * 4 - 10 * u)
		dot("fire", false, x, y, Z - 0.24, 1.25 * r, (0.35 + 0.65 * lit) * shown)
		dot("deep", true, x, y, Z - 0.22, 0.72 * r, shown)
	end
	-- Two narrow eyes, the far one half hidden behind its brow.
	for e = 1, 0, -1 do
		local k = if e == 1 then 0.74 else 1
		local ou, oo = 0.175 + 0.008 * e, 0.55 + 2.75 * e
		local function eye(x: number, y: number): (number, number)
			return on(ou + (y - 0.12 * x) * k / LONG, oo + x * k)
		end
		local function lid(tint: Tint, detail: boolean, z: number, x1: number, y1: number, x2: number, y2: number, x3: number, y3: number)
			local ax, ay = eye(x1, y1)
			local bx, by = eye(x2, y2)
			local cx, cy = eye(x3, y3)
			tri(tint, detail, ax, ay, bx, by, cx, cy, z, shown)
		end
		local cx, cy = eye(0, 0)
		local blaze = 0.9 + 0.1 * math.sin(time * 12)
		dot("fire", true, cx, cy, Z - 0.2, 4.6 * k * blaze, 0.15 * shown)
		dot("deep", false, cx, cy, Z - 0.18, 2.9 * k, shown)
		dot("fire", false, cx, cy, Z - 0.16, 2.2 * k, shown)
		dot("hot", true, cx, cy, Z - 0.14, 1.4 * k, 0.9 * shown)
		-- A slit of a pupil that looks ahead.
		local ax, ay = eye(0.3, -0.95)
		local bx, by = eye(0.3, 0.75)
		line("deep", false, ax, ay, bx, by, Z - 0.12, 0.34 * k, shown)
		-- Heavy lids, slanting down to the front: it is furious.
		lid("hide", false, Z - 0.1, -2.0, 2.0, 2.1, 0.1, 0.9, 1.75)
		lid("hide", false, Z - 0.1, -2.0, 2.0, 2.1, 0.1, -1.9, 1.05)
		lid("deep", true, Z - 0.1, -1.6, -0.7, 1.7, -0.95, 0.1, -1.7)
		local lx, ly = eye(-1.95, 1.08)
		local nx, ny = eye(2.15, 0.06)
		line("sheen", true, lx, ly, nx, ny, Z - 0.07, 0.24 * k, shown)
		if e == 0 then
			s.eyeX, s.eyeY, s.eyeAlpha = cx, cy, shown
		end
	end

	-- Arms.
	for i, a in ARMS do
		-- They come up one after the other.
		local up = smooth((s.appear * 1.5 - 0.06 * i) / 0.95)
		local long = a.long * (0.25 + 0.75 * up)
		local x, y = MIDDLE + surge * 0.6 + 1.9 * math.cos(a.from), rise - 1.7 + 0.7 * math.sin(a.from)
		local angle = a.from + 0.1 * math.sin(time * 2.2 + a.beat)
		local z = Z + a.z
		local xs: { number }, ys: { number }, as: { number } = { x }, { y }, { angle }
		for j = 1, JOINTS do
			local u = j / JOINTS
			local step = long / JOINTS * (1.4 - 0.8 * u) -- shorter ones where it curls
			-- It curls tighter and tighter to the tip, and a wave runs up it.
			local bend = a.turn * (1 - u) * 2 + a.curl * 3.2 * u * u * u * (1 - 0.8 * slam) + 1.8 * math.sin(time * 3.4 + a.beat - u * 4.5) * (0.3 + 0.7 * u)
			angle += bend / JOINTS
			x += math.cos(angle) * step
			y += math.sin(angle) * step
			xs[j + 1], ys[j + 1], as[j + 1] = x, y, angle
		end
		local function thick(u: number): number
			local w = a.thick * (1 - 0.9 * u ^ 0.85) + 0.05
			if a.club then -- a whip with a leaf of a club at its end
				w = 0.62 * w + 1.15 * math.max(0, math.sin(math.pi * math.clamp((u - 0.7) / 0.28, 0, 1)))
			end
			return w
		end
		-- The side the suckers are on is the inside of the curl.
		local inner = if a.curl > 0 then 1 else -1
		local px, py = stand(xs[1], ys[1])
		for j = 1, JOINTS do
			local u = (j - 0.5) / JOINTS
			local w = thick(u)
			local qx, qy = stand(xs[j + 1], ys[j + 1])
			line(if a.far then "deep" else "hide", false, px, py, qx, qy, z, w, shown)
			-- Its pale inside and its lit back.
			local nx, ny = -math.sin(as[j + 1]) * inner * w, math.cos(as[j + 1]) * inner * w
			local ax, ay = stand(xs[j] + nx * 0.28, ys[j] + ny * 0.28)
			local bx, by = stand(xs[j + 1] + nx * 0.28, ys[j + 1] + ny * 0.28)
			line(if a.far then "hide" else "belly", true, ax, ay, bx, by, z + 0.03, w * 0.42, shown)
			ax, ay = stand(xs[j] - nx * 0.42, ys[j] - ny * 0.42)
			bx, by = stand(xs[j + 1] - nx * 0.42, ys[j + 1] - ny * 0.42)
			line(if a.far then "fireDark" else "sheen", a.far, ax, ay, bx, by, z + 0.03, 0.2 * (1.1 - 0.7 * u), shown)
			px, py = qx, qy
		end
		-- And it ends in a point.
		do
			local w, ang = math.max(thick(1 - 0.5 / JOINTS) * 0.5, 0.06), as[JOINTS + 1]
			local ax, ay = stand(x - math.sin(ang) * w, y + math.cos(ang) * w)
			local bx, by = stand(x + math.sin(ang) * w, y - math.cos(ang) * w)
			local cx, cy = stand(x + math.cos(ang) * (0.5 + 2.2 * w), y + math.sin(ang) * (0.5 + 2.2 * w))
			tri(if a.far then "deep" else "hide", false, ax, ay, bx, by, cx, cy, z, shown)
		end
		for j = 1, SUCKERS do
			local f = 2.2 + (JOINTS - 2.5) * (j - 1) / (SUCKERS - 1)
			local k = math.floor(f)
			local t = f - k
			local w = thick((f - 1) / JOINTS)
			local ang = as[k + 1]
			local cx, cy = xs[k] + (xs[k + 1] - xs[k]) * t, ys[k] + (ys[k + 1] - ys[k]) * t
			cx, cy = stand(cx - math.sin(ang) * inner * w * 0.36, cy + math.cos(ang) * inner * w * 0.36)
			local lit = 0.7 + 0.3 * math.sin(time * 6 - j * 0.9 + a.beat)
			dot(if a.far then "fireDark" else "fire", a.far, cx, cy, z + 0.06, 0.62 * w, lit * shown)
			if not a.far then
				dot("deep", true, cx, cy, z + 0.08, 0.28 * w, shown)
			end
		end
	end

	-- Spray where they break the road, and bubbles rising.
	for i = 1, SPRAY do
		local t = (time * 1.6 + i * 0.37) % 1
		local dir = if i % 2 == 0 then 1 else -1
		local x = -11 + 3.1 * ((i * 3) % SPRAY) + surge + dir * (0.6 + 1.9 * t)
		local ax, ay = place(s, x, -0.7 + 6 * t - 6.4 * t * t)
		local bx, by = place(s, x + dir * 0.5, -0.7 + 6 * (t + 0.14) - 6.4 * (t + 0.14) ^ 2)
		line("mote", i > 4, ax, ay, bx, by, Z + 0.16, 0.3 * (1 - t) + 0.05, 0.85 * math.sin(math.pi * t) * shown)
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
