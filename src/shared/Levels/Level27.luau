--!strict
-- Level 27 "Clockwork": a machine with no phase blocks. Pistons, lifts, spikes
-- on a timer, a swinging bar and a shuttle, each with its own beat. Everything here can
-- be ridden clean: it's all about when you arrive.

local LevelKit = require("../LevelKit")

local k = LevelKit.new(-40, 0)
LevelKit.flat(k, 130)
LevelKit.hint(k, -90, "CLOCKWORK: no blocks. Watch the beat and time it")
LevelKit.shard(k, -40)
-- Pistons.
for i = 0, 3 do
	LevelKit.platform(k, 8 + i * 50, -2 - i * 2, 50, 0, 2, 2.4, i * 0.12)
end
LevelKit.pit(k, 215, 40, -18)
LevelKit.flat(k, 110)
LevelKit.shard(k, -50)
-- Timed spikes.
LevelKit.popper(k, 20, 2, 2.4)
LevelKit.flat(k, 130)
LevelKit.hill(k, 110, -28)
LevelKit.flat(k, 60)
-- Two platforms passing each other on diagonals.
LevelKit.kicker(k, 40, 10)
LevelKit.platform(k, 45, -4, 60, 12, 10, 3, 0)
LevelKit.platform(k, 130, -10, 60, 12, -10, 3, 0.5)
LevelKit.pit(k, 215, 40, -18)
LevelKit.landing(k, 40, 10)
LevelKit.flat(k, 130)
LevelKit.shard(k, -50)
-- The pendulum.
LevelKit.spinBar(k, 40, 9, 17, 1.2)
LevelKit.flat(k, 140)
LevelKit.shard(k, -30)
-- A shuttle over a pit.
LevelKit.kicker(k, 40, 10)
LevelKit.platform(k, 60, -4, 80, 20, 0, 4)
LevelKit.pit(k, 175, 40, -16)
LevelKit.landing(k, 50, 10)
LevelKit.flat(k, 280)
LevelKit.shard(k, -150)
LevelKit.hint(k, -180, "Ease off here, then hop triangle to triangle")
LevelKit.triangleJumps(k, 4, { turn = 0.43 })
LevelKit.flat(k, 130)
-- Two sets of spikes on opposite beats.
LevelKit.popper(k, 0, 2, 2.4)
LevelKit.popper(k, 130, 2, 2.4, 0.5)
LevelKit.flat(k, 210)
LevelKit.kicker(k, 45, 14)
LevelKit.gap(k, 65, -10)
LevelKit.landing(k, 60, 30)
LevelKit.flat(k, 220)

return LevelKit.build(k, "level27", "Level 27: Clockwork", -80)
