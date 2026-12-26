--!strict
-- What is being held down right now: fingers, the mouse button, keys. Roblox doesn't always
-- say when one is let go (its menu opened, the app was swiped away, the screen turned), so
-- nothing here is trusted for good: a missed release must never leave the throttle stuck.
-- Pure Luau so it can be tested headless.

export type Holds = {
	down: { [any]: boolean }, -- what counts as held
	doubted: { [any]: boolean }, -- older fingers: counted again once they show they're there
}

local Holds = {}

function Holds.new(): Holds
	return { down = {}, doubted = {} }
end

function Holds.press(h: Holds, key: any)
	h.down[key] = true
end

-- A fresh finger puts the ones before it in doubt. If one was let go unnoticed, the next tap
-- clears it; if it is still there, it moves a little and counts again (see `moved`).
function Holds.touch(h: Holds, finger: any)
	for key in h.down do
		h.doubted[key] = true
	end
	table.clear(h.down)
	h.down[finger] = true
end

function Holds.moved(h: Holds, finger: any)
	if h.doubted[finger] then
		h.doubted[finger] = nil
		h.down[finger] = true
	end
end

function Holds.release(h: Holds, key: any)
	h.down[key] = nil
	h.doubted[key] = nil
end

function Holds.clear(h: Holds)
	table.clear(h.down)
	table.clear(h.doubted)
end

-- Is anything held? `isDown` asks the device itself; what it says is up is dropped for good.
function Holds.any(h: Holds, isDown: (any) -> boolean): boolean
	for key in h.down do
		if isDown(key) then
			return true
		end
		h.down[key] = nil
	end
	return false
end

return Holds
