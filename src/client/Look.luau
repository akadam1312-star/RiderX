--!strict
-- How the GUI is drawn: every panel, card, button and title gets its finish here, so the
-- screens share one look and a change to it is made once.
-- The look is cut glass and paint, not outlines: light falls from the top left, so an edge
-- is a hairline that is bright there and fades out; surfaces run from dark to light and
-- carry a fine diagonal weave; one corner is swept and the others are nearly square; what's
-- selected glows instead of getting a thicker border. Heavy letters are only used for
-- titles, and those are chromed (client/TextOutline does it for all text).
-- Everything here is a gradient, a corner or a shadow. No images to load or upload.

local CollectionService = game:GetService("CollectionService")

local Graphics = require("./Graphics")
local Motion = require("./Motion")
local Skin = require("./Skin")

local Look = {}

-- Squared-off racing letters for titles, names and buttons; a plain face for sentences.
Look.TITLE = Font.new("rbxasset://fonts/families/Sarpanch.json", Enum.FontWeight.Heavy)
-- Medium, because from semibold to extra bold this font draws ":" as a single dot.
Look.NAME = Font.new("rbxasset://fonts/families/Sarpanch.json", Enum.FontWeight.Medium)
Look.LOUD = Font.new("rbxasset://fonts/families/Sarpanch.json", Enum.FontWeight.Bold) -- bright buttons
Look.BODY = Font.new("rbxasset://fonts/families/TitilliumWeb.json", Enum.FontWeight.Bold)

-- What happens during a run: flips, points, landings.
Look.SLANT = Font.new("rbxasset://fonts/families/TitilliumWeb.json", Enum.FontWeight.Bold, Enum.FontStyle.Italic)

-- Surfaces are neutral, so a rarity or a skin is the only colour on them.
Look.CARD = Color3.fromRGB(19, 25, 31)
Look.CARD_HOVER = Color3.fromRGB(34, 44, 53)
Look.STEEL = Color3.fromRGB(46, 59, 69) -- a button that isn't asking for attention
Look.INK = Color3.fromRGB(5, 9, 13) -- letters on a bright button
Look.SUB = Color3.fromRGB(158, 176, 188) -- secondary text
Look.ON = Color3.fromRGB(0, 92, 76) -- what's equipped

local WHITE = Color3.new(1, 1, 1)
local BLACK = Color3.new(0, 0, 0)
local SQUARE = UDim.new(0, 2)
local WEAVE_PITCH = 5 -- pixels from one thread to the next
local LINES = 3 -- fine lines in the lower half of chromed letters
local PAINT_LIGHT = 0.56 -- brightness (0..1) that dark letters need under them
local TAB_PAD = 0.13
local LEAN = 20 -- degrees that slanted bars lean

local function key(at: number, value: number): NumberSequenceKeypoint
	return NumberSequenceKeypoint.new(at, value)
end

local function grey(v: number): Color3
	return Color3.new(v, v, v)
end

-- One swept corner (bottom right), the rest nearly square. `sweep` is a share of the
-- shorter side.
function Look.corner(parent: Instance, sweep: number): UICorner
	local c = Instance.new("UICorner")
	c.CornerRadius = SQUARE
	c.BottomRightRadius = UDim.new(sweep, 0)
	c.Parent = parent
	return c
end

-- A hairline that catches the light at the top left and again, faintly, at the bottom right.
-- Colour and transparency can be changed as on any stroke.
function Look.edge(parent: Instance, color: Color3, transparency: number): UIStroke
	local s = Instance.new("UIStroke")
	s.Name = "Edge"
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.LineJoinMode = Enum.LineJoinMode.Miter
	s.Color = color
	s.Thickness = 1
	s.Transparency = transparency
	local g = Instance.new("UIGradient")
	g.Rotation = 50
	g.Transparency = NumberSequence.new({ key(0, 0), key(0.3, 0.55), key(0.6, 0.88), key(0.85, 0.7), key(1, 0.25) })
	g.Parent = s
	s.Parent = parent
	return s
end

