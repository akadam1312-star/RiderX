--!strict
-- The background of the game world in every GUI skin: what stands behind the track (hills,
-- towers, clouds...), one big thing in the sky (moon, sun, planet) and how they move.
-- Pure: this says what goes where; client/LevelView makes the parts. Colours come from
-- shared/WorldSkins. Everything is well behind the track and dimmer than it, so it never
-- gets in the way of reading a landing (tests/WorldSkins.spec).
-- Pieces with a `role` also answer what you do (perfect landings, flip chains, phasing...):
-- how is in shared/Reactions.
-- To add a skin: a painter in TILES and, if it has one, a thing in the sky in SKIES.

local HudSkins = require("./HudSkins")
local Reactions = require("./Reactions")
local WorldSkins = require("./WorldSkins")

type Rgb = HudSkins.Rgb

-- A peak is a triangle standing on its base; a slope is the right half of one, `w` wide, and
-- a rise the left half.
export type Shape = "block" | "disc" | "peak" | "slope" | "rise"

--   sway     side to side by `size` studs
--   breathe  slowly dims and brightens
--   strike   lightning: a flash every `every` seconds that dies away at once
--   scan     swings about its foot by `size` radians
--   blink    shuts for a moment every `every` seconds
--   march    steps left and right by up to `size` studs, one pixel at a time
--   drip     hangs, then falls and fades
--   pass     goes by from `size` studs before its place to as far after it (or back, when
--            negative), fading in and out
export type MoveKind = "sway" | "breathe" | "strike" | "scan" | "blink" | "march" | "drip" | "pass"
export type Move = { kind: MoveKind, size: number, every: number, phase: number }

export type Piece = {
	shape: Shape,
	x: number, -- centre
	y: number,
	z: number,
	w: number, -- a disc is w across
	h: number,
	rot: number, -- radians
	color: Rgb,
	opacity: number,
	neon: boolean, -- glows; the rest is lit by the ambient light and looks darker
	move: Move?,
	role: Reactions.Role?,
}

local Scenery = {}

Scenery.MAX_TILE = 100 -- pieces in 100 studs
Scenery.MAX_HIDDEN = 16 -- and this many that only show in a reaction
Scenery.MAX_SKY = 80
Scenery.FRONT = -36 -- nothing comes closer to the track than this

-- Layers, front to back. They are far enough apart to slide past each other as you ride.
-- What's further off looks smaller: a size at NEAR takes about 1.2 times as much at MID and
-- 1.4 times at FAR to look the same.
local NEAR = -42
local MID = -64
local FAR = -90
local SKY = -120
Scenery.BACKDROP = -130

-- Mist lying across the view, in front of what's at FAR and in front of everything: all of
-- it sinks away toward the bottom of the view and the feet of things are never seen. `opacity` is how solid it gets; `top` and
-- `full` are where on its sheet (0 top, 1 bottom, the middle of the view at 0.5) it starts
-- and is at its full. Only the part from `top` down is drawn.
export type Mist = { z: number, top: number, full: number, opacity: number }
Scenery.MISTS = {
	{ z = -80, top = 0.46, full = 0.58, opacity = 0.62 },
	{ z = -53, top = 0.5, full = 0.62, opacity = 0.42 },
	{ z = -37, top = 0.51, full = 0.6, opacity = 0.7 },
} :: { Mist }

-- Where on the backdrop the three sky colours are. The view shows its middle third or so,
-- more when the camera pulls back.
Scenery.SKY_STOPS = { 0.36, 0.47, 0.64 }

local FLOOR = -95 -- scenery stands this far below the ground, out of sight
local TAU = 2 * math.pi

type Roll = (a: number, b: number) -> number
type Draw = {
	pieces: { Piece },
	pal: WorldSkins.Palette,
	random: Roll,
	ground: (x: number) -> number,
	x0: number,
	x1: number,
	index: number,
}

local function add(
	d: Draw,
	shape: Shape,
	x: number,
	y: number,
	z: number,
	w: number,
	h: number,
	rot: number,
	color: Rgb,
	move: Move?
): Piece
	-- A hair apart in depth, so overlapping pieces don't flicker.
	local piece: Piece = {
		shape = shape,
		x = x,
		y = y,
		z = z + #d.pieces * 0.02,
		w = w,
		h = h,
		rot = rot,
		color = color,
		opacity = 1,
		neon = false,
		move = move,
	}
	table.insert(d.pieces, piece)
	return piece
end

-- Something that glows, at `opacity`.
local function glow(p: Piece, opacity: number): Piece
	p.neon = true
	p.opacity = opacity
	return p
end

-- A straight stroke between two points.
local function stroke(d: Draw, ax: number, ay: number, bx: number, by: number, z: number, width: number, color: Rgb, move: Move?): Piece
	local dx, dy = bx - ax, by - ay
	local len = math.sqrt(dx * dx + dy * dy)
	return add(d, "block", (ax + bx) / 2, (ay + by) / 2, z, len + width * 0.5, width, math.atan2(dy, dx), color, move)
end

-- Gives a piece a part to play in shared/Reactions.
local function act(p: Piece, kind: string, k: number, cx: number?, cy: number?, hot: Rgb?): Piece
	p.role = { kind = kind, k = k, cx = cx or 0, cy = cy or 0, hot = hot }
	return p
end

-- The same for everything painted since there were `n` pieces.
local function actSince(d: Draw, n: number, kind: string, k: number, cx: number?, cy: number?, hot: Rgb?)
	for i = n + 1, #d.pieces do
		act(d.pieces[i], kind, k, cx, cy, hot)
	end
end

local function mix(a: Rgb, b: Rgb, k: number): Rgb
	return { a[1] + (b[1] - a[1]) * k, a[2] + (b[2] - a[2]) * k, a[3] + (b[3] - a[3]) * k }
end

-- Runs `fn` at `n` places spread along the tile, each a little off its spot.
local function along(d: Draw, n: number, fn: (x: number, i: number) -> ())
	local step = (d.x1 - d.x0) / n
	for i = 1, n do
		fn(d.x0 + (i - 0.5 + d.random(-0.3, 0.3)) * step, i)
	end
end

-- A light with a soft edge: rings that add up toward the middle. They lie closer together
-- there, which looks smoother and covers less of the screen than even steps.
local function halo(d: Draw, x: number, y: number, z: number, from: number, to: number, color: Rgb, opacity: number, rings: number, move: Move?)
	for k = rings, 1, -1 do
		local size = from + (to - from) * (k / rings) ^ 1.5
		glow(add(d, "disc", x, y, z, size, size, 0, color, move), opacity)
	end
end

-- A cluster of round shapes (a crown, a cloud) that reads as one: a lit edge up and to the
-- right of the whole, and no lines where the circles overlap. With `soft`, each has a
-- lighter side too, which makes it round.
local function cluster(d: Draw, z: number, puffs: { { number } }, body: Rgb, rim: Rgb, edge: number, move: Move?, soft: Rgb?)
	for _, q in puffs do
		add(d, "disc", q[1] + edge * 0.6, q[2] + edge, z, q[3], q[3], 0, rim, move)
	end
	for _, q in puffs do
		add(d, "disc", q[1], q[2], z, q[3], q[3], 0, body, move)
	end
	if soft then
		for _, q in puffs do
			local s = q[3]
			add(d, "disc", q[1] + s * 0.06, q[2] + s * 0.07, z, s * 0.82, s * 0.82, 0, soft, move)
		end
	end
end

-- The same number from 0 to 1 for the same place, so ranges run on from tile to tile.
local function hash(v: number): number
	local h = math.sin(v * 12.9898) * 43758.5453
	return h - math.floor(h)
end

-- Rolling ground from -1 to 1.
local function rolling(x: number, seed: number): number
	return 0.5 * math.sin(x * 0.023 + seed) + 0.32 * math.sin(x * 0.051 + seed * 2.3) + 0.18 * math.sin(x * 0.097 + seed * 1.7)
end

-- Soft hills, `n` stretches to a tile, solid far down below their tops.
local function hills(d: Draw, z: number, n: number, height: (x: number) -> number, color: Rgb)
	local step = (d.x1 - d.x0) / n
	for i = 0, n - 1 do
		local ax, bx = d.x0 + i * step, d.x0 + (i + 1) * step
		local ay, by = d.ground(ax) + height(ax), d.ground(bx) + height(bx)
		local x, low, h = (ax + bx) / 2, math.min(ay, by), math.abs(ay - by)
		-- A little overlap, or the sky shows through the joints.
		add(d, "block", x, low - 55, z, step + 0.3, 110, 0, color)
		if h > 0.1 then
			add(d, if by < ay then "slope" else "rise", x, low + h / 2, z, step, h, 0, color)
		end
	end
end

-- A mountain range of `n` peaks to a tile, its tops `low` to `high` above the ground, every
-- one with a dark side, a side in the light and a spur across it. With `cap`, there is snow
-- that far down from each top.
local function range(d: Draw, z: number, n: number, low: number, high: number, seed: number, body: Rgb, lit: Rgb, cap: number?, snow: Rgb?, shade: Rgb?)
	local step = (d.x1 - d.x0) / n
	local H = 120
	for i = 0, n - 1 do
		local k = (d.index * n + i) * 1.37 + seed
		local x = d.x0 + (i + 0.5 + 0.5 * (hash(k) - 0.5)) * step
		-- High and low ones take turns.
		local share = if (d.index * n + i) % 2 == 0 then 0.55 + 0.45 * hash(k + 5) else 0.5 * hash(k + 5)
		local top = d.ground(x) + low + (high - low) * share
		-- How far out each side is at the foot.
		local l, r = H * (0.62 + 0.5 * hash(k + 11)), H * (0.62 + 0.5 * hash(k + 17))
		act(add(d, "rise", x - l / 2, top - H / 2, z, l, H, 0, body), "vent", 0, x, top)
		add(d, "slope", x + r / 2, top - H / 2, z, r, H, 0, lit)
		local down = 9 + 8 * hash(k + 23)
		add(d, "peak", x + r * 0.05, top - down - (H - down) / 2, z, r * 0.62, H - down, 0, body)
		if cap and snow then
			local wl, wr = cap * l / H, cap * r / H
			add(d, "rise", x - wl / 2, top - cap / 2, z, wl, cap, 0, shade or snow)
			add(d, "slope", x + wr / 2, top - cap / 2, z, wr, cap, 0, snow)
			-- Rock comes up through it.
			add(d, "peak", x - wl * 0.5, top - cap * 0.78, z, wl * 0.72, cap * 0.45, 0, body)
			add(d, "peak", x + wr * 0.1, top - cap * 0.72, z, wr * 0.62, cap * 0.57, 0, body)
			add(d, "peak", x + wr * 0.62, top - cap * 0.83, z, wr * 0.5, cap * 0.35, 0, lit)
		end
	end
