--!strict
-- The worlds of the four dearest skins: the works of a giant clock, a graveyard with its
-- reaper, a city above the clouds, and a night of lanterns with a dragon round the moon.
-- Same rules as shared/Scenery, which adds these to its own. What they do when you flip,
-- phase or crash is in shared/Reactions.

local HudSkins = require("./HudSkins")
local Pens = require("./SceneryPens")
local Reactions = require("./Reactions")

type Rgb = HudSkins.Rgb
type Draw = Pens.Draw
type Move = Pens.Move
type Piece = Pens.Piece

local NEAR, MID, FAR, SKY = Pens.NEAR, Pens.MID, Pens.FAR, Pens.SKY
local add, glow, stroke, act, actSince = Pens.add, Pens.glow, Pens.stroke, Pens.act, Pens.actSince
local mix, along, halo, cluster = Pens.mix, Pens.along, Pens.halo, Pens.cluster
local rolling, hills, range, stars, orb = Pens.rolling, Pens.hills, Pens.range, Pens.stars, Pens.orb

local TAU = 2 * math.pi

local SceneryGrand = {}
local TILES: { [string]: (Draw) -> () } = {}
local SKIES: { [string]: (Draw) -> () } = {}
SceneryGrand.TILES = TILES
SceneryGrand.SKIES = SKIES

---------------------------------------------------------------------------------------
-- Clockwork

-- Something that goes round x, y with the works, `k` times as fast as the biggest wheel.
local function driven(p: Piece, x: number, y: number, k: number): Piece
	p.move = { kind = "turn", size = k, every = Reactions.CLOCK, phase = 0, cx = x, cy = y }
	return act(p, "gear", k, x, y)
end

-- A toothed wheel: a rim lit from above, spokes and a hub. What's round stands still.
local function wheel(d: Draw, x: number, y: number, z: number, r: number, teeth: number, spokes: number, k: number, body: Rgb, lit: Rgb, hole: Rgb)
	local n = teeth / 2
	for i = 0, n - 1 do
		driven(add(d, "block", x, y, z, r * 2.16, r * 0.2, i * math.pi / n, mix(body, lit, 0.35)), x, y, k)
	end
	add(d, "disc", x, y, z, r * 1.9, r * 1.9, 0, lit)
	add(d, "disc", x - r * 0.02, y - r * 0.035, z, r * 1.86, r * 1.86, 0, body)
	add(d, "disc", x, y, z, r * 1.42, r * 1.42, 0, mix(body, lit, 0.4))
	add(d, "disc", x + r * 0.015, y + r * 0.03, z, r * 1.36, r * 1.36, 0, hole)
	for i = 0, spokes - 1 do
		driven(add(d, "block", x, y, z, r * 1.5, r * 0.2, i * math.pi / spokes + 0.2, body), x, y, k)
	end
	add(d, "disc", x, y, z, r * 0.5, r * 0.5, 0, lit)
	add(d, "disc", x - r * 0.01, y - r * 0.02, z, r * 0.44, r * 0.44, 0, body)
end

