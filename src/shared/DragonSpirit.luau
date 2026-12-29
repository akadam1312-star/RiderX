--!strict
-- What Jade Wyrm turns into while it phases: a dragon of the East, painted in full, that runs
-- out from the car and coils round it, chasing a burning pearl. Scales, a pale plated belly, a
-- mane and back of flame, antlers, clawed legs. When the phase ends it catches the pearl,
-- roars and flies on, up and ahead. It has the face of the Dragon Rider win animation.
-- Pure maths, run by shared/PhaseSpirit.

local DragonRide = require("./DragonRide")
local Kit = require("./SpiritKit")

type State = Kit.State
type Tint = Kit.Tint

local smooth, place = Kit.smooth, Kit.place
local FACE, heightAt = DragonRide.FACE, DragonRide.heightAt

local DragonSpirit = {}

local SEGMENTS = 40
local LENGTH = 39
local FRONT = 8.5 -- the neck is this far ahead of the ride
local LIFT = 3.5 -- the middle of the coils, above the ride's own middle: they cross in front of it over its roof
local COIL = 2.35 -- height of the coils either side of that
local COIL_LENGTH = 16 -- studs from one coil to the next
local COIL_SPEED = 6.5 -- radians a second
local HALF = 1.12 -- half as thick as this
local HEAD = 1.75 -- size of the head
local FRONT_Z = Kit.BACK_Z + 0.3 -- the near side of its coils: behind the ride too, which it must never cover
local MANE = 9
local MANE_JOINTS = 5
local WHISKER = 8
local LEGS = { 11, 23 } -- studs behind the head

-- Its paints, from the ride's: a dark one is lit in its bright colour.
function DragonSpirit.colors(body: { number }, accent: { number }): { [Tint]: { number } }
	local function mix(a: { number }, b: { number }, t: number): { number }
		return { a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, a[3] + (b[3] - a[3]) * t }
	end
	local white, black = { 1, 1, 1 }, { 0, 0, 0 }
	local hide = if math.max(body[1], body[2], body[3]) < 0.3 then mix(body, accent, 0.24) else body
	return {
		deep = mix(hide, black, 0.7),
		hide = mix(hide, black, 0.38),
		sheen = mix(mix(hide, white, 0.32), accent, 0.12),
		belly = mix(mix(accent, white, 0.3), black, 0.42),
		fire = mix(accent, black, 0.12),
		fireDark = mix(mix(accent, hide, 0.35), black, 0.38),
		hot = mix(accent, white, 0.68),
		claw = mix(accent, white, 0.5),
		accent = accent,
		ember = { 1, 0.13, 0.1 },
		halo = mix(hide, accent, 0.15),
		mist = mix(hide, white, 0.3),
		mote = mix(hide, white, 0.55),
	}
end

-- Slides from behind the ride to in front of it: a jump would tear the body apart on screen.
local function depthOf(near: number): number
	local k = (math.clamp(near * 1.25 - 0.1, -1, 1) + 1) / 2
	return Kit.BACK_Z + (FRONT_Z - Kit.BACK_Z) * k
end

-- Half as thick as the body, `u` of the way down it: strong neck, deep chest, long tail.
local function half(u: number): number
	return HALF * (0.74 + 0.26 * smooth(u / 0.2)) * (1 - 0.93 * smooth((u - 0.3) / 0.7) ^ 1.1)
end

