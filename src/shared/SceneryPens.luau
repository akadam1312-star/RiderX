--!strict
-- What the backgrounds of the game world are painted with: shapes, soft lights, hills,
-- mountains, and how pieces move. Used by shared/Scenery and shared/SceneryGrand. Pure.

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
--   turn     goes round cx, cy, `size` times (a whole number, or it jumps) in `every` seconds
--   swing    hangs from cx, cy and swings by up to `size` radians
--   climb    goes up from `size` studs below its place to as far above it (or down, when
--            negative), drifting a little, fading in and out
--   pass     goes by from `size` studs before its place to as far after it (or back, when
--            negative), fading in and out
export type MoveKind = "sway" | "breathe" | "strike" | "scan" | "blink" | "march" | "drip" | "pass" | "turn" | "swing" | "climb"
export type Move = { kind: MoveKind, size: number, every: number, phase: number, cx: number?, cy: number? }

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

-- Layers, front to back. They are far enough apart to slide past each other as you ride.
-- What's further off looks smaller: a size at NEAR takes about 1.2 times as much at MID and
-- 1.4 times at FAR to look the same.
local NEAR = -42
local MID = -64
local FAR = -90
local SKY = -120

local FLOOR = -95 -- scenery stands this far below the ground, out of sight
local TAU = 2 * math.pi

export type Roll = (a: number, b: number) -> number
export type Draw = {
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

return {
	NEAR = NEAR,
	MID = MID,
	FAR = FAR,
	SKY = SKY,
	FLOOR = FLOOR,
	add = add,
	glow = glow,
	stroke = stroke,
	act = act,
	actSince = actSince,
	mix = mix,
	along = along,
	halo = halo,
	cluster = cluster,
	hash = hash,
	rolling = rolling,
	hills = hills,
	range = range,
	orb = orb,
	stars = stars,
}
