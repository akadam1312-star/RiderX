--!strict
-- The dragon of the Dragon Rider win animation: the path it flies and how its body lies
-- along that path. It comes up out of the road ahead of you, turns over, sweeps in low
-- behind you and scoops you up, takes you round a loop, and ends with its head raised over
-- the coil. Its head is the Jade Wyrm spirit's (shared/PhaseSpirit).
-- Pure maths, drawn in strokes (shared/Ink). x is measured from where you finished, y from
-- the ground.

local Ink = require("./Ink")
local PhaseSpirit = require("./PhaseSpirit")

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
}

local DragonRide = {}

DragonRide.NECK = 9 -- you sit this far behind its head
DragonRide.HALF = 2.1 -- half as thick as this

local BODY = 92 -- its length
local STEP = 0.5 -- studs, at full size
local SEGMENTS = 54
local HEAD = 3.1 -- size of the head
local LOOK = 3 -- studs ahead and behind that decide which way the path runs

-- Where the head goes: x, y, depth. The loop comes last, in front of the rest.
local WAY = {
	{ 46, -46, -5 }, { 44, -24, -5 }, { 42, -4, -5 }, { 38, 16, -4.5 }, { 27, 31, -4 }, { 9, 36, -3.5 }, { -11, 32, -3 }, { -25, 21, -2 }, { -25, 9, -1 }, { -14, 3.2, 0 },
	{ 0, 2.5, 0.5 }, { 14, 4, 1 }, { 25, 11, 1.5 }, { 28, 22, 2 }, { 21, 31, 2.5 }, { 9, 32, 3 }, { 0, 24, 3.5 }, { 1, 13, 4 }, { 9.5, 7, 4.5 }, { 20, 8, 5 }, { 28, 14, 5.5 }, { 35, 21, 6 }, { 43, 25, 6 },
}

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
	return { k = k, step = step, xs = xs, ys = ys, zs = zs, length = length, surface = surface, pick = pick, finish = length }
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

-- A point of the body: `d` studs behind the head, `off` studs out toward its back. `sway`
-- is how much it ripples (it does once it has come to rest). Returns x, y, depth.
function DragonRide.body(p: Path, head: number, d: number, off: number, t: number, sway: number): (number, number, number)
	local s = math.max(0, head - d)
	local x, y, z = onPath(p, s)
	local dx, dy = heading(p, s)
	local ripple = sway * p.k * (0.35 + 0.65 * Ink.smooth((d - 6) / 20)) * math.sin(d / p.k * 0.17 - t * 2.4)
	return x - dy * (off + ripple), y + dx * (off + ripple), z
end

-- Which way the body runs there, as an angle.
function DragonRide.angle(p: Path, head: number, d: number): number
	local dx, dy = heading(p, math.max(0, head - d))
	return math.atan2(dy, dx)
end

-- Half as thick as the body, `u` of the way down it: slim neck, full chest, long tail.
local function half(u: number): number
	return DragonRide.HALF * (0.68 + 0.32 * Ink.smooth(u / 0.16)) * (1 - 0.94 * Ink.smooth((u - 0.3) / 0.7) ^ 1.15)
end

function DragonRide.halfAt(p: Path, d: number): number
	return p.k * half(math.clamp(d / (BODY * p.k), 0, 1))
end

local function headFrame(p: Path, head: number, t: number, sway: number): (number, number, number, number, number)
	local x, y, z = DragonRide.body(p, head, 0, 0, t, sway)
	local a = DragonRide.angle(p, head, 0) + sway * 0.06 * math.sin(t * 2.4)
	return x, y, z, math.cos(a), math.sin(a)
end

-- Its mouth, and the way it points.
function DragonRide.mouth(p: Path, head: number, t: number, sway: number): (number, number, number, number)
	local x, y, z, c, s = headFrame(p, head, t, sway)
	local size = HEAD * p.k
	return x + size * (1.9 * c + 0.25 * s), y + size * (1.9 * s - 0.25 * c), z, math.atan2(s, c) - 0.12
end

