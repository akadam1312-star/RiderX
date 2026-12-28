--!strict
-- What Ashborn turns into while it phases: a great phoenix that bursts out of the ashes under
-- the road and beats its burning wings over the car, long tail plumes streaming behind. When
-- the phase ends it throws its wings back and shoots up and ahead like a comet.
-- Pure maths, run by shared/PhaseSpirit.

local Kit = require("./SpiritKit")

type State = Kit.State
type Tint = Kit.Tint

local smooth, place = Kit.smooth, Kit.place

local PhoenixSpirit = {}

local Z = Kit.BACK_Z
local BEAT = 4.6 -- radians a second of its wings
local PRIMARIES = 9 -- the long feathers at the end of a wing
local SECONDARIES = 6 -- and the ones along the arm
local PLUMES = 5
local PLUME_JOINTS = 8
local EMBERS = 14

-- Body, x forward and y up from the middle of its chest: rump, back, shoulder, breast, belly.
local BODY = { -3.4, -0.75, -2.0, 0.55, 0.0, 1.35, 1.7, 1.45, 2.5, 0.5, 2.1, -0.75, 0.6, -1.5, -1.6, -1.45 }
local BODY_CUTS = { { 1, 2, 8 }, { 2, 7, 8 }, { 2, 3, 7 }, { 3, 6, 7 }, { 3, 4, 6 }, { 4, 5, 6 } }
local BREAST = { 1.9, 0.95, 2.35, 0.3, 1.95, -0.65, 0.5, -1.3, -1.3, -1.25, 0.4, -0.35 }
local BREAST_CUTS = { { 1, 2, 6 }, { 2, 3, 6 }, { 3, 4, 6 }, { 4, 5, 6 } }

function PhoenixSpirit.colors(body: { number }, accent: { number }): { [Tint]: { number } }
	local function mix(a: { number }, b: { number }, t: number): { number }
		return { a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, a[3] + (b[3] - a[3]) * t }
	end
	local white, black = { 1, 1, 1 }, { 0, 0, 0 }
	return {
		deep = mix(body, black, 0.62),
		hide = mix(body, black, 0.2),
		sheen = mix(mix(body, accent, 0.55), white, 0.06),
		belly = mix(mix(body, accent, 0.4), black, 0.18),
		fire = mix(accent, black, 0.08),
		fireDark = mix(mix(body, accent, 0.3), black, 0.42),
		hot = mix(accent, white, 0.62),
		claw = mix(accent, white, 0.3),
		accent = accent,
		halo = mix(body, accent, 0.35),
		mist = mix(accent, body, 0.35),
		mote = mix(accent, white, 0.35),
	}
end

