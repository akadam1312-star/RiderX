--!strict
-- The rider's head wobble: lags, bounces and settles, and never strays far.

local HeadWobble = require("../src/shared/HeadWobble")

print("HeadWobble")

local DT = 1 / 60

local function run(s: HeadWobble.State, frames: number, vx: number, vy: number, spin: number, angle: number)
	for _ = 1, frames do
		HeadWobble.step(s, vx, vy, spin, angle, DT)
	end
end

-- Landing: falling fast, then stopped dead. The head dips, bounces back up, settles.
local s = HeadWobble.new()
run(s, 10, 30, -60, 0, 0)
assert(math.abs(s.oy) < 1e-6, "steady falling leaves the head at rest")
HeadWobble.step(s, 30, 0, 0, 0, DT)
local minY, maxY = 0, 0
for _ = 1, 30 do
	HeadWobble.step(s, 30, 0, 0, 0, DT)
	minY = math.min(minY, s.oy)
	maxY = math.max(maxY, s.oy)
end
assert(minY < -0.08, `landing dips the head ({minY})`)
assert(maxY > 0.005, `and it springs back past rest ({maxY})`)
assert(minY >= -0.22 - 1e-6, "but never too far")
run(s, 180, 30, 0, 0, 0)
assert(math.abs(s.ox) < 0.005 and math.abs(s.oy) < 0.005 and math.abs(s.tilt) < 0.005, "settles")
print("  ok  landing bounce")

-- Speeding up: head lags back and tips back.
s = HeadWobble.new()
run(s, 2, 0, 0, 0, 0)
local peakX, peakTilt = 0, 0
for i = 1, 20 do
	HeadWobble.step(s, i * 2, 0, 0, 0, DT)
	peakX = math.min(peakX, s.ox)
	peakTilt = math.max(peakTilt, s.tilt)
end
assert(peakX < 0 and peakTilt > 0, "accelerating pulls the head back")
print("  ok  acceleration")

-- Flip starts: the head swings against the spin, in body space even upside down.
s = HeadWobble.new()
run(s, 2, 30, 0, 0, math.pi)
HeadWobble.step(s, 30, 0, 8, math.pi, DT)
assert(s.tiltVel < 0, "flip start swings the head the other way")
run(s, 600, 30, 0, 8, math.pi)
assert(math.abs(s.tilt) < 0.005, "steady spin settles")
print("  ok  flips")

-- Huge frame hitches stay stable and bounded.
s = HeadWobble.new()
HeadWobble.step(s, 0, 0, 0, 0, DT)
HeadWobble.step(s, 0, 500, -200, 0, 0.5)
assert(math.abs(s.ox) <= 0.22 + 1e-6 and math.abs(s.oy) <= 0.22 + 1e-6 and math.abs(s.tilt) <= 0.45 + 1e-6, "bounded")
HeadWobble.reset(s)
assert(s.ox == 0 and s.tilt == 0, "reset")
print("  ok  bounded")

-- A driver's head moves more than a rider's but stays inside its window.
local room = { back = 0.2, front = 0.1, up = 0.05, down = 0.08 }
s = HeadWobble.new()
run(s, 10, 30, -60, 0, 0)
local lowest, nod, far = 0, 0, 0
for i = 1, 90 do
	HeadWobble.step(s, if i > 45 then 60 else 30, 0, 0, 0, DT)
	local ox, oy, tilt = HeadWobble.inWindow(s, room)
	assert(ox >= -room.back and ox <= room.front and oy >= -room.down and oy <= room.up, "stays in the window")
	lowest, nod, far = math.min(lowest, oy), math.min(nod, tilt), math.min(far, ox)
end
assert(lowest < -0.05 and nod < -0.2, `a landing dips and nods the driver ({lowest}, {nod})`)
assert(far < -0.1, `speeding up throws the driver back ({far})`)
print("  ok  drivers")
