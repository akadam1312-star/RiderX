--!strict
-- What the Snow Globe win animation shows (client/WinSnowGlobe): a winter night with a
-- Christmas tree, a snowman, cottages and presents, all inside a snow globe on a wooden
-- stand. Pure: draws with a pen (shared/Paint). (0, 0) is the foot of the tree; sizes are in
-- units, `k` studs each. The tree is 29 units tall.

local Ink = require("./Ink")
local Paint = require("./Paint")

type Pen = Paint.Pen
type Tint = Paint.Tint

local SnowGlobe = {}

SnowGlobe.PAINTS = {
	sky1 = { 0.014, 0.02, 0.075 },
	sky2 = { 0.022, 0.035, 0.115 },
	sky3 = { 0.035, 0.055, 0.16 },
	sky4 = { 0.055, 0.08, 0.205 },
	sky5 = { 0.085, 0.11, 0.25 },
	sky6 = { 0.13, 0.145, 0.29 },
	sky7 = { 0.2, 0.18, 0.33 },
	sky8 = { 0.3, 0.22, 0.35 },
	snow = { 0.66, 0.735, 0.84 },
	snowShade = { 0.42, 0.52, 0.7 },
	snowDark = { 0.2, 0.27, 0.45 },
	hill = { 0.1, 0.13, 0.27 },
	pine = { 0.045, 0.25, 0.16 },
	pineDark = { 0.02, 0.125, 0.1 },
	pineLight = { 0.1, 0.38, 0.21 },
	wood = { 0.3, 0.12, 0.065 },
	woodDark = { 0.14, 0.05, 0.035 },
	woodLight = { 0.5, 0.23, 0.11 },
	red = { 0.84, 0.09, 0.12 },
	green = { 0.12, 0.66, 0.27 },
	blue = { 0.2, 0.48, 0.95 },
	gold = { 0.98, 0.72, 0.25 },
	goldDark = { 0.62, 0.36, 0.1 },
	coal = { 0.04, 0.035, 0.06 },
	room = { 0.035, 0.018, 0.022 },
	glass = { 0.72, 0.86, 1 },
	aurora = { 0.16, 0.85, 0.6 },
} :: { [Tint]: { number } }

SnowGlobe.TOP = 27.2 -- the middle of the star
SnowGlobe.RADIUS = 22.5
SnowGlobe.MIDDLE = 14 -- height of the middle of the glass
SnowGlobe.ROOM_Z = 5.4 -- depth of the glass and the room round it: in front of everything else
SnowGlobe.TURNS = 3.5 -- how often you go round the tree on the way up

local hash = Ink.hash

local TAU = 2 * math.pi
local SKY: { Tint } = { "sky1", "sky2", "sky3", "sky4", "sky5", "sky6", "sky7", "sky8" }
local LIGHTS: { Tint } = { "gold", "red", "blue", "green" }

-- The tree's tiers from the bottom: where each starts, how tall it is, half its width.
local TIERS = { { 2.2, 8.6, 8.8 }, { 6.8, 8.0, 7.3 }, { 11.2, 7.4, 5.9 }, { 15.4, 6.6, 4.5 }, { 19.2, 7.0, 3.1 } }
-- Baubles: which tier, how far across it and up it, colour, size.
local BAUBLES: { { tier: number, x: number, y: number, tint: Tint, size: number } } = {
	{ tier = 1, x = -0.72, y = 0.02, tint = "red", size = 1.25 },
	{ tier = 1, x = -0.25, y = 0.14, tint = "gold", size = 1.35 },
	{ tier = 1, x = 0.28, y = 0.03, tint = "blue", size = 1.2 },
	{ tier = 1, x = 0.7, y = 0.1, tint = "red", size = 1.2 },
	{ tier = 2, x = -0.5, y = 0.12, tint = "blue", size = 1.15 },
	{ tier = 2, x = 0.05, y = 0.05, tint = "red", size = 1.25 },
	{ tier = 2, x = 0.58, y = 0.08, tint = "gold", size = 1.2 },
	{ tier = 3, x = -0.6, y = 0.05, tint = "gold", size = 1.05 },
	{ tier = 3, x = -0.02, y = 0.2, tint = "blue", size = 1.05 },
	{ tier = 3, x = 0.52, y = 0.06, tint = "red", size = 1.05 },
	{ tier = 4, x = -0.38, y = 0.1, tint = "red", size = 0.95 },
	{ tier = 4, x = 0.42, y = 0.12, tint = "gold", size = 0.95 },
	{ tier = 5, x = 0, y = 0.12, tint = "blue", size = 0.85 },
}
local PRESENTS: { { x: number, w: number, h: number, box: Tint, bow: Tint } } = {
	{ x = -7.6, w = 3.4, h = 2.7, box = "red", bow = "gold" },
	{ x = -4.2, w = 2.3, h = 3.6, box = "blue", bow = "snow" },
	{ x = 4.6, w = 3.8, h = 2.3, box = "green", bow = "red" },
	{ x = 7.9, w = 2.4, h = 3.0, box = "gold", bow = "red" },
}
SnowGlobe.PRESENTS = PRESENTS

