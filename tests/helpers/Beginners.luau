--!strict
-- A crowd of made-up people who have never played: they hold because the first board says
-- so, but most of them don't know when to let go in the air, and many never press phase or
-- press it at the wrong time. To see how many a level loses (helpers/Riders is for people who
-- know how to play).

local BikeSim = require("../../src/shared/BikeSim")
local Config = require("../../src/shared/Config")
local Track = require("../../src/shared/Track")

local Beginners = {}

export type Crowd = {
	finished: number,
	crashes: { [string]: number }, -- where and why, every time it happened
	slowest: number, -- seconds the slowest finisher took
	mostTries: number, -- crashes of the unluckiest finisher
}

-- Each rides until the finish, their first crash that ends the run, or `limit` seconds.
function Beginners.send(level: Track.CompiledLevel, count: number, seed: number, limit: number): Crowd
	local rng = seed
	local function between(lo: number, hi: number): number
		rng = (rng * 48271) % 2147483647
		return lo + (hi - lo) * rng / 2147483647
	end
	for _ = 1, 10 do
		between(0, 1)
	end
	local crowd: Crowd = { finished = 0, crashes = {}, slowest = 0, mostTries = 0 }
	for _ = 1, count do
		local s = BikeSim.newState(level)
		local kind = between(0, 1)
		local habit = if kind < 0.35 then "holds on" elseif kind < 0.55 then "taps" else "lets go"
		local late = between(-0.6, 1.6) -- radians past level that the spin stops at
		local phaseEvery = if between(0, 1) < 0.4 then math.huge else between(1, 6) -- seconds
		local slow = between(0.3, 6) -- seconds to press phase when stopped and told to
		local tapOn, tapOff = between(0.2, 0.7), between(0.1, 0.5)
		local stuck, crashes = 0, 0
		local lastX = s.x
		local events = {}
		while s.status == "running" and s.tick < limit * Config.TICK_RATE do
			local t = s.tick * Config.DT
			local hold = true
			if habit == "taps" then
				hold = t % (tapOn + tapOff) < tapOn
			elseif habit == "lets go" and not s.grounded then
				hold = s.airRotation + s.angVel / Config.Physics.spinDamping < 2 * math.pi + late - 0.6
			end
			stuck = if s.x == lastX then stuck + Config.DT else 0
			lastX = s.x
			local phase = stuck > slow or (phaseEvery < math.huge and t % phaseEvery < Config.DT)
			BikeSim.step(s, (if hold then BikeSim.INPUT_HOLD else 0) + (if phase then BikeSim.INPUT_PHASE else 0), level, events)
			for _, e in events do
				if e.kind == "Crash" then
					crashes += 1
					local where = `{e.reason} at {math.floor(s.x / 50) * 50}`
					crowd.crashes[where] = (crowd.crashes[where] or 0) + 1
				end
			end
			table.clear(events)
		end
		if s.status == "finished" then
			crowd.finished += 1
			crowd.slowest = math.max(crowd.slowest, s.tick * Config.DT)
			crowd.mostTries = math.max(crowd.mostTries, crashes)
		end
	end
	return crowd
end

return Beginners