end

---------------------------------------------------------------------------------------
-- What stands along the track, 100 studs at a time.

local TILES: { [string]: (Draw) -> () } = {}

-- The default world is kept calm on purpose, so the road, the ride and what kills you stand
-- out: a few big dark crystals far away, small groups below the road, and nothing near.
-- Their edges only light up when something happens (shared/Reactions).
TILES[""] = function(d: Draw)
	local r, p = d.random, d.pal
	hills(d, FAR - 6, 5, function(x)
		return 4 + 10 * rolling(x, 2.4)
	end, mix(p.far, p.skyLow, 0.35))
	-- Its tip is at x, top; it leans by `a`. `edge` is how much the lit edge shows at rest.
	local function crystal(x: number, top: number, z: number, w: number, a: number, body: Rgb, lit: Rgb, edge: number)
		local cos, sin = math.cos(a), math.sin(a)
		local tip, long = w * 0.95, 130
		local function piece(shape: Shape, u: number, v: number, pw: number, ph: number, color: Rgb): Piece
			return add(d, shape, x + u * cos + v * sin, top + u * sin - v * cos, z, pw, ph, a, color)
		end
		local glare = mix(lit, p.light, 0.7)
		piece("block", -w / 4, tip + long / 2, w / 2 + 0.2, long, body)
		piece("rise", -w / 4, tip / 2, w / 2, tip, body)
		act(piece("block", w / 4, tip + long / 2, w / 2, long, lit), "glass", 0, 0, 0, glare)
		act(piece("slope", w / 4, tip / 2, w / 2, tip, mix(lit, p.light, 0.05)), "glass", 0, 0, 0, glare)
		-- Down the slope from the tip, then down its side.
		local ex, ey = x + w / 2 * cos + tip * sin, top + w / 2 * sin - tip * cos
		act(glow(stroke(d, x, top, ex, ey, z, 0.35, p.light), edge), "edge", 0)
		act(glow(stroke(d, ex, ey, ex + 26 * sin, ey - 26 * cos, z, 0.3, p.light), edge * 0.4), "edge", 0)
	end
	along(d, 3, function(x: number)
		local w = r(15, 25)
		crystal(x, d.ground(x) + r(4, 34), FAR, w, r(-0.12, 0.12), mix(p.far, p.skyLow, 0.1), mix(p.far, p.skyLow, 0.95), 0.16)
	end)
	along(d, 1, function(x: number)
		local top = d.ground(x) + r(-20, -12)
		for _, c in { { -10, -10, 0.2 }, { 11, -7, -0.18 }, { 0, 0, 0.02 } } do
			crystal(x + c[1], top + c[2], MID, r(10, 14), c[3], mix(p.near, p.skyTop, 0.1), mix(p.near, p.far, 0.9), 0.26)
		end
	end)
end

-- Wooded hills in the mist, then trees with vines, moonlight on their crowns and a few
-- flowers.
TILES.nature = function(d: Draw)
	local r, p = d.random, d.pal
	-- Hills behind hills, with firs along the nearer ones.
	hills(d, FAR - 6, 3, function(x)
		return 27 + 15 * rolling(x, 1.3)
	end, mix(p.skyMid, p.skyLow, 0.9))
	local hill = mix(p.far, p.skyLow, 0.35)
	local function rise(x: number): number
		return 6 + 12 * rolling(x, 4.1)
	end
	along(d, 5, function(x: number)
		local h = r(20, 34)
		local foot = d.ground(x) + rise(x)
		add(d, "peak", x, foot + h * 0.35, FAR, h * 0.42, h, 0, hill)
	end)
	hills(d, FAR, 3, rise, hill)
	-- Moonlight falling between the trees.
	along(d, 1, function(x: number)
		local ray: Move = { kind = "breathe", size = 0.7, every = r(7, 11), phase = r(0, TAU) }
		for k = 1, 2 do
			glow(add(d, "block", x, d.ground(x) + 15, MID - 4, 15 - 6 * k, 170, -0.42, p.light, ray), 0.045)
		end
	end)
	local function tree(x: number, top: number, z: number, crown: number, body: Rgb, rim: Rgb, rich: boolean)
		local g = d.ground(x)
		local move: Move = { kind = "sway", size = 0.5, every = 7, phase = r(0, TAU) }
		local trunk = crown * r(0.13, 0.19)
		add(d, "block", x, (top + g + FLOOR) / 2, z, trunk, top - g - FLOOR, r(-0.03, 0.03), body)
		if not rich then
			cluster(d, z, { { x - crown * 0.42, top, crown * 0.8 }, { x + crown * 0.42, top - 1, crown * 0.75 }, { x, top + crown * 0.4, crown } }, body, rim, 0.6, move)
			return
		end
		-- Two limbs, each holding up leaves of its own.
		for side = -1, 1, 2 do
			local fork = top - crown * r(0.75, 1.05)
			stroke(d, x, fork, x + side * crown * 0.72, fork + crown * 0.55, z, trunk * 0.5, body)
			add(d, "disc", x + side * crown * 0.74, fork + crown * 0.6, z, crown * 0.42, crown * 0.42, 0, body, move)
		end
		for side = -1, 1, 2 do
			local vx = x + side * crown * r(0.55, 0.78)
			local len = r(9, 18)
			add(d, "block", vx, top - crown * 0.2 - len / 2, z, 0.32, len, 0, mix(p.near, p.far, 0.4), { kind = "sway", size = 0.8, every = 6, phase = move.phase })
		end
		cluster(d, z, {
			{ x - crown * 0.62, top - crown * 0.05, crown * 0.72 },
			{ x + crown * 0.6, top - crown * 0.02, crown * 0.76 },
			{ x - crown * 0.26, top + crown * 0.38, crown * 0.92 },
			{ x + crown * 0.28, top + crown * 0.44, crown * 0.92 },
		}, body, rim, 0.8, move, mix(body, rim, 0.38))
		for _ = 1, 2 do
			local a = r(0, TAU)
			glow(add(d, "disc", x + math.cos(a) * crown * 0.65, top + crown * 0.2 + math.sin(a) * crown * 0.4, z + 0.6, 0.9, 0.9, 0, p.detail, move), 0.6)
		end
	end
	along(d, 2, function(x: number)
		tree(x, d.ground(x) + r(12, 34), MID, r(16, 24), mix(p.near, p.far, 0.4), mix(p.near, p.far, 0.75), false)
	end)
	along(d, 2, function(x: number, i: number)
		if i == 1 or d.index % 3 ~= 0 then
			tree(x, d.ground(x) + r(10, 27), NEAR, r(14, 19), p.near, mix(p.near, p.light, 0.3), true)
		end
	end)
	-- Undergrowth round their feet: humps of bushes.
	along(d, 2, function(x: number, i: number)
		local y, s = d.ground(x) - r(22, 30), r(24, 34)
		local way = if i == 1 then -1 else 1
		cluster(d, NEAR + 1, { { x + way * s * 0.72, y - s * 0.75, s * 1.1 }, { x, y - s * 0.7, s * 1.4 } }, mix(p.near, p.skyTop, 0.25), mix(p.near, p.light, 0.3), 0.7, nil, mix(p.near, p.light, 0.05))
		-- Toadstools that glow a little.
		local mx, my = x - way * s * 0.12, y + 0.4
		for k = 0, 1 do
			local h = 3.4 - 1.2 * k
			local at = mx + 2.6 * k
			glow(add(d, "block", at, my + h / 2 - 0.6, NEAR + 1.6, 0.5, h, 0, mix(p.detail, p.light, 0.6)), 0.4)
			glow(add(d, "peak", at, my + h, NEAR + 1.6, 3 - 0.8 * k, 1.5, 0, p.detail), 0.85)
		end
	end)
end