-- Blurred shadows cost the most of all this to draw, so low graphics goes without them.
local SHADOW_TAG = "GuiShadow"
local function shadow(h: UIShadow, parent: Instance)
	h.Enabled = not Graphics.isLow()
	CollectionService:AddTag(h, SHADOW_TAG)
	h.Parent = parent
end
Graphics.bind(function(low)
	for _, h in CollectionService:GetTagged(SHADOW_TAG) do
		(h :: UIShadow).Enabled = not low
	end
end)

-- Light round something, in its colour. Starts dark; see Look.glow.
function Look.halo(parent: Instance, color: Color3, blur: number): UIShadow
	local h = Instance.new("UIShadow")
	h.Name = "Halo"
	h.Color = color
	h.BlurRadius = UDim.new(0, blur)
	h.Transparency = 1
	shadow(h, parent)
	return h
end

-- A drop shadow, to lift something off what's behind it.
function Look.drop(parent: Instance, blur: number, down: number)
	local h = Instance.new("UIShadow")
	h.Name = "Drop"
	h.Color = BLACK
	h.BlurRadius = UDim.new(0, blur)
	h.Offset = UDim2.fromOffset(0, down)
	h.Transparency = 0.35
	h.ZIndex = -2
	shadow(h, parent)
end

-- A layer that covers `parent` with the same corners and takes no input.
local function layer(parent: GuiObject, name: string, z: number): Frame
	local f = Instance.new("Frame")
	f.Name = name
	f.Size = UDim2.fromScale(1, 1)
	f.BackgroundColor3 = WHITE
	f.BorderSizePixel = 0
	f.ZIndex = z
	local corner = parent:FindFirstChildOfClass("UICorner")
	if corner then
		corner:Clone().Parent = f
	end
	f.Parent = parent
	return f
end

-- A fine diagonal weave, like carbon fibre. One frame: a repeating gradient draws it.
function Look.weave(parent: GuiObject, z: number, transparency: number)
	local f = layer(parent, "Weave", z)
	f.BackgroundTransparency = transparency
	local g = Instance.new("UIGradient")
	g.Rotation = 45
	g.TileMode = Enum.GradientTileMode.Repeat
	g.Transparency = NumberSequence.new({ key(0, 0), key(0.4, 0), key(0.45, 1), key(0.95, 1), key(1, 0) })
	g.Parent = f
	-- The threads keep their width in pixels, whatever the size of the surface.
	local function fit()
		local size = f.AbsoluteSize
		local length = (size.X + size.Y) * math.sqrt(0.5)
		if length > 0 then
			g.Scale = math.min(1, WEAVE_PITCH / length)
		end
	end
	f:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	fit()
end

-- Slanted bars, each fainter than the one before, like something that just shot past.
-- One frame; set its colour as you like.
function Look.streaks(parent: Instance, name: string, z: number): Frame
	local f = Instance.new("Frame")
	f.Name = name
	f.BorderSizePixel = 0
	f.ZIndex = z
	local count = 4 -- a gradient takes 20 keys at most
	local keys = { key(0, 1) }
	for i = 1, count do
		local from, to = 0.04 + 0.92 * (i - 1) / count, 0.04 + 0.92 * (i - 0.45) / count
		local faint = 1 - (1 - (i - 1) / count) ^ 1.5
		table.insert(keys, key(from - 0.004, 1))
		table.insert(keys, key(from, faint))
		table.insert(keys, key(to, faint))
		table.insert(keys, key(to + 0.004, 1))
	end
	table.insert(keys, key(1, 1))
	local g = Instance.new("UIGradient")
	g.Rotation = LEAN
	g.Transparency = NumberSequence.new(keys)
	g.Parent = f
	f.Parent = parent
	return f
end

