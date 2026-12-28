--!strict
-- The dragon of the Dragon Rider win animation: the path it flies and how its body lies
-- along that path. It comes up out of the road ahead of you, turns over, sweeps in low
-- behind you and scoops you up, takes you round a loop, and ends with its head raised over
-- the coil. Drawn like the dragons of the East: antlers, a heavy brow over a burning eye,
-- fangs, whiskers and a mane like fire, clawed legs, and a pale plated belly.
-- Pure maths, drawn in strokes (shared/Ink). x is measured from where you finished, y from
-- the ground.

local Ink = require("./Ink")

export type Path = {
	k: number, -- how big everything is; 1 = full size
	step: number, -- studs between its points
	xs: { number }, -- the points it goes through
	ys: { number },
	zs: { number },
	length: number,
	surface: number, -- how far along it breaks out of the road
	pick: number, -- how far along it passes under you
	finish: number, -- how far its head goes
	rollFrom: number, -- between these it turns over, so its back is up both ways
	rollTo: number,
	flight: { number }, -- where its head is at even steps of time, from the road to the end
}

local DragonRide = {}

DragonRide.NECK = 19 -- you sit this far behind its head
DragonRide.HALF = 2.1 -- half as thick as this

local BODY = 92 -- its length
local STEP = 0.5 -- studs, at full size
local SEGMENTS = 54
local HEAD = 3.4 -- size of the head
local LOOK = 3 -- studs ahead and behind that decide which way the path runs

-- Where the head goes: x, y, depth. The loop comes last, in front of the rest.
local WAY = {
	{ 46, -46, -5 }, { 44, -24, -5 }, { 42, -4, -5 }, { 38, 16, -4.5 }, { 27, 31, -4 }, { 9, 36, -3.5 }, { -11, 32, -3 }, { -25, 21, -2 }, { -25, 9, -1 }, { -14, 3.2, 0 },
	{ 0, 2.5, 0.5 }, { 14, 4, 1 }, { 25, 11, 1.5 }, { 28, 22, 2 }, { 21, 31, 2.5 }, { 9, 32, 3 }, { 0, 24, 3.5 }, { 1, 13, 4 }, { 9.5, 7.5, 4.5 }, { 21, 9, 5 }, { 31, 14, 5.5 }, { 38, 22, 6 }, { 45, 28.5, 6 }, { 55, 30, 6 },
}

local FLIGHT_STEPS = 240

