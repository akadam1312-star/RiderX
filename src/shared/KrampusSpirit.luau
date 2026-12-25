--!strict
-- What the Krampus ride turns into while it phases: a hooded giant who looms over the road
-- behind the car. Red robe trimmed with fur, horns as tall as the rest of him, a beard and
-- broken chains blown back by the ride. He holds up a bundle of birch switches and drags a
-- sack of burning coal. He is put together out of flying cinders, eyes first; when the phase
-- ends he brings the switches down and burns away.
-- shared/PhaseSpirit runs him; everything here is drawn afresh each frame from the time.

local Kit = require("./SpiritKit")

type Tint = Kit.Tint
type State = Kit.State
type Stroke = Kit.Stroke

local smooth, place = Kit.smooth, Kit.place

local KrampusSpirit = {}

local SIZE = 1.1
local GROUND = -0.7
local FLOAT = 1.7 -- his hem is this far off the road, so the car shows below it
local LEAN_FOLLOW = 13 -- per second: how fast he leans over with the road
local EYES_X, EYES_Y = 2.9, 9.4 -- he takes shape outwards from here
local FARTHEST = 21 -- studs from there to the end of the sack

-- Layers, from back to front. SpiritAura's wisps drift behind him, its motes in front.
local Z = Kit.BACK_Z
local Z_GLOW, Z_BACK_ARM, Z_ROBE, Z_CHAIN = Z - 0.6, Z - 0.56, Z - 0.28, Z - 0.18
local Z_HORN, Z_HOOD, Z_FACE, Z_BEARD, Z_ARM, Z_EYE = Z - 0.16, Z - 0.12, Z - 0.09, Z - 0.05, Z + 0.02, Z + 0.09

-- The robe's outline, from the peak of the hood round by the front. Its back end is torn
-- into streamers.
local ROBE = {
	-2.6, 16.2, -0.9, 15.9, 0.9, 14.5, 2.7, 12.6, 4.8, 11.4, 5.7, 9.9, 5.3, 7.6, 4.8, 5.4, 5.2, 3.4, 6.1, 1.6,
	2.6, 1.0, -1.5, 1.7, -5.5, 1.0, -9.5, 1.5, -15.5, 0.5, -12.2, 2.6, -19.0, 2.7, -13.0, 4.4, -16.6, 6.0,
	-10.2, 6.9, -8.4, 9.4, -6.9, 11.6, -5.6, 13.8, -4.2, 15.5,
}
-- Folds in it: a line down the middle of each (x, y, half width, ...), pointed at both ends.
local FOLDS: { { pts: { number }, tint: Tint, detail: boolean } } = {
	{ pts = { -2.4, 15.7, 0, -0.6, 13.4, 1.05, 0.0, 10.4, 0.95, -0.7, 8.2, 0 }, tint = "cloth", detail = false },
	{ pts = { -3.7, 15.0, 0, -4.9, 12.1, 1.0, -5.4, 9.0, 1.1, -7.6, 6.2, 0 }, tint = "cloth", detail = false },
	{ pts = { 3.0, 11.5, 0, 4.7, 9.9, 0.7, 4.5, 7.4, 0.6, 4.2, 5.2, 0 }, tint = "cloth", detail = true },
	{ pts = { 2.6, 7.0, 0, 3.2, 4.9, 0.9, 3.9, 3.0, 0.9, 5.2, 1.7, 0 }, tint = "cloth", detail = true },
	{ pts = { -0.4, 6.8, 0, -0.9, 4.8, 0.85, -2.2, 3.0, 0.9, -4.6, 1.6, 0 }, tint = "cloth", detail = false },
	{ pts = { -3.4, 7.2, 0, -5.2, 5.2, 0.8, -8.4, 3.5, 0.75, -14.0, 1.6, 0 }, tint = "cloth", detail = false },
	{ pts = { -7.4, 7.6, 0, -9.6, 5.8, 0.6, -12.6, 5.0, 0.55, -16.0, 5.6, 0 }, tint = "cloth", detail = true },
	{ pts = { -1.9, 15.9, 0, -0.6, 15.1, 0.32, 1.0, 13.6, 0.35, 2.1, 12.3, 0 }, tint = "clothLight", detail = true },
	{ pts = { -4.3, 14.6, 0, -5.4, 12.6, 0.34, -6.3, 10.0, 0.36, -7.4, 8.0, 0 }, tint = "clothLight", detail = true },
	{ pts = { 3.7, 11.2, 0, 5.1, 9.9, 0.28, 5.1, 8.2, 0 }, tint = "clothLight", detail = true },
	{ pts = { 3.2, 6.0, 0, 3.9, 4.0, 0.34, 5.0, 2.4, 0 }, tint = "clothLight", detail = true },
	{ pts = { -1.0, 5.9, 0, -2.0, 3.8, 0.34, -4.0, 2.3, 0 }, tint = "clothLight", detail = true },
	{ pts = { -4.6, 6.3, 0, -7.2, 4.5, 0.3, -10.8, 3.2, 0 }, tint = "clothLight", detail = true },
}
-- Where the robe's edge catches the light.
local RIM = { { -7.0, 11.7, -5.7, 13.9, -4.3, 15.6, -2.6, 16.35 }, { -2.6, 16.35, -0.85, 16.05, 1.0, 14.62, 2.8, 12.72 } }
local HEM = { 6.2, 1.5, 4.2, 1.15, 2.4, 1.0, 0.4, 1.3, -1.6, 1.65, -3.6, 1.35, -5.6, 1.0, -7.6, 1.2, -9.4, 1.4 }

