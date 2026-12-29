--!strict
-- The plate at the bottom of a level finish that shows the next thing to chase
-- (shared/NextGoal): what it is, how far along it is and what is left. It rises in with the
-- NEXT button. It isn't a button itself: a press on it goes on like a press anywhere.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Look = require("./Look")
local Motion = require("./Motion")
local NextGoal = require(ReplicatedStorage.Shared.NextGoal)
local Skin = require("./Skin")
local Theme = require("./Theme")

export type Plate = {
	frame: Frame,
	kind: TextLabel,
	name: TextLabel,
	left: TextLabel,
	fill: Frame,
}

local GoalUi = {}

local BAR = Color3.fromRGB(8, 11, 14)
local FROM_BELOW = UDim2.fromScale(0, 0.12)
local FILL = TweenInfo.new(0.7, Enum.EasingStyle.Quint, Enum.EasingDirection.Out, 0, false, 0.15)

-- `size` and `position` (its middle) are shares of `parent`. Hidden until GoalUi.show.
function GoalUi.build(parent: Instance, size: UDim2, position: UDim2, z: number): Plate
	local f = Instance.new("Frame")
	f.Name = "GoalPlate"
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	f.Size = size
	f.Position = position
	f.BackgroundColor3 = Look.CARD
	f.BorderSizePixel = 0
	f.Visible = false
	f.ZIndex = z
	local edge, light = Look.card(f, Theme.outline, 0.25)
	light.BackgroundTransparency = 0.8
	Look.drop(f, 24, 6)

	local kind = Look.quiet(f, "Kind", "", UDim2.fromScale(0.6, 0.22), UDim2.fromScale(0.045, 0.12), Look.SUB)
	local name = Look.text(f, "Name", "", UDim2.fromScale(0.6, 0.33), UDim2.fromScale(0.045, 0.37))
	local left = Look.quiet(f, "Left", "", UDim2.fromScale(0.3, 0.25), UDim2.fromScale(0.655, 0.41), Theme.text)
	left.TextXAlignment = Enum.TextXAlignment.Right

	local bar = Instance.new("Frame")
	bar.Name = "Bar"
	bar.Size = UDim2.fromScale(0.91, 0.08)
	bar.Position = UDim2.fromScale(0.045, 0.8)
	bar.BackgroundColor3 = BAR
	bar.BorderSizePixel = 0
	bar.ZIndex = 8
	bar.Parent = f
	Look.corner(bar, 0.5)
	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(0, 1)
	fill.BorderSizePixel = 0
	fill.ZIndex = 9
	fill.Parent = bar
	Look.corner(fill, 0.5)

	Skin.bind(function(colors)
		edge.Color = colors.outline
		light.BackgroundColor3 = colors.outline
		fill.BackgroundColor3 = colors.outline
	end)
	f.Parent = parent
	return { frame = f, kind = kind, name = name, left = left, fill = fill }
end

function GoalUi.isShown(p: Plate): boolean
	return p.frame.Visible
end

-- Put a goal on it; the bar runs to where you are.
function GoalUi.set(p: Plate, goal: NextGoal.Goal)
	p.kind.Text = goal.kind
	p.name.Text = goal.name
	p.left.Text = goal.left
	p.fill.Visible = goal.progress > 0 -- its round ends would leave a dot at zero
	local size = UDim2.fromScale(goal.progress, 1)
	if Motion.reduced() then
		p.fill.Size = size
	else
		Motion.tween(p.fill, FILL, { Size = size })
	end
end

function GoalUi.show(p: Plate, goal: NextGoal.Goal)
	p.frame.Visible = true
	p.fill.Size = UDim2.fromScale(0, 1)
	Motion.slideIn(p.frame, FROM_BELOW)
	GoalUi.set(p, goal)
end

-- At once, like the button above it.
function GoalUi.hide(p: Plate)
	p.frame.Visible = false
end

return GoalUi