-- Rocks fading into the blue, coral growing on the near ones, waving kelp, little shoals
-- and shafts of light from the surface.
TILES.water = function(d: Draw)
	local r, p = d.random, d.pal
	along(d, 1, function(x: number)
		local move: Move = { kind = "breathe", size = 0.6, every = r(8, 12), phase = r(0, TAU) }
		local lean, w = r(0.22, 0.32), r(16, 24)
		for k = 1, 3 do
			glow(add(d, "block", x + r(-3, 3), d.ground(x) + 35, FAR - 2, w * (1.1 - 0.3 * k), 260, lean, p.light, move), 0.035)
		end
	end)
	-- The sea floor going up and down in the distance.
	hills(d, FAR - 4, 3, function(x)
		return 6 + 17 * rolling(x, 2.2)
	end, mix(p.far, p.skyMid, 0.45))
	hills(d, FAR + 4, 3, function(x)
		return -12 + 13 * rolling(x, 5.4)
	end, mix(p.far, p.near, 0.2))
	if d.index % 3 == 0 then
		-- A whale going by, far off.
		local x, y = d.x0 + 50, d.ground(d.x0 + 50) + r(24, 38)
		local color = mix(p.far, p.light, 0.1)
		local swim: Move = { kind = "pass", size = 60, every = 46, phase = r(0, TAU) }
		for k = 0, 5 do
			-- Its back, thinner toward the tail.
			local size = 13 * (1 - (k / 6.4) ^ 1.7)
			add(d, "disc", x + 6 - 5 * k, y + 0.25 * (13 - size), FAR + 6, size, size, 0, color, swim)
		end
		add(d, "peak", x - 24.5, y + 5, FAR + 6, 3.4, 8, 0.9, color, swim)
		add(d, "peak", x - 24.5, y + 1.6, FAR + 6, 3.4, 7, 2.1, color, swim)
		add(d, "peak", x + 0.5, y - 6.5, FAR + 6, 3.2, 8, 2.5, color, swim)
		glow(add(d, "disc", x + 9, y + 0.8, FAR + 6.4, 0.9, 0.9, 0, p.light, swim), 0.6)
	elseif d.index % 3 == 1 then
		-- A jellyfish, breathing light.
		local x, y, s = d.x0 + 50 + r(-20, 20), d.ground(d.x0 + 50) + r(22, 46), r(4.5, 7)
		local bob: Move = { kind = "sway", size = 1.6, every = r(9, 13), phase = r(0, TAU) }
		halo(d, x, y, MID, s, s * 2.6, p.detail, 0.05, 3, { kind = "breathe", size = 0.6, every = 5, phase = 0 })
		glow(add(d, "disc", x, y, MID, s, s, 0, mix(p.detail, p.light, 0.3), bob), 0.4)
		glow(add(d, "disc", x, y + s * 0.12, MID, s * 0.6, s * 0.6, 0, mix(p.detail, p.light, 0.6), bob), 0.4)
		for t = -1, 1 do
			glow(add(d, "block", x + t * s * 0.27, y - s * (0.95 - 0.12 * math.abs(t)), MID, 0.3, s * 1.2, 0.05 * t, mix(p.detail, p.light, 0.3), { kind = "sway", size = 1.9, every = bob.every, phase = bob.phase - 0.7 - 0.2 * t }), 0.4)
		end
	end
	along(d, 2, function(x: number, i: number)
		local size = r(44, 66)
		local top = d.ground(x) + r(-27, -17)
		local rock = mix(p.near, p.skyLow, 0.5)
		-- Coral: a fan of fingers with round tips, rooted in the rock.
		local cx = x + size * r(-0.16, 0.16)
		local root = top - 2
		if i == 1 then
			for k = -2, 2 do
				local a = math.pi / 2 + k * 0.36 + r(-0.07, 0.07)
				local len = r(9, 13) - math.abs(k) * 1.2
				local tx, ty = cx + math.cos(a) * len, root + math.sin(a) * len
				glow(stroke(d, cx, root, tx, ty, MID, 1.1, mix(p.detail, p.skyMid, 0.55)), 1)
				glow(add(d, "disc", tx, ty, MID, 2, 2, 0, mix(p.detail, p.skyMid, 0.35)), 1)
			end
		else
			-- Or a bunch of pipes with an open end.
			local pipe = mix(mix(p.detail, { 235, 150, 90 }, 0.6), p.skyMid, 0.5)
			for k = -1, 2 do
				local len, w = r(6, 13), r(2, 2.8)
				glow(add(d, "block", cx + k * 2.9, root + len / 2, MID, w, len, 0, pipe), 1)
				glow(add(d, "disc", cx + k * 2.9, root + len, MID, w * 1.15, w * 1.15, 0, mix(pipe, p.detail, 0.3)), 1)
				glow(add(d, "disc", cx + k * 2.9, root + len + 0.2, MID, w * 0.6, w * 0.6, 0, p.skyMid), 1)
			end
		end
		-- A heap of boulders, smaller toward the edges.
		local way = if i == 1 then 1 else -1
		local s1, s2, s3 = size * 0.62, size * 0.46, size * 0.5
		cluster(d, MID, {
			{ x + way * size * 0.72, top - size * 0.3 - s2 / 2, s2 },
			{ x - way * size * 0.34, top - size * 0.16 - s3 / 2, s3 },
			{ x + way * size * 0.36, top - size * 0.1 - s2 / 2, s2 },
			{ x, top - s1 / 2, s1 },
		}, rock, mix(rock, p.light, 0.34), 0.9, nil, mix(rock, p.light, 0.09))
	end)
	along(d, 2, function(x: number)
		-- Ribbons of kelp from one root, each a slow S that thins to its tip. The wave runs
		-- up them, and the light catches the tops.
		for blade = 0, 1 do
			local n, phase, bend = 5, r(0, TAU), r(1.6, 2.6)
			local len = r(9.5, 12) - 2.4 * blade
			local root = x + blade * 3.6
			local ax, ay = root, d.ground(x) - 52
			for k = 1, n do
				local bx, by = root + blade * 0.7 * k + bend * math.sin(k * 0.95 + phase), ay + len
				local move: Move = { kind = "sway", size = 0.34 * k, every = 6, phase = phase - 0.35 * k }
				stroke(d, ax, ay, bx, by, NEAR, 3.4 - 0.5 * k, mix(p.near, p.skyLow, 0.5 - 0.1 * k), move)
				ax, ay = bx, by
			end
		end
	end)
	-- A few fish keeping together.
	local x, y = d.x0 + r(20, 80), d.ground(d.x0 + 50) + r(18, 36)
	for k = 1, 3 do
		local fx, fy, s = x + k * 5 + r(-1, 1), y + (if k == 2 then 3 else 0) + r(-1, 1), r(2.2, 3)
		local move: Move = { kind = "sway", size = 2.5, every = 9, phase = k * 0.5 }
		local color = mix(p.far, p.light, 0.35)
		add(d, "disc", fx, fy, MID, s, s, 0, color, move)
		add(d, "peak", fx + s * 0.55, fy, MID, s * 0.86, s * 0.7, -math.pi / 2, color, move)
		add(d, "peak", fx - s * 0.75, fy, MID, s * 0.9, s * 0.7, -math.pi / 2, color, move)
	end
end

-- A city at night: towers with lit windows and beacons, traffic in the air, and sights on
-- the roofs sweeping the sky.
TILES.laser = function(d: Draw)
	local r, p = d.random, d.pal
	-- The skyline at the very back, only shapes in the glow.
	along(d, 5, function(x: number)
		local w = r(14, 26)
		add(d, "block", x, d.ground(x) + r(20, 58) - 80, FAR - 8, w, 160, 0, mix(p.far, p.skyLow, 0.62))
	end)
	along(d, 4, function(x: number, i: number)
		local w, top = r(16, 28), d.ground(x) + r(4, 46)
		local color, lit = mix(p.far, p.skyLow, 0.18), mix(p.far, p.skyLow, 0.6)
		add(d, "block", x, top - 80, FAR, w, 160, 0, color)
		add(d, "block", x + w * 0.39, top - 80, FAR, w * 0.22, 160, 0, lit)
		if i % 4 == 0 then
			-- A step at the top and a mast with a beacon.
			add(d, "block", x + w * 0.1, top + 3, FAR, w * 0.5, 8, 0, color)
			add(d, "block", x + w * 0.1, top + 13, FAR, 0.8, 16, 0, color)
			glow(add(d, "disc", x + w * 0.1, top + 21, FAR + 0.3, 1.8, 1.8, 0, mix(p.detail, p.light, 0.5), { kind = "breathe", size = 1, every = 2.4, phase = r(0, TAU) }), 1)
		elseif i % 4 == 1 then
			-- A roof cut at a slant.
			add(d, "rise", x, top + w * 0.25, FAR, w, w * 0.5, 0, color)
		elseif i % 4 == 2 then
			add(d, "rise", x - w / 4, top + w * 0.5, FAR, w / 2, w, 0, color)
			add(d, "slope", x + w / 4, top + w * 0.5, FAR, w / 2, w, 0, lit)
		end
		-- Columns of light a long way off.
		for k = 0, 1 do
			glow(add(d, "block", x - w * (0.28 - 0.26 * k), top - 9 - 8 * k, FAR + 0.4, 1, r(7, 12), 0, p.detail), 0.3)
		end
	end)
	along(d, 1, function(x: number)
		-- Traffic between the towers: white coming, red going.
		local y = d.ground(x) + r(20, 34)
		for lane = 0, 1 do
			for k = 0, 1 do
				local pass: Move = { kind = "pass", size = if lane == 0 then 70 else -70, every = 8 + lane, phase = k * math.pi + r(0, 1) }
				local color = if lane == 0 then mix(p.detail, { 255, 220, 200 }, 0.55) else p.detail
				glow(add(d, "block", x, y - 4 * lane, MID - 8, 3.4, 0.5, 0, color, pass), 0.8)
			end
		end
	end)
	along(d, 3, function(x: number, i: number)
		local w, top = r(16, 24), d.ground(x) + r(0, 26)
		local body, lit = mix(p.far, p.near, 0.6), mix(p.far, p.skyLow, 0.25)
		add(d, "block", x, top - 60, MID, w, 120, 0, body)
		add(d, "block", x + w * 0.42, top - 60, MID, w * 0.16, 120, 0, lit)
		if i == 2 then
			add(d, "rise", x - w * 0.08, top + 2.5, MID, w * 0.84, 5, 0, body)
		else
			add(d, "block", x - w * 0.15, top + 1.6, MID, w * 0.3, 3.4, 0, body)
		end
		glow(add(d, "block", x, top, MID + 0.5, w, 0.35, 0, p.detail), 0.6)
		-- Rows of windows, some of them dark.
		for row = 1, 4 do
			local n = math.floor(r(1, 3.99))
			local from = math.floor(r(0, 4 - n + 0.99))
			local cell = w * 0.19
			local lamp = add(d, "block", x - w * 0.08 + (from + n / 2 - 2) * cell, top - 4.5 * row, MID + 0.5, n * cell - 0.8, 1.5, 0, mix(p.detail, { 255, 150, 110 }, 0.3))
			act(glow(lamp, 0.62 - 0.07 * row), "pane", row)
		end
	end)
	along(d, 2, function(x: number, i: number)
		local g = d.ground(x)
		local w, top = r(14, 20), g + r(-12, 10)
		add(d, "block", x, (top + g + FLOOR) / 2, NEAR, w, top - g - FLOOR, 0, p.near)
		add(d, "block", x + w * 0.4, (top + g + FLOOR) / 2, NEAR, w * 0.2, top - g - FLOOR, 0, mix(p.near, p.far, 0.7))
		glow(add(d, "block", x, top, NEAR + 0.5, w, 0.4, 0, p.detail), 0.9)
		for side = -1, 1, 2 do
			-- The light runs down the corners and fades.
			glow(add(d, "block", x + side * w / 2, top - 7, NEAR + 0.5, 0.25, 14, 0, p.detail), 0.5)
			glow(add(d, "block", x + side * w / 2, top - 20, NEAR + 0.5, 0.25, 12, 0, p.detail), 0.2)
		end
		for k = 1, 3 do
			local len = r(3, w * 0.5)
			act(glow(add(d, "block", x + r(-w * 0.2, w * 0.1), top - 3.8 * k - r(0, 1), NEAR + 0.5, len, 0.9, 0, mix(p.detail, { 255, 150, 110 }, 0.3)), 0.5), "pane", k)
		end
		if i == 1 or d.index % 2 == 0 then
			local swing: Move = { kind = "scan", size = r(0.35, 0.6), every = r(9, 14), phase = r(0, TAU) }
			-- One after the other they turn to you in a long flip chain.
			local turnsAt = 0.05 + 0.25 * (d.index % 3) + 0.12 * (i - 1)
			for _, beam in { { 4.2, 0.035 }, { 2.4, 0.055 }, { 1, 0.12 }, { 0.3, 0.6 } } do
				act(glow(add(d, "block", x, top + 60, NEAR + 0.7, beam[1], 120, 0, p.detail, swing), beam[2]), "beam", turnsAt, x, top)
			end
			halo(d, x, top + 0.4, NEAR + 1, 1.8, 6, p.detail, 0.1, 3)
			glow(add(d, "disc", x, top + 0.4, NEAR + 1, 1.8, 1.8, 0, p.detail), 0.9)
		end
	end)
