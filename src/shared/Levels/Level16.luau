--!strict
-- Level 16 "Crumble": amber track that falls away a moment after you ride on it and
-- grows back a few seconds later. Keep your speed up and it holds; jump onto it, climb
-- it, launch off it, and hop from one crumbling island to the next.

local LevelKit = require("../LevelKit")

local k = LevelKit.new(-40, 0)
LevelKit.flat(k, 100)
LevelKit.shard(k, -50)
LevelKit.lesson(k, -160, 5, "crumble", "FALLING TRACK", "It breaks once you touch it. Don't stop!")
LevelKit.flat(k, 40)
-- A flat crumbling bridge to get the feel of it.
LevelKit.crumbleBridge(k, 96)
LevelKit.flat(k, 60)
LevelKit.shard(k, -20)
LevelKit.waves(k, 200, 2, 8)
LevelKit.flat(k, 40)
-- Jump onto a crumbling landing that drops away under you.
LevelKit.kicker(k, 40, 10)
LevelKit.gap(k, 50, -12)
LevelKit.crumbleBridge(k, 104, -30)
LevelKit.flat(k, 70)
LevelKit.shard(k, -30)
-- Island hop: short crumbling ramps over one long pit, each one kicking you onto the next.
LevelKit.crumbleBridge(k, 48, 8)
LevelKit.pit(k, 36, 40, -10)
LevelKit.crumbleBridge(k, 48, 8)
LevelKit.pit(k, 40, 40, -10)
LevelKit.crumbleBridge(k, 56, 8)
LevelKit.pit(k, 40, 40, -14)
LevelKit.landing(k, 50, 12)
LevelKit.flat(k, 70)
LevelKit.shard(k, -20)
-- A steeper crumbling climb: lose too much speed and it drops out under you.
LevelKit.crumbleBridge(k, 88, 20)
LevelKit.flat(k, 60)
LevelKit.shard(k, -20)
LevelKit.hill(k, 100, -28)
LevelKit.flat(k, 40)
-- Launch off a crumbling kicker over a spike row, onto a crumbling landing.
LevelKit.crumbleBridge(k, 64, 12)
LevelKit.pit(k, 52, 40, -16)
LevelKit.crumbleBridge(k, 72, -14)
LevelKit.flat(k, 70)
LevelKit.shard(k, -10)
-- A long run of it to finish, broken by two more jumps.
LevelKit.crumbleBridge(k, 96, -8)
LevelKit.crumbleBridge(k, 40, 8)
LevelKit.pit(k, 44, 40, -10)
LevelKit.crumbleBridge(k, 80, -6)
LevelKit.crumbleBridge(k, 40, 8)
LevelKit.pit(k, 48, 40, -14)
LevelKit.landing(k, 50, 10)
LevelKit.flat(k, 220)

return LevelKit.build(k, "level16", "Level 16: Crumble", -80)
