--!strict
-- The little things rides' auras are made of (shared/RideAura): maple leaves, petals, stars,
-- rings. Each is one flat mesh, folded a little so it catches the light as it turns over.
--
-- They are drawn in shades of white, so one mesh does for every colour: the part's own colour
-- is multiplied in. Sizes are for a shape 1 stud from its middle to its edge. Pure maths, so
-- it can be tested headless; client/AuraModels makes the MeshParts.

local MeshKit = require("./MeshKit")

export type Name =
	"leaf" -- five toothed lobes, tip to the right, stem to the left
	| "petal" -- a cherry blossom's, with a notch in its tip
	| "star" -- a four-pointed twinkle
	| "gem"
	| "flame"
	| "crescent"
	| "globe" -- a planet, lit from above
	| "saturn" -- one with a ring, its ring reaching 1 stud out
	| "bubble"
	| "jelly" -- a jellyfish's bell, seen from the side, its top up
	| "arms" -- what hangs from it
	| "bolt"
	| "cloud" -- a thundercloud cut out of paper, flat underneath
	| "lining" -- what shows round the edge of that cloud
	| "fork" -- lightning with a side branch, from its top to its foot
	| "candy" -- a five-armed icing star
	| "feather" -- a peacock's, its eye towards the tip; tip to the right
	| "note" -- two quavers under one beam
	| "slash" -- the glint of a blade, pointed at both ends
	| "flake" -- a snowflake
	| "shard" -- a crystal, its point to the right
	| "swoosh" -- a tapering streak three fifths of the way round a circle, its head at angle 0
	| "ring" -- a hair-thin circle
	| "wreath" -- a circle of light with maple leaves round it
	| "dial" -- a circle of short dashes inside a thin one
	| "rays" -- the light behind it all
	| "emblem" -- one big maple leaf, in outline
	| "arcstone" -- a fifth of a carved stone wheel, round the wheel's middle
	| "arcsign" -- the gold let into it
	| "block" -- a cut stone, a little narrower at the bottom
	| "blocksign" -- the square spiral carved into that
	| "chunk" -- a piece broken off

export type Shape = {
	mesh: MeshKit.Mesh, -- round its own middle
	at: { number }, -- where that middle is
	size: { number },
}

local AuraShapes = {}

AuraShapes.NAMES = {
	"leaf", "petal", "star", "gem", "flame", "crescent", "globe", "saturn", "bubble", "bolt", "candy", "swoosh", "ring", "wreath", "dial", "rays", "emblem", "cloud", "lining", "fork", "feather", "note", "slash", "jelly", "arms", "flake", "shard",
	"arcstone", "arcsign", "block", "blocksign", "chunk",
} :: { Name }

local PI, TAU = math.pi, 2 * math.pi

type P = { number } -- x, y and how far it is folded towards you

-- A triangle, seen from both sides.
local function tri(m: MeshKit.Mesh, a: P, b: P, c: P, tone: number, tipTone: number?)
	local first = #m.pos // 3
	for i, p in { a, b, c } do
		table.insert(m.pos, p[1])
		table.insert(m.pos, p[2])
		table.insert(m.pos, p[3] or 0)
		local v = if i == 1 and tipTone then tipTone else tone
		for _ = 1, 3 do
			table.insert(m.col, v)
		end
	end
	for _, i in { 1, 2, 3, 1, 3, 2 } do
		table.insert(m.tri, first + i)
	end
end

local function quad(m: MeshKit.Mesh, a: P, b: P, c: P, d: P, tone: number)
	tri(m, a, b, c, tone)
	tri(m, a, c, d, tone)
end

local function polar(r: number, a: number, z: number?): P
	return { r * math.cos(a), r * math.sin(a), z or 0 }
end

-- A band between two radii, `from`..`to` round it; its width may change on the way.
local function band(m: MeshKit.Mesh, from: number, to: number, steps: number, edge: (u: number) -> (number, number), tone: number)
	for i = 1, steps do
		local u, v = (i - 1) / steps, i / steps
		local a, b = from + (to - from) * u, from + (to - from) * v
		local r0, r1 = edge(u)
		local q0, q1 = edge(v)
		quad(m, polar(r0, a), polar(r1, a), polar(q1, b), polar(q0, b), tone)
	end
