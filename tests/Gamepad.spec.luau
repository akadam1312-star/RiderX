--!strict
local Gamepad = require("../src/shared/Gamepad")

-- Buttons are called what's printed on them.
assert(Gamepad.name("ButtonX") == "X")
assert(Gamepad.name("ButtonR2") == "R2")
assert(Gamepad.name("ButtonSquare") == "SQUARE")
assert(Gamepad.name("ButtonSelect") == "VIEW")
assert(Gamepad.words("Press SPACE to go", "SQUARE") == "Press SQUARE to go")
assert(Gamepad.words("Let go before you land", "X") == "Let go before you land")
print("  ok  button names")

-- A new screen starts on its own first button, else the top left one.
local spots = {
	{ x = 700, y = 20, first = false },
	{ x = 60, y = 24, first = false },
	{ x = 300, y = 400, first = true },
}
assert(Gamepad.choose(spots) == 3)
spots[3].first = false
assert(Gamepad.choose(spots, nil) == 2, "a few pixels higher is still the same row")
-- After the selected button went away: the nearest one, whatever comes first.
assert(Gamepad.choose(spots, { x = 320, y = 380 }) == 3)
assert(Gamepad.choose({}) == nil)
print("  ok  where a screen starts")

assert(Gamepad.stick(0.1) == 0 and Gamepad.stick(-0.2) == 0)
assert(Gamepad.stick(1) == 1 and Gamepad.stick(-1) == -1)
assert(Gamepad.stick(0.5) > 0 and Gamepad.stick(0.5) < 0.5)
print("  ok  a stick at rest does nothing")
