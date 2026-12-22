--!strict
-- Music settings, kept apart from Config so tracks can be swapped without touching
-- gameplay tuning. Every track must be audio the game is allowed to use on Roblox:
-- music published by Roblox in the Creator Store (Toolbox > Audio > Music, creator
-- "Roblox"), or audio uploaded from this game's own account. Paste the number from the
-- asset's page (create.roblox.com/store/asset/<number>/...) into the lists below.
-- An empty list means silence for that mode; the others fall back to `levels`.
-- Each group of 10 levels has its own soundtrack: levels1 = levels 1-10, levels2 = 11-15,
-- levels2b = 16-20 (same tune, breakcore), levels3 = 21-30 and up. The main menu plays
-- `menu` and the tutorial `tutorial` (calm and driving versions of the original theme).
-- A level's group comes from the number in its id ("level18" = 18), so gaps are fine.

export type Mode =
	"levels"
	| "menu"
	| "tutorial"
	| "levels1"
	| "levels2"
	| "levels2b"
	| "levels3"
	| "infinite"
	| "dailyEasy"
	| "dailyHard"
	| "race"

local MusicConfig = {}

MusicConfig.tracks = {
	levels = { 117367694094222 }, -- "PhaseFlipper theme" (original, uploaded by adam)
	menu = { 95029378903055 }, -- main menu: calm remake of the theme (phaseflipper-menu-v2.mp3)
	tutorial = { 130651964645533 }, -- tutorial: same tune with more drive (phaseflipper-tutorial-v1.mp3)
	levels1 = { 81849324268232 }, -- levels 1-10: second edition, swung two-step (levels-1-10-v2.mp3)
	levels2 = { 131329185574582 }, -- levels 11-15 (levels-11-20-main-v1.mp3)
	levels2b = { 91680155741461 }, -- levels 16-20, breakcore version (levels-11-20-breakcore-v1.mp3)
	levels3 = { 103740084574714 }, -- levels 21-30 and up: breakcore tutorial (levels-21-30-v4.mp3)
	infinite = { 138379624427998 }, -- breakcore track without crackle (phaseflipper-infinite-breakcore-v2.mp3)
	dailyEasy = {}, -- the easier daily level: daily-easy (tools/compose_daily_easy.py), not uploaded yet
	dailyHard = {}, -- the harder daily level: daily-hard (tools/compose_daily_hard.py), not uploaded yet
	race = {},
} :: { [Mode]: { number } }

-- Races: two versions of the same race track (same tempo and length), played in sync.
-- Whoever is in first place hears `leader`; everyone behind hears `chaser`. On an overtake
-- the music crossfades on the beat. Set both to use it (0 = off, falls back to tracks.race).
MusicConfig.race = {
	leader = 80819471807445, -- hard rock version (race-hardrock-v2.mp3, tools/compose_race_v2.py)
	chaser = 72707156265937, -- roots rock version (race-rootsrock-v2.mp3)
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
