--!strict
-- The simple but tricky infinite sections: each has a way through however you arrive, the
-- ones that should punish riding flat out do, and none can trap a rider who comes to a
-- stop on the way up.

local BikeSim = require("../src/shared/BikeSim")
local Bot = require("./helpers/Bot")
local Fairness = require("./helpers/Fairness")
local Infinite = require("../src/shared/Infinite")
local InfiniteTricky = require("../src/shared/InfiniteTricky")
local LevelKit = require("../src/shared/LevelKit")
local Track = require("../src/shared/Track")

print("InfiniteTricky")

local seed = 91
local function between(a: number, b: number): number
	seed = (seed * 48271) % 2147483647
	return a + (b - a) * seed / 2147483647
end

local function course(build: (LevelKit.Kit) -> (), runUp: number, afterPhase: boolean?): (Track.CompiledLevel, number, number)
	local k = LevelKit.new(-40, 0)
	LevelKit.flat(k, runUp)
	if afterPhase then
		-- As Infinite lays it out: a phase section, then the run-up that follows one.
		LevelKit.giver(k, 10)
		LevelKit.spikes(k, 50, 3)
		LevelKit.flat(k, 130 + 75)
	end
	local from = k.x
	build(k)
	local to = k.x
	LevelKit.flat(k, 200)
	local level = Track.compile(LevelKit.build(k, "tricky", "Tricky", -150))
	level.def.fallDepth = Infinite.FALL_DEPTH
	return level, from, to
end

local function finishes(level: Track.CompiledLevel, cruise: number?, coasts: { Bot.Coast }): boolean
	Bot.cruise = cruise
	local done = Bot.run(level, 0, true, coasts).state.status == "finished"
	Bot.cruise = nil
	return done
end

-- Some way through: a steady pace first, then easing off here and there.
local function passable(level: Track.CompiledLevel, from: number, to: number): boolean
	for pace = 55, 95, 5 do
		if finishes(level, if pace > 90 then nil else pace, {}) then
			return true
		end
	end
	for try = 1, 80 do
		local coasts = {}
		for _ = 1, 1 + try % 3 do
			local x = between(from - 60, to)
			table.insert(coasts, { x0 = x, x1 = x + between(10, 90) })
		end
		if finishes(level, if try % 2 == 0 then nil else between(55, 90), coasts) then
			return true
		end
	end
	return false
end

local punishes = { ["low bridge"] = true, ["hanging bar"] = true, ["short island"] = true, ["two islands"] = true, ["under and over"] = true }

for _, c in InfiniteTricky do
	for i = 1, 8 do
		local level, from, to = course(c.build, 110 + i * 37)
		Fairness.check(c.name, level.def)
		assert(passable(level, from, to), `{c.name}: no way through after a run-up of {110 + i * 37}`)
		if not c.fussy then
			local fast, a, b = course(c.build, 110 + i * 37, true)
			assert(passable(fast, a, b), `{c.name}: no way through at phase speed`)
		end
	end
	if punishes[c.name] then
		-- A short run-up, so there's no phase saved up to get out of it with.
		assert(not finishes(course(c.build, 150), nil, {}), `{c.name}: riding flat out gets through`)
	end

	-- Stopped dead anywhere on a curve that joins the road: the throttle alone gets going again.
	local level = course(c.build, 150)
	for i, curve in level.curves do
		for s = 3, curve.length - 3, 3 do
			local b = BikeSim.newState(level)
			b.curve, b.curveS, b.speed = i, s, 0
			for _ = 1, 60 * 6 do
				BikeSim.step(b, BikeSim.INPUT_HOLD, level)
				if b.curve ~= i or b.status ~= "running" then
					break
				end
			end
			assert(b.curve ~= i or b.status ~= "running", `{c.name}: stuck on curve {i} at {s}`)
		end
	end
	-- And no plain ground is too steep to climb for a rider who rolled back down it.
	for _, p in level.def.pieces do
		for j = 2, #p do
			local slope = math.atan2(p[j].y - p[j - 1].y, p[j].x - p[j - 1].x)
			assert(slope < math.rad(41), `{c.name}: ground too steep to climb from a stop`)
		end
	end
	print(`  {c.name}: ok`)
end
