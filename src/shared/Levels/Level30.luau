--!strict
-- Level 30 "The Summit": the finale. One long ride in three acts: a run through the best
-- of the machines, a climb up a mountain that is falling apart behind you, and a phase
-- jump off the top into the longest fall in the game.

local LevelKit = require("../LevelKit")
local Types = require("../Types")

local k = LevelKit.new(-40, 0)
LevelKit.flat(k, 150)
LevelKit.hint(k, -110, "THE SUMMIT: one last ride. Make it count")
LevelKit.shard(k, -40)

-- Act 1: the machines.
LevelKit.bowLoop(k, 19)
LevelKit.flat(k, 100)
LevelKit.discSteps(k, 3, { step = 33, drop = 18, top = 0, bob = 3 })
LevelKit.flat(k, 180)
LevelKit.shard(k, -120)
LevelKit.triangleJumps(k, 4, { radius = 8, gap = 12, drop = 18, spin = -0.9, turn = 1.4 })
LevelKit.flat(k, 160)
LevelKit.shard(k, -50)
-- Two switchbacks stacked, straight up over your own head.
LevelKit.switchback(k, 2)
LevelKit.flat(k, 170)

-- Act 2: the climb.
LevelKit.hint(k, -40, "Up. Don't stop on the [crumble] track")
local climbX = k.x
LevelKit.updraft(k, 115, 20)
LevelKit.crumbleBridge(k, 96, 20)
LevelKit.flat(k, 80)
LevelKit.shard(k, -30)
LevelKit.overhang(k, 19, 125)
LevelKit.flat(k, 60)
LevelKit.kicker(k, 40, 12)
LevelKit.platform(k, 45, 0, 75, 10, 8, 3.2)
LevelKit.pit(k, 135, 40, -9)
LevelKit.flat(k, 80)
LevelKit.shard(k, -30)
LevelKit.updraft(k, 115, 20)
LevelKit.crumbleBridge(k, 120, 30)
LevelKit.flat(k, 60)
LevelKit.hill(k, 160, 60)
LevelKit.flat(k, 220)
LevelKit.shard(k, -120)

-- Act 3: off the top.
LevelKit.hint(k, -120, "Phase off the summit!")
LevelKit.giver(k, -40)
LevelKit.boost(k, -28)
local topX = k.x
LevelKit.kicker(k, 45, 16)
LevelKit.gap(k, 200, -110)
LevelKit.landing(k, 360, 190)
LevelKit.flat(k, 100)
LevelKit.shard(k, -30)
LevelKit.waves(k, 200, 2, 6)
LevelKit.flat(k, 240)

local def = LevelKit.build(k, "level30", "Level 30: The Summit", -80)
local zones: { Types.CameraZone } = {
	{ x0 = climbX, x1 = topX - 200, distance = 110, lower = 15 },
	{ x0 = topX - 200, x1 = topX, distance = 140, lower = 25 },
	{ x0 = topX, x1 = topX + 480, distance = 175, lower = 40 },
}
local cameras = def.cameraZones or {}
for _, z in zones do
	table.insert(cameras, z)
end
def.cameraZones = cameras
return def
