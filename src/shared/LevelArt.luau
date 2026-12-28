--!strict
-- What the things on the track look like: phase blocks, shards, spikes, saws, spiked boxes,
-- turning squares, triangles and discs, and the finish gate. Each is a short list of flat
-- pieces about its own middle; client/LevelView makes the parts and moves them.
--
-- Rules (tests/LevelArt.spec):
--  * a hazard is drawn as big as it hits, and teeth never stick out much further
--  * the line you ride on is the outermost thing on a square, triangle or disc
--  * each stays within its part budget, and with low graphics the `detail` pieces go
-- Cosmetic only.

local LevelArt = {}

-- Shades of the thing's own colour (which follows the GUI skin), from light to dark.
-- "crest" is the skin's bright riding line and "white" is white.
export type Tone = "white" | "crest" | "pale" | "lit" | "sheen" | "main" | "deep" | "shade" | "dark"

export type Piece = {
	shape: "box" | "disc" | "tri",
	x: number, -- middle
	y: number,
	z: number,
	w: number, -- for a disc, how wide it is
	h: number,
	d: number, -- thickness into the screen
	rot: number,
	-- A tri has a right angle: which side of its box that is on, before it is turned.
	left: boolean,
	bottom: boolean,
	tone: Tone,
	alpha: number,
	detail: boolean,
}
type Style = { tone: Tone, z: number?, d: number?, alpha: number?, detail: boolean? }

local function piece(shape: "box" | "disc" | "tri", x: number, y: number, w: number, h: number, rot: number, s: Style): Piece
	return {
		shape = shape,
		x = x,
		y = y,
		z = s.z or 0,
		w = w,
		h = h,
		d = s.d or 0.1,
		rot = rot,
		left = true,
		bottom = true,
		tone = s.tone,
		alpha = s.alpha or 1,
		detail = s.detail == true,
	}
end

local function box(x: number, y: number, w: number, h: number, rot: number, s: Style): Piece
	return piece("box", x, y, w, h, rot, s)
end

local function disc(x: number, y: number, r: number, s: Style): Piece
	return piece("disc", x, y, 2 * r, 2 * r, 0, s)
end

-- A line from a to b.
local function line(ax: number, ay: number, bx: number, by: number, t: number, s: Style): Piece
	local dx, dy = bx - ax, by - ay
	return box((ax + bx) / 2, (ay + by) / 2, math.sqrt(dx * dx + dy * dy), t, math.atan2(dy, dx), s)
end

LevelArt.make = { box = box, disc = disc, line = line } -- shared/GadgetArt draws with these too

-- A right-angled triangle with its corner at (cx, cy) and legs `dx` along and `dy` up, in a
-- frame at (ox, oy) turned by `rot`.
local function tri(ox: number, oy: number, rot: number, cx: number, cy: number, dx: number, dy: number, s: Style): Piece
	local mx, my = cx + dx / 2, cy + dy / 2
	local c, n = math.cos(rot), math.sin(rot)
	local p = piece("tri", ox + mx * c - my * n, oy + mx * n + my * c, math.abs(dx), math.abs(dy), rot, s)
	p.left = dx > 0
	p.bottom = dy > 0
	return p
end

-- A spike standing on (ox, oy): one side in the light, one in the shade.
local function spike(out: { Piece }, ox: number, oy: number, rot: number, w: number, h: number, d: number)
	table.insert(out, tri(ox, oy, rot, 0, 0, -w / 2, h, { tone = "sheen", d = d }))
	table.insert(out, tri(ox, oy, rot, 0, 0, w / 2, h, { tone = "deep", d = d }))
end

-- A cut stone: four facets that LevelArt.facet lights in turn as it "spins", and a bright
-- face in the middle.
local function gem(out: { Piece }, halfW: number, up: number, down: number, d: number)
	table.insert(out, tri(0, 0, 0, 0, 0, -halfW, up, { tone = "lit", d = d }))
	table.insert(out, tri(0, 0, 0, 0, 0, halfW, up, { tone = "main", d = d }))
	table.insert(out, tri(0, 0, 0, 0, 0, halfW, -down, { tone = "deep", d = d }))
	table.insert(out, tri(0, 0, 0, 0, 0, -halfW, -down, { tone = "main", d = d }))
end
LevelArt.FACETS = 4 -- the first pieces of a gem

-- How much light facet `i` catches at time `t`, 0..1.
function LevelArt.facet(i: number, t: number): number
	local k = 0.5 + 0.5 * math.cos(t * 2.6 - (i - 1) * math.pi / 2)
	return k * k
end