-- `count` slanted ticks in the top right corner of a card: how rare a thing is, readable
-- without knowing the colours. Slanted by their gradients, not by turning them: Roblox
-- doesn't clip turned elements inside a scrolling list. `inset` is in pixels.
function Look.pips(card: GuiObject, count: number, color: Color3, z: number, inset: number): Frame
	local pips = Instance.new("Frame")
	pips.Name = "Pips"
	pips.Size = UDim2.fromScale(1, 1)
	pips.BackgroundTransparency = 1
	pips.ZIndex = z
	pips.Parent = card
	for i = 1, count do
		local f = Instance.new("Frame")
		f.Name = `Pip{i}`
		f.AnchorPoint = Vector2.new(1, 0)
		f.Position = UDim2.new(1, -inset - (i - 1) * 6, 0, inset)
		f.Size = UDim2.fromOffset(7, 9)
		f.BackgroundColor3 = color
		f.BorderSizePixel = 0
		f.ZIndex = z
		local g = Instance.new("UIGradient")
		g.Rotation = LEAN
		g.Transparency = NumberSequence.new({ key(0, 1), key(0.32, 1), key(0.34, 0), key(0.66, 0), key(0.68, 1), key(1, 1) })
		g.Parent = f
		f.Parent = pips
	end
	return pips
end

-- The finish of a card: dark at the top, lit from below in `color` like a car on show,
-- with a weave and a hairline edge. Returns the edge and the light.
function Look.card(card: GuiObject, color: Color3, sweep: number): (UIStroke, Frame)
	Look.corner(card, sweep)
	local g = Instance.new("UIGradient")
	g.Rotation = 90
	g.Color = ColorSequence.new(grey(0.5), WHITE)
	g.Parent = card
	Look.weave(card, card.ZIndex, 0.965)
	local light = layer(card, "Light", card.ZIndex)
	light.BackgroundColor3 = color
	light.BackgroundTransparency = 0.45
	local beam = Instance.new("UIGradient")
	beam.Type = Enum.GradientType.Elliptical
	beam.Offset = Vector2.new(0, 0.08)
	beam.Transparency = NumberSequence.new({ key(0, 0.35), key(0.45, 0.75), key(1, 1) })
	beam.Parent = light
	return Look.edge(card, color, 0.1), light
end

-- The finish of a button: a glossy face with a crisp break halfway down. It shades the
-- letters too, which is what gives them some body.
function Look.button(b: GuiObject, edgeColor: Color3): UIStroke
	Look.corner(b, 0.42)
	local g = Instance.new("UIGradient")
	g.Rotation = 90
	g.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, WHITE),
		ColorSequenceKeypoint.new(0.5, grey(0.9)),
		ColorSequenceKeypoint.new(0.51, grey(0.74)),
		ColorSequenceKeypoint.new(1, grey(0.6)),
	})
	g.Parent = b
	return Look.edge(b, edgeColor, 0)
end

-- `color`, lifted if it's too dark to put dark letters on (purple, blue and red skins).
function Look.bright(color: Color3): Color3
	local light = 0.3 * color.R + 0.59 * color.G + 0.11 * color.B
	return color:Lerp(WHITE, math.max(0, (PAINT_LIGHT - light) / (1 - light)))
end

-- Colour a button. `loud` is for what you can do right now: bright paint, dark letters
-- and a glow. Otherwise it's a dark tint of the same colour with light letters.
function Look.paint(b: TextButton, color: Color3, loud: boolean)
	local bg = if loud then Look.bright(color) else color:Lerp(BLACK, 0.72)
	b:SetAttribute("Bg", bg)
	b.BackgroundColor3 = bg
	b.TextColor3 = if loud then Look.INK else color:Lerp(WHITE, 0.88)
	b.FontFace = if loud then Look.LOUD else Look.NAME
	local halo = b:FindFirstChild("Halo") :: UIShadow?
	if loud or halo then
		local h = halo or Look.halo(b, color, 14)
		h.Color = color
		h.Transparency = if loud then 0.6 else 1
	end
end

-- Text in the letters used for names and numbers.
function Look.text(parent: Instance, name: string, value: string, size: UDim2, pos: UDim2, color: Color3?): TextLabel
	local l = Instance.new("TextLabel")
	l.Name = name
	l.BackgroundTransparency = 1
	l.Size, l.Position = Look.roomy(size, pos)
	l.FontFace = Look.NAME
	l.TextScaled = true
	l.TextColor3 = color or WHITE
	l.Text = value
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.ZIndex = 8
	l.Parent = parent
	return l
end

-- Small secondary text and sentences, in plain letters.
function Look.quiet(parent: Instance, name: string, value: string, size: UDim2, pos: UDim2, color: Color3): TextLabel
	local l = Look.text(parent, name, value, size, pos, color)
	l.FontFace = Look.BODY
	return l