-- Wheels turning in each other far off, a clock tower now and then, long pendulums, and the
-- tops of dark wheels under the road.
TILES.clockwork = function(d: Draw)
	local r, p = d.random, d.pal
	local dusk = mix(p.skyMid, p.skyLow, 0.5)
	local farBody, farLit = mix(p.far, p.light, 0.12), mix(p.far, p.light, 0.75)
	-- Girders at the very back.
	along(d, 2, function(x: number)
		local w = r(3.5, 5.5)
		add(d, "block", x, d.ground(x) + 20, FAR - 8, w, 230, 0, mix(p.far, dusk, 0.72))
		add(d, "block", x + 24, d.ground(x) + r(-14, 10), FAR - 8, 60, w * 0.8, 0, mix(p.far, dusk, 0.72))
	end)
	-- A big wheel and the smaller one it drives, which goes twice as fast the other way.
	local mid = (d.x0 + d.x1) / 2
	local g = d.ground(mid)
	local bx, by, big = mid - 24 + r(-6, 6), g + r(2, 24), 26
	wheel(d, bx, by, FAR - 4, big, 16, 3, if d.index % 2 == 0 then 1 else -1, farBody, farLit, mix(dusk, p.skyMid, 0.3))
	local a = r(-0.5, 0.4)
	local small = big / 2
	local sx, sy = bx + math.cos(a) * (big + small) * 1.02, by + math.sin(a) * (big + small) * 1.02
	wheel(d, sx, sy, FAR - 3, small, 10, 2, if d.index % 2 == 0 then -2 else 2, mix(farBody, p.near, 0.25), farLit, mix(dusk, p.skyMid, 0.3))
	if d.index % 2 == 0 then
		-- A clock tower, its face lit from inside.
		local x, w = d.x0 + r(66, 84), 17
		local top = d.ground(x) + r(26, 40)
		local stone, side = mix(p.near, p.far, 0.6), mix(p.far, p.light, 0.3)
		add(d, "block", x, top - 80, MID, w, 160, 0, stone)
		add(d, "block", x + w * 0.36, top - 80, MID, w * 0.28, 160, 0, side)
		add(d, "block", x, top + 0.6, MID, w * 1.24, 1.8, 0, side)
		add(d, "block", x, top - 18, MID, w * 1.14, 1.4, 0, side)
		add(d, "rise", x - w * 0.3, top + 12, MID, w * 0.6, 21, 0, stone)
		add(d, "slope", x + w * 0.3, top + 12, MID, w * 0.6, 21, 0, side)
		stroke(d, x, top + 20, x, top + 28, MID, 0.7, side)
		local cy = top - 8.6
		local before = #d.pieces
		halo(d, x, cy, MID + 0.2, 12, 30, p.detail, 0.05, 3)
		glow(add(d, "disc", x, cy, MID + 0.2, 13.5, 13.5, 0, mix(p.detail, p.near, 0.52)), 0.9)
		glow(add(d, "disc", x, cy, MID + 0.2, 11.6, 11.6, 0, p.light), 1)
		actSince(d, before, "dial", 0, x, cy)
		for i = 0, 1 do
			add(d, "block", x, cy, MID + 0.2, 11, 0.7, i * math.pi / 2, stone)
		end
		add(d, "disc", x, cy, MID + 0.2, 9.4, 9.4, 0, p.light).neon = true
		driven(stroke(d, x, cy, x, cy + 4.6, MID + 0.3, 0.7, p.skyTop), x, cy, -6)
		driven(stroke(d, x, cy, x + 2.2, cy + 2, MID + 0.3, 0.9, p.skyTop), x, cy, -1)
	else
		-- A pendulum as long as a street.
		local x, y = d.x0 + r(60, 85), d.ground(d.x0 + 70) + 92
		local swing: Move = { kind = "swing", size = 0.24, every = 7, phase = r(0, TAU), cx = x, cy = y }
		local long = r(74, 86)
		add(d, "block", x, y - long / 2, MID, 1.3, long, 0, mix(p.far, p.light, 0.2), swing)
		add(d, "disc", x, y - long, MID, 17, 17, 0, mix(p.far, p.light, 0.75), swing)
		add(d, "disc", x - 0.5, y - long - 0.7, MID, 15.6, 15.6, 0, mix(p.far, p.light, 0.3), swing)
		add(d, "disc", x, y - long, MID, 8, 8, 0, mix(p.far, p.light, 0.5), swing)
		glow(add(d, "disc", x, y - long, MID, 3, 3, 0, p.detail, swing), 0.75)
	end
	-- The wheels you ride over: dark, only their tops in view.
	local nx = d.x0 + r(20, 34)
	wheel(d, nx, d.ground(nx) - r(44, 50), NEAR, 27, 14, 2, if d.index % 2 == 0 then -1 else 1, p.near, mix(p.near, p.light, 0.5), mix(p.near, p.skyTop, 0.6))
	local mx = d.x0 + r(74, 88)
	wheel(d, mx, d.ground(mx) - r(34, 39), NEAR + 2, 13.5, 10, 2, if d.index % 2 == 0 then 2 else -2, mix(p.near, p.skyTop, 0.2), mix(p.near, p.light, 0.55), mix(p.near, p.skyTop, 0.6))
end

SKIES.clockwork = function(d: Draw)
	-- The great dial, seen through the works.
	local p = d.pal
	local cx, cy = Reactions.DIAL[1], Reactions.DIAL[2]
	stars(d, 12, p.light)
	local before = #d.pieces
	halo(d, cx, cy, SKY, 38, 88, p.detail, 0.02, 9)
	actSince(d, before, "dial", 0, cx, cy)
	glow(add(d, "disc", cx, cy, SKY, 40, 40, 0, mix(p.far, p.detail, 0.3)), 1)
	glow(add(d, "disc", cx - 0.2, cy - 0.3, SKY, 38, 38, 0, mix(p.far, p.skyTop, 0.35)), 1)
	before = #d.pieces
	glow(add(d, "disc", cx, cy, SKY, 36, 36, 0, p.light), 1)
	actSince(d, before, "dial", 1, cx, cy)
	local ink = mix(p.skyTop, p.near, 0.4)
	for i = 0, 5 do
		glow(add(d, "block", cx, cy, SKY, 34, if i % 3 == 0 then 1.8 else 0.8, i * math.pi / 6, ink), 1)
	end
	before = #d.pieces
	glow(add(d, "disc", cx, cy, SKY, 28, 28, 0, p.light), 1)
	actSince(d, before, "dial", 1, cx, cy)
	-- A ring of small marks inside, and a second, smaller dial.
	for i = 0, 23 do
		local a = i / 24 * TAU
		glow(add(d, "block", cx + math.cos(a) * 12.6, cy + math.sin(a) * 12.6, SKY, 0.9, 0.35, a, ink), 0.8)
	end
	glow(add(d, "disc", cx, cy - 6, SKY, 8, 8, 0, mix(p.light, p.skyTop, 0.3)), 1)
	glow(add(d, "disc", cx, cy - 6, SKY, 7, 7, 0, mix(p.light, p.skyTop, 0.1)), 1)
	driven(glow(stroke(d, cx, cy - 6.8, cx, cy - 3.2, SKY, 0.35, ink), 1), cx, cy - 6, -12)
	-- The hands. They stand near midnight.
	local function hand(a: number, long: number, wide: number, k: number)
		local sx, sy = math.sin(a), math.cos(a)
		act(glow(stroke(d, cx - sx * 3, cy - sy * 3, cx + sx * long * 0.72, cy + sy * long * 0.72, SKY, wide, ink), 1), "hand", k, cx, cy)
		act(glow(stroke(d, cx + sx * long * 0.7, cy + sy * long * 0.7, cx + sx * long, cy + sy * long, SKY, wide * 0.5, ink), 1), "hand", k, cx, cy)
		act(glow(add(d, "disc", cx + sx * long * 0.62, cy + sy * long * 0.62, SKY, wide * 2, wide * 2, 0, ink), 1), "hand", k, cx, cy)
	end
	hand(-0.42, 9.5, 1.3, 1)
	hand(-0.09, 14.5, 0.9, 12)
	glow(add(d, "disc", cx, cy, SKY, 3, 3, 0, mix(p.detail, p.far, 0.35)), 1)
	glow(add(d, "disc", cx, cy, SKY, 1.2, 1.2, 0, { 200, 40, 70 }), 1)
