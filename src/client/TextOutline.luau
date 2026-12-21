--!strict
-- Gives every piece of game text a slim bright outline. It watches for text instead of being
-- called per label, so new screens get the outline without doing anything.
-- A label that already has its own text stroke (the "YOU WON" text) is left alone.

local Theme = require("./Theme")

local TextOutline = {}

local PER_PIXEL = 0.06 -- outline thickness per pixel of label height
local MIN_THICKNESS = 1
local MAX_THICKNESS = 3

local function hasTextStroke(text: GuiObject): boolean
	for _, child in text:GetChildren() do
		-- On text objects, a Contextual stroke goes round the letters and a Border one round the box.
		if child:IsA("UIStroke") and (child :: UIStroke).ApplyStrokeMode == Enum.ApplyStrokeMode.Contextual then
			return true
		end
	end
	return false
end

local function apply(instance: Instance)
	if not (instance:IsA("TextLabel") or instance:IsA("TextButton") or instance:IsA("TextBox")) then
		return
	end
	local text = instance :: TextLabel
	if hasTextStroke(text) then
		return
	end
	local stroke = Instance.new("UIStroke")
	stroke.Name = "TextOutline"
	stroke.Color = Theme.textStroke
	stroke.Parent = text

	-- A UIStroke does not fade with its text by itself.
	local function fade()
		stroke.Transparency = text.TextTransparency
	end
	local function resize()
		stroke.Thickness = math.clamp(text.AbsoluteSize.Y * PER_PIXEL, MIN_THICKNESS, MAX_THICKNESS)
	end
	text:GetPropertyChangedSignal("TextTransparency"):Connect(fade)
	text:GetPropertyChangedSignal("AbsoluteSize"):Connect(resize)
	fade()
	resize()
end

-- Outline all text under `root`, now and later.
function TextOutline.watch(root: Instance)
	root.DescendantAdded:Connect(function(instance)
		-- Deferred so a label that brings its own stroke has it by the time we look.
		task.defer(apply, instance)
	end)
	for _, instance in root:GetDescendants() do
		apply(instance)
	end
end

return TextOutline
