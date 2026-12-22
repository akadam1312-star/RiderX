--!strict
-- Daily level example "Domino": the road falls down behind you from start to finish. Every
-- island is smaller than the last, and the saw at the end wants a phase you have to save.

local LevelKit = require("../../LevelKit")

local k = LevelKit.new(-40, 0)
LevelKit.flat(k, 130)
LevelKit.hint(k, -110, "DOMINO: the road falls behind you. Don't stop")
LevelKit.crumbleBridge(k, 112, -10)
LevelKit.crumbleBridge(k, 48, 9)
LevelKit.pit(k, 40, 40, -16)
LevelKit.crumbleBridge(k, 88, -14)
LevelKit.crumbleBridge(k, 40, 8)
LevelKit.pit(k, 40, 40, -16)
LevelKit.crumbleBridge(k, 72, -12)
LevelKit.crumbleBridge(k, 40, 8)
LevelKit.pit(k, 40, 40, -18)
LevelKit.crumbleBridge(k, 104, -16)
-- The last stretch: two saws on falling road, and one block to get through them.
LevelKit.giver(k, -40, 6.5)
LevelKit.flat(k, 24)
for i = 0, 1 do
	LevelKit.obstacle(k, 22 + i * 30, 3, {
		kind = "saw",
		hx = 4,
		spin = 6,
		motion = { dx = 0, dy = 3, period = 1.4, phase = i * 0.5 },
	})
end
LevelKit.crumbleBridge(k, 96, 0)
LevelKit.flat(k, 210)

return LevelKit.build(k, "daily-example-4", "Domino", -80)
