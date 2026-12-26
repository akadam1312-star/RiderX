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

SfxConfig.volume = 0.182 -- adam: well under the music, then everything 30% quieter (was 0.26)
-- Each flip in the air plays the pluck a step higher (semitones, A minor pentatonic).
SfxConfig.flipSteps = { 0, 3, 5, 7, 10, 12, 15, 17 }
-- Past four flips the big landing gets a little higher and louder per extra flip.
SfxConfig.bigFlipPitch = 0.03
SfxConfig.bigFlipVolume = 0.08

-- The biggest win animations have a whole soundtrack each, in uploaded files of their own.
-- The tools that make them have every hit at the second it is seen. In a file there is one
-- window of `slot` seconds each, in this order. Paste the uploaded number into `sprite`;
-- 0 = the ones in that file play without sound.
SfxConfig.win = {
	slot = 13,
	files = {
		{ -- tools/compose_win_sfx.py
			sprite = 81105296859298, -- phaseflipper-win-sfx.mp3, uploaded by adam
			effects = {
				{ name = "blackhole", length = 8.5 },
				{ name = "cuts", length = 8 },
				{ name = "dragon", length = 12.5 },
			},
		},
		{ -- tools/compose_christmas_sfx.py
			sprite = 0, -- phaseflipper-christmas-sfx.mp3, not uploaded yet
			effects = {
				{ name = "naughty", length = 12 },
				{ name = "snowglobe", length = 12.5 },
			},
		},
	},
	volume = 0.35, -- louder than the riding effects: this is the moment (30% quieter, was 0.5)
	musicShare = 0.25, -- how much of the music is left while one plays
	fade = 0.25, -- seconds to fade out when you ride on before it's over
}

return SfxConfig