end

-- Volcanoes in front of a jagged range: smoking ones far off, near ones with lava running
-- down them out of a glowing crater.
TILES.molten = function(d: Draw)
	local r, p = d.random, d.pal
	range(d, FAR, 3, 10, 40, 3.7, mix(p.far, p.skyMid, 0.1), mix(p.far, p.skyLow, 0.5))
	-- A cone with its top cut off, `mouth` wide there.
	local function volcano(x: number, top: number, z: number, w: number, h: number, mouth: number, body: Rgb, lit: Rgb)
		local side = (w - mouth) / 2
		act(add(d, "rise", x - mouth / 2 - side / 2, top - h / 2, z, side, h, 0, body), "vent", 0, x, top)
		add(d, "block", x, top - h / 2, z, mouth + 0.2, h, 0, body)
		add(d, "slope", x + mouth / 2 + side / 2, top - h / 2, z, side, h, 0, lit)
		-- Ribs down the bright side, and a lip that catches the glow.
		add(d, "slope", x + mouth / 2 + side * 0.22, top - h * 0.62, z, side * 0.3, h * 0.6, 0, mix(body, lit, 0.35))
		glow(add(d, "block", x, top, z + 1.2, mouth + 0.2, 1, 0, p.detail, { kind = "breathe", size = 0.35, every = 5, phase = x }), 0.95)
	end
	along(d, 1, function(x: number)
		local top = d.ground(x) + r(10, 24)
		local drift = r(0, TAU)
		for k = 6, 1, -1 do
			-- Smoke leaning away on the wind, wider and thinner as it climbs, lit from below.
			local s = 5 + 3.8 * k
			local sway: Move = { kind = "sway", size = 0.5 * k, every = 11, phase = drift - 0.5 * k }
			local y = top + 5.2 * k
			local sx = x + 1.1 * k * k
			local color = mix(mix(p.far, p.skyMid, 0.05 * k), p.detail, 0.22 * (1 - k / 6))
			add(d, "disc", sx, y, MID - 1, s, s, 0, color, sway)
			-- Puffs along the edge, so it billows.
			local side = if k % 2 == 0 then 1 else -1
			add(d, "disc", sx + side * s * 0.36, y + s * 0.2, MID - 1.1, s * 0.62, s * 0.62, 0, color, sway)
		end
		halo(d, x, top, MID - 0.5, 4, 26, p.detail, 0.05, 5, { kind = "breathe", size = 0.5, every = 5, phase = drift })
		volcano(x, top, MID, r(84, 104), 105, 9, mix(p.far, p.near, 0.6), mix(p.far, p.skyLow, 0.18))
	end)
	along(d, 2, function(x: number)
		local w, top = r(56, 84), d.ground(x) + r(-14, 8)
		local h = 78
		local mouth = 4
		local phase = r(0, TAU)
		halo(d, x, top, NEAR - 0.4, 3, 17, p.detail, 0.07, 4, { kind = "breathe", size = 0.4, every = 5, phase = phase })
		volcano(x, top, NEAR, w, h, mouth, mix(p.near, p.skyTop, 0.15), mix(p.near, p.far, 0.65))
		-- Lava wanders down from the mouth, staying inside the rock, wider and dimmer as it
		-- cools.
		local ax, ay = x, top
		local n, way = 7, if r(0, 1) < 0.5 then -1 else 1
		local swing = r(0, TAU)
		for k = 1, n do
			local by = ay - r(3.6, 6)
			local room = (top - by) / h * w / 2 * 0.5
			local bx = x + way * room * (0.45 + 0.55 * math.sin(swing + k * 0.8))
			local width = 2.6 - 0.12 * k
			local heat = 1 - (k - 1) / n
			-- Solid strokes: see-through ones would show a knot at every bend.
			stroke(d, ax, ay, bx, by, NEAR + 0.3, width * 1.6, mix(p.near, p.skyLow, 0.75))
			local color = mix(mix(p.near, p.skyLow, 0.6), p.detail, 0.15 + 0.85 * heat)
			act(glow(stroke(d, ax, ay, bx, by, NEAR + 0.8, width, color), 1), "lava", k, 0, 0, p.light)
			-- A round joint, so it bends like something thick and liquid.
			act(glow(add(d, "disc", bx, by, NEAR + 0.8, width, width, 0, color), 1), "lava", k, 0, 0, p.light)
			ax, ay = bx, by
		end
	end)
end

-- Goop hanging from far above and spiking up from below, with strings of it in between.
-- Something is watching.
TILES.goop = function(d: Draw)
	local r, p = d.random, d.pal
	local function spike(x: number, y: number, z: number, w: number, h: number, rot: number, body: Rgb, rim: Rgb)
		add(d, "peak", x + 0.7, y, z - 0.5, w + 0.8, h * 1.005, rot, rim)
		add(d, "peak", x, y, z, w, h, rot, body)
	end
	local back = mix(p.far, p.skyMid, 0.35)
	-- The cave going on behind it all.
	hills(d, FAR - 8, 4, function(x)
		return 10 + 16 * rolling(x, 0.6)
	end, mix(p.far, p.skyLow, 0.75))
	along(d, 2, function(x: number)
		-- Sacs that glow from inside, hanging on a thread.
		local y, s = d.ground(x) + r(20, 44), r(4, 7)
		local swing: Move = { kind = "sway", size = 1.1, every = r(7, 11), phase = r(0, TAU) }
		local pulse: Move = { kind = "breathe", size = 0.55, every = r(3, 5), phase = r(0, TAU) }
		add(d, "block", x, y + 30, MID, 0.5, 60, 0, back, swing)
		halo(d, x, y, MID, s, s * 3, p.track, 0.05, 4, pulse)
		add(d, "disc", x, y, MID, s, s, 0, mix(p.far, p.track, 0.35), swing)
		glow(add(d, "disc", x, y - s * 0.1, MID, s * 0.62, s * 0.62, 0, p.detail, swing), 0.4)
		glow(add(d, "disc", x + s * 0.17, y + s * 0.2, MID, s * 0.18, s * 0.18, 0, p.shard, swing), 0.8)
	end)
	along(d, 3, function(x: number)
		act(add(d, "peak", x, d.ground(x) + r(36, 62) + 100, FAR, r(20, 34), 200, math.pi, back), "recoil", 0.8)
	end)
	along(d, 3, function(x: number)
		add(d, "peak", x, d.ground(x) + r(-10, 16) - 50, FAR, r(34, 54), 100, r(-0.08, 0.08), back)
	end)
	local lastX: number?, lastTip = nil, 0
	along(d, 5, function(x: number, i: number)
		local tip = d.ground(x) + (if i % 2 == 0 then r(20, 30) else r(34, 46))
		local w, h = r(15, 26), 150
		if lastX then
			-- A string sagging from one to the next, well up where they are thick.
			local y0, y1 = lastTip + 14, tip + 14
			local sag = r(5, 9)
			local ax, ay = lastX, y0
			for k = 1, 5 do
				local u = k / 5
				local bx, by = lastX + (x - lastX) * u, y0 + (y1 - y0) * u - 4 * sag * u * (1 - u)
				act(stroke(d, ax, ay, bx, by, NEAR - 0.7, 0.35 + 0.5 * math.abs(u - 0.6), p.far), "recoil", 1)
				ax, ay = bx, by
			end
		end
		lastX, lastTip = x, tip
		local before = #d.pieces
		spike(x, tip + h / 2, NEAR, w, h, math.pi, p.near, p.far)
		if i % 2 == 1 then
			glow(add(d, "disc", x, tip, NEAR + 0.5, 1.3, 1.3, 0, p.light, { kind = "drip", size = 60, every = r(4, 7), phase = r(0, TAU) }), 0.9)
		end
		actSince(d, before, "recoil", 1)
	end)
	along(d, 4, function(x: number, i: number)
		local top = d.ground(x) + (if i % 2 == 0 then r(-20, -10) else r(-9, 4))
		local before = #d.pieces
		spike(x, top - 35, NEAR, r(16, 28), 70, r(-0.07, 0.07), p.near, p.far)
		actSince(d, before, "recoil", -1)
		-- They rise out of slow, fat swells.
		local s = r(34, 52)
		local sx, sy = x + r(4, 12), d.ground(x) - r(34, 40) - s / 2
		cluster(d, NEAR + 0.2, { { sx, sy, s } }, p.near, mix(p.far, p.light, 0.5), 0.8, nil, mix(p.near, p.far, 0.3))
		-- Wet: a shine on every other one, up where the light is.
		for k = 0, if i % 2 == 0 then 1 else -1 do
			local a0, a1 = 1.35 - 0.2 * k, 1.35 - 0.2 * (k + 1)
			local at = s * 0.42
			stroke(d, sx + math.cos(a0) * at, sy + math.sin(a0) * at, sx + math.cos(a1) * at, sy + math.sin(a1) * at, NEAR + 0.4, 1.1 - 0.2 * k, mix(p.far, p.light, 0.35))
		end
	end)
	-- A pair of eyes in the dark, now and then a third.
	local x = d.x0 + r(15, 85)
	local y = d.ground(x) + r(8, 20)
	local size, blink = r(2.2, 3.4), { kind = "blink" :: MoveKind, size = 0, every = r(4, 8), phase = r(0, TAU) }
	for k = 1, if d.index % 3 == 0 then 3 else 2 do
		local ex = x + (k - 1.5) * size * 1.7
		local ey = y + (if k == 3 then size * 0.9 else 0)
		glow(add(d, "disc", ex, ey, NEAR + 0.6, size * 1.7, size * 1.7, 0, p.detail, blink), 0.1)
		glow(add(d, "disc", ex, ey, NEAR + 0.6, size, size, 0, p.detail, blink), 0.75)
		add(d, "block", ex, ey, NEAR + 0.9, size * 0.24, size * 0.78, 0, p.skyTop, blink)
	end
	-- Smaller ones that only open during a long flip chain, one after the other.
	for k = 1, 5 do
		local ex = d.x0 + (k - 0.5 + r(-0.35, 0.35)) * 20
		local ey, s = d.ground(ex) + r(2, 36), r(1.8, 3.4)
		local at = 0.04 + 0.8 * r(0, 1)
		act(glow(add(d, "disc", ex, ey, NEAR + 1.2, s, s, 0, p.detail), 0), "peek", at)
		act(glow(add(d, "disc", ex, ey, NEAR + 1.4, s * 0.42, s * 0.42, 0, p.skyTop), 0), "peek", at, 1, s * 0.24)
	end
