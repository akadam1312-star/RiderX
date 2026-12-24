--!strict
-- Shows the phase bar that shared/BarArt draws, using a pool of plain frames. Used by the
-- HUD and by the skin cards in the shop and inventory.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BarArt = require(ReplicatedStorage.Shared.BarArt)
local HudSkins = require(ReplicatedStorage.Shared.HudSkins)

-- A frame and what it shows now, so only what changed is written to it.
export type Cell = {
	frame: Frame,
	corner: UICorner,
	stroke: UIStroke?,
	gradient: UIGradient?,
	shown: boolean,
	x: number,
	y: number,
	w: number,
	h: number,
	color: number,
	alpha: number,
	round: number,
	rot: number,
	ring: number,
	grad: number,
	color2: number,
	alpha2: number,
}

export type PhaseBar = {
	holder: GuiObject,
	skinId: string,
	state: BarArt.State,
	canvas: BarArt.Canvas,
	cells: { Cell },
}

local PhaseBar = {}

-- Fills `holder`, which should be see-through and must not clip (effects reach outside).
function PhaseBar.new(holder: GuiObject, skinId: string?): PhaseBar
	return {
		holder = holder,
		skinId = skinId or HudSkins.CLASSIC,
		state = BarArt.newState(),
		canvas = BarArt.canvas(),
		cells = {},
	}
end

local function newCell(holder: GuiObject): Cell
	local f = Instance.new("Frame")
	f.Name = "Shape"
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	f.BorderSizePixel = 0
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 0)
	corner.Parent = f
	-- Siblings with the same ZIndex draw in the order they were added, which is the order
	-- the painter drew them in.
	f.Parent = holder
	return {
		frame = f,
		corner = corner,
		stroke = nil,
		gradient = nil,
		shown = true,
		x = -1e9,
		y = 0,
		w = 0,
		h = 0,
		color = -1,
		alpha = -1,
		round = 0,
		rot = 0,
		ring = 0,
		grad = 0,
		color2 = -1,
		alpha2 = -1,
	}
end

-- A shape that fades from one colour to another. The frame itself is plain white and solid,
-- because a UIGradient multiplies what's under it.
local function showFade(cell: Cell, s: BarArt.Shape, color: number)
	local f = cell.frame
	local r2, g2, b2 = math.floor(s.r2 + 0.5), math.floor(s.g2 + 0.5), math.floor(s.b2 + 0.5)
	local color2 = r2 * 65536 + g2 * 256 + b2
	local fresh = cell.grad == 0
	local gradient = cell.gradient
	if not gradient then
		gradient = Instance.new("UIGradient")
		gradient.Parent = f
		cell.gradient = gradient
	end
	local fade = gradient :: UIGradient
	if fresh then
		fade.Enabled = true
		f.BackgroundColor3 = Color3.new(1, 1, 1)
		f.BackgroundTransparency = 0
		if cell.stroke then
			cell.stroke.Enabled = false
		end
	end
	if cell.grad ~= s.grad then
		fade.Rotation = if s.grad == 2 then 90 else 0
	end
	if fresh or cell.color ~= color or cell.color2 ~= color2 then
		fade.Color = ColorSequence.new(Color3.fromRGB(math.floor(s.r + 0.5), math.floor(s.g + 0.5), math.floor(s.b + 0.5)), Color3.fromRGB(r2, g2, b2))
	end
	if fresh or cell.alpha ~= s.alpha or cell.alpha2 ~= s.alpha2 then
		fade.Transparency = NumberSequence.new(1 - s.alpha, 1 - s.alpha2)
	end
	cell.grad, cell.ring = s.grad, 0
	cell.color, cell.color2 = color, color2
	cell.alpha, cell.alpha2 = s.alpha, s.alpha2
end

