--!strict
-- Level 15 "The Big Drop": the climb and the drop must really be big, the fall must
-- give time for several flips and still be landable, and the camera must pull back to
-- show the height.

local BikeSim = require("../src/shared/BikeSim")
local Bot = require("./helpers/Bot")
local CameraFrame = require("../src/shared/CameraFrame")
local Config = require("../src/shared/Config")
local Track = require("../src/shared/Track")
local def = require("../src/shared/Levels/Level15")

print("BigDrop")
local level = Track.compile(def)

local highest, lowestAfter = -math.huge, math.huge
local peakX = 0
for _, piece in def.pieces do
	for _, p in piece do
		if p.y > highest then
			highest, peakX = p.y, p.x
		end
	end
end
for _, piece in def.pieces do
	for _, p in piece do
		if p.x > peakX then
			lowestAfter = math.min(lowestAfter, p.y)
		end
	end
end
assert(highest >= 300, `climb only reaches {highest}`)
assert(highest - lowestAfter >= 280, `drop is only {highest - lowestAfter}`)
print(string.format("  climb to %.0f, drop of %.0f", highest, highest - lowestAfter))

-- Replays a bot run and returns the longest jump: air time, flips landed, and the
-- widest camera view on the way.
local function longestJump(maxFlips: number, usePhase: boolean, cruise: number?)
	Bot.cruise = cruise
	local r = Bot.run(level, maxFlips, usePhase, {})
	Bot.cruise = nil
	local s = BikeSim.newState(level)
	local best, bestFlips, airStart, widest = 0, 0, 0, 0
	for i = 1, #r.inputs do
		local wasGrounded = s.grounded
		local events = {}
		BikeSim.step(s, tonumber(string.sub(r.inputs, i, i)) or 0, level, events)
		if wasGrounded and not s.grounded then
			airStart = s.tick
		end
		widest = math.max(widest, (CameraFrame.target(level, s.x, s.y, s.grounded, s.tick * Config.DT)))
		for _, e in events do
			if e.kind == "Land" and (s.tick - airStart) / 60 > best then
				best, bestFlips = (s.tick - airStart) / 60, e.flips
			end
		end
		if s.status ~= "running" then
			break
		end
	end
	return r.state, best, bestFlips, widest
end

for _, case in {
	{ name = "phase off the edge", flips = 3, phase = true, cruise = nil :: number?, air = 3.0, minFlips = 3 },
	{ name = "no phase", flips = 3, phase = false, cruise = nil, air = 2.6, minFlips = 3 },
	{ name = "no flips", flips = 0, phase = false, cruise = nil, air = 2.6, minFlips = 0 },
	{ name = "steady 60", flips = 2, phase = false, cruise = 60, air = 2.0, minFlips = 2 },
} do
	local s, air, flips, widest = longestJump(case.flips, case.phase, case.cruise)
	print(string.format("  %-18s %-8s air=%.2fs flips=%d camera=%.0f", case.name, s.status, air, flips, widest))
	assert(s.status == "finished", `{case.name}: {s.status} {s.crashReason}`)
	assert(air >= case.air, `{case.name}: only {air}s of air on the drop`)
	assert(flips >= case.minFlips, `{case.name}: landed {flips} flips on the drop`)
	assert(widest >= 170, `{case.name}: camera only pulled back to {widest}`)
end

-- The camera stays normal on the flat start.
local d, lower = CameraFrame.target(level, 0, 0, true)
assert(d == CameraFrame.DISTANCE and lower == 0, "camera zoomed on the flat start")
print("  ok")
