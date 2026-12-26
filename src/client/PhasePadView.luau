--!strict
-- The PHASE button on phones: listens to the finger, shows what shared/PhasePad draws, and
-- lets the phone vibrate. InputController does the phasing itself, straight from the touch;
-- nothing here can delay it.
--
-- The TextButton stays still, so the place you press never moves away from the thumb. Only
-- the picture inside it moves.

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local BarArt = require(ReplicatedStorage.Shared.BarArt)
local HudSkins = require(ReplicatedStorage.Shared.HudSkins)
local Look = require("./Look")
local Motion = require("./Motion")
local PhaseBar = require("./PhaseBar")
local PhasePad = require(ReplicatedStorage.Shared.PhasePad)
local Skin = require("./Skin")
local Theme = require("./Theme")

local PhasePadView = {}

local SIZE = 0.19 -- of the screen's height

export type Pad = {
	button: TextButton,
	gui: ScreenGui,
	art: Frame,
	word: TextLabel,
	state: PhasePad.State,
	look: PhasePad.Look,
	canvas: BarArt.Canvas,
	cells: { PhaseBar.Cell },
	buzz: { [PhasePad.Beat]: HapticEffect },
}

local function buzzer(kind: Enum.HapticEffectType): HapticEffect
	local e = Instance.new("HapticEffect")
	e.Name = "PhaseBuzz"
	e.Type = kind
	e.Parent = workspace
	return e
end

local function lookOf(): PhasePad.Look
	local p = (HudSkins.get(Skin.id()) or HudSkins.LIST[1]).palette
	if Skin.id() == HudSkins.CLASSIC then
		return { dark = { 0, 60, 55 }, color = { 0, 190, 155 }, bright = { 200, 255, 245 } }
	end
	return { dark = p.button, color = p.outline, bright = p.bright }
end

local function listen(pad: Pad)
	local button, s = pad.button, pad.state
	local finger: InputObject? = nil
	local function place(input: InputObject): (number, number)
		local middle = button.AbsolutePosition + button.AbsoluteSize / 2
		local r = math.max(1, button.AbsoluteSize.Y / 2)
		return (input.Position.X - middle.X) / r, (input.Position.Y - middle.Y) / r
	end
	button.InputBegan:Connect(function(input)
		local t = input.UserInputType
		local press = t == Enum.UserInputType.Touch or t == Enum.UserInputType.MouseButton1
		if press and input.UserInputState == Enum.UserInputState.Begin then
			finger = input
			PhasePad.press(s, place(input))
		end
	end)
	UserInputService.InputChanged:Connect(function(input)
		if input == finger then
			PhasePad.touch(s, place(input))
		end
	end)
	local function lift()
		finger = nil
		PhasePad.release(s)
	end
	-- Anywhere on the screen: the finger may have slid off the button.
	UserInputService.InputEnded:Connect(function(input)
		if input == finger then
			lift()
		end
	end)
	UserInputService.WindowFocusReleased:Connect(lift)
	GuiService.MenuOpened:Connect(lift) -- a finger lifted under Roblox's menu isn't reported
	button:GetPropertyChangedSignal("Visible"):Connect(lift)
end

function PhasePadView.new(gui: ScreenGui, shown: boolean): Pad
	local button = Instance.new("TextButton")
	button.Name = "PhaseButton"
	button.Size = UDim2.fromScale(SIZE, SIZE)
	button.Position = UDim2.fromScale(0.95, 0.9)
	button.AnchorPoint = Vector2.new(1, 1)
	button.BackgroundTransparency = 1
	button.AutoButtonColor = false
	button.Text = ""
	button.Visible = shown
	button.Parent = gui
	local aspect = Instance.new("UIAspectRatioConstraint")
	aspect.Parent = button

	local art = Instance.new("Frame")
	art.Name = "Art"
	art.BackgroundTransparency = 1
	art.Position = UDim2.fromScale(0.5, 0.5)
	art.Size = UDim2.fromOffset(0, 0)
	art.Parent = button

	local word = Instance.new("TextLabel")
	word.Name = "Word"
	word.BackgroundTransparency = 1
	word.AnchorPoint = Vector2.new(0.5, 0.5)
	word.Position = UDim2.fromScale(0.5, 0.5)
	word.Size = UDim2.fromScale(0.6, 0.4)
	word.FontFace = Look.NAME
	word.Text = "PHASE"
	word.TextColor3 = Theme.text
	word.TextScaled = true
	word.ZIndex = 2 -- over the art
	word.Parent = button

	local pad: Pad = {
		button = button,
		gui = gui,
		art = art,
		word = word,
		state = PhasePad.new(),
		look = lookOf(),
		canvas = BarArt.canvas(),
		cells = {},
		buzz = if shown
			then {
				press = buzzer(Enum.HapticEffectType.UIClick),
				ready = buzzer(Enum.HapticEffectType.UIClick),
				fire = buzzer(Enum.HapticEffectType.GameplayCollision),
				deny = buzzer(Enum.HapticEffectType.UIHover),
			}
			else {},
	}
	Skin.bind(function()
		pad.look = lookOf()
	end)
	if shown then
		listen(pad)
	end
	return pad
end

-- Once a frame. `fill` is the meter, or the phase time left while phasing; `riding` is off
-- when no run is going.
function PhasePadView.update(pad: Pad, fill: number, full: boolean, phasing: boolean, riding: boolean, dt: number)
	local s = pad.state
	local calm = Motion.reduced()
	local beat = PhasePad.step(s, fill, full, phasing, riding, dt)
	-- The tutorial's hand squeezes the button through this for a frame, so start from normal.
	Motion.scaleOf(pad.button).Scale = 1
	if not pad.button.Visible then
		return
	end
	local effect = if beat then pad.buzz[beat] else nil
	if effect then
		effect:Play()
	end
	if calm then
		PhasePad.calm(s)
	end
	-- From the screen and not the button, whose size includes that squeeze.
	local screen = pad.gui.AbsoluteSize
	s.r = math.min(screen.X, screen.Y) * SIZE / 2
	PhasePad.paint(pad.canvas, s, pad.look)
	PhaseBar.show(pad.art, pad.canvas, pad.cells)
	local x, y, scale = PhasePad.cap(s)
	pad.word.Position = UDim2.new(0.5, x, 0.5, y)
	pad.word.TextTransparency = 1 - PhasePad.word(s)
	Motion.scaleOf(pad.word).Scale = scale
end

return PhasePadView
