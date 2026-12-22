--!strict
-- Level 19 "Rollercoaster": nothing here wants to kill you except your own speed. Loops,
-- swoops, bowls and overhangs one after another, with hardly any flat in between: keep
-- the momentum from one and it carries you through the next.

local LevelKit = require("../LevelKit")

local k = LevelKit.new(-40, 0)
LevelKit.flat(k, 130)
LevelKit.hint(k, -90, "ROLLERCOASTER: keep your speed up and hold through the curves")
LevelKit.shard(k, -40)
LevelKit.hill(k, 90, -40)
LevelKit.loop(k, 14)
LevelKit.shard(k, -10)
-- Swoop: off the top, down a deep curve and up over a crest.
LevelKit.kicker(k, 40, 12)
LevelKit.gap(k, 48, -6)
LevelKit.landing(k, 70, 45)
LevelKit.curve(k, 35, 0, 60, 22)
LevelKit.curve(k, 14, 12.3, 34, 12.3)
LevelKit.hill(k, 140, -72)
LevelKit.flat(k, 60)
LevelKit.shard(k, -20)
-- Two loops back to back, the second one bigger.
LevelKit.loop(k, 13)
LevelKit.loop(k, 15)
LevelKit.flat(k, 30)
-- Bowl after bowl, each throwing you into the next.
LevelKit.bowl(k, 20, 45, 45)
LevelKit.gap(k, 45, -8)
LevelKit.landing(k, 60, 25)
LevelKit.flat(k, 50)
LevelKit.shard(k, -20)
LevelKit.bowl(k, 24, 50, 45)
LevelKit.gap(k, 50, -10)
LevelKit.landing(k, 70, 30)
LevelKit.flat(k, 100)
-- Up and over backwards, then a long slide into a last loop and a big jump.
LevelKit.overhang(k, 18, 125)
LevelKit.flat(k, 40)
LevelKit.shard(k, -20)
LevelKit.landing(k, 100, 55)
LevelKit.loop(k, 15)
LevelKit.kicker(k, 50, 18)
LevelKit.gap(k, 75, -8)
LevelKit.landing(k, 80, 48)
LevelKit.flat(k, 220)

return LevelKit.build(k, "level19", "Level 19: Rollercoaster", -80)
