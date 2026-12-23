--!strict
-- Visual effects maths: camera shake stays small and settles; the spark pool is
-- bounded, recycles when full and every spark fades out and dies.

local Impact = require("../src/shared/Impact")
local Rings = require("../src/shared/Rings")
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
assert(maxOff <= 1.8 + 1e-6 and maxRoll <= 0.035 + 1e-6, `bounded ({maxOff}, {maxRoll})`)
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
		local len, _, tr, width, heat = Sparks.look(sp)
		assert(width == sp.width and heat == 1, "full width and white-hot at birth")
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
		local _, _, tr, width, heat = Sparks.look(sp)
		assert(width > 0 and width < sp.width and heat < 1, "they thin out and cool")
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

-- A kick shoves the view the way it's pointed, bounces back and settles; slow frames and
-- piled-up kicks stay bounded.
for _, dt in { 1 / 240, DT, 1 / 15, 0.5 } do
	s = Shake.new()
	Shake.kick(s, 0, -45)
	local low, last = 0, 0
	for _ = 1, math.ceil(1.5 / math.min(dt, 0.1)) do
		local kx, ky = Shake.stepKick(s, dt)
		assert(kx == 0, "no sideways drift")
		low, last = math.min(low, ky), ky
	end
	assert(low < -0.5 and low >= -2.2, `kick dips the view ({low} at dt {dt})`)
	assert(math.abs(last) < 0.02, `and settles ({last} at dt {dt})`)
end
s = Shake.new()
for _ = 1, 20 do
	Shake.kick(s, 60, 60)
	local kx, ky = Shake.stepKick(s, DT)
	assert(math.abs(kx) <= 2.2 and math.abs(ky) <= 2.2, "kicks are capped")
end
print("  ok  kick")

-- Impact: riding over bumps does nothing, and effects grow with flips, a perfect landing
-- and how hard you come down.
local flat = Impact.closing(60, -40, 0)
assert(math.abs(flat - 40) < 1e-6, "falling onto flat ground")
assert(Impact.closing(60, 40, 0) == 0, "moving away is not a hit")
assert(Impact.closing(60, -60 * math.tan(0.5), -0.5) < 1e-6, "sliding along a slope is not a hit")
local bump = Impact.landing(0, false, 10)
assert(bump.power == 0 and bump.shake == 0 and bump.kick == 0 and bump.ring == 0, "a bump shows nothing")
assert(Impact.landing(0, false, 80).power > 0, "a big drop lands hard without flips")
assert(Impact.landing(0, false, 80).ring == 0, "but the ring is for flips")
for flips = 1, 6 do
	local a, b = Impact.landing(flips, false, 40), Impact.landing(flips + 1, false, 40)
	assert(b.power >= a.power and b.shake >= a.shake and b.ring >= a.ring and b.sparks >= a.sparks, "more flips, more oomph")
	assert(Impact.landing(flips, true, 40).power > a.power, "perfect hits harder")
	assert(Impact.landing(flips, false, 90).power > a.power, "a bigger drop hits harder")
end
for flips = 0, 9 do
	for _, perfect in { false, true } do
		for _, closing in { 0, 40, 400 } do
			local h = Impact.landing(flips, perfect, closing)
			assert(h.power <= 1 and h.shake < Impact.crash(0).shake, "a crash is always the biggest jolt")
			assert(h.flash <= Impact.MAX_FLASH, "flash is capped")
		end
	end
end
assert(Impact.crash(120).sparks > Impact.crash(0).sparks, "faster crashes throw more")
assert(Impact.FLASH_GAP >= 1 / 3, "at most three flashes a second")
print("  ok  impact")

-- Rings open outward, thin and fade, wait for their delay, and the pool never grows.
local rings = Rings.new(3)
Rings.burst(rings, 5, 2, { to = 10, from = 1, tint = "white", life = 0.5, delay = 0.1 })
local ring = rings.slots[1]
local _, _, hidden = Rings.look(ring)
assert(hidden == 1, "unseen until its delay is up")
local lastR, lastTr = 0, 0
for _ = 1, 35 do
	Rings.step(rings, DT)
	if ring.alive and ring.age >= 0 then
		local radius, width, tr = Rings.look(ring)
		assert(radius >= lastR and tr >= lastTr and width > 0, "opens and fades")
		assert(radius <= 10, "stops at its size")
		lastR, lastTr = radius, tr
	end
end
assert(lastR > 9, "gets there")
Rings.step(rings, 0.1)
assert(not ring.alive, "and dies")
-- A landing dome stays above the ground, and leans with the slope.
Rings.burst(rings, 0, 0, { to = 4, tint = "cyan", arc = math.pi, angle = 0.4 })
for i = 1, 12 do
	local mx, my, len = Rings.stroke(rings.slots[1], 4, i, 12)
	assert(len > 0 and -mx * math.sin(0.4) + my * math.cos(0.4) > 0, "dome sits on the slope")
end
assert(Rings.taper(rings.slots[1], 1, 12) < 0.4 and Rings.taper(rings.slots[1], 6, 12) > 0.95, "its ends are fine")
-- A leaning circle is heaviest the way it leans.
Rings.clear(rings)
Rings.burst(rings, 0, 0, { to = 4, tint = "cyan", lean = 0 })
for i = 1, 12 do
	local mx = Rings.stroke(rings.slots[1], 4, i, 12)
	local heavy = Rings.taper(rings.slots[1], i, 12)
	assert(heavy > 0 and heavy <= 1 and (heavy > 0.4) == (mx > 0.1), "crescent leans right")
end
for _ = 1, 10 do
	Rings.burst(rings, 0, 0, { to = 4, tint = "cyan" })
end
assert(#rings.slots == 3, "bounded")
Rings.clear(rings)
assert(not rings.slots[1].alive, "clear")
print("  ok  rings")
