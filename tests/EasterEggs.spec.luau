--!strict
-- Menu secrets: the list and the detectors that notice them.

local EasterEggs = require("../src/shared/EasterEggs")

print("EasterEggs")

local function ok(name: string, cond: boolean)
	if not cond then
		error(`FAILED: {name}`, 0)
	end
	print(`  ok  {name}`)
end

for _, e in EasterEggs.LIST do
	assert(EasterEggs.get(e.id) == e, `get {e.id}`)
end
ok(`{EasterEggs.COUNT} secrets`, EasterEggs.COUNT == #EasterEggs.LIST and EasterEggs.get("nope") == nil)

-- Taps: need N inside the window.
do
	local s = EasterEggs.newTaps()
	local hit = false
	for i = 1, 9 do
		hit = hit or EasterEggs.tap(s, i * 0.3, 10, 4)
	end
	ok("9 taps aren't enough", not hit)
	ok("build-up shows 9/10", math.abs(EasterEggs.tapLevel(s, 2.7, 10, 4) - 0.9) < 1e-9)
	ok("the 10th tap does it", EasterEggs.tap(s, 3.0, 10, 4))
	ok("and counting starts over", not EasterEggs.tap(s, 3.1, 10, 4) and #s.times == 1)
	local slow = EasterEggs.newTaps()
	hit = false
	for i = 1, 20 do
		hit = hit or EasterEggs.tap(slow, i * 0.5, 10, 4)
	end
	ok("slow taps never get there", not hit)
	ok("old taps fade from the build-up", EasterEggs.tapLevel(slow, 100, 10, 4) == 0)
end

-- Sweep: letters 1..n in order, quickly.
do
	local s = EasterEggs.newSweep()
	local hit = false
	for i = 1, 12 do
		hit = EasterEggs.sweep(s, i, i * 0.08, 12, 1.5)
	end
	ok("a quick sweep along the word", hit)
	s = EasterEggs.newSweep()
	hit = false
	for i = 1, 12 do
		hit = hit or EasterEggs.sweep(s, i, i * 0.2, 12, 1.5)
	end
	ok("too slow doesn't count", not hit)
	s = EasterEggs.newSweep()
	hit = false
	for i = 12, 1, -1 do
		hit = hit or EasterEggs.sweep(s, i, (12 - i) * 0.05, 12, 1.5)
	end
	ok("backwards doesn't count", not hit)
	s = EasterEggs.newSweep()
	hit = false
	for _, i in { 1, 2, 3, 5, 6, 7, 8, 9, 10, 11, 12 } do
		hit = hit or EasterEggs.sweep(s, i, 0.1, 12, 1.5)
	end
	ok("skipping a letter doesn't count", not hit)
end

-- Typing the code.
do
	local s = EasterEggs.newTyped()
	local hit = false
	for _, c in { "X", "F", "L", "I" } do
		hit = hit or EasterEggs.type(s, c, "FLIP")
	end
	ok("not until the last letter", not hit)
	ok("F L I P", EasterEggs.type(s, "p", "FLIP"))
	ok("starts over after", not EasterEggs.type(s, "P", "FLIP"))
end

ok("found counts only real secrets", EasterEggs.countFound({ "wave", "gone", "motes" }) == 2)
