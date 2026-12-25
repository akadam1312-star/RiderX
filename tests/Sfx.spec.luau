--!strict
-- Which instrument sound effects each event plays, and where they sit in the sprite file.

local SfxConfig = require("../src/shared/SfxConfig")
local SoundCues = require("../src/shared/SoundCues")
local WinAnims = require("../src/shared/WinAnims")

print("Sfx")

local function names(cues: { SoundCues.Cue }): string
	local out = {}
	for _, c in cues do
		table.insert(out, c.name)
	end
	return table.concat(out, "+")
end

assert(names(SoundCues.forEvent({ kind = "Land", flips = 0, points = 0, perfect = false })) == "", "plain landing is silent")
assert(names(SoundCues.forEvent({ kind = "Land", flips = 1, points = 1, perfect = false })) == "land1", "single")
assert(names(SoundCues.forEvent({ kind = "Land", flips = 2, points = 2, perfect = false })) == "land2", "double")
assert(names(SoundCues.forEvent({ kind = "Land", flips = 3, points = 3, perfect = false })) == "land3", "triple rock hit")
assert(names(SoundCues.forEvent({ kind = "Land", flips = 4, points = 4, perfect = true })) == "land4+perfect", "quad + perfect bass")
local six = SoundCues.forEvent({ kind = "Land", flips = 6, points = 6, perfect = false })[1]
assert(six.name == "land4" and six.speed > 1 and six.volume > 1, "bigger chains hit harder")
print("  ok  landings")

local f1 = SoundCues.forEvent({ kind = "Flip", count = 1 })[1]
local f3 = SoundCues.forEvent({ kind = "Flip", count = 3 })[1]
local f99 = SoundCues.forEvent({ kind = "Flip", count = 99 })[1]
assert(f1.speed == 1 and f3.speed > f1.speed and f99.speed >= f3.speed, "flips climb in pitch")
assert(f99.speed < 3, "pitch stays sane")
assert(names(SoundCues.forEvent({ kind = "PhaseStart" })) == "phaseStart", "phase")
assert(names(SoundCues.forEvent({ kind = "Crash", reason = "x" })) == "crash", "crash")
print("  ok  flips, phase, crash")

-- Every cue name exists in the sprite, inside its slot.
local seen: { [string]: boolean } = {}
for _, fx in SfxConfig.effects do
	assert(not seen[fx.name], `duplicate effect {fx.name}`)
	seen[fx.name] = true
	assert(fx.length > 0 and fx.length <= SfxConfig.slot, `{fx.name} fits its slot`)
end
for _, n in { "flip", "land1", "land2", "land3", "land4", "perfect", "phaseStart", "phaseEnd", "crash", "chime" } do
	local start, length = SoundCues.region(n)
	assert(start and length, `{n} is in the sprite`)
end
assert(SoundCues.region("land3") == 3 * SfxConfig.slot, "file order")
print("  ok  sprite layout")

-- Each win animation with a sound of its own is a real one, inside its window of the file.
for n, file in SfxConfig.win.files do
	for i, fx in file.effects do
		local real = false
		for _, a in WinAnims.LIST do
			real = real or a.id == fx.name
		end
		assert(real, `{fx.name} is a win animation`)
		assert(fx.length > 0 and fx.length < SfxConfig.win.slot, `{fx.name} fits its slot`)
		local at, start, length = SoundCues.winRegion(fx.name)
		assert(at == n and start == (i - 1) * SfxConfig.win.slot and length == fx.length, `{fx.name} is in its file`)
	end
end
assert(SoundCues.winRegion("squish") == nil, "the others have none")
print("  ok  win animations")