local function backOut(u: number): number
	local v = math.clamp(u, 0, 1) - 1
	return 1 + 2.7 * v * v * v + 1.7 * v * v
end

-- Half the tree's width at a height, following the tiers loosely.
local function girth(y: number): number
	return math.max(0.9, 9.0 * (1 - (y - 2.2) / 26.5))
end

-- The way up round the tree, `u` from 0 (at its foot, on the left) to 1 (at the top, on the
-- right): across, up, towards you, and which way you face (radians about the upright, 0 = right).
function SnowGlobe.climb(u: number): (number, number, number, number)
	local a = u * SnowGlobe.TURNS * TAU
	local y = 0.4 + 21.6 * u
	local r = girth(y) + 1.6
	return -r * math.cos(a), y, r * math.sin(a), a - math.pi / 2
end

-- The sky and everything far away, out to `wide` units either side. Never moves: draw it once.
function SnowGlobe.still(pen: Pen, k: number, wide: number, detail: boolean)
	local line, tri, dot = pen.line, pen.tri, pen.dot
	local top = 75 / math.min(1, k)
	local y = 0
	for i = 8, 1, -1 do
		local high = 3.4 + 0.9 * (8 - i)
		if i == 1 then
			high = top - y -- the rest of the way up
		end
		line(-wide * k, (y + high / 2) * k, wide * k, (y + high / 2) * k, -7.6, high * k + 0.05, 1, SKY[i])
		y += high
	end
	-- The moon
	local mx, my = -10.8 * k, 24 * k
	for i, glow in { { 12, 0.05 }, { 8.6, 0.08 }, { 6.4, 0.12 } } do
		dot(mx, my, -7.5 + 0.02 * i, glow[1] * k, glow[2], "glass")
	end
	dot(mx, my, -7.4, 4.4 * k, 1, "snow")
	dot(mx + 0.7 * k, my + 0.5 * k, -7.35, 0.9 * k, 0.35, "snowShade")
	dot(mx - 0.8 * k, my - 0.6 * k, -7.35, 1.2 * k, 0.3, "snowShade")
	-- Hills, nearer ones paler with snow
	for layer = 1, 2 do
		local z = -6.6 + 0.8 * layer
		local n = math.round(wide / 7)
		for i = 1, n do
			local x = ((i - 0.5) / n * 2 - 1) * wide + 6 * (hash(i, layer) - 0.5)
			local high = (if layer == 1 then 6.5 else 3.6) * (0.7 + 0.6 * hash(i, 3 + layer))
			local foot = 13 + 5 * hash(i, 5 + layer)
			tri((x - foot) * k, -1 * k, (x + foot) * k, -1 * k, x * k, high * k, z, 1, if layer == 1 then "hill" else "snowDark")
			if layer == 1 then
				tri((x - foot * 0.28) * k, (high * 0.72 - 0.25) * k, (x + foot * 0.24) * k, (high * 0.76 - 0.25) * k, x * k, high * k, z + 0.05, 1, "snowDark")
			end
		end
	end
	-- Little woods
	for i = 1, math.round((if detail then 17 else 10) * wide / 62) do
		local x = (hash(i, 11) * 2 - 1) * wide * 0.8
		if math.abs(x) < 9 then
			x += if x < 0 then -9 else 9
		end
		local size = 2.4 + 2.6 * hash(i, 12)
		local z = -4.6 + 0.02 * i
		for j = 0, 2 do
			local w = size * (0.42 - 0.1 * j)
			tri((x - w) * k, (size * 0.3 * j) * k, (x + w) * k, (size * 0.3 * j) * k, x * k, (size * (0.3 * j + 0.52)) * k, z + 0.004 * j, 1, "pineDark")
			tri((x - w * 0.45) * k, (size * (0.3 * j + 0.29)) * k, (x + w * 0.45) * k, (size * (0.3 * j + 0.29)) * k, x * k, (size * (0.3 * j + 0.53)) * k, z + 0.006 + 0.004 * j, 1, "snowShade")
		end
	end
	-- Two cottages with a light on
	for i, c in { { -17.5, 1 }, { 16.8, 0.82 } } do
		local x, s = c[1], c[2]
		local function box(x0: number, y0: number, x1: number, y1: number, z: number, tint: Tint, alpha: number?)
			line((x + x0 * s) * k, (y0 + y1) / 2 * s * k, (x + x1 * s) * k, (y0 + y1) / 2 * s * k, z, (y1 - y0) * s * k, alpha or 1, tint)
		end
		dot((x + 0.2) * k, 1.6 * s * k, -3.9, 9 * s * k, 0.1, "gold")
		box(2.0, 4, 2.9, 6.8, -3.8, "woodDark")
		box(1.8, 6.6, 3.1, 7.1, -3.78, "snow")
		box(-3.2, 0, 3.2, 3.5, -3.7, "wood")
		tri((x - 4.1 * s) * k, 3.2 * s * k, (x + 4.1 * s) * k, 3.2 * s * k, x * k, 6.6 * s * k, -3.65, 1, "snowShade")
		tri((x - 4.1 * s) * k, 3.5 * s * k, (x + 3.2 * s) * k, 3.5 * s * k, x * k, 6.9 * s * k, -3.6, 1, "snow")
		for side = -1, 1, 2 do
			box(side * 1.75 - 0.75, 1.1, side * 1.75 + 0.75, 2.5, -3.55, "gold")
			box(side * 1.75 - 0.06, 1.1, side * 1.75 + 0.06, 2.5, -3.5, "woodDark")
			box(side * 1.75 - 0.75, 1.75, side * 1.75 + 0.75, 1.87, -3.5, "woodDark")
			dot((x + side * 1.75 * s) * k, 1.8 * s * k, -3.45, 3.2 * s * k, 0.14, "gold")
		end
		box(-0.55, 0, 0.55, 2, -3.55, if i == 1 then "red" else "green")
	end
