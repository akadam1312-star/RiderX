--!strict
-- Infinite end screen: every point is counted once, the high score moment comes exactly
-- when the number passes the old one, and nothing jumps around on the way.

local FinishShow = require("../src/shared/FinishShow")
local Infinite = require("../src/shared/Infinite")
local InfiniteShow = require("../src/shared/InfiniteShow")

print("InfiniteShow")

local cases = 0
for _, flips in { 0, 1, 9, 60, 400 } do
	for _, sections in { 0, 2, 27, 300 } do
		for _, distance in { 0, 1, 12 } do
			for _, best in { 0, 1, 30, 84, 5000 } do
				for _, shards in { 0, 3, 25 } do
					cases += 1
					local total = flips + sections + distance
					local plan = InfiniteShow.plan({
						breakdown = {
							flips = flips,
							flipPoints = flips,
							sections = sections // 3,
							sectionPoints = sections,
							meters = distance * 100,
							distancePoints = distance,
							previousBest = best,
						},
						xp = flips * 5,
						shards = shards,
					})
					assert(plan.total == total and plan.isBest == (total > best), "total and record")
					assert(plan.finalAt < 5 and plan.length < 7, `over in time, took {plan.length}`)

					local seen: { [string]: number } = {}
					local lastAt, landed = 0, 0
					for _, b in plan.beats do
						assert(b.at >= lastAt and b.at <= plan.length, "beats in order, inside the sequence")
						lastAt = b.at
						seen[b.kind] = (seen[b.kind] or 0) + 1
						if b.kind == "best" then
							assert(InfiniteShow.number(plan, b.at + 1e-6) > best, "the number has passed the old best")
							if best > 0 then
								assert(InfiniteShow.number(plan, b.at - 0.03) <= best, "and only just")
							end
						elseif b.kind == "shard" then
							landed = b.n
						end
					end
					assert(seen.open == 1 and seen.final == 1 and seen.hint == 1 and seen.card == 3, "once each")
					assert((seen.best or 0) == (if total > best then 1 else 0), "gold only for a record")
					assert(landed == shards, "all the shards")
					assert((seen.xp or 0) == (if flips > 0 then 1 else 0), "XP only if there is some")

					-- The number only climbs, and is complete at the final beat.
					local last = 0
					for i = 0, math.ceil(plan.length * 60) do
						local t = i / 60
						local n = InfiniteShow.number(plan, t)
						assert(n >= last and n <= total, "climbs to the total")
						last = n
						local revs = InfiniteShow.revs(plan, t)
						assert(revs >= 0 and revs <= 1, "on the dial")
					end
					assert(InfiniteShow.number(plan, plan.finalAt) == total, "complete at the final beat")
					local mark = InfiniteShow.mark(plan)
					assert((mark ~= nil) == (best > 0) and (mark or 0) <= 1, "old best on the dial")
					if mark and total < best then
						assert(InfiniteShow.revs(plan, plan.length) < mark, "short of the mark")
					elseif mark and total > best then
						assert(InfiniteShow.revs(plan, plan.length) > mark, "past the mark")
					end

					local function check(name: string, pose: (number) -> FinishShow.Pose?)
						local before: FinishShow.Pose? = nil
						for i = 0, math.ceil(plan.length * 120) do
							local p = pose(i / 120)
							if p then
								assert(p.scale >= 0 and p.alpha >= 0 and p.alpha <= 1, `{name} drawable`)
								if before then
									local moved = math.abs(p.x - before.x) + math.abs(p.y - before.y)
									assert(moved < 0.08, `{name} jumps {moved}`)
								end
							end
							before = p
						end
					end
					check("dial", function(t)
						return InfiniteShow.dial(plan, t)
					end)
					check("points", function(t)
						return InfiniteShow.points(plan, t)
					end)
					for i = 1, 3 do
						check("card", function(t)
							return InfiniteShow.card(plan, i, t)
						end)
						check("lift", function(t)
							return InfiniteShow.lift(plan, i, t)
						end)
						assert(InfiniteShow.lift(plan, i, plan.finalAt) == nil, "all points are in")
					end
					local rest = InfiniteShow.points(plan, plan.length + 5) :: FinishShow.Pose
					assert(math.abs(rest.scale - 1) < 1e-3 and math.abs(rest.rotation) < 1e-3, "at rest, full size")
				end
			end
		end
	end
end
print(`  {cases} runs ok`)

-- The breakdown the server sends adds up to the score it saves.
do
	local level, gen = Infinite.newCourse(4711)
	local state = require("../src/shared/BikeSim").newState(level)
	for _, x in { 0, 300, 900, 2500 } do
		state.maxX = x
		state.score = 17
		state.totalFlips = 12
		local b = Infinite.breakdown(state, gen.layout, 40)
		assert(b.flipPoints + b.sectionPoints + b.distancePoints == Infinite.score(state, gen.layout), "adds up")
		assert(b.flips == 12 and b.previousBest == 40 and (b.sections > 0) == (b.sectionPoints > 0), "details")
	end
	print("  breakdown adds up to the score")
end
