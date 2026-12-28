--!strict
-- What Kraken turns into while it phases: the beast itself, heaving up out of the deep behind
-- the car. A huge spotted mantle, two burning eyes under heavy brows, and eight arms: some
-- reach out ahead and curl round the car, some stream along behind. When the phase ends the
-- arms lash out ahead and it sinks out of sight.
-- Pure maths, run by shared/PhaseSpirit.

local Kit = require("./SpiritKit")
local Paint = require("./Paint")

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
	{ long = 19, thick = 1.7, from = -2.9, turn = -0.5, curl = -3.2, z = -0.52, beat = 0.4, far = true },
	{ long = 15, thick = 1.7, from = 0.25, turn = 0.9, curl = 3.4, z = -0.5, beat = 2.3, far = true },
	{ long = 16, thick = 1.6, from = 2.75, turn = 0.3, curl = 3.6, z = -0.48, beat = 4.0, far = true },
	{ long = 15, thick = 1.6, from = -0.75, turn = -0.2, curl = 4.2, z = -0.46, beat = 5.2, far = true },
	{ long = 21, thick = 2.0, from = -2.45, turn = -0.75, curl = 3.0, z = 0.0, beat = 1.2, far = false },
	{ long = 17, thick = 2.0, from = -0.35, turn = 0.9, curl = 3.7, z = 0.06, beat = 3.1, far = false },
	{ long = 14, thick = 1.8, from = -2.05, turn = -0.6, curl = -4.4, z = 0.12, beat = 0.1, far = false },
	{ long = 14, thick = 1.8, from = -1.05, turn = 0.75, curl = 4.6, z = 0.18, beat = 4.7, far = false },
}

