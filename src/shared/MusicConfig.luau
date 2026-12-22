--!strict
-- Music settings, kept apart from Config so tracks can be swapped without touching
-- gameplay tuning. Every track must be audio the game is allowed to use on Roblox:
-- music published by Roblox in the Creator Store (Toolbox > Audio > Music, creator
-- "Roblox"), or audio uploaded from this game's own account. Paste the number from the
-- asset's page (create.roblox.com/store/asset/<number>/...) into the lists below.
-- An empty list means silence for that mode; the others fall back to `levels`.
-- Each group of 10 levels has its own soundtrack: levels1 = levels 1-10, levels2 = 11-15,
-- levels2b = 16-20 (same tune, breakcore), levels3 = 21-30 and up. The tutorial plays `levels`.

export type Mode = "levels" | "levels1" | "levels2" | "levels2b" | "levels3" | "infinite" | "race"

local MusicConfig = {}

MusicConfig.tracks = {
	levels = { 117367694094222 }, -- "PhaseFlipper theme" (original, uploaded by adam)
	levels1 = {}, -- levels 1-10: dark synth strings (tools/compose_levels_1_10.py, levels-1-10-v1.mp3)
	levels2 = {}, -- levels 11-15 (tools/compose_levels_11_20.py, levels-11-20-main-v1.mp3)
	levels2b = {}, -- levels 16-20 (same script with --breakcore, levels-11-20-breakcore-v1.mp3)
	levels3 = {}, -- levels 21-30
	infinite = { 100186803045666 }, -- original breakcore track (tools/compose_infinite_breakcore.py)
	race = {},
} :: { [Mode]: { number } }

-- Races: two versions of the same race track (same tempo and length), played in sync.
-- Whoever is in first place hears `leader`; everyone behind hears `chaser`. On an overtake
-- the music crossfades on the beat. Set both to use it (0 = off, falls back to tracks.race).
MusicConfig.race = {
	leader = 103242416181498, -- hard rock guitar version (race-guitar-hardrock.mp3)
	chaser = 117068736077965, -- roots rock guitar version (race-guitar-rootsrock.mp3)
	overtakeFade = 0.6, -- seconds
	leadMargin = 2, -- studs you must be clear by to take (or lose) first place, so it doesn't flicker
}

MusicConfig.volume = 0.5 -- master music volume when riding, 0..1
MusicConfig.crossfade = 1.5 -- seconds to fade between tracks (and between modes)
MusicConfig.smoothing = 4 -- how quickly the mix follows the ride, per second

-- The mix reacts to the ride. All of it works on any single track.
MusicConfig.idleVolume = 0.65 -- share of volume while not riding (crashed, finished, waiting)
MusicConfig.idleMuffle = -24 -- dB taken off the highs while not riding (sounds "underwater")
MusicConfig.idleMidCut = -8 -- dB taken off the mids while not riding
MusicConfig.chainStep = 0.04 -- extra volume per flip in the current chain...
MusicConfig.chainMax = 0.16 -- ...up to this much
MusicConfig.phaseVolume = 0.12 -- extra volume while phasing
MusicConfig.phaseBright = 4 -- dB added to the highs while phasing

return MusicConfig
