--!strict
-- Glass buttons: the pieces must cover the button exactly, wherever it is hit, break along
-- the cracks that were showing, and be gone quickly.

local Shatter = require("../src/shared/Shatter")

print("Shatter")

-- Twice-signed area either way round; corners must all turn the same way.
local function area(points: { Shatter.Point }): number
	local total = 0
	for i, p in points do
		local q, r = points[i % #points + 1], points[(i + 1) % #points + 1]
		total += p.x * q.y - q.x * p.y
		assert((q.x - p.x) * (r.y - q.y) - (q.y - p.y) * (r.x - q.x) > -1e-6, "pieces are convex")
	end
	return total / 2
end

for seed = 1, 60 do
	for _, size in { { 576, 124 }, { 210, 60 }, { 60, 60 } } do
		local w, h = size[1], size[2]
		-- Middle, corners, and well outside the button.
		for _, hit in { { 0, 0 }, { -w / 2, -h / 2 }, { w / 2, 0 }, { w * 3, -h * 9 } } do
			local broken = Shatter.new(seed, w, h, hit[1], hit[2])
			assert(#broken.shards == Shatter.SHARDS, "always the same number of pieces")
			assert(#broken.cracks <= Shatter.CRACKS, "never more cracks than there are lines")
			local total, triangles = 0, 0
			for _, s in broken.shards do
				local own = area(s.points)
				assert(own > 2, `no slivers ({own})`)
				total += own
				triangles += #s.points - 2
				for c, p in s.points do
					local q = s.points[c % #s.points + 1]
					assert(math.abs(p.x - q.x) + math.abs(p.y - q.y) > 1e-5, "no corner twice")
					assert(math.abs(s.x + p.x) <= w / 2 + 1e-6 and math.abs(s.y + p.y) <= h / 2 + 1e-6, "inside the button")
				end
				local x, y, z, rx, ry, rz = Shatter.pose(s, 0)
				assert(x == 0 and y == 0 and z == 0 and rx == 0 and ry == 0 and rz == 0, "starts in place")
				local _, _, later = Shatter.pose(s, 0.3)
				assert(later > 0, "flies towards you")
				assert(s.delay < 0.06, "breaks at once")
				assert(Shatter.alpha(s, 0) == 1, "solid at first")
				assert(s.life <= Shatter.DURATION and Shatter.alpha(s, Shatter.DURATION) == 0, "fades out completely")
			end
			assert(triangles <= Shatter.TRIANGLES, "never more triangles than there are parts")
			assert(math.abs(total - w * h) < 1e-3, "no holes and no overlaps")
			for _, c in broken.cracks do
				assert(Shatter.grown(c, 0) == 0 and Shatter.grown(c, Shatter.CRACK_TIME * 1.1) == 1, "cracks grow all the way")
			end
		end
	end
end

-- Fewer pieces still cover the whole pane (the loot box's glass).
for seed = 1, 40 do
	local broken = Shatter.new(seed, 230, 172, 28, -20, 12)
	local total = 0
	for _, s in broken.shards do
		total += area(s.points)
	end
	assert(#broken.shards == 12 and math.abs(total - 230 * 172) < 1e-3, "no holes with fewer pieces")
end

-- Splinters by the impact, plates far from it.
local near, nearCount, away, awayCount = 0, 0, 0, 0
for seed = 1, 40 do
	for _, s in Shatter.new(seed, 576, 124, 0, 0).shards do
		if math.sqrt(s.x * s.x + s.y * s.y) < 40 then
			near, nearCount = near + area(s.points), nearCount + 1
		elseif math.abs(s.x) > 150 then
			away, awayCount = away + area(s.points), awayCount + 1
		end
	end
end
assert(away / awayCount > 3 * near / nearCount, "pieces grow with distance from the impact")

-- Most pieces are dark at any moment; one turned the right way flashes.
assert(Shatter.glint(0, 0, 1) < 0.5 and Shatter.glint(1, 0, 0) < 0.05, "no glare face on")
assert(Shatter.glint(-0.202, 0.276, 0.94) > 0.9, "but it glints")
assert(Shatter.DURATION <= 0.7 and Shatter.CRACK_TIME <= 0.1, "quick")
local a, b = Shatter.new(5, 100, 40, 3, 3), Shatter.new(5, 100, 40, 3, 3)
assert(a.shards[7].vx == b.shards[7].vx and a.shards[7].x == b.shards[7].x, "same seed, same break")
