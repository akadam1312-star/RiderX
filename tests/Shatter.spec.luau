--!strict
-- Glass buttons: the pieces must cover the button exactly, wherever it is hit, break along
-- the cracks that were showing, and be gone quickly.

local Shatter = require("../src/shared/Shatter")

print("Shatter")

local function area(a: Shatter.Point, b: Shatter.Point, c: Shatter.Point): number
	return math.abs((b.x - a.x) * (c.y - a.y) - (c.x - a.x) * (b.y - a.y)) / 2
end

for seed = 1, 60 do
	for _, size in { { 576, 124 }, { 210, 60 }, { 60, 60 } } do
		local w, h = size[1], size[2]
		-- Middle, corners, and well outside the button.
		for _, hit in { { 0, 0 }, { -w / 2, -h / 2 }, { w / 2, 0 }, { w * 3, -h * 9 } } do
			local broken = Shatter.new(seed, w, h, hit[1], hit[2])
			assert(#broken.shards == Shatter.SHARDS, "always the same number of pieces")
			assert(#broken.cracks <= Shatter.CRACKS, "never more cracks than there are lines")
			local total = 0
			for _, s in broken.shards do
				local own = area(s.a, s.b, s.c)
				assert(own > 0.5, "no slivers")
				total += own
				for _, p in { s.a, s.b, s.c } do
					assert(math.abs(s.x + p.x) <= w / 2 + 1e-6 and math.abs(s.y + p.y) <= h / 2 + 1e-6, "inside the button")
				end
				local x, y, z, rx, ry, rz = Shatter.pose(s, 0)
				assert(x == 0 and y == 0 and z == 0 and rx == 0 and ry == 0 and rz == 0, "starts in place")
				local _, _, later = Shatter.pose(s, 0.3)
				assert(later > 0, "flies towards you")
				assert(s.delay < 0.06, "breaks at once")
			end
			assert(math.abs(total - w * h) < 1e-3, "no holes and no overlaps")
			for _, c in broken.cracks do
				assert(Shatter.grown(c, 0) == 0 and Shatter.grown(c, Shatter.CRACK_TIME * 1.1) == 1, "cracks grow all the way")
			end
		end
	end
end

assert(Shatter.alpha(0) == 1 and Shatter.alpha(Shatter.DURATION) == 0, "fades out completely")
assert(Shatter.DURATION <= 0.7 and Shatter.CRACK_TIME <= 0.1, "quick")
local a, b = Shatter.new(5, 100, 40, 3, 3), Shatter.new(5, 100, 40, 3, 3)
assert(a.shards[7].vx == b.shards[7].vx and a.shards[7].x == b.shards[7].x, "same seed, same break")
