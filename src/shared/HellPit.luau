--!strict
-- The pit Krampus drags you down in the Naughty List win animation (client/WinNaughty), cut
-- open so you can see in: a shaft through dark rock, and the burning cavern at the bottom of
-- it, with a slab of rock over a lake of lava. Pure: draws with a pen (shared/Paint).
-- (0, 0) is the middle of the pit's mouth, on the road; the slab's top is `depth` below it.

local Ink = require("./Ink")
local Paint = require("./Paint")

type Pen = Paint.Pen
type Tint = Paint.Tint

export type Pit = {
	k: number, -- size: studs to a unit
	half: number, -- half the width of the shaft
	depth: number,
}

local HellPit = {}

HellPit.PAINTS = {
	rock = { 0.115, 0.045, 0.055 },
	rockDark = { 0.035, 0.014, 0.024 },
	heat1 = { 0.03, 0.008, 0.02 },
	heat2 = { 0.075, 0.012, 0.025 },
	heat3 = { 0.14, 0.018, 0.028 },
	heat4 = { 0.23, 0.028, 0.03 },
	heat5 = { 0.38, 0.055, 0.03 },
	heat6 = { 0.6, 0.12, 0.03 },
	heat7 = { 0.86, 0.27, 0.04 },
	heat8 = { 1, 0.62, 0.2 },
} :: { [Tint]: { number } }

local HEAT: { Tint } = { "heat1", "heat2", "heat3", "heat4", "heat5", "heat6", "heat7", "heat8" }
local FAR = 170 -- studs to either side that are covered
local HALF = 13 -- the shaft's half width, in units
local ROOF = 46 -- the cavern's roof is this far over the slab
local LAKE = 8 -- the lava is this far under it
local SLAB = 13.5 -- half its width
local Z_BACK, Z_WALL, Z_LAKE, Z_SLAB = -7.4, 1.3, -2.7, 1.2

-- The slab, clockwise from its top left corner.
local STONE = { -SLAB, -0.1, -8, 0, 0, 0, 8, 0, SLAB, -0.1, SLAB - 1.4, -1.9, 9.6, -2.4, 6.4, -4.6, 2.2, -3.9, -1.2, -6.2, -4.4, -4.1, -8.2, -3.6, -SLAB + 2.2, -2.1 }
local STONE_CUTS = Paint.triangles(STONE)

local hash = Ink.hash

function HellPit.new(k: number, depth: number): Pit
	return { k = k, half = HALF * k, depth = depth }
end

-- How far under the road the lava's surface is.
function HellPit.lake(p: Pit): number
	return p.depth + LAKE * p.k
end

