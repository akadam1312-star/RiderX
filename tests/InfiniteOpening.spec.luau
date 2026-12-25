--!strict
-- The main menu shows the opening of an infinite run, and PLAY rides on from that picture:
-- every run has to start exactly there.

local BikeSim = require("../src/shared/BikeSim")
local Infinite = require("../src/shared/Infinite")
local Track = require("../src/shared/Track")

local opening = Infinite.opening()
local parked = BikeSim.newState(opening)
assert(parked.grounded, "the ride stands on the ground")

local VIEW = 90 -- studs ahead of the ride that the riding view can show
for seed = 1, 40 do
	local course = Infinite.newCourse(seed * 7919)
	local s = BikeSim.newState(course)
	assert(s.x == parked.x and s.y == parked.y and s.angle == parked.angle, `seed {seed}: starts somewhere else`)
	for x = -40, VIEW, 5 do
		assert(Track.heightAt(course, x) == Track.heightAt(opening, x), `seed {seed}: other ground at {x}`)
	end
	for _, list in { course.def.spikes :: { any }, course.def.givers, course.def.obstacles or {}, course.def.shards or {} } do
		for _, thing in list do
			assert(thing.x > VIEW, `seed {seed}: something at {thing.x} that the menu doesn't show`)
		end
	end
end
print("ok: every infinite run starts where the menu shows it")
