--!strict
-- How a glass button breaks: the crack pattern that spreads from the point you press, and
-- how each piece flies once it lets go. Pure maths, so it can be tested headless;
-- client/GlassFx draws it. The pieces fall apart along exactly the cracks you saw.
-- Like real glass, the pieces are small splinters by the impact and big plates far from
-- it. They burst out fast, hang for a moment, then drop.
-- The pane is centred on (0, 0) with y pointing down, in pixels.

export type Point = { x: number, y: number }
export type Shard = {
	points: { Point }, -- corners of a convex piece, in order, relative to its own centre
	x: number, -- centre, on the unbroken pane
	y: number,
	size: number, -- 0 (the smallest splinter) .. 1 (the biggest plate)
	delay: number, -- the break spreads out from the impact
	vx: number, -- screen heights per second
	vy: number,
	vz: number, -- towards the player
	spinX: number, -- radians per second
	spinY: number,
	spinZ: number,
	life: number, -- seconds until it has faded away
}
export type Crack = {
	from: Point,
	to: Point,
	start: number, -- when it grows, 0..1
	stop: number,
	weight: number, -- 1 by the impact .. 0 at the far end: how heavy the line is
}
export type Break = { shards: { Shard }, cracks: { Crack }, impact: Point }

-- A corner of a piece while it is being cut, and which piece lies across the side that
-- starts there (0 = the edge of the pane).
type Corner = { x: number, y: number, across: number }

local Shatter = {}

Shatter.SHARDS = 32 -- this many pieces unless fewer are asked for, so they can be pooled
Shatter.CRACKS = 3 * Shatter.SHARDS -- never more than this
Shatter.TRIANGLES = 4 * Shatter.SHARDS -- the pieces never split into more than this
Shatter.CRACK_TIME = 0.09 -- seconds for the cracks to reach the edge
Shatter.DURATION = 0.7 -- seconds until every piece is gone
local TRIES = 14 -- candidates per piece; more spaces them more evenly
local SPLINTERS = 7 -- pieces in the tight star round the impact
local SPREAD_TIME = 0.04
local DRAG = 5.5 -- a hard stop after the burst: this is the hang
local GRAVITY = 1.5 -- screen heights per second squared
local EDGE = 0.06 -- the impact stays this far inside the pane (share of its size)
local SHINE = { x = -0.38, y = -0.52, z = 0.76 } -- where the light comes from