end

-- A village on a hill a long way off: a church and a row of houses with their lights on.
local function village(d: Draw, x: number, z: number)
	local r, p = d.random, d.pal
	local top = d.ground(x) + r(5, 9)
	local ground, wall = mix(p.near, p.far, 0.12), mix(p.near, p.skyTop, 0.6)
	local roof, lamp: Rgb = mix(p.far, p.crest, 0.3), { 255, 196, 110 }
	-- Their light in the rain, behind them.
	halo(d, x, top + 2, z - 1, 18, 62, lamp, 0.024, 4)
	-- The hill, falling away far below on both sides.
	add(d, "rise", x - 65, top - 32, z, 110, 60, 0, ground)
	add(d, "block", x, top - 57, z, 20.2, 110, 0, ground)
	add(d, "slope", x + 65, top - 32, z, 110, 60, 0, ground)
	local function window(wx: number, wy: number, w: number, h: number)
		local flicker: Move = { kind = "breathe", size = 0.3, every = r(3, 7), phase = r(0, TAU) }
		glow(add(d, "block", wx, wy, z + 0.4, w, h, 0, lamp, flicker), 0.9)
	end
	-- A house on the hill, `tall` up to its roof.
	local function house(at: number, w: number, tall: number, side: number)
		-- The hill drops away from the middle.
		local foot = top - 2 - math.max(0, math.abs(at) - 10) * 0.545
		local hx = x + at
		add(d, "block", hx, foot + tall / 2 - 1.4, z, w, tall + 2.8, 0, wall)
		add(d, "peak", hx, foot + tall + w * 0.32, z, w + 1.6, w * 0.64, 0, roof)
		window(hx + side * w * 0.2, foot + tall * 0.58, 1.3, 1.6)
	end
	house(-24, 6.4, r(5, 7), 1)
	house(-15.5, 5.4, r(6, 9), -1)
	house(-7, 7, r(4.5, 6), -1)
	house(8.5, 6, r(5, 7.5), 1)
	house(16.5, 7.2, r(4.5, 6.5), -1)
	house(26, 5.6, r(5, 8), 1)
	-- The church stands over them.
	add(d, "block", x + 0.8, top + 5, z, 4.8, 14, 0, wall)
	add(d, "peak", x + 0.8, top + 17, z, 6.2, 10, 0, roof)
	window(x + 0.8, top + 8.6, 1.3, 2.4)
end

TILES.thunder = function(d: Draw)
	local r, p = d.random, d.pal
	local storm = mix(p.near, p.skyTop, 0.5) -- what the clouds darken to
	local snow = mix(p.far, p.crest, 0.36)
	range(d, FAR, 2, 14, 42, 2.9, mix(p.far, p.skyMid, 0.2), mix(p.far, p.skyLow, 0.75), 12, snow, mix(p.far, p.crest, 0.16))
	-- Every other stretch has a village, with fewer mountains in its way.
	local lived = d.index % 2 == 0
	range(d, MID, if lived then 1 else 2, -14, if lived then 2 else 10, 7.3, mix(p.near, p.skyTop, 0.15), mix(p.near, p.far, 0.75))
	hills(d, NEAR, 3, function(x)
		return -34 + 7 * rolling(x, 3.3)
	end, mix(p.near, p.skyTop, 0.45))
	if lived then
		village(d, d.x0 + 50 + r(-12, 12), MID + 5)
	end
	along(d, 2, function(x: number)
		-- A thinner bank further off.
		local y, size = d.ground(x) + r(50, 64), r(17, 25)
		local color = mix(p.far, p.skyMid, 0.45)
		for k = -1, 1 do
			local puff = add(d, "disc", x + k * size * 0.8, y - math.abs(k) * 2, FAR + 2, size * (1.3 - 0.3 * math.abs(k)), size * (1.3 - 0.3 * math.abs(k)), 0, color)
			act(puff, "cloud", 0, 0, 0, storm)
		end
	end)
	along(d, 2, function(x: number, i: number)
		local y = d.ground(x) + r(35, 45)
		local size = r(14, 20)
		local drift: Move = { kind = "sway", size = 3, every = 24, phase = r(0, TAU) }
		if i == 1 then
			-- One bolt a tile, seconds apart, thin and gone at once.
			local strike: Move = { kind = "strike", size = 1, every = r(5.5, 9), phase = r(0, TAU) }
			halo(d, x, y - 2, NEAR - 0.6, size, size * 3.4, p.detail, 0.06, 4, strike)
			local ax, ay = x, y - size * 0.3
			for k = 1, 6 do
				local bx, by = ax + (if k % 2 == 0 then r(1, 5) else r(-7, -3)), ay - r(7, 11)
				glow(stroke(d, ax, ay, bx, by, NEAR + 0.3, 0.75 - 0.08 * k, p.light, strike), 0.9)
				if k == 3 then
					glow(stroke(d, ax, ay, ax + r(4, 7), ay - r(8, 12), NEAR + 0.3, 0.3, p.light, strike), 0.7)
				end
				ax, ay = bx, by
			end
		end
		local puffs: { { number } } = {}
		for k = -2, 2 do
			local s = size * (1.3 - 0.27 * math.abs(k)) * r(0.92, 1.1)
			-- Level underneath, heaped on top.
			table.insert(puffs, { x + k * size * 0.66, y - size * 0.6 + s / 2, s })
		end
		local before = #d.pieces
		cluster(d, NEAR + 1, puffs, mix(p.far, p.near, 0.4), mix(p.far, p.crest, 0.3), 0.8, drift, mix(p.far, p.skyLow, 0.35))
		actSince(d, before, "cloud", 0, 0, 0, storm)
	end)
end

-- Everything on a grid of 3-stud pixels.
local PIXEL = 3
local function snap(v: number): number
	return math.floor(v / PIXEL + 0.5) * PIXEL
end
-- Our own little critter: a space snail seen from the side, one big eye up on a stalk.
-- X body, S shell, W the swirl on it, O the eye.
local CRITTER = {
	".........XXX",
	".........XOX",
	"...SSS...XXX",
	".SSSSSSS..X.",
	".SSWWWSS..X.",
	"SSSWSWSSS.X.",
	"SSSSSWSSSXX.",
	".SSSSSSSXXX.",
	"XXXXXXXXXX..",
}

-- Stepped hills with lit ledges and square clouds.
TILES.arcade = function(d: Draw)
	local r, p = d.random, d.pal
	local function hill(x: number, top: number, steps: number, wide: number, z: number, px: number, color: Rgb, edge: number)
		local before = 0
		for k = 1, steps do
			local w = px * (2 + (k - 1) * wide)
			local y = snap(top) - (k - 1) * px * 2
			local h = if k == steps then 80 else px * 2
			add(d, "block", snap(x), y - h / 2, z, w, h, 0, color)
			if k == 1 then
				glow(add(d, "block", snap(x), y - 0.4, z + 0.5, w, 0.8, 0, p.detail), edge)
			elseif k <= 4 then
				-- The ledge to the right, dimmer the further down.
				local ledge = (w - before) / 2
				glow(add(d, "block", snap(x) + before / 2 + ledge / 2, y - 0.4, z + 0.5, ledge, 0.8, 0, p.detail), edge * (1 - 0.22 * (k - 1)))
			end
			before = w
		end
	end
	along(d, 2, function(x: number)
		hill(x, d.ground(x) + r(12, 34), 7, 4, FAR, 4, mix(p.far, p.skyLow, 0.2), 0.35)
	end)
	along(d, 1, function(x: number)
		hill(x, d.ground(x) + r(-6, 8), 6, 3, MID, 3.5, mix(p.far, p.near, 0.6), 0.4)
	end)
	along(d, 2, function(x: number)
		local top = d.ground(x) + r(-24, -10)
		hill(x, top, 4, 3, NEAR, 3, p.near, 0.5)
		-- Palm trees on the steps, as square as everything else.
		local leaf, stem = mix(p.track, p.near, 0.35), mix(p.far, p.detail, 0.45)
		for side = -1, 1, 2 do
			local tx, ty = snap(x) + side * PIXEL * 4, snap(top) - PIXEL * 4 + 1.5
			add(d, "block", tx, ty + 4.5, NEAR + 0.4, 1.5, 9, 0, stem)
			add(d, "block", tx, ty + 9.7, NEAR + 0.5, 7.5, 1.5, 0, leaf)
			add(d, "block", tx, ty + 11.2, NEAR + 0.5, 4.5, 1.5, 0, leaf)
			for tip = -1, 1, 2 do
				add(d, "block", tx + tip * 4.5, ty + 8.2, NEAR + 0.5, 1.5, 3, 0, leaf)
			end
		end
		-- Somebody's home: a few lit windows.
		for k = 1, 3 do
			glow(add(d, "block", snap(x) + PIXEL * (k - 2) * 2, snap(top) - PIXEL * (4 + 2 * (k % 2)), NEAR + 0.6, 1.6, 1.6, 0, mix(p.light, p.detail, 0.3), if k == 2 then { kind = "blink", size = 0, every = r(3, 7), phase = r(0, TAU) } else nil), 0.7)
		end
	end)
	if d.index % 2 == 1 then
		for k = 1, 2 do
			local x, y = snap(d.x0 + r(10, 40) + (k - 1) * 50), snap(d.ground(d.x0 + 50) + r(46, 60))
			local drift: Move = { kind = "march", size = 3, every = 3, phase = r(0, 6) }
			add(d, "block", x, y, MID, PIXEL * 7, PIXEL, 0, p.far, drift)
			add(d, "block", x + PIXEL * 0.5, y + PIXEL, MID, PIXEL * 4, PIXEL, 0, p.far, drift)
			glow(add(d, "block", x + PIXEL * 0.5, y + PIXEL * 1.5, MID + 0.3, PIXEL * 4, 0.5, 0, p.detail, drift), 0.35)
		end
	end
	-- All of it glitches when you phase.
	actSince(d, 0, "pixel", 0)
