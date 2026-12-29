--!strict
-- The simple but tricky sections of infinite mode, built from shared/TrickyPieces.

local LevelKit = require("./LevelKit")
local TrickyPieces = require("./TrickyPieces")

type Kit = LevelKit.Kit
type Chunk = { name: string, tier: number, drops: boolean?, fussy: boolean?, settled: boolean?, still: boolean?, often: number?, build: (Kit) -> () }

-- These come up this many times as often as other sections of their tier.
local OFTEN = 2.5

return {
	{
		name = "notches",
		tier = 1,
		often = OFTEN,
		build = function(k)
			LevelKit.flat(k, 10)
			TrickyPieces.notches(k, 3)
			LevelKit.flat(k, 50)
		end,
	},
	{
		name = "low bridge",
		tier = 2,
		fussy = true,
		still = true,
		often = OFTEN,
		build = function(k)
			LevelKit.flat(k, 90)
			TrickyPieces.lowBridge(k)
			LevelKit.flat(k, 50)
		end,
	},
	{
		name = "saw bridge",
		tier = 3,
		fussy = true,
		still = true,
		often = 1.5,
		build = function(k)
			LevelKit.flat(k, 90)
			TrickyPieces.lowBridge(k, "saw")
			LevelKit.flat(k, 50)
		end,
	},
	{
		name = "shelf peaks",
		tier = 3,
		fussy = true,
		still = true,
		often = OFTEN,
		build = function(k)
			LevelKit.flat(k, 60)
			TrickyPieces.shelfPeaks(k, 3, 24)
			LevelKit.flat(k, 60)
		end,
	},
	{
		name = "hanging bar",
		tier = 4,
		fussy = true,
		still = true,
		often = OFTEN,
		build = function(k)
			LevelKit.flat(k, 50)
			TrickyPieces.hangingBar(k)
			LevelKit.flat(k, 40)
		end,
	},
	{
		name = "short island",
		tier = 3,
		fussy = true,
		still = true,
		often = OFTEN,
		build = function(k)
			LevelKit.flat(k, 90)
			TrickyPieces.shortIsland(k)
			LevelKit.flat(k, 50)
		end,
	},
	{
		name = "hook",
		tier = 4,
		fussy = true,
		still = true,
		settled = true,
		often = OFTEN,
		build = function(k)
			LevelKit.flat(k, 60)
			TrickyPieces.hook(k)
		end,
	},
	{
		name = "two islands",
		tier = 5,
		fussy = true,
		still = true,
		often = OFTEN,
		build = function(k)
			LevelKit.flat(k, 90)
			TrickyPieces.shortIsland(k)
			LevelKit.flat(k, 70)
			TrickyPieces.shortIsland(k)
			LevelKit.flat(k, 50)
		end,
	},
	{
		name = "four shelf peaks",
		tier = 5,
		fussy = true,
		still = true,
		often = OFTEN,
		build = function(k)
			LevelKit.flat(k, 60)
			TrickyPieces.shelfPeaks(k, 4, 28)
			LevelKit.flat(k, 60)
		end,
	},
	{
		name = "hook to island",
		tier = 5,
		fussy = true,
		still = true,
		settled = true,
		often = OFTEN,
		build = function(k)
			LevelKit.flat(k, 60)
			TrickyPieces.hook(k)
			TrickyPieces.shortIsland(k)
			LevelKit.flat(k, 50)
		end,
	},
	{
		name = "under and over",
		tier = 6,
		drops = true,
		fussy = true,
		still = true,
		often = OFTEN,
		build = function(k)
			LevelKit.flat(k, 80)
			TrickyPieces.lowBridge(k)
			LevelKit.flat(k, 60)
			TrickyPieces.shortIsland(k)
			LevelKit.flat(k, 50)
			TrickyPieces.hangingBar(k)
			LevelKit.flat(k, 40)
		end,
	},
} :: { Chunk }
