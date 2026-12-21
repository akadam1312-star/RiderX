--!strict
-- Visual effects maths: camera shake stays small and settles; the spark pool is
-- bounded, recycles when full and every spark fades out and dies.

local Shake = require("../src/shared/Shake")
local Sparks = require("../src/shared/Sparks")

print("Fx")

local DT = 1 / 60

-- Shake: nothing without trauma, bounded at full trauma, small for a nudge, settles.
local s = Shake.new()
local x, y, r = Shake.step(s, DT)
assert(x == 0 and y == 0 and r == 0, "no trauma, no shake")
Shake.add(s, 5)
assert(s.trauma == 1, "trauma caps at 1")
local maxOff, maxRoll = 0, 0
for _ = 1, 120 do
	x, y, r = Shake.step(s, DT)
	maxOff = math.max(maxOff, math.abs(x), math.abs(y))
	maxRoll = math.max(maxRoll, math.abs(r))
end
assert(maxOff <= 1.1 + 1e-6 and maxRoll <= 0.035 + 1e-6, `bounded ({maxOff}, {maxRoll})`)
assert(maxOff > 0.2, "a crash visibly shakes")
x, y, r = Shake.step(s, DT)
assert(x == 0 and y == 0 and r == 0, `settles within ~1 s (trauma {s.trauma})`)

s = Shake.new()
Shake.add(s, 0.12)
local nudge = 0
for _ = 1, 60 do
	x, y = Shake.step(s, DT)
	nudge = math.max(nudge, math.abs(x), math.abs(y))
end
assert(nudge < 0.03, `a nudge barely moves the camera ({nudge})`)
Shake.add(s, -3)
assert(s.trauma >= 0, "negative jolts are ignored")
Shake.add(s, 0.5)
Shake.reset(s)
x = Shake.step(s, DT)
assert(x == 0, "reset stops it")
print("  ok  shake")

-- Sparks: a burst lights the asked count, they fall, fade, and die.
local pool = Sparks.new(32)
Sparks.burst(pool, 10, 5, { count = 12, tint = "cyan", speed = 20, life = 0.4 })
assert(Sparks.liveCount(pool) == 12, "burst lights 12")
for _, sp in pool.slots do
	if sp.alive then
		local len, _, tr = Sparks.look(sp)
		assert(len > 0 and tr >= 0 and tr < 1, "visible at birth")
		assert(sp.vy >= 0, "default burst goes upward")
	end
end
local lastT = 0
for _ = 1, 10 do
	Sparks.step(pool, DT)
end
for _, sp in pool.slots do
	if sp.alive then
		local _, _, tr = Sparks.look(sp)
		lastT = math.max(lastT, tr)
	end
end
assert(lastT > 0.15, "they fade")
for _ = 1, 60 do
	Sparks.step(pool, DT)
end
assert(Sparks.liveCount(pool) == 0, "all dead within a second")
print("  ok  burst life")

-- Gravity pulls them down; zero gravity streaks keep going along their angle.
pool = Sparks.new(8)
Sparks.burst(pool, 0, 0, { count = 1, tint = "white", speed = 10, spread = 0, angle = 0, gravity = 0, drag = 0, life = 1 })
for _ = 1, 30 do
	Sparks.step(pool, DT)
end
local sp = pool.slots[1]
assert(sp.alive and sp.x > 2 and math.abs(sp.y) < 1e-6, "streak keeps its line")
local _, ang = Sparks.look(sp)
assert(math.abs(ang) < 1e-6, "drawn along its velocity")
Sparks.burst(pool, 0, 0, { count = 1, tint = "white", speed = 1, spread = 0, angle = 0, gravity = 60, life = 1 })
local g = pool.slots[2]
for _ = 1, 20 do
	Sparks.step(pool, DT)
end
assert(g.y < -1, "gravity pulls sparks down")
print("  ok  motion")

-- The pool never grows; a flood recycles slots.
pool = Sparks.new(16)
for _ = 1, 10 do
	Sparks.burst(pool, 0, 0, { count = 9, tint = "cyan", speed = 5 })
end
assert(#pool.slots == 16 and Sparks.liveCount(pool) == 16, "bounded pool")
Sparks.clear(pool)
assert(Sparks.liveCount(pool) == 0, "clear")
print("  ok  pool")