end

-- Nebula clouds, stars, drifting rocks and cratered moons to ride past.
TILES.cosmos = function(d: Draw)
	local r, p = d.random, d.pal
	along(d, 2, function(x: number, i: number)
		-- Soft blots of colour, drifting into each other.
		local y, size = d.ground(x) + r(5, 50), r(60, 95)
		local tint = if i == 1 then p.track else p.spike
		halo(d, x, y, FAR - 2, size * 0.1, size, tint, 0.024, 7)
		halo(d, x + size * r(0.3, 0.45), y + size * r(-0.2, 0.2), FAR - 2, size * 0.05, size * 0.7, tint, 0.024, 5)
	end)
	along(d, 10, function(x: number, i: number)
		local s = r(0.3, 0.9)
		local twinkle: Move? = if i % 3 == 0 then { kind = "breathe", size = 0.8, every = r(2.5, 5), phase = r(0, TAU) } else nil
		glow(add(d, "disc", x, d.ground(x) + r(-40, 72), FAR - 1, s, s, 0, p.detail, twinkle), r(0.35, 0.9))
	end)
	-- One bright star with a cross of light.
	local sx, sy = d.x0 + r(0, 100), d.ground(d.x0 + 50) + r(15, 60)
	for k = 0, 1 do
		glow(add(d, "block", sx, sy, FAR - 1, 5, 0.25, k * math.pi / 2, p.detail, { kind = "breathe", size = 0.7, every = 4, phase = d.index }), 0.6)
	end
	local function moon(x: number, top: number, z: number, size: number, body: Rgb, rim: Rgb, pit: Rgb)
		-- Air round it, then lit from the upper right: a bright limb, a softer band inside
		-- it, then the dark.
		for k = 3, 1, -1 do
			glow(add(d, "disc", x, top - size / 2, z - 0.4, size + 5 * k, size + 5 * k, 0, p.track), 0.05)
		end
		for k = 0, 2 do
			local s = size * (1 - 0.035 * k)
			add(d, "disc", x - size * 0.014 * k, top - size / 2 - size * 0.017 * k, z, s, s, 0, mix(rim, body, k / 2))
		end
		for k = -2, 2 do
			local a = math.pi / 2 + k * 0.3 + r(-0.08, 0.08)
			local s = r(4, 11) * size / 90
			local reach = size * r(0.34, 0.41)
			local cx, cy = x + math.cos(a) * reach, top - size / 2 + math.sin(a) * reach
			-- A dark pit with light on its far lip.
			add(d, "disc", cx - 0.35, cy - 0.5, z + 0.3, s, s, 0, rim)
			add(d, "disc", cx, cy, z + 0.3, s, s, 0, pit)
		end
	end
	if d.index % 2 == 0 then
		along(d, 1, function(x: number)
			moon(x, d.ground(x) + r(-20, -2), MID, r(110, 150), mix(p.far, p.skyLow, 0.3), mix(p.far, p.detail, 0.5), mix(p.near, p.far, 0.75))
		end)
	else
		along(d, 1, function(x: number)
			moon(x, d.ground(x) + r(-30, -16), NEAR, r(70, 110), mix(p.near, p.far, 0.35), mix(p.far, p.track, 0.45), mix(p.near, p.skyTop, 0.2))
		end)
	end
	along(d, 2, function(x: number)
		-- A lump of rock with a dent in it, hanging there.
		local y, s = d.ground(x) + r(16, 42), r(3.5, 7)
		local z = if r(0, 1) < 0.5 then MID else NEAR
		local a = r(0, TAU)
		local ox, oy = math.cos(a) * s * 0.36, math.sin(a) * s * 0.36
		local bob: Move = { kind = "sway", size = 0.8, every = r(9, 14), phase = a }
		cluster(d, z, { { x, y, s }, { x + ox, y + oy, s * 0.72 }, { x - ox, y - oy, s * 0.6 } }, p.far, mix(p.far, p.detail, 0.3), 0.3, bob)
		add(d, "disc", x + ox * 0.5, y + oy * 0.5, z + 0.1, s * 0.3, s * 0.3, 0, mix(p.far, p.near, 0.6), bob)
	end)
end

