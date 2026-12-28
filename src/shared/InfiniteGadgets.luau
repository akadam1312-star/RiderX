--!strict
-- Infinite mode's sections made of gadgets (shared/GadgetPieces): cannons, ropes,
-- trampolines, boost strips and portals, plus what the daily levels do that infinite was
-- missing (The Chase, Geysers, Crossroads). Simple ones come early; the later ones ask for
-- timing or for a certain speed.

local GadgetPieces = require("./GadgetPieces")
local LevelKit = require("./LevelKit")

type Kit = LevelKit.Kit
type Chunk = {
	name: string,
	tier: number,
	drops: boolean?,
	fussy: boolean?,
	still: boolean?,
	often: number?,
	build: (Kit) -> (),
}

-- There are many other sections; these are new, so they turn up a little more.
local OFTEN = 1.5

return {
	{
		name = "boost loop",
		tier = 1,
		often = OFTEN,
		build = function(k)
			LevelKit.flat(k, 40)
			GadgetPieces.boostLoop(k, 30)
			LevelKit.flat(k, 130)
		end,
	},
	{
		name = "portal",
		tier = 1,
		often = OFTEN,
		build = function(k)
			LevelKit.flat(k, 60)
			GadgetPieces.portalLaunch(k, 40)
			LevelKit.flat(k, 50)
		end,
	},
	{
		name = "trampolines",
		tier = 2,
		often = OFTEN,
		build = function(k)
			LevelKit.flat(k, 50)
			GadgetPieces.trampolines(k, 3)
			LevelKit.flat(k, 50)
		end,
	},
	{
		name = "cannon",
		tier = 1,
		often = OFTEN,
		build = function(k)
			LevelKit.flat(k, 60)
			GadgetPieces.cannonShot(k, 105, 0, 3)
			LevelKit.flat(k, 20)
		end,
	},
	{
		name = "boost jump",
		tier = 2,
		drops = true,
		often = OFTEN,
		build = function(k)
			LevelKit.flat(k, 40)
			GadgetPieces.boostJump(k, 180)
			LevelKit.flat(k, 60)
		end,
	},
	{
		name = "fall into portal",
		tier = 2,
		drops = true,
		often = OFTEN,
		build = function(k)
			LevelKit.flat(k, 40)
			GadgetPieces.portalFall(k)
			LevelKit.flat(k, 50)
		end,
	},
	{
		name = "rope",
		tier = 2,
		fussy = true,
		still = true,
		often = OFTEN,
		build = function(k)
			LevelKit.flat(k, 60)
			GadgetPieces.ropes(k, 1)
			LevelKit.flat(k, 60)
		end,
	},
	{
		name = "geyser hole",
		tier = 2,
		fussy = true,
		still = true,
		often = OFTEN,
		build = function(k)
			LevelKit.flat(k, 60)
			GadgetPieces.geyser(k, 36, 22)
			LevelKit.flat(k, 20)
		end,
	},
	{
		name = "uneven trampolines",
		tier = 4,
		drops = true,
		often = OFTEN,
		build = function(k)
			LevelKit.flat(k, 50)
			GadgetPieces.unevenTrampolines(k, { 64, 40, 78, 46 })
			LevelKit.flat(k, 50)
		end,
	},
	{
		name = "far cannon",
		tier = 2,
		often = OFTEN,
		build = function(k)
			LevelKit.flat(k, 60)
			GadgetPieces.cannonShot(k, 130, 10, 2.4)
			LevelKit.flat(k, 20)
		end,
	},
	{
		name = "portal hop",
		tier = 2,
		fussy = true,
		still = true,
		often = OFTEN,
		build = function(k)
			LevelKit.flat(k, 70)
			GadgetPieces.portalHop(k)
			LevelKit.flat(k, 60)
		end,
	},
	{
		name = "cannon to portal",
		tier = 3,
		often = OFTEN,
		build = function(k)
			LevelKit.flat(k, 60)
			GadgetPieces.cannonRing(k, 11, 2.6)
			LevelKit.flat(k, 60)
		end,
	},
	{
		name = "crossroads",
		tier = 2,
		fussy = true,
		still = true,
		often = OFTEN,
		build = function(k)
			LevelKit.flat(k, 60)
			GadgetPieces.crossroads(k, "low", "high")
			LevelKit.flat(k, 60)
		end,
	},
	{
		name = "two ropes",
		tier = 4,
		fussy = true,
		still = true,
		often = OFTEN,
		build = function(k)
			LevelKit.flat(k, 60)
			GadgetPieces.ropes(k, 2)
			LevelKit.flat(k, 60)
		end,
	},
	{
		name = "cannon gap",
		tier = 4,
		often = OFTEN,
		build = function(k)
			LevelKit.flat(k, 60)
			GadgetPieces.cannonGap(k, 14, 2.8)
			LevelKit.flat(k, 20)
		end,
	},
	{
		name = "chase",
		tier = 3,
		fussy = true,
		often = OFTEN,
		build = function(k)
			LevelKit.flat(k, 40)
			GadgetPieces.chase(k, 72)
			LevelKit.flat(k, 30)
		end,
	},
	{
		name = "rope to portal",
		tier = 4,
		fussy = true,
		still = true,
		often = OFTEN,
		build = function(k)
			LevelKit.flat(k, 60)
			GadgetPieces.ropeRing(k, 15)
			LevelKit.flat(k, 60)
		end,
	},
	{
		name = "cannon relay",
		tier = 5,
		often = OFTEN,
		build = function(k)
			LevelKit.flat(k, 60)
			GadgetPieces.cannonRelay(k, 2.6)
			LevelKit.flat(k, 20)
		end,
	},
	{
		name = "three ropes",
		tier = 5,
		fussy = true,
		still = true,
		often = OFTEN,
		build = function(k)
			LevelKit.flat(k, 60)
			GadgetPieces.ropes(k, 3)
			LevelKit.flat(k, 60)
		end,
	},
	{
		name = "fast chase",
		tier = 4,
		fussy = true,
		often = OFTEN,
		build = function(k)
			LevelKit.flat(k, 40)
			GadgetPieces.chase(k, 77)
			LevelKit.flat(k, 30)
		end,
	},
	{
		name = "slow geyser",
		tier = 4,
		fussy = true,
		still = true,
		often = OFTEN,
		build = function(k)
			LevelKit.flat(k, 150)
			GadgetPieces.geyser(k, 42, 16)
			LevelKit.flat(k, 20)
		end,
	},
	{
		name = "second crossroads",
		tier = 3,
		fussy = true,
		still = true,
		often = OFTEN,
		build = function(k)
			LevelKit.flat(k, 60)
			GadgetPieces.crossroads(k, "high", "low")
			LevelKit.flat(k, 60)
		end,
	},
	{
		name = "cannon and saws",
		tier = 4,
		fussy = true,
		often = OFTEN,
		build = function(k)
			LevelKit.flat(k, 60)
			GadgetPieces.cannonSaws(k, 2, 2.8)
			LevelKit.flat(k, 20)
		end,
	},
	{
		name = "ropes and a saw",
		tier = 6,
		fussy = true,
		still = true,
		often = OFTEN,
		build = function(k)
			LevelKit.flat(k, 60)
			GadgetPieces.ropeSaw(k, 7)
			LevelKit.flat(k, 60)
		end,
	},
	{
		name = "hard chase",
		tier = 6,
		fussy = true,
		often = OFTEN,
		build = function(k)
			LevelKit.flat(k, 40)
			GadgetPieces.chase(k, 75, true)
			LevelKit.flat(k, 30)
		end,
	},
	{
		name = "cannon and three saws",
		tier = 5,
		fussy = true,
		often = OFTEN,
		build = function(k)
			LevelKit.flat(k, 60)
			GadgetPieces.cannonSaws(k, 3, 2.4)
			LevelKit.flat(k, 20)
		end,
	},
	{
		name = "two geysers",
		tier = 6,
		fussy = true,
		still = true,
		often = OFTEN,
		build = function(k)
			LevelKit.flat(k, 60)
			GadgetPieces.geyser(k, 36, 18)
			LevelKit.flat(k, 150)
			GadgetPieces.geyser(k, 42, 15)
			LevelKit.flat(k, 20)
		end,
	},
} :: { Chunk }
