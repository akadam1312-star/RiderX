--!strict
-- Instrument sound effects. All of them live in ONE uploaded audio file (a "sprite"), each in
-- its own `slot`-second window, in the order below; the game plays one window at a time.
-- The file is made by tools/compose_sfx.py (original, rendered from our own MIDI).
-- Paste the uploaded asset number into `sprite`; 0 = no sound effects.

local SfxConfig = {}

SfxConfig.sprite = 111180839068465 -- phaseflipper-sfx.mp3, uploaded by adam
SfxConfig.slot = 3 -- seconds per effect in the file

-- Effect names in file order, with how long each one rings (seconds, within its slot).
SfxConfig.effects = {
	{ name = "flip", length = 1.1 },
	{ name = "land1", length = 0.6 }, -- single flip: muted guitar chop + bass
	{ name = "land2", length = 1.1 }, -- double: bass slide + clean guitar
	{ name = "land3", length = 1.7 }, -- triple: rock hit
	{ name = "land4", length = 2.4 }, -- quadruple and up: the big one
	{ name = "perfect", length = 1.1 }, -- deep bass drop, on top of the landing
	{ name = "phaseStart", length = 2.6 },
	{ name = "phaseEnd", length = 2.0 },
	{ name = "crash", length = 1.4 },
	{ name = "chime", length = 1.0 }, -- shard pickup, phase ready
}

SfxConfig.volume = 0.26 -- adam: halved, then 25% quieter again so the music stays in focus
-- Each flip in the air plays the pluck a step higher (semitones, A minor pentatonic).
SfxConfig.flipSteps = { 0, 3, 5, 7, 10, 12, 15, 17 }
-- Past four flips the big landing gets a little higher and louder per extra flip.
SfxConfig.bigFlipPitch = 0.03
SfxConfig.bigFlipVolume = 0.08

return SfxConfig
