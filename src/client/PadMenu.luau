--!strict
-- Menus with a controller. Roblox moves the selection from button to button by itself (left
-- stick and D-pad, A presses); this decides which screen that happens on. The screen on top
-- keeps the selection to itself, and while you ride nothing is selected, so that A drives.
--   A press    B back    LB / RB other tab    right stick scroll    View main menu
--   Y / B answer a race call, a duel or a dare, also while riding
-- A new panel (Hud.panel) works without doing anything here. Hud.setBack, Hud.setTabs and
-- the PAD_FIRST attribute are there for panels that want more.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local BoxOpening = require("./BoxOpening")
local Device = require("./Device")
local Gamepad = require(ReplicatedStorage.Shared.Gamepad)
local Hud = require("./Hud")
local Look = require("./Look")
local MapSelectUi = require("./MapSelectUi")
local MenuUi = require("./MenuUi")
local RaceUi = require("./RaceUi")
local RivalUi = require("./RivalUi")
local Skin = require("./Skin")

export type Callbacks = {
	menu: () -> (), -- to the main menu, whatever is going on
	back: () -> (), -- B with no menu up
}

local PadMenu = {}

local SCROLL = 1.6 -- heights of the list a second, with the stick all the way
local NOTCH = 0.25 -- heights of the list for one press of the D-pad

local hudRef: Hud.Hud
local callbacks: Callbacks
local screen: Instance? = nil -- what the selection is kept on
local lastAt: { x: number, y: number }? = nil -- where the selected button is
local menuChoice: GuiObject? = nil -- the card you left the main menu by
local sticks = { left = 0, right = 0 }

local function openPanel(): Frame?
	for _, panel in Hud.panels(hudRef) do
		if Hud.isPanelOpen(panel) then
			return panel
		end
	end
	return nil
end

-- The screen on top, nil while riding.
local function current(): Instance?
	if BoxOpening.isOpen() then
		return BoxOpening.target()
	end
	if MapSelectUi.isOpen() then
		return MapSelectUi.screen()
	end
	return openPanel() or if MenuUi.isOpen() then MenuUi.screen() else nil
end

local function centre(obj: GuiObject): Vector2
	return obj.AbsolutePosition + obj.AbsoluteSize / 2
end

-- Can `obj` be selected on `top`, as far as being shown goes?
local function isShown(obj: GuiObject, top: Instance): boolean
	local at: Instance? = obj
	while at do
		if at:IsA("GuiObject") and not (at :: GuiObject).Visible then
			return false
		end
		if at == top then
			return obj.Selectable
		end
		at = at.Parent
	end
	return false
end

-- Is its middle on the screen, and not scrolled out of a list? Roblox drops a selection that
-- isn't, so one that is still sliding in has to wait.
local function inView(obj: GuiObject, top: Instance): boolean
	local c = centre(obj)
	local at = obj.Parent
	while at and at ~= top do
		if at:IsA("ScrollingFrame") then
			local list = at :: ScrollingFrame
			local from, to = list.AbsolutePosition, list.AbsolutePosition + list.AbsoluteSize
			if c.X < from.X or c.Y < from.Y or c.X > to.X or c.Y > to.Y then
				return false
			end
		end
		at = at.Parent
	end
	local from = hudRef.gui.AbsolutePosition
	local to = from + hudRef.gui.AbsoluteSize
	return c.X > from.X and c.Y > from.Y and c.X < to.X and c.Y < to.Y
end

local function buttonsOf(top: Instance): { GuiObject }
	local list: { GuiObject } = {}
	if top:IsA("GuiButton") then
		table.insert(list, top :: GuiObject)
	end
	for _, d in top:GetDescendants() do
		if d:IsA("GuiButton") and isShown(d :: GuiObject, top) and inView(d :: GuiObject, top) then
			table.insert(list, d :: GuiObject)
		end
	end
	return list
end

local function select(obj: GuiObject?)
	if GuiService.SelectedObject ~= obj then
		GuiService.SelectedObject = obj
	end
end

-- Pick a button on `top`: near the last one if that just went away, else where it starts.
local function pick(top: Instance)
	local choice = menuChoice
	if top == MenuUi.screen() and lastAt == nil and choice and isShown(choice, top) then
		if inView(choice, top) then
			select(choice)
		end
		return
	end
	local buttons = buttonsOf(top)
	local spots: { Gamepad.Spot } = {}
	for i, b in buttons do
		local c = centre(b)
		spots[i] = { x = c.X, y = c.Y, first = b:GetAttribute(Hud.PAD_FIRST) == true }
	end
	local best = Gamepad.choose(spots, lastAt)
	if best then
		select(buttons[best])
	end
end