end

-- RECOLOR, in a slanted flag in the top left corner of a card, painted in the recolor's own
-- two colours.
function Look.recolorTag(card: GuiObject, z: number): Frame
	local tag = Instance.new("Frame")
	tag.Name = "RecolorTag"
	tag.Size = UDim2.fromScale(0.42, 0.085)
	tag.BorderSizePixel = 0
	tag.BackgroundColor3 = WHITE
	tag.ZIndex = z
	local paint = Instance.new("UIGradient")
	paint.Name = "Paint"
	paint.Transparency = NumberSequence.new({ key(0, 0), key(0.8, 0), key(1, 1) })
	paint.Parent = tag
	tag.Parent = card
	local l = Look.text(tag, "Text", "RECOLOR", UDim2.fromScale(0.72, 0.8), UDim2.fromScale(0.08, 0.1), Look.INK)
	l.FontFace = Look.LOUD
	l.ZIndex = z + 1
	return tag
end

-- Give a tag the colours of the recolor it's on.
function Look.paintRecolorTag(tag: Frame, rims: Color3, accent: Color3)
	local paint = tag:FindFirstChild("Paint") :: UIGradient
	-- Lifted towards white, so the dark letters read on any paint.
	paint.Color = ColorSequence.new(rims:Lerp(WHITE, 0.3), accent:Lerp(WHITE, 0.3))
end

-- A finished button that moves. Recolour it with Look.paint, and the edge it returns by hand.
function Look.newButton(
	parent: Instance,
	name: string,
	label: string,
	size: UDim2,
	pos: UDim2,
	color: Color3,
	loud: boolean
): (TextButton, UIStroke)
	local b = Instance.new("TextButton")
	b.Name = name
	b.Size = size
	b.Position = pos
	b.AutoButtonColor = false
	b.FontFace = Look.NAME
	b.TextScaled = true
	b.Text = label
	b.ZIndex = 8
	local s = Look.button(b, color)
	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0.12, 0)
	pad.PaddingBottom = UDim.new(0.12, 0)
	pad.PaddingLeft = UDim.new(0.08, 0)
	pad.PaddingRight = UDim.new(0.08, 0)
	pad.Parent = b
	Look.paint(b, color, loud)
	b.Parent = parent
	b.MouseEnter:Connect(function()
		local bg = b:GetAttribute("Bg") :: Color3
		Motion.tween(b, Motion.QUICK, { BackgroundColor3 = bg:Lerp(WHITE, 0.18) })
	end)
	b.MouseLeave:Connect(function()
		Motion.tween(b, Motion.QUICK, { BackgroundColor3 = b:GetAttribute("Bg") :: Color3 })
	end)
	Motion.centre(b)
	Motion.button(b)
	return b, s
end

-- A tab: just words until it's open, then a block lit from the line under it. The light
-- is its own layer, because a gradient on the button would fade the words as well.
function Look.tab(b: TextButton)
	b.BackgroundTransparency = 1
	b.FontFace = Look.NAME
	b.TextScaled = true
	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(TAB_PAD, 0)
	pad.PaddingBottom = UDim.new(TAB_PAD, 0)
	pad.Parent = b
	local lit = layer(b, "Lit", 0)
	-- Out of the padding, and on down to the line under the tabs.
	lit.Size = UDim2.fromScale(1, 1.29 / (1 - 2 * TAB_PAD))
	lit.Position = UDim2.fromScale(0, -TAB_PAD / (1 - 2 * TAB_PAD))
	lit.Visible = false
	local g = Instance.new("UIGradient")
	g.Rotation = 90
	g.Transparency = NumberSequence.new(1, 0.62)
	g.Parent = lit
	Skin.bind(function(colors)
		lit.BackgroundColor3 = colors.outline
	end)
end

function Look.setTab(b: TextButton, open: boolean)
	b.TextColor3 = if open then WHITE else Look.SUB
	local lit = b:FindFirstChild("Lit")
	if lit then
		(lit :: Frame).Visible = open
	end
end