end

-- A maple leaf's lobes: which way each points and how long it is. They are broad and have a
-- tooth on each side: slim plain ones look like another plant altogether.
local LOBES = { { -1.95, 0.56 }, { -0.92, 0.93 }, { 0, 1 }, { 0.92, 0.93 }, { 1.95, 0.56 } }
local VALLEY = 0.4 -- how deep it is cut between them
local BASE = { 0.2, 2.75 } -- where the stem goes in: how far out, and which way

-- Its edge, as lobes: valley, tooth, notch, tip, notch, tooth, valley.
local TIP = 4
local function lobes(): { { P } }
	local list = {}
	for i, l in LOBES do
		local a, r = l[1], l[2]
		local first, last = i == 1, i == #LOBES
		table.insert(list, {
			if first then polar(BASE[1], -BASE[2], 0.02) else polar(VALLEY, (LOBES[i - 1][1] + a) / 2, 0.02),
			polar(0.7 * r, a - 0.31, -0.04),
			polar(0.66 * r, a - 0.17, 0),
			polar(r, a, -0.16),
			polar(0.66 * r, a + 0.17, 0),
			polar(0.7 * r, a + 0.31, -0.04),
			if last then polar(BASE[1], BASE[2], 0.02) else polar(VALLEY, (LOBES[i + 1][1] + a) / 2, 0.02),
		})
	end
	return list
end

local STEM: { P } = { { -0.1, 0.025, 0 }, { -0.1, -0.025, 0 }, { -0.74, -0.1, -0.05 }, { -0.76, -0.05, -0.05 } }

-- At (x, y), turned by `angle`, `size` long. Each lobe is lighter on one side of its vein.
local function leaf(m: MeshKit.Mesh, x: number, y: number, angle: number, size: number)
	local c, s = math.cos(angle) * size, math.sin(angle) * size
	local function at(p: P): P
		return { x + p[1] * c - p[2] * s, y + p[1] * s + p[2] * c, p[3] * size }
	end
	local middle = at({ 0, 0, 0.1 })
	for _, l in lobes() do
		local vein = at({ l[TIP][1] * 0.6, l[TIP][2] * 0.6, 0.05 })
		local tip = at(l[TIP])
		for side = -1, 1, 2 do
			local tone = if side == -1 then 0.68 else 1
			local notch, tooth, valley = at(l[TIP + side]), at(l[TIP + 2 * side]), at(l[TIP + 3 * side])
			tri(m, middle, valley, tooth, tone)
			tri(m, middle, tooth, notch, tone)
			tri(m, middle, notch, vein, tone)
			tri(m, vein, notch, tip, tone)
		end
	end
	quad(m, at(STEM[1]), at(STEM[2]), at(STEM[3]), at(STEM[4]), 0.75)
end

-- A line of light through `points`, `half` wide either side, square at its corners.
local function outline(m: MeshKit.Mesh, points: { P }, half: number, tone: number)
	local n = #points
	local function away(i: number): (number, number)
		local a, b, c = points[(i - 2) % n + 1], points[i], points[i % n + 1]
		local ux, uy = b[1] - a[1], b[2] - a[2]
		local vx, vy = c[1] - b[1], c[2] - b[2]
		local u, v = math.sqrt(ux * ux + uy * uy), math.sqrt(vx * vx + vy * vy)
		local nx, ny = -uy / u - vy / v, ux / u + vx / v
		local k = math.max(math.sqrt(nx * nx + ny * ny), 0.7) -- sharp tips aren't drawn out
		return nx / k * half * math.min(2 / k, 1.8), ny / k * half * math.min(2 / k, 1.8)
	end
	for i = 1, n do
		local j = i % n + 1
		local p, q = points[i], points[j]
		local px, py = away(i)
		local qx, qy = away(j)
		quad(m, { p[1] + px, p[2] + py, 0 }, { p[1] - px, p[2] - py, 0 }, { q[1] - qx, q[2] - qy, 0 }, { q[1] + qx, q[2] + qy, 0 }, tone)
	end
end

