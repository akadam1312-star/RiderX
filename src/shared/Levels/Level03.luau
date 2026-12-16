--!strict
-- Level 3 "Big Air": tall kickers with room for double flips, and spikes waiting where
-- a short jump would land.

local LevelKit = require("../LevelKit")

local k = LevelKit.new(-40, 0)
LevelKit.flat(k, 60)
LevelKit.hill(k, 100, -30)
LevelKit.flat(k, 40)
LevelKit.kicker(k, 50, 18)
LevelKit.gap(k, 70, -5)
LevelKit.landing(k, 70, 45)
LevelKit.flat(k, 40)
LevelKit.giver(k, 10)
LevelKit.spikes(k, 50, 3)
LevelKit.flat(k, 110)
LevelKit.waves(k, 280, 2, 9)
LevelKit.flat(k, 30)
LevelKit.kicker(k, 55, 22)
LevelKit.gap(k, 85, -15)
LevelKit.landing(k, 80, 50)
LevelKit.flat(k, 60)
LevelKit.hill(k, 120, -30)
LevelKit.flat(k, 30)
LevelKit.popper(k, 35, 4, 2.2)
LevelKit.flat(k, 100)
LevelKit.hint(k, 0, "BIG DROP: go for as many flips as you can")
LevelKit.kicker(k, 50, 20)
LevelKit.gap(k, 90, -80)
LevelKit.landing(k, 130, 70)
LevelKit.flat(k, 220)

return LevelKit.build(k, "level03", "Level 3: Big Air", -80)
