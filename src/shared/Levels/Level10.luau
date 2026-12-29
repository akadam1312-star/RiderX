--!strict
-- Level 10 "Turning Cubes": no spikes, but now the cubes go places. First they slide, then
-- they ride up and down, with loops in between, and the end is the biggest jump so far.

local LevelKit = require("../LevelKit")

-- Cubes that move as well as turn, each out of step with the one before.
local function movingCubes(k: LevelKit.Kit, count: number, dx: number, dy: number, turn: number)
	local radius, spin, drop = 7, -0.5, 18
	local step = 2 * radius + 14 + dx * 0.6
	for i = 0, count - 1 do
		local x = 14 + dx * 0.3 + i * step
		LevelKit.rotor(k, x, -5.5 - drop * i, radius, 4, spin, {
			angle = turn - spin * x / 75,
			motion = { dx = dx, dy = dy, period = 3, phase = i * 0.5 },
		})
	end
	LevelKit.pit(k, count * step + dx, drop * count + 25, -drop * count - 2)
end

local k = LevelKit.new(-40, 0)

LevelKit.flat(k, 270)
LevelKit.shard(k, -180)
LevelKit.hint(k, -180, "No spikes here, but the cubes won't sit still")
movingCubes(k, 3, 5, 0, 0)
LevelKit.flat(k, 100)
LevelKit.shard(k, -40)
LevelKit.loop(k, 13)
LevelKit.loop(k, 14)
LevelKit.shard(k, -10)
LevelKit.hill(k, 120, 52)
LevelKit.flat(k, 170)
LevelKit.shard(k, -90)
movingCubes(k, 3, 0, 3, 0)
LevelKit.flat(k, 100)
LevelKit.shard(k, -40)
LevelKit.cliff(k, 6, 55, 26, 95, 46)
LevelKit.flat(k, 170)
LevelKit.hint(k, -130, "Five steady ones to the top of the drop")
LevelKit.cubeJumps(k, 5, { radius = 7, drop = 18, spin = -0.5 })
LevelKit.flat(k, 100)
LevelKit.shard(k, -40)
LevelKit.hill(k, 150, 70)
LevelKit.flat(k, 80)
LevelKit.hint(k, -110, "BIG DROP: flip all the way down")
LevelKit.cliff(k, 7, 80, 80, 180, 90)
LevelKit.flat(k, 220)

return LevelKit.build(k, "level10", "Level 10: Turning Cubes", -80)