end

---------------------------------------------------------------------------------------
-- Soul Reaper

-- Black hills with a cathedral on every other one, dead trees, and graves on the near side
-- with candles burning for whoever is in them.
TILES.reaper = function(d: Draw)
	local r, p = d.random, d.pal
	range(d, FAR - 8, 2, 14, 40, 3.7, mix(p.far, p.skyLow, 0.55), mix(p.far, p.skyLow, 0.95))
	local stone, side = mix(p.far, p.skyMid, 0.3), mix(p.far, p.light, 0.12)
	-- A pointed window with a light in it.
	local function window(x: number, y: number, z: number, w: number, h: number, late: number)
		act(glow(add(d, "block", x, y, z, w, h, 0, mix(p.detail, p.skyLow, 0.45)), 0.75), "candle", late)
		act(glow(add(d, "peak", x, y + h / 2 + w * 0.6, z, w, w * 1.2, 0, mix(p.detail, p.skyLow, 0.45)), 0.75), "candle", late)
	end
	hills(d, FAR - 3, 3, function(x)
		return -8 + 9 * rolling(x, 1.9)
	end, mix(p.far, p.skyMid, 0.5))
	if d.index % 2 == 0 then
		local x = d.x0 + r(40, 60)
		local g = d.ground(x) - 14
		local top = g + 34
		-- Nave, roof, and two towers with spires.
		add(d, "block", x, top - 45, FAR, 34, 90, 0, stone)
		add(d, "peak", x, top + 9, FAR, 38, 19, 0, side)
		add(d, "peak", x - 1, top + 8, FAR, 34, 17, 0, stone)
		glow(add(d, "disc", x, top + 3, FAR + 0.4, 9, 9, 0, side), 0.55)
		act(glow(add(d, "disc", x, top + 3, FAR + 0.4, 7.4, 7.4, 0, mix(p.detail, p.skyLow, 0.45)), 0.75), "candle", 0.5)
		for i = 0, 2 do
			add(d, "block", x, top + 3, FAR + 0.5, 7.6, 0.5, i * math.pi / 3, stone)
		end
		for s = -1, 1, 2 do
			local tx, high = x + s * 22, top + (if s < 0 then 20 else 12)
			add(d, "block", tx, high - 60, FAR, 13, 120, 0, stone)
			add(d, "block", tx + 4.6, high - 60, FAR, 3.8, 120, 0, side)
			add(d, "block", tx, high, FAR, 15.4, 1.8, 0, side)
			add(d, "rise", tx - 3.6, high + 17, FAR, 7.2, 34, 0, stone)
			add(d, "slope", tx + 3.6, high + 17, FAR, 7.2, 34, 0, side)
			for k = -1, 1, 2 do
				add(d, "peak", tx + k * 6.4, high + 4.5, FAR, 3, 9, 0, stone)
			end
			window(tx - 1.6, high - 13, FAR + 0.4, 3.6, 9, if s < 0 then 0.2 else 0.8)
		end
		for k = -1, 1 do
			window(x + k * 8, top - 16, FAR + 0.4, 3.6, 10, 0.35 + 0.15 * k)
		end
	end
	-- Dead trees, every branch crooked.
	local function tree(x: number, foot: number, z: number, size: number, body: Rgb)
		local lean = r(-0.18, 0.18)
		local bend = x + size * lean
		stroke(d, x, foot - 40, x, foot, z, size * 0.17, body)
		stroke(d, x, foot - 2, bend, foot + size * 0.5, z, size * 0.14, body)
		for k = 1, 4 do
			local way = if k % 2 == 0 then 1 else -1
			local y = foot + size * (0.2 + 0.09 * k)
			local from = x + (bend - x) * (0.4 + 0.18 * k)
			local ex, ey = from + way * size * r(0.3, 0.46), y + size * r(0.12, 0.3)
			stroke(d, from, y, ex, ey, z, size * 0.07, body)
			stroke(d, ex, ey, ex + way * size * r(0.02, 0.16), ey + size * r(0.2, 0.34), z, size * 0.045, body)
			stroke(d, ex, ey, ex + way * size * r(0.2, 0.3), ey - size * r(-0.08, 0.04), z, size * 0.035, body)
		end
	end
	local bark = mix(p.near, p.far, 0.45)
	along(d, 1, function(x: number)
		tree(x, d.ground(x) - 6, MID, r(38, 50), bark)
	end)
	along(d, 2, function(x: number)
		local size = r(90, 130)
		local top = d.ground(x) + r(-22, -13)
		cluster(d, MID, { { x, top - size / 2, size } }, mix(p.near, p.far, 0.55), mix(p.far, p.detail, 0.22), 0.6)
	end)
	-- Graves on a near mound.
	along(d, 1, function(x: number)
		local size = r(120, 150)
		local top = d.ground(x) + r(-24, -17)
		local rim = mix(p.near, p.light, 0.42)
		for k = -2, 2 do
			local gx = x + k * 11 + r(-2, 2)
			local gy = top - (gx - x) ^ 2 / size
			local w, h, a = r(5, 6.6), r(6, 9), r(-0.16, 0.16)
			local slab = mix(p.near, p.far, 0.55)
			local tx, ty = gx - math.sin(a) * h, gy + math.cos(a) * h
			for pass = 0, 1 do
				local o = if pass == 0 then 0.5 else 0
				local color = if pass == 0 then rim else slab
				add(d, "disc", tx + o, ty + o, NEAR, w, w, 0, color)
				add(d, "block", (gx + tx) / 2 + o, (gy + ty) / 2 - 1.5, NEAR, w, h + 3, a, color)
			end
			if k % 2 == 0 then
				-- A candle at its foot.
				local cx, cy = gx + w * 0.75, gy - 0.4
				local flicker: Move = { kind = "breathe", size = 0.35, every = r(0.9, 1.6), phase = r(0, TAU) }
				glow(add(d, "block", cx, cy + 0.8, NEAR + 1, 0.9, 2.6, 0, mix(p.light, p.near, 0.3)), 0.8)
				act(glow(add(d, "disc", cx, cy + 3, NEAR + 1, 6, 6, 0, p.detail, flicker), 0.1), "candle", 0.3 + 0.1 * k)
				act(glow(add(d, "peak", cx, cy + 3.1, NEAR + 1, 1, 2.2, 0, p.detail, flicker), 0.95), "candle", 0.3 + 0.1 * k)
			end
		end
		cluster(d, NEAR, { { x, top - size / 2, size } }, p.near, rim, 0.5)
	end)
	-- Things in the dark that only look while you phase.
	along(d, 3, function(x: number)
		local y, s, at = d.ground(x) + r(-14, 4), r(0.9, 1.5), r(0, 1)
		for k = -1, 1, 2 do
			act(glow(add(d, "disc", x + k * s * 1.1, y, NEAR + 1.4, s, s, 0, p.detail), 0), "eyes", at)
		end
	end)
