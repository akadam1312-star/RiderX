--!strict
-- Shared GUI motion, so every screen moves the same way: buttons that swell under the
-- cursor and squash when pressed, light sweeps, slides, cascades, counting numbers and
-- neon edges with light running round them.
-- Everything here is safe to interrupt: slides always return to the element's real place
-- (kept in its "Home" attribute) and pops always settle back on normal size.
-- Players who turn on Roblox's Reduced Motion setting get the end state straight away.

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local GlassFx = require("./GlassFx")
local Theme = require("./Theme")
local UiMotion = require(ReplicatedStorage.Shared.UiMotion)

local Motion = {}

local OUT = Enum.EasingDirection.Out
-- The shared vocabulary of speeds.
Motion.QUICK = TweenInfo.new(0.14, Enum.EasingStyle.Quad, OUT)
Motion.PRESS = TweenInfo.new(0.07, Enum.EasingStyle.Quad, OUT)
Motion.BOUNCE = TweenInfo.new(0.32, Enum.EasingStyle.Back, OUT)
Motion.SLIDE = TweenInfo.new(0.38, Enum.EasingStyle.Quint, OUT)

local SCALE = "MotionScale"
local SHEEN = "Sheen"

export type ButtonOptions = {
	hover: number?, -- size under the cursor (1 = normal)
	sheen: boolean?, -- sweep a light across on hover (default true)
}

function Motion.reduced(): boolean
	return GuiService.ReducedMotionEnabled
end

function Motion.tween(inst: Instance, info: TweenInfo, goal: { [string]: any }): Tween
	local t = TweenService:Create(inst, info, goal)
	t:Play()
	return t
end

-- An endless tween, not started. Stop it with Pause if you mean to play it again: Cancel
-- leaves it halfway and the next Play would loop from there. It goes back and forth unless `restart` is set.
function Motion.loop(inst: Instance, seconds: number, goal: { [string]: any }, restart: boolean?, wait: number?): Tween
	local style = if restart then Enum.EasingStyle.Linear else Enum.EasingStyle.Sine
	local info = TweenInfo.new(seconds, style, Enum.EasingDirection.InOut, -1, not restart, wait or 0)
	return TweenService:Create(inst, info, goal)
end

-- The UIScale that all size motion of `obj` goes through.
function Motion.scaleOf(obj: GuiObject): UIScale
	local found = obj:FindFirstChild(SCALE)
	if found then
		return found :: UIScale
	end
	local s = Instance.new("UIScale")
	s.Name = SCALE
	s.Parent = obj
	return s
end

-- Move the anchor to the middle without moving the element, so it scales from its centre.
-- Only for elements sized without an aspect ratio constraint.
function Motion.centre(obj: GuiObject)
	local shift = Vector2.new(0.5, 0.5) - obj.AnchorPoint
	local size = obj.Size
	obj.AnchorPoint = Vector2.new(0.5, 0.5)
	obj.Position += UDim2.new(
		size.X.Scale * shift.X,
		size.X.Offset * shift.X,
		size.Y.Scale * shift.Y,
		size.Y.Offset * shift.Y
	)
end

-- Jump to size `from` and spring back to normal.
function Motion.pop(obj: GuiObject, from: number, delay: number?)
	local s = Motion.scaleOf(obj)
	if Motion.reduced() then
		s.Scale = 1
		return
	end
	s.Scale = from
	local info = TweenInfo.new(0.32, Enum.EasingStyle.Back, OUT, 0, false, delay or 0)
	Motion.tween(s, info, { Scale = 1 })
end

-- Quick side to side wobble (a crash, something you can't do).
function Motion.wobble(obj: GuiObject, degrees: number)
	if Motion.reduced() then
		return
	end
	obj.Rotation = degrees
	Motion.tween(obj, TweenInfo.new(0.55, Enum.EasingStyle.Elastic, OUT), { Rotation = 0 })
end

-- Where `obj` rests, remembered the first time it is asked for.
function Motion.home(obj: GuiObject): UDim2
	local home = obj:GetAttribute("Home")
	if typeof(home) == "UDim2" then
		return home
	end
	obj:SetAttribute("Home", obj.Position)
	return obj.Position
end

-- Give `obj` a new resting place and put it there.
function Motion.setHome(obj: GuiObject, home: UDim2)
	obj:SetAttribute("Home", home)
	obj.Position = home
end

-- Give `obj` a new resting place and glide there.
function Motion.moveHome(obj: GuiObject, home: UDim2)
	if Motion.home(obj) == home then
		return
	end
	obj:SetAttribute("Home", home)
	Motion.tween(obj, Motion.SLIDE, { Position = home })
end

-- Slide in from `offset` away to its place.
function Motion.slideIn(obj: GuiObject, offset: UDim2, delay: number?)
	local home = Motion.home(obj)
	if Motion.reduced() then
		obj.Position = home
		return
	end
	obj.Position = home + offset
	Motion.tween(obj, TweenInfo.new(0.38, Enum.EasingStyle.Quint, OUT, 0, false, delay or 0), { Position = home })
end

function Motion.slideOut(obj: GuiObject, offset: UDim2, delay: number?)
	local home = Motion.home(obj)
	if Motion.reduced() then
		return
	end
	Motion.tween(
		obj,
		TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0, false, delay or 0),
		{ Position = home + offset }
	)