-- Cut away the part of `poly` nearer to `b` than to `a`.
local function cut(poly: { Corner }, a: Point, b: Point, index: number): { Corner }
	local nx, ny = b.x - a.x, b.y - a.y
	local d = nx * (a.x + b.x) / 2 + ny * (a.y + b.y) / 2
	local out: { Corner } = {}
	for i, p in poly do
		local q = poly[i % #poly + 1]
		local sp, sq = nx * p.x + ny * p.y - d, nx * q.x + ny * q.y - d
		if sp <= 0 then
			table.insert(out, p)
		end
		if (sp <= 0) ~= (sq <= 0) then
			local t = sp / (sp - sq)
			-- Leaving runs along the cut next; coming back carries on along the old side.
			table.insert(out, {
				x = p.x + (q.x - p.x) * t,
				y = p.y + (q.y - p.y) * t,
				across = if sp <= 0 then index else p.across,
			})
		end
	end
	return out
end

-- Break a `w` by `h` pane hit at (ix, iy). The same seed gives the same cracks. `count` asks
-- for fewer pieces than usual.
function Shatter.new(seed: number, w: number, h: number, ix: number, iy: number, count: number?): Break
	local wanted = math.min(count or Shatter.SHARDS, Shatter.SHARDS)
	local splinters = math.min(SPLINTERS, wanted // 2)
	w, h = math.max(w, 1), math.max(h, 1)
	local function rand(k: number): number
		local v = math.sin(seed * 12.9898 + k * 78.233) * 43758.5453
		return v - math.floor(v)
	end
	local impact: Point = {
		x = math.clamp(ix, -w * (0.5 - EDGE), w * (0.5 - EDGE)),
		y = math.clamp(iy, -h * (0.5 - EDGE), h * (0.5 - EDGE)),
	}
	local far = math.sqrt(w * w + h * h)
	local short = math.min(w, h)

	-- Every piece grows round a seed: a star of them at the impact, then the rest spread
	-- out, further apart the further they are from it.
	local seeds: { Point } = {}
	local turn = rand(1) * math.pi
	local r = short * 0.2 -- the same for all, so their cracks meet right at the impact
	for i = 1, splinters do
		local a = turn + (i + 0.7 * (rand(i + 1) - 0.5)) / splinters * 2 * math.pi
		-- One outside the pane is folded back in.
		local x, y = impact.x + math.cos(a) * r, impact.y + math.sin(a) * r
		if math.abs(x) > w / 2 then
			x = math.sign(x) * w - x
		end
		if math.abs(y) > h / 2 then
			y = math.sign(y) * h - y
		end
		table.insert(seeds, { x = x, y = y })
	end
	local k = 100
	while #seeds < wanted do
		local best: Point = { x = 0, y = 0 }
		local bestGap = -1
		for _ = 1, TRIES do
			k += 2
			local p = { x = w * (rand(k) - 0.5) * 0.98, y = h * (rand(k + 1) - 0.5) * 0.96 }
			local reach = math.sqrt((p.x - impact.x) ^ 2 + (p.y - impact.y) ^ 2)
			local gap = math.huge
			for _, s in seeds do
				gap = math.min(gap, (p.x - s.x) ^ 2 + (p.y - s.y) ^ 2)
			end
			gap = math.sqrt(gap) / (0.3 * short + 0.3 * reach)
			if gap > bestGap then
				best, bestGap = p, gap
			end
		end
		table.insert(seeds, best)
	end

	local shards: { Shard } = {}
	local cracks: { Crack } = {}
	local areas: { number } = {}
	local biggest = 0
	for i, own in seeds do
		local poly: { Corner } = {
			{ x = -w / 2, y = -h / 2, across = 0 },
			{ x = w / 2, y = -h / 2, across = 0 },
			{ x = w / 2, y = h / 2, across = 0 },
			{ x = -w / 2, y = h / 2, across = 0 },
		}
		for j, other in seeds do
			if j ~= i then
				poly = cut(poly, own, other, j)
			end
		end
		local x, y, twice = 0, 0, 0
		for c, p in poly do
			local q = poly[c % #poly + 1]
			local cross = p.x * q.y - q.x * p.y
			twice += cross
			x += (p.x + q.x) * cross
			y += (p.y + q.y) * cross
			-- Each crack once, from one side; where many pieces meet some have no length.
			if p.across > i and (p.x - q.x) ^ 2 + (p.y - q.y) ^ 2 > 0.25 then
				local a: Point, b: Point = { x = p.x, y = p.y }, { x = q.x, y = q.y }
				local da = math.sqrt((a.x - impact.x) ^ 2 + (a.y - impact.y) ^ 2) / far
				local db = math.sqrt((b.x - impact.x) ^ 2 + (b.y - impact.y) ^ 2) / far
				if db < da then -- grows away from the impact
					a, b, da, db = b, a, db, da
				end
				table.insert(cracks, {
					from = a,
					to = b,
					start = da,
					stop = math.max(db, da + 0.05),
					weight = 1 - math.min(da * far / (1.6 * short), 1),
				})
			end
		end
		x /= 3 * twice
		y /= 3 * twice
		local points: { Point } = {}
		for c, p in poly do
			-- Pieces that meet at one point can have the same corner twice.
			local q = poly[c % #poly + 1]
			if math.abs(p.x - q.x) + math.abs(p.y - q.y) > 1e-4 then
				table.insert(points, { x = p.x - x, y = p.y - y })
			end
		end
		areas[i] = twice / 2
		biggest = math.max(biggest, areas[i])

		local dx, dy = x - impact.x, y - impact.y
		local reach = math.sqrt(dx * dx + dy * dy)
		local ux, uy = dx / math.max(reach, 1), dy / math.max(reach, 1)
		local near = 1 - math.min(reach / far, 1) -- pieces by the impact fly hardest
		local n = i * 7 + 40
		local out = 0.5 + 1.5 * near * near + 0.7 * rand(n)
		shards[i] = {
			points = points,
			x = x,
			y = y,
			size = 0,
			delay = SPREAD_TIME * reach / far,
			vx = ux * out + 0.5 * (rand(n + 1) - 0.5),
			vy = uy * out - 0.7 * rand(n + 2),
			vz = 0.3 + 1.5 * near * rand(n + 3),
			spinX = 13 * (rand(n + 4) - 0.5),
			spinY = 13 * (rand(n + 5) - 0.5),
			spinZ = 5 * (rand(n + 6) - 0.5),
			life = 0,
		}
	end
	for i, s in shards do
		s.size = math.sqrt(areas[i] / biggest)
		-- Big plates turn slower and splinters are gone first, so it thins out cleanly.
		local lively = 1.25 - 0.65 * s.size
		s.spinX *= lively
		s.spinY *= lively
		s.spinZ *= lively
		s.life = Shatter.DURATION * (0.62 + 0.26 * s.size + 0.12 * rand(i + 900))
	end
	return { shards = shards, cracks = cracks, impact = impact }
end

-- How much of a crack shows `t` seconds after the press, 0..1.
function Shatter.grown(crack: Crack, t: number): number
	local p = t / Shatter.CRACK_TIME
	return math.clamp((p - crack.start) / (crack.stop - crack.start), 0, 1)
end

-- Where a piece is `t` seconds after the break: moved by x, y and z screen heights from
-- where it sat, and turned by three angles.
function Shatter.pose(s: Shard, t: number): (number, number, number, number, number, number)
	local age = math.max(0, t - s.delay)
	local glide = (1 - math.exp(-DRAG * age)) / DRAG
	return s.vx * glide,
		s.vy * glide + 0.5 * GRAVITY * age * age,
		s.vz * glide,
		s.spinX * age,
		s.spinY * age,
		s.spinZ * age
end

-- Opacity of a piece: solid at first, gone at the end of its life.
function Shatter.alpha(s: Shard, t: number): number
	local p = math.clamp(t / s.life, 0, 1)
	return 1 - p * p * p
end

-- How much a flat piece facing (nx, ny, nz) catches the light, 0..1; y points up here.
-- Only a narrow range of angles glints, so tumbling pieces flash one by one.
function Shatter.glint(nx: number, ny: number, nz: number): number
	-- Halfway between the light and the player, who looks straight on.
	local hx, hy, hz = SHINE.x, -SHINE.y, SHINE.z + 1
	local d = math.abs(nx * hx + ny * hy + nz * hz) / math.sqrt(hx * hx + hy * hy + hz * hz)
	return d ^ 24
end

return Shatter