local function show(cell: Cell, s: BarArt.Shape)
	local f = cell.frame
	if not cell.shown then
		cell.shown = true
		f.Visible = true
	end
	if cell.x ~= s.x or cell.y ~= s.y then
		cell.x, cell.y = s.x, s.y
		f.Position = UDim2.fromOffset(s.x, s.y)
	end
	if cell.w ~= s.w or cell.h ~= s.h then
		cell.w, cell.h = s.w, s.h
		f.Size = UDim2.fromOffset(s.w, s.h)
	end
	if cell.rot ~= s.rot then
		cell.rot = s.rot
		f.Rotation = s.rot
	end
	if cell.round ~= s.round then
		cell.round = s.round
		cell.corner.CornerRadius = UDim.new(0, s.round)
	end
	local r, g, b = math.floor(s.r + 0.5), math.floor(s.g + 0.5), math.floor(s.b + 0.5)
	local color = r * 65536 + g * 256 + b
	if s.grad > 0 then
		showFade(cell, s, color)
		return
	end
	if cell.color == color and cell.alpha == s.alpha and cell.ring == s.ring and cell.grad == 0 then
		return
	end
	if cell.grad ~= 0 then
		cell.grad = 0;
		(cell.gradient :: UIGradient).Enabled = false
	end
	cell.color, cell.alpha, cell.ring = color, s.alpha, s.ring
	local c = Color3.fromRGB(r, g, b)
	local stroke = cell.stroke
	if s.ring > 0 then
		if not stroke then
			stroke = Instance.new("UIStroke")
			stroke.Parent = f
			cell.stroke = stroke
		end
		local line = stroke :: UIStroke
		line.Enabled = true
		line.Color = c
		line.Thickness = s.ring
		line.Transparency = 1 - s.alpha
		f.BackgroundTransparency = 1
	else
		if stroke then
			stroke.Enabled = false
		end
		f.BackgroundColor3 = c
		f.BackgroundTransparency = 1 - s.alpha
	end
end

-- Show a canvas of shapes inside `holder`, reusing the frames in `cells`. For anything
-- drawn with BarArt's pens, not only the bar (the tutorial's boards).
function PhaseBar.show(holder: GuiObject, canvas: BarArt.Canvas, cells: { Cell })
	for i = 1, canvas.count do
		local cell = cells[i]
		if not cell then
			cell = newCell(holder)
			cells[i] = cell
		end
		show(cell, canvas.shapes[i])
	end
	for i = canvas.count + 1, #cells do
		local cell = cells[i]
		if not cell.shown then
			break -- the rest are hidden already
		end
		cell.shown = false
		cell.frame.Visible = false
	end
end

-- Redraw as things are now.
function PhaseBar.draw(bar: PhaseBar)
	local size = bar.holder.AbsoluteSize
	if size.X < 1 or size.Y < 1 then
		return -- not laid out yet
	end
	bar.state.w, bar.state.h = size.X, size.Y
	BarArt.paint(bar.canvas, bar.skinId, bar.state)
	PhaseBar.show(bar.holder, bar.canvas, bar.cells)
end

-- Move on by `dt` seconds and redraw. With `calm` (Reduced Motion) only the fill and its
-- lights change; nothing drifts, sways or bursts.
function PhaseBar.update(bar: PhaseBar, target: number, full: boolean, phasing: boolean, dt: number, calm: boolean?)
	local s = bar.state
	BarArt.step(s, target, full, phasing, dt)
	if calm then
		s.t = 1.3
		s.burst = 1e3
		s.gain = 0
	end
	if bar.holder.Visible then
		PhaseBar.draw(bar)
	end
end

-- Show one moment of the shop demo, standing still.
function PhaseBar.pose(bar: PhaseBar, fill: number, ready: boolean)
	local s = BarArt.newState()
	s.t = 1.3
	s.fill = fill
	s.ready = if ready then 1 else 0
	s.full = ready
	bar.state = s
	PhaseBar.draw(bar)
end

return PhaseBar