-- A village in a snowy valley: mountains and rows of firs far off, cottages with the fire
-- on, and tall firs hung with lights in front.
TILES.christmas = function(d: Draw)
	local r, p = d.random, d.pal
	local snow = mix(p.far, p.light, 0.42)
	-- A fir: tiers of branches, each with snow on its shoulders.
	local function fir(x: number, top: number, z: number, size: number, tiers: number, body: Rgb, cap: Rgb)
		local late = r(0, 1) -- some shed their snow a moment later
		-- From the bottom up, so each tier lies over the one below.
		for k = tiers, 1, -1 do
			local w, h = size * (0.42 + 0.29 * k), size * (0.62 + 0.13 * k)
			local y = top - size * 0.42 * (k - 1)
			act(add(d, "peak", x, y - h / 2, z, w, h, 0, cap), "cap", late, 0, 0, body)
			add(d, "peak", x, y - h * 0.63, z, w * 0.96, h * 0.74, 0, body)
			if z == NEAR and k < tiers then
				-- A lump that falls off in a crash, out of sight until then.
				local s = size * (0.09 + 0.03 * k)
				local side = if k % 2 == 0 then -1 else 1
				act(glow(add(d, "disc", x + side * w * 0.3, y - h * 0.62, z + 0.6, s, s, 0, cap), 0), "clump", late)
			end
		end
	end
	range(d, FAR - 6, 2, 22, 50, 1.9, mix(p.far, p.skyMid, 0.35), mix(p.far, p.light, 0.12), 20, mix(p.far, p.light, 0.5), mix(p.far, p.light, 0.24))
	along(d, 6, function(x: number)
		local top, h = d.ground(x) + r(-12, 8), r(24, 36)
		add(d, "peak", x, top - h / 2, FAR, h * 0.5, h, 0, mix(p.far, p.near, 0.6))
	end)
	-- Snowy hills, with a cottage on every other tile.
	local home = d.index % 2 == 0
	along(d, 2, function(x: number, i: number)
		local size = r(120, 160)
		local top = d.ground(x) + r(-24, -12)
		cluster(d, MID - 2, { { x, top - size / 2, size } }, mix(p.far, p.light, 0.1), snow, 1)
		if home and i == 1 then
			local w, h = r(15, 18), r(9, 11)
			local wall, dark = mix(p.near, { 96, 58, 44 }, 0.55), mix(p.near, p.skyTop, 0.4)
			local y = top - 1.5
			-- Smoke from the chimney, leaning on the wind.
			local drift = r(0, TAU)
			for k = 3, 1, -1 do
				local s = 1.6 + 1.5 * k
				glow(add(d, "disc", x + w * 0.27 - 0.7 * k * k, y + h + 8 + 3.6 * k, MID, s, s, 0, snow, { kind = "sway", size = 0.4 * k, every = 9, phase = drift - 0.6 * k }), 0.4 - 0.09 * k)
			end
			add(d, "block", x + w * 0.27, y + h + 4.5, MID, 2.4, 7, 0, dark)
			add(d, "block", x + w * 0.27, y + h + 8.2, MID, 3, 1, 0, snow)
			local before = #d.pieces
			halo(d, x, y + h * 0.4, MID, 6, w * 1.7, p.detail, 0.04, 3)
			actSince(d, before, "hearth", 0)
			add(d, "block", x, y + h / 2 - 2, MID, w, h + 4, 0, wall)
			add(d, "peak", x, y + h + 4, MID, w * 1.32, 9.4, 0, snow)
			add(d, "peak", x, y + h + 2.3, MID, w * 1.02, 6.6, 0, wall)
			local fire: Move = { kind = "breathe", size = 0.25, every = 3.4, phase = drift }
			for side = -1, 1, 2 do
				glow(add(d, "block", x + side * w * 0.28, y + h * 0.5, MID, 3.2, 3.8, 0, p.detail, fire), 0.85)
				act(d.pieces[#d.pieces], "hearth", 0)
				add(d, "block", x + side * w * 0.28, y + h * 0.5, MID, 0.35, 3.8, 0, dark)
			end
			act(glow(add(d, "disc", x, y + h + 2.2, MID, 2.2, 2.2, 0, p.detail, fire), 0.7), "hearth", 0)
			add(d, "block", x, y + 2.6, MID, 2.8, 5.6, 0, dark)
		else
			fir(x + size * 0.12, top + r(12, 18), MID, r(14, 18), 3, mix(p.near, p.far, 0.35), snow)
		end
	end)
	along(d, 2, function(x: number, i: number)
		local g = d.ground(x)
		local top, size = g + r(2, 20), r(15, 20)
		local tiers = 4
		add(d, "block", x, top - size * 2.6, NEAR, size * 0.16, size * 1.6, 0, mix(p.near, p.skyTop, 0.5))
		-- It stands in a drift of its own.
		local drift = r(95, 125)
		cluster(d, NEAR, { { x + r(-8, 8), top - size * 2.55 - drift / 2, drift } }, mix(p.far, p.skyMid, 0.3), snow, 0.6)
		fir(x, top, NEAR, size, tiers, p.near, mix(snow, p.light, 0.25))
		if i == 1 then
			-- The one with the lights: a string round every tier and a star on top.
			local bulbs: { Rgb } = { { 235, 70, 62 }, p.detail, { 80, 205, 120 }, { 100, 165, 245 } }
			for k = 1, 3 do
				local y, half = top - size * (0.42 * (k - 1) + 0.56), size * (0.15 + 0.1 * k)
				for n = 0, 2 do
					local u = n - 1
					local twinkle: Move = { kind = "breathe", size = 0.75, every = r(2.2, 4), phase = r(0, TAU) }
					glow(add(d, "disc", x + u * half, y + 1.4 * math.abs(u) - 0.5, NEAR + 0.5, 1.15, 1.15, 0, bulbs[(k + n) % 4 + 1], twinkle), 0.85)
					act(d.pieces[#d.pieces], "bulb", 3 * k + n)
				end
			end
			halo(d, x, top + 0.8, NEAR + 0.5, 2, 9, p.detail, 0.08, 3)
			for k = 0, 1 do
				glow(add(d, "block", x, top + 0.8, NEAR + 1, 5, 0.7, math.pi / 4 + k * math.pi / 2, p.detail), 0.9)
				glow(add(d, "block", x, top + 0.8, NEAR + 1, 6.4, 0.7, k * math.pi / 2, p.detail), 0.9)
			end
		elseif d.index % 5 == 3 then
			-- Not everything in these woods has been good this year.
			for side = -1, 1, 2 do
				glow(add(d, "disc", x + size * 0.95 + side * 0.9, g - 9, NEAR, 0.75, 0.75, 0, { 235, 40, 40 }, { kind = "blink", size = 0, every = 4.3, phase = d.index }), 0.8)
			end
		end
	end)
	-- More of them, that only open while you phase.
	along(d, 3, function(x: number)
		local y, s, at = d.ground(x) + r(-12, 8), r(0.9, 1.5), r(0, 1)
		for side = -1, 1, 2 do
			act(glow(add(d, "disc", x + side * s * 1.1, y, NEAR + 1.4, s, s, 0, { 235, 40, 40 }), 0), "eyes", at)
		end
	end)
end

---------------------------------------------------------------------------------------
-- One big thing in the sky, placed about the middle of the view and moving with it.

local SKIES: { [string]: (Draw) -> () } = {}
local SKY_SCALE = Reactions.SKY_SCALE

-- A round light in the sky with a soft glow about it.
local function orb(d: Draw, x: number, y: number, size: number, color: Rgb, opacity: number)
	halo(d, x, y, SKY, size, size * 2.3, color, 0.024, 9)
	glow(add(d, "disc", x, y, SKY, size, size, 0, color), opacity)
end

-- Fixed stars, scattered over the upper part of the view.
local function stars(d: Draw, n: number, color: Rgb)
	for k = 1, n do
		local s = d.random(0.25, 0.6)
		local twinkle: Move? = if k % 3 == 0 then { kind = "breathe", size = 0.8, every = d.random(3, 6), phase = d.random(0, TAU) } else nil
		glow(add(d, "disc", ((k - 0.5) / n * 2 - 1) * 105 + d.random(-4, 4), d.random(8, 52), SKY, s, s, 0, color, twinkle), d.random(0.25, 0.7))
	end
end

SKIES[""] = function(d: Draw)
	-- An eclipse: a black disc with the light spilling round its lower left edge.
	local p = d.pal
	local cx, cy = Reactions.ECLIPSE[1], Reactions.ECLIPSE[2]
	stars(d, 18, p.light)
	halo(d, cx, cy, SKY, 27, 86, p.light, 0.023, 13)
	add(d, "disc", cx, cy, SKY, 27, 27, 0, p.skyTop)
	for k = 0, 24 do
		-- Thickest in the middle of the arc, down to nothing at its ends. The rest of the
		-- way round only shows when it flares up.
		local a0, a1 = math.rad(125 + 14.4 * k), math.rad(125 + 14.4 * (k + 1))
		local seen = k < 14
		local thick = if seen then 0.2 + 1.1 * math.sin((k + 0.5) / 14 * math.pi) else 0.4
		local at = 13.6 - thick / 2
		local rim = stroke(d, cx + math.cos(a0) * at, cy + math.sin(a0) * at, cx + math.cos(a1) * at, cy + math.sin(a1) * at, SKY, thick, mix(p.light, p.outline, 0.35))
		act(glow(rim, if seen then 1 else 0), "corona", a0, cx, cy)
	end
end

SKIES.nature = function(d: Draw)
	local p = d.pal
	stars(d, 14, p.light)
	orb(d, 44, 26, 19, p.light, 0.75)
	for _, c in { { 41, 29, 4 }, { 48, 24, 5.5 }, { 43, 20, 2.6 }, { 47, 31, 2 } } do
		glow(add(d, "disc", c[1], c[2], SKY, c[3], c[3], 0, p.skyMid), 0.22)
	end
end

SKIES.water = function(d: Draw)
	-- The sun through the surface: no edge to it, and ripples of light lying across.
	local p = d.pal
	halo(d, 24, 52, SKY, 8, 100, p.light, 0.022, 24)
	for k = 1, 12 do
		local y = 53 - 1.5 * k
		local w = 44 - 3 * k + d.random(-5, 5)
		local move: Move = { kind = "sway", size = d.random(1.5, 4), every = d.random(5, 9), phase = d.random(0, TAU) }
		glow(add(d, "block", 24 + d.random(-7, 7), y, SKY, w, 0.55, 0, p.light, move), 0.32 * (1 - k / 14))
	end
end

SKIES.laser = function(d: Draw)
	-- A sight, locked on to wherever you go.
	local p = d.pal
	local cx, cy = Reactions.SIGHT[1], Reactions.SIGHT[2]
	halo(d, cx, cy, SKY, 6, 46, p.light, 0.03, 5)
	for k = 1, 16 do
		-- A few stars that make it through the glow of the city.
		local s = d.random(0.3, 0.6)
		glow(add(d, "disc", ((k - 0.5) / 16 * 2 - 1) * 105, d.random(22, 52), SKY, s, s, 0, mix(p.light, { 255, 200, 190 }, 0.5)), d.random(0.2, 0.6))
	end
	local before = #d.pieces
	for ring = 1, 2 do
		local size = if ring == 1 then 14 else 9
		local n = if ring == 1 then 20 else 10
		for k = 1, n do
			local a = k / n * TAU
			local b = a + TAU / n * (if ring == 1 then 1 else 0.6)
			glow(stroke(d, cx + math.cos(a) * size, cy + math.sin(a) * size, cx + math.cos(b) * size, cy + math.sin(b) * size, SKY, 0.45, p.light), if ring == 1 then 0.6 else 0.35)
		end
	end
	for k = 0, 3 do
		local a = k / 4 * TAU
		glow(stroke(d, cx + math.cos(a) * 11, cy + math.sin(a) * 11, cx + math.cos(a) * 20, cy + math.sin(a) * 20, SKY, 0.45, p.light), 0.6)
	end
	glow(add(d, "disc", cx, cy, SKY, 2, 2, 0, p.light, { kind = "breathe", size = 0.7, every = 2.5, phase = 0 }), 0.9)
	actSince(d, before, "sight", 0, cx, cy)
end

SKIES.molten = function(d: Draw)
	local p = d.pal
	orb(d, 32, 10, 44, p.light, 0.55)
	-- Hotter toward the middle.
	halo(d, 32, 10, SKY, 8, 40, p.detail, 0.035, 5)
end

SKIES.goop = function(d: Draw)
	-- A huge slit eye, half asleep.
	local p = d.pal
	local blink: Move = { kind = "blink", size = 0, every = 11, phase = 0 }
	orb(d, 42, 18, 24, p.light, 0.6)
	actSince(d, 0, "orb", 0, 42, 18)
	local before = #d.pieces
	halo(d, 42, 18, SKY, 6, 19, p.track, 0.13, 5, blink)
	for k = 0, 15 do
		-- Fibres in the iris.
		local a = (k + 0.5 * d.random(0, 1)) / 16 * TAU
		local from, to = 4.6, d.random(7, 9.4)
		glow(stroke(d, 42 + math.cos(a) * from, 18 + math.sin(a) * from, 42 + math.cos(a) * to, 18 + math.sin(a) * to, SKY, 0.4, p.detail, blink), 0.35)
	end
	add(d, "block", 42, 18, SKY, 2.4, 11, 0, p.skyTop, blink)
	add(d, "peak", 42, 25.5, SKY, 2.4, 4, 0, p.skyTop, blink)
	add(d, "peak", 42, 10.5, SKY, 2.4, 4, math.pi, p.skyTop, blink)
	glow(add(d, "disc", 46, 23, SKY, 2.2, 2.2, 0, p.detail, blink), 0.5)
	actSince(d, before, "pupil", 0, 42, 18)
end

SKIES.thunder = function(d: Draw)
	-- The moon behind the storm, as a pale smudge.
	halo(d, 36, 22, SKY, 6, 70, d.pal.detail, 0.02, 12)
end

SKIES.arcade = function(d: Draw)
	-- A pixel sun in slices that get further apart toward the bottom, among square stars.
	local p = d.pal
	halo(d, 40, 14, SKY, 38, 80, p.detail, 0.024, 7)
	for k = 1, 14 do
		local s = if k % 4 == 0 then 1.1 else 0.6
		glow(add(d, "block", snap(((k - 0.5) / 14 * 2 - 1) * 105), snap(d.random(12, 52)), SKY, s, s, 0, p.detail, if k % 2 == 0 then { kind = "blink", size = 0, every = d.random(2, 5), phase = d.random(0, TAU) } else nil), 0.7)
	end
	local r = 19
	for k = 0, 9 do
		local y = r - (k + 0.5) * 3.8
		local w = snap(2 * math.sqrt(math.max(0, r * r - y * y)))
		local h = 3.8 - 0.26 * k
		act(glow(add(d, "block", 40, 14 + y, SKY, w, h, 0, mix(p.light, p.detail, k / 9)), 0.8), "sun", k)
	end
	-- The space snail creeps along with you.
	local size = 1.25
	local sx, sy = Reactions.SNAIL[1], Reactions.SNAIL[2]
	local march: Move = { kind = "march", size = 4, every = 0.6, phase = 0 }
	local colors: { [string]: Rgb } = { X = p.detail, S = mix(p.detail, p.far, 0.55), W = p.detail, O = p.light }
	for row, text in CRITTER do
		-- One block per run of pixels of the same colour.
		local from = 1
		for c = 2, #text + 1 do
			local key = string.sub(text, from, from)
			if string.sub(text, c, c) ~= key then
				local color = colors[key]
				if color then
					local x = sx + ((from + c - 1) / 2 - #text / 2 - 0.5) * size
					local pixel = add(d, "block", x, sy + (#CRITTER / 2 + 0.5 - row) * size, SKY, (c - from) * size, size * 1.04, 0, color, march)
					act(glow(pixel, if key == "O" then 0.9 else 0.6), "snail", if key == "S" or key == "W" then 1 else 0, sx, sy)
				end
				from = c
			end
		end
	end
end

SKIES.cosmos = function(d: Draw)
	-- A banded planet with a ring: the back half behind it, the front half across it. A
	-- little moon keeps it company.
	local p = d.pal
	local size, tilt = 24, 0.3
	local cx, cy = Reactions.PLANET[1], Reactions.PLANET[2]
	halo(d, cx, cy, SKY, size, size * 2.3, p.light, 0.022, 9)
	local function ring(from: number)
		local n = 14
		for k = 0, n - 1 do
			local a, b = from + k / n * math.pi, from + (k + 1) / n * math.pi
			local function at(t: number): (number, number)
				local x, y = math.cos(t) * size * 0.95, math.sin(t) * size * 0.2
				return cx + x * math.cos(tilt) - y * math.sin(tilt), cy + x * math.sin(tilt) + y * math.cos(tilt)
			end
			local ax, ay = at(a)
			local bx, by = at(b)
			act(glow(stroke(d, ax, ay, bx, by, SKY, 1, mix(p.detail, p.skyMid, 0.35)), 1), "ring", (a + b) / 2, cx, cy)
		end
	end
	-- A thinner ring inside the wide one.
	local function inner(from: number)
		local n = 14
		for k = 0, n - 1 do
			local function at(t: number): (number, number)
				local x, y = math.cos(t) * size * 0.8, math.sin(t) * size * 0.165
				return cx + x * math.cos(tilt) - y * math.sin(tilt), cy + x * math.sin(tilt) + y * math.cos(tilt)
			end
			local a, b = from + k / n * math.pi, from + (k + 1) / n * math.pi
			local ax, ay = at(a)
			local bx, by = at(b)
			act(glow(stroke(d, ax, ay, bx, by, SKY, 0.45, mix(p.light, p.skyMid, 0.35)), 0.8), "ring", (a + b) / 2, cx, cy)
		end
	end
	ring(0)
	inner(0)
	glow(add(d, "disc", cx, cy, SKY, size, size, 0, p.light), 1).opacity = 0.85
	for _, b in { { 6, 1.6 }, { 1.5, 2.6 }, { -4.5, 1.4 }, { -8, 2.2 } } do
		local w = 2 * math.sqrt(size * size / 4 - b[1] * b[1]) * 0.96
		glow(add(d, "block", cx - b[1] * math.sin(tilt), cy + b[1] * math.cos(tilt), SKY, w, b[2], tilt, p.skyLow), 0.4)
	end
	-- A shine on its shoulder.
	halo(d, cx + 4.5, cy + 5, SKY, 3, 12, { 255, 235, 245 }, 0.05, 5)
	inner(math.pi)
	ring(math.pi)
	glow(add(d, "disc", 16, 36, SKY, 5, 5, 0, mix(p.light, p.detail, 0.4)), 0.7)
	add(d, "disc", 14.9, 36.6, SKY, 4.4, 4.4, 0, p.skyMid)
end

SKIES.christmas = function(d: Draw)
	-- A full moon with a sleigh passing in front of it.
	local p = d.pal
	stars(d, 20, p.light)
	local cx, cy = Reactions.SLEIGH[1], Reactions.SLEIGH[2]
	orb(d, cx, cy, 25, p.light, 0.72)
	for _, c in { { -5, 4.5, 5 }, { 4.5, 1, 7 }, { -2, -5.5, 4 }, { 6, 7, 2.6 }, { -8, -1.5, 2.6 }, { 1.5, 8, 2 } } do
		glow(add(d, "disc", cx + c[1], cy + c[2], SKY, c[3], c[3], 0, p.skyMid), 0.12)
	end
	-- The sleigh waits here and flies round the moon after a perfect flip
	-- (shared/Reactions). Black against the moon,
	-- in colour where the light falls on it. k says which reindeer a piece is part of (0 is
	-- the sleigh), plus 0.25 or 0.5 for a leg that swings one way or the other.
	local dark = p.skyTop
	local red: Rgb, brown: Rgb, gold: Rgb = { 230, 60, 52 }, { 190, 132, 88 }, { 255, 205, 110 }
	local function part(x0: number, y0: number, x1: number, y1: number, width: number, k: number, color: Rgb)
		act(stroke(d, cx + x0, cy + y0, cx + x1, cy + y1, SKY, width, dark), "sleigh", k, cx, cy, color)
	end
	-- Facing right: sleigh, sack, driver, then three reindeer.
	part(-12.6, -1.4, -8, -1.4, 1.6, 0, red)
	part(-13, -1.2, -13.4, 0.8, 0.7, 0, red)
	part(-8.2, -1.4, -7.4, -0.3, 0.6, 0, red)
	part(-13.2, -3, -7.4, -3, 0.35, 0, gold)
	part(-7.4, -3, -6.6, -2.2, 0.35, 0, gold)
	part(-11.7, 0.2, -10.8, 0.3, 2.3, 0, { 150, 100, 60 })
	part(-9.3, -0.4, -9.2, 0.9, 1.4, 0, red)
	part(-9.2, 1.7, -9.1, 1.8, 1, 0, { 240, 225, 215 })
	part(-9.4, 2.4, -9.9, 2.9, 0.6, 0, red)
	part(-8.6, 0.2, 9, 0.7, 0.16, 0, gold)
	for n = 1, 3 do
		local x = -5 + 5.2 * (n - 1)
		part(x - 1.3, 0, x + 1.1, 0.2, 1.1, n, brown)
		part(x + 1.1, 0.3, x + 1.8, 1.6, 0.6, n, brown)
		part(x + 1.7, 1.7, x + 2.6, 1.5, 0.6, n, brown)
		part(x + 1.7, 2, x + 1.2, 3.2, 0.22, n, brown)
		part(x - 1.3, -0.3, x - 1.7, -2, 0.32, n + 0.25, brown)
		part(x + 1, -0.3, x + 1.3, -2, 0.32, n + 0.5, brown)
	end
	-- The first one has a nose you can see from far away.
	act(glow(add(d, "disc", cx + 8.3, cy + 1.5, SKY, 0.9, 0.9, 0, { 255, 50, 40 }), 1), "sleigh", 3, cx, cy, { 255, 70, 50 })
end

---------------------------------------------------------------------------------------

function Scenery.has(id: string): boolean
	return TILES[id] ~= nil
end

-- The same numbers every time for the same seed, so a tile looks the same when rebuilt.
local function randomFrom(seed: number): Roll
	local s = (seed * 7919 + 104729) % 2147483647
	if s == 0 then
		s = 1
	end
	return function(a, b)
		s = (s * 16807) % 2147483647
		return a + (b - a) * s / 2147483647
	end
end

local function draw(id: string, index: number, x0: number, x1: number, ground: (number) -> number): Draw
	return {
		pieces = {},
		pal = WorldSkins.get(id).palette,
		random = randomFrom(index),
		ground = ground,
		x0 = x0,
		x1 = x1,
		index = index,
	}
end

-- What stands behind the track from x0 to x1. `ground` is the height of the track near x.
function Scenery.tile(id: string, index: number, x0: number, x1: number, ground: (x: number) -> number): { Piece }
	local d = draw(id, index, x0, x1, ground)
	local paint = TILES[id] or TILES[HudSkins.CLASSIC]
	paint(d)
	return d.pieces
end

-- The big thing in the sky, about the middle of the view. Empty if the skin has none.
function Scenery.sky(id: string): { Piece }
	local d = draw(id, 1, 0, 0, function()
		return 0
	end)
	local paint = SKIES[id]
	if paint then
		paint(d)
	end
	-- Painted as if it stood at the front of the scenery; moved back, it has to grow to
	-- look the same.
	local grown: { [Move]: boolean } = {} -- pieces that move together share one
	for _, p in d.pieces do
		p.x, p.y, p.w, p.h = p.x * SKY_SCALE, p.y * SKY_SCALE, p.w * SKY_SCALE, p.h * SKY_SCALE
		local role = p.role
		if role then
			role.cx, role.cy = role.cx * SKY_SCALE, role.cy * SKY_SCALE
		end
		local move = p.move
		if move and move.kind == "sway" and not grown[move] then
			grown[move] = true
			move.size *= SKY_SCALE
		end
	end
	return d.pieces
end

local STRIKE_FADE = 7 -- per second
local STRIKE_TIME = 0.7
local BLINK = 0.16

-- Where a moving piece is at time `t`: offset, extra turn and its opacity.
function Scenery.pose(p: Piece, t: number): (number, number, number, number)
	local m = p.move
	if not m then
		return 0, 0, 0, p.opacity
	end
	local kind = m.kind
	local turn = t / m.every * TAU + m.phase
	if kind == "sway" then
		return m.size * math.sin(turn), 0, 0, p.opacity
	elseif kind == "breathe" then
		return 0, 0, 0, p.opacity * (1 - m.size * (0.5 + 0.5 * math.sin(turn)))
	elseif kind == "scan" then
		local a = m.size * math.sin(turn)
		local half = p.h / 2
		return half * (math.sin(p.rot) - math.sin(p.rot + a)), half * (math.cos(p.rot + a) - math.cos(p.rot)), a, p.opacity
	elseif kind == "march" then
		-- 0 1 2 .. size .. 1 0, one step at a time.
		local n = m.size
		local k = math.floor(t / m.every + m.phase) % (2 * n)
		return (if k > n then 2 * n - k else k) * 1.1, 0, 0, p.opacity
	elseif kind == "pass" then
		local u = turn / TAU % 1
		return m.size * (2 * u - 1), 0, 0, p.opacity * math.min(1, 8 * u, 8 * (1 - u))
	end
	local since = (turn / TAU % 1) * m.every -- seconds into this round
	if kind == "strike" then
		return 0, 0, 0, if since < STRIKE_TIME then p.opacity * math.exp(-STRIKE_FADE * since) else 0
	elseif kind == "blink" then
		return 0, 0, 0, if since < BLINK then 0 else p.opacity
	end
	-- drip
	local fall = since - m.every * 0.6
	if fall <= 0 then
		return 0, 0, 0, p.opacity
	end
	local drop = 20 * fall * fall
	return 0, -drop, 0, p.opacity * math.clamp(1 - drop / m.size, 0, 1)
end

return Scenery