-- A star of `points` tips whose sides curve in to `waist`, half of each tip in the shade.
local function star(m: MeshKit.Mesh, points: number, waist: number, shade: number, short: number?)
	for i = 1, points do
		local a = (i - 1) / points * TAU
		local r = if short and i % 2 == 0 then short else 1
		local tip = polar(r, a, -0.05)
		tri(m, { 0, 0, 0.1 }, polar(waist, a - PI / points), tip, shade)
		tri(m, { 0, 0, 0.1 }, tip, polar(waist, a + PI / points), 1)
	end
end

local DRAW: { [string]: (m: MeshKit.Mesh) -> () } = {}

function DRAW.leaf(m)
	leaf(m, 0, 0, 0, 1)
end

function DRAW.petal(m)
	local edge: { P } = { { -0.8, 0, 0 }, { -0.42, 0.3, -0.1 }, { 0.08, 0.5, -0.16 }, { 0.55, 0.42, -0.12 }, { 0.86, 0.17, -0.04 }, { 0.62, 0, 0.1 } }
	for side = -1, 1, 2 do
		for i = 1, #edge - 1 do
			local a, b = edge[i], edge[i + 1]
			tri(m, { 0, 0, 0.12 }, { a[1], a[2] * side, a[3] }, { b[1], b[2] * side, b[3] }, if side == 1 then 1 else 0.74)
		end
	end
end

function DRAW.star(m)
	star(m, 4, 0.13, 1, 0.62)
end

function DRAW.candy(m)
	star(m, 5, 0.44, 0.76)
end

function DRAW.feather(m)
	local edge: { P } = { { -0.45, 0, 0 }, { -0.1, 0.13, -0.03 }, { 0.3, 0.32, -0.08 }, { 0.62, 0.34, -0.08 }, { 0.86, 0.2, -0.04 }, { 1, 0, 0 } }
	for side = -1, 1, 2 do
		for i = 1, #edge - 1 do
			local a, b = edge[i], edge[i + 1]
			tri(m, { 0.5, 0, 0.05 }, { a[1], a[2] * side, a[3] }, { b[1], b[2] * side, b[3] }, if side == 1 then 0.8 else 0.62)
		end
	end
	quad(m, { -1, 0.012, 0 }, { -1, -0.012, 0 }, { -0.1, -0.03, 0.01 }, { -0.1, 0.03, 0.01 }, 0.9)
	-- The eye: a bright ring with a dark middle, on both faces.
	for face = -1, 1, 2 do
		for i = 1, 12 do
			local a, b = i / 12 * TAU, (i + 1) / 12 * TAU
			local function at(r: number, u: number, z: number): P
				return { 0.55 + r * math.cos(u), 0.85 * r * math.sin(u), face * z }
			end
			tri(m, at(0, a, 0.1), at(0.23, a, 0.1), at(0.23, b, 0.1), 1)
			tri(m, at(0, a, 0.12), at(0.13, a, 0.12), at(0.13, b, 0.12), 0.25)
		end
	end
end

function DRAW.note(m)
	for side = -1, 1, 2 do
		local x, y = 0.42 * side - 0.16, -0.62 + 0.1 * side
		for i = 1, 14 do -- the head, a leaning oval
			local a, b = i / 14 * TAU, (i + 1) / 14 * TAU
			local function at(u: number): P
				local c, s = 0.26 * math.cos(u), 0.18 * math.sin(u)
				return { x + 0.94 * c - 0.34 * s, y + 0.34 * c + 0.94 * s, 0 }
			end
			tri(m, { x, y, 0.05 }, at(a), at(b), 1)
		end
		quad(m, { x + 0.18, y, 0 }, { x + 0.26, y, 0 }, { x + 0.26, y + 1.2, 0 }, { x + 0.18, y + 1.2, 0 }, 0.85)
	end
	quad(m, { -0.4, 0.28, 0 }, { 0.52, 0.48, 0 }, { 0.52, 0.72, 0 }, { -0.4, 0.52, 0 }, 1)
end