end

-- Slide a list in one after another.
function Motion.cascade(list: { GuiObject }, offset: UDim2)
	for i, obj in list do
		Motion.slideIn(obj, offset, UiMotion.stagger(i, 0.03, 0.36))
	end
end

-- An invisible slot for a layout to place. The element inside it is free to move and
-- scale without the layout pulling it back.
function Motion.slot(parent: Instance, name: string, order: number): Frame
	local f = Instance.new("Frame")
	f.Name = name
	f.LayoutOrder = order
	f.BackgroundTransparency = 1
	f.Parent = parent
	return f
end

-- Fill a slot from its centre.
function Motion.fill(obj: GuiObject, slot: Frame)
	obj.Size = UDim2.fromScale(1, 1)
	obj.AnchorPoint = Vector2.new(0.5, 0.5)
	obj.Position = UDim2.fromScale(0.5, 0.5)
	obj.Parent = slot
end

local function sheenOf(obj: GuiObject): UIGradient
	local existing = obj:FindFirstChild(SHEEN)
	if existing then
		return existing:FindFirstChildOfClass("UIGradient") :: UIGradient
	end
	-- Covers the whole element, undoing any padding, with the same rounded corners, so
	-- the light never spills past the edge.
	local f = Instance.new("Frame")
	f.Name = SHEEN
	f.BackgroundColor3 = Color3.new(1, 1, 1)
	f.BackgroundTransparency = 0.72
	f.BorderSizePixel = 0
	f.ZIndex = 20
	f.Size = UDim2.fromScale(1, 1)
	local found = obj:FindFirstChildOfClass("UIPadding")
	if found then
		local pad = found :: UIPadding
		local w = 1 - pad.PaddingLeft.Scale - pad.PaddingRight.Scale
		local h = 1 - pad.PaddingTop.Scale - pad.PaddingBottom.Scale
		f.Size = UDim2.fromScale(1 / w, 1 / h)
		f.Position = UDim2.fromScale(-pad.PaddingLeft.Scale / w, -pad.PaddingTop.Scale / h)
	end
	local corner = obj:FindFirstChildOfClass("UICorner")
	if corner then
		corner:Clone().Parent = f
	end
	local g = Instance.new("UIGradient")
	g.Rotation = 20
	g.Offset = Vector2.new(-1, 0)
	g.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.35, 1),
		NumberSequenceKeypoint.new(0.5, 0),
		NumberSequenceKeypoint.new(0.65, 1),
		NumberSequenceKeypoint.new(1, 1),
	})
	g.Parent = f
	f.Parent = obj
	return g
end

-- Sweep a band of light across `obj` once.
function Motion.sheen(obj: GuiObject)
	if Motion.reduced() then
		return
	end
	local g = sheenOf(obj)
	g.Offset = Vector2.new(-1, 0)
	Motion.tween(g, TweenInfo.new(0.55, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut), { Offset = Vector2.new(1, 0) })
end

-- The same sweep every few seconds, for a button that wants attention. Not started.
function Motion.sheenLoop(obj: GuiObject, every: number): Tween
	local g = sheenOf(obj)
	local info = TweenInfo.new(0.8, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, false, every)
	return TweenService:Create(g, info, { Offset = Vector2.new(1, 0) })
end