end

SKIES.reaper = function(d: Draw)
	-- Death stands in front of the moon and leans on a scythe.
	local p = d.pal
	local cx, cy = Reactions.REAPER[1], Reactions.REAPER[2]
	stars(d, 12, p.light)
	orb(d, cx + 2, cy + 6, 33, p.light, 0.85)
	for _, c in { { -9, 13, 5 }, { 12, 10, 6.5 }, { 14, 2, 3.4 }, { -11, 3, 4 }, { 4, 18, 3 } } do
		glow(add(d, "disc", cx + c[1], cy + c[2], SKY, c[3], c[3], 0, p.skyMid), 0.16)
	end
	local black = mix(p.skyTop, p.skyMid, 0.25)
	local fold = mix(p.skyTop, p.skyLow, 0.4)
	-- k: 0 the body, 1 the scythe, 2 the eyes, 3 the light round them.
	local function part(q: Piece, k: number)
		act(glow(q, if k == 3 then 0.22 else 1), "reaper", k, cx, cy)
	end
	-- The robe falls out of sight; its sleeve reaches for the staff.
	part(add(d, "peak", cx, cy - 13, SKY, 30, 40, 0, black), 0)
	part(add(d, "peak", cx - 6, cy - 16, SKY, 16, 32, 0.12, black), 0)
	part(add(d, "peak", cx + 3, cy - 15, SKY, 5, 32, 0.06, fold), 0)
	part(add(d, "peak", cx - 4, cy - 17, SKY, 4, 30, -0.1, fold), 0)
	part(add(d, "disc", cx, cy + 1.5, SKY, 12, 12, 0, black), 0)
	part(add(d, "disc", cx - 0.4, cy + 7.4, SKY, 9.4, 9.4, 0, black), 0)
	part(add(d, "peak", cx - 2, cy + 11.4, SKY, 8, 8.4, 0.5, black), 0)
	part(add(d, "disc", cx + 0.6, cy + 6.8, SKY, 6.6, 6.6, 0, fold), 0)
	part(add(d, "disc", cx + 0.9, cy + 6.6, SKY, 6, 6, 0, { p.skyTop[1] * 0.4, p.skyTop[2] * 0.4, p.skyTop[3] * 0.4 }), 0)
	for s = -1, 1, 2 do
		local ex, ey = cx + 1.1 + s * 1.3, cy + 6.9
		part(add(d, "disc", ex, ey, SKY, 3.2, 3.2, 0, p.detail), 3)
		-- Slanted, so they look angry.
		part(add(d, "block", ex, ey, SKY, 1.9, 0.6, s * 0.42, p.detail), 2)
		part(add(d, "disc", ex - s * 0.3, ey - 0.2, SKY, 0.9, 0.9, 0, mix(p.detail, { 255, 255, 255 }, 0.6)), 2)
	end
	part(stroke(d, cx + 4, cy + 1.6, cx + 10.4, cy - 1.4, SKY, 3.6, black), 0)
	-- Staff and blade.
	part(stroke(d, cx + 13, cy - 24, cx + 9.4, cy + 17, SKY, 0.9, black), 1)
	-- Its back is one long curve; the lit edge runs along the other side.
	local function back(u: number): (number, number, number)
		return cx + 11 - 25 * u, cy + 18.4 + 4.6 * math.sin(u * 2.4) - 9 * u * u, 4.4 * (1 - u ^ 1.6) + 0.15
	end
	local N = 9
	for k = 1, N do
		local ax, ay, aw = back((k - 1) / N)
		local bx, by, bw = back(k / N)
		local w = (aw + bw) / 2
		part(stroke(d, ax, ay - w / 2, bx, by - w / 2, SKY, w, black), 1)
	end
	for k = 1, N do
		local ax, ay, aw = back((k - 1) / N)
		local bx, by, bw = back(k / N)
		part(stroke(d, ax, ay - aw, bx, by - bw, SKY, 0.5, mix(p.light, p.detail, 0.6)), 1)
	end
	-- Bony fingers round it.
	for k = 0, 2 do
		part(stroke(d, cx + 9.6, cy - 0.3 - 0.9 * k, cx + 12, cy - 0.5 - 0.9 * k, SKY, 0.5, mix(p.light, p.far, 0.3)), 0)
	end
