--!strict
-- The finish of every piece of game text. It watches for text instead of being called per
-- label, so new screens get it without doing anything.
-- Letters are lit from above: white on top, running into the GUI skin's colour (client/Skin).
-- Big ones are chromed, with a horizon through the middle and fine lines under it. Behind
-- them is a thin dark edge that keeps them readable over anything, never a bright outline.
-- A label with its own text stroke or gradient keeps that.

local Look = require("./Look")
local Skin = require("./Skin")
local Theme = require("./Theme")

local TextOutline = {}

local EDGE = Color3.fromRGB(0, 4, 8)
local FACE = "Face"
local EDGE_ALPHA = 0.7
local CHROME_FROM = 34 -- pixels of label height

type Face = { gradient: UIGradient, chrome: boolean, pale: boolean }
-- Every face that follows the skin. Weak, so labels that are gone drop out.
local skinned: { [TextLabel]: Face } = setmetatable({}, { __mode = "k" }) :: any

local function hasTextStroke(text: GuiObject): boolean
	for _, child in text:GetChildren() do
		-- On text objects, a Contextual stroke goes round the letters and a Border one round the box.
		if child:IsA("UIStroke") and (child :: UIStroke).ApplyStrokeMode == Enum.ApplyStrokeMode.Contextual then
			return true
		end
	end
	return false
end

-- White letters take the tint. Coloured ones (gold, a rarity) only get darker, because a
-- gradient multiplies and gold times cyan is green.
local function isPale(c: Color3): boolean
	return math.min(c.R, c.G, c.B) > 0.7
end

local function draw(face: Face, follow: boolean)
	local tint = if not face.pale then Color3.new(0.45, 0.45, 0.45) elseif follow then Skin.colors().outline else Theme.textStroke
	face.gradient.Color = Look.face(tint, face.chrome)
end

-- Light the letters. Only labels: on a button a gradient would shade its background
-- too. And not sentences, whose second line would end up in the dark.
local function light(text: TextLabel, follow: boolean)
	local found = text:FindFirstChildOfClass("UIGradient") :: UIGradient?
	if not text:IsA("TextLabel") or (found and found.Name ~= FACE) or text.FontFace == Look.BODY then
		return
	end
	local g = found or Instance.new("UIGradient") -- a cloned label brings a copy
	g.Name = FACE
	g.Rotation = 90
	local face: Face = { gradient = g, chrome = text.AbsoluteSize.Y >= CHROME_FROM, pale = isPale(text.TextColor3) }
	draw(face, follow)
	g.Parent = text
	if follow then
		skinned[text] = face
	end
	local function check()
		local chrome, pale = text.AbsoluteSize.Y >= CHROME_FROM, isPale(text.TextColor3)
		if chrome ~= face.chrome or pale ~= face.pale then
			face.chrome, face.pale = chrome, pale
			draw(face, follow)
		end
	end
	text:GetPropertyChangedSignal("AbsoluteSize"):Connect(check)
	text:GetPropertyChangedSignal("TextColor3"):Connect(check)
end

local function apply(instance: Instance, follow: boolean)
	if not (instance:IsA("TextLabel") or instance:IsA("TextButton") or instance:IsA("TextBox")) then
		return
	end
	local text = instance :: TextLabel
	local copied = text:FindFirstChild("TextOutline")
	if copied then
		copied:Destroy() -- came with a cloned label; it needs one that is wired up
	end
	if hasTextStroke(text) then
		return
	end
	light(text, follow)
	local stroke = Instance.new("UIStroke")
	stroke.Name = "TextOutline"
	stroke.Color = EDGE
	stroke.Thickness = 1
	stroke.Parent = text

	-- A UIStroke does not fade with its text by itself.
	-- Dark letters on a bright button don't want one at all.
	local function fade()
		local c = text.TextColor3
		local dark = math.max(c.R, c.G, c.B) < 0.25
		stroke.Transparency = if dark then 1 else 1 - EDGE_ALPHA * (1 - text.TextTransparency)
	end
	text:GetPropertyChangedSignal("TextTransparency"):Connect(fade)
	text:GetPropertyChangedSignal("TextColor3"):Connect(fade)
	fade()
end

-- Finish all text under `root`, now and later. With `follow` it wears the GUI skin's colour.
function TextOutline.watch(root: Instance, follow: boolean?)
	root.DescendantAdded:Connect(function(instance)
		-- Deferred so a label that brings its own stroke has it by the time we look.
		task.defer(apply, instance, follow == true)
	end)
	for _, instance in root:GetDescendants() do
		apply(instance, follow == true)
	end
end

Skin.bind(function()
	for _, face in skinned do
		draw(face, true)
	end
end)

return TextOutline
