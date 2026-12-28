--!strict
-- What a controller's buttons are called, and which button on a screen it should start on.
-- Pure Luau so it can be tested headless; client/Device and client/PadMenu use it.

-- The names of the buttons to hold and to phase with.
export type Keys = { hold: string, phase: string }

local Gamepad = {}

-- What UserInputService:GetStringForKeyCode says, and what's printed on the button.
local NAMES: { [string]: string } = {
	ButtonCross = "CROSS",
	ButtonCircle = "CIRCLE",
	ButtonSquare = "SQUARE",
	ButtonTriangle = "TRIANGLE",
	ButtonSelect = "VIEW",
	ButtonShare = "SHARE",
	ButtonTouchpad = "TOUCHPAD",
}

function Gamepad.name(raw: string): string
	return NAMES[raw] or string.upper((string.gsub(raw, "^Button", "")))
end

-- A line written for the keyboard, with the name of the controller's phase button in it.
function Gamepad.words(text: string, phase: string): string
	return (string.gsub(text, "SPACE", (string.gsub(phase, "%%", "%%%%"))))
end

export type Spot = {
	x: number,
	y: number,
	first: boolean, -- where this screen wants the controller to start
}

local ROW = 12 -- pixels: buttons this close in height are in one row

-- Which of `spots` to select. `near` is where the last selected one was, if it just went
-- away (a list was redrawn, a tab closed); without it, the screen's own first button or else
-- the top left one. nil if there are none.
function Gamepad.choose(spots: { Spot }, near: { x: number, y: number }?): number?
	local anyFirst = false
	local top = math.huge
	for _, s in spots do
		anyFirst = anyFirst or s.first
		top = math.min(top, s.y)
	end
	local best: number? = nil
	local bestCost = math.huge
	for i, s in spots do
		local cost: number
		if near then
			cost = (s.x - near.x) ^ 2 + (s.y - near.y) ^ 2
		elseif anyFirst then
			cost = if s.first then i else math.huge
		else
			cost = if s.y <= top + ROW then s.x else math.huge
		end
		if cost < bestCost then
			best, bestCost = i, cost
		end
	end
	return best
end

-- How far a stick is pushed, with its rest position's wobble taken out: -1..1.
local DEAD = 0.2
function Gamepad.stick(value: number): number
	local size = math.abs(value)
	if size <= DEAD then
		return 0
	end
	return math.sign(value) * math.min(1, (size - DEAD) / (1 - DEAD))
end

return Gamepad