function DRAW.slash(m)
	-- Nearly straight, with a belly on one side like a sword's curve.
	for i = 1, 12 do
		local u, v = (i - 1) / 12, i / 12
		local function edge(w: number): (P, P)
			local x, bow = 2 * w - 1, 0.22 * math.sin(PI * w)
			return { x, bow, 0 }, { x, bow - 0.13 * math.sin(PI * w) ^ 1.3 - 0.003, 0 }
		end
		local a, b = edge(u)
		local c, d = edge(v)
		quad(m, a, b, d, c, 1)
	end
end

function DRAW.gem(m)
	-- A cut stone: a crown on top, a point below, a shade for each facet.
	local top, bottom = 0.5, -0.95
	local xs = { -0.72, -0.26, 0.26, 0.72 }
	local tones = { 0.7, 1, 0.82 }
	for i = 1, 3 do
		tri(m, { 0, bottom, 0 }, { xs[i + 1], 0.12, 0.05 }, { xs[i], 0.12, 0.05 }, tones[i] * 0.86)
	end
	quad(m, { -0.72, 0.12, 0.05 }, { -0.26, 0.12, 0.05 }, { -0.12, top, 0 }, { -0.42, top, 0 }, 0.9)
	quad(m, { -0.26, 0.12, 0.05 }, { 0.26, 0.12, 0.05 }, { 0.12, top, 0 }, { -0.12, top, 0 }, 0.78)
	quad(m, { 0.26, 0.12, 0.05 }, { 0.72, 0.12, 0.05 }, { 0.42, top, 0 }, { 0.12, top, 0 }, 1)
end

function DRAW.flame(m)
	-- Its tip is up and leans over.
	local left: { P } = { { 0, -0.7, 0 }, { -0.38, -0.42, 0 }, { -0.42, -0.02, 0 }, { -0.2, 0.42, 0 }, { 0.12, 1, 0 } }
	local right: { P } = { { 0, -0.7, 0 }, { 0.38, -0.42, 0 }, { 0.42, -0.05, 0 }, { 0.26, 0.36, 0 }, { 0.12, 1, 0 } }
	for i = 1, 4 do
		tri(m, { 0, -0.2, 0.1 }, left[i], left[i + 1], 0.72)
		tri(m, { 0, -0.2, 0.1 }, right[i], right[i + 1], 1)
	end
end

function DRAW.crescent(m)
	band(m, PI - 2.2, PI + 2.2, 22, function(u)
		return 1 - 0.46 * math.sin(PI * u) ^ 1.2 - 0.005, 1
	end, 1)
end

-- A ball with soft bands of cloud on it, bright towards the light and dark on its far side.
local function globe(m: MeshKit.Mesh, size: number)
	local rings, steps = 5, 20
	for i = 1, rings do
		local r0, r1 = (i - 1) / rings, i / rings
		for k = 1, steps do
			local a, b = (k - 1) / steps * TAU, k / steps * TAU
			local r, mid = (r0 + r1) / 2, (a + b) / 2
			local x, y = r * math.cos(mid), r * math.sin(mid)
			local lit = math.clamp(0.42 * x + 0.62 * y + 0.62 * math.sqrt(1 - r * r), 0, 1)
			local tone = (0.3 + 0.7 * lit) * (if math.floor((y + 0.12 * x) * 4.5) % 2 == 0 then 1 else 0.86)
			local z0, z1 = 0.3 * math.sqrt(1 - r0 * r0) * size, 0.3 * math.sqrt(1 - r1 * r1) * size
			if i == 1 then
				tri(m, { 0, 0, z0 }, polar(r1 * size, a, z1), polar(r1 * size, b, z1), tone)
			else
				quad(m, polar(r0 * size, a, z0), polar(r1 * size, a, z1), polar(r1 * size, b, z1), polar(r0 * size, b, z0), tone)
			end
		end
	end
end

function DRAW.globe(m)
	globe(m, 1)
end

function DRAW.saturn(m)
	globe(m, 0.54)
	-- The ring leans over: its far half goes behind the ball.
	local steps, flat = 44, 0.26
	for _, w in { { 0.68, 0.83, 0.8 }, { 0.87, 1, 1 } } do
		for i = 1, steps do
			local a, b = (i - 1) / steps * TAU, i / steps * TAU
			local z = if math.sin((a + b) / 2) < 0 then 0.24 else -0.08
			local function at(r: number, c: number): P
				return { r * math.cos(c), r * math.sin(c) * flat, z }
			end
			quad(m, at(w[1], a), at(w[2], a), at(w[2], b), at(w[1], b), w[3])
		end
	end
