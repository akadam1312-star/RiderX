--!strict
-- Music settings, kept apart from Config so tracks can be swapped without touching
-- gameplay tuning. Every track must be audio the game is allowed to use on Roblox:
-- music published by Roblox in the Creator Store (Toolbox > Audio > Music, creator
-- "Roblox"), or audio uploaded from this game's own account. Paste the number from the
-- asset's page (create.roblox.com/store/asset/<number>/...) into the lists below.
-- An empty list means silence for that mode; race and infinite fall back to `levels`.

export type Mode = "levels" | "infinite" | "race"

local MusicConfig = {}

MusicConfig.tracks = {
	levels = { 117367694094222 }, -- "PhaseFlipper theme" (original, uploaded by adam)
	infinite = {},
	race = {},
} :: { [Mode]: { number } }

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
