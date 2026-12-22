--!strict
-- Wheel fire: blown by the ride's velocity, swings and settles, and leaves a short
-- trail that burns out fast.

local WheelFire = require("../src/shared/WheelFire")

print("WheelFire")

local DT = 1 / 60

local function run(s: WheelFire.State, frames: number, vx: number, vy: number, lit: boolean, x0: number?, y0: number?)
	local x, y = x0 or 0, y0 or 0
	for _ = 1, frames do
		x += vx * DT
		y += vy * DT
		WheelFire.step(s, vx, vy, -vx / 1.5, { x - 2, y, x + 2, y }, { 1.5, 1.5 }, lit, DT)
	end
	return x, y
end

local function angle(x: number, y: number): number
	return math.deg(math.atan2(y, x))
end

-- Standing still: flames rise.
local s = WheelFire.new(2)
run(s, 60, 0, 0, true)
local dx, dy = WheelFire.direction(s)
assert(math.abs(dx) < 0.01 and dy > 0.99, `still flames rise ({dx}, {dy})`)
print("  ok  still flames rise")

-- Riding right fast: flames stream back (left), a little up, and get longer.
s = WheelFire.new(2)
run(s, 120, 70, 0, true)
dx, dy = WheelFire.direction(s)
assert(dx < -0.9 and dy > 0.1, `forward speed streams flames back ({dx}, {dy})`)
assert(s.stretch > 1.2, `and stretches them ({s.stretch})`)
assert(s.swirl < 0, "clockwise spin drags them round clockwise")
-- Riding left: mirror image.
local m = WheelFire.new(2)
run(m, 120, -70, 0, true)
local mx = WheelFire.direction(m)
assert(math.abs(mx + dx) < 1e-6, "riding left mirrors it")
print("  ok  streams back with speed")

-- Falling: flames thrown up and forward-ish; climbing never digs them into the ground.
s = WheelFire.new(2)
run(s, 120, 30, -90, true)
dx, dy = WheelFire.direction(s)
assert(dy > 0.9, `falling throws them up ({dy})`)
s = WheelFire.new(2)
run(s, 120, 40, 120, true)
dx, dy = WheelFire.direction(s)
assert(dy >= -0.35, `launch drags them down only a little ({dy})`)
print("  ok  falls and launches")

-- Landing: falling then rolling. The base swings from up to back, overshoots past
-- the new direction, settles; the tips lag behind the base.
s = WheelFire.new(2)
local x, y = run(s, 60, 50, -80, true)
local goalX, goalY = WheelFire.target(50, 0)
local goal = angle(goalX, goalY)
local start = angle(WheelFire.direction(s))
local overshoot, tipLag = 0, 0
for _ = 1, 90 do
	x += 50 * DT
	WheelFire.step(s, 50, 0, -50 / 1.5, { x - 2, y, x + 2, y }, { 1.5, 1.5 }, true, DT)
	local a = angle(WheelFire.direction(s))
	overshoot = math.max(overshoot, a - goal)
	tipLag = math.max(tipLag, math.abs(angle(WheelFire.tipDirection(s)) - a))
end
assert(start < goal - 30, `before landing they point up ({start} vs {goal})`)
assert(overshoot > 2, `swings past the new direction ({overshoot} deg)`)
assert(tipLag > 3, `tips lag the base ({tipLag} deg)`)
assert(math.abs(angle(WheelFire.direction(s)) - goal) < 1.5, "and settles")
print("  ok  landing swing")

-- Trail: puffs spawn behind the wheels while lit, burn out within PUFF_LIFE, and
-- stop when the fire goes out.
local function alive(st: WheelFire.State): number
	local n = 0
	for _, ring in st.puffs do
		for _, p in ring do
			if p.age < WheelFire.PUFF_LIFE then
				n += 1
			end
		end
	end
	return n
end
s = WheelFire.new(2)
x, y = run(s, 60, 60, 0, true)
assert(alive(s) >= 6, `trail is burning ({alive(s)})`)
local behind = true
for w, ring in s.puffs do
	local cx = x + (if w == 1 then -2 else 2)
	for _, p in ring do
		if p.age < WheelFire.PUFF_LIFE then
			behind = behind and p.x < cx
			assert(p.size > 0 and p.size < 1.5, "puffs are smaller than the wheel")
		end
	end
end
assert(behind, "puffs are left behind the wheels")
x, y = run(s, math.ceil(WheelFire.PUFF_LIFE / DT) + 1, 60, 0, false, x, y)
assert(alive(s) == 0, "trail burns out once the fire is out")
print("  ok  trail")

-- Teleport (respawn) snuffs the trail.
s = WheelFire.new(2)
run(s, 30, 60, 0, true)
WheelFire.step(s, 60, 0, 0, { 500, 0, 504, 0 }, { 1.5, 1.5 }, false, DT)
assert(alive(s) == 0, "teleport clears the trail")
print("  ok  teleport")