function DragonSpirit.step(s: State)
	local pen = Kit.pen(s)
	local line, dot, tri = pen.line, pen.dot, pen.tri
	local time = s.time
	local out, gone = smooth(s.appear), smooth(s.leave)
	local ahead = FRONT * (0.05 + 0.95 * out) + 15 * s.leave * s.leave
	local lift = LIFT + 4 * gone
	local turn = 2 * math.pi / COIL_LENGTH
	local shown = smooth(s.appear * 3) * (1 - smooth((s.leave - 0.55) / 0.45))
	-- It bites as it comes out and roars as it goes.
	local roar = math.max(smooth(s.appear * 2) * (1 - smooth((s.appear - 0.6) / 0.4)), smooth(s.leave * 4))
	roar = math.max(roar, 0.22 + 0.1 * math.sin(time * 2.3))

	-- Along the body: place, height and depth. The neck is held steadier than the coils. It is
	-- behind the ride where it is low, so it never covers it.
	local function body(d: number): (number, number, number)
		local swing = 0.3 + 0.7 * smooth(d / 9)
		local a = turn * d - time * COIL_SPEED
		return ahead - d, lift + 1.3 * (1 - smooth(d / 9)) + COIL * swing * (1 - 0.65 * gone) * math.sin(a), 0.6 * math.cos(a) + 0.8 * math.sin(a) - 0.2
	end
	-- A point of it, `off` studs out toward its back.
	local function on(d: number, off: number): (number, number, number)
		local x, y, near = body(d)
		local x1, y1 = body(d - 0.4)
		local x2, y2 = body(d + 0.4)
		local tx, ty = x1 - x2, y1 - y2
		local m = math.sqrt(tx * tx + ty * ty)
		local px, py = place(s, x - ty / m * off, y + tx / m * off)
		return px, py, near
	end
	-- It takes shape from the neck back, and the tail burns away first when it leaves.
	local function there(u: number): number
		return smooth((s.appear * 1.4 - u) / 0.4) * (1 - smooth((u - 1 + 1.6 * s.leave) / 0.6))
	end

	local bx0, by0, near0 = on(0, 0)
	for i = 1, SEGMENTS do
		local u0, u1 = (i - 1) / SEGMENTS, i / SEGMENTS
		local d0, d1 = u0 * LENGTH, u1 * LENGTH
		local k = there(u1)
		local see = k * shown
		local h0, h1 = half(u0) * (0.3 + 0.7 * k), half(u1) * (0.3 + 0.7 * k)
		local x1, y1, near1 = on(d1, 0)
		local z = depthOf((near0 + near1) / 2)
		local thin = 1 - 0.6 * u1
		-- Solid, so a coil hides what is behind it: dark, a lit flank, a pale plated belly.
		local ox, oy = (bx0 - x1) * 0.14, (by0 - y1) * 0.14
		line("deep", false, bx0 + ox, by0 + oy, x1 - ox, y1 - oy, z, h0 + h1, see, true)
		bx0, by0, near0 = x1, y1, near1
		local ax, ay = on(d0 - 0.1, h0 * 0.36)
		local cx, cy = on(d1 + 0.1, h1 * 0.36)
		line("hide", false, ax, ay, cx, cy, z + 0.06, (h0 + h1) * 0.44, see, true)
		ax, ay = on(d0 - 0.1, -h0 * 0.68)
		cx, cy = on(d1 + 0.1, -h1 * 0.68)
		line("belly", false, ax, ay, cx, cy, z + 0.06, (h0 + h1) * 0.31, see, true)
		-- Light along its back.
		ax, ay = on(d0, h0 * 0.95)
		cx, cy = on(d1, h1 * 0.95)
		line("sheen", false, ax, ay, cx, cy, z + 0.18, 0.2 * thin, see)
		if i % 2 == 0 then
			-- The gaps between its belly plates.
			ax, ay = on(d0 + 0.28, -h0 * 0.98)
			cx, cy = on(d0 - 0.14, -h0 * 0.38)
			line("deep", true, ax, ay, cx, cy, z + 0.12, 0.12 * thin, see)
			-- A soft glow round it.
			ax, ay = on(d0 - LENGTH / SEGMENTS, 0)
			line("halo", true, ax, ay, x1, y1, Kit.BACK_Z - 0.3, 2 * (h1 + 0.75 + 0.2 * math.sin(time * 5 - u0 * 14)), 0.17 * s.density * see, true)
		end
		-- Scales: hooks in two rows, and a spark of light running down them.
		if u1 < 0.86 then
			local up = if i % 2 == 0 then 0.5 else 0.14
			local mid = (d0 + d1) / 2
			local gx, gy = on(mid - 0.3 * thin, h0 * (up + 0.26))
			local mx, my = on(mid + 0.3 * thin, h0 * up)
			local nx, ny = on(mid - 0.3 * thin, h0 * (up - 0.26))
			local run = math.max(0, 1 - math.abs((time * 0.9) % 1.4 - 0.2 - u1) / 0.15)
			line("sheen", true, gx, gy, mx, my, z + 0.14, 0.09 * thin, (0.55 + 0.45 * run) * see)
			line("sheen", true, mx, my, nx, ny, z + 0.14, 0.09 * thin, (0.4 + 0.6 * run) * see)
		end
		-- Blades of flame down its back, tallest behind the head.
		if i % 2 == 1 and u1 < 0.95 then
			local tall = (1.15 + 0.7 * (1 - smooth(u0 / 0.2))) * (1 - 0.55 * u0) * (0.3 + 0.7 * k)
			local wave = 0.22 * tall * math.sin(time * 8 - d0 * 0.8)
			ax, ay = on(d0 - 0.55 * tall, h0 * 0.85)
			cx, cy = on(d0 + 0.45 * tall, h0 * 0.85)
			local qx, qy = on(d0 + 1.35 * tall + wave, h0 + tall + 0.5 * wave)
			tri("fire", false, ax, ay, cx, cy, qx, qy, z - 0.06, see)
		end
	end
	-- A flame on the end of the tail.
	do
		local k = there(0.97) * shown
		local z = depthOf(near0)
		for i = -1, 1 do
			local ax, ay = on(LENGTH - 1.2, 0.22)
			local bx, by = on(LENGTH - 1.2, -0.22)
			local cx, cy = on(LENGTH + 3 - 0.8 * math.abs(i), 0.85 * i + 0.4 * math.sin(time * 7 + i))
			tri(if i == 0 then "hot" else "fire", i ~= 0, ax, ay, bx, by, cx, cy, z + (if i == 0 then 0.05 else 0), k)
		end
	end

	-- Legs, the far one of each pair behind the body and darker. Swept back, claws out.
	for l, where in LEGS do
		for far = 0, 1 do
			local d = where + 1.7 * far
			local u = d / LENGTH
			local k = there(u) * shown
			local h = half(u)
			local size = if l == 1 then 0.62 else 0.55
			local kick = 0.5 * math.sin(time * 5 + l * 2 + far * 1.4)
			local _, _, near = body(d)
			local z = depthOf(near) + (if far == 0 then 0.26 else -0.2)
			local function leg(a: number, o: number): (number, number)
				local x, y = on(d - a * size, -h * 0.4 - o * size)
				return x, y
			end
			local near1 = far == 0
			local hx, hy = leg(0, 0)
			local kx, ky = leg(-2.6 + 0.3 * kick, 2.2)
			local fx, fy = leg(0.3 + kick, 3.9)
			line(if near1 then "hide" else "deep", not near1, hx, hy, kx, ky, z, 1.5 * size, k)
			line(if near1 then "hide" else "deep", not near1, kx, ky, fx, fy, z + 0.02, 0.95 * size, k)
			local tx, ty = leg(-5.2, 1.7 + 0.4 * kick)
			line("fire", true, kx, ky, tx, ty, z - 0.04, 0.5 * size, k) -- a tuft at the elbow
			for c = -1, 1 do
				local nx, ny = leg(2.3 + kick - 0.3 * math.abs(c), 4.3 + 1.0 * c)
				line("claw", not near1, fx, fy, nx, ny, z + 0.06, 0.42 * size, k)
			end
		end
	end

	-- The head points the way the neck does, levelled out a little.
	local hx, hy = body(0)
	local h1x, h1y = body(0.8)
	local tilt = math.atan2(hy - h1y, hx - h1x) * 0.6 + 0.05 * math.sin(time * 3)
	local c, sn = math.cos(tilt), math.sin(tilt)
	local size = HEAD * (0.45 + 0.55 * out)
	local hz = FRONT_Z
	local function head(x: number, y: number): (number, number)
		x, y = (x + 0.3) * size, y * size
		return place(s, hx + x * c - y * sn, hy + x * sn + y * c)
	end
	local open = 0.06 + 0.42 * roar
	local jc, js = math.cos(-open), math.sin(-open)
	local function jaw(x: number, y: number): (number, number)
		x, y = x - 0.1, y + 0.3
		return head(0.1 + x * jc - y * js, -0.3 + x * js + y * jc)
	end
	local function trace(at: (number, number) -> (number, number), pts: { number }, z: number, width: number, tint: Tint, detail: boolean, taper: boolean?, alpha: number?)
		local ax, ay = at(pts[1], pts[2])
		local n = #pts // 2
		for i = 2, n do
			local bx, by = at(pts[i * 2 - 1], pts[i * 2])
			line(tint, detail, ax, ay, bx, by, z, size * width * (if taper then 1 - 0.75 * (i - 2) / (n - 1) else 1), (alpha or 1) * shown)
			ax, ay = bx, by
		end
	end
	-- Mane: tongues of fire streaming back from behind the jaw, over the neck.
	for w = 1, MANE do
		local v = (w - 1) / (MANE - 1) -- 0 = top
		local root = -0.85 + 0.3 * math.sin(v * math.pi) - 0.2 * (w % 2)
		local ax, ay = head(root, 0.9 - 1.6 * v)
		local long = 2.5 + 1.1 * math.sin(v * math.pi) + 0.5 * (w % 2)
		for i = 1, MANE_JOINTS do
			local u = i / MANE_JOINTS
			local curl = (0.5 - v) * 1.5 * math.sin(u * 2.2) + 0.4 * u * math.sin(time * 8 - u * 4.5 + w * 1.7)
			local bx, by = head(root - long * u, 0.9 - 1.6 * v + curl)
			line(if w % 2 == 1 then "fireDark" elseif i >= MANE_JOINTS - 1 then "hot" else "fire", w % 4 == 3, ax, ay, bx, by, hz + 0.14 + 0.004 * w, size * 0.36 * (1 - 0.9 * (i - 1) / MANE_JOINTS), shown)
			ax, ay = bx, by
		end
	end
	-- Antlers, the far one a little behind.
	for far = 1, 0, -1 do
		for _, a in FACE.antler do
			trace(function(x: number, y: number): (number, number)
				return head(x + 0.45 * far, y - 0.12 * far)
			end, a, hz + (if far == 1 then 0.1 else 0.36), 0.25, if far == 1 then "belly" else "claw", far == 1, true)
		end
	end
	-- Fire in its throat.
	for i = -1, 1 do
		local ax, ay = head(-0.1, -0.35)
		local bx, by = head(1.9, -0.4 - 0.4 * roar + 0.25 * i)
		line(if i == 0 then "hot" else "fire", i ~= 0, ax, ay, bx, by, hz + 0.16, size * 0.3 * roar, shown)
	end
	for x = -1.17, 2.8, 0.26 do
		local ax, ay = head(x, heightAt(FACE.top, x))
		local bx, by = head(x, heightAt(FACE.lip, x))
		line("hide", false, ax, ay, bx, by, hz + 0.24, size * 0.29, shown, true)
	end
	for x = -0.35, 2.4, 0.3 do
		local ax, ay = jaw(x, if x < 0.1 then -0.34 - (0.1 - x) else heightAt(FACE.jawTop, x))
		local bx, by = jaw(x, heightAt(FACE.jawLow, x))
		line("belly", false, ax, ay, bx, by, hz + 0.2, size * 0.33, shown, true)
	end
	for i, f in FACE.fangs do
		local ax, ay = head(f[1] - 0.09, f[2])
		local ex, ey = head(f[1] + 0.09, f[2])
		local bx, by = head(f[1] - f[4], f[2] - f[3])
		tri("claw", i > 3, ax, ay, ex, ey, bx, by, hz + 0.38, shown)
	end
	for i = 1, 3 do
		local f = FACE.lowerFangs[i]
		local ax, ay = jaw(f[1] - 0.08, f[2])
		local ex, ey = jaw(f[1] + 0.08, f[2])
		local bx, by = jaw(f[1] - f[4], f[2] + f[3])
		tri("claw", i > 1, ax, ay, ex, ey, bx, by, hz + 0.34, (if i == 1 then 1 else math.min(1, roar)) * shown)
	end
	trace(head, FACE.top, hz + 0.36, 0.13, "sheen", false)
	trace(head, FACE.lip, hz + 0.36, 0.08, "sheen", true)
	trace(jaw, FACE.jawLow, hz + 0.32, 0.1, "fire", true)
	-- A heavy brow, and the eye burning under it.
	local ax, ay = head(0.46, 0.67)
	local ex, ey = head(1.22, 0.3)
	line("ember", false, ax, ay, ex, ey, hz + 0.4, size * 0.24, shown)
	local px, py = head(0.74, 0.55)
	local qx, qy = head(1.0, 0.42)
	line("hot", false, px, py, qx, qy, hz + 0.45, size * 0.11, shown)
	trace(head, FACE.brow, hz + 0.48, 0.19, "fire", false)
	-- Long whiskers from the nose.
	for w = 0, 1 do
		local wx, wy = head(2.65, 0.4)
		for i = 1, WHISKER do
			local u = i / WHISKER
			local y = 0.4 + (if w == 0 then 1.4 * math.sin(u * 2.6) else -2.2 * u ^ 1.3) + 0.4 * u * math.sin(time * 6 - u * 5 + w * 2)
			local bx, by = head(2.65 + (if w == 0 then 0.8 else 0.35) * math.sin(u * math.pi) - (if w == 0 then 5.2 else 3.6) * u * u, y)
			line("fire", w == 1, wx, wy, bx, by, hz + 0.44, size * 0.11 * (1 - 0.75 * u), shown)
			wx, wy = bx, by
		end
	end
	s.eyeX, s.eyeY = head(0.85, 0.5)
	s.eyeAlpha = shown

	-- The pearl it chases, always just out of reach, until it leaves.
	local caught = smooth(s.leave * 3)
	local far = 4.9 + 0.5 * math.sin(time * 2.7) - 2.9 * caught
	local ox, oy = head(far, 0.35 * math.sin(time * 3.9) * (1 - caught) - 0.1)
	local lit = shown * (1 - smooth((s.leave - 0.35) / 0.3))
	local beat = 0.9 + 0.1 * math.sin(time * 14)
	dot("fire", true, ox, oy, hz - 0.2, 4 * beat + 3 * caught, 0.13 * lit)
	dot("fire", true, ox, oy, hz - 0.12, 2.6 * beat + 2 * caught, 0.24 * lit)
	for i = 0, 4 do -- flames licking round it
		local a = i / 5 * 2 * math.pi + time * 4
		local r = 0.62 * size / HEAD
		local fx, fy = ox + math.cos(a) * r, oy + math.sin(a) * r
		local gx, gy = ox + math.cos(a + 0.75) * r, oy + math.sin(a + 0.75) * r
		local tx, ty = ox + math.cos(a - 0.7) * r * 2.1, oy + math.sin(a - 0.7) * r * 2.1
		tri("fire", i % 2 == 1, fx, fy, gx, gy, tx, ty, hz - 0.06, lit)
	end
	dot("hot", false, ox, oy, hz, 1.45, lit)
	dot("accent", true, ox + 0.12, oy - 0.12, hz + 0.06, 1.0, 0.55 * lit)
end

return DragonSpirit
