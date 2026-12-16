--!strict
-- Level 5 "Shuttles": platforms that slide back and forth across wide gaps.

local LevelKit = require("../LevelKit")

local k = LevelKit.new(-40, 0)
LevelKit.flat(k, 80)
LevelKit.waves(k, 280, 2, 8)
LevelKit.flat(k, 40)
LevelKit.kicker(k, 40, 10)
-- Shuttle 1 slides across the gap
LevelKit.platform(k, 60, -4, 80, 20, 0, 4)
LevelKit.gap(k, 175, -16)
LevelKit.flat(k, 20)
LevelKit.landing(k, 40, 8)
LevelKit.flat(k, 80)
LevelKit.hill(k, 120, -30)
LevelKit.flat(k, 30)
LevelKit.kicker(k, 45, 14)
-- Two shuttles moving opposite ways
LevelKit.platform(k, 55, -6, 80, 15, 0, 3.5)
LevelKit.platform(k, 150, -14, 70, 15, 0, 3.5, 0.5)
LevelKit.gap(k, 250, -28)
LevelKit.flat(k, 20)
LevelKit.landing(k, 40, 8)
LevelKit.flat(k, 60)
LevelKit.giver(k, 10)
LevelKit.spikes(k, 60, 3)
LevelKit.flat(k, 120)
LevelKit.waves(k, 280, 2, 9)
LevelKit.flat(k, 30)
LevelKit.kicker(k, 45, 14)
LevelKit.gap(k, 65, -10)
LevelKit.landing(k, 60, 30)
LevelKit.flat(k, 220)

return LevelKit.build(k, "level05", "Level 5: Shuttles", -80)
