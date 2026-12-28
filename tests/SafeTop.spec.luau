--!strict
-- Nothing of ours sits under Roblox's bar, on any screen, and big screens stay as they were.

local SafeTop = require("../src/shared/SafeTop")

print("SafeTop")

local BAR = 58
for _, height in { 320, 360, 390, 430, 720, 768, 1080, 1440 } do
	for _, first in { 0.05, 0.075 } do
		local push = SafeTop.push(BAR, height, first)
		local at = push + first * (height - push)
		assert(at >= BAR + SafeTop.GAP - 1e-6, `starts under the bar at {height}, was {at}`)
		assert(push == 0 or at < BAR + SafeTop.GAP + 1, "and no lower than it has to")
	end
	for _, size in { 0.5, 0.74, 0.8 } do
		local fitted, centre = SafeTop.panel(BAR, height, size, 0.88)
		assert((centre - fitted / 2) * height >= BAR + SafeTop.GAP - 1e-6, `panel under the bar at {height}`)
		assert(fitted <= size and fitted > 0.6 * size, `panel keeps most of its height at {height}`)
		assert(centre == 0.5 or centre + fitted / 2 <= 0.88 + 1e-6, "panel stays above the BACK button")
	end
end

assert(SafeTop.push(BAR, 1080, 0.075) == 0, "the menu on a monitor doesn't move")
local size, centre = SafeTop.panel(BAR, 1080, 0.74, 0.88)
assert(size == 0.74 and centre == 0.5, "nor do its panels")
assert(SafeTop.push(0, 390, 0.075) == 0, "no bar, no push")
size, centre = SafeTop.panel(0, 390, 0.8, 0.88)
assert(size == 0.8 and centre == 0.5, "no bar, panel in the middle")
