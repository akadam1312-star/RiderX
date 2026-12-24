--!strict
-- The things on the track look as big as they hit, stay within their part budgets, and keep
-- the line you ride on outermost.

local LevelArt = require("../src/shared/LevelArt")
local LevelRegistry = require("../src/shared/LevelRegistry")

print("LevelArt")

local function ok(name: string, cond: boolean)
	if not cond then
		error(`FAILED: {name}`, 0)
	end
	print(`  ok  {name}`)
end

type Piece = LevelArt.Piece

-- The corners of a piece (a circle is taken as points round it).
local function corners(p: Piece): { { number } }
	local pts: { { number } } = {}
	if p.shape == "disc" then
		for i = 1, 32 do
			local a = i / 32 * 2 * math.pi
			table.insert(pts, { p.x + math.cos(a) * p.w / 2, p.y + math.sin(a) * p.w / 2 })
		end
		return pts
	end
	local c, s = math.cos(p.rot), math.sin(p.rot)
	for sx = -1, 1, 2 do
		for sy = -1, 1, 2 do
			-- A tri lacks the corner opposite its right angle.
			local missing = p.shape == "tri" and (sx == 1) == p.left and (sy == 1) == p.bottom
			if not missing then
				local x, y = sx * p.w / 2, sy * p.h / 2
				table.insert(pts, { p.x + x * c - y * s, p.y + x * s + y * c })
			end
		end
	end
	return pts
end

-- How far the solid pieces reach along direction `a`.
local function reach(pieces: { Piece }, a: number): number
	local most = 0
	for _, p in pieces do
		if p.alpha > 0.5 then
			for _, q in corners(p) do
				most = math.max(most, q[1] * math.cos(a) + q[2] * math.sin(a))
			end
		end
	end
	return most
end

local function check(pieces: { Piece }, limit: number, name: string)
	assert(#pieces <= limit, `{name}: {#pieces} pieces, at most {limit}`)
	for _, p in pieces do
		assert(p.w > 0 and p.h > 0 and p.d > 0, `{name}: an empty piece`)
		assert(p.alpha > 0 and p.alpha <= 1, `{name}: alpha {p.alpha}`)
		assert(p.x == p.x and p.y == p.y and p.rot == p.rot, `{name}: nan`)
	end
end

-- Every size that is used in a level.
local saws, boxes, rotors, discs = 0, 0, 0, 0
for _, id in LevelRegistry.ORDER do
	local def = assert(LevelRegistry.get(id)).def
	for _, o in def.obstacles or {} do
		if o.kind == "saw" then
			saws += 1
			local art = LevelArt.saw(o.hx, o.spin or 0)
			check(art, 16 + math.max(8, math.floor(o.hx * 3)), "saw")
			for i = 1, 16 do
				local r = reach(art, i / 16 * 2 * math.pi)
				assert(r >= o.hx - 0.05 and r <= o.hx + 1, `{id}: a saw of {o.hx} looks like {r}`)
			end
		else
			boxes += 1
			local art = LevelArt.spikedBox(o.hx, o.hy, o.kind == "bar")
			check(art, 90, "box")
			local x, y = reach(art, 0), reach(art, math.pi / 2)
			assert(x >= o.hx and x <= o.hx + 1, `{id}: a box {o.hx} wide looks like {x}`)
			assert(y >= o.hy and y <= o.hy + 1, `{id}: a box {o.hy} high looks like {y}`)
		end
	end
	for _, r in def.rotors or {} do
		rotors += 1
		local art = LevelArt.rotor(r.sides, r.radius, r.spiked == true, 0.5, 0.24, 3)
		check(art, if r.spiked then 100 else 26, "rotor")
		for i = 0, r.sides - 1 do
			local side = r.radius * math.cos(math.pi / r.sides)
			local out = reach(art, (i + 0.5) / r.sides * 2 * math.pi)
			assert(out >= side and out <= side + (if r.spiked then 1.2 else 0.3), `{id}: a side at {side} looks like {out}`)
		end
	end
	for _, c in def.circles or {} do
		discs += 1
		local art = LevelArt.disc(c.r, 0.5, 0.24)
		check(art, 18, "disc")
		for i = 1, 16 do
			assert(math.abs(reach(art, i / 16 * 2 * math.pi) - c.r) < 0.1, `{id}: disc`)
		end
		local first = art[1]
		assert(first.tone == "crest", "the riding line is the outermost")
	end
	for _, pit in def.pits or {} do
		local len = pit.x1 - pit.x0
		check(LevelArt.pit(len, 3), 5 + math.ceil(len / 3.2) * 2, "pit")
	end
	for _, sp in def.spikes do
		local art = LevelArt.spike(sp.w, sp.h)
		assert(#art == 2 and math.abs(reach(art, math.pi / 2) - sp.h) < 0.01 and math.abs(reach(art, 0) - sp.w / 2) < 0.01, `{id}: spike`)
	end
end
ok(`hazards look as big as they hit ({saws} saws, {boxes} boxes)`, saws > 0 and boxes > 0)
ok(`squares, triangles and discs are ridden on their outermost line ({rotors} and {discs})`, rotors > 0 and discs > 0)

check(LevelArt.giver(), 8, "giver")
check(LevelArt.giverRing(), 16, "ring")
check(LevelArt.shard(), 6, "shard")
check(LevelArt.gate(), 45, "gate")
for t = 0, 5, 0.1 do
	local brightest = 0
	for i = 1, LevelArt.FACETS do
		local k = LevelArt.facet(i, t)
		assert(k >= 0 and k <= 1, "facet")
		brightest = math.max(brightest, k)
	end
	assert(brightest > 0.7, "one side always catches the light")
end
ok("pickups and the gate stay within budget, and a stone always glints", true)