-- The phase block: a stone in a broken ring that turns round it (see giverRing).
function LevelArt.giver(): { Piece }
	local out: { Piece } = {}
	gem(out, 1.1, 1.5, 1.5, 0.7)
	table.insert(out, disc(0, 0, 2.1, { tone = "main", z = -2, alpha = 0.16, detail = true }))
	table.insert(out, disc(0, 0, 3.1, { tone = "main", z = -2.1, alpha = 0.08, detail = true }))
	return out
end

-- The ring turns on its own, so it's a list of its own: three arcs, thin at their ends.
function LevelArt.giverRing(): { Piece }
	local out: { Piece } = {}
	local r, n = 2.1, 5
	for arc = 0, 2 do
		for k = 1, n do
			local a = (arc + (k - 0.5) / n * 0.72) / 3 * 2 * math.pi
			local thick = 0.08 + 0.17 * math.sin((k - 0.5) / n * math.pi)
			local len = 0.72 / 3 / n * 2 * math.pi * r + 0.05
			table.insert(out, box(math.cos(a) * r, math.sin(a) * r, len, thick, a + math.pi / 2, { tone = "lit", z = -1.9 }))
		end
	end
	return out
end

-- A shard to collect: a tall splinter of ice.
function LevelArt.shard(): { Piece }
	local out: { Piece } = {}
	gem(out, 0.52, 1.15, 0.75, 0.4)
	table.insert(out, disc(0, 0.1, 1.5, { tone = "main", z = -0.5, alpha = 0.1, detail = true }))
	return out
end

-- A spike on the ground, `w` wide and `h` high, standing on (0, 0).
function LevelArt.spike(w: number, h: number): { Piece }
	local out: { Piece } = {}
	spike(out, 0, 0, 0, w, h, 1.6)
	return out
end

-- The bottom of a pit from x 0 to `len`, its floor's top at y 0: tall and short spikes in turn.
function LevelArt.pit(len: number, d: number): { Piece }
	local out: { Piece } = {}
	table.insert(out, box(len / 2, -0.3, len, 0.6, 0, { tone = "deep", d = d }))
	table.insert(out, box(len / 2, -1.1, len, 1, 0, { tone = "dark", d = d - 0.2 }))
	local n = math.max(1, math.round(len / 3.2))
	for i = 1, n do
		spike(out, (i - 0.5) * len / n, -0.05, 0, len / n * 0.96, if i % 2 == 1 then 1.55 else 1.1, 1.2)
	end
	return out
end

local TOOTH = 0.66 -- how far a saw's teeth stick out

-- A saw blade of radius `r`: teeth raked the way it turns, a steel face with slots cut in it.
function LevelArt.saw(r: number, spin: number): { Piece }
	local out: { Piece } = {}
	local way = if spin >= 0 then 1 else -1
	table.insert(out, disc(0, 0, r + TOOTH + 0.5, { tone = "main", z = -1, alpha = 0.12, detail = true }))
	local teeth = math.max(8, math.floor(r * 3))
	local w = 2 * math.pi * r / teeth
	local base = r - 0.25
	for i = 1, teeth do
		local a = i / teeth * 2 * math.pi
		table.insert(
			out,
			tri(math.cos(a) * base, math.sin(a) * base, a - math.pi / 2, -way * w / 2, 0, way * w, TOOTH + 0.25, { tone = "main", d = 0.9 })
		)
	end
	table.insert(out, disc(0, 0, r, { tone = "main", d = 1 }))
	table.insert(out, disc(0, 0, r - 0.14, { tone = "deep", d = 1.04 }))
	table.insert(out, disc(0, 0, r - 0.45, { tone = "dark", d = 1.08 }))
	-- Slanted slots, so you can see how fast it turns.
	local inner, outer = r * 0.42, r - 0.75
	if outer > inner + 0.3 then
		for i = 1, 5 do
			local a = i / 5 * 2 * math.pi
			local b = a - way * 0.5
			table.insert(
				out,
				line(math.cos(a) * inner, math.sin(a) * inner, math.cos(b) * outer, math.sin(b) * outer, math.clamp(r * 0.09, 0.16, 0.5), {
					tone = "shade",
					d = 1.12,
					detail = true,
				})
			)
		end
	end
	table.insert(out, disc(0, 0, r * 0.32, { tone = "deep", d = 1.16 }))
	table.insert(out, disc(0, 0, r * 0.2, { tone = "dark", d = 1.2 }))
	table.insert(out, disc(0, 0, r * 0.08, { tone = "lit", d = 1.24 }))
	return out
end