end

function DRAW.bubble(m)
	band(m, 0, TAU, 18, function()
		return 0.8, 1
	end, 0.85)
	band(m, 1.9, 2.8, 5, function(u)
		local w = 0.1 * math.sin(PI * u) + 0.005
		return 0.52 - w, 0.52 + w
	end, 1)
end

function DRAW.jelly(m)
	-- A dome with ribs, lighter towards a rim that hangs in four scallops.
	local cuts, tall = 16, 4
	local function at(i: number, k: number): P
		local u, v = i / cuts * 2 - 1, k / tall -- across it, and down it
		local a = v * PI / 2
		local hang = 0.13 * math.abs(math.sin(TAU * (u + 1))) * v ^ 4
		local out = math.sin(a) ^ 0.85 * (1 + 0.08 * v ^ 6)
		return { 0.82 * u * out, 0.98 * math.cos(a) ^ 0.8 * (1 - 0.1 * u * u) - hang, 0.3 * (1 - u * u) * out }
	end
	for i = 1, cuts do
		local rib = if i % 4 == 0 or i % 4 == 1 then 0.86 else 0.7
		for k = 1, tall do
			quad(m, at(i - 1, k - 1), at(i - 1, k), at(i, k), at(i, k - 1), if k == tall then 1 else rib * (0.8 + 0.07 * k))
		end
	end
end

function DRAW.arms(m)
	-- Three frilly ones and two threads, waving, from just under the bell down.
	for i = -2, 2 do
		local thread = i % 2 ~= 0
		local long, thick = if thread then 1 else 0.86 - 0.1 * math.abs(i), if thread then 0.03 else 0.09
		local function at(k: number, side: number): P
			local v = k / 10
			local half = thick * (1 - 0.8 * v) * (if thread then 1 else 1 + 0.35 * math.sin(9 * v + i))
			return { 0.22 * i * (1 - 0.25 * v) + 0.1 * v * math.sin(6 * v + 1.3 * i) + side * half, 0.08 - long * v, 0.03 * i }
		end
		for k = 1, 10 do
			quad(m, at(k - 1, -1), at(k, -1), at(k, 1), at(k - 1, 1), (if thread then 0.75 else 1) * (1 - 0.03 * k))
		end
	end
end

function DRAW.bolt(m)
	quad(m, { 0.28, 1, 0 }, { -0.4, -0.1, 0 }, { -0.02, -0.02, 0 }, { 0.4, 0.98, 0 }, 1)
	quad(m, { 0.38, 0.14, 0 }, { -0.28, -1, 0 }, { -0.04, 0.02, 0 }, { 0.02, 0.1, 0 }, 1)
end

local CLOUD_FOOT = -0.3
local LUMPS = { { -0.66, -0.08, 0.32 }, { 0.66, -0.06, 0.34 }, { 0.32, 0.14, 0.42 }, { -0.24, 0.12, 0.54 }, { 0.06, -0.14, 0.34 } }

-- Five lumps with few corners, each a little in front of the last.
local function lumps(draw: (x: number, y: number, r: number, z: number, a: number, b: number) -> ())
	for i, l in LUMPS do
		local around = 9
		for k = 1, around do
			draw(l[1], l[2], l[3], 0.03 * i, (k - 0.75) / around * TAU, (k + 0.25) / around * TAU)
		end
	end
end

function DRAW.cloud(m)
	-- Light where the sky is on them, dark towards the rain.
	lumps(function(x, y, r, z, a, b)
		local function edge(at: number, size: number): P
			return { x + size * math.cos(at), math.max(CLOUD_FOOT, y + size * math.sin(at)), z }
		end
		local up = math.max(0, math.sin((a + b) / 2 + 0.3))
		tri(m, { x, math.max(CLOUD_FOOT, y - 0.12 * r), z }, edge(a, 0.76 * r), edge(b, 0.76 * r), 0.2 + 0.16 * up)
		quad(m, edge(a, 0.76 * r), edge(a, r), edge(b, r), edge(b, 0.76 * r), 0.24 + 0.76 * up * up)
	end)