-- The head, drawn about the middle of the face and hung on the robe at HEAD.
local HEAD_X, HEAD_Y, HEAD_SIZE = 2.7, 8.9, 1.6
local FACE = { -0.95, 1.0, 0.12, 1.3, 1.15, 0.95, 1.2, 0.1, 0.95, -0.45, 0.75, -1.2, 0.1, -1.5, -0.55, -1.2, -0.75, -0.45, -1.02, 0.1 }
local SHADOW = { -1.35, -1.6, -1.5, 0.3, -0.9, 1.6, 0.3, 1.85, 1.35, 1.3, 1.6, 0.2, 1.4, -1.6 } -- the dark inside of the hood
local HOOD = { -1.35, -2.1, -1.65, -1.0, -1.6, 0.2, -1.2, 1.2, -0.45, 1.75, 0.45, 1.8, 1.25, 1.25, 1.7, 0.25, 1.75, -0.9, 1.4, -1.9 }
-- The right horn: x, y, half width. The left one is its mirror image.
local HORN = { 0.7, 1.4, 0.5, 1.9, 2.2, 0.47, 2.9, 3.4, 0.42, 3.35, 4.8, 0.35, 3.1, 6.2, 0.26, 2.65, 7.4, 0.16, 2.75, 8.7, 0 }
-- Locks of the beard: where on the chin each starts, how far down and back it goes, how wide.
local LOCKS: { { number | string } } = {
	{ -0.8, -0.6, -3.8, -2.0, 0.4, "hairDark" },
	{ 0.95, -0.8, -1.2, -3.6, 0.45, "hairDark" },
	{ 0.3, -1.2, -3.2, -4.5, 0.5, "hairDark" },
	{ -0.6, -0.9, -4.7, -3.0, 0.42, "hair" },
	{ 0.7, -1.0, -2.2, -4.4, 0.46, "hair" },
	{ 0.0, -1.1, -4.6, -4.2, 0.46, "hair" },
	{ -0.3, -1.2, -4.0, -3.2, 0.17, "hairLight" },
	{ 0.45, -1.3, -2.6, -3.7, 0.18, "hairLight" },
}

local TWIGS = 7
local COALS = 9
local SNOW = 14
local SNOW_WIDE, SNOW_HIGH = 48, 21 -- the size of the storm
local LINKS = 7
-- What the switches leave in the air: how far out each mark is.
local MARKS = { 0, 0.9, 1.9, 2.7 }
local MARK_STROKES = 6

---------------------------------------------------------------------------------------

local function hash(i: number): number
	local v = math.sin(i * 91.17 + 4.7) * 24634.6345
	return v - math.floor(v)
end

-- Points of the smooth closed curve through `pts`, `per` for each one given.
local function rounded(pts: { number }, per: number): { number }
	local out: { number } = {}
	local n = #pts // 2
	for i = 1, n do
		local function at(k: number): (number, number)
			local j = (i + k - 1) % n + 1
			return pts[j * 2 - 1], pts[j * 2]
		end
		local x0, y0 = at(-1)
		local x1, y1 = at(0)
		local x2, y2 = at(1)
		local x3, y3 = at(2)
		for step = 0, per - 1 do
			local t = step / per
			local function mix(a: number, b: number, c: number, d: number): number
				return 0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t * t * t)
			end
			table.insert(out, mix(x0, x1, x2, x3))
			table.insert(out, mix(y0, y1, y2, y3))
		end
	end
	return out
end