-- Draw it with its head `head` studs along the path. `roar` 0..1 opens its mouth. What is
-- under the ground isn't drawn. `power` fades the whole dragon.
function DragonRide.draw(line: Ink.Line, p: Path, head: number, t: number, sway: number, roar: number, power: number, detail: boolean)
	local k = p.k
	local segments = if detail then SEGMENTS else SEGMENTS // 2
	local length = BODY * k
	local function put(ax: number, ay: number, bx: number, by: number, z: number, width: number, alpha: number, tint: Ink.Tint)
		local low = math.min(ay, by)
		local out = math.clamp((low + 0.6 * k) / (1.2 * k), 0, 1)
		if out * alpha * power > 0.02 and width > 0.01 then
			line(ax, ay, bx, by, z, width, alpha * power * out, tint)
		end
	end
	local function point(d: number, off: number): (number, number, number)
		return DragonRide.body(p, head, d, off, t, sway)
	end
	local bx0, by0 = point(0, 0)
	for i = 1, segments do
		local u0, u1 = (i - 1) / segments, i / segments
		local d0, d1 = u0 * length, u1 * length
		local h0, h1 = half(u0) * k, half(u1) * k
		local x1, y1, z = point(d1, 0)
		-- The body: solid, so a coil hides what is behind it.
		local ox, oy = (bx0 - x1) * 0.12, (by0 - y1) * 0.12
		put(bx0 + ox, by0 + oy, x1 - ox, y1 - oy, z, h0 + h1, 1, "deep")
		bx0, by0 = x1, y1
		-- Its back and its belly in light.
		for side = -1, 1, 2 do
			local ax, ay = point(d0, h0 * side)
			local cx, cy = point(d1, h1 * side)
			put(ax, ay, cx, cy, z + 0.12, k * (if side == 1 then 0.42 else 0.3) * (1 - 0.6 * u1), 1, if side == 1 then "edge" else "warm")
		end
		if detail then
			if i % 2 == 0 then
				-- A glow round it.
				local ax, ay = point(math.max(0, d0 - length / segments), 0)
				put(ax, ay, x1, y1, -7, (h0 + h1) * 1.5 + 1.6 * k, 0.06 * (1 - 0.6 * u1), "edge")
			end
			-- Belly plates, and scales down its side.
			local ex, ey = point(d0, -h0 * 0.95)
			local fx, fy = point(d0 - 0.5 * k, -h0 * 0.35)
			put(ex, ey, fx, fy, z + 0.1, 0.2 * k * (1 - 0.5 * u1), 0.75, "warm")
			local mid = (d0 + d1) / 2
			local gx, gy = point(mid - 0.55 * k * (1 - u1), h0 * 0.5)
			local hx, hy = point(mid + 0.25 * k, h0 * 0.12)
			local ix, iy = point(mid - 0.55 * k * (1 - u1), -h0 * 0.18)
			put(gx, gy, hx, hy, z + 0.1, 0.16 * k * (1 - 0.5 * u1), 0.5, "edge")
			put(hx, hy, ix, iy, z + 0.1, 0.16 * k * (1 - 0.5 * u1), 0.5, "edge")
		end
		-- Spikes down its back, leaning toward the tail, but not where you sit.
		if (not detail or i % 2 == 0) and math.abs(d0 - DragonRide.NECK * k) > 3.6 * k then
			local tall = 1.9 * k * (1 - 0.65 * u0)
			local ax, ay = point(d0, h0)
			local mx, my = point(d0 + 0.35 * tall, h0 + 0.6 * tall)
			local cx, cy = point(d0 + tall, h0 + tall)
			put(ax, ay, mx, my, z + 0.08, 0.5 * k * (1 - 0.5 * u0), 1, "warm")
			put(mx, my, cx, cy, z + 0.08, 0.24 * k * (1 - 0.5 * u0), 1, "warm")
		end
	end
	-- A plume on the end of the tail.
	for i = -1, 1 do
		local ax, ay, z = point(length, 0)
		local bx, by = point(length + 2.4 * k, 1.1 * i * k)
		local cx, cy = point(length + 4.6 * k, (1.5 * i + 0.5 * math.sin(t * 5 + i)) * k)
		put(ax, ay, bx, by, z, 0.4 * k, 0.95, "warm")
		put(bx, by, cx, cy, z, 0.22 * k, 0.8, "warm")
	end

	-- The head.
	local hx, hy, hz, c, s = headFrame(p, head, t, sway)
	local size = HEAD * k
	local function on(x: number, y: number): (number, number)
		return hx + size * (x * c - y * s), hy + size * (x * s + y * c)
	end
	local open = 0.12 + 0.42 * roar
	local jc, js = math.cos(-open), math.sin(-open)
	local function jaw(x: number, y: number): (number, number)
		local w = math.clamp((x + 0.7) / 1.3, 0, 1)
		return x + (x * jc - y * js - x) * w, y + (x * js + y * jc - y) * w
	end
	-- Mane and whiskers stream back.
	for w = 1, if detail then 7 else 3 do
		local from = 0.75 - 0.2 * w
		local ax, ay = on(-0.5, from)
		local long = 3.4 - 0.18 * math.abs(w - 3)
		for i = 1, 6 do
			local u = i / 6
			local bx, by = on(-0.5 - long * u, from * (1 + 0.9 * u) + 0.26 * u * math.sin(t * 6 - u * 4 + w * 1.3))
			put(ax, ay, bx, by, hz + 0.3, 0.42 * k * (1 - 0.85 * u), 1 - 0.4 * u, if w % 2 == 0 then "warm" else "edge")
			ax, ay = bx, by
		end
	end
	for w = 0, 1 do
		local ax, ay = on(2.35, 0.3)
		for i = 1, 9 do
			local u = i / 9
			local y = 0.3 + (if w == 0 then 0.9 else -1.3) * math.sin(u * 2.6) + 0.4 * u * math.sin(t * 5 - u * 5 + w * 2)
			local bx, by = on(2.35 - 5.4 * u + 1.3 * math.sin(u * math.pi), y)
			put(ax, ay, bx, by, hz + 0.6, 0.3 * k * (1 - 0.75 * u), 1 - 0.6 * u, "warm")
			ax, ay = bx, by
		end
	end
	for _, f in PhaseSpirit.DRAGON_HEAD_FILL do
		local ax, ay = on(f[1], f[2])
		local bx, by = on(f[1], f[3])
		put(ax, ay, bx, by, hz + 0.4, 0.56 * size, 1, "deep")
	end
	for _, l in PhaseSpirit.DRAGON_HEAD do
		if l.detail and not detail then
			continue
		end
		local ax, ay, bx, by = l.ax, l.ay, l.bx, l.by
		if l.jaw then
			ax, ay = jaw(ax, ay)
			bx, by = jaw(bx, by)
		end
		ax, ay = on(ax, ay)
		bx, by = on(bx, by)
		put(ax, ay, bx, by, hz + 0.7, l.w * size * 1.05, l.a, if l.tint == "accent" then "warm" else "edge")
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
		local tint: Ink.Tint = if life < 0.3 then "hot" elseif life < 0.72 then "warm" else "edge"
		Ink.sliver(line, ax, ay, bx, by, z - life, wide, power * (1 - life) ^ 0.8 * 0.85, tint, 3)
	end
end

return DragonRide