end

-- Stars, northern lights and chimney smoke. `glow` (0..1): how strong the northern lights are.
function SnowGlobe.sky(pen: Pen, k: number, wide: number, t: number, glow: number, detail: boolean)
	for i = 1, if detail then 44 else 18 do
		local x, y = (hash(i, 21) * 2 - 1) * wide * 0.85, 12 + 34 * hash(i, 22) * wide / 62
		local lit = 0.35 + 0.5 * math.sin(t * (1 + 2 * hash(i, 23)) + i * 2) ^ 2
		pen.dot(x * k, y * k, -7.3, (0.16 + 0.26 * hash(i, 24)) * k, lit, "glass")
	end
	if glow > 0.02 then
		for band = 1, if detail then 2 else 1 do
			local n = if detail then 52 else 24
			local step = 1.5 * wide / n
			for i = 1, n do
				local u = (i - 0.5) / n
				local x = (u * 2 - 1) * 0.75 * wide
				local y = 20 + 6 * band + 2.6 * math.sin(x * 0.08 + t * 0.5 + band * 2) + 1.1 * math.sin(x * 0.17 - t * 0.8)
				-- Curtains of light: tall folds that fade upwards
				local tall = 6 + 2.2 * math.sin(x * 0.21 + t * 0.9 + band) + 1.4 * math.sin(x * 0.43 - t * 0.6)
				local a = glow * math.sin(math.pi * u) * (0.65 + 0.35 * math.sin(t * 0.9 + x * 0.22))
				local tint: Tint = if band == 1 then "aurora" else "violet"
				local z = -7.25 + 0.03 * band
				for fold = 1, 4 do
					local high = tall * fold / 4 * (0.8 + 0.15 * fold)
					pen.line(x * k, y * k, x * k, (y + high) * k, z + 0.004 * fold, step * k, (0.11 - 0.012 * fold) * a, tint)
				end
			end
		end
	end
	for c = -1, 1, 2 do
		for i = 1, if detail then 5 else 2 do
			local v = (t * 0.16 + i / 5) % 1
			local x0 = if c < 0 then -15.0 else 18.8
			local y0 = if c < 0 then 7.4 else 6.1
			pen.dot((x0 + 2.6 * v * v + 0.3 * math.sin(t + i)) * k, (y0 + 5.5 * v) * k, -3.9, (0.7 + 1.7 * v) * k, 0.3 * (1 - v) * math.min(1, 6 * v), "snowShade")
		end
	end
end

