--!strict
-- Level 25 "Whirlpool": curves at full tilt. Curls, deep bowls, floating dishes and an
-- overhang that drops you straight off the other side. You spend more of this level
-- upside down than upright.

local LevelKit = require("../LevelKit")

local k = LevelKit.new(-40, 0)
LevelKit.flat(k, 150)
LevelKit.hint(k, -110, "WHIRLPOOL: hold through every curve", "WHIRLPOOL: keep holding through every curve")
LevelKit.shard(k, -40)
LevelKit.curl(k, true)
LevelKit.flat(k, 70)
LevelKit.shard(k, -20)
LevelKit.bowl(k, 24, 55, 45)
LevelKit.pit(k, 58, 40, -10)
LevelKit.landing(k, 70, 30)
LevelKit.flat(k, 90)
LevelKit.dishes(k, 4)
LevelKit.flat(k, 110)
LevelKit.shard(k, -40)
-- Over the top one way, back under the other.
LevelKit.overhang(k, 19, 135)
LevelKit.flat(k, 30)
LevelKit.undercut(k, 19, 135)
LevelKit.flat(k, 140)
LevelKit.shard(k, -40)
LevelKit.curl(k, true)
LevelKit.flat(k, 90)
LevelKit.bowLoop(k, 20)
LevelKit.flat(k, 80)
LevelKit.shard(k, -30)
LevelKit.bowl(k, 20, 45, 45)
LevelKit.pit(k, 54, 40, -8)
LevelKit.crumbleBridge(k, 90, -26)
LevelKit.flat(k, 220)

return LevelKit.build(k, "level25", "Level 25: Whirlpool", -80)
