--!strict
-- Mix rules for the music: muffled when idle, louder with flips, brighter in phase.

local MusicConfig = require("../src/shared/MusicConfig")
local MusicMix = require("../src/shared/MusicMix")

print("Music")

local idle = MusicMix.target({ riding = false, phasing = false, chain = 0 })
local ride = MusicMix.target({ riding = true, phasing = false, chain = 0 })
local chain2 = MusicMix.target({ riding = true, phasing = false, chain = 2 })
local chain99 = MusicMix.target({ riding = true, phasing = false, chain = 99 })
local phase = MusicMix.target({ riding = true, phasing = true, chain = 99 })

assert(idle.highGain < 0 and idle.volume < ride.volume, "idle is muffled and quieter")
assert(ride.highGain == 0 and ride.midGain == 0, "riding is unfiltered")
assert(chain2.volume > ride.volume, "flips raise the volume")
assert(chain99.volume <= ride.volume + MusicConfig.chainMax + 1e-9, "chain boost is capped")
assert(phase.volume > chain99.volume and phase.highGain > 0, "phase is louder and brighter")
assert(phase.volume <= 1, "never above full volume")
print("  ok  mix targets")

local m = idle
for _ = 1, 600 do
	m = MusicMix.approach(m, ride, MusicConfig.smoothing, 1 / 60)
end
assert(math.abs(m.volume - ride.volume) < 1e-3 and math.abs(m.highGain) < 1e-2, "approach converges")
print("  ok  smoothing converges")

-- Deterministic stand-in for Random:NextInteger.
local seed = 7
local function nextInt(lo: number, hi: number): number
	seed = (seed * 1103515245 + 12345) % 2147483648
	return lo + seed % (hi - lo + 1)
end
for _ = 1, 200 do
	local order = MusicMix.shuffle(5, nextInt, 3)
	assert(order[1] ~= 3, "doesn't repeat the track that just played")
	local seen = {}
	for _, i in order do
		assert(not seen[i], "no duplicates")
		seen[i] = true
	end
	assert(#order == 5, "every track once")
end
assert(MusicMix.shuffle(1, nextInt, 1)[1] == 1, "a single track still plays")
print("  ok  shuffle")

for mode, list in MusicConfig.tracks do
	for _, id in list do
		assert(typeof(id) == "number" and id > 0 and id % 1 == 0, `{mode}: track ids are asset numbers`)
	end
end
print("  ok  track lists")

assert(MusicMix.levelMode(0) == "levels" and MusicMix.levelMode(nil) == "levels", "tutorial plays the main list")
assert(MusicMix.levelMode(1) == "levels1" and MusicMix.levelMode(10) == "levels1", "levels 1-10")
assert(MusicMix.levelMode(11) == "levels2" and MusicMix.levelMode(15) == "levels2", "levels 11-15")
assert(MusicMix.levelMode(16) == "levels2b" and MusicMix.levelMode(20) == "levels2b", "levels 16-20")
assert(MusicMix.levelMode(21) == "levels3" and MusicMix.levelMode(30) == "levels3", "levels 21-30")
if #MusicConfig.tracks.levels1 == 0 then
	assert(MusicMix.playlist("levels1") == MusicConfig.tracks.levels, "an empty group falls back to the theme")
end
print("  ok  level groups")

-- Race leader detection with hysteresis.
assert(MusicMix.isLeading(10, {}, false, 2), "alone: leading")
assert(not MusicMix.isLeading(0, { 0, 0 }, false, 2), "side by side at the start: nobody leads")
assert(MusicMix.isLeading(5, { 0, 2 }, false, 2), "clear ahead takes the lead")
assert(not MusicMix.isLeading(3, { 2 }, false, 2), "barely ahead doesn't take it yet")
assert(MusicMix.isLeading(3, { 4 }, true, 2), "barely passed keeps it (no flicker)")
assert(not MusicMix.isLeading(3, { 6 }, true, 2), "clearly passed loses it")
print("  ok  race leader")