-- Snow lying on the ground, `deep` (0..1) of the way to its full depth: over the road, in
-- drifts, and down as far as you can see.
function SnowGlobe.ground(pen: Pen, k: number, wide: number, deep: number)
	if deep <= 0 then
		return
	end
	local n = math.round(26 * wide / 62)
	local function height(i: number): number
		local x = (i / n * 2 - 1) * wide
		return (0.95 + 0.55 * math.sin(x * 0.21 + 1) + 0.35 * math.sin(x * 0.47)) * deep - 1.2 * (1 - deep)
	end
	for i = 1, n do
		local x0, x1 = ((i - 1) / n * 2 - 1) * wide * k, (i / n * 2 - 1) * wide * k
		local y0, y1 = height(i - 1) * k, height(i) * k
		pen.tri(x0, y0, x1, y1, x1, -1.7 * k, 1.75, 1, "snow")
		pen.tri(x0, y0, x0, -1.7 * k, x1, -1.7 * k, 1.75, 1, "snow")
	end
	-- Under it, colder and darker the deeper it goes
	local top = 1.4
	for i, band in { { 1.6, "snowShade" }, { 4, "snowDark" }, { 6, "hill" }, { 40, "sky4" } } :: { { any } } do
		local high = band[1] * deep
		pen.line(-wide * k, -(top + high / 2) * k, wide * k, -(top + high / 2) * k, 1.74 - 0.01 * i, high * k + 0.05, deep, band[2])
		top += high
	end
end

