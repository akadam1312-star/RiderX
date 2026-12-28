--!strict
-- Keeping the GUI clear of Roblox's own buttons along the top of the screen. Those are a
-- fixed number of pixels high, so they take up far more of a phone than of a monitor.
-- Pure sums; client/TopBar knows how high the bar is.

local SafeTop = {}

SafeTop.GAP = 8 -- pixels between Roblox's bar and the first thing under it

-- For a layer that fills a screen `height` high and whose first thing starts at `first` (a
-- share of the layer): how many pixels to push its top down, keeping its bottom where it
-- is, so that thing starts under the bar. 0 where it is clear already.
function SafeTop.push(bar: number, height: number, first: number): number
	if bar <= 0 or height <= 0 then
		return 0
	end
	return math.max(0, math.ceil((bar + SafeTop.GAP - first * height) / (1 - first)))
end

-- For a panel `size` high (a share of the screen) in the middle of the screen: the height
-- and centre, in shares, that keep it between the bar and `bottom`. Unchanged where it is
-- clear of the bar already.
function SafeTop.panel(bar: number, height: number, size: number, bottom: number): (number, number)
	local top = if height > 0 then (bar + SafeTop.GAP) / height else 0
	if bar <= 0 or (1 - size) / 2 >= top then
		return size, 0.5
	end
	local fitted = math.min(size, bottom - top)
	return fitted, top + fitted / 2
end

return SafeTop