-- The mantle's outline from below over the back and the top to its brow, x and y from its
-- middle. It leans back, like it is being dragged along.
local MANTLE = Paint.rounded({ 0, -3.0, -3.6, -2.2, -4.7, 0.2, -5.7, 2.8, -6.8, 6.0, -7.3, 9.2, -6.7, 11.4, -3.7, 10.7, -0.3, 8.9, 2.7, 6.4, 4.5, 3.6, 4.8, 1.0, 3.9, -1.4 }, 2)
local MANTLE_CUTS = Paint.triangles(MANTLE)
local LIT = Paint.rounded({ 0.6, 2.4, -1.6, 5.2, -4.2, 7.6, -5.9, 10.5, -4.0, 10.1, -0.8, 8.4, 2.1, 6.1, 3.8, 3.5, 4.1, 1.0 }, 2)
local LIT_CUTS = Paint.triangles(LIT)
local SPOTS = { -3.4, 6.0, 1.3, -5.4, 8.1, 1.0, -1.5, 3.6, 0.95, -3.9, 3.1, 0.7, -5.9, 10.0, 0.65, -1.7, 6.9, 0.8, -3.4, 0.9, 0.65, 1.0, 5.6, 0.6 }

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
		belly = if dark then mix(body, accent, 0.42) else mix(mix(hide, white, 0.18), accent, 0.1),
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

	-- The mantle, heaving with its breath.
	local breath = 0.5 + 0.5 * math.sin(time * 2.6)
	local swell = 1 + 0.045 * breath
	local tilt = 0.05 * math.sin(time * 1.7) - 0.3 * slam
	local tc, ts = math.cos(tilt), math.sin(tilt)
	local rise = 4.6 - 13 * (1 - out) - 9 * s.leave * s.leave + 0.35 * math.sin(time * 2.1)
	local function mantle(x: number, y: number): (number, number)
		x, y = x * swell * 1.05, y * swell * 1.05
		return stand(MIDDLE + surge * 0.6 + x * tc - y * ts, rise + x * ts + y * tc)
	end
	local gx, gy = mantle(-1.5, 2.5)
	for i = 1, 6 do
		dot("halo", true, gx, gy, Z - 0.66 - 0.02 * i, 9 + 2.6 * i + breath, 0.036 * s.density * shown)
	end
	local function fill(pts: { number }, cuts: { { number } }, z: number, tint: Tint, detail: boolean)
		for _, c in cuts do
			local ax, ay = mantle(pts[c[1] * 2 - 1], pts[c[1] * 2])
			local bx, by = mantle(pts[c[2] * 2 - 1], pts[c[2] * 2])
			local cx, cy = mantle(pts[c[3] * 2 - 1], pts[c[3] * 2])
			tri(tint, detail, ax, ay, bx, by, cx, cy, z, shown)
		end
	end
	fill(MANTLE, MANTLE_CUTS, Z - 0.34, "deep", false)
	fill(LIT, LIT_CUTS, Z - 0.3, "hide", false)
	-- Two broad fins at its crown, rippling.
	for i = 0, 1 do
		local flap = 0.7 * math.sin(time * 4.5 - i * 1.6)
		local ax, ay = mantle(if i == 0 then -6.9 else -2.2, if i == 0 then 6.6 else 9.8)
		local bx, by = mantle(-6.4, 11.2)
		local cx, cy = mantle(if i == 0 then -11.8 else -2.9 - flap, if i == 0 then 9.8 + flap else 15.4)
		local tx, ty = mantle(if i == 0 then -8.4 else -6.3, if i == 0 then 11.5 else 13.1)
		tri(if i == 0 then "deep" else "hide", false, ax, ay, bx, by, cx, cy, Z - 0.38, shown)
		tri(if i == 0 then "deep" else "hide", false, bx, by, cx, cy, tx, ty, Z - 0.38, shown)
		line(if i == 0 then "fireDark" else "sheen", true, ax, ay, cx, cy, Z - 0.36, 0.22, shown)
		line(if i == 0 then "fireDark" else "sheen", true, cx, cy, tx, ty, Z - 0.36, 0.22, shown)
	end
	-- The edge that catches the light, and a duller line of it on the dark side.
	local n = #MANTLE // 2
	for i = 5, n - 1 do
		local ax, ay = mantle(MANTLE[i * 2 - 1], MANTLE[i * 2])
		local bx, by = mantle(MANTLE[i * 2 + 1], MANTLE[i * 2 + 2])
		local front = i > n / 2
		line(if front then "sheen" else "fireDark", not front, ax, ay, bx, by, Z - 0.26, if front then 0.28 else 0.2, shown)
	end
	-- Rings of light on its skin, going on and off in waves.
	for i = 1, #SPOTS // 3 do
		local x, y = mantle(SPOTS[i * 3 - 2], SPOTS[i * 3 - 1])
		local r = SPOTS[i * 3]
		local lit = 0.55 + 0.45 * math.sin(time * 4 - SPOTS[i * 3 - 1] * 0.6)
		dot("fire", false, x, y, Z - 0.24, 1.25 * r, (0.35 + 0.65 * lit) * shown)
		dot("deep", true, x, y, Z - 0.22, 0.72 * r, shown)
	end
	-- Two eyes, the far one half hidden behind its brow.
	for e = 1, 0, -1 do
		local ox, oy = 0.7 + 2.75 * e, 0.75 + 0.1 * e
		local k = if e == 1 then 0.72 else 1
		local function eye(x: number, y: number): (number, number)
			return mantle(ox + x * k, oy + y * k)
		end
		local cx, cy = eye(0, 0)
		local blaze = 0.9 + 0.1 * math.sin(time * 12)
		dot("fire", true, cx, cy, Z - 0.2, 4.2 * k * blaze, 0.16 * shown)
		dot("deep", false, cx, cy, Z - 0.18, 2.7 * k, shown)
		dot("fire", false, cx, cy, Z - 0.16, 2.05 * k, shown)
		dot("hot", true, cx + 0.1, cy, Z - 0.14, 1.25 * k, 0.85 * shown)
		-- A slit that looks at the car.
		local ax, ay = eye(-0.75, -0.3)
		local bx, by = eye(0.75, -0.12)
		line("deep", false, ax, ay, bx, by, Z - 0.12, 0.42 * k, shown)
		-- The lid comes down over it like a frown.
		local lx, ly = eye(-1.65, 1.25)
		local mx, my = eye(0.3, 0.72)
		local nx, ny = eye(1.7, -0.15)
		line("hide", false, lx, ly, mx, my, Z - 0.1, 0.95 * k, shown)
		line("hide", false, mx, my, nx, ny, Z - 0.1, 0.8 * k, shown)
		line("sheen", true, lx, ly, mx, my, Z - 0.07, 0.22 * k, shown)
		line("sheen", true, mx, my, nx, ny, Z - 0.07, 0.2 * k, shown)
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
		local step = long / JOINTS
		local z = Z + a.z
		local xs: { number }, ys: { number }, as: { number } = { x }, { y }, { angle }
		for j = 1, JOINTS do
			local u = j / JOINTS
			-- It curls tighter and tighter to the tip, and a wave runs up it.
			local bend = a.turn * (1 - u) * 2 + a.curl * 3.2 * u * u * u * (1 - 0.8 * slam) + 1.8 * math.sin(time * 3.4 + a.beat - u * 4.5) * (0.3 + 0.7 * u)
			angle += bend / JOINTS
			x += math.cos(angle) * step
			y += math.sin(angle) * step
			xs[j + 1], ys[j + 1], as[j + 1] = x, y, angle
		end
		local function thick(u: number): number
			return a.thick * (1 - 0.9 * u ^ 0.85) + 0.05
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