end

function DRAW.lining(m)
	lumps(function(x, y, r, _, a, b)
		local size = r + 0.055
		local function edge(at: number): P
			return { x + size * math.cos(at), math.max(CLOUD_FOOT - 0.045, y + size * math.sin(at)), 0 }
		end
		tri(m, { x, y - 0.1 * r, 0 }, edge(a), edge(b), 1)
	end)
end

function DRAW.fork(m)
	-- Blades from corner to corner, each running on past the end of the one before.
	local function blade(ax: number, ay: number, bx: number, by: number, at: number, bt: number, tone: number)
		local len = math.sqrt((bx - ax) ^ 2 + (by - ay) ^ 2)
		local nx, ny = -(by - ay) / len, (bx - ax) / len
		quad(m, { ax + nx * at, ay + ny * at, 0 }, { ax - nx * at, ay - ny * at, 0 }, { bx - nx * bt, by - ny * bt, 0 }, { bx + nx * bt, by + ny * bt, 0 }, tone)
	end
	blade(0.14, 1, -0.2, 0.34, 0.03, 0.08, 1)
	blade(-0.24, 0.3, 0.16, 0.44, 0.06, 0.06, 1)
	blade(0.18, 0.5, -0.12, -0.24, 0.08, 0.075, 1)
	blade(-0.17, -0.28, 0.14, -0.14, 0.05, 0.05, 1)
	blade(0.16, -0.08, -0.06, -1, 0.07, 0.006, 1)
	blade(0.12, 0.38, 0.4, -0.02, 0.04, 0.03, 0.85) -- the branch
	blade(0.41, 0.06, 0.3, -0.42, 0.03, 0.004, 0.85)
end

function DRAW.flake(m)
	for i = 0, 5 do
		local a = i / 6 * TAU
		local c, s = math.cos(a), math.sin(a)
		-- A piece of an arm: from `u` to `v` along it, leaving it by `turn`.
		local function rib(u: number, turn: number, long: number, half: number, tone: number)
			local x, y = u * c, u * s
			local dx, dy = math.cos(a + turn), math.sin(a + turn)
			quad(m, { x - dy * half, y + dx * half, 0 }, { x + dy * half, y - dx * half, 0 }, { x + dx * long + dy * half * 0.5, y + dy * long - dx * half * 0.5, 0 }, { x + dx * long - dy * half * 0.5, y + dy * long + dx * half * 0.5, 0 }, tone)
		end
		tri(m, { 0, 0, 0.04 }, polar(0.27, a - PI / 6), polar(0.27, a + PI / 6), if i % 2 == 0 then 0.72 else 0.9)
		rib(0.2, 0, 0.8, 0.055, 1)
		for side = -1, 1, 2 do
			rib(0.44, side * PI / 3, 0.32, 0.05, 0.92)
			rib(0.68, side * PI / 3, 0.2, 0.042, 1)
		end
	end
end

function DRAW.shard(m)
	-- Three faces of a six-sided crystal, each its own tone, and the point.
	local ys, tones = { -0.27, -0.1, 0.12, 0.27 }, { 0.6, 1, 0.78 }
	for i = 1, 3 do
		local lift0, lift1 = if i == 1 then 0 else 0.1, if i == 3 then 0 else 0.1
		quad(m, { -1, ys[i] * 0.45, lift0 }, { 0.38, ys[i], lift0 }, { 0.38, ys[i + 1], lift1 }, { -1, ys[i + 1] * 0.45, lift1 }, tones[i])
		tri(m, { 1, 0.03, 0 }, { 0.38, ys[i], lift0 }, { 0.38, ys[i + 1], lift1 }, tones[i] * 0.85 + 0.15)
	end
end

-- Clockwise it comes to a point; the head is the thick end.
function DRAW.swoosh(m)
	band(m, 0, TAU * 0.62, 44, function(u)
		local w = 0.09 * math.min(1, u / 0.16) ^ 1.2 * (1 - u) ^ 1.2 + 0.002
		return 1 - w, 1 + 0.5 * w
	end, 1)
