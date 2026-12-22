--!strict
-- GUI motion maths: counts end exactly on the real number, bars never overshoot, and
-- cascades stay short however long the list is.

local UiMotion = require("../src/shared/UiMotion")

print("UiMotion")

-- Counting up and down: starts at `from`, never goes backwards, ends exactly on `to`.
for _, pair in { { 0, 120 }, { 45, 5 }, { 7, 7 }, { 3, 4 } } do
	local from, to = pair[1], pair[2]
	local seconds = UiMotion.countSeconds(from, to)
	assert(seconds >= 0.3 and seconds <= 1.1, "a count is quick")
	assert(UiMotion.countAt(from, to, 0, seconds) == from, "starts at the old number")
	local last = from
	for i = 0, 60 do
		local v = UiMotion.countAt(from, to, seconds * i / 60, seconds)
		assert(v % 1 == 0, "whole numbers only")
		assert(if to >= from then v >= last else v <= last, "never goes backwards")
		last = v
	end
	assert(last == to and UiMotion.countAt(from, to, 99, seconds) == to, "ends on the real number")
end
assert(UiMotion.countAt(0, 10, 0, 0) == 10, "no duration: straight there")

-- Bars: reach the target, never pass it, and move the same at 30 and 120 fps.
local v = 0
for _ = 1, 240 do
	local n = UiMotion.approach(v, 1, 12, 1 / 60)
	assert(n >= v and n <= 1, "no overshoot")
	v = n
end
assert(v == 1, "arrives")
local a, b = 0, 0
for _ = 1, 3 do
	a = UiMotion.approach(a, 1, 12, 1 / 30)
end
for _ = 1, 12 do
	b = UiMotion.approach(b, 1, 12, 1 / 120)
end
assert(math.abs(a - b) < 1e-6, "frame rate does not matter")

-- Cascades.
assert(UiMotion.stagger(1, 0.03, 0.3) == 0, "first one starts at once")
assert(UiMotion.stagger(3, 0.03, 0.3) > UiMotion.stagger(2, 0.03, 0.3), "one after another")
assert(UiMotion.stagger(500, 0.03, 0.3) == 0.3, "long lists are capped")

-- Flicker always ends fully lit.
assert(UiMotion.flicker(0.02) < 1 and UiMotion.flicker(0.3) == 1, "flickers, then steady")

-- Hearing the music: a steady kick every half second is felt on every hit, silence is still.
local ear = UiMotion.newBeat()
local hits = 0
for i = 0, 60 * 8 - 1 do
	local before = ear.glow
	UiMotion.hear(ear, if i % 30 < 4 then 600 else 220, 1 / 60)
	if ear.glow > before then
		hits += 1
	end
	assert(ear.level >= 0 and ear.level <= 1 and ear.glow >= 0 and ear.glow <= 1, "stays in range")
end
assert(hits >= 15 and hits <= 17, `one pulse per beat, got {hits}`)
local silent = UiMotion.newBeat()
for _ = 1, 120 do
	UiMotion.hear(silent, 0, 1 / 60)
end
assert(silent.level == 0 and silent.glow == 0, "no music, no pulse")

-- The hidden ride's "?": always moving a little, never far, never jumping between frames.
local lastTurn, lastHeight = UiMotion.mystery(0)
local mostTurn, brightest, dimmest = 0, 0, 1
for i = 1, 60 * 30 do
	local turn, height, glow = UiMotion.mystery(i / 60)
	assert(math.abs(turn) < 25 and math.abs(height) <= 1, "stays in its place")
	assert(glow >= 0 and glow <= 1, "brightness in range")
	assert(math.abs(turn - lastTurn) < 9 and math.abs(height - lastHeight) < 0.1, "no jumps")
	mostTurn = math.max(mostTurn, math.abs(turn))
	brightest, dimmest = math.max(brightest, glow), math.min(dimmest, glow)
	lastTurn, lastHeight = turn, height
end
assert(mostTurn > 10 and brightest - dimmest > 0.4, "enough to notice")

-- Letter flips start and end upright, on the line.
for _, p in { 0, 1, 2 } do
	local turn, hop = UiMotion.letterFlip(p)
	assert(math.abs(turn) < 1e-6 and math.abs(hop) < 1e-6, "ends where it started")
end