function PhoenixSpirit.step(s: State)
	local pen = Kit.pen(s)
	local line, dot, tri = pen.line, pen.dot, pen.tri
	local time = s.time
	local out, gone = smooth(s.appear), smooth(s.leave)
	local shown = smooth(s.appear * 2.4) * (1 - smooth((s.leave - 0.5) / 0.5))
	local burst = smooth(s.appear * 2) * (1 - smooth((s.appear - 0.45) / 0.55))
	local size = 1.12 * (0.45 + 0.55 * out)

	-- The bird is stiff, or it would warp over every bump; only its plumes follow the path.
	local surge = -5 * (1 - out) + 17 * s.leave * s.leave
	local stand = Kit.stand(s, 0.5, 8)
	local bob = 0.45 * math.sin(time * BEAT - 1.1)
	local mx, my = 0.4 + surge, 5.3 - 7.5 * (1 - out) + bob * out + 9 * s.leave * s.leave
	local pitch = 0.28 + 0.05 * math.sin(time * BEAT) + 0.5 * (1 - out) + 0.35 * gone
	local pc, ps = math.cos(pitch), math.sin(pitch)
	local function local2(x: number, y: number): (number, number)
		return mx + size * (x * pc - y * ps), my + size * (x * ps + y * pc)
	end
	local function at(x: number, y: number): (number, number)
		return stand(local2(x, y))
	end
	local function fill(pts: { number }, cuts: { { number } }, z: number, tint: Tint, detail: boolean)
		for _, c in cuts do
			local ax, ay = at(pts[c[1] * 2 - 1], pts[c[1] * 2])
			local bx, by = at(pts[c[2] * 2 - 1], pts[c[2] * 2])
			local cx, cy = at(pts[c[3] * 2 - 1], pts[c[3] * 2])
			tri(tint, detail, ax, ay, bx, by, cx, cy, z, shown)
		end
	end

	-- Its glow, and the ring of fire it bursts out of.
	local cx, cy = at(0, 0.5)
	for i = 1, 6 do
		dot("halo", true, cx, cy, Z - 0.6 - 0.02 * i, size * (5.5 + 2.4 * i + 0.4 * math.sin(time * 5 + i)), 0.036 * s.density * shown)
	end
	for i = 0, 7 do
		local a = (i + 0.5) / 8 * math.pi
		local r0, r1 = 3 + 7 * s.appear, 4.5 + 9 * s.appear
		local ax, ay = stand(0.5 + math.cos(a) * r0 * 1.2, -0.5 + math.sin(a) * r0)
		local bx, by = stand(0.5 + math.cos(a) * r1 * 1.2, -0.5 + math.sin(a) * r1)
		line(if i % 2 == 0 then "hot" else "fire", i % 2 == 1, ax, ay, bx, by, Z - 0.5, 0.5 * (1 - s.appear) + 0.06, burst)
	end

	-- A feather from (x, y) along `angle`: a long blade with a hot spine.
	local function feather(x: number, y: number, angle: number, long: number, wide: number, z: number, tint: Tint, spine: Tint?, detail: boolean)
		local c, sn = math.cos(angle), math.sin(angle)
		-- Widest a third of the way out, so its edge is a curve and not a wedge.
		local kx, ky = x + c * long * 0.42, y + sn * long * 0.42
		local w = wide / 2
		local ax, ay = at(x, y)
		local lx, ly = at(kx - sn * w, ky + c * w)
		local rx, ry = at(kx + sn * w, ky - c * w)
		local tx, ty = at(x + c * long, y + sn * long)
		tri(tint, detail, ax, ay, lx, ly, rx, ry, z, shown)
		tri(tint, detail, lx, ly, rx, ry, tx, ty, z, shown)
		if spine then
			local qx, qy = at(x + c * long * 0.88, y + sn * long * 0.88)
			line(spine, true, ax, ay, qx, qy, z + 0.03, 0.13 * size, 0.9 * shown)
		end
	end

	-- Tail plumes: ribbons of fire along the way it came, with an eye of flame at each end.
	for i = 1, PLUMES do
		local v = (i - (PLUMES + 1) / 2) / ((PLUMES - 1) / 2) -- -1 = lowest, 1 = highest
		local long = (15 - 3.5 * math.abs(v)) * (0.25 + 0.75 * out) * (1 + 0.25 * gone)
		local rx, ry = local2(-3.1, -0.7 + 0.2 * v)
		local ax, ay = at(-2.6, -0.7 + 0.2 * v)
		local z = Z - 0.42 + 0.02 * i
		for j = 1, PLUME_JOINTS do
			local u = j / PLUME_JOINTS
			local x = rx - long * u
			local y = ry + 3.1 * v * smooth(u * 1.2) - 1.1 * u + (0.25 + 0.95 * u) * math.sin(time * 6 - u * 4.2 + i * 0.9) * u
			-- It leaves the stiff bird and lies down along the path.
			local px, py = stand(x, y)
			local qx, qy = place(s, x, y)
			local k = smooth(u * 1.5)
			local bx, by = px + (qx - px) * k, py + (qy - py) * k
			local fat = (0.42 + 0.75 * math.sin(math.pi * u ^ 0.8)) * size * (0.8 + 0.2 * out)
			line(if i % 2 == 0 then "fireDark" else "hide", false, ax, ay, bx, by, z, fat, shown)
			line(if u > 0.6 then "hot" else "fire", i % 2 == 0, ax, ay, bx, by, z + 0.08, fat * 0.36, shown)
			if j == PLUME_JOINTS then
				-- A flame with a dark heart, like the eye of a peacock's feather.
				local m = math.max(math.sqrt((bx - ax) ^ 2 + (by - ay) ^ 2), 1e-3)
				local tx, ty = (bx - ax) / m, (by - ay) / m
				local function flame(tint: Tint, detail: boolean, from: number, wide: number, to: number, dz: number)
					-- Widest near its middle, like a leaf; further back it looks like an arrow.
					local at0 = from + 0.42 * (to - from)
					local mx, my = bx + tx * size * at0, by + ty * size * at0
					local lx, ly, ox, oy = mx - ty * size * wide, my + tx * size * wide, mx + ty * size * wide, my - tx * size * wide
					tri(tint, detail, bx + tx * size * from, by + ty * size * from, lx, ly, ox, oy, z + dz, shown)
					tri(tint, detail, lx, ly, ox, oy, bx + tx * size * to, by + ty * size * to, z + dz, shown)
				end
				flame("fire", false, -1.3, 0.62, 2.6, 0.1)
				flame("deep", true, -0.55, 0.38, 1.5, 0.12)
				flame("hot", true, -0.1, 0.2, 0.95, 0.14)
			end
			ax, ay = bx, by
		end
	end

	-- Wings, the far one first: held high, never down over the road. The tip lags behind the arm.
	local stroke = math.sin(time * BEAT)
	local lag = math.sin(time * BEAT - 0.8)
	for far = 1, 0, -1 do
		local near = far == 0
		local z = if near then Z + 0.12 else Z - 0.36
		-- Folded back while it is still coming up, and swept back again as it leaves.
		local fold = math.max(1 - smooth(s.appear * 1.25), 0.85 * gone)
		local up = (if near then 1.93 else 1.42) - 0.33 * stroke - 0.28
		up += (2.75 - up) * fold
		local tip = up + 0.12 - 0.3 * lag + 0.2 * fold
		local sx, sy = if near then 0.4 else 1.0, 0.95
		local ex, ey = sx + 2.5 * math.cos(up + 0.42), sy + 2.5 * math.sin(up + 0.42)
		local wx, wy = ex + 2.7 * math.cos(tip - 0.38), ey + 2.7 * math.sin(tip - 0.38)
		local spread = 1 - 0.72 * fold
		-- Along the arm, back to front, then the fan at the end.
		for i = 1, SECONDARIES do
			local u = (i - 0.5) / SECONDARIES
			local x, y
			if u < 0.5 then
				x, y = sx + (ex - sx) * u * 2, sy + (ey - sy) * u * 2
			else
				x, y = ex + (wx - ex) * (u * 2 - 1), ey + (wy - ey) * (u * 2 - 1)
			end
			local a = tip + (1.72 - 0.62 * u) * spread
			feather(x, y, a, 4.0 + 1.3 * u, 1.35, z + 0.006 * i, if near then (if i % 2 == 0 then "hide" else "belly") else "deep", if near then "fire" else nil, false)
		end
		for i = 0, PRIMARIES - 1 do
			local u = i / (PRIMARIES - 1) -- 0 = next to the arm's feathers, 1 = the leading edge
			local a = tip + (1.02 - 1.2 * u) * spread + 0.05 * math.sin(time * 9 + i)
			local long = 5.1 + 2.3 * math.sin(math.pi * (0.25 + 0.6 * u))
			feather(wx, wy, a, long, 1.18, z + 0.05 + 0.006 * i, if near then (if i % 2 == 0 then "hide" else "sheen") else (if i % 2 == 0 then "deep" else "fireDark"), if near then "hot" else "fire", false)
			-- Flames off the tips.
			if near and i % 2 == 0 then
				local lick = 0.7 + 0.3 * math.sin(time * 17 + i * 2.3)
				local fx, fy = wx + math.cos(a) * long * 0.8, wy + math.sin(a) * long * 0.8
				feather(fx, fy, a + 0.35, 2.3 * lick, 0.6, z + 0.12, "fire", nil, true)
			end
		end
		-- Short feathers over their roots, in two rows of bright scales.
		for i = 1, 7 do
			local u = (i - 0.5) / 7
			local x, y
			if u < 0.5 then
				x, y = sx + (ex - sx) * u * 2, sy + (ey - sy) * u * 2
			else
				x, y = ex + (wx - ex) * (u * 2 - 1), ey + (wy - ey) * (u * 2 - 1)
			end
			feather(x, y, tip + (1.5 - 0.8 * u) * spread, 2.3, 1.05, z + 0.14 + 0.004 * i, if near then (if i % 2 == 0 then "fire" else "sheen") else "fireDark", nil, not near)
		end
		-- The arm, a burning leading edge.
		local ax, ay = at(sx, sy)
		local bx, by = at(ex, ey)
		local dx, dy = at(wx, wy)
		local lead = tip - 0.18 * spread
		local tx, ty = at(wx + math.cos(lead) * 3.6, wy + math.sin(lead) * 3.6)
		line(if near then "hide" else "deep", false, ax, ay, bx, by, z + 0.19, 1.15 * size, shown)
		line(if near then "hide" else "deep", false, bx, by, dx, dy, z + 0.19, 0.85 * size, shown)
		line(if near then "hot" else "fire", not near, bx, by, dx, dy, z + 0.22, 0.3 * size, shown)
		line(if near then "hot" else "fire", not near, dx, dy, tx, ty, z + 0.22, 0.26 * size, shown)
	end

	-- Body, and scales of light on its breast.
	fill(BODY, BODY_CUTS, Z, "hide", false)
	fill(BREAST, BREAST_CUTS, Z + 0.05, "belly", true)
	for i = 0, 5 do
		local u = i / 5
		local ax, ay = at(1.75 - 2.4 * u, 0.15 - 0.75 * u + 0.35 * (i % 2))
		local bx, by = at(1.3 - 2.4 * u, -0.15 - 0.75 * u + 0.35 * (i % 2))
		line("fire", true, ax, ay, bx, by, Z + 0.08, 0.17 * size, 0.9 * shown)
	end
	-- Talons, tucked under.
	for i = 0, 1 do
		local kx, ky = at(-0.6 - 1.1 * i, -1.2)
		local fx, fy = at(-1.7 - 1.1 * i, -2.3)
		line("deep", false, kx, ky, fx, fy, Z - 0.04, 0.5 * size, shown)
		for j = -1, 1 do
			local gx, gy = at(-2.5 - 1.1 * i + 0.25 * math.abs(j), -2.65 + 0.45 * j)
			line("claw", j ~= 0, fx, fy, gx, gy, Z - 0.02, 0.2 * size, shown)
		end
	end

	-- Neck, an S that keeps the head level, and the head.
	local nod = 0.12 * math.sin(time * BEAT + 0.6)
	local neck = { 1.6, 0.7, 2.7, 1.75, 3.2, 2.75, 3.95, 3.5 + nod }
	for i = 1, 3 do
		local ax, ay = at(neck[i * 2 - 1], neck[i * 2])
		local bx, by = at(neck[i * 2 + 1], neck[i * 2 + 2])
		line("hide", false, ax, ay, bx, by, Z + 0.02, (1.9 - 0.32 * i) * size, shown)
		local gx, gy = at(neck[i * 2 - 1] + 0.35, neck[i * 2] - 0.3)
		local hx, hy = at(neck[i * 2 + 1] + 0.35, neck[i * 2 + 2] - 0.3)
		line("belly", true, gx, gy, hx, hy, Z + 0.06, (0.95 - 0.17 * i) * size, shown)
		-- Ruff: feathers of flame along the back of the neck.
		feather(neck[i * 2 - 1] - 0.15, neck[i * 2] + 0.35, 2.6 + 0.12 * math.sin(time * 10 - i), 2.1, 0.75, Z + 0.01, if i % 2 == 0 then "fire" else "sheen", nil, false)
	end
	local turn = -pitch * 0.75 -- the head looks where it is going
	local hc, hs = math.cos(turn), math.sin(turn)
	local function head(x: number, y: number): (number, number)
		return 4.1 + x * hc - y * hs, 3.75 + nod + x * hs + y * hc
	end
	local function headAt(x: number, y: number): (number, number)
		return at(head(x, y))
	end
	-- Crest: long feathers swept back off the brow.
	for i = 0, 4 do
		local x, y = head(-0.25 - 0.12 * i, 0.72 - 0.16 * i)
		feather(x, y, turn + 2.35 + 0.2 * i + 0.1 * math.sin(time * 9 - i * 0.8), 3.4 - 0.42 * i, 0.6, Z + 0.07 + 0.005 * i, if i % 2 == 0 then "fire" else "hot", nil, i % 2 == 1)
	end
	local screech = math.max(burst, smooth(s.leave * 4), 0.18)
	local function face(tint: Tint, detail: boolean, z: number, ax: number, ay: number, bx: number, by: number, ex: number, ey: number)
		local x1, y1 = headAt(ax, ay)
		local x2, y2 = headAt(bx, by)
		local x3, y3 = headAt(ex, ey)
		tri(tint, detail, x1, y1, x2, y2, x3, y3, z, shown)
	end
	local hx, hy = headAt(0, 0)
	dot("hide", false, hx, hy, Z + 0.1, 1.95 * size, shown)
	face("hide", false, Z + 0.1, 0.1, 0.96, 1.3, 0.35, 0.2, -0.9)
	-- A hooked beak that opens to scream.
	face("claw", false, Z + 0.13, 0.7, 0.66, 0.85, -0.06, 2.1, 0.2)
	face("claw", false, Z + 0.13, 1.6, 0.42, 1.5, 0.05, 2.25, -0.5)
	face("fire", false, Z + 0.12, 0.7, -0.1, 0.65, -0.5, 1.7, -0.22 - 0.75 * screech)
	-- Mask and eye.
	face("deep", false, Z + 0.15, -0.35, 0.42, 1.05, 0.48, 0.6, -0.02)
	local ex, ey = headAt(0.45, 0.28)
	dot("hot", false, ex, ey, Z + 0.18, 0.42 * size, shown)
	local bx0, by0 = headAt(-0.4, 0.72)
	local bx1, by1 = headAt(0.95, 0.42)
	line("fire", false, bx0, by0, bx1, by1, Z + 0.2, 0.2 * size, shown)
	s.eyeX, s.eyeY, s.eyeAlpha = ex, ey, shown

	-- Embers climbing off the road beneath it.
	for i = 1, EMBERS do
		local r1, r2 = (i * 0.61803) % 1, (i * 0.7549) % 1
		local t = (time * (0.7 + 0.5 * r1) + r2) % 1
		local x = 12 - 27 * r1 - 7 * t
		local ax, ay = place(s, x, -0.8 + 9 * t * (0.5 + 0.5 * r2) + 0.4 * math.sin(time * 7 + i))
		local fade = math.sin(math.pi * t)
		tri(if i % 2 == 0 then "hot" else "fire", i % 3 ~= 0, ax - 0.2, ay, ax + 0.2, ay, ax - 0.25, ay + 0.75, Z - 0.1, 0.9 * fade * shown)
	end
end

return PhoenixSpirit