-- The line under the tabs and the bright mark that slides along it. Returns the mark.
function Look.tabLine(panel: Frame): Frame
	local rule = Instance.new("Frame")
	rule.Name = "Rule"
	rule.BorderSizePixel = 0
	rule.Size = UDim2.new(0.94, 0, 0, 1)
	rule.Position = UDim2.fromScale(0.03, 0.205)
	rule.ZIndex = 7
	rule.Parent = panel
	local fade = Instance.new("UIGradient")
	fade.Transparency = NumberSequence.new(0.35, 1)
	fade.Parent = rule
	local marker = Instance.new("Frame")
	marker.Name = "TabMarker"
	marker.BorderSizePixel = 0
	marker.ZIndex = 8
	marker.Parent = panel
	local halo = Look.halo(marker, WHITE, 12)
	halo.Transparency = 0.3
	Skin.bind(function(colors)
		rule.BackgroundColor3 = colors.outline
		marker.BackgroundColor3 = colors.outline:Lerp(WHITE, 0.35)
		halo.Color = colors.outline
	end)
	return marker
end

-- The top of a panel: a wash of the skin's colour from the top left and a burst of slanted
-- bars after the title. `titleEnd` is where the title stops, `height` how tall the top is.
function Look.header(panel: Frame, titleEnd: number, height: number)
	local wash = Instance.new("Frame")
	wash.Name = "Wash"
	wash.Size = UDim2.fromScale(1, height)
	wash.BorderSizePixel = 0
	wash.BackgroundTransparency = 0.72
	wash.ZIndex = 5
	local g = Instance.new("UIGradient")
	g.Rotation = 24
	g.Transparency = NumberSequence.new({ key(0, 0), key(0.45, 0.8), key(0.8, 1), key(1, 1) })
	g.Parent = wash
	wash.Parent = panel
	local streaks = Look.streaks(panel, "Streaks", 7)
	streaks.Position = UDim2.fromScale(titleEnd, 0.04)
	streaks.Size = UDim2.fromScale(0.1, 0.045)
	Skin.bind(function(colors)
		wash.BackgroundColor3 = colors.outline
		streaks.BackgroundColor3 = colors.outline
	end)
end

-- The colours of lit letters, top to bottom: white running into `tint`, or chrome with a
-- horizon through the middle and fine lines under it.
function Look.face(tint: Color3, chrome: boolean): ColorSequence
	if not chrome then
		return ColorSequence.new({
			ColorSequenceKeypoint.new(0, WHITE),
			ColorSequenceKeypoint.new(0.45, WHITE),
			ColorSequenceKeypoint.new(1, WHITE:Lerp(tint, 0.42)),
		})
	end
	local deep, pale = WHITE:Lerp(tint, 0.78), WHITE:Lerp(tint, 0.3)
	local keys = {
		ColorSequenceKeypoint.new(0, WHITE),
		ColorSequenceKeypoint.new(0.44, WHITE:Lerp(tint, 0.1)),
		ColorSequenceKeypoint.new(0.5, WHITE),
		ColorSequenceKeypoint.new(0.51, deep),
	}
	-- From the horizon down it brightens again, cut by the fine lines.
	for i = 1, LINES do
		local at = 0.51 + 0.27 * i / (LINES + 1)
		local here = deep:Lerp(pale, i / (LINES + 1))
		table.insert(keys, ColorSequenceKeypoint.new(at - 0.012, here))
		table.insert(keys, ColorSequenceKeypoint.new(at, here:Lerp(BLACK, 0.4)))
		table.insert(keys, ColorSequenceKeypoint.new(at + 0.012, here))
	end
	table.insert(keys, ColorSequenceKeypoint.new(1, pale))
	return ColorSequence.new(keys)
end

-- Labels are laid out by their box, and these faces sit in taller lines than the old one.
-- Grow a box round its middle so the letters come out as big as intended.
function Look.roomy(size: UDim2, pos: UDim2, anchorY: number?): (UDim2, UDim2)
	local grow = 0.24
	local up = grow * (0.5 - (anchorY or 0))
	return size + UDim2.new(0, 0, size.Y.Scale * grow, size.Y.Offset * grow),
		pos - UDim2.new(0, 0, size.Y.Scale * up, size.Y.Offset * up)
end

return Look
