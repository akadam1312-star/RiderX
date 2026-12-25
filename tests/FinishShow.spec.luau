--!strict
-- Level end sequence: everything the server paid lands exactly once, stars light only when
-- the total on screen has earned them, and it is over quickly.

local FinishShow = require("../src/shared/FinishShow")
local Stars = require("../src/shared/Stars")

print("FinishShow")

local cases = 0
for _, score in { 0, 1, 7, 12, 40, 150 } do
	for _, timeBonus in { 0, 1, 10, 28 } do
		for _, shards in { 0, 1, 5, 10, 15 } do
			for _, xp in { 0, 75, 600 } do
				cases += 1
				local total = score + timeBonus
				local two, three = 11, 16
				local stars = if total >= three then 3 elseif total >= two then 2 else 1
				local plan = FinishShow.plan({
					score = score,
					timeBonus = timeBonus,
					stars = stars,
					two = two,
					three = three,
					xp = xp,
					shards = shards,
				})
				assert(plan.length < 5, `over quickly, took {plan.length}`)
				local seen: { [string]: number } = {}
				local lastShard, lastAt = 0, 0
				for _, b in plan.beats do
					assert(b.at >= lastAt and b.at <= plan.length, "beats in order, inside the sequence")
					lastAt = b.at
					seen[b.kind] = (seen[b.kind] or 0) + 1
					if b.kind == "star" then
						assert(b.n == seen.star, "stars light one after another")
						local need = if b.n == 1 then 0 elseif b.n == 2 then two else three
						assert(FinishShow.number(plan, b.at + 1e-6) >= need, "the total on screen has earned it")
					elseif b.kind == "shard" then
						assert(b.n > lastShard, "every shard that lands adds something")
						lastShard = b.n
					elseif b.kind == "xp" then
						assert(b.n == xp, "all the XP")
					end
				end
				assert(seen.star == stars and seen.points == 1 and seen.hint == 1, "once each")
				assert((seen.time or 0) == (if timeBonus > 0 then 1 else 0), "a time bonus only if there is one")
				assert((seen.xp or 0) == (if xp > 0 then 1 else 0), "XP only if there is some")
				assert(lastShard == shards, "all the shards")
				assert(FinishShow.number(plan, 0) == score or timeBonus == 0, "starts on the score")
				assert(FinishShow.number(plan, plan.length) == total, "ends on the total")

				-- Afterwards only the points are left, upright and at rest; nothing jumps on the way.
				local function check(name: string, pose: (number) -> FinishShow.Pose?)
					local last: FinishShow.Pose? = nil
					for i = 0, math.ceil(plan.length * 120) do
						local p = pose(i / 120)
						if p and last then
							local moved = math.sqrt((p.x - last.x) ^ 2 + (p.y - last.y) ^ 2)
							assert(moved < 0.08, `{name} jumps {moved}`)
						end
						if p then
							assert(p.scale > 0 and p.alpha >= 0 and p.alpha <= 1, "drawable")
						end
						last = p
					end
				end
				check("points", function(t)
					return FinishShow.points(plan, t)
				end)
				check("time", function(t)
					return FinishShow.time(plan, t)
				end)
				check("xp", function(t)
					return FinishShow.xp(plan.payout, t)
				end)
				check("shard", function(t)
					return FinishShow.shard(plan.payout, 1, t)
				end)
				local rest = FinishShow.points(plan, plan.length + 5) :: FinishShow.Pose
				assert(math.abs(rest.x - 0.5) < 1e-6 and math.abs(rest.rotation) < 1e-3 and math.abs(rest.scale - 1) < 1e-3, "at rest")
				assert(FinishShow.time(plan, plan.length) == nil and FinishShow.xp(plan.payout, plan.length) == nil, "gone")
				assert(FinishShow.shard(plan.payout, 1, plan.length) == nil, "gone")
			end
		end
	end
end
assert(cases == 360, "ran every case")

-- The star rule here is the real one for every level.
for id, th in Stars.LEVELS do
	local rate = Stars.rate(id, th.two, 60 * 200)
	local plan = FinishShow.plan({ score = th.two, timeBonus = 0, stars = rate.stars, two = th.two, three = th.three, xp = 50, shards = 5 })
	local stars = 0
	for _, b in plan.beats do
		if b.kind == "star" then
			stars += 1
		end
	end
	assert(stars == 2 and rate.stars == 2, `{id}: two stars at its threshold`)
end

-- With a win animation the same sequence plays further up, in the same order on screen and
-- clear of the part below.
do
	local input = { score = 20, timeBonus = 10, stars = 2, two = 11, three = 40, xp = 50, shards = 5 }
	local high = table.clone(input) :: FinishShow.Input
	high.raised = true
	local a, b = FinishShow.plan(input), FinishShow.plan(high)
	assert(#a.beats == #b.beats and a.length == b.length, "same timing")
	local rest = FinishShow.points(b, b.length) :: FinishShow.Pose
	assert(math.abs(rest.y - FinishShow.RAISED.points) < 1e-6, "points rest at the top")
	assert(b.payout.fromY == FinishShow.RAISED.points, "XP and shards come out of the points")
	for _, l in { FinishShow.MIDDLE, FinishShow.RAISED } do
		assert(l.stars < l.title and l.title < l.points and l.points < l.hint, "in order")
	end
	assert(FinishShow.RAISED.hint < 0.45 and FinishShow.RAISED.rank > 0.85, "the middle is free")
end