-- The tree. `grow` 0..1: it comes up tier by tier; `lit` 0..1: its lights and star are on;
-- `strung`: how far up the lights are hung (0..1, see SnowGlobe.climb).
function SnowGlobe.tree(pen: Pen, k: number, grow: number, strung: number, lit: number, t: number, detail: boolean)
	if grow <= 0 then
		return
	end
	local tri, dot, line = pen.tri, pen.dot, pen.line
	-- A warm glow round it once it's lit
	if lit > 0 then
		for i, glow in { { 58, 0.018 }, { 51, 0.02 }, { 44, 0.022 }, { 37, 0.025 }, { 30, 0.028 }, { 23, 0.03 }, { 17, 0.03 } } do
			dot(0, 13 * k, -3.3 + 0.02 * i, glow[1] * k * (1 + 0.015 * math.sin(t * 3 + i)), glow[2] * lit, "gold")
		end
	end
	local trunk = backOut(grow * 5)
	line(0, 0, 0, 3 * trunk * k, -0.5, 2 * k, 1, "woodDark")
	line(-0.35 * k, 0, -0.35 * k, 3 * trunk * k, -0.45, 0.7 * k, 1, "wood")
	local sizes: { number } = {}
	for i, tier in TIERS do
		local u = (grow - 0.12 - 0.15 * (i - 1)) / 0.28
		local s = if u <= 0 then 0 else backOut(u)
		sizes[i] = s
		if s <= 0.01 then
			continue
		end
		local z = -0.4 + 0.12 * i
		local x0, y0, high, wide = 0.12 * math.sin(t * 1.1 + i * 0.5), tier[1], tier[2] * s, tier[3] * (0.35 + 0.65 * s)
		local function at(x: number, y: number): (number, number)
			return (x0 * y + x * wide) * k, (y0 + y * high) * k
		end
		-- Boughs hang in points along the bottom of the tier
		local points = 6 - (i // 2)
		local tx, ty = at(0, 1)
		for j = 1, points do
			local a, b = (j - 1) / points * 2 - 1, j / points * 2 - 1
			local mid = (a + b) / 2
			local droop = -0.12 + 0.13 * (1 - mid * mid) - 0.05 * hash(i * 7 + j, 31)
			local ax, ay = at(a * 0.95, 0.1 * (1 - a * a) + 0.03)
			local bx, by = at(b * 0.95, 0.1 * (1 - b * b) + 0.03)
			local cx, cy = at(mid * 1.06, droop)
			local tint: Tint = if mid < -0.25 then "pineLight" elseif mid < 0.3 then "pine" else "pineDark"
			tri(ax, ay, bx, by, tx, ty, z, 1, tint)
			tri(ax, ay, bx, by, cx, cy, z, 1, tint)
			-- Snow along each point
			local sx, sy = at(mid * 0.86, 0.17 + 0.05 * hash(i + j, 32))
			tri(ax + (cx - ax) * 0.35, ay + (cy - ay) * 0.35, cx, cy, sx, sy, z + 0.03, 1, "snow")
			if detail then
				tri(bx + (cx - bx) * 0.35, by + (cy - by) * 0.35, cx, cy, sx, sy, z + 0.03, 1, "snowShade")
				-- A fold of needles
				local fx, fy = at(mid * 0.3, 0.62)
				local gx, gy = at(mid * 0.86 + 0.05, 0.28)
				local hx, hy = at(mid * 0.86 - 0.05, 0.22)
				tri(fx, fy, gx, gy, hx, hy, z + 0.02, 0.8, if mid < -0.25 then "pine" else "pineDark")
			end
		end
		-- ...and on its left shoulder
		local ax, ay = at(-0.04, 0.99)
		local bx, by = at(-0.34, 0.5)
		local cx, cy = at(-0.2, 0.56)
		tri(ax, ay, bx, by, cx, cy, z + 0.035, 1, "snow")
	end
	-- Baubles pop out on the lit tree
	for i, b in BAUBLES do
		local s = sizes[b.tier]
		local out = backOut((lit * 1.6 - 0.05 * i) / 0.35) * (if lit * 1.6 > 0.05 * i then 1 else 0)
		if s > 0.5 and out > 0 then
			local tier = TIERS[b.tier]
			local x = (0.12 * math.sin(t * 1.1 + b.tier * 0.5) * b.y + b.x * tier[3]) * k + 0.12 * k * math.sin(t * 2 + i)
			local y = (tier[1] + b.y * tier[2]) * k
			local size = b.size * out * k
			dot(x, y, 0.62, size * 2.4, 0.13, b.tint)
			dot(x, y, 0.66, size, 1, b.tint)
			dot(x - size * 0.18, y + size * 0.18, 0.7, size * 0.36, 0.7, "hot")
			line(x, y + size * 0.45, x, y + size * 0.7, 0.68, size * 0.28, 1, "goldDark")
		end
	end
	-- The string of lights winds up round it, and the tree hides the far side.
	local n = if detail then 132 else 74
	local px, py = 0, 0
	local upTo = math.floor(n * strung)
	for i = 0, upTo do
		local x, y, z = SnowGlobe.climb(i / n)
		local near = 0.72 + 0.28 * hash(i, 41)
		x *= 0.8
		y += 0.9 - 0.35 * math.sin(i * 0.8)
		z = z * 0.35
		if i > 0 and z > -0.3 then
			line(px * k, py * k, x * k, y * k, 0.85, 0.13 * k, 0.9, "goldDark")
		end
		if i % 3 == 0 and z > -0.3 then
			local new = math.clamp(1 - (upTo - i) / 14, 0, 1) -- bright as it's hung
			local blink = 0.62 + 0.38 * math.sin(t * 5 + i * 2.1)
			local on = math.max(new, 0.45 + 0.55 * lit * blink)
			local tint = LIGHTS[(i // 3) % #LIGHTS + 1]
			dot(x * k, (y - 0.2) * k, 0.9, 1.9 * k * near * (0.7 + 0.5 * on), 0.24 * on, tint)
			dot(x * k, (y - 0.2) * k, 0.95, 0.62 * k * near, 1, tint)
			dot(x * k, (y - 0.2) * k, 1.0, 0.3 * k * near, 0.85 * on, "hot")
		end
		px, py = x, y
	end
	-- The star, dull until it's lit
	local s = sizes[5]
	if s > 0.4 then
		local size = 2.5 * s * (1 + 0.5 * lit * math.exp(-3 * math.max(0, lit - 0.5)) * 0.3) * k
		local sx, sy = 0.12 * math.sin(t * 1.1 + 2.5) * k, SnowGlobe.TOP * k
		if lit > 0 then
			for i, glow in { { 13, 0.08 }, { 8.5, 0.14 }, { 5.6, 0.22 } } do
				dot(sx, sy, 1.0 + 0.02 * i, glow[1] * k * (1 + 0.06 * math.sin(t * 6 + i)), glow[2] * lit, "gold")
			end
			for i = 1, 8 do
				local a = i / 8 * TAU + 0.12 * math.sin(t * 0.8)
				local far = (if i % 2 == 0 then 9.5 else 5.6) * k * lit * (0.9 + 0.1 * math.sin(t * 7 + i))
				local nx, ny = -math.sin(a) * 0.3 * k, math.cos(a) * 0.3 * k
				tri(sx + nx, sy + ny, sx - nx, sy - ny, sx + math.cos(a) * far, sy + math.sin(a) * far, 1.1, 0.6 * lit, "warm")
			end
		end
		for i = 1, 5 do
			local a = math.pi / 2 + i / 5 * TAU
			local ox, oy = sx + math.cos(a) * size, sy + math.sin(a) * size
			for side = -1, 1, 2 do
				local b = a + side * math.pi / 5
				tri(sx, sy, ox, oy, sx + math.cos(b) * size * 0.45, sy + math.sin(b) * size * 0.45, 1.2, 1, if side > 0 then (if lit > 0.3 then "hot" else "gold") else (if lit > 0.3 then "gold" else "goldDark"))
			end
		end
	end
end

-- Presents hop out of the snow by the tree, `out` 0..1 for all of them in turn.
function SnowGlobe.presents(pen: Pen, k: number, out: number, t: number, detail: boolean)
	for i, p in PRESENTS do
		local u = (out - 0.16 * (i - 1)) / 0.45
		if u <= 0 then
			continue
		end
		local rise = backOut(u)
		local hop = if u < 1 then 2.2 * math.sin(math.pi * math.min(1, u)) else 0
		local w, h = p.w * (0.6 + 0.4 * rise), p.h * rise
		local y0 = hop + 0.15
		local z = 1.5
		local mid = (y0 + h / 2) * k
		pen.line((p.x - w / 2) * k, mid, (p.x + w / 2) * k, mid, z, h * k, 1, p.box)
		pen.line((p.x + w * 0.22) * k, mid, (p.x + w / 2) * k, mid, z + 0.03, h * k, 0.28, "coal")
		pen.line((p.x - w / 2 - 0.15) * k, (y0 + h * 0.86) * k, (p.x + w / 2 + 0.15) * k, (y0 + h * 0.86) * k, z + 0.05, h * 0.3 * k, 1, p.box)
		pen.line((p.x - 0.28) * k, mid, (p.x + 0.28) * k, mid, z + 0.08, h * 1.02 * k, 1, p.bow)
		pen.line((p.x - w / 2) * k, (y0 + h * 0.4) * k, (p.x + w / 2) * k, (y0 + h * 0.4) * k, z + 0.07, 0.4 * k, 1, p.bow)
		local top = (y0 + h * 1.01) * k
		for side = -1, 1, 2 do
			pen.tri(p.x * k, top, (p.x + side * 1.15) * k, top + 1.0 * k, (p.x + side * 1.3) * k, top + 0.1 * k, z + 0.1, 1, p.bow)
		end
	end
end

-- A snowman, `up` 0..1 out of the snow, waving.
function SnowGlobe.snowman(pen: Pen, k: number, up: number, t: number)
	if up <= 0 then
		return
	end
	local s = backOut(up)
	local x0 = 13.2
	local rock = 0.05 * math.sin(t * 3)
	local function at(x: number, y: number): (number, number)
		return (x0 + x - y * rock) * k, (y * s) * k
	end
	local function ball(x: number, y: number, size: number, z: number, tint: Tint, alpha: number?)
		local bx, by = at(x, y)
		pen.dot(bx, by, z, size * s * k, alpha or 1, tint)
	end
	local function bar(ax: number, ay: number, bx: number, by: number, z: number, width: number, tint: Tint)
		local px, py = at(ax, ay)
		local qx, qy = at(bx, by)
		pen.line(px, py, qx, qy, z, width * s * k, 1, tint)
	end
	local wave = 0.5 * math.sin(t * 7)
	bar(-1.2, 3.6, -3.2, 4.6 + wave * 0.5, 1.4, 0.24, "woodDark")
	bar(-3.2, 4.6 + wave * 0.5, -3.7 + wave, 6.4, 1.4, 0.22, "woodDark")
	bar(-3.5 + wave * 0.6, 5.8, -4.3 + wave, 6.3, 1.4, 0.16, "woodDark")
	bar(1.2, 3.5, 3.2, 2.9, 1.4, 0.24, "woodDark")
	ball(0.15, 1.4, 3.9, 1.44, "snowShade")
	ball(-0.05, 1.5, 3.6, 1.46, "snow")
	ball(0.12, 3.8, 2.9, 1.48, "snowShade")
	ball(-0.05, 3.9, 2.6, 1.5, "snow")
	ball(0.1, 5.7, 2.2, 1.52, "snowShade")
	ball(-0.05, 5.8, 1.95, 1.54, "snow")
	bar(-1.05, 4.85, 1.1, 4.85, 1.57, 0.55, "red")
	bar(0.65, 4.8, 0.95, 3.3, 1.57, 0.55, "red")
	for i = 0, 1 do
		ball(-0.1, 4.0 - 0.8 * i, 0.3, 1.58, "coal")
	end
	ball(-0.42, 6.05, 0.27, 1.6, "coal")
	ball(0.32, 6.05, 0.27, 1.6, "coal")
	local nx, ny = at(-0.05, 5.9)
	local mx, my = at(-0.05, 5.55)
	local ex, ey = at(-1.35, 5.6)
	pen.tri(nx, ny, mx, my, ex, ey, 1.62, 1, "ember")
	bar(-1.25, 6.65, 1.25, 6.65, 1.64, 0.28, "coal")
	bar(-0.8, 7.45, 0.8, 7.45, 1.63, 1.6, "coal")
	bar(-0.8, 6.98, 0.8, 6.98, 1.65, 0.36, "red")
end

-- Snow in the air. `whirl` 0..1: how hard the globe has just been shaken.
function SnowGlobe.snow(pen: Pen, k: number, wide: number, t: number, amount: number, whirl: number, spin: number, detail: boolean)
	for i = 1, if detail then 110 else 44 do
		local r1, r2, r3 = hash(i, 51), hash(i, 52), hash(i, 53)
		local v = (r1 + t * (0.055 + 0.05 * r2)) % 1
		local x = (r3 * 2 - 1) * 0.55 * wide + 1.6 * math.sin(t * (0.6 + r2) + i)
		local y = 40 * (1 - v) - 1
		local seen = math.min(1, 8 * v, 10 * (1 - v))
		if whirl > 0 then
			-- Round and round the middle of the glass
			local a = r1 * TAU + spin * (0.6 + 0.8 * r2)
			local far = (3 + 18 * r3 ^ 0.6)
			x += (math.cos(a) * far - x) * whirl
			y += (SnowGlobe.MIDDLE + math.sin(a) * far * 0.8 - y) * whirl
			seen += (1 - seen) * whirl
		end
		local size = (0.18 + 0.34 * r2) * (if i % 5 == 0 then 1.5 else 1)
		pen.dot(x * k, y * k, if i % 3 == 0 then -2.6 else 2.4 + 0.5 * r3, size * k, amount * seen * (if i % 3 == 0 then 0.5 else 0.9), "snow")
	end
end

-- The glass and the room round it. `close` 0..1: the view closes down from everything to
-- just what's in the globe, `z` the depth of the glass; `set` 0..1: the stand is there and the light catches the glass.
function SnowGlobe.globe(pen: Pen, k: number, close: number, set: number, z: number, detail: boolean)
	if close <= 0 then
		return
	end
	local radius = (SnowGlobe.RADIUS + 60 * (1 - close) ^ 1.6) * k
	local cy = SnowGlobe.MIDDLE * k
	-- The dark outside is slabs laid round the circle.
	local n = if detail then 56 else 36
	local deep = 150
	for i = 1, n do
		local a = i / n * TAU
		local mid = radius + deep / 2
		local wide = 2 * (radius + deep) * math.tan(math.pi / n) + 0.1
		-- Crosswise: `line` runs outwards, so its width is the slab's long side.
		local c, s = math.cos(a), math.sin(a)
		pen.line(c * radius, cy + s * radius, c * (mid + deep / 2), cy + s * (mid + deep / 2), z, wide, math.min(1, close * 4), "room")
	end
	if set <= 0 then
		return
	end
	local drop = (1 - set) * -16
	local base = SnowGlobe.MIDDLE - SnowGlobe.RADIUS
	local function slab(y0: number, y1: number, w0: number, w1: number, depth: number, tint: Tint, alpha: number?)
		-- A slice of the stand: w0 wide at the bottom, w1 at the top
		y0 += drop
		y1 += drop
		pen.tri(-w0 * k, y0 * k, w0 * k, y0 * k, w1 * k, y1 * k, depth, alpha or 1, tint)
		pen.tri(-w0 * k, y0 * k, w1 * k, y1 * k, -w1 * k, y1 * k, depth, alpha or 1, tint)
	end
	pen.line(-150, (base - 24) * k, 150, (base - 24) * k, z + 0.3, 38.6 * k, set, "woodDark")
	pen.line(-150, (base - 4.8) * k, 150, (base - 4.8) * k, z + 0.32, 0.3 * k, set * 0.8, "wood")
	slab(base - 6.6, base - 4.6, 17.4, 16.6, z + 0.5, "wood")
	slab(base - 4.6, base - 3.9, 16.9, 16.9, z + 0.55, "gold")
	slab(base - 3.9, base + 2.6, 15.8, 12.6, z + 0.5, "wood")
	slab(base - 3.9, base + 2.6, 15.8, 12.6, z + 0.52, "woodDark", 0.25)
	slab(base + 2.4, base + 3.3, 13.4, 13.4, z + 0.55, "gold")
	slab(base + 2.4, base + 2.7, 13.4, 13.4, z + 0.57, "goldDark")
	slab(base - 4.6, base - 4.35, 16.9, 16.9, z + 0.57, "goldDark")
	-- The light runs down the left of it, and a gold star sits on the front.
	pen.tri(-13.2 * k, (base - 3.7 + drop) * k, -11.4 * k, (base - 3.7 + drop) * k, -10.6 * k, (base + 2.3 + drop) * k, z + 0.54, 1, "woodLight")
	local sy = (base - 0.6 + drop) * k
	for i = 1, 5 do
		local a = math.pi / 2 + i / 5 * TAU
		for side = -1, 1, 2 do
			local b = a + side * math.pi / 5
			pen.tri(0, sy, math.cos(a) * 2.1 * k, sy + math.sin(a) * 2.1 * k, math.cos(b) * 0.95 * k, sy + math.sin(b) * 0.95 * k, z + 0.6, 1, if side > 0 then "gold" else "goldDark")
		end
	end
	for side = -1, 1, 2 do -- holly either side of it
		for j = 0, 1 do
			local x, y = side * (4.4 + 2.2 * j), base - 0.6 + drop
			pen.tri((x - 1.2) * k, y * k, (x + 1.2) * k, y * k, x * k, (y + 0.75) * k, z + 0.6, 1, "green")
			pen.tri((x - 1.2) * k, y * k, (x + 1.2) * k, y * k, x * k, (y - 0.75) * k, z + 0.6, 1, "pine")
		end
		pen.dot(side * 5.5 * k, (base - 0.6 + drop) * k, z + 0.62, 0.8 * k, 1, "red")
	end
	-- The glass: a bright edge, a soft inner one and the window's reflection
	local r = SnowGlobe.RADIUS * k
	Ink.ring(pen.line, 0, cy, z + 0.4, r, r, 0, 0.28 * k, 0.75 * set, "glass", 64, -0.95, math.pi + 0.95)
	Ink.ring(pen.line, 0, cy, z + 0.38, r - 0.7 * k, r - 0.7 * k, 0, 1.2 * k, 0.1 * set, "glass", 48, -0.95, math.pi + 0.95)
	Ink.ring(pen.line, 0, cy, z + 0.36, r - 1.9 * k, r - 1.9 * k, 0, 1.2 * k, 0.045 * set, "glass", 48, -0.95, math.pi + 0.95)
	Ink.ring(pen.line, 0, cy, z + 0.42, r - 2.6 * k, r - 2.6 * k, 0, 0.75 * k, 0.55 * set, "hot", 14, math.pi * 0.72, math.pi * 0.9)
	Ink.ring(pen.line, 0, cy, z + 0.42, r - 2.6 * k, r - 2.6 * k, 0, 0.75 * k, 0.55 * set, "hot", 3, math.pi * 0.67, math.pi * 0.695)
	Ink.ring(pen.line, 0, cy, z + 0.42, r - 2.2 * k, r - 2.2 * k, 0, 0.4 * k, 0.25 * set, "gold", 10, -math.pi * 0.16, -math.pi * 0.02)
end

-- Christmas lights out of focus in the room outside.
function SnowGlobe.room(pen: Pen, k: number, set: number, t: number, detail: boolean)
	if set <= 0 then
		return
	end
	for i = 1, if detail then 46 else 18 do
		local a, far = hash(i, 61) * TAU, 1.12 + 0.95 * hash(i, 62)
		local x, y = math.cos(a) * far * SnowGlobe.RADIUS * 1.75, SnowGlobe.MIDDLE + math.sin(a) * far * SnowGlobe.RADIUS
		if y > -7 and (x * x + (y - SnowGlobe.MIDDLE) ^ 2) > (SnowGlobe.RADIUS + 3.5) ^ 2 then
			local lit = 0.5 + 0.5 * math.sin(t * (0.6 + hash(i, 63)) + i * 2)
			local size = 2.4 + 4 * hash(i, 64)
			local tint = LIGHTS[i % #LIGHTS + 1]
			pen.dot(x * k, y * k, SnowGlobe.ROOM_Z + 0.1 + 0.004 * i, size * k, set * (0.07 + 0.13 * lit), tint)
			pen.dot(x * k, y * k, SnowGlobe.ROOM_Z + 0.1 + 0.004 * i + 0.002, size * 0.82 * k, set * (0.05 + 0.1 * lit), tint)
		end
	end
end

return SnowGlobe
