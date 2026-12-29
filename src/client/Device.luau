--!strict
-- What the player is playing with right now: mouse and keyboard, a finger or a controller.
-- It can change in the middle of a run, so ask each time or use Device.bind. Also the words
-- for it: "Click", "Tap" or "Press A".

local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Gamepad = require(ReplicatedStorage.Shared.Gamepad)

export type Kind = "mouse" | "touch" | "pad"

local Device = {}

-- The controller's buttons. Riding also has other buttons for hold and phase
-- (client/InputController); these are the ones that are shown.
Device.HOLD = Enum.KeyCode.ButtonA
Device.PHASE = Enum.KeyCode.ButtonX
Device.BACK = Enum.KeyCode.ButtonB
Device.YES = Enum.KeyCode.ButtonY
Device.MENU = Enum.KeyCode.ButtonSelect

local listeners: { () -> () } = {}

local function read(): Kind
	if UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
		return "pad"
	end
	return if UserInputService.TouchEnabled then "touch" else "mouse"
end

local kind: Kind = read()

UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(function()
	local now = read()
	if now ~= kind then
		kind = now
		for _, listener in listeners do
			listener()
		end
	end
end)

function Device.isPad(): boolean
	return kind == "pad"
end

function Device.isTouch(): boolean
	return kind == "touch"
end

-- Calls `listener` now, and again whenever the player switches.
function Device.bind(listener: () -> ())
	table.insert(listeners, listener)
	listener()
end

-- What's printed on a button of the controller in use.
function Device.name(key: Enum.KeyCode): string
	local raw = UserInputService:GetStringForKeyCode(key)
	return Gamepad.name(if raw ~= "" then raw else key.Name)
end

-- `text`, with the button that does it if there is a controller.
function Device.label(text: string, key: Enum.KeyCode): string
	return if kind == "pad" then `{text}  [{Device.name(key)}]` else text
end

-- The words for "press anywhere".
function Device.press(): string
	return if kind == "pad" then `Press {Device.name(Device.HOLD)}` elseif kind == "touch" then "Tap" else "Click"
end

-- A tip written for the keyboard, with its own wording for touch if it has one.
function Device.words(text: string, touchText: string?): string
	if kind == "touch" and touchText then
		return touchText
	end
	return if kind == "pad" then Gamepad.words(text, Device.name(Device.PHASE)) else text
end

-- The two buttons a lesson's picture shows, nil without a controller.
function Device.padKeys(): Gamepad.Keys?
	return if kind == "pad" then { hold = Device.name(Device.HOLD), phase = Device.name(Device.PHASE) } else nil
end

-- Every connected controller.
function Device.pads(): { Enum.UserInputType }
	return UserInputService:GetConnectedGamepads()
end

function Device.isPadButton(input: InputObject): boolean
	return string.sub(input.UserInputType.Name, 1, 7) == "Gamepad"
end

return Device
