--!strict
-- How a glass button breaks: the crack pattern that spreads from the point you press, and
-- how each piece flies once it lets go. Pure maths, so it can be tested headless;
-- client/GlassFx draws it. The pieces fall apart along exactly the cracks you saw.
-- The pane is centred on (0, 0) with y pointing down, in pixels.

export type Point = { x: number, y: number }
export type Shard = {
	-- Corners relative to the shard's own centre.
	a: Point,
	b: Point,
	c: Point,
	x: number, -- centre, on the unbroken pane
	y: number,
	delay: number, -- the break spreads out from the impact
	vx: number, -- screen heights per second
	vy: number,
	vz: number, -- towards the player
	spinX: number, -- radians per second
	spinY: number,
	spinZ: number,
}
export type Crack = { from: Point, to: Point, start: number, stop: number } -- when it grows, 0..1
export type Break = { shards: { Shard }, cracks: { Crack }, impact: Point }

local Shatter = {}

Shatter.SHARDS = 36 -- always this many pieces, so they can be pooled
Shatter.CRACKS = 45 -- never more than this
local JITTER = 0.24 -- how far the corners of the pieces stray, in cells
local PULL = 0.36 -- how far the nearest one moves to meet the impact
Shatter.CRACK_TIME = 0.09 -- seconds for the cracks to reach the edge
Shatter.DURATION = 0.6 -- seconds until every piece is gone
local SPREAD_TIME = 0.05
local DRAG = 2.2
local GRAVITY = 1.1 -- screen heights per second squared
local EDGE = 0.06 -- the impact stays this far inside the pane (share of its size)

-- Break a `w` by `h` pane hit at (ix, iy). The same seed gives the same cracks.
function Shatter.new(seed: number, w: number, h: number, ix: number, iy: number): Break
	w, h = math.max(w, 1), math.max(h, 1)
	local function rand(k: number): number
		local v = math.sin(seed * 12.9898 + k * 78.233) * 43758.5453
		return v - math.floor(v)
	end
	local impact: Point = {
		x = math.clamp(ix, -w * (0.5 - EDGE), w * (0.5 - EDGE)),
		y = math.clamp(iy, -h * (0.5 - EDGE), h * (0.5 - EDGE)),
	}

	-- A crooked grid, one crossing pulled to the impact. Wide panes get more columns, so
	-- the pieces stay chunky.
	local cols, rows = 6, 3
	if w > 3 * h then
		cols, rows = 9, 2
	elseif h > w then
		cols, rows = 3, 6
	end
	local cw, ch = w / cols, h / rows
	local hitCol = math.clamp(math.round((impact.x + w / 2) / cw), 1, cols - 1)
	local hitRow = math.clamp(math.round((impact.y + h / 2) / ch), 1, rows - 1)
	local points: { { Point } } = {}
	for r = 0, rows do
		points[r] = {}
		for c = 0, cols do
			local x, y = c * cw - w / 2, r * ch - h / 2
			local dx = JITTER * cw * (2 * rand(r * 20 + c) - 1)
			local dy = JITTER * ch * (2 * rand(r * 20 + c + 0.5) - 1)
			if c == hitCol and r == hitRow then
				dx = math.clamp(impact.x - x, -PULL * cw, PULL * cw)
				dy = math.clamp(impact.y - y, -PULL * ch, PULL * ch)
			end
			-- Points on the edge stay on it.
			points[r][c] = {
				x = if c == 0 or c == cols then x else x + dx,
				y = if r == 0 or r == rows then y else y + dy,
			}
		end
	end

	local far = math.sqrt(w * w + h * h)
	local shards: { Shard } = {}
	local function add(p: Point, q: Point, r: Point)
		local k = #shards * 7 + 40
		local x, y = (p.x + q.x + r.x) / 3, (p.y + q.y + r.y) / 3
		local dx, dy = x - impact.x, y - impact.y
		local reach = math.sqrt(dx * dx + dy * dy)
		local ux, uy = dx / math.max(reach, 1), dy / math.max(reach, 1)
		local near = 1 - math.min(reach / far, 1) -- pieces by the impact fly hardest
		local out = 0.35 + 0.5 * near + 0.35 * rand(k)
		table.insert(shards, {
			a = { x = p.x - x, y = p.y - y },
			b = { x = q.x - x, y = q.y - y },
			c = { x = r.x - x, y = r.y - y },
			x = x,
			y = y,
			delay = SPREAD_TIME * reach / far,
			vx = ux * out + 0.3 * (rand(k + 1) - 0.5),
			vy = uy * out - 0.25 * rand(k + 2),
			vz = 0.5 + 1.6 * near * rand(k + 3),
			spinX = 14 * (rand(k + 4) - 0.5),
			spinY = 18 * (rand(k + 5) - 0.5),
			spinZ = 8 * (rand(k + 6) - 0.5),
		})
	end
	local cracks: { Crack } = {}
	local function crack(p: Point, q: Point)
		local dp = math.sqrt((p.x - impact.x) ^ 2 + (p.y - impact.y) ^ 2) / far
		local dq = math.sqrt((q.x - impact.x) ^ 2 + (q.y - impact.y) ^ 2) / far
		if dq < dp then -- grows away from the impact
			p, q, dp, dq = q, p, dq, dp
		end
		table.insert(cracks, { from = p, to = q, start = dp, stop = math.max(dq, dp + 0.05) })
	end
	for r = 0, rows - 1 do
		for c = 0, cols - 1 do
			local a, b, d, e = points[r][c], points[r][c + 1], points[r + 1][c + 1], points[r + 1][c]
			-- Split each cell along the diagonal that points at the impact.
			local toX, toY = (a.x + d.x) / 2 - impact.x, (a.y + d.y) / 2 - impact.y
			if toX * toY >= 0 then
				add(a, b, d)
				add(a, d, e)
				crack(a, d)
			else
				add(a, b, e)
				add(b, d, e)
				crack(b, e)
			end
			if r > 0 then
				crack(a, b)
			end
			if c > 0 then
				crack(a, e)
			end
		end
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
		s.vz * age, -- no drag: they keep coming at you
		s.spinX * age,
		s.spinY * age,
		s.spinZ * age
end

-- Opacity of the pieces: solid at first, gone at DURATION.
function Shatter.alpha(t: number): number
	local p = math.clamp(t / Shatter.DURATION, 0, 1)
	return 1 - p * p * p
end

return Shatter