-- A row of spikes along a side `len` long that faces `rot` + a quarter turn, about (x, y).
local function teeth(out: { Piece }, x: number, y: number, len: number, rot: number, size: number)
	local n = math.max(1, math.floor(len / 1.6))
	local c, s = math.cos(rot), math.sin(rot)
	for i = 1, n do
		local u = (i - 0.5) / n * len - len / 2
		spike(out, x + u * c, y + u * s, rot, math.min(size * 1.5, len / n), size * 0.75, 1.2)
	end
end

-- A spiked box or bar, `hx` by `hy` from its middle.
function LevelArt.spikedBox(hx: number, hy: number, hub: boolean): { Piece }
	local out: { Piece } = {}
	local size = math.clamp(math.min(hx, hy) * 0.7, 0.8, 1.3)
	teeth(out, 0, hy - 0.05, 2 * hx, 0, size)
	teeth(out, 0, -hy + 0.05, 2 * hx, math.pi, size)
	if hy > 1.5 then
		teeth(out, hx - 0.05, 0, 2 * hy, -math.pi / 2, size)
		teeth(out, -hx + 0.05, 0, 2 * hy, math.pi / 2, size)
	end
	table.insert(out, box(0, 0, 2 * hx, 2 * hy, 0, { tone = "main", d = 1.4 }))
	if hx > 0.6 and hy > 0.6 then
		table.insert(out, box(0, 0, 2 * hx - 0.4, 2 * hy - 0.4, 0, { tone = "dark", d = 1.44 }))
	end
	if hx > 1.6 and hy > 1.6 then
		-- A second, dimmer frame inside the first, and a bolt in each corner.
		table.insert(out, box(0, 0, 2 * hx - 1.3, 2 * hy - 1.3, 0, { tone = "shade", d = 1.48, detail = true }))
		table.insert(out, box(0, 0, 2 * hx - 1.6, 2 * hy - 1.6, 0, { tone = "dark", d = 1.52, detail = true }))
	end
	if hub then
		table.insert(out, disc(0, 0, 0.95, { tone = "main", d = 1.7 }))
		table.insert(out, disc(0, 0, 0.62, { tone = "dark", d = 1.74 }))
		table.insert(out, disc(0, 0, 0.3, { tone = "lit", d = 1.78 }))
	end
	return out
end

local BACK = -0.9 -- the inside of a turning shape sits just behind the rides
local TUCK = 0.2 -- and a bit inside its frame, so it never peeks out when seen from above

-- A turning square or triangle with corners `radius` from its middle. You ride on the
-- outside, unless it's spiked. `rim` and `crest` are how thick those lines are.
function LevelArt.rotor(sides: number, radius: number, spiked: boolean, rim: number, crest: number, d: number): { Piece }
	local out: { Piece } = {}
	local function corner(i: number, r: number): (number, number)
		local a = 2 * math.pi * i / sides
		return math.cos(a) * r, math.sin(a) * r
	end
	-- Dark glass, so it reads as one solid thing and not as a wire frame.
	if sides == 4 then
		local w = radius * math.sqrt(2) - 2 * TUCK
		table.insert(out, box(0, 0, w, w, math.pi / 4, { tone = "dark", z = BACK, alpha = 0.8 }))
	elseif sides == 3 then
		local r = radius - 2 * TUCK
		local h, half = r * 1.5, r * math.sqrt(3) / 2
		for side = -1, 1, 2 do
			-- The corner at angle 0 points along +x.
			table.insert(out, tri(0, 0, -math.pi / 2, 0, -r / 2, side * half, h, { tone = "dark", z = BACK, alpha = 0.8 }))
		end
	end
	local apothem = radius * math.cos(math.pi / sides)
	local inset = (apothem - rim - math.max(0.7, apothem * 0.16)) / apothem -- the thin frame inside
	for i = 0, sides - 1 do
		local ax, ay = corner(i, radius)
		local bx, by = corner(i + 1, radius)
		local dx, dy = bx - ax, by - ay
		local len = math.sqrt(dx * dx + dy * dy)
		local rot = math.atan2(dy, dx)
		local ox, oy = dy / len, -dx / len -- outwards
		local mx, my = (ax + bx) / 2, (ay + by) / 2
		table.insert(out, box(mx, my, len, rim, rot, { tone = "main", d = d }))
		if spiked then
			teeth(out, mx + ox * 0.2, my + oy * 0.2, len - 0.4, rot + math.pi, 1)
		else
			local off = (rim - crest) / 2
			table.insert(out, box(mx + ox * off, my + oy * off, len, crest, rot, { tone = "crest", d = d + 0.1 }))
		end
		-- Round corners.
		table.insert(out, disc(ax, ay, rim / 2, { tone = if spiked then "main" else "crest", d = d + 0.1 }))
		table.insert(
			out,
			line(ax * inset, ay * inset, bx * inset, by * inset, 0.16, { tone = "deep", z = BACK + 0.1, detail = true })
		)
		table.insert(out, line(0, 0, ax * inset, ay * inset, 0.16, { tone = "shade", z = BACK + 0.08, detail = true }))
	end
	local r = radius * 0.17
	table.insert(out, disc(0, 0, r, { tone = "deep", z = BACK + 0.2 }))
	table.insert(out, disc(0, 0, r * 0.62, { tone = "dark", z = BACK + 0.25 }))
	table.insert(out, disc(0, 0, r * 0.26, { tone = "lit", z = BACK + 0.3 }))
	return out
