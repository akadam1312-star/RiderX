--!strict
-- The background of the game world in every GUI skin: what stands behind the track (hills,
-- towers, clouds...), one big thing in the sky (moon, sun, planet) and how they move.
-- Pure: this says what goes where; client/LevelView makes the parts. Colours come from
-- shared/WorldSkins. Everything is well behind the track and dimmer than it, so it never
-- gets in the way of reading a landing (tests/WorldSkins.spec).
-- To add a skin: a painter in TILES and, if it has one, a thing in the sky in SKIES.

local HudSkins = require("./HudSkins")
local WorldSkins = require("./WorldSkins")

type Rgb = HudSkins.Rgb

export type Shape = "block" | "disc" | "peak" -- a peak is a triangle standing on its base

--   sway     side to side by `size` studs
--   breathe  slowly dims and brightens
--   strike   lightning: a flash every `every` seconds that dies away at once
--   scan     swings about its foot by `size` radians
--   blink    shuts for a moment every `every` seconds
--   march    steps left and right by up to `size` studs, one pixel at a time
--   spin     turns, `size` radians a second
--   drip     hangs, then falls and fades
export type MoveKind = "sway" | "breathe" | "strike" | "scan" | "blink" | "march" | "spin" | "drip"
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
}

local Scenery = {}

Scenery.MAX_TILE = 48 -- pieces in 100 studs
Scenery.MAX_SKY = 40
Scenery.FRONT = -36 -- nothing comes closer to the track than this

local FAR = -52
local NEAR = -42
local SKY = -57
local FLOOR = -62 -- scenery stands this far below the ground, out of sight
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

---------------------------------------------------------------------------------------
-- What stands along the track, 100 studs at a time.

local TILES: { [string]: (Draw) -> () } = {}

-- Dark slabs leaning every way, like a mountain range.
TILES[""] = function(d: Draw)
	local r = d.random
	local x = d.x0 + r(0, 20)
	while x < d.x1 do
		local w, h = r(30, 70), r(25, 60)
		add(d, "block", x, d.ground(x) - 35 + h / 2, -45, w, h, math.rad(r(-20, 20)), d.pal.near)
		x += w * 0.7
	end
end

-- Round hills, then trees with vines and a few flowers.
TILES.nature = function(d: Draw)
	local r, p = d.random, d.pal
	along(d, 2, function(x: number)
		local size = r(80, 120)
		add(d, "disc", x, d.ground(x) + r(-6, 10) - size / 2, FAR, size, size, 0, p.far)
	end)
	along(d, 3, function(x: number, i: number)
		local g = d.ground(x)
		local top = g + r(6, 26)
		local trunk = r(1.8, 3.4)
		add(d, "block", x, (top + g + FLOOR) / 2, NEAR, trunk, top - g - FLOOR, r(-0.03, 0.03), p.near)
		local phase = r(0, TAU)
		local function leaves(ox: number, oy: number, size: number, color: Rgb)
			add(d, "disc", x + ox, top + oy, NEAR, size, size, 0, color, { kind = "sway", size = 0.5, every = 7, phase = phase })
		end
		local crown = r(13, 19)
		leaves(-crown * 0.5, -1, crown, p.near)
		leaves(crown * 0.5, 0, crown * 0.95, p.near)
		leaves(0, crown * 0.45, crown * 1.05, p.near)
		leaves(-crown * 0.15, crown * 0.55, crown * 0.6, mix(p.near, p.far, 0.45))
		for k = 1, 2 do
			local vx = x + (if k == 1 then -0.7 else 0.62) * crown + r(-1, 1)
			local len = r(8, 18)
			add(d, "block", vx, top - crown * 0.3 - len / 2, NEAR, 0.35, len, 0, mix(p.near, p.far, 0.3), { kind = "sway", size = 0.8, every = 6, phase = phase })
		end
		for _ = 1, if i == 2 then 3 else 1 do
			local a = r(0, TAU)
			glow(add(d, "disc", x + math.cos(a) * crown * 0.7, top + crown * 0.2 + math.sin(a) * crown * 0.4, NEAR + 0.6, 0.9, 0.9, 0, p.detail, { kind = "sway", size = 0.5, every = 7, phase = phase }), 0.55)
		end
	end)
end

