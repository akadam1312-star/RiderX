--!strict
-- PC: hold left mouse (or W / Up) to accelerate, Space to phase.
-- Mobile: hold anywhere to accelerate, tap the phase button to phase.

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Holds = require(ReplicatedStorage.Shared.Holds)

local InputController = {}

local MOUSE = Enum.UserInputType.MouseButton1

-- Holds MOUSE, a KeyCode for each key, and the InputObject of each finger.
local holds = Holds.new()
local phaseLatched = false
local pressCount = 0

local HOLD_KEYS: { [Enum.KeyCode]: boolean } = {
	[Enum.KeyCode.W] = true,
	[Enum.KeyCode.Up] = true,
}

-- What the device says about something in `holds`, whatever events we got.
local function isDown(key: any): boolean
	if key == MOUSE then
		return UserInputService:IsMouseButtonPressed(MOUSE)
	elseif typeof(key) == "EnumItem" then
		return UserInputService:IsKeyDown(key)
	end
	local state = (key :: InputObject).UserInputState
	return state ~= Enum.UserInputState.End and state ~= Enum.UserInputState.Cancel
end

function InputController.start()
	UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
		if processed then
			return
		end
		local t = input.UserInputType
		if t == MOUSE then
			Holds.press(holds, MOUSE)
			pressCount += 1
		elseif t == Enum.UserInputType.Touch then
			Holds.touch(holds, input)
			pressCount += 1
		elseif t == Enum.UserInputType.Keyboard then
			if input.KeyCode == Enum.KeyCode.Space then
				phaseLatched = true
				pressCount += 1
			elseif HOLD_KEYS[input.KeyCode] then
				Holds.press(holds, input.KeyCode)
				pressCount += 1
			end
		end
	end)
	UserInputService.InputEnded:Connect(function(input: InputObject)
		local t = input.UserInputType
		if t == MOUSE then
			Holds.release(holds, MOUSE)
		elseif t == Enum.UserInputType.Touch then
			Holds.release(holds, input)
		elseif t == Enum.UserInputType.Keyboard then
			Holds.release(holds, input.KeyCode)
		end
	end)
	UserInputService.InputChanged:Connect(function(input: InputObject)
		if input.UserInputType == Enum.UserInputType.Touch then
			Holds.moved(holds, input)
		end
	end)
	-- What is let go in another window, under Roblox's own menu or while typing in the chat
	-- may never reach InputEnded, which would leave the throttle stuck on.
	local function letGo()
		Holds.clear(holds)
	end
	UserInputService.WindowFocusReleased:Connect(letGo)
	UserInputService.TextBoxFocused:Connect(letGo)
	GuiService.MenuOpened:Connect(letGo)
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
	return Holds.any(holds, isDown)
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