end

---------------------------------------------------------------------------------------
-- Seraph

-- Banks of cloud at dawn, temples on islands that hang between them, broken columns, and
-- light coming down.
TILES.seraph = function(d: Draw)
	local r, p = d.random, d.pal
	-- The clouds glow a little by themselves, so they stay soft in the dim light.
	local function bank(x: number, top: number, z: number, size: number, body: Rgb, rim: Rgb, soft: Rgb?, n: number)
		local before = #d.pieces
		local puffs: { { number } } = {}
		for k = 1, n do
			local u = (k - 0.5) / n * 2 - 1
			local s = size * (0.62 - 0.26 * math.abs(u)) * r(0.85, 1.15)
			table.insert(puffs, { x + u * size * 0.72, top - s * 0.5 - size * 0.24 * u * u, s })
		end
		cluster(d, z, puffs, body, rim, 0.8, { kind = "sway", size = 1.2, every = r(14, 20), phase = r(0, TAU) }, soft)
		for i = before + 1, #d.pieces do
			d.pieces[i].neon = true
		end
	end
	hills(d, FAR - 6, 4, function(x)
		return 2 + 9 * rolling(x, 0.8)
	end, mix(p.far, p.skyLow, 0.5))
	for i = 1, 4 do
		d.pieces[#d.pieces - i + 1].neon = false
	end
	along(d, 2, function(x: number)
		bank(x, d.ground(x) + r(6, 26), FAR - 4, r(38, 52), mix(p.far, p.skyLow, 0.35), mix(p.far, p.light, 0.75), nil, 4)
	end)
	-- Light falling through a gap.
	along(d, 1, function(x: number)
		local ray: Move = { kind = "breathe", size = 0.7, every = r(6, 10), phase = r(0, TAU) }
		for k = 1, 3 do
			glow(add(d, "block", x + 7 * k, d.ground(x) + 30, MID - 6, 15 - 4 * k, 200, -0.36, p.detail, ray), 0.03)
		end
	end)
	local marble, shade, gold = mix(p.far, p.light, 0.72), mix(p.far, p.near, 0.25), mix(p.detail, p.far, 0.38)
	if d.index % 2 == 0 then
		-- An island with a temple on it. It hangs in the air and bobs.
		local x, y = d.x0 + r(40, 62), d.ground(d.x0 + 50) + r(16, 32)
		local bob: Move = { kind = "sway", size = 0, every = 9, phase = 0 }
		add(d, "peak", x, y - 12, FAR + 6, 46, 24, math.pi, shade, bob)
		add(d, "peak", x - 11, y - 9, FAR + 6, 18, 20, math.pi, mix(shade, p.far, 0.6), bob)
		add(d, "block", x, y + 1, FAR + 6, 48, 3, 0, mix(p.far, p.track, 0.25), bob)
		add(d, "block", x, y + 3.4, FAR + 6, 36, 2, 0, marble, bob)
		for k = 0, 3 do
			local px = x - 14 + 28 / 3 * k
			add(d, "block", px, y + 12, FAR + 6, 2.8, 16, 0, mix(marble, shade, 0.35), bob)
			add(d, "block", px + 0.7, y + 12, FAR + 6, 1.2, 16, 0, marble, bob)
		end
		add(d, "block", x, y + 21, FAR + 6, 35, 2.6, 0, marble, bob)
		glow(add(d, "block", x, y + 22.6, FAR + 6, 35, 0.7, 0, gold, bob), 0.9)
		add(d, "peak", x, y + 27.4, FAR + 6, 36, 9, 0, marble, bob)
		add(d, "peak", x, y + 26.6, FAR + 6, 27, 6.2, 0, shade, bob)
		act(glow(add(d, "disc", x, y + 26, FAR + 6, 3, 3, 0, p.detail, bob), 0.9), "glory", 0)
		-- Water running off its edge into nothing.
		for k = 0, 1 do
			glow(add(d, "block", x + 21 - 1.2 * k, y - 16, FAR + 6.5, 2.4 - 1.2 * k, 34, 0, mix(p.light, p.detail, 0.4), { kind = "breathe", size = 0.4, every = 2 + k, phase = 0 }), 0.22)
		end
	else
		-- A gate standing alone in the clouds.
		local x, y = d.x0 + r(36, 64), d.ground(d.x0 + 50) + r(6, 16)
		for s = -1, 1, 2 do
			add(d, "block", x + s * 13, y - 22, FAR + 6, 5, 80, 0, mix(marble, shade, 0.35))
			add(d, "block", x + s * 13 + 1.4, y - 22, FAR + 6, 2, 80, 0, marble)
			glow(add(d, "block", x + s * 13, y + 18.6, FAR + 6, 7, 1.6, 0, gold), 0.9)
		end
		local ax, ay = x + 13, y + 19
		for k = 1, 9 do
			local a = k / 9 * math.pi
			local bx, by = x + 13 * math.cos(a), y + 19 + 13 * math.sin(a)
			stroke(d, ax, ay, bx, by, FAR + 6, 4.4, mix(marble, shade, 0.15))
			act(glow(stroke(d, ax * 0.9 + x * 0.1, ay * 0.9 + (y + 19) * 0.1, bx * 0.9 + x * 0.1, by * 0.9 + (y + 19) * 0.1, FAR + 6.3, 0.8, gold), 0.9), "glory", k / 9)
			ax, ay = bx, by
		end
	end
	along(d, 2, function(x: number)
		bank(x, d.ground(x) + r(-16, -4), MID, r(44, 60), mix(p.near, p.far, 0.55), mix(p.far, p.light, 0.8), mix(p.near, p.far, 0.95), 4)
	end)
	-- A column with its top gone, standing in the nearest cloud.
	along(d, 1, function(x: number)
		local top, w = d.ground(x) + r(-9, 6), r(6, 7.5)
		local z = NEAR
		local dark = mix(p.near, p.far, 0.5)
		add(d, "block", x, top - 30, z, w, 60, 0, dark)
		add(d, "slope", x, top + 1.6, z, w, 3.4, 0, dark)
		for k = 1, 2 do
			add(d, "block", x + w * (0.06 + 0.16 * k), top - 30, z, w * 0.09, 60, 0, mix(dark, p.light, 0.25 + 0.15 * k))
		end
		glow(add(d, "block", x, top - 9, z, w * 1.12, 1.2, 0, gold), 0.8)
		bank(x + r(-14, 14), d.ground(x) - r(20, 27), z + 0.6, r(48, 58), p.near, mix(p.near, p.light, 0.55), mix(p.near, p.far, 0.35), 4)
	end)
	-- Feathers on the air.
	along(d, 2, function(x: number)
		local fall: Move = { kind = "climb", size = -34, every = r(13, 19), phase = r(0, TAU) }
		local y, a = d.ground(x) + r(6, 20), r(-0.6, 0.6)
		glow(add(d, "block", x, y, MID + 8, 3, 0.7, a, p.detail, fall), 0.65)
		glow(add(d, "block", x, y, MID + 8, 4, 0.2, a, p.light, fall), 0.65)
	end)
end

SKIES.seraph = function(d: Draw)
	-- A light with six wings folded round it, inside a ring.
	local p = d.pal
	local cx, cy = Reactions.SERAPH[1], Reactions.SERAPH[2]
	stars(d, 5, p.detail)
	halo(d, cx, cy, SKY, 12, 92, p.detail, 0.036, 6)
	-- A ring of beads, large and small.
	for k = 0, 11 do
		local a = k / 12 * TAU
		local size = if k % 3 == 0 then 1.9 else 0.9
		act(glow(add(d, "disc", cx + math.cos(a) * 21, cy + math.sin(a) * 21, SKY, size, size, 0, mix(p.detail, p.skyMid, 0.2)), 0.9), "glory", k / 12, cx, cy)
	end
	-- A wing: an arm from one place to another, and feathers along it that turn from `from`
	-- to `to` and get longer. k says how far each part swings when the wings open.
	local pale = mix(p.light, p.detail, 0.55)
	local function wing(n: number, x0: number, y0: number, x1: number, y1: number, from: number, to: number, short: number, long: number, swing: number)
		for s = -1, 1, 2 do
			local function part(q: Piece, k: number)
				act(glow(q, 1), "wing", s * k, cx, cy)
			end
			for i = 1, n do
				local u = (i - 1) / (n - 1)
				local a, far = from + (to - from) * u, short + (long - short) * u
				local ax, ay = x0 + (x1 - x0) * u, y0 + (y1 - y0) * u
				local bx, by = ax + math.cos(a) * far, ay + math.sin(a) * far
				local tint = mix(mix(p.light, p.skyLow, 0.45), pale, 0.2 + 0.6 * u + 0.2 * (i % 2))
				local k = swing * (0.4 + 0.6 * u)
				part(add(d, "disc", cx + s * (bx + 0.8 * math.cos(a)), cy + by + 0.8 * math.sin(a), SKY, 3.3, 3.3, 0, tint), k)
				part(stroke(d, cx + s * ax, cy + ay, cx + s * bx, cy + by, SKY, 3.3, tint), k)
			end
			part(stroke(d, cx + s * x0, cy + y0, cx + s * x1, cy + y1, SKY, 2.2, pale), swing * 0.7)
		end
	end
	wing(3, 1, -3, 2.6, -8, -0.95, -1.45, 5, 9, -0.5)
	wing(4, 1, 3, 4, 11, 0.05, 1.05, 4, 7.5, 0.5)
	wing(5, 2, 1.5, 11.5, 7, -1.4, -0.5, 6, 10.5, 0.8)
	for k = 2, 0, -1 do
		local size = if k == 0 then 4 else 5 + 3.2 * k
		act(glow(add(d, "disc", cx, cy, SKY, size, size, 0, if k == 0 then mix(p.detail, { 255, 255, 255 }, 0.5) else p.detail), if k == 0 then 1 else 0.3), "glory", 0, cx, cy)
	end
end

---------------------------------------------------------------------------------------
-- Dragon Pearl

-- Pillars of rock in the mist with pagodas on them, blossoming trees, and paper lanterns
-- going up into the night.
TILES.dragon = function(d: Draw)
	local r, p = d.random, d.pal
	-- Tall rounded rocks, one behind the other.
	local function pillar(x: number, top: number, z: number, w: number, body: Rgb, lit: Rgb, bush: Rgb?)
		add(d, "disc", x, top - w / 2, z, w, w, 0, lit)
		add(d, "disc", x - w * 0.06, top - w * 0.54, z, w * 0.97, w * 0.97, 0, body)
		add(d, "block", x, top - w / 2 - 70, z, w, 140, 0, body)
		add(d, "block", x + w * 0.42, top - w / 2 - 70, z, w * 0.16, 140, 0, lit)
		if bush then
			cluster(d, z, { { x - w * 0.22, top - w * 0.04, w * 0.4 }, { x + w * 0.16, top + w * 0.02, w * 0.5 } }, bush, mix(bush, lit, 0.7), 0.5)
		end
	end
	along(d, 3, function(x: number)
		pillar(x, d.ground(x) + r(12, 56), FAR - 8, r(16, 26), mix(p.far, p.skyLow, 0.45), mix(p.far, p.skyLow, 0.8))
	end)
	local px = d.x0 + r(24, 44)
	local ptop = d.ground(px) + r(0, 14)
	local rock, rockLit = mix(p.far, p.skyMid, 0.3), mix(p.far, p.light, 0.25)
	if d.index % 2 == 0 then
		-- A pagoda, each roof smaller than the one below, lit from inside.
		local z = FAR + 0.5
		local wall, roof = mix(p.near, p.far, 0.6), mix(p.near, p.skyTop, 0.3)
		local y = ptop - 2
		for k = 0, 3 do
			local w = 17 - 3 * k
			add(d, "block", px, y + 3, z, w, 8, 0, wall)
			for s = -1, 1 do
				act(glow(add(d, "block", px + s * w * 0.29, y + 2.6, z, w * 0.18, 4, 0, mix(p.detail, p.skyLow, 0.3)), 0.85), "lamp", 0.2 * k)
			end
			add(d, "peak", px, y + 9, z, w * 1.7, 5.4, 0, roof)
			-- Eaves that turn up, with light along them.
			for s = -1, 1, 2 do
				stroke(d, px + s * w * 0.74, y + 6.5, px + s * w * 0.98, y + 8.5, z, 1, roof)
			end
			glow(add(d, "block", px, y + 6.5, z, w * 1.52, 0.5, 0, p.detail), 0.4)
			y += 9.4
		end
		stroke(d, px, y, px, y + 9, z, 0.7, roof)
		glow(add(d, "disc", px, y + 6, z, 1.8, 1.8, 0, p.detail), 0.8)
	end
	pillar(px, ptop, FAR, r(28, 34), rock, rockLit)
	pillar(d.x0 + r(68, 84), d.ground(d.x0 + 76) + r(-4, 22), FAR, r(20, 26), rock, rockLit, mix(p.near, p.far, 0.3))
	-- Blossoming trees.
	local function tree(x: number, foot: number, z: number, size: number, bark: Rgb, bloom: Rgb, rim: Rgb, soft: Rgb)
		local way = if r(0, 1) < 0.5 then -1 else 1
		local kx, ky = x + way * size * 0.14, foot + size * 0.34
		stroke(d, x - way * size * 0.05, foot - 34, x, foot, z, size * 0.13, bark)
		stroke(d, x, foot - 1, kx, ky, z, size * 0.11, bark)
		stroke(d, kx, ky, kx - way * size * 0.42, ky + size * 0.26, z, size * 0.07, bark)
		stroke(d, kx, ky, kx + way * size * 0.5, ky + size * 0.2, z, size * 0.07, bark)
		stroke(d, kx, ky, kx + way * size * 0.06, ky + size * 0.4, z, size * 0.06, bark)
		local move: Move = { kind = "sway", size = 0.5, every = 8, phase = r(0, TAU) }
		cluster(d, z, {
			{ kx - way * size * 0.5, ky + size * 0.3, size * 0.46 },
			{ kx + way * size * 0.58, ky + size * 0.24, size * 0.42 },
			{ kx - way * size * 0.14, ky + size * 0.5, size * 0.54 },
			{ kx + way * size * 0.26, ky + size * 0.46, size * 0.5 },
		}, bloom, rim, 0.7, move, soft)
	end
	local pink: Rgb = { 206, 84, 120 }
	along(d, 1, function(x: number)
		tree(x, d.ground(x) - 4, MID, r(30, 36), mix(p.near, p.skyTop, 0.2), mix(pink, p.near, 0.42), mix(pink, p.light, 0.3), mix(pink, p.near, 0.22))
	end)
	along(d, 1, function(x: number)
		local size = r(110, 140)
		local top = d.ground(x) + r(-24, -17)
		cluster(d, NEAR, { { x, top - size / 2, size } }, p.near, mix(p.near, p.light, 0.35), 0.6)
		-- A stone lamp by the way.
		local lx = x + r(12, 18)
		local y = top - (lx - x) ^ 2 / size
		local stone = mix(p.near, p.far, 0.6)
		add(d, "block", lx, y + 3, NEAR + 0.4, 1.5, 7, 0, stone)
		halo(d, lx, y + 8.4, NEAR + 0.4, 4, 15, p.detail, 0.06, 3)
		add(d, "block", lx, y + 6.6, NEAR + 0.5, 5, 0.9, 0, stone)
		act(glow(add(d, "block", lx, y + 8.6, NEAR + 0.5, 3, 3.2, 0, p.detail), 0.95), "lamp", 0.9)
		add(d, "peak", lx, y + 11.6, NEAR + 0.5, 7.4, 3.2, 0, stone)
	end)
	-- Paper lanterns on their way up.
	along(d, 4, function(x: number, i: number)
		local z = if i % 2 == 0 then MID + 8 else FAR + 10
		local s = r(3, 4.4)
		local rise: Move = { kind = "climb", size = 46, every = r(24, 34), phase = r(0, TAU) }
		local y = d.ground(x) + r(14, 30)
		local color: Rgb = if i % 3 == 0 then { 255, 120, 70 } else p.detail
		act(glow(add(d, "disc", x, y, z, s * 2.8, s * 2.8, 0, color, rise), 0.1), "lamp", r(0, 1))
		local late = r(0, 1)
		act(glow(add(d, "block", x, y, z, s, s * 1.1, 0, mix(color, { 190, 40, 30 }, 0.35), rise), 0.9), "lamp", late)
		act(glow(add(d, "disc", x, y - s * 0.12, z, s * 0.62, s * 0.62, 0, mix(color, { 255, 240, 190 }, 0.6), rise), 0.9), "lamp", late)
		glow(add(d, "block", x, y + s * 0.62, z, s * 0.7, s * 0.2, 0, p.near, rise), 0.9)
	end)
end

SKIES.dragon = function(d: Draw)
	-- A dragon wound round the moon. It sets off after a perfect flip. k is how many pieces
	-- behind the head it is (0 the head); cy says which layer: 0 body, 1 fins, 2 belly.
	local p = d.pal
	local cx, cy = Reactions.WYRM[1], Reactions.WYRM[2]
	stars(d, 10, p.light)
	orb(d, cx, cy, 25, p.light, 0.95)
	for _, c in { { -5, 5, 5 }, { 5, -3, 7 }, { 3, 7, 3.6 } } do
		glow(add(d, "disc", cx + c[1], cy + c[2], SKY, c[3], c[3], 0, p.skyLow), 0.2)
	end
	local jade, deep, gold: Rgb = { 22, 118, 90 }, { 8, 58, 54 }, { 236, 172, 70 }
	local N = Reactions.WYRM_PIECES
	for i = N, 1, -1 do
		local fat = Reactions.wyrmFat(i)
		if i % 2 == 0 then
			act(glow(add(d, "peak", cx, cy, SKY, 3, 2.6, 0, { 226, 92, 44 }), 1), "wyrm", i, cx, 1, gold)
		end
		act(glow(add(d, "block", cx, cy, SKY, 4, fat, 0, if i % 2 == 0 then jade else mix(jade, deep, 0.3)), 1), "wyrm", i, cx, 0)
		if i <= N - 6 then
			act(glow(add(d, "block", cx, cy, SKY, 3.8, fat * 0.3, 0, mix(gold, jade, 0.25)), 1), "wyrm", i, cx, 2)
		end
	end
	-- The head: x forward and y up from the neck, in its own measure. Its pieces keep that
	-- place in x and y until shared/Reactions puts them on the neck.
	local function head(shape: Pens.Shape, x: number, y: number, w: number, h: number, rot: number, color: Rgb)
		act(glow(add(d, shape, cx + x, cy + y, SKY, w, h, rot, color), 1), "wyrm", 0, cx, cy)
	end
	-- A spike of `long` that starts at x, y and points along `a`.
	local function spike(x: number, y: number, a: number, wide: number, long: number, color: Rgb)
		head("peak", x + math.cos(a) * long / 2, y + math.sin(a) * long / 2, wide, long, a - math.pi / 2, color)
	end
	local flame: Rgb = { 226, 92, 44 }
	for k = 0, 4 do
		spike(-0.2, 0.2, math.pi + 0.95 - 0.42 * k, 2.4, if k == 2 then 6.6 else 5.6, if k % 2 == 0 then flame else gold)
	end
	spike(-0.4, 1.4, 2.35, 1.1, 5.4, gold)
	spike(0.5, 1.6, 2.05, 0.9, 4.2, mix(gold, { 255, 255, 255 }, 0.3))
	head("block", 2.2, -1.5, 4, 0.9, -0.24, mix(jade, deep, 0.4))
	head("disc", 0.2, 0.1, 4, 4, 0, jade)
	head("block", 2.6, 0.2, 4.2, 2.1, -0.06, jade)
	head("disc", 4.5, 0.4, 2.3, 2.3, 0, mix(jade, { 90, 200, 150 }, 0.4))
	head("block", 2.9, 1.2, 3.4, 0.5, -0.06, gold)
	spike(3.7, -0.7, -1.7, 0.7, 1.2, { 250, 240, 220 })
	head("disc", 1.1, 0.8, 1.3, 1.3, 0, { 255, 226, 110 })
	head("disc", 1.35, 0.8, 0.6, 0.6, 0, deep)
	head("block", 5.6, -1, 3, 0.28, -1.1, gold)
	head("block", 5.5, -3.4, 2.6, 0.24, 1, gold)
	-- Bands of cloud across the foot of the moon.
	for k, c in { { -9, -10, 20 }, { 6, -12, 24 } } do
		local drift: Move = { kind = "sway", size = 2, every = 17 + 3 * k, phase = k }
		glow(add(d, "block", cx + c[1], cy + c[2], SKY + 1.4, c[3], 1.7, 0, mix(p.skyLow, p.skyMid, 0.3), drift), 0.92)
		for s = -1, 1, 2 do
			glow(add(d, "disc", cx + c[1] + s * c[3] / 2, cy + c[2], SKY + 1.4, 1.7, 1.7, 0, mix(p.skyLow, p.skyMid, 0.3), drift), 0.92)
		end
	end
end

return SceneryGrand