-- Rocks, waving kelp, coral fans and shafts of light from the surface.
TILES.water = function(d: Draw)
	local r, p = d.random, d.pal
	along(d, 1, function(x: number)
		glow(add(d, "block", x, d.ground(x) + 25, FAR - 2, r(8, 14), 190, r(0.22, 0.32), p.light, { kind = "breathe", size = 0.6, every = r(8, 12), phase = r(0, TAU) }), 0.06)
	end)
	along(d, 2, function(x: number)
		local size = r(45, 80)
		add(d, "disc", x, d.ground(x) + r(-22, -8) - size / 2, FAR, size, size, 0, p.far)
	end)
	along(d, 4, function(x: number)
		local y = d.ground(x) - 48
		local n, phase = 6, r(0, TAU)
		local len = r(6.5, 10.5)
		for k = 1, n do
			-- Each piece waves a bit later and wider than the one under it.
			add(d, "block", x + (if k % 2 == 0 then 0.6 else -0.6), y + (k - 0.5) * len, NEAR, 2.4 - k * 0.28, len + 1.2, if k % 2 == 0 then -0.14 else 0.14, mix(p.near, p.skyMid, 0.5 - 0.08 * k), {
				kind = "sway",
				size = 0.35 * k,
				every = 6,
				phase = phase - 0.45 * k,
			})
		end
	end)
	along(d, 2, function(x: number)
		local y = d.ground(x) - 26
		for k = -2, 2 do
			local a = math.pi / 2 + k * 0.38 + r(-0.08, 0.08)
			local len = r(9, 14)
			glow(stroke(d, x, y, x + math.cos(a) * len, y + math.sin(a) * len, NEAR + 1, 1.1, p.detail), 0.4)
		end
	end)
end

-- Towers with lit edges; every other one has a sight sweeping the sky.
TILES.laser = function(d: Draw)
	local r, p = d.random, d.pal
	along(d, 3, function(x: number)
		local w, top = r(12, 24), d.ground(x) + r(4, 30)
		add(d, "block", x, top - 60, FAR, w, 120, 0, p.far)
	end)
	along(d, 3, function(x: number, i: number)
		local g = d.ground(x)
		local w, top = r(12, 20), g + r(-12, 14)
		add(d, "block", x, (top + g + FLOOR) / 2, NEAR, w, top - g - FLOOR, 0, p.near)
		glow(add(d, "block", x, top, NEAR + 0.5, w, 0.3, 0, p.detail), 0.7)
		glow(add(d, "block", x - w / 2, top - 14, NEAR + 0.5, 0.25, 28, 0, p.detail), 0.35)
		for k = 1, 3 do
			local len = r(2, w * 0.5)
			glow(add(d, "block", x + r(-w * 0.2, w * 0.2), top - 3.5 * k - r(0, 2), NEAR + 0.5, len, 0.5, 0, p.detail), 0.3)
		end
		if i == 1 or (i == 3 and d.index % 2 == 0) then
			local swing: Move = { kind = "scan", size = r(0.35, 0.6), every = r(9, 14), phase = r(0, TAU) }
			glow(add(d, "block", x, top + 60, NEAR + 0.7, 1.6, 120, 0, p.detail, swing), 0.1)
			glow(add(d, "block", x, top + 60, NEAR + 0.8, 0.3, 120, 0, p.detail, swing), 0.6)
			glow(add(d, "disc", x, top + 0.4, NEAR + 1, 1.8, 1.8, 0, p.detail), 0.9)
		end
	end)
end

-- Volcanoes with lava running down them.
TILES.molten = function(d: Draw)
	local r, p = d.random, d.pal
	along(d, 2, function(x: number)
		local w, top = r(70, 105), d.ground(x) + r(6, 24)
		add(d, "peak", x, top - 45, FAR, w, 90, 0, p.far)
	end)
	along(d, 2, function(x: number)
		local w, top = r(48, 80), d.ground(x) + r(-10, 12)
		local h = 78
		add(d, "peak", x, top - h / 2, NEAR, w, h, 0, p.near)
		-- Lava wanders down from the tip, staying inside the rock.
		local phase = r(0, TAU)
		local ax, ay = x, top - 1
		for k = 1, 5 do
			local by = ay - r(5, 9)
			local room = (top - by) / h * w / 2 * 0.6
			local bx = math.clamp(ax + r(-6, 6), x - room, x + room)
			local width = 0.5 + 0.22 * k
			glow(stroke(d, ax, ay, bx, by, NEAR + 0.6, width * 3, p.detail, { kind = "breathe", size = 0.5, every = 5, phase = phase }), 0.12)
			glow(stroke(d, ax, ay, bx, by, NEAR + 0.8, width, p.detail, { kind = "breathe", size = 0.35, every = 5, phase = phase - 0.6 * k }), 0.75)
			ax, ay = bx, by
		end
	end)
end