-- Make a button feel alive: swells under the cursor, squashes while held, springs back,
-- and throws a few sparks where it was hit.
-- Scales from the anchor point, so centre it first (see Motion.centre). Returns a function
-- that puts it back to rest, for a screen that closed under the cursor.
function Motion.button(b: GuiButton, options: ButtonOptions?): () -> ()
	local over = (options and options.hover) or 1.05
	local sheen = not options or options.sheen ~= false
	local s = Motion.scaleOf(b)
	s.Scale = 1
	local hovered = false
	local function settle(info: TweenInfo)
		Motion.tween(s, info, { Scale = if hovered then over else 1 })
	end
	local function enter()
		if hovered then
			return
		end
		hovered = true
		settle(Motion.BOUNCE)
		if sheen then
			Motion.sheen(b)
		end
	end
	local function leave()
		hovered = false
		settle(Motion.QUICK)
	end
	b.MouseEnter:Connect(enter)
	b.MouseLeave:Connect(leave)
	b.SelectionGained:Connect(enter)
	b.SelectionLost:Connect(leave)
	b.MouseButton1Down:Connect(function()
		Motion.tween(s, Motion.PRESS, { Scale = 0.93 })
	end)
	b.MouseButton1Up:Connect(function()
		settle(Motion.BOUNCE)
	end)
	b.Activated:Connect(function(input: InputObject)
		GlassFx.tap(b, input)
	end)
	b.InputEnded:Connect(function(input)
		-- A finger never "leaves", so lifting it ends the hover too.
		if input.UserInputType == Enum.UserInputType.Touch then
			leave()
		end
	end)
	local function reset()
		hovered = false
		s.Scale = 1
	end
	b:GetPropertyChangedSignal("Visible"):Connect(reset)
	return reset
end

-- Calls `enter` when the cursor comes over `obj` and `leave` when it goes. For a controller
-- the same happens when `button` (`obj` itself if there's none) is selected.
function Motion.pointed(obj: GuiObject, enter: () -> (), leave: () -> (), button: GuiObject?)
	obj.MouseEnter:Connect(function()
		enter()
	end)
	obj.MouseLeave:Connect(function()
		leave()
	end)
	local b = button or obj
	b.SelectionGained:Connect(function()
		enter()
	end)
	b.SelectionLost:Connect(function()
		leave()
	end)
end

-- A neon edge with a bright patch of light that runs round it. Returns the loop, not started.
function Motion.runningEdge(stroke: UIStroke, dim: Color3, bright: Color3, seconds: number): Tween
	stroke.Color = Color3.new(1, 1, 1)
	local g = Instance.new("UIGradient")
	g.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, dim),
		ColorSequenceKeypoint.new(0.6, dim),
		ColorSequenceKeypoint.new(0.85, bright),
		ColorSequenceKeypoint.new(1, dim),
	})
	-- Away from the light the edge is barely there, so it reads as light and not as a border.
	g.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.6),
		NumberSequenceKeypoint.new(0.35, 0.85),
		NumberSequenceKeypoint.new(0.6, 0.7),
		NumberSequenceKeypoint.new(0.85, 0),
		NumberSequenceKeypoint.new(1, 0.6),
	})
	g.Parent = stroke
	return Motion.loop(g, seconds, { Rotation = 360 }, true)
end

-- Counting numbers ----------------------------------------------------------------

type Count = { from: number, to: number, t: number, seconds: number, draw: (number) -> () }

local counts: { [TextLabel]: Count } = {}
local shown: { [TextLabel]: number } = {}
local ticking = false

local function shownNow(label: TextLabel): number?
	local c = counts[label]
	return if c then UiMotion.countAt(c.from, c.to, c.t, c.seconds) else shown[label]
end

-- Show `value` through `draw`, counting there from whatever is showing now. The first
-- value just appears. Returns true if it went up. For labels that live as long as the game.
function Motion.count(label: TextLabel, value: number, draw: (number) -> ()): boolean
	local from = shownNow(label)
	shown[label] = value
	if from == nil or from == value or Motion.reduced() then
		counts[label] = nil
		draw(value)
		return from ~= nil and value > from
	end
	counts[label] = { from = from, to = value, t = 0, seconds = UiMotion.countSeconds(from, value), draw = draw }
	if not ticking then
		ticking = true
		local conn: RBXScriptConnection
		conn = RunService.Heartbeat:Connect(function(dt)
			for l, c in counts do
				c.t += dt
				c.draw(UiMotion.countAt(c.from, c.to, c.t, c.seconds))
				if c.t >= c.seconds then
					counts[l] = nil
				end
			end
			if next(counts) == nil then
				ticking = false
				conn:Disconnect()
			end
		end)
	end
	return value > from
end

-- Light text up in the neon colour and let it cool back to white (or its own colour).
function Motion.flashText(label: TextLabel, rest: Color3?)
	label.TextColor3 = Theme.outline
	Motion.tween(label, TweenInfo.new(0.6, Enum.EasingStyle.Quad, OUT), { TextColor3 = rest or Theme.text })
end

return Motion