-- It is heavy: thrown out of the road, it slows as it climbs, hangs at the top and picks up
-- speed as it falls, and it has to brake before it can stop.
local function timeFlight(ys: { number }, step: number, k: number, from: number, to: number): { number }
	local function height(s: number): number
		return math.max(0, ys[math.clamp(math.floor(s / step) + 1, 1, #ys)])
	end
	local at, times = { from }, { 0 }
	local s, time = from, 0
	while s < to - 1e-6 do
		local ds = math.min(step / 2, to - s)
		local mid = s + ds / 2
		-- What counts is how high the weight of its body is, not just its nose.
		local up = (height(mid) + height(mid - 10 * k) + height(mid - 22 * k)) / (3 * k)
		local speed = math.sqrt(math.max(0.19, 1 - 0.84 * up / 32))
		speed *= 1 + 0.7 * (1 - Ink.smooth((s - from) / (34 * k)))
		speed = math.min(speed, math.sqrt((to - mid) / (30 * k)))
		time += ds / speed
		s += ds
		table.insert(at, s)
		table.insert(times, time)
	end
	local flight = {}
	local i = 1
	for n = 0, FLIGHT_STEPS do
		local t = time * n / FLIGHT_STEPS
		while i < #times - 1 and times[i + 1] < t do
			i += 1
		end
		flight[n + 1] = at[i] + (at[i + 1] - at[i]) * math.clamp((t - times[i]) / (times[i + 1] - times[i]), 0, 1)
	end
	return flight
end

function DragonRide.path(k: number): Path
	local xs: { number }, ys: { number }, zs: { number } = {}, {}, {}
	local px, py, pz = WAY[1][1] * k, WAY[1][2] * k, WAY[1][3]
	table.insert(xs, px)
	table.insert(ys, py)
	table.insert(zs, pz)
	local step = STEP * k
	local left = step -- until the next point
	for i = 1, #WAY - 1 do
		local p0, p1, p2, p3 = WAY[math.max(1, i - 1)], WAY[i], WAY[i + 1], WAY[math.min(#WAY, i + 2)]
		for j = 1, 60 do
			local t = j / 60
			local function at(c: number): number
				local a, b, d, e = p0[c], p1[c], p2[c], p3[c]
				return 0.5 * (2 * b + (d - a) * t + (2 * a - 5 * b + 4 * d - e) * t * t + (3 * b - a - 3 * d + e) * t * t * t)
			end
			local x, y, z = at(1) * k, at(2) * k, at(3)
			local far = math.sqrt((x - px) ^ 2 + (y - py) ^ 2)
			while far >= left do
				local u = left / far
				px, py, pz = px + (x - px) * u, py + (y - py) * u, pz + (z - pz) * u
				table.insert(xs, px)
				table.insert(ys, py)
				table.insert(zs, pz)
				far -= left
				left = step
			end
			left -= far
			px, py, pz = x, y, z
		end
	end
	local length = (#xs - 1) * step
	-- It turns over on its way down, from the top of the first bend.
	local rollFrom, rollTo = 0, 0
	for i = 2, #xs do
		if rollFrom == 0 and xs[i] < -15 * k then
			rollFrom = (i - 1) * step
		elseif rollFrom > 0 and rollTo == 0 and ys[i] < 14 * k then
			rollTo = (i - 1) * step
			break
		end
	end
	-- It passes under you on its way right, close to the ground.
	local surface, pick = 0, 0
	for i = 2, #xs do
		if surface == 0 and ys[i] >= -k then
			surface = (i - 1) * step
		end
		if xs[i - 1] < 0 and xs[i] >= 0 and ys[i] < 8 * k then
			pick = (i - 1) * step
			break
		end
	end
	return {
		k = k,
		step = step,
		xs = xs,
		ys = ys,
		zs = zs,
		length = length,
		surface = surface,
		pick = pick,
		finish = length,
		rollFrom = rollFrom,
		rollTo = rollTo,
		flight = timeFlight(ys, step, k, surface, length),
	}
end

-- Where its head is, `u` (0..1) of the way through its flight.
function DragonRide.flight(p: Path, u: number): number
	local f = math.clamp(u, 0, 1) * FLIGHT_STEPS + 1
	local i = math.min(math.floor(f), FLIGHT_STEPS)
	return p.flight[i] + (p.flight[i + 1] - p.flight[i]) * (f - i)
end

-- And back: how far through its flight its head is at `s`.
function DragonRide.when(p: Path, s: number): number
	for i = 1, FLIGHT_STEPS do
		if p.flight[i + 1] >= s then
			return (i - 1 + math.clamp((s - p.flight[i]) / math.max(p.flight[i + 1] - p.flight[i], 1e-6), 0, 1)) / FLIGHT_STEPS
		end
	end
	return 1
end

local function onPath(p: Path, s: number): (number, number, number)
	local f = s / p.step + 1
	local i = math.clamp(math.floor(f), 1, #p.xs - 1)
	local u = math.clamp(f - i, 0, 1)
	return p.xs[i] + (p.xs[i + 1] - p.xs[i]) * u, p.ys[i] + (p.ys[i + 1] - p.ys[i]) * u, p.zs[i] + (p.zs[i + 1] - p.zs[i]) * u
end

-- Which way the path runs at `s`, averaged over a few studs so nothing on it jerks.
local function heading(p: Path, s: number): (number, number)
	local look = LOOK * p.k
	local ax, ay = onPath(p, math.max(0, s - look))
	local bx, by = onPath(p, math.min(p.length, s + look))
	local dx, dy = bx - ax, by - ay
	local m = math.max(math.sqrt(dx * dx + dy * dy), 1e-3)
	return dx / m, dy / m
end

-- Which side its back is on, `s` studs along: 1 = the left of where it's going, -1 = the
-- right, in between while it turns over.
local function roll(p: Path, s: number): number
	return -math.cos(math.pi * Ink.smooth((s - p.rollFrom) / (p.rollTo - p.rollFrom)))
end

-- A point of the body: `d` studs behind the head, `off` studs out toward its back. `sway`
-- is how much it ripples (it does once it has come to rest). `stopped` is how long ago it
-- pulled up: its weight carries on, down its body as a wave, and it sinks and springs back.
-- Returns x, y, depth.
function DragonRide.body(p: Path, head: number, d: number, off: number, t: number, sway: number, stopped: number?): (number, number, number)
	local s = math.max(0, head - d)
	local x, y, z = onPath(p, s)
	local dx, dy = heading(p, s)
	local ripple = sway * p.k * (0.35 + 0.65 * Ink.smooth((d / p.k - 14) / 20)) * math.sin(d / p.k * 0.17 - t * 2.4)
	local sag = 0
	if stopped and stopped > 0 then
		local wave = math.exp(-1.5 * stopped) * Ink.smooth(stopped / 0.25)
		ripple += 2.6 * p.k * wave * math.exp(-((d / p.k - 62 * stopped) / 11) ^ 2)
		-- The coil on the ground stays put; what is up in the air drops.
		sag = 4.2 * p.k * math.exp(-3 * stopped) * math.sin(8 * stopped) * Ink.smooth((y / p.k - 7) / 20)
	end
	off = off * roll(p, s) + ripple
	return x - dy * off, y + dx * off - sag, z
end

-- Which way the body runs there, as an angle.
function DragonRide.angle(p: Path, head: number, d: number): number
	local dx, dy = heading(p, math.max(0, head - d))
	return math.atan2(dy, dx)
end

-- Half as thick as the body, `u` of the way down it: strong neck, deep chest, long tail.
local function half(u: number): number
	return DragonRide.HALF * (0.74 + 0.26 * Ink.smooth(u / 0.2)) * (1 - 0.95 * Ink.smooth((u - 0.32) / 0.68) ^ 1.15)
end

function DragonRide.halfAt(p: Path, d: number): number
	return p.k * half(math.clamp(d / (BODY * p.k), 0, 1))
end

local function headFrame(p: Path, head: number, t: number, sway: number, stopped: number?): (number, number, number, number, number, number)
	local x, y, z = DragonRide.body(p, head, 0, 0, t, sway, stopped)
	local a = DragonRide.angle(p, head, 0) + sway * 0.06 * math.sin(t * 2.4)
	if stopped and stopped > 0 then
		a -= 0.3 * math.exp(-3 * stopped) * math.sin(8 * stopped - 0.5) * Ink.smooth(stopped / 0.15) -- it nods
	end
	local over = roll(p, head)
	-- Never seen edge on: it snaps over like in a cartoon.
	over = if over < 0 then math.min(over, -0.4) else math.max(over, 0.4)
	return x, y, z, math.cos(a), math.sin(a), over
end

-- Its mouth, and the way it points.
function DragonRide.mouth(p: Path, head: number, t: number, sway: number, stopped: number?): (number, number, number, number)
	local x, y, z, c, s = headFrame(p, head, t, sway, stopped)
	local size = HEAD * p.k
	return x + size * (2.1 * c + 0.25 * s), y + size * (2.1 * s - 0.25 * c), z, math.atan2(s, c) - 0.1
end

---------------------------------------------------------------------------------------
-- The head, at rest: x forward, y up, flat lists of points.

local SKULL_TOP = { -1.3, 0.62, -0.7, 0.98, -0.1, 1.14, 0.42, 1.24, 0.8, 0.98, 1.1, 0.7, 1.55, 0.6, 2.0, 0.7, 2.4, 0.8, 2.72, 0.66, 2.92, 0.32, 2.82, 0.04 }
local SKULL_LIP = { -1.3, -0.72, -0.4, -0.55, 0.2, -0.26, 0.8, -0.1, 1.3, 0.04, 1.8, -0.04, 2.3, 0.1, 2.82, 0.04 }
local JAW_TOP = { 0.1, -0.34, 0.8, -0.3, 1.5, -0.3, 2.1, -0.2, 2.5, 0.02 }
local JAW_LOW = { -0.5, -1.02, 0.4, -0.88, 1.1, -0.76, 1.8, -0.66, 2.32, -0.46, 2.5, 0.02 }
local BROW = { 0.1, 1.06, 0.55, 0.92, 0.95, 0.66, 1.34, 0.36 }
local CHEEK = { 1.2, 0.18, 0.6, 0.12, 0.05, -0.12, -0.5, -0.1 }
local ANTLER = {
	{ -0.05, 1.1, -0.75, 1.7, -1.7, 2.05, -2.7, 2.6, -3.5, 3.5 },
	{ -0.75, 1.7, -0.75, 2.5, -1.15, 3.2 },
	{ -1.7, 2.05, -1.95, 2.8, -2.5, 3.4 },
}
-- Fangs: where each grows, how long it is and how far its point leans back.
local FANGS = { { 2.5, 0.08, 0.74, 0.3 }, { 2.05, 0.03, 0.3, 0.12 }, { 1.65, 0, 0.4, 0.14 }, { 1.25, 0.03, 0.24, 0.1 }, { 0.9, -0.08, 0.2, 0.08 } }
local LOWER_FANGS = { { 2.3, -0.1, 0.62, 0.22 }, { 1.85, -0.25, 0.24, 0.08 }, { 1.45, -0.3, 0.3, 0.1 }, { 1.05, -0.3, 0.2, 0.08 } }

-- The height of an outline at `x`.
local function heightAt(pts: { number }, x: number): number
	for i = 1, #pts - 3, 2 do
		if x <= pts[i + 2] then
			local u = math.clamp((x - pts[i]) / math.max(pts[i + 2] - pts[i], 1e-3), 0, 1)
			return pts[i + 1] + (pts[i + 3] - pts[i + 1]) * u
		end
	end
	return pts[#pts]
end

-- The same face is on Jade Wyrm's phase spirit (shared/DragonSpirit).
DragonRide.FACE = { top = SKULL_TOP, lip = SKULL_LIP, jawTop = JAW_TOP, jawLow = JAW_LOW, brow = BROW, cheek = CHEEK, antler = ANTLER, fangs = FANGS, lowerFangs = LOWER_FANGS }
DragonRide.heightAt = heightAt

local LEGS = { 25, 50 } -- studs behind the head

-- How it looks right now. All 0..1 except `sway` (see `body`).
export type Look = {
	sway: number,
	roar: number, -- its mouth opens
	charge: number, -- power runs up its body, tail to head; 0 and 1 = none on the way
	spark: number, -- lightning crawling over it
	stopped: number?, -- seconds since it pulled up (see `body`)
}

-- Draw it with its head `head` studs along the path. What is under the ground isn't drawn.
function DragonRide.draw(line: Ink.Line, p: Path, head: number, t: number, look: Look, detail: boolean)
	local k = p.k
	local sway, roar = look.sway, look.roar
	local segments = if detail then SEGMENTS else SEGMENTS // 2
	local length = BODY * k
	local function put(ax: number, ay: number, bx: number, by: number, z: number, width: number, alpha: number, tint: Ink.Tint)
		local out = math.clamp((math.min(ay, by) + 0.6 * k) / (1.2 * k), 0, 1)
		if out * alpha > 0.02 and width > 0.01 then
			line(ax, ay, bx, by, z, width, math.min(1, alpha * out), tint)
		end
	end
	local function point(d: number, off: number): (number, number, number)
		return DragonRide.body(p, head, d, off, t, sway, look.stopped)
	end
	-- How strongly the power running up it lights this bit.
	local function lit(u: number): number
		if look.charge <= 0 or look.charge >= 1 then
			return 0
		end
		return math.max(0, 1 - math.abs(u - (1.1 - 1.2 * look.charge)) / 0.14)
	end

	local bx0, by0 = point(0, 0)
	for i = 1, segments do
		local u0, u1 = (i - 1) / segments, i / segments
		local d0, d1 = u0 * length, u1 * length
		local h0, h1 = half(u0) * k, half(u1) * k
		local thin = 1 - 0.55 * u1
		local power = lit(u1)
		local x1, y1, z = point(d1, 0)
		-- The body: solid, so a coil hides what is behind it. Dark above, pale below.
		local ox, oy = (bx0 - x1) * 0.12, (by0 - y1) * 0.12
		put(bx0 + ox, by0 + oy, x1 - ox, y1 - oy, z, h0 + h1, 1, "deep")
		bx0, by0 = x1, y1
		local ax, ay = point(d0, -h0 * 0.66)
		local cx, cy = point(d1, -h1 * 0.66)
		put(ax, ay, cx, cy, z + 0.05, (h0 + h1) * 0.34, 1, if power > 0.5 then "ember" else "belly")
		-- Light along its back, and a finer line under it.
		ax, ay = point(d0, h0)
		cx, cy = point(d1, h1)
		put(ax, ay, cx, cy, z + 0.12, k * 0.4 * thin * (1 + power), 1, if power > 0.3 then "hot" else "edge")
		ax, ay = point(d0, -h0)
		cx, cy = point(d1, -h1)
		put(ax, ay, cx, cy, z + 0.12, k * 0.22 * thin, 1, "warm")
		if detail then
			-- The gaps between its belly plates.
			ax, ay = point(d0 + 0.5 * k, -h0 * 0.97)
			cx, cy = point(d0 - 0.3 * k, -h0 * 0.34)
			put(ax, ay, cx, cy, z + 0.1, 0.2 * k * thin, 0.9, if power > 0.2 then "hot" else "warm")
			if i % 2 == 0 then
				-- A glow round it.
				ax, ay = point(math.max(0, d0 - length / segments), 0)
				put(ax, ay, x1, y1, -7, (h0 + h1) * 1.35 + (1.4 + 3 * power) * k, 0.035 + 0.07 * power, if power > 0 then "warm" else "edge")
			end
			-- Scales: rows of hooks, every other one higher.
			local up = if i % 2 == 0 then 0.55 else 0.12
			local mid = (d0 + d1) / 2
			local gx, gy = point(mid - 0.5 * k * thin, h0 * (up + 0.27))
			local mx, my = point(mid + 0.45 * k * thin, h0 * up)
			local nx, ny = point(mid - 0.5 * k * thin, h0 * (up - 0.27))
			put(gx, gy, mx, my, z + 0.1, 0.17 * k * thin, 0.4 + 0.6 * power, if power > 0.2 then "hot" else "edge")
			put(mx, my, nx, ny, z + 0.1, 0.17 * k * thin, 0.4 + 0.6 * power, if power > 0.2 then "hot" else "edge")
		end
		-- Blades of fire down its back, tallest behind the head, but none where you sit.
		if (not detail or i % 2 == 0) and math.abs(d0 - DragonRide.NECK * k) > 4.2 * k then
			local tall = k * (2.1 + 2.2 * (1 - Ink.smooth(u0 / 0.16))) * (1 - 0.6 * u0)
			local wave = 0.25 * tall * math.sin(t * 7 - d0 / k * 0.6)
			ax, ay = point(d0 - 0.3 * k, h0 * 0.9)
			local qx, qy = point(d0 + 0.5 * tall, h0 + 0.62 * tall)
			cx, cy = point(d0 + 1.25 * tall + wave * 0.4, h0 + tall + wave * 0.3)
			put(ax, ay, qx, qy, z - 0.05, 0.85 * k * thin, 1, if power > 0.2 then "hot" else "ember")
			put(qx, qy, cx, cy, z - 0.05, 0.4 * k * thin, 1, "warm")
		end
	end
	-- A flame on the end of the tail.
	for i = -2, 2 do
		local ax, ay, z = point(length - 1.5 * k, 0)
		local bx, by = point(length + 2.2 * k, 0.75 * i * k)
		local cx, cy = point(length + (6 - 0.7 * math.abs(i)) * k, (1.1 * i + 0.7 * math.sin(t * 6 + i)) * k)
		put(ax, ay, bx, by, z, 0.6 * k, 1, "ember")
		put(bx, by, cx, cy, z + 0.02, 0.3 * k, 0.95, "warm")
	end

	-- Legs, the far one of each pair behind the body and darker. Swept back, claws out.
	for l, at in LEGS do
		for far = 0, 1 do
			local d = (at + 3.2 * far) * k
			if head - d < 0 then
				continue
			end
			local h = DragonRide.halfAt(p, d)
			local kick = 0.5 * math.sin(t * 3.1 + l * 2 + far * 1.4)
			local size = k * (if l == 1 then 1 else 0.88)
			local function on(a: number, o: number): (number, number)
				local x, y = point(d - a * size, -h * 0.45 - o * size)
				return x, y
			end
			local _, _, bodyZ = point(d, 0)
			local z = bodyZ + (if far == 0 then 0.5 else -0.4)
			local fill: Ink.Tint = "deep"
			local hx, hy = on(0, 0)
			local kx, ky = on(-2.6 + 0.3 * kick, 2.4)
			local fx, fy = on(0.3 + kick, 4.1)
			put(hx, hy, kx, ky, z, 1.9 * size, 1, fill)
			put(kx, ky, fx, fy, z, 1.15 * size, 1, fill)
			local glow = if far == 0 then 1 else 0.45
			-- Rim light down the back of the leg.
			local rx, ry = on(-0.8, -0.3)
			local sx, sy = on(-3.3 + 0.3 * kick, 2.5)
			local ex, ey = on(-0.1 + kick, 4.55)
			put(rx, ry, sx, sy, z + 0.1, 0.28 * size, glow, "edge")
			put(sx, sy, ex, ey, z + 0.1, 0.26 * size, glow, "edge")
			-- A tuft at the elbow.
			local tx, ty = on(-5.2, 2.2 + 0.4 * kick)
			put(sx, sy, tx, ty, z - 0.05, 0.42 * size, glow, "ember")
			for c = -1, 2 do
				local ax, ay = on(0.4 + kick, 4.2)
				local mx, my = on(1.7 + kick - 0.25 * math.abs(c), 4.1 + 0.75 * c)
				local nx, ny = on(2.3 + kick - 0.3 * math.abs(c), 4.9 + 0.85 * c)
				put(ax, ay, mx, my, z + 0.05, 0.5 * size, glow, if far == 0 then "edge" else fill)
				put(mx, my, nx, ny, z + 0.12, 0.26 * size, glow, "hot")
			end
		end
	end

	-- The head.
	local hx, hy, hz, c, s, over = headFrame(p, head, t, sway, look.stopped)
	local size = HEAD * k
	local function on(x: number, y: number): (number, number)
		y *= over
		return hx + size * (x * c - y * s), hy + size * (x * s + y * c)
	end
	local open = 0.1 + 0.5 * roar
	local jc, js = math.cos(-open), math.sin(-open)
	local function jaw(x: number, y: number): (number, number)
		x, y = x - 0.1, y + 0.3
		return on(0.1 + x * jc - y * js, -0.3 + x * js + y * jc)
	end
	local function trace(at: (number, number) -> (number, number), pts: { number }, z: number, width: number, tint: Ink.Tint, taper: boolean?, alpha: number?)
		local ax, ay = at(pts[1], pts[2])
		local n = #pts // 2
		for i = 2, n do
			local bx, by = at(pts[i * 2 - 1], pts[i * 2])
			put(ax, ay, bx, by, z, size * width * (if taper then 1 - 0.75 * (i - 2) / (n - 1) else 1), alpha or 1, tint)
			ax, ay = bx, by
		end
	end
	-- Mane: tongues of fire streaming back from behind the jaw, over the neck.
	local strands = if detail then 11 else 5
	for w = 1, strands do
		local v = (w - 1) / (strands - 1) -- 0 = top
		local root = -0.95 + 0.5 * Ink.hash(w, 91) + 0.3 * math.sin(v * math.pi)
		local ax, ay = on(root, 0.88 - 1.62 * v)
		local long = 2.8 + 1.1 * math.sin(v * math.pi) + 0.5 * (w % 2)
		for i = 1, 6 do
			local u = i / 6
			local curl = (0.5 - v) * 1.5 * math.sin(u * 2.2) + 0.42 * u * math.sin(t * 7 - u * 4.5 + w * 1.7)
			local bx, by = on(root - long * u, 0.88 - 1.62 * v + curl)
			put(ax, ay, bx, by, hz + 0.46 + 0.01 * w, size * (if i == 1 then 0.22 else 0.36 * (1 - 0.9 * (i - 1) / 5)), 1 - 0.25 * u, if i == 6 and w % 2 == 0 then "hot" elseif w % 2 == 1 then "ember" else "warm")
			ax, ay = bx, by
		end
	end
	-- Antlers, the far one a little behind.
	for far = 1, 0, -1 do
		for _, a in ANTLER do
			trace(function(x: number, y: number): (number, number)
				return on(x + 0.45 * far, y - 0.12 * far)
			end, a, hz + (if far == 1 then 0.25 else 0.75), 0.24, if far == 1 then "belly" else "warm", true)
		end
	end
	-- Fire in its throat.
	if roar > 0.05 then
		for i = -1, 1 do
			local ax, ay = on(-0.1, -0.35)
			local bx, by = on(1.9, -0.45 - 0.35 * roar + 0.3 * i)
			put(ax, ay, bx, by, hz + 0.32, size * 0.34, roar, if i == 0 then "hot" else "ember")
		end
	end
	local step = if detail then 0.17 else 0.3
	for x = -1.3 + step / 2, 2.85, step do
		local ax, ay = on(x, heightAt(SKULL_TOP, x))
		local bx, by = on(x, heightAt(SKULL_LIP, x))
		put(ax, ay, bx, by, hz + 0.45, size * step * 1.1, 1, "deep")
	end
	for x = -0.5 + step / 2, 2.45, step do
		local ax, ay = jaw(x, if x < 0.1 then -0.34 - (0.1 - x) else heightAt(JAW_TOP, x))
		local bx, by = jaw(x, heightAt(JAW_LOW, x))
		put(ax, ay, bx, by, hz + 0.4, size * step * 1.1, 1, "belly")
	end
	for _, f in FANGS do
		local ax, ay = on(f[1], f[2])
		local mx, my = on(f[1] + 0.05, f[2] - f[3] * 0.55)
		local bx, by = on(f[1] - f[4], f[2] - f[3])
		put(ax, ay, mx, my, hz + 0.62, size * 0.15, 1, "hot")
		put(mx, my, bx, by, hz + 0.62, size * 0.08, 1, "hot")
	end
	-- The lower ones only show when it opens its mouth, but for the longest.
	for i, f in LOWER_FANGS do
		if i > 1 and roar < 0.25 then
			break
		end
		local ax, ay = jaw(f[1], f[2])
		local mx, my = jaw(f[1] + 0.05, f[2] + f[3] * 0.55)
		local bx, by = jaw(f[1] - f[4], f[2] + f[3])
		put(ax, ay, mx, my, hz + 0.58, size * 0.14, 1, "hot")
		put(mx, my, bx, by, hz + 0.58, size * 0.075, 1, "hot")
	end
	trace(on, SKULL_TOP, hz + 0.6, 0.13, "edge")
	trace(on, SKULL_LIP, hz + 0.6, 0.09, "edge")
	trace(jaw, JAW_TOP, hz + 0.55, 0.08, "edge")
	trace(jaw, JAW_LOW, hz + 0.55, 0.11, "warm")
	trace(on, CHEEK, hz + 0.6, 0.08, "edge", true, 0.7)
	-- A heavy brow, and the eye burning under it.
	local flick = 0.85 + 0.15 * math.sin(t * 13)
	local ex0, ey0 = on(0.46, 0.69)
	local ex1, ey1 = on(1.22, 0.3)
	for i = 1, 4 do
		-- Pointed at both ends.
		local u0, u1 = (i - 1) / 4, i / 4
		local wide = size * (if i == 1 or i == 4 then 0.12 else 0.23)
		local ax, ay = ex0 + (ex1 - ex0) * u0, ey0 + (ey1 - ey0) * u0
		local bx, by = ex0 + (ex1 - ex0) * u1, ey0 + (ey1 - ey0) * u1
		put(ax, ay, bx, by, hz + 0.64, wide * 2.2, 0.3 * flick, "eye")
		put(ax, ay, bx, by, hz + 0.66, wide, 1, "eye")
	end
	local px0, py0 = on(0.8, 0.54)
	local px1, py1 = on(1.0, 0.43)
	put(px0, py0, px1, py1, hz + 0.68, size * 0.1, 1, "hot")
	trace(on, BROW, hz + 0.7, 0.17, "warm")
	-- Spikes behind the jaw, a beard under it.
	for i = 0, 2 do
		local ax, ay = on(-0.5 - 0.12 * i, 0.1 - 0.35 * i)
		local bx, by = on(-1.45 - 0.05 * i, 0.12 - 0.55 * i)
		put(ax, ay, bx, by, hz + 0.63, size * 0.13, 1, "edge")
	end
	for i = 0, if detail then 4 else 2 do
		local ax, ay = jaw(1.9 - 0.42 * i, -0.62 - 0.05 * i)
		for j = 1, 3 do
			local u = j / 3
			local bx, by = jaw(1.9 - 0.42 * i - 0.9 * u ^ 1.4, -0.62 - 0.05 * i - (1.15 - 0.12 * i) * u + 0.12 * u * math.sin(t * 6 + i - u * 3))
			put(ax, ay, bx, by, hz + 0.35, size * 0.17 * (1.15 - u), 1, if i % 2 == 0 then "warm" else "ember")
			ax, ay = bx, by
		end
	end
	-- Long whiskers from the nose.
	for w = 0, 1 do
		local ax, ay = on(2.65, 0.4)
		for i = 1, 10 do
			local u = i / 10
			local y = 0.4 + (if w == 0 then 1.3 * math.sin(u * 2.6) else -2.6 * u ^ 1.3) + 0.45 * u * math.sin(t * 4.5 - u * 5 + w * 2)
			local bx, by = on(2.65 + (if w == 0 then 0.8 else 0.35) * math.sin(u * math.pi) - (if w == 0 then 5.6 else 3.6) * u * u, y)
			put(ax, ay, bx, by, hz + 0.72, size * 0.1 * (1 - 0.75 * u), 1, "warm")
			ax, ay = bx, by
		end
	end
	-- Its eye leaves a streak of red behind it.
	if detail and sway < 0.5 then
		local ax, ay = ex0, ey0
		for i = 1, 7 do
			local bx, by = point(i * 1.7 * k, 0.6 * size)
			put(ax, ay, bx, by, hz + 0.74, size * 0.13 * (1 - i / 8), (1 - i / 8) * (1 - 2 * sway), "eye")
			ax, ay = bx, by
		end
	end

	-- Lightning crawling over it, jumping about fifteen times a second.
	if look.spark > 0.05 then
		local beat = math.floor(t * 15)
		for i = 1, if detail then 5 else 2 do
			if Ink.hash(i, beat % 97) > 0.35 then
				local d = (4 + 62 * Ink.hash(i, beat % 89 + 3)) * k
				local side = if Ink.hash(i, beat % 83 + 5) > 0.5 then 1.5 else -1.5
				local ax, ay, z = point(d, DragonRide.halfAt(p, d) * side)
				local bx, by = point(d + 9 * k, DragonRide.halfAt(p, d + 9 * k) * side * 1.3)
				if math.min(ay, by) > 0 then
					Ink.bolt(line, ax, ay, bx, by, z + 0.9, 0.28 * k, look.spark, "hot", 6, 0.22, beat % 71 + i)
				end
			end
		end
	end
end

-- Its eyes, seen from the front, in the dark before it comes. `size` is half as wide as one
-- eye. `open` 0..1 (a bit over 1 = glaring), `glance` -1..1 = which way it looks, `gleam`
-- 0..1 = a flash of light passing over them.
function DragonRide.eyes(line: Ink.Line, x: number, y: number, z: number, size: number, open: number, glance: number, gleam: number, t: number, detail: boolean)
	if open <= 0.01 then
		return
	end
	local cols = if detail then 17 else 9
	for side = -1, 1, 2 do
		-- u: -1 = the inner corner, 1 = the outer one, which sits higher. v: up.
		local function at(u: number, v: number): (number, number)
			return x + side * (1.75 + u) * size, y + (0.4 * u + v) * size
		end
		local function lid(u: number): number
			return math.max(0, 1 - u * u) ^ 0.75
		end
		-- A red glow round it, in thin uprights too so its edge stays smooth.
		local bands = if detail then 26 else 10
		for i = 1, if detail then 3 else 1 do
			local far = 1.08 + 0.17 * i
			for n = 1, bands do
				local u = (n - 0.5) / bands * 2 - 1
				local h = math.sqrt(1 - u * u) * (0.3 + 0.2 * i) * (0.35 + 0.65 * open)
				local ax, ay = at(u * far + 0.08, -h)
				local bx, by = at(u * far + 0.08, h * 0.9)
				line(ax, ay, bx, by, z - 0.1 - 0.1 * i, 2 * far * size / bands, 0.055 * math.min(1, open * 2), "eye")
			end
		end
		-- The eye, one thin upright at a time: red, burning orange in the middle.
		local wide = 2 * size / cols * 1.15
		for i = 1, cols do
			local u = (i - 0.5) / cols * 2 - 1
			local h = lid(u) * open
			local ax, ay = at(u, -0.36 * h)
			local bx, by = at(u, 0.5 * h * (0.75 + 0.12 * (u + 1)))
			line(ax, ay, bx, by, z, wide, 1, "eye")
			local core = math.max(0, 1 - ((u - 0.35 * side * glance) / 0.62) ^ 2)
			if core > 0.05 then
				ax, ay = at(u, -0.24 * h * core)
				bx, by = at(u, 0.3 * h * core)
				line(ax, ay, bx, by, z + 0.05, wide, 1, "ember")
			end
		end
		-- The slit of its pupil, and a glint in it.
		local px, py = at(0.35 * side * glance, 0.42 * open)
		local qx, qy = at(0.35 * side * glance, -0.33 * open)
		Ink.sliver(line, px, py, qx, qy, z + 0.1, size * 0.34, 1, "deep", 11)
		px, py = at(0.35 * side * glance - 0.16 * side, 0.24 * open)
		qx, qy = at(0.35 * side * glance - 0.1 * side, 0.1 * open)
		Ink.sliver(line, px, py, qx, qy, z + 0.11, size * 0.1, math.min(1, open), "hot", 3)
		-- Lids of light, and a heavy brow.
		local ax, ay = at(-1, 0)
		local cx, cy = at(-1, 0)
		local n = if detail then 10 else 6
		for i = 1, n do
			local u = i / n * 2 - 1
			local bx, by = at(u, 0.5 * lid(u) * open * (0.75 + 0.12 * (u + 1)))
			line(ax, ay, bx, by, z + 0.12, size * 0.09, math.min(1, open * 3), "warm")
			ax, ay = bx, by
			bx, by = at(u, -0.36 * lid(u) * open)
			line(cx, cy, bx, by, z + 0.12, size * 0.06, math.min(1, open * 3), "ember")
			cx, cy = bx, by
		end
		ax, ay = at(-1.45, 0.16 + 0.2 * open)
		cx, cy = at(1.75, 0.2 + 0.42 * open)
		Ink.sliver(line, ax, ay, cx, cy, z + 0.15, size * 0.24, math.min(1, open * 1.5), "deep", 7, side * 0.22 * size)
		Ink.sliver(line, ax, ay + 0.1 * size, cx, cy + 0.1 * size, z + 0.16, size * 0.1, math.min(1, open * 1.5), "edge", 7, side * 0.22 * size)
		-- Red fire trailing off the outer corner.
		for i = 1, if detail then 5 else 2 do
			local long = (1 + 0.45 * Ink.hash(i, 15)) * open
			local wave = 0.16 * math.sin(t * 9 + i * 2.1)
			ax, ay = at(0.85, 0.05 * i - 0.1)
			cx, cy = at(0.95 + long, 0.25 * i - 0.1 + wave)
			Ink.sliver(line, ax, ay, cx, cy, z - 0.05, size * 0.2, 0.75, if i % 2 == 0 then "ember" else "eye", 5, side * (0.25 + wave) * size)
		end
	end
	if gleam > 0 and gleam < 1 then
		-- Light runs along both of them, and a long glint turns on one.
		local on = math.sin(math.pi * gleam ^ 0.55)
		Ink.sliver(line, x - 6.5 * size * on, y + 0.12 * size, x + 6.5 * size * on, y + 0.12 * size, z + 0.4, size * 0.16 * on, on, "hot", 12)
		Ink.sliver(line, x - 4.5 * size * on, y + 0.12 * size, x + 4.5 * size * on, y + 0.12 * size, z + 0.3, size * 0.6 * on, 0.3 * on, "eye", 12)
		local gx, gy = x - 1.3 * size, y + 0.1 * size
		for i = 0, 2 do
			local a = 1.15 + 0.5 * gleam + i * 2.2
			local r = size * on * (if i == 0 then 2.9 else 1.3)
			Ink.sliver(line, gx - math.cos(a) * r, gy - math.sin(a) * r, gx + math.cos(a) * r, gy + math.sin(a) * r, z + 0.5, size * 0.2 * on, on, "hot", 7)
		end
	end
end

-- A blast of white fire from (x, y) toward `angle`, widening as it goes.
function DragonRide.blast(line: Ink.Line, x: number, y: number, z: number, angle: number, reach: number, wide: number, t: number, power: number, detail: boolean)
	if power <= 0.01 then
		return
	end
	local c, s = math.cos(angle), math.sin(angle)
	local count = if detail then 20 else 10
	for layer = 1, 3 do
		local tint: Ink.Tint = if layer == 1 then "ember" elseif layer == 2 then "warm" else "hot"
		local thick = if layer == 1 then 1 elseif layer == 2 then 0.68 else 0.36
		for i = 1, count do
			local u0, u1 = (i - 1) / count, i / count
			local bulge = 0.86 + 0.14 * math.sin(u1 * 26 - t * 46 + layer)
			local sway = 0.12 * wide * u1 * math.sin(u1 * 9 - t * 30)
			local a, b = reach * u0, reach * u1
			line(x + a * c - sway * s, y + a * s + sway * c, x + b * c - sway * s, y + b * s + sway * c, z + layer * 0.1, wide * power * thick * bulge * (0.22 + 0.78 * u1 ^ 0.7), power * (if layer == 1 then 0.45 elseif layer == 2 then 0.8 else 1), tint)
		end
	end
	-- Tongues of flame licking off its edges.
	for i = 1, if detail then 26 else 10 do
		local life = (t * (2 + Ink.hash(i, 71)) + i / 26) % 1
		local side = if i % 2 == 0 then 1 else -1
		local a = reach * (0.05 + 0.85 * life)
		local o = side * wide * 0.5 * power * (0.25 + 0.75 * life)
		local b, q = a + reach * 0.1, o + side * wide * 0.3 * Ink.hash(i, 72)
		Ink.sliver(line, x + a * c - o * s, y + a * s + o * c, x + b * c - q * s, y + b * s + q * c, z, wide * 0.17 * (0.4 + life), power * (1 - life), if i % 3 == 0 then "warm" else "ember", 3)
	end
end

local FLAMES = 64
-- Fire pouring out of (x, y) toward `angle`, up to `reach` studs. `power` 0..1.
function DragonRide.fire(line: Ink.Line, x: number, y: number, z: number, angle: number, reach: number, t: number, power: number, detail: boolean)
	if power <= 0.01 then
		return
	end
	local c, s = math.cos(angle), math.sin(angle)
	local count = if detail then FLAMES else FLAMES // 2
	for i = 1, count do
		local life = (t * (1.5 + 0.7 * Ink.hash(i, 1)) + i / count) % 1
		local spread = (Ink.hash(i, 2) - 0.5) * 2
		local function at(u: number): (number, number)
			local along = reach * power * (1 - (1 - u) ^ 1.7)
			local out = spread * reach * (0.03 + 0.2 * u) + 0.03 * reach * u * math.sin(t * 9 + i)
			local lift = 0.1 * reach * u * u -- hot air rises
			return x + along * c - out * s, y + along * s + out * c + lift
		end
		local ax, ay = at(life)
		local bx, by = at(math.min(1, life + 0.17 + 0.1 * Ink.hash(i, 3)))
		local wide = reach * (0.014 + 0.034 * math.sin(math.pi * math.min(1, life * 1.15 + 0.08)))
		local tint: Ink.Tint = if life < 0.28 then "hot" elseif life < 0.6 then "warm" else "ember"
		Ink.sliver(line, ax, ay, bx, by, z - life, wide, power * (1 - life) ^ 0.8 * 0.85, tint, 3)
	end
end

return DragonRide
