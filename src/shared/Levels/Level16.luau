--!strict
-- Level 16 "Crumble": amber track that falls away a moment after you ride on it and
-- grows back a few seconds later. Keep your speed up and it holds; land on it, climb
-- it, launch off it.

local LevelKit = require("../LevelKit")

local k = LevelKit.new(-40, 0)
LevelKit.flat(k, 100)
LevelKit.shard(k, -50)
LevelKit.hint(k, -60, "Amber track crumbles after you touch it. Keep moving!")
LevelKit.flat(k, 40)
-- A flat crumbling bridge to get the feel of it.
LevelKit.crumbleBridge(k, 96)
LevelKit.flat(k, 60)
LevelKit.shard(k, -20)
LevelKit.waves(k, 240, 2, 8)
LevelKit.flat(k, 40)
-- Jump onto a crumbling landing ramp.
LevelKit.kicker(k, 40, 10)
LevelKit.gap(k, 40, -10)
LevelKit.crumbleBridge(k, 120, -30)
LevelKit.flat(k, 80)
LevelKit.shard(k, -30)
-- Climb a crumbling slope: lose too much speed and it drops out under you.
LevelKit.flat(k, 60)
LevelKit.crumbleBridge(k, 88, 14)
LevelKit.flat(k, 70)
LevelKit.shard(k, -20)
LevelKit.hill(k, 100, -24)
LevelKit.flat(k, 40)
-- Launch off the end of a crumbling kicker.
LevelKit.crumbleBridge(k, 64, 12)
LevelKit.gap(k, 45, -16)
LevelKit.landing(k, 60, 20)
LevelKit.flat(k, 60)
LevelKit.shard(k, -10)
-- A long run of it to finish.
LevelKit.flat(k, 30)
LevelKit.crumbleBridge(k, 160, -10)
LevelKit.flat(k, 220)

return LevelKit.build(k, "level16", "Level 16: Crumble", -80)
