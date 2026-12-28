--!strict
-- PC: hold left mouse (or W / Up) to accelerate, Space to phase.
-- Mobile: hold anywhere to accelerate, tap the phase button to phase.
-- Controller: hold A or the right trigger to accelerate, X, a bumper or the left trigger to phase.

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Device = require("./Device")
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

local PAD_HOLD: { [Enum.KeyCode]: boolean } = {
	[Device.HOLD] = true,
	[Enum.KeyCode.ButtonR2] = true,
}
-- Several, so a thumb that is holding A has a finger free for it.
local PAD_PHASE: { [Enum.KeyCode]: boolean } = {
	[Device.PHASE] = true,
	[Enum.KeyCode.ButtonL1] = true,
	[Enum.KeyCode.ButtonR1] = true,
	[Enum.KeyCode.ButtonL2] = true,
}

-- The last things that happened to the throttle, oldest first (for client/HoldReadout).
export type LogEntry = { at: number, what: string }
local LOG_SIZE = 8
local log: { LogEntry } = {}

local function note(what: string)
	if #log >= LOG_SIZE then
		table.remove(log, 1)
	end
	table.insert(log, { at = os.clock(), what = what })
end

local function nameOf(key: any): string
	if key == MOUSE then
		return "mouse"
	elseif typeof(key) == "EnumItem" then
		return key.Name
	end
	return "finger"
end

-- The name of an input that can drive the car, nil for any other.
local function throttleName(input: InputObject): string?
	local t = input.UserInputType
	if t == MOUSE then
		return "mouse"
	elseif t == Enum.UserInputType.Touch then
		return "finger"
	elseif t == Enum.UserInputType.Keyboard and HOLD_KEYS[input.KeyCode] then
		return input.KeyCode.Name
	elseif PAD_HOLD[input.KeyCode] then
		return input.KeyCode.Name
	end
	return nil
end

local function padDown(key: Enum.KeyCode): boolean
	for _, pad in Device.pads() do
		if UserInputService:IsGamepadButtonDown(pad, key) then
			return true
		end
	end
	return false
end

-- A press on a controller. Whether Roblox "processed" it says nothing here: its own walking
-- controls take A even with no character to walk. What counts is that no button is selected
-- (client/PadMenu does that while there is a menu) and that Roblox's own menu is closed.
local function padPressed(key: Enum.KeyCode)
	if GuiService.SelectedObject or GuiService.MenuIsOpen or UserInputService:GetFocusedTextBox() then
		return
	end
	if PAD_HOLD[key] then
		Holds.press(holds, key)
		pressCount += 1
	elseif PAD_PHASE[key] then
		phaseLatched = true
		pressCount += 1
	end
end

-- What the device says about something in `holds`, whatever events we got.
local function isDown(key: any): boolean
	if key == MOUSE then
		return UserInputService:IsMouseButtonPressed(MOUSE)
	elseif PAD_HOLD[key] then
		return padDown(key)
	elseif typeof(key) == "EnumItem" then
		return UserInputService:IsKeyDown(key)
	end
	local state = (key :: InputObject).UserInputState
	return state ~= Enum.UserInputState.End and state ~= Enum.UserInputState.Cancel
end

function InputController.start()
	UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
		local name = throttleName(input)
		if name then
			note(if processed then `{name} down, on a button` else `{name} down`)
		end
		if Device.isPadButton(input) then
			padPressed(input.KeyCode)
			return
		end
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
		local name = throttleName(input)
		if name then
			note(`{name} up`)
		end
		local t = input.UserInputType
		if t == MOUSE then
			Holds.release(holds, MOUSE)
		elseif t == Enum.UserInputType.Touch then
			Holds.release(holds, input)
		elseif t == Enum.UserInputType.Keyboard then
			Holds.release(holds, input.KeyCode)
		elseif PAD_HOLD[input.KeyCode] then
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
	local function letGoOn(signal: RBXScriptSignal, what: string)
		signal:Connect(function()
			note(what)
			Holds.clear(holds)
		end)
	end
	letGoOn(UserInputService.WindowFocusReleased, "window lost focus")
	letGoOn(UserInputService.TextBoxFocused :: any, "typing")
	letGoOn(GuiService.MenuOpened, "Roblox menu opened")
	UserInputService.WindowFocused:Connect(function()
		note("window got focus")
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

-- A button that does what a press anywhere else does, like NEXT after a level. Presses on
-- buttons aren't counted by themselves.
function InputController.bindPressButton(button: GuiButton)
	button.InputBegan:Connect(function(input: InputObject)
		local t = input.UserInputType
		local press = t == Enum.UserInputType.Touch or t == Enum.UserInputType.MouseButton1
		if press and input.UserInputState == Enum.UserInputState.Begin then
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

-- What counts as held right now, by name.
function InputController.heldNames(): { string }
	local names = {}
	if Holds.any(holds, isDown) then
		for key in holds.down do
			table.insert(names, nameOf(key))
		end
	end
	return names
end

-- What Roblox itself reports, whether or not the game counts it.
function InputController.deviceSays(): string
	local down = {}
	if UserInputService:IsMouseButtonPressed(MOUSE) then
		table.insert(down, "mouse")
	end
	for key in HOLD_KEYS do
		if UserInputService:IsKeyDown(key) then
			table.insert(down, key.Name)
		end
	end
	for key in PAD_HOLD do
		if padDown(key) then
			table.insert(down, key.Name)
		end
	end
	return if #down > 0 then `{table.concat(down, " + ")} down` else "mouse and keys up"
end

function InputController.recent(): { LogEntry }
	return log
end

return InputController
