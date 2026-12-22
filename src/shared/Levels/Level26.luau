--!strict
-- Level 26 "Warp Speed": the gaps are too wide for a normal run-up. Every one needs a
-- phase on the chevrons, so save it, hit the mark, and land it at full speed.

local LevelKit = require("../LevelKit")

-- A phase jump: a flat run-in with a block, the chevrons, and a gap only a phase clears.
local function warp(k: LevelKit.Kit, gap: number, drop: number)
	LevelKit.giver(k, -40)
	LevelKit.boost(k, -28)
	LevelKit.kicker(k, 45, 14)
	LevelKit.pit(k, gap, 50, -drop)
	LevelKit.landing(k, 80, 42)
end

local k = LevelKit.new(-40, 0)
LevelKit.flat(k, 220)
LevelKit.hint(k, -170, "WARP SPEED: phase on the chevrons or fall short")
LevelKit.shard(k, -90)
warp(k, 140, 20)
LevelKit.flat(k, 170)
LevelKit.shard(k, -60)
LevelKit.hill(k, 110, 40)
LevelKit.flat(k, 170)
warp(k, 150, 20)
LevelKit.flat(k, 150)
LevelKit.shard(k, -40)
-- Brakes on: a climb and a loop to burn the speed off.
LevelKit.hill(k, 100, 34)
LevelKit.flat(k, 60)
LevelKit.loop(k, 15)
LevelKit.flat(k, 60)
LevelKit.shard(k, -30)
-- Saws in the way, then a jump on normal speed.
LevelKit.giver(k, 0)
LevelKit.obstacle(k, 40, 3, { kind = "saw", hx = 4, spin = 6, motion = { dx = 0, dy = 4, period = 1.4 } })
LevelKit.obstacle(k, 70, 3, { kind = "saw", hx = 4, spin = 6, motion = { dx = 0, dy = 4, period = 1.4, phase = 0.5 } })
LevelKit.flat(k, 220)
LevelKit.hill(k, 110, 40)
LevelKit.flat(k, 190)
LevelKit.shard(k, -80)
-- The big one, landing on track that won't wait for you.
LevelKit.giver(k, -40)
LevelKit.boost(k, -28)
LevelKit.kicker(k, 45, 14)
LevelKit.pit(k, 155, 50, -26)
LevelKit.crumbleBridge(k, 140, -40)
LevelKit.flat(k, 260)

return LevelKit.build(k, "level26", "Level 26: Warp Speed", -80)
