--!strict
-- PC: hold left mouse (or W / Up) to accelerate, Space to phase.
-- Mobile: hold anywhere to accelerate, tap the phase button to phase.

local UserInputService = game:GetService("UserInputService")

local InputController = {}

local mouseDown = false
local keysDown: { [Enum.KeyCode]: boolean } = {}
local touches: { [InputObject]: boolean } = {}
local phaseLatched = false
local pressCount = 0

local HOLD_KEYS: { [Enum.KeyCode]: boolean } = {
	[Enum.KeyCode.W] = true,
	[Enum.KeyCode.Up] = true,
}

function InputController.start()
	UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
		if processed then
			return
		end
		local t = input.UserInputType
		if t == Enum.UserInputType.MouseButton1 then
			mouseDown = true
			pressCount += 1
		elseif t == Enum.UserInputType.Touch then
			touches[input] = true
			pressCount += 1
		elseif t == Enum.UserInputType.Keyboard then
			if input.KeyCode == Enum.KeyCode.Space then
				phaseLatched = true
				pressCount += 1
			elseif HOLD_KEYS[input.KeyCode] then
				keysDown[input.KeyCode] = true
				pressCount += 1
			end
		end
	end)
	UserInputService.InputEnded:Connect(function(input: InputObject)
		local t = input.UserInputType
		if t == Enum.UserInputType.MouseButton1 then
			mouseDown = false
		elseif t == Enum.UserInputType.Touch then
			touches[input] = nil
		elseif t == Enum.UserInputType.Keyboard then
			keysDown[input.KeyCode] = nil
		end
	end)
	-- Releasing focus (alt-tab) shouldn't leave the throttle stuck on.
	UserInputService.WindowFocusReleased:Connect(function()
		mouseDown = false
		table.clear(keysDown)
		table.clear(touches)
	end)
end

-- Hook up the on-screen phase button (mobile).
function InputController.bindPhaseButton(button: GuiButton)
	-- On the way down: Activated only comes when the finger lifts. A finger that slides
	-- onto the button isn't a press (its state is Change, not Begin).
	button.InputBegan:Connect(function(input: InputObject)
		local t = input.UserInputType
		local press = t == Enum.UserInputType.Touch or t == Enum.UserInputType.MouseButton1
		if press and input.UserInputState == Enum.UserInputState.Begin then
			phaseLatched = true
			pressCount += 1
		end
	end)
end

function InputController.isHolding(): boolean
	return mouseDown or next(touches) ~= nil or next(keysDown) ~= nil
end

-- Returns true once per phase press.
function InputController.consumePhase(): boolean
	local p = phaseLatched
	phaseLatched = false
	return p
end

-- Increments on every fresh press; used to detect "press to retry".
function InputController.pressCount(): number
	return pressCount
end

return InputController
