--!strict
-- What the rider that shows the way says to press: what's coming runs into the light on
-- time, and the drawing stays small enough for the frames that show it.

local BarArt = require("../src/shared/BarArt")
local Guide = require("../src/shared/Guide")
local GuideArt = require("../src/shared/GuideArt")

print("GuideArt")

local look: GuideArt.Look = { color = { 0, 229, 255 }, bright = { 255, 255, 255 }, phase = { 0, 220, 190 } }

local presses: { Guide.Press } = {}
for i = 1, 400 do
	presses[i] = if i > 60 and i <= 100 then "letgo" elseif i > 200 and i <= 232 then "phase" else "hold"
end

local c = BarArt.canvas()
local s = GuideArt.new()
local most = 0
for frame = 0, 1500 do
	local tick = frame * 0.33 -- and on past the end of the ride
	local press = presses[math.clamp(math.floor(tick) + 1, 1, #presses)]
	GuideArt.step(s, press, 1 / 60)
	GuideArt.paint(c, s, presses, tick, 1, look, false)
	most = math.max(most, c.count)
	for i = 1, c.count do
		local q = c.shapes[i]
		assert(q.x == q.x and math.abs(q.x) <= GuideArt.AHEAD and math.abs(q.y) <= 40, "stays in its strip")
	end
end
assert(most <= GuideArt.MAX_SHAPES, `{most} shapes`)
print(`  ok  {most} shapes at most`)

-- The light goes in when it says hold, and comes out when it says let go.
s = GuideArt.new()
for _ = 1, 6 do
	GuideArt.step(s, "hold", 1 / 60)
end
assert(s.down > 0.9, "in within a tenth of a second")
for _ = 1, 15 do
	GuideArt.step(s, "letgo", 1 / 60)
end
assert(s.down < 0.05)

-- The first dot of letting go reaches the light when it's time to let go, not before.
local function nearest(tick: number): number
	GuideArt.paint(c, s, presses, tick, 1, look, true)
	local x = math.huge
	for i = 1, c.count do
		local q = c.shapes[i]
		if q.w == 4 and q.h == 4 then
			x = math.min(x, q.x)
		end
	end
	return x
end
local tenTicks = nearest(40) - nearest(50)
assert(tenTicks > 30 and math.abs(nearest(50) - tenTicks) < 1, "it gets there at tick 60")
print("  ok  on time")