-- Everything that never moves. Draw it once.
function HellPit.still(pen: Pen, p: Pit, detail: boolean)
	local k, half, depth = p.k, p.half, p.depth
	local line, tri = pen.line, pen.tri
	local roof = -depth + ROOF * k
	local lake = -HellPit.lake(p)

	-- The shaft gets hotter on the way down.
	local bands = 10
	for i = 1, bands do
		local y0, y1 = roof * (i - 1) / bands, roof * i / bands
		line(-half - 2, (y0 + y1) / 2, half + 2, (y0 + y1) / 2, Z_BACK, math.abs(y1 - y0) + 0.1, 1, HEAT[1 + i // 2])
	end
	-- Rock either side of it, with ledges sticking out.
	local ledge = 7 * k
	local count = math.ceil(-roof / ledge)
	for side = -1, 1, 2 do
		line(side * half, roof / 2, side * FAR, roof / 2, Z_WALL, -roof, 1, "rockDark")
		for i = 1, count do
			local y0, y1 = -(i - 1) * ledge, -i * ledge
			local seed = i + (if side > 0 then 50 else 0)
			local out = (0.6 + 2.6 * hash(seed, 1)) * k * math.min(1, i / 2)
			local mid = y0 + (y1 - y0) * (0.25 + 0.5 * hash(seed, 2))
			tri(side * half, y0, side * half, y1, side * (half - out), mid, Z_WALL, 1, "rockDark")
			tri(side * (half + 0.2), y0, side * (half - out), mid, side * (half + (1 + 3 * hash(seed, 3)) * k), mid - 0.6 * k, Z_WALL + 0.05, 1, "rock")
			if detail or i % 3 == 0 then
				-- Seams in the rock, glowing hotter further down
				local sx, sy = side * (half + (3 + 9 * hash(seed, 4)) * k), mid - 2 * k * hash(seed, 5)
				tri(sx, sy, sx + side * (4 + 8 * hash(seed, 6)) * k, sy + 1.4 * k * (hash(seed, 7) - 0.3), sx + side * 3 * k, sy - (0.8 + 1.4 * hash(seed, 8)) * k, Z_WALL + 0.05, 1, "rock")
				local deep = i / count
				if deep > 0.35 then
					Ink.sliver(line, side * half, mid - k, side * (half + (4 + 12 * deep * hash(seed, 9)) * k), mid - (1 + 3 * hash(seed, 10)) * k, Z_WALL + 0.1, 0.45 * k * deep, 1, if deep > 0.7 then "heat7" else "heat6", 4, k)
				end
			end
		end
	end

	-- The cavern: from the dark under the roof down to the glow over the lake.
	local tall = roof - lake
	local steps = { 0.0, 0.2, 0.38, 0.55, 0.7, 0.82, 0.91, 1 }
	for i = 1, 7 do
		local y0, y1 = roof - tall * steps[i], roof - tall * steps[i + 1]
		line(-FAR, (y0 + y1) / 2, FAR, (y0 + y1) / 2, Z_BACK - 0.1, y0 - y1 + 0.1, 1, HEAT[i])
	end
	for layer = 1, 3 do
		-- Spires out of the lake and teeth from the roof, darker as they come nearer.
		local tint: Tint = if layer == 1 then "heat5" elseif layer == 2 then "heat3" else "heat1"
		local z = Z_BACK + 0.6 * layer
		local wideness = math.max(78 * k, 95) -- to past the edges of the screen, whatever the size
		local n = math.round((if detail then 13 else 7) * wideness / (78 * k))
		for i = 1, n do
			local x = ((i - 0.5) / n * 2 - 1) * wideness + (hash(i, 20 + layer) - 0.5) * 9 * k
			local open = math.clamp(math.abs(x) / (26 * k) - 0.25, 0.12, 1) -- lower behind Krampus
			local up = (9 + 5 * layer) * (0.5 + hash(i, 30 + layer)) * k * open
			local wide = (3.4 + 3 * hash(i, 40 + layer)) * k
			local tip = x + (hash(i, 50 + layer) - 0.5) * 3 * k
			tri(x - wide, lake - k, x + wide, lake - k, tip, lake + up, z, 1, tint)
			if layer < 3 or math.abs(x) > 18 * k then
				local down = (6 + 7 * layer) * (0.4 + hash(i, 60 + layer)) * k * (0.35 + 0.65 * open)
				tri(x - wide * 1.1, roof + 0.1, x + wide * 1.1, roof + 0.1, tip + 2 * k, roof - down, z + 0.05, 1, if layer == 1 then "heat3" elseif layer == 2 then "heat2" else "heat1")
			end
		end
	end
	-- The roof of it, solid rock with the shaft coming through
	for side = -1, 1, 2 do
		tri(side * half, roof + 0.2, side * FAR, roof + 0.2, side * FAR, roof - 22 * k, Z_WALL, 1, "rockDark")
		tri(side * (half - 1.5 * k), roof + 3 * k, side * (half + 9 * k), roof + 2 * k, side * (half + 3 * k), roof - 6 * k, Z_WALL, 1, "rockDark")
	end

	-- The lake: a blazing edge over deeper and deeper orange
	local y = lake
	for i, thick in { 0.5, 1.5, 3, 5, 40 } do
		line(-FAR, y - thick * k / 2, FAR, y - thick * k / 2, Z_LAKE, thick * k + 0.05, 1, HEAT[9 - i])
		y -= thick * k
	end
end

-- The slab, tipped by `tilt` and `dy` studs out of its place.
function HellPit.slab(pen: Pen, p: Pit, dy: number, tilt: number, t: number, detail: boolean)
	local k = p.k
	local c, s = math.cos(tilt), math.sin(tilt)
	local function at(x: number, y: number): (number, number)
		return (x * c - y * s) * k, -p.depth + dy + (x * s + y * c) * k
	end
	Paint.fill(pen, STONE, STONE_CUTS, at, Z_SLAB, 1, "rockDark")
	Paint.ribbon(pen, { -SLAB + 0.6, -0.35, 0.1, -6, -0.75, 0.6, 1, -0.6, 0.5, 7, -0.8, 0.65, SLAB - 0.6, -0.35, 0.1 }, at, Z_SLAB + 0.05, 1, "rock")
	-- Lit from below
	for i = 11, #STONE // 2 * 2 - 1, 2 do
		local x0, y0 = STONE[i], STONE[i + 1]
		local x1, y1 = STONE[(i + 1) % #STONE + 1], STONE[(i + 2) % #STONE + 1]
		local ax, ay = at(x0, y0)
		local bx, by = at(x1, y1)
		pen.line(ax, ay, bx, by, Z_SLAB + 0.08, 0.28 * k, 1, "heat7")
	end
	local glow = 0.6 + 0.4 * math.sin(t * 2.2)
	for i = 1, if detail then 6 else 3 do
		local x = (i / 7 * 2 - 1) * SLAB + 1
		local ax, ay = at(x, -0.5 - hash(i, 71))
		local bx, by = at(x + 3 * (hash(i, 72) - 0.5), -2.2 - 1.2 * hash(i, 73))
		Ink.sliver(pen.line, ax, ay, bx, by, Z_SLAB + 0.1, 0.4 * k, glow, "ember", 4, 0.5 * k)
	end
end

-- The mouth of the pit, `open` (0..1) of the way open: the rock that still covers it, and its
-- glowing edges.
function HellPit.mouth(pen: Pen, p: Pit, open: number, alpha: number)
	local k, half = p.k, p.half
	local gap = half * open
	local deep = 44 * k -- as far down as you can see from the road
	for side = -1, 1, 2 do
		if gap < half - 0.05 then
			-- Each half slides away into the wall
			pen.line(side * gap, -deep / 2, side * (half + 0.5), -deep / 2, Z_WALL + 0.12, deep, alpha, "rockDark")
			for i = 1, 6 do
				local y = -(i - 0.5) / 6 * deep
				local out = math.min((0.8 + 1.6 * hash(i, 80 + side)) * k, gap)
				pen.tri(side * gap, y + 3.6 * k, side * gap, y - 3.6 * k, side * (gap - out), y, Z_WALL + 0.12, alpha, "rockDark")
			end
		end
		if open > 0 then
			local hot = 1 - 0.6 * open
			Ink.sliver(pen.line, side * gap, 0.2, side * (gap + 0.6 * k), -26 * k, Z_WALL + 0.2, 0.7 * k * hot, hot, "ember", 8, 0.8 * k * side)
			Ink.sliver(pen.line, side * gap, 0.2, side * (gap + 5 * k), -5 * k, Z_WALL + 0.2, 0.4 * k, hot, "eye", 5, -0.8 * k * side)
		end
	end
end

-- What moves down in the cavern: light on the lake, bubbles, falls of lava, embers and chains.
function HellPit.alive(pen: Pen, p: Pit, t: number, rage: number, detail: boolean)
	local k = p.k
	local lake = -HellPit.lake(p)
	local line = pen.line
	for i = 1, if detail then 22 else 10 do
		local x = ((hash(i, 90) + t * (0.004 + 0.008 * hash(i, 91))) % 1 * 2 - 1) * 74 * k
		local y = lake - (0.8 + 9 * hash(i, 92) ^ 1.5) * k
		local wide = (3 + 7 * hash(i, 93)) * k
		local lit = 0.35 + 0.35 * math.sin(t * (1 + hash(i, 94)) + i)
		Ink.sliver(line, x - wide, y, x + wide, y, Z_LAKE + 0.1, (0.3 + 0.4 * hash(i, 95)) * k, lit * math.clamp(4 - math.abs(x) / (20 * k), 0, 1), if i % 3 == 0 then "heat8" else "heat7", 5, 0.4 * k)
	end
	for i = 1, if detail then 9 else 4 do -- bubbles swell on it and pop
		local age = t * (0.5 + 0.4 * hash(i, 96)) + hash(i, 97)
		local u, round = age % 1, math.floor(age)
		local x = (hash(i, 98 + round) * 2 - 1) * 55 * k
		if u < 0.7 then
			pen.dot(x, lake - 0.2 * k, Z_LAKE - 0.1, 3 * k * (0.4 + 0.8 * hash(i, 99)) * (u / 0.7) ^ 0.6, 1, "heat7")
		else
			local v = (u - 0.7) / 0.3
			for j = -1, 1 do
				local bx, by = x + j * 2.4 * k * v, lake + (6 - 2 * math.abs(j)) * k * v * (1 - v)
				pen.dot(bx, by, Z_LAKE - 0.1, 0.8 * k * (1 - v), 1, "heat8")
			end
		end
	end
	-- Lava pouring down the back wall
	for i, fall in { { -39, 4.2, 30 }, { 45, 3.2, 36 }, { -63, 3, 26 } } do
		local x, wide, high = fall[1] * k, fall[2] * k, fall[3] * k
		if i == 3 and not detail then
			break
		end
		line(x, lake, x, lake + high, -6.4, wide * 1.5, 1, "heat6")
		line(x, lake, x, lake + high, -6.35, wide, 1, "heat7")
		for j = 1, if detail then 5 else 2 do
			local v = (t * (0.5 + 0.2 * hash(j, i)) + hash(j, 10 + i)) % 1
			local fx = x + (hash(j, 20 + i) - 0.5) * wide * 0.7
			Ink.sliver(line, fx, lake + high * (1 - v) + 5 * k, fx, lake + math.max(0, high * (1 - v) - 5 * k), -6.3, 0.6 * k, math.min(1, 4 * v), "heat8", 4)
		end
		pen.dot(x, lake, -6.25, wide * (2.2 + 0.2 * math.sin(t * 9 + i)), 0.5, "heat8")
	end
	-- Chains hanging from the roof
	for i, c in { { -31, 26 }, { 33, 21 }, { -50, 33 }, { 56, 28 } } do
		if i <= 2 or detail then
			local x = c[1] * k
			local top = -p.depth + 40 * k
			Paint.chain(pen, x, top, x + 1.6 * k * math.sin(t * 0.9 + i), top - c[2] * k, 0, 1.7 * k, -4.8 + 0.1 * i, 1, false)
		end
	end
	-- Embers
	for i = 1, if detail then 46 else 18 do
		local v = (t * (0.13 + 0.16 * hash(i, 41)) * (1 + 0.8 * rage) + hash(i, 42)) % 1
		local x = (hash(i, 43) * 2 - 1) * 58 * k + (2 + 3 * hash(i, 45)) * k * math.sin(t * 1.3 + i)
		local y = lake + 42 * k * v
		local size = (0.22 + 0.34 * hash(i, 44)) * k
		line(x, y, x + 0.4 * k * math.cos(t * 3 + i), y + size * 1.6, if i % 4 == 0 then 3 else -3.4, size, math.sin(math.pi * v), if i % 3 == 0 then "hot" else "ember")
	end
end

return HellPit