-- Goop hanging from far above and spiking up from below. Something is watching.
TILES.goop = function(d: Draw)
	local r, p = d.random, d.pal
	local function spike(x: number, y: number, w: number, h: number, rot: number)
		add(d, "peak", x - 0.6, y, NEAR - 0.5, w + 1.4, h * 1.01, rot, p.far)
		add(d, "peak", x, y, NEAR, w, h, rot, p.near)
	end
	along(d, 6, function(x: number, i: number)
		local tip = d.ground(x) + (if i % 2 == 0 then r(20, 30) else r(34, 48))
		local w, h = r(9, 19), 150
		spike(x, tip + h / 2, w, h, math.pi)
		if i % 3 == 1 then
			glow(add(d, "disc", x, tip, NEAR + 0.5, 1.3, 1.3, 0, p.light, { kind = "drip", size = 60, every = r(4, 7), phase = r(0, TAU) }), 0.9)
		end
	end)
	along(d, 5, function(x: number, i: number)
		local top = d.ground(x) + (if i % 2 == 0 then r(-20, -10) else r(-8, 6))
		spike(x, top - 35, r(14, 26), 70, r(-0.07, 0.07))
	end)
	-- A pair of eyes in the dark, now and then a third.
	local x = d.x0 + r(15, 85)
	local y = d.ground(x) + r(8, 20)
	local size, blink = r(2.2, 3.4), { kind = "blink" :: MoveKind, size = 0, every = r(4, 8), phase = r(0, TAU) }
	for k = 1, if d.index % 3 == 0 then 3 else 2 do
		local ex = x + (k - 1.5) * size * 1.7
		local ey = y + (if k == 3 then size * 0.9 else 0)
		glow(add(d, "disc", ex, ey, NEAR + 0.6, size, size, 0, p.detail, blink), 0.75)
		add(d, "block", ex, ey, NEAR + 0.9, size * 0.24, size * 0.78, 0, p.skyTop, blink)
	end
end

-- Storm clouds over dark ridges, and lightning.
TILES.thunder = function(d: Draw)
	local r, p = d.random, d.pal
	along(d, 2, function(x: number)
		local w, top = r(70, 110), d.ground(x) + r(-14, 6)
		add(d, "peak", x, top - 40, FAR, w, 80, 0, p.near)
	end)
	along(d, 2, function(x: number, i: number)
		local y = d.ground(x) + r(34, 46)
		local size = r(15, 21)
		local drift: Move = { kind = "sway", size = 3, every = 24, phase = r(0, TAU) }
		if i == 1 then
			-- One bolt a tile, seconds apart, thin and gone at once.
			local strike: Move = { kind = "strike", size = 1, every = r(5.5, 9), phase = r(0, TAU) }
			glow(add(d, "disc", x, y - 2, NEAR - 0.6, size * 3, size * 3, 0, p.detail, strike), 0.16)
			local ax, ay = x, y - size * 0.3
			for k = 1, 6 do
				local bx, by = ax + (if k % 2 == 0 then r(1, 5) else r(-7, -3)), ay - r(7, 11)
				glow(stroke(d, ax, ay, bx, by, NEAR + 0.3, 0.75 - 0.08 * k, p.light, strike), 0.9)
				ax, ay = bx, by
			end
		end
		for k = -2, 2 do
			local s = size * (1.25 - 0.22 * math.abs(k)) * r(0.9, 1.1)
			add(d, "disc", x + k * size * 0.62, y + r(-1.5, 1.5) - math.abs(k) * 1.2, NEAR + 1, s, s, 0, if k % 2 == 0 then p.far else mix(p.far, p.near, 0.35), drift)
		end
	end)
end

-- Everything on a grid of 3-stud pixels.
local PIXEL = 3
local function snap(v: number): number
	return math.floor(v / PIXEL + 0.5) * PIXEL
end
-- Our own little critter: horns, wide eyes, stubby feet.
local CRITTER = {
	"X.......X",
	".X.XXX.X.",
	".XXXXXXX.",
	"XX.XXX.XX",
	"XXXXXXXXX",
	".X.X.X.X.",
	"X.......X",
}

