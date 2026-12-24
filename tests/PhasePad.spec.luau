--!strict
-- The phone's PHASE button: every press answers at once, and the picture stays in bounds.

local BarArt = require("../src/shared/BarArt")
local PhasePad = require("../src/shared/PhasePad")

print("PhasePad")

local function ok(name: string, cond: boolean)
	if not cond then
		error(`FAILED: {name}`, 0)
	end
	print(`  ok  {name}`)
end

local DT = 1 / 60
local look: PhasePad.Look = { dark = { 0, 60, 55 }, color = { 0, 190, 155 }, bright = { 200, 255, 245 } }

-- Charging.
local s = PhasePad.new()
s.r = 37
for _ = 1, 60 do
	PhasePad.step(s, 0.5, false, false, true, DT)
end
PhasePad.press(s, 0.2, 0.1)
ok("too early: it says no", PhasePad.step(s, 0.5, false, false, true, DT) == "deny" and s.sinceDeny == 0)
PhasePad.release(s)
for _ = 1, 60 do
	PhasePad.step(s, 0.5, false, false, true, DT)
end
ok("and comes back to rest", s.down == 0 and select(1, PhasePad.cap(s)) == 0)

ok("full: ready, once", PhasePad.step(s, 1, true, false, true, DT) == "ready" and PhasePad.step(s, 1, true, false, true, DT) == nil)

-- A tap shorter than a frame, that starts the phase in the same frame.
PhasePad.press(s, 0, 0)
PhasePad.release(s)
ok("a press that phases goes off", PhasePad.step(s, 1, false, true, true, DT) == "fire")
local deepest = 0
for _ = 1, 6 do
	PhasePad.step(s, 1, false, true, true, DT)
	deepest = math.max(deepest, s.down)
end
ok("even the shortest tap pushes it in", deepest > 0.7)

-- Held: down within three frames, and it stays there.
s = PhasePad.new()
s.r = 37
PhasePad.press(s, 0, 0)
for _ = 1, 3 do
	PhasePad.step(s, 1, true, false, true, DT)
end
ok("it's in within 50 ms", s.down > 0.8)
for _ = 1, 60 do
	PhasePad.step(s, 1, true, false, true, DT)
end
ok("and stays in under the thumb", math.abs(s.down - 1) < 0.01)
PhasePad.release(s)
local lowest = 1
for _ = 1, 30 do
	PhasePad.step(s, 1, true, false, true, DT)
	lowest = math.min(lowest, s.down)
end
ok("let go, it springs past its rest", lowest < -0.1)

PhasePad.press(s, 0, 0)
ok("between runs a press is only a press", PhasePad.step(s, 0, false, false, false, DT) == "press")

-- Any mix of presses, frame rates and meters.
math.randomseed(4)
local function between(a: number, b: number): number
	return a + (b - a) * math.random()
end
local canvas = BarArt.canvas()
local most = 0
s = PhasePad.new()
s.r = 37
for _ = 1, 6000 do
	local roll = math.random()
	if roll < 0.05 then
		PhasePad.press(s, between(-3, 3), between(-3, 3))
	elseif roll < 0.12 then
		PhasePad.release(s)
	end
	local mode = math.floor(s.t / 0.8) % 3
	PhasePad.step(s, math.random(), mode == 1, mode == 2, true, between(0.004, 0.12))
	PhasePad.paint(canvas, s, look)
	most = math.max(most, canvas.count)
	for i = 1, canvas.count do
		local q = canvas.shapes[i]
		for _, v in { q.x, q.y, q.w, q.h, q.alpha, q.round, q.rot, q.ring, q.alpha2 } do
			assert(v == v and math.abs(v) < 1e5, `bad number {v} in shape {i}: {q.x} {q.y} {q.w} {q.h} {q.alpha} {q.round} {q.rot} {q.ring}, down {s.down}`)
		end
		for _, v in { q.r, q.g, q.b, q.r2, q.g2, q.b2 } do
			assert(v >= 0 and v <= 255, "bad colour")
		end
		assert(q.alpha >= 0 and q.alpha <= 1 and q.alpha2 >= 0 and q.alpha2 <= 1, "bad alpha")
		assert(math.sqrt(q.x * q.x + q.y * q.y) + math.min(q.w, q.h) / 2 <= s.r * PhasePad.REACH + 1, "too far out")
	end
end
print(`      at most {most} shapes`)
ok("it stays in bounds and never draws too much", most <= PhasePad.MAX_SHAPES)
