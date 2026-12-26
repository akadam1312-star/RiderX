--!strict
-- The throttle never stays on after a release the game wasn't told about.

local Holds = require("../src/shared/Holds")

print("Holds")

local function ok(name: string, cond: boolean)
	if not cond then
		error(`FAILED: {name}`, 0)
	end
	print(`  ok  {name}`)
end

local up: { [any]: boolean } = {} -- what the device says is up
local function isDown(key: any): boolean
	return not up[key]
end

local h = Holds.new()
ok("nothing held at first", not Holds.any(h, isDown))
Holds.press(h, "mouse")
ok("a press holds", Holds.any(h, isDown) and Holds.any(h, isDown))
Holds.release(h, "mouse")
ok("a release lets go", not Holds.any(h, isDown))

Holds.press(h, "mouse")
up.mouse = true
ok("missed release: the device says it's up", not Holds.any(h, isDown))
up.mouse = nil
ok("and it doesn't come back by itself", not Holds.any(h, isDown))

Holds.press(h, "W")
Holds.touch(h, "a")
Holds.clear(h)
Holds.moved(h, "a")
ok("the Roblox menu or losing the window lets go of everything", not Holds.any(h, isDown))

Holds.touch(h, "lost")
Holds.touch(h, "b")
Holds.release(h, "b")
ok("a finger lost without a word is cleared by the next tap", not Holds.any(h, isDown))

Holds.touch(h, "a")
Holds.touch(h, "b")
Holds.release(h, "a")
ok("changing thumbs keeps holding", Holds.any(h, isDown))
Holds.release(h, "b")
ok("until both are up", not Holds.any(h, isDown))

Holds.touch(h, "a")
Holds.touch(h, "b")
Holds.release(h, "b")
Holds.moved(h, "a")
ok("a finger that is still there counts again", Holds.any(h, isDown))
Holds.release(h, "a")
Holds.moved(h, "a")
ok("but not once it has been lifted", not Holds.any(h, isDown))

Holds.moved(h, "button")
ok("a finger that began on a button never holds", not Holds.any(h, isDown))
