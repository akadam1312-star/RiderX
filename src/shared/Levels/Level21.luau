--!strict
-- Level 21 "Broken Bridge": crumbling track in pieces. Hop from one falling island to the
-- next, launch off ramps that are already going, and don't stop to look: nothing you
-- land on stays there.

local LevelKit = require("../LevelKit")
local TrickyPieces = require("../TrickyPieces")

-- A crumbling ramp up to a jump over spikes.
local function ramp(k: LevelKit.Kit, len: number, rise: number, gap: number, drop: number)
	LevelKit.crumbleBridge(k, len, rise)
	LevelKit.pit(k, gap, 40, -drop)
end

local k = LevelKit.new(-40, 0)
LevelKit.flat(k, 140)
LevelKit.hint(k, -100, "BROKEN BRIDGE: hop between the pieces before they fall")
LevelKit.shard(k, -40)
-- Three islands, each a little lower.
ramp(k, 56, 8, 46, 14)
ramp(k, 56, 8, 50, 15)
LevelKit.crumbleBridge(k, 72, -12)
LevelKit.flat(k, 90)
LevelKit.shard(k, -40)
LevelKit.waves(k, 200, 2, 7)
-- A real jump onto a crumbling slope, straight into another ramp.
LevelKit.kicker(k, 45, 13)
LevelKit.pit(k, 68, 40, -14)
LevelKit.crumbleBridge(k, 110, -30)
LevelKit.flat(k, 30)
ramp(k, 56, 10, 56, 14)
LevelKit.crumbleBridge(k, 80, -16)
LevelKit.flat(k, 90)
LevelKit.shard(k, -40)
-- Spikes pop up through solid ground between two bridges.
LevelKit.popper(k, 40, 2, 2.4)
LevelKit.flat(k, 140)
LevelKit.shard(k, -40)
LevelKit.hint(k, -90, "Short landing ahead: don't overshoot it")
TrickyPieces.shortIsland(k)
LevelKit.flat(k, 60)
LevelKit.crumbleBridge(k, 96, 10)
LevelKit.flat(k, 40)
LevelKit.bowLoop(k, 18)
LevelKit.flat(k, 60)
LevelKit.shard(k, -20)
-- The long one: five pieces and no solid ground.
ramp(k, 56, 7, 42, 13)
ramp(k, 56, 8, 48, 15)
ramp(k, 48, 8, 52, 17)
ramp(k, 64, 10, 60, 19)
LevelKit.crumbleBridge(k, 96, -20)
LevelKit.flat(k, 220)

return LevelKit.build(k, "level21", "Level 21: Broken Bridge", -80)
