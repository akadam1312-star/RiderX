--!strict
-- Gives every piece of game text a slim bright outline. It watches for text instead of being
-- called per label, so new screens get the outline without doing anything.
-- Screen text takes the outline colour of the GUI skin that's on (client/Skin).
-- A label that already has its own text stroke (the "YOU WON" text) is left alone.

local Skin = require("./Skin")
local Theme = require("./Theme")

local TextOutline = {}

local PER_PIXEL = 0.06 -- outline thickness per pixel of label height
local MIN_THICKNESS = 1
local MAX_THICKNESS = 3

-- Every outline that follows the skin. Weak, so labels that are gone drop out.
local skinned: { [UIStroke]: boolean } = setmetatable({}, { __mode = "k" }) :: any

local function hasTextStroke(text: GuiObject): boolean
	for _, child in text:GetChildren() do
		-- On text objects, a Contextual stroke goes round the letters and a Border one round the box.
		if child:IsA("UIStroke") and (child :: UIStroke).ApplyStrokeMode == Enum.ApplyStrokeMode.Contextual then
			return true
		end
	end
	return false
end

local function apply(instance: Instance, follow: boolean)
	if not (instance:IsA("TextLabel") or instance:IsA("TextButton") or instance:IsA("TextBox")) then
		return
	end
	local text = instance :: TextLabel
	local copied = text:FindFirstChild("TextOutline")
	if copied and follow then
		-- Came with a cloned label. It only needs to follow the skin.
		skinned[copied :: UIStroke] = true
		;(copied :: UIStroke).Color = Skin.colors().outline
	end
	if hasTextStroke(text) then
		return
	end
	local stroke = Instance.new("UIStroke")
	stroke.Name = "TextOutline"
	stroke.Color = if follow then Skin.colors().outline else Theme.textStroke
	if follow then
		skinned[stroke] = true
	end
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

-- Outline all text under `root`, now and later. With `follow` it wears the GUI skin's colour.
function TextOutline.watch(root: Instance, follow: boolean?)
	root.DescendantAdded:Connect(function(instance)
		-- Deferred so a label that brings its own stroke has it by the time we look.
		task.defer(apply, instance, follow == true)
	end)
	for _, instance in root:GetDescendants() do
		apply(instance, follow == true)
	end
end

Skin.bind(function(colors)
	for stroke in skinned do
		stroke.Color = colors.outline
	end
end)

return TextOutline