-- Cut an outline (clockwise) into triangles: three point numbers each, best shaped first.
local function triangles(pts: { number }): { { number } }
	local left: { number } = {}
	for i = 1, #pts // 2 do
		left[i] = i
	end
	local function area(a: number, b: number, c: number): number
		local ax, ay = pts[a * 2 - 1], pts[a * 2]
		return (pts[b * 2 - 1] - ax) * (pts[c * 2] - ay) - (pts[b * 2] - ay) * (pts[c * 2 - 1] - ax)
	end
	local out: { { number } } = {}
	while #left > 3 do
		local best, score = 1, -math.huge
		for i = 1, #left do
			local a, b, c = left[(i - 2) % #left + 1], left[i], left[i % #left + 1]
			local size = -area(a, b, c)
			if size <= 1e-6 then
				continue -- a dent, not a corner
			end
			local free = true
			for _, p in left do
				if p ~= a and p ~= b and p ~= c and area(a, b, p) <= 0 and area(b, c, p) <= 0 and area(c, a, p) <= 0 then
					free = false
					break
				end
			end
			if free then
				local function gap(p: number, q: number): number
					return (pts[p * 2 - 1] - pts[q * 2 - 1]) ^ 2 + (pts[p * 2] - pts[q * 2]) ^ 2
				end
				local shape = size / math.max(gap(a, b), gap(b, c), gap(c, a)) -- slivers last
				if shape > score then
					best, score = i, shape
				end
			end
		end
		table.insert(out, { left[(best - 2) % #left + 1], left[best], left[best % #left + 1] })
		table.remove(left, best)
	end
	table.insert(out, left)
	return out
end

local ROBE_CUTS = triangles(ROBE)
local FACE_CUTS, SHADOW_CUTS = triangles(FACE), triangles(SHADOW)
local SACK = rounded({ -0.5, 0.9, 0.9, 0.6, 1.7, -0.7, 1.1, -2.3, -0.8, -2.9, -2.4, -2.0, -2.7, -0.4, -1.8, 0.8 }, 1)
local SACK_CUTS = triangles(SACK)

---------------------------------------------------------------------------------------

-- His colours. The robe is red whatever the ride's paint, except on a pale, frozen repaint.
function KrampusSpirit.colors(body: { number }, accent: { number }): { [Tint]: { number } }
	local function mix(a: { number }, b: { number }, t: number): { number }
		return { a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, a[3] + (b[3] - a[3]) * t }
	end
	local white, black = { 1, 1, 1 }, { 0, 0, 0 }
	if math.min(body[1], body[2], body[3]) > 0.6 then
		return {
			line = mix(accent, white, 0.55),
			cloth = mix(accent, black, 0.68),
			clothDark = { 0.025, 0.06, 0.16 },
			clothLight = mix(accent, black, 0.38),
			fur = { 0.62, 0.72, 0.84 },
			furDark = { 0.32, 0.42, 0.56 },
			skin = { 0.38, 0.49, 0.6 },
			skinDark = { 0.12, 0.18, 0.28 },
			hair = { 0.4, 0.53, 0.68 },
			hairDark = { 0.2, 0.3, 0.45 },
			hairLight = { 0.6, 0.73, 0.88 },
			horn = { 0.55, 0.78, 0.95 },
			hornDark = { 0.17, 0.27, 0.42 },
			iron = { 0.5, 0.58, 0.68 },
			wood = { 0.4, 0.5, 0.62 },
			coal = { 0.06, 0.1, 0.18 },
			accent = accent,
			halo = accent,
			mist = mix(body, white, 0.5),
			mote = white,
		}
	end
	return {
		line = { 0.95, 0.3, 0.2 },
		cloth = { 0.36, 0.035, 0.065 },
		clothDark = { 0.15, 0.02, 0.055 },
		clothLight = { 0.6, 0.075, 0.085 },
		fur = { 0.6, 0.585, 0.56 },
		furDark = { 0.31, 0.295, 0.285 },
		skin = { 0.5, 0.385, 0.25 },
		skinDark = { 0.2, 0.135, 0.095 },
		hair = { 0.25, 0.29, 0.41 },
		hairDark = { 0.16, 0.19, 0.28 },
		hairLight = { 0.4, 0.45, 0.6 },
		horn = { 0.66, 0.35, 0.15 },
		hornDark = { 0.2, 0.1, 0.12 },
		iron = { 0.47, 0.42, 0.34 },
		wood = { 0.42, 0.2, 0.19 },
		coal = { 0.05, 0.035, 0.06 },
		accent = accent,
		halo = { 0.75, 0.06, 0.08 },
		mist = { 0.42, 0.08, 0.1 },
		mote = { 1, 0.72, 0.5 },
	}
end

-- Draws this frame's strokes over the last one's. The first call makes them: every call
-- after that draws the same ones in the same order.
function KrampusSpirit.draw(s: State)
	local strokes = s.strokes
	local making = #strokes == 0
	local time = s.time
	local out = smooth(s.appear)
	-- On his way out he rears back for a moment, then the blow lands.
	local rear = smooth(s.leave / 0.18) * (1 - smooth((s.leave - 0.18) / 0.3))
	local blow = smooth((s.leave - 0.12) / 0.5)
	local surge = -4 * (1 - out) - 1.2 * rear + 7 * smooth(s.leave * 1.1)
	local lift = FLOAT - 4 * (1 - out) + 0.4 * math.sin(time * 2.9)
	local grown = 0.8 + 0.2 * out
	local eyes = smooth(s.appear * 3) * (1 - smooth((s.leave - 0.6) / 0.4))

	-- The front of him is stiff, or his face would warp over every bump; the robe behind
	-- bends along the path. He leans with the lie of the road, not with each kink: a giant
	-- that rocked would whip his horns about.
	local ox, oy = place(s, 1 + surge, 0)
	local fx, fy = place(s, 10 + surge, 0)
	local kx, ky = place(s, -10 + surge, 0)
	local dir = math.atan2(fy - ky, fx - kx)
	local since = time - (s.leanTime or -1)
	local lean = s.lean
	if lean and since < 0.2 then
		local off = (dir - lean + math.pi) % (2 * math.pi) - math.pi
		dir = lean + off * (1 - math.exp(-LEAN_FOLLOW * since))
	end
	s.lean, s.leanTime = dir, time
	local dx, dy = math.cos(dir), math.sin(dir)
	local function at(x: number, y: number): (number, number)
		x, y = x * SIZE * grown, (y - GROUND) * SIZE * grown + GROUND + lift
		local rx, ry = ox + dx * (x - 1) - dy * y * s.side, oy + dy * (x - 1) + dx * y * s.side
		-- High up, following every bend would fling things about.
		local soft = smooth((-3 - x) / 9) * (1 - 0.8 * smooth((y - 3) / 9))
		if soft <= 0 then
			return rx, ry
		end
		local bx, by = place(s, x + surge, y)
		return rx + (bx - rx) * soft, ry + (by - ry) * soft
	end
	-- Cloth ripples more the further back and the lower it is.
	local function cloth(x: number, y: number): (number, number)
		local back = math.clamp((1 - x) / 18, 0, 1)
		local low = math.clamp((9 - y) / 8, 0, 1)
		local wave = math.sin(time * 9 + x * 0.55) + 0.4 * math.sin(time * 15 + x * 1.1 + y)
		return at(x + 0.12 * low * math.sin(time * 9 + y), y + (1.15 * back * back + 0.18 * low) * wave)
	end

	-- Pieces ----------------------------------------------------------------------------
	local n = 0
	local function take(tint: Tint, detail: boolean?): Stroke
		n += 1
		if making then
			strokes[n] = { x = 0, y = 0, z = 0, angle = 0, len = 0.1, width = 0.1, alpha = 0, tint = tint, detail = detail == true }
		end
		return strokes[n]
	end
	-- How far along the piece at (x, y) of the drawing is, 0..1, and where it is on its way
	-- there: cinders fly in from behind to make him, and blow off him again at the end.
	local function whole(x: number, y: number): (number, number, number)
		local far = math.min(math.sqrt((x - EYES_X) ^ 2 + (y - EYES_Y) ^ 2) / FARTHEST, 1)
		local k = smooth((s.appear * 1.3 - 0.8 * far) / 0.5)
		if s.leave > 0 then
			local gone = smooth((s.leave * 1.15 - 0.3 - 0.45 * (1 - far)) / 0.4)
			return k * (1 - gone), -3.5 * gone, 3 * gone * (0.4 + hash(math.floor(x * 7 + y * 13)))
		end
		return k, -3 * (1 - k), -1.5 * (1 - k)
	end
	local function toWorld(mx: number, my: number): (number, number)
		return dx * mx - dy * my * s.side, dy * mx + dx * my * s.side
	end
	local function line(ax: number, ay: number, bx: number, by: number, z: number, width: number, tint: Tint, detail: boolean?, k: number, mx: number, my: number, alpha: number?)
		local o = take(tint, detail)
		local a = math.min(k * 1.25, 1) * (alpha or 1)
		if a < 0.02 then
			o.alpha = 0
			return
		end
		local wx, wy = toWorld(mx, my)
		o.x, o.y, o.z = (ax + bx) / 2 + wx, (ay + by) / 2 + wy, z
		o.angle = math.atan2(by - ay, bx - ax)
		o.len = math.max(math.sqrt((bx - ax) ^ 2 + (by - ay) ^ 2) * k, 0.03)
		o.width = math.max(width * SIZE * k, 0.03)
		o.alpha = math.min(a, 1)
	end
	-- A triangle, as the two right-angled ones either side of its height.
	local function tri(ax: number, ay: number, bx: number, by: number, cx: number, cy: number, z: number, tint: Tint, detail: boolean?, k: number, mx: number, my: number)
		local one, two = take(tint, detail), take(tint, detail)
		one.tri, two.tri = 1, -1
		local a = math.min(k * 1.25, 1)
		if a < 0.02 then
			one.alpha, two.alpha = 0, 0
			return
		end
		local wx, wy = toWorld(mx, my)
		if k < 1 or mx ~= 0 then
			local gx, gy = (ax + bx + cx) / 3, (ay + by + cy) / 3
			ax, ay = gx + (ax - gx) * k + wx, gy + (ay - gy) * k + wy
			bx, by = gx + (bx - gx) * k + wx, gy + (by - gy) * k + wy
			cx, cy = gx + (cx - gx) * k + wx, gy + (cy - gy) * k + wy
		end
		-- Lay it on its longest side, from a to b...
		local ab, bc, ca = (bx - ax) ^ 2 + (by - ay) ^ 2, (cx - bx) ^ 2 + (cy - by) ^ 2, (ax - cx) ^ 2 + (ay - cy) ^ 2
		if bc >= ab and bc >= ca then
			ax, ay, bx, by, cx, cy = bx, by, cx, cy, ax, ay
		elseif ca >= ab then
			ax, ay, bx, by, cx, cy = cx, cy, ax, ay, bx, by
		end
		local long = math.max(math.sqrt((bx - ax) ^ 2 + (by - ay) ^ 2), 1e-3)
		local ux, uy = (bx - ax) / long, (by - ay) / long
		local tall = ux * (cy - ay) - uy * (cx - ax)
		if tall < 0 then -- ...with the third corner on top
			ax, ay, bx, by = bx, by, ax, ay
			ux, uy, tall = -ux, -uy, -tall
		end
		local foot = math.clamp(ux * (cx - ax) + uy * (cy - ay), 0, long)
		local angle = math.atan2(uy, ux)
		for i, o in { one, two } do
			local mid = if i == 1 then foot / 2 else (foot + long) / 2
			o.x, o.y, o.z = ax + ux * mid - uy * tall / 2, ay + uy * mid + ux * tall / 2, z
			o.angle = angle
			-- A hair too big, so no light shows between neighbours.
			o.len = math.max(if i == 1 then foot else long - foot, 0.01) + 0.03
			o.width = math.max(tall, 0.01) + 0.03
			o.alpha = a
		end
	end
	type Move = (number, number) -> (number, number)
	local function fill(pts: { number }, cuts: { { number } }, move: Move, hx: number, hy: number, z: number, tint: Tint, detail: boolean?)
		local wx: { number }, wy: { number } = {}, {}
		for i = 1, #pts // 2 do
			wx[i], wy[i] = move(pts[i * 2 - 1], pts[i * 2])
		end
		for _, c in cuts do
			local a, b, d = c[1], c[2], c[3]
			local k, mx, my = whole(hx + (pts[a * 2 - 1] + pts[b * 2 - 1] + pts[d * 2 - 1]) / 3, hy + (pts[a * 2] + pts[b * 2] + pts[d * 2]) / 3)
			tri(wx[a], wy[a], wx[b], wy[b], wx[d], wy[d], z, tint, detail, k, mx, my)
		end
	end
	-- A band along (x, y, half width, ...): pointed wherever the width is 0.
	local function ribbon(pts: { number }, move: Move, z: number, tint: Tint, detail: boolean?)
		local count = #pts // 3
		local lx, ly, rx, ry = 0, 0, 0, 0
		for i = 1, count do
			local p, q = math.max(i - 1, 1), math.min(i + 1, count)
			local tx, ty = pts[q * 3 - 2] - pts[p * 3 - 2], pts[q * 3 - 1] - pts[p * 3 - 1]
			local size = math.max(math.sqrt(tx * tx + ty * ty), 1e-3)
			local x, y, h = pts[i * 3 - 2], pts[i * 3 - 1], pts[i * 3]
			local nx, ny = -ty / size * h, tx / size * h
			local ax, ay = move(x + nx, y + ny)
			local bx, by = move(x - nx, y - ny)
			if i > 1 then
				local k, mx, my = whole((x + pts[i * 3 - 5]) / 2, (y + pts[i * 3 - 4]) / 2)
				if pts[i * 3 - 3] > 0 then
					tri(lx, ly, rx, ry, ax, ay, z, tint, detail, k, mx, my)
				end
				if h > 0 then
					tri(rx, ry, ax, ay, bx, by, z, tint, detail, k, mx, my)
				end
			end
			lx, ly, rx, ry = ax, ay, bx, by
		end
	end
	-- One straight stroke between two points of the drawing.
	local function bar(move: Move, x0: number, y0: number, x1: number, y1: number, z: number, width: number, tint: Tint, detail: boolean?, alpha: number?)
		local ax, ay = move(x0, y0)
		local bx, by = move(x1, y1)
		local k, mx, my = whole((x0 + x1) / 2, (y0 + y1) / 2)
		line(ax, ay, bx, by, z, width * grown, tint, detail, k, mx, my, alpha)
	end
	-- Fur: fat tufts end to end, with shadow showing along one side.
	local function fur(move: Move, pts: { number }, z: number, width: number, shadeX: number, shadeY: number)
		for i = 3, #pts, 2 do
			local x0, y0, x1, y1 = pts[i - 2], pts[i - 1], pts[i], pts[i + 1]
			-- Each a little askew, and longer than its gap, so the edge comes out shaggy.
			local lean = 0.16 * (if i % 4 == 1 then 1 else -1)
			local ex, ey = (x1 - x0) * 0.14, (y1 - y0) * 0.14
			bar(move, x0 - ex - (y1 - y0) * lean, y0 - ey + (x1 - x0) * lean, x1 + ex, y1 + ey, z, width, "fur")
			do -- a point hanging off it
				local u = 0.1 + 0.3 * hash(i)
				local px0, py0 = x0 + (x1 - x0) * u + 0.6 * shadeX, y0 + (y1 - y0) * u + 0.6 * shadeY
				local px1, py1 = px0 + (x1 - x0) * 0.6, py0 + (y1 - y0) * 0.6
				local reach = 0.9 * width / math.max(math.sqrt(shadeX * shadeX + shadeY * shadeY), 0.05)
				local ax, ay = move(px0, py0)
				local bx, by = move(px1, py1)
				local cx, cy = move(px1 + shadeX * reach, py1 + shadeY * reach)
				local k, mx, my = whole(px0, py0)
				tri(ax, ay, bx, by, cx, cy, z - 0.006, "fur", true, k, mx, my)
			end
			bar(move, x0 - ex + shadeX, y0 - ey + shadeY, x1 + ex + shadeX, y1 + ey + shadeY, z - 0.012, width, "furDark", true)
		end
	end
	local function chain(x: number, y: number, long: number, sag: number, seed: number, z: number, detail: boolean?)
		local px, py = x, y
		for i = 1, LINKS do
			local u = i / LINKS
			local qx = x - long * u
			local qy = y - sag * math.sin(u * 2.3) + (0.2 + 1.3 * u) * math.sin(time * 9 - u * 5 + seed)
			bar(at, px, py, qx, qy, z, if i % 2 == 0 then 0.2 else 0.6, "iron", detail or i % 2 == 0)
			if i % 2 == 1 then -- the hole in a link seen face on
				bar(at, px + (qx - px) * 0.25, py + (qy - py) * 0.25, px + (qx - px) * 0.75, py + (qy - py) * 0.75, z + 0.008, 0.14, "clothDark", true)
			end
			px, py = qx, qy
		end
	end

	-- A sullen glow behind him, so he stands out against a dark sky -----------------------
	for i, glow in { { 12, 0.09 }, { 16, 0.08 }, { 20, 0.07 }, { 24.5, 0.055 }, { 29.5, 0.04 }, { 35, 0.025 } } do
		local o = take("halo", i > 1)
		o.round = true
		o.x, o.y = at(-1.5, 9.2)
		o.z = Z_GLOW - 0.02 * i
		o.width = glow[1] * (0.35 + 0.65 * out) * (1 + 0.03 * math.sin(time * 5 - i))
		o.len = o.width
		o.alpha = glow[2] * out * (1 - smooth(s.leave * 1.2))
	end

	-- Back arm and the sack ---------------------------------------------------------------
	local swing = math.sin(time * 4.2)
	local handX, handY = -10.6 + 0.2 * swing, 9.5 + 0.35 * swing
	ribbon({ -4.8, 11.6, 1.5, -7.6, 10.7, 1.35, handX + 1.0, handY + 0.2, 1.5 }, at, Z_BACK_ARM, "clothDark")
	ribbon({ -5.4, 12.2, 0, -7.8, 11.2, 0.5, handX + 1.4, handY + 0.7, 0.4 }, at, Z_BACK_ARM + 0.01, "cloth", true)
	fur(at, { handX + 0.75, handY + 1.75, handX + 0.6, handY + 0.7, handX + 0.8, handY - 0.4, handX + 1.3, handY - 1.4 }, Z_BACK_ARM + 0.03, 0.95, 0.3, -0.05)
	bar(at, handX + 0.7, handY + 0.25, handX - 0.9, handY - 0.15, Z_BACK_ARM + 0.015, 0.95, "skin")
	for i = 0, 2 do
		bar(at, handX - 0.6 - 0.14 * i, handY + 0.35 - 0.36 * i, handX - 1.25 + 0.1 * i, handY - 0.1 - 0.36 * i, Z_BACK_ARM + 0.05, 0.32, if i == 1 then "skinDark" else "skin", true)
	end
	-- It swings from his fist on its cord, streaming out behind.
	local hang = 0.35 + 0.13 * math.sin(time * 4.2 - 0.9) + 0.5 * blow
	local hc, hs = math.cos(hang), math.sin(hang)
	local sackX, sackY = handX - 0.8 - 4.6 * hc, handY - 0.4 - 4.6 * hs + 0.6
	local function sack(x: number, y: number): (number, number)
		return at(sackX + x, sackY + y + 0.08 * math.sin(time * 11 + x))
	end
	bar(at, handX - 1, handY - 0.2, sackX + 1.1, sackY + 0.2, Z_BACK_ARM + 0.03, 0.26, "skinDark")
	bar(at, handX - 1, handY - 0.4, sackX + 0.2, sackY - 0.6, Z_BACK_ARM + 0.028, 0.2, "skinDark", true)
	fill(SACK, SACK_CUTS, sack, sackX, sackY, Z_BACK_ARM + 0.02, "skinDark")
	ribbon({ 0.6, 0.2, 0, 0.9, -0.9, 0.42, 0.2, -2.0, 0.4, -1.1, -2.5, 0 }, function(x, y)
		return sack(x, y)
	end, Z_BACK_ARM + 0.035, "skin", true)
	-- The mouth of it, open to the wind and full of fire.
	bar(sack, -2.55, -1.5, -1.5, 0.75, Z_BACK_ARM + 0.05, 1.15, "coal")
	bar(sack, -2.5, -1.2, -1.65, 0.5, Z_BACK_ARM + 0.06, 0.62, "accent")
	for i = 1, COALS do
		local r1, r2 = hash(i), hash(i + 40)
		local t = (r1 + time * (1.1 + 0.5 * r2)) % 1
		local function fly(u: number): (number, number)
			return sackX - 2.1 - (12 + 4 * r2) * u, sackY - 0.9 + 1.4 * r2 + (1 + 7 * r1) * u - 12 * u * u + 0.5 * math.sin(time * 5 + i) * u
		end
		local x0, y0 = fly(t)
		local x1, y1 = fly(math.max(t - 0.07, 0))
		local see = smooth(t / 0.22) * (1 - smooth((t - 0.6) / 0.4))
		bar(at, x0, y0, x1, y1, Z_BACK_ARM + 0.07, 0.34 * (1 - 0.5 * t), "accent", i > 4, 0.9 * see)
		local ax, ay = at(x0, y0)
		local k, mx, my = whole(sackX, sackY)
		local size = 0.62 * (1 - 0.35 * t) * grown
		line(ax - size / 2, ay, ax + size / 2, ay, Z_BACK_ARM + 0.08, size, "coal", true, k, mx, my, see)
		local coal = strokes[n]
		coal.angle = time * (3 + 3 * r1) + i
	end

	-- Robe -------------------------------------------------------------------------------
	fill(ROBE, ROBE_CUTS, cloth, 0, 0, Z_ROBE, "clothDark")
	for _, f in FOLDS do
		ribbon(f.pts, cloth, if f.tint == "cloth" then Z_ROBE + 0.015 else Z_ROBE + 0.03, f.tint, f.detail)
	end
	for _, edge in RIM do
		for i = 3, #edge, 2 do
			bar(cloth, edge[i - 2], edge[i - 1], edge[i], edge[i + 1], Z_ROBE + 0.04, 0.17, "line")
		end
	end
	fur(cloth, HEM, Z_ROBE + 0.06, 0.95, 0.1, -0.42)

	chain(4.2, 10.6, 8.6, 4.6, 0, Z_CHAIN)
	chain(-3.4, 12.6, 7.6, 0.6, 2.1, Z_CHAIN, true)
	chain(3.4, 6.2, 7.0, 1.4, 4.0, Z_CHAIN, true)

	-- Head -------------------------------------------------------------------------------
	local tilt = -0.1 + 0.05 * math.sin(time * 2.9 - 0.8) + 0.16 * rear - 0.3 * blow
	local tc, ts = math.cos(tilt) * HEAD_SIZE, math.sin(tilt) * HEAD_SIZE
	local headX, headY = HEAD_X + 0.6 * blow, HEAD_Y - 0.4 * blow
	local shake = 0.05 * smooth(s.leave * 5) * math.sin(time * 70)
	local function onHead(x: number, y: number): (number, number)
		return headX + x * tc - y * ts + shake, headY + x * ts + y * tc
	end
	local function head(x: number, y: number): (number, number)
		return at(onHead(x, y))
	end
	-- The horns grow out of his brow as he appears.
	local sprout = smooth((s.appear - 0.15) / 0.85)
	for side = -1, 1, 2 do
		local horn: { number }, light: { number } = {}, {}
		local count = #HORN // 3
		for i = 1, count do
			local x, y, h = HORN[i * 3 - 2], HORN[i * 3 - 1], HORN[i * 3]
			-- The far one is a touch shorter: he is turned a little the way he rides.
			local grow = sprout * (if side > 0 then 0.94 else 1.04)
			local hx, hy = 0.12 + side * (0.7 + (x - 0.7) * grow), 1.4 + (y - 1.4) * grow
			hx, hy = onHead(hx, hy)
			table.insert(horn, hx)
			table.insert(horn, hy)
			table.insert(horn, h * HEAD_SIZE)
			if i < count then
				table.insert(light, hx - 0.38 * h * HEAD_SIZE)
				table.insert(light, hy + 0.1)
				table.insert(light, if i == 1 or i == count - 1 then 0 else 0.36 * h * HEAD_SIZE)
			end
		end
		ribbon(horn, at, Z_HORN, "hornDark")
		ribbon(light, at, Z_HORN + 0.012, "horn", side < 0)
		for i = 2, count - 2 do -- rings
			local x, y, h = horn[i * 3 - 2], horn[i * 3 - 1], horn[i * 3]
			local tx, ty = horn[i * 3 + 1] - horn[i * 3 - 5], horn[i * 3 + 2] - horn[i * 3 - 4]
			local size = math.max(math.sqrt(tx * tx + ty * ty), 1e-3)
			bar(at, x - ty / size * h, y + tx / size * h, x + ty / size * h, y - tx / size * h, Z_HORN + 0.02, 0.1, "hornDark", true)
		end
	end
	local function toHead(pts: { number }): { number }
		local moved: { number } = {}
		for i = 1, #pts, 2 do
			local x, y = onHead(pts[i], pts[i + 1])
			table.insert(moved, x)
			table.insert(moved, y)
		end
		return moved
	end
	fur(at, toHead(HOOD), Z_HOOD, 0.95, 0.14, -0.12)
	fill(SHADOW, SHADOW_CUTS, head, headX, headY, Z_FACE - 0.012, "coal", true)
	fill(FACE, FACE_CUTS, head, headX, headY, Z_FACE, "skin")
	-- A tapering band on the face: x, y, half width, ...
	local function mark(pts: { number }, z: number, tint: Tint, detail: boolean?)
		local moved: { number } = {}
		for i = 1, #pts, 3 do
			local x, y = onHead(pts[i], pts[i + 1])
			table.insert(moved, x)
			table.insert(moved, y)
			table.insert(moved, pts[i + 2] * HEAD_SIZE)
		end
		ribbon(moved, at, z, tint, detail)
	end
	mark({ -1.0, 0.85, 0.12, 0.12, 0.62, 0.62, 1.18, 0.85, 0.12 }, Z_FACE + 0.008, "skinDark") -- the hood throws his brow in shadow
	mark({ -1.0, 0.5, 0, -0.45, 0.3, 0.3, 0.0, 0.1, 0 }, Z_FACE + 0.014, "coal", true) -- sockets
	mark({ 0.3, 0.1, 0, 0.78, 0.3, 0.3, 1.2, 0.5, 0 }, Z_FACE + 0.014, "coal", true)
	mark({ -0.85, -0.1, 0, -0.52, -0.5, 0.2, -0.45, -1.1, 0 }, Z_FACE + 0.014, "skinDark", true) -- hollow cheeks
	mark({ 1.08, -0.1, 0, 0.8, -0.5, 0.18, 0.68, -1.1, 0 }, Z_FACE + 0.014, "skinDark", true)
	mark({ -1.1, 1.12, 0, -0.45, 0.72, 0.2, 0.12, 0.34, 0.13 }, Z_FACE + 0.035, "skin") -- a scowl like an axe
	mark({ 1.32, 1.12, 0, 0.72, 0.72, 0.2, 0.18, 0.34, 0.13 }, Z_FACE + 0.035, "skin")
	mark({ 0.12, 0.5, 0.08, 0.25, 0.0, 0.17, 0.24, -0.42, 0.27, 0.2, -0.6, 0 }, Z_FACE + 0.03, "skin") -- a hooked nose
	-- The eyes burn.
	local flare = 1 + 0.12 * math.sin(time * 13) + 0.5 * smooth(s.leave * 5)
	for side = -1, 1, 2 do
		local ax, ay = onHead(0.17 + side * 0.24, 0.24)
		local bx, by = onHead(0.17 + side * 0.86, 0.62)
		local wx, wy = at(ax, ay)
		local vx, vy = at(bx, by)
		line(wx, wy, vx, vy, Z_EYE, 0.3 * flare, "accent", false, eyes, 0, 0)
		line(wx + (vx - wx) * 0.3, wy + (vy - wy) * 0.3, wx + (vx - wx) * 0.75, wy + (vy - wy) * 0.75, Z_EYE + 0.02, 0.14, "fur", false, eyes, 0, 0)
	end
	-- SpiritAura lights the other eye and drags the light out of it.
	for i, glow in { { 1.5, 0.34 }, { 2.6, 0.15 } } do
		local o = take("accent", i > 1)
		o.round = true
		local x, y = onHead(-0.38, 0.42)
		o.x, o.y = at(x, y)
		o.z = Z_EYE - 0.04
		o.width = glow[1] * flare
		o.len = o.width
		o.alpha = glow[2] * eyes
	end
	-- He roars as he strikes.
	local roar = 0.62 + 0.08 * math.sin(time * 5) + 0.75 * smooth(s.leave * 6)
	mark({ 0.18, -0.66, 0.42, 0.18, -0.95, 0.56, 0.18, -0.9 - roar, 0.4, 0.18, -1.15 - roar, 0 }, Z_BEARD + 0.065, "coal")
	mark({ 0.18, -0.95, 0, 0.18, -0.8 - 0.7 * roar, 0.27, 0.18, -1.0 - roar, 0 }, Z_BEARD + 0.07, "accent")
	for side = -1, 1, 2 do -- fangs
		mark({ 0.18 + side * 0.33, -0.66, 0.13, 0.18 + side * 0.27, -1.2, 0 }, Z_BEARD + 0.075, "fur")
		mark({ 0.18 + side * 0.36, -0.95 - roar, 0.12, 0.18 + side * 0.4, -0.38 - roar, 0 }, Z_BEARD + 0.075, "fur", true)
		mark({ 0.18 + side * 0.11, -0.66, 0.08, 0.18 + side * 0.1, -0.9, 0 }, Z_BEARD + 0.075, "fur", true)
	end

	-- Beard and moustache ------------------------------------------------------------------
	for i, lock in LOCKS do
		local x, y = lock[1] :: number, lock[2] :: number
		local alongX, alongY, half = lock[3] :: number, lock[4] :: number, lock[5] :: number
		local pts: { number } = {}
		for j = 0, 3 do
			local u = j / 3
			-- Down first, then the wind takes it, and the tips whip.
			local lx = x + alongX * u ^ 1.6 + 0.3 * u * math.sin(time * 7 - u * 4 + i * 2.1)
			local ly = y + alongY * (1.25 * u - 0.25 * u * u) + 0.75 * u * u * math.sin(time * 10 - u * 4 + i * 1.7)
			lx, ly = onHead(lx, ly)
			table.insert(pts, lx)
			table.insert(pts, ly)
			table.insert(pts, if j == 3 then 0 else half * HEAD_SIZE * (1.15 - 0.6 * u * u) * (if j == 0 then 0.75 else 1))
		end
		ribbon(pts, at, Z_BEARD + (if lock[6] == "hairDark" then 0 elseif lock[6] == "hair" then 0.01 else 0.02), lock[6] :: any, lock[6] == "hairLight" or i == 3 or i == 5)
	end
	for side = -1, 1, 2 do
		local pts: { number } = {}
		for j, p in { { 0.18, -0.5, 0.1 }, { 0.18 + side * 0.62, -0.72, 0.3 }, { 0.12 + side * 1.0, -1.5, 0.24 }, { -0.2 + side * 1.05, -2.5, 0 } } do
			local x, y = onHead(p[1] - 0.12 * (j - 1) * (1 + 0.5 * math.sin(time * 9 + side)), p[2])
			table.insert(pts, x)
			table.insert(pts, y)
			table.insert(pts, p[3] * HEAD_SIZE)
		end
		ribbon(pts, at, Z_BEARD + 0.05, if side > 0 then "hairLight" else "hair", true)
	end

	-- Front arm and the switches -----------------------------------------------------------
	local a1 = 0.2 + 0.07 * math.sin(time * 3.4) + 0.4 * rear - 0.55 * blow - 0.5 * (1 - out)
	local a2 = 1.15 + 0.12 * math.sin(time * 3.4 - 0.6) + 0.55 * rear - 1.75 * blow - 0.9 * (1 - out)
	local elbowX, elbowY = 5.2 + 3.9 * math.cos(a1), 9.3 + 3.9 * math.sin(a1)
	local ac, as = math.cos(a2), math.sin(a2)
	-- Along the forearm from the elbow, and across it.
	local function fore(u: number, v: number): (number, number)
		return elbowX + u * ac - v * as, elbowY + u * as + v * ac
	end
	local cuffX, cuffY = fore(2.7, -0.35)
	local wristX, wristY = fore(4.1, 0)
	bar(at, cuffX, cuffY, wristX, wristY, Z_ARM, 0.85, "skin")
	ribbon({ 4.1, 9.0, 1.5, elbowX - 0.2, elbowY, 1.35, cuffX, cuffY, 1.6 }, at, Z_ARM + 0.01, "clothDark")
	ribbon({ 4.5, 9.6, 0, elbowX - 0.5, elbowY + 0.4, 0.75, cuffX - 0.35 * as, cuffY + 0.35 * ac, 0.85 }, at, Z_ARM + 0.022, "cloth")
	ribbon({ 4.9, 10.2, 0, elbowX - 0.5, elbowY + 0.85, 0.24, cuffX - 0.95 * as, cuffY + 0.95 * ac, 0 }, at, Z_ARM + 0.03, "clothLight", true)
	local cuff: { number } = {}
	for i = 0, 3 do
		local x, y = fore(2.75 + 0.35 * math.sin(math.pi * i / 3), 1.35 - 1.15 * i)
		table.insert(cuff, x)
		table.insert(cuff, y)
	end
	fur(at, cuff, Z_ARM + 0.045, 1.0, -0.3 * ac, -0.3 * as)
	-- The bundle lags behind the fist, so it cracks like a whip.
	local whip = a2 - 0.35 + 0.1 * math.sin(time * 6.8 - 1) + 0.5 * rear - 0.75 * blow
	for i = 1, TWIGS do
		local off = (i - (TWIGS + 1) / 2) / TWIGS
		local a = whip + off * 0.35
		local long = 2.7 + 0.6 * hash(i + 9)
		-- The wind bends them back, and the blow bends them further.
		local bend = 0.42 + 0.1 * math.sin(time * 9 + i * 1.3) + off * 0.25 + 1.6 * blow * (1 - blow)
		local px, py = wristX - 0.5 * off * math.sin(whip), wristY + 0.5 * off * math.cos(whip)
		if i % 2 == 1 then -- the thick ends stick out below his fist
			bar(at, px, py, wristX - 2.3 * math.cos(whip - off * 0.8), wristY - 2.3 * math.sin(whip - off * 0.8), Z_ARM + 0.004, 0.32, "wood", i ~= 3)
		end
		for j = 1, 3 do
			local qx, qy = px + long * math.cos(a), py + long * math.sin(a)
			bar(at, px, py, qx, qy, Z_ARM + 0.004 + 0.001 * i, 0.4 - 0.1 * j, "wood", i % 2 == 0)
			if (i + j) % 3 == 0 then -- a spur off the side
				local b = a + (if i % 2 == 0 then 0.55 else -0.5)
				bar(at, qx, qy, qx + 1.5 * math.cos(b), qy + 1.5 * math.sin(b), Z_ARM + 0.004, 0.13, "wood", true)
			end
			px, py = qx, qy
			a += bend
		end
	end
	-- The fist round it: four fingers, each ending in a claw.
	local wc, ws = math.cos(whip), math.sin(whip)
	for i = 0, 3 do
		local u = (i - 1.5) * 0.42
		local x0, y0 = wristX + u * wc - 0.65 * ws, wristY + u * ws + 0.65 * wc
		local x1, y1 = x0 + 1.25 * ws, y0 - 1.25 * wc
		bar(at, x0, y0, x1, y1, Z_ARM + 0.06, 0.4, if i % 2 == 0 then "skin" else "skinDark", i % 2 == 1)
		bar(at, x1, y1, x1 + 0.6 * ws - 0.35 * wc, y1 - 0.6 * wc - 0.35 * ws, Z_ARM + 0.065, 0.2, "fur", i % 2 == 1)
	end

	-- The marks the switches leave: they open along the blow, hang there and burn out.
	for i, far in MARKS do
		local px, py = 0, 0
		for j = 0, MARK_STROKES do
			local u = j / MARK_STROKES
			local a = 1.05 - 1.9 * u
			local r = 7.4 + far + 0.5 * math.sin(u * 3 + i)
			local qx, qy = at(4.6 + r * math.cos(a), 8.6 + r * math.sin(a) * 1.1)
			if j > 0 then
				local lit = smooth((s.leave - 0.2 - 0.26 * u) / 0.2) * (1 - smooth((s.leave - 0.62) / 0.38))
				line(px, py, qx, qy, Z + 0.3, 0.06 + 0.5 * math.sin(math.pi * (j - 0.5) / MARK_STROKES), "accent", false, if lit > 0 then 1 else 0, 0, 0, lit)
				strokes[n].len += 0.05
			end
			px, py = qx, qy
		end
	end

	-- Snow driving past, level with the way he rides. It wraps round, faded out at the ends.
	local see = out * (1 - smooth(s.leave))
	for i = 1, SNOW do
		local r1, r2, r3 = (i * 0.61803) % 1, (i * 0.7549) % 1, (i * 0.5698) % 1
		local x = (0.5 - (r1 + time * (0.75 + 0.7 * r3)) % 1) * SNOW_WIDE
		local y = (r2 - time * (0.12 + 0.12 * r1)) % 1 * SNOW_HIGH - 1
		local edge = smooth((SNOW_WIDE / 2 - math.abs(x)) / 6) * smooth(math.min(y + 1, SNOW_HIGH - 1 - y) / 2.5)
		-- Straight out from the ride: laid along the path, the far end would swing about.
		local cx, cy = s.trailX[1] + x * s.side, s.trailY[1] + y + 0.5 * math.sin(time * 4 + i)
		local long = 0.5 + 1.3 * r3
		line(cx - dx * long, cy - dy * long + 0.12 * long, cx + dx * long, cy + dy * long - 0.12 * long, Z - 0.4 + 0.7 * r2, 0.09 + 0.1 * r3, "fur", i % 3 > 0, 1, 0, 0, see * edge * (0.35 + 0.45 * r3))
	end

	local ex, ey = onHead(0.75, 0.5)
	s.eyeX, s.eyeY = at(ex, ey)
	s.eyeAlpha = eyes
end

-- Make his strokes, out of sight, for a new spirit.
function KrampusSpirit.make(s: State)
	for i = 1, Kit.SPINE_POINTS do
		s.spineX[i], s.spineY[i] = (Kit.SPINE_AHEAD + 1 - i) * Kit.SPINE_STEP, 0
	end
	s.trailX[1], s.trailY[1] = 0, 0
	KrampusSpirit.draw(s)
	table.clear(s.trailX)
	table.clear(s.trailY)
	for _, o in s.strokes do
		o.alpha = 0
	end
	s.eyeAlpha = 0
end

return KrampusSpirit