-- Stepped hills, square clouds and a critter marching across the sky.
TILES.arcade = function(d: Draw)
	local r, p = d.random, d.pal
	local function hill(x: number, top: number, steps: number, wide: number, z: number, color: Rgb, edge: Rgb)
		for k = 1, steps do
			local w = snap(PIXEL * (2 + (k - 1) * wide))
			local y = snap(top) - (k - 1) * PIXEL * 2
			local h = if k == steps then 60 else PIXEL * 2
			add(d, "block", snap(x), y - h / 2, z, w, h, 0, color)
			if k == 1 then
				glow(add(d, "block", snap(x), y - 0.4, z + 0.5, w, 0.8, 0, edge), 0.45)
			end
		end
	end
	along(d, 2, function(x: number)
		hill(x, d.ground(x) + r(8, 22), 7, 4, FAR, p.far, p.detail)
	end)
	along(d, 2, function(x: number)
		hill(x, d.ground(x) + r(-18, -4), 5, 3, NEAR, p.near, p.detail)
	end)
	if d.index % 2 == 0 then
		local x, y = snap(d.x0 + r(25, 75)), snap(d.ground(d.x0 + 50) + r(28, 38))
		local march: Move = { kind = "march", size = 4, every = 0.6, phase = r(0, 8) }
		for row, line in CRITTER do
			-- One block per run of pixels.
			local from: number? = nil
			for c = 1, #line + 1 do
				local on = string.sub(line, c, c) == "X"
				if on and from == nil then
					from = c
				elseif not on and from then
					local w = (c - from) * 1.1
					glow(add(d, "block", x + ((from + c - 1) / 2 - 5) * 1.1, y - row * 1.1, NEAR, w, 1.15, 0, p.detail, march), 0.6)
					from = nil
				end
			end
		end
	else
		local x, y = snap(d.x0 + r(25, 75)), snap(d.ground(d.x0 + 50) + r(26, 40))
		local drift: Move = { kind = "march", size = 3, every = 3, phase = r(0, 6) }
		add(d, "block", x, y, NEAR, PIXEL * 6, PIXEL, 0, p.far, drift)
		add(d, "block", x + PIXEL * 0.5, y + PIXEL, NEAR, PIXEL * 3, PIXEL, 0, p.far, drift)
	end
end

-- Nebula clouds, stars, tumbling rocks and cratered moons to ride past.
TILES.cosmos = function(d: Draw)
	local r, p = d.random, d.pal
	along(d, 2, function(x: number, i: number)
		local y, size = d.ground(x) + r(0, 34), r(45, 75)
		local tint = if i == 1 then p.track else p.spike
		for k = 1, 3 do
			local s = size * (1.1 - 0.27 * k)
			glow(add(d, "disc", x + r(-6, 6), y + r(-5, 5), FAR - 2, s, s, 0, tint), 0.035)
		end
	end)
	along(d, 12, function(x: number, i: number)
		local s = r(0.25, 0.75)
		local twinkle: Move? = if i % 3 == 0 then { kind = "breathe", size = 0.8, every = r(2.5, 5), phase = r(0, TAU) } else nil
		glow(add(d, "disc", x, d.ground(x) + r(-30, 55), FAR - 1, s, s, 0, p.detail, twinkle), r(0.35, 0.9))
	end)
	along(d, 1, function(x: number)
		local size = r(70, 110)
		local top = d.ground(x) + r(-22, -8)
		add(d, "disc", x, top - size / 2, NEAR, size, size, 0, p.near)
		for k = -1, 1 do
			local a = math.pi / 2 + k * 0.42 + r(-0.1, 0.1)
			local s = r(6, 11)
			add(d, "disc", x + math.cos(a) * size * 0.38, top - size / 2 + math.sin(a) * size * 0.38, NEAR + 0.3, s, s, 0, mix(p.near, p.far, 0.4))
		end
	end)
	along(d, 2, function(x: number)
		local y, s = d.ground(x) + r(14, 40), r(3, 6)
		for k = 0, 2 do
			add(d, "block", x, y, NEAR, s, s * 0.8, k * 0.6, if k == 2 then mix(p.far, p.near, 0.3) else p.far, { kind = "spin", size = 0.12, every = 1, phase = 0 })
		end
	end)
end

---------------------------------------------------------------------------------------
-- One big thing in the sky, placed about the middle of the view and moving with it.

local SKIES: { [string]: (Draw) -> () } = {}

-- A soft-edged disc: the body and two haloes.
local function orb(d: Draw, x: number, y: number, size: number, color: Rgb, opacity: number)
	for k = 3, 1, -1 do
		glow(add(d, "disc", x, y, SKY, size * (1 + 0.35 * k), size * (1 + 0.35 * k), 0, color), 0.05)
	end
	glow(add(d, "disc", x, y, SKY, size, size, 0, color), opacity)
end

SKIES.nature = function(d: Draw)
	local p = d.pal
	orb(d, 44, 24, 19, p.light, 0.75)
	for _, c in { { 41, 27, 4 }, { 48, 22, 5.5 }, { 43, 18, 2.6 } } do
		glow(add(d, "disc", c[1], c[2], SKY, c[3], c[3], 0, p.skyMid), 0.22)
	end