end

function DRAW.ring(m)
	band(m, 0, TAU, 60, function()
		return 0.984, 1
	end, 1)
end

function DRAW.wreath(m)
	band(m, 0, TAU, 60, function()
		return 0.75, 0.785
	end, 1)
	local count = 9
	for i = 1, count do
		local a = i / count * TAU
		leaf(m, 0.89 * math.cos(a), 0.89 * math.sin(a), a, 0.14)
		local b = a + PI / count
		tri(m, polar(0.94, b), polar(0.81, b - 0.035), polar(0.81, b + 0.035), 0.8)
	end
end

function DRAW.dial(m)
	band(m, 0, TAU, 60, function()
		return 0.985, 1
	end, 1)
	for i = 1, 48 do
		local a = i / 48 * TAU
		local long = if i % 4 == 0 then 0.13 else 0.055
		local w = if i % 4 == 0 then 0.011 else 0.007
		quad(m, polar(0.955 - long, a - w), polar(0.955, a - w), polar(0.955, a + w), polar(0.955 - long, a + w), if i % 4 == 0 then 1 else 0.7)
	end
end

function DRAW.rays(m)
	for i = 1, 20 do
		local a = i / 20 * TAU
		local r = if i % 2 == 0 then 1 else 0.8
		tri(m, polar(r, a), polar(0.5, a - 0.035), polar(0.5, a + 0.035), 1)
	end
end

function DRAW.emblem(m)
	local edge: { P } = {}
	for i, l in lobes() do
		for k, p in l do
			if k > 1 or i == 1 then
				table.insert(edge, { p[1], p[2], 0 })
			end
		end
	end
	outline(m, edge, 0.016, 1)
	for _, l in LOBES do -- the veins
		local a, r = l[1], l[2] * 0.74
		tri(m, polar(r, a), polar(0.014, a - PI / 2), polar(0.014, a + PI / 2), 0.75)
	end
	quad(m, { -0.17, 0.016, 0 }, { -0.17, -0.016, 0 }, { -0.7, -0.09, 0 }, { -0.71, -0.055, 0 }, 1)
end

-- A slab of stone with this outline (anticlockwise), `deep` studs thick, its edges cut off at a
-- slant: light on the upper ones, dark on the lower.
local function slab(m: MeshKit.Mesh, edge: { P }, deep: number, cut: number, face: number)
	local mx, my, n = 0, 0, #edge
	for _, p in edge do
		mx += p[1] / n
		my += p[2] / n
	end
	local inner: { P } = {}
	for i, p in edge do
		local dx, dy = mx - p[1], my - p[2]
		local k = cut / math.max(math.sqrt(dx * dx + dy * dy), 0.01)
		inner[i] = { p[1] + dx * k, p[2] + dy * k, deep / 2 }
	end
	for i = 1, n do
		local j = i % n + 1
		local p, q = edge[i], edge[j]
		local up = (p[1] - q[1]) / math.max(math.sqrt((p[1] - q[1]) ^ 2 + (p[2] - q[2]) ^ 2), 0.01)
		quad(m, { p[1], p[2], deep / 2 - cut }, { q[1], q[2], deep / 2 - cut }, inner[j], inner[i], 0.72 + 0.28 * up)
		quad(m, { p[1], p[2], -deep / 2 }, { q[1], q[2], -deep / 2 }, { q[1], q[2], deep / 2 - cut }, { p[1], p[2], deep / 2 - cut }, 0.42 + 0.16 * up)
		tri(m, { mx, my, deep / 2 }, inner[i], inner[j], face)
	end
end

local ARC = 0.52 -- half the angle a piece of the wheel covers

function DRAW.arcstone(m)
	-- In four slabs side by side, so it bends; its ends are broken.
	local cuts = 4
	for i = 1, cuts do
		local a, b = -ARC + 2 * ARC * (i - 1) / cuts, -ARC + 2 * ARC * i / cuts
		local c, d = if i == 1 then a + 0.1 else a, if i == cuts then b - 0.13 else b
		slab(m, { polar(0.62, c), polar(1, a), polar(1, d), polar(0.62, b) }, 0.2, 0.045, if i % 2 == 0 then 0.78 else 0.7)
	end