-- Keep the selection on `top`, however it is moved.
local function enter(top: Instance?)
	screen = top
	lastAt = nil
	select(nil)
	if not top or not top:IsA("GuiBase2d") then
		return
	end
	local group = top :: GuiBase2d
	group.SelectionGroup = true
	group.SelectionBehaviorUp = Enum.SelectionBehavior.Stop
	group.SelectionBehaviorDown = Enum.SelectionBehavior.Stop
	group.SelectionBehaviorLeft = Enum.SelectionBehavior.Stop
	group.SelectionBehaviorRight = Enum.SelectionBehavior.Stop
	for _, d in top:GetDescendants() do
		if d:IsA("ScrollingFrame") then
			(d :: ScrollingFrame).Selectable = false -- what's in it, not the list itself
		end
	end
end

-- Move the lists on the screen by `heights` of what they show. With `plain`, only those
-- without buttons: the others move along with the selection.
local function scroll(heights: number, plain: boolean)
	local top = screen
	if not top or heights == 0 then
		return
	end
	for _, d in top:GetDescendants() do
		if d:IsA("ScrollingFrame") then
			local list = d :: ScrollingFrame
			if plain and list:FindFirstChildWhichIsA("GuiButton", true) then
				continue
			end
			local window = list.AbsoluteWindowSize.Y
			local most = math.max(0, list.AbsoluteCanvasSize.Y - window)
			local y = math.clamp(list.CanvasPosition.Y + heights * window, 0, most)
			list.CanvasPosition = Vector2.new(list.CanvasPosition.X, y)
		end
	end
end

local function step(dt: number)
	if not Device.isPad() then
		return
	end
	local top = current()
	if top ~= screen then
		enter(top)
	end
	if not top then
		select(nil)
		return
	end
	local selected = GuiService.SelectedObject
	if selected and isShown(selected, top) then
		local c = centre(selected)
		lastAt = { x = c.X, y = c.Y }
		if top == MenuUi.screen() then
			menuChoice = selected
		end
	else
		pick(top)
	end
	scroll(-sticks.right * SCROLL * dt, false)
	scroll(-sticks.left * SCROLL * dt, true)
end

local function pressed(key: Enum.KeyCode)
	if key == Device.MENU then
		if not MenuUi.isOpen() and not BoxOpening.isOpen() and not MapSelectUi.isOpen() then
			callbacks.menu()
		end
	elseif BoxOpening.isOpen() or MapSelectUi.isOpen() then
		return -- A does everything there is to do
	elseif key == Device.YES then
		if not RaceUi.answer(true) then
			RivalUi.answer(true)
		end
	elseif key == Device.BACK then
		if RaceUi.answer(false) or RivalUi.answer(false) then
			return
		end
		local panel = openPanel()
		if panel then
			Hud.goBack(hudRef, panel)
		elseif not MenuUi.isOpen() then
			callbacks.back()
		end
	elseif key == Enum.KeyCode.ButtonL1 or key == Enum.KeyCode.ButtonR1 then
		local panel = openPanel()
		local tab = if panel then Hud.stepTab(panel, if key == Enum.KeyCode.ButtonL1 then -1 else 1) else nil
		if tab then
			select(tab)
		end
	elseif key == Enum.KeyCode.DPadUp then
		scroll(-NOTCH, true)
	elseif key == Enum.KeyCode.DPadDown then
		scroll(NOTCH, true)
	end
end

-- The frame round the selected button, in the colours of the GUI skin.
local function buildFrame()
	local gui = Players.LocalPlayer:WaitForChild("PlayerGui") :: PlayerGui
	local f = Instance.new("Frame")
	f.Name = "PadSelection"
	f.BackgroundTransparency = 1
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	f.Position = UDim2.fromScale(0.5, 0.5)
	f.Size = UDim2.new(1, 8, 1, 8)
	Look.corner(f, 0.3)
	local edge = Instance.new("UIStroke")
	edge.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	edge.Thickness = 2
	edge.Parent = f
	Skin.bind(function(colors)
		edge.Color = colors.bright
	end)
	gui.SelectionImageObject = f
end

function PadMenu.start(hud: Hud.Hud, cb: Callbacks)
	hudRef = hud
	callbacks = cb
	buildFrame()
	Device.bind(function()
		-- Roblox's own way in (the View button) would select things while riding.
		GuiService.AutoSelectGuiEnabled = not Device.isPad()
		sticks.left, sticks.right = 0, 0
		enter(nil) -- and `step` finds the screen again
	end)
	UserInputService.InputBegan:Connect(function(input: InputObject)
		if Device.isPadButton(input) and not GuiService.MenuIsOpen then
			pressed(input.KeyCode)
		end
	end)
	UserInputService.InputChanged:Connect(function(input: InputObject)
		if input.KeyCode == Enum.KeyCode.Thumbstick1 then
			sticks.left = Gamepad.stick(input.Position.Y)
		elseif input.KeyCode == Enum.KeyCode.Thumbstick2 then
			sticks.right = Gamepad.stick(input.Position.Y)
		end
	end)
	RunService.Heartbeat:Connect(step)
end

return PadMenu
