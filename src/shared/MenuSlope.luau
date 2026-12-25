--!strict
-- What's behind the main menu: one plain downhill slope with your ride parked on it. It
-- isn't a level: nobody rides it, so it isn't in LevelRegistry and has nothing on it.

local Track = require("./Track")

local HALF_LENGTH = 600 -- studs each way, so neither end shows on the widest screen
local ANGLE = math.rad(-12) -- downhill to the right

local drop = HALF_LENGTH * math.tan(ANGLE)

return Track.compile({
	id = "menu",
	name = "Menu",
	startX = 0,
	pieces = { { { x = -HALF_LENGTH, y = -drop }, { x = HALF_LENGTH, y = drop } } },
	spikes = {},
	givers = {},
	finishX = math.huge, -- no finish gate
	killY = -math.huge,
})