end

-- A spinning disc of radius `r`, ridden round the outside.
function LevelArt.disc(r: number, rim: number, crest: number): { Piece }
	local out: { Piece } = {}
	-- Whole discs on top of each other, so its edge is a true circle at any size.
	local z = -1.2
	local function ring(size: number, tone: Tone, detail: boolean)
		z += 0.06
		table.insert(out, disc(0, 0, size, { tone = tone, z = z, d = 0.8, detail = detail }))
	end
	ring(r, "crest", false)
	ring(r - crest, "main", false)
	ring(r - rim, "dark", false)
	local inner = r * 0.62
	ring(inner, "shade", true)
	ring(inner - 0.18, "dark", true)
	z += 0.46
	for i = 0, 2 do
		local a = i / 3 * math.pi
		table.insert(out, box(0, 0, 2 * (r - rim), math.clamp(r * 0.045, 0.2, 0.45), a, { tone = "deep", z = z }))
	end
	-- Marks round the edge: they blur past as it turns.
	for i = 1, 12 do
		if i % 2 == 0 then
			local a = (i + 0.5) / 12 * 2 * math.pi
			local at = r - rim - 0.55
			table.insert(out, box(math.cos(a) * at, math.sin(a) * at, 0.28, r * 0.2, a, { tone = "deep", z = z, detail = true }))
		end
	end
	table.insert(out, disc(0, 0, r * 0.2, { tone = "main", z = z + 0.06 }))
	table.insert(out, disc(0, 0, r * 0.13, { tone = "dark", z = z + 0.12 }))
	table.insert(out, disc(0, 0, r * 0.05, { tone = "lit", z = z + 0.18 }))
	return out
end

LevelArt.GATE_WIDTH = 13
LevelArt.GATE_HEIGHT = 15
local CHECK = 1 -- studs, one square of the banner

-- The finish: a gate behind the road with a checkered banner across it and light falling
-- from it. It starts at x 0, where the line is, on ground at y 0.
function LevelArt.gate(): { Piece }
	local out: { Piece } = {}
	local w, h = LevelArt.GATE_WIDTH, LevelArt.GATE_HEIGHT
	local z = -2.6
	for _, x in { 0, w } do
		table.insert(out, box(x, h / 2 - 0.5, 0.9, h + 1, 0, { tone = "deep", z = z, d = 0.8 }))
		table.insert(out, box(x - 0.25, h / 2 - 0.5, 0.4, h + 1, 0, { tone = "white", z = z, d = 0.9 }))
		table.insert(out, box(x, h + 0.5, 1.5, 0.35, 0, { tone = "main", z = z, d = 1 }))
	end
	-- The banner.
	local cols, rows = w / CHECK, 2
	table.insert(out, box(w / 2, h - 1.4, w, rows * CHECK, 0, { tone = "dark", z = z + 0.2, d = 0.3 }))
	for i = 1, cols do
		local row = if i % 2 == 1 then 0.5 else -0.5
		table.insert(out, box((i - 0.5) * CHECK, h - 1.4 + row * CHECK, CHECK, CHECK, 0, { tone = "white", z = z + 0.25, d = 0.3 }))
	end
	table.insert(out, box(w / 2, h - 2.55, w, 0.22, 0, { tone = "main", z = z + 0.25, d = 0.3 }))
	-- Light under it, fainter the lower it gets, and a bright start to the ground.
	local top = h - 2.6
	for i = 1, 14 do
		local len = top * (1 - (i - 1) / 14)
		table.insert(out, box(w / 2, top - len / 2, w - 0.9, len, 0, { tone = "main", z = z - 0.05 * i, alpha = 0.028, detail = true }))
	end
	return out
end

return LevelArt