end

SKIES.water = function(d: Draw)
	local p = d.pal
	orb(d, 24, 50, 30, p.light, 0.28)
end

SKIES.laser = function(d: Draw)
	-- A sight, slowly turning, locked on to wherever you go.
	local p = d.pal
	local cx, cy = 42, 18
	for ring = 1, 2 do
		local size = if ring == 1 then 14 else 9
		for k = 1, 12 do
			local a = k / 12 * TAU
			local b = a + TAU / 12 * (if ring == 1 then 1 else 0.6)
			glow(stroke(d, cx + math.cos(a) * size, cy + math.sin(a) * size, cx + math.cos(b) * size, cy + math.sin(b) * size, SKY, 0.5, p.light), if ring == 1 then 0.6 else 0.35)
		end
	end
	for k = 0, 3 do
		local a = k / 4 * TAU
		glow(stroke(d, cx + math.cos(a) * 11, cy + math.sin(a) * 11, cx + math.cos(a) * 20, cy + math.sin(a) * 20, SKY, 0.5, p.light), 0.6)
	end
	glow(add(d, "disc", cx, cy, SKY, 2, 2, 0, p.light, { kind = "breathe", size = 0.7, every = 2.5, phase = 0 }), 0.9)
end

SKIES.molten = function(d: Draw)
	orb(d, 32, 8, 46, d.pal.light, 0.55)
end

SKIES.goop = function(d: Draw)
	-- A huge slit eye, half asleep.
	local p = d.pal
	local blink: Move = { kind = "blink", size = 0, every = 11, phase = 0 }
	orb(d, 42, 18, 24, p.light, 0.6)
	glow(add(d, "disc", 42, 18, SKY, 15, 15, 0, p.track, blink), 0.35)
	add(d, "block", 42, 18, SKY, 2.4, 14, 0, p.skyTop, blink)
	add(d, "peak", 42, 26.5, SKY, 2.4, 3, 0, p.skyTop, blink)
	add(d, "peak", 42, 9.5, SKY, 2.4, 3, math.pi, p.skyTop, blink)
end

SKIES.arcade = function(d: Draw)
	-- A pixel sun in slices that get further apart toward the bottom.
	local p = d.pal
	local r = 19
	for k = 0, 9 do
		local y = r - (k + 0.5) * 3.8
		local w = snap(2 * math.sqrt(math.max(0, r * r - y * y)))
		local h = 3.8 - 0.26 * k
		glow(add(d, "block", 40, 14 + y, SKY, w, h, 0, mix(p.light, p.detail, k / 9)), 0.8)
	end
end

SKIES.cosmos = function(d: Draw)
	-- A banded planet with a ring: the back half behind it, the front half across it.
	local p = d.pal
	local cx, cy, size, tilt = 42, 20, 24, 0.3
	for k = 1, 2 do
		glow(add(d, "disc", cx, cy, SKY, size * (1 + 0.3 * k), size * (1 + 0.3 * k), 0, p.light), 0.05)
	end
	local function ring(from: number)
		for k = 0, 7 do
			local a, b = from + k / 8 * math.pi, from + (k + 1) / 8 * math.pi
			local function at(t: number): (number, number)
				local x, y = math.cos(t) * size * 0.95, math.sin(t) * size * 0.2
				return cx + x * math.cos(tilt) - y * math.sin(tilt), cy + x * math.sin(tilt) + y * math.cos(tilt)
			end
			local ax, ay = at(a)
			local bx, by = at(b)
			glow(stroke(d, ax, ay, bx, by, SKY, 1.1, mix(p.detail, p.skyMid, 0.35)), 1)
		end
	end
	ring(0)
	glow(add(d, "disc", cx, cy, SKY, size, size, 0, p.light), 1).opacity = 0.85
	for _, b in { { 6, 1.6 }, { 1.5, 2.6 }, { -4.5, 1.4 } } do
		local w = 2 * math.sqrt(size * size / 4 - b[1] * b[1]) * 0.96
		glow(add(d, "block", cx - b[1] * math.sin(tilt), cy + b[1] * math.cos(tilt), SKY, w, b[2], tilt, p.skyLow), 0.4)
	end
	ring(math.pi)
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
	elseif kind == "spin" then
		return 0, 0, m.size * t, p.opacity
	elseif kind == "march" then
		-- 0 1 2 .. size .. 1 0, one step at a time.
		local n = m.size
		local k = math.floor(t / m.every + m.phase) % (2 * n)
		return (if k > n then 2 * n - k else k) * 1.1, 0, 0, p.opacity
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