end

function DRAW.arcsign(m)
	local z = 0.115
	local function strip(r0: number, r1: number, from: number, to: number, tone: number)
		band(m, from, to, 6, function()
			return r0, r1
		end, tone)
	end
	strip(0.92, 0.945, -0.42, 0.38, 0.9)
	strip(0.665, 0.685, -0.38, 0.4, 0.9)
	-- An eye between two steps.
	for i = 0, 7 do
		local a, b = i / 8 * TAU, (i + 1) / 8 * TAU
		tri(m, { 0.8, 0 }, { 0.8 + 0.055 * math.cos(a), 0.09 * math.sin(a) }, { 0.8 + 0.055 * math.cos(b), 0.09 * math.sin(b) }, 1)
	end
	for side = -1, 1, 2 do
		strip(0.73, 0.75, math.min(side * 0.17, side * 0.36), math.max(side * 0.17, side * 0.36), 1)
		strip(0.79, 0.81, math.min(side * 0.17, side * 0.31), math.max(side * 0.17, side * 0.31), 1)
		strip(0.85, 0.87, math.min(side * 0.17, side * 0.26), math.max(side * 0.17, side * 0.26), 1)
	end
	for i = 3, #m.pos, 3 do
		m.pos[i] = z
	end
end

function DRAW.block(m)
	slab(m, { { -0.86, -0.7 }, { 0.84, -0.72 }, { 0.93, -0.6 }, { 1, 0.56 }, { 0.9, 0.7 }, { -0.8, 0.72 }, { -0.98, 0.6 }, { -0.95, -0.58 } }, 0.6, 0.12, 0.76)
end

function DRAW.blocksign(m)
	-- A line that turns square corners inwards.
	local line = { -0.5, -0.42, 0.5, -0.42, 0.5, 0.4, -0.28, 0.4, -0.28, -0.16, 0.24, -0.16, 0.24, 0.14, -0.02, 0.14 }
	local half, z = 0.055, 0.33
	for i = 3, #line, 2 do
		local x0, y0 = math.min(line[i - 2], line[i]) - half, math.min(line[i - 1], line[i + 1]) - half
		local x1, y1 = math.max(line[i - 2], line[i]) + half, math.max(line[i - 1], line[i + 1]) + half
		quad(m, { x0, y0, z }, { x1, y0, z }, { x1, y1, z }, { x0, y1, z }, 1)
	end
end

function DRAW.chunk(m)
	local edge: { P } = { { -0.9, -0.2, 0 }, { -0.3, -0.8, 0 }, { 0.6, -0.65, 0 }, { 0.95, 0.1, 0 }, { 0.35, 0.8, 0 }, { -0.6, 0.6, 0 } }
	for i = 1, #edge do
		local p, q = edge[i], edge[i % #edge + 1]
		tri(m, { 0.1, 0.05, 0.6 }, p, q, 0.55 + 0.4 * ((i * 3) % 5) / 5)
		tri(m, { -0.1, 0, -0.6 }, p, q, 0.5 + 0.35 * ((i * 2) % 5) / 5)
	end
end

local made: { [string]: Shape } = {}

function AuraShapes.get(name: Name): Shape
	local have = made[name]
	if have then
		return have
	end
	local mesh = MeshKit.new()
	DRAW[name](mesh)
	local low, high = { math.huge, math.huge, math.huge }, { -math.huge, -math.huge, -math.huge }
	for i, v in mesh.pos do
		local axis = (i - 1) % 3 + 1
		low[axis], high[axis] = math.min(low[axis], v), math.max(high[axis], v)
	end
	local shape: Shape = { mesh = mesh, at = {}, size = {} }
	for axis = 1, 3 do
		shape.at[axis] = (low[axis] + high[axis]) / 2
		shape.size[axis] = math.max(high[axis] - low[axis], 0.001)
	end
	for i = 1, #mesh.pos do
		mesh.pos[i] -= shape.at[(i - 1) % 3 + 1]
	end
	made[name] = shape
	return shape
end

return AuraShapes
