--!strict
-- The GUI is glass. Press a breakable button and cracks spread from your finger; let go and
-- it flashes and bursts into see-through 3D pieces, letters and all: splinters by your
-- finger, plates further out, each with a bright bevel and a glint as it turns through the
-- light. Slide off instead and the cracks heal. Every button also gives a small ring and a few sparks where you hit it.
-- All of it is decoration on its own layer above the HUD: nothing waits for it, it takes
-- no input, and it does no work while nothing is flying. Pieces are pooled.
-- With Roblox's Reduced Motion setting on, none of it plays.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TextService = game:GetService("TextService")

local Shatter = require(ReplicatedStorage.Shared.Shatter)
local Sparks = require(ReplicatedStorage.Shared.Sparks)
local Sfx = require("./Sfx")
local Skin = require("./Skin")
local Theme = require("./Theme")

local GlassFx = {}

local SPARKS = 96
local RINGS = 6
local MAX_LETTERS = 24
local FOV = 40
local WORLD = 100 -- height of the screen in studs, at the depth of the GUI
local DEPTH = WORLD / 2 / math.tan(math.rad(FOV / 2))
local THICK = 0.06 -- studs; thin, so the joins inside a see-through piece don't show
local BEVEL = 0.2 -- studs; the bright line along the lit sides of a piece
local BEVELS = 3 -- lit sides drawn per piece
local LIT = Vector2.new(-0.45, 0.89) -- light falls from up and to the left
local GLASS = 0.42 -- how see-through a piece is
local GLEAM = Color3.fromRGB(235, 255, 255)
local LETTER_TIME = 0.45 -- seconds until the letters are gone
local FLASH_TIME = 0.11 -- seconds the button's shape glows as it breaks
local HEAL = 0.12 -- seconds for cracks to fade
local MAX_STEP = 1 / 30 -- loading a level can stall a frame; don't let that skip the break
local FAR_AWAY = CFrame.new(0, 0, 10000)

type Placed = { part: BasePart, offset: CFrame }
type Piece = { glass: { Placed }, bevels: { Placed }, glint: number, alpha: number }
type Side = { from: Vector3, to: Vector3, lit: number }
type Letter = {
	label: TextLabel,
	x: number,
	y: number,
	vx: number,
	vy: number,
	spin: number,
}
type Ring = { frame: Frame, stroke: UIStroke, age: number, size: number }
type Press = {
	button: GuiButton,
	broken: Shatter.Break,
	width: number, -- the button's width when pressed; it squashes after that
	at: Vector2, -- the button's place when pressed; if it moves (scrolling), heal
	age: number,
	healing: number?, -- seconds since let go
}

local root: Frame? = nil
local viewport: ViewportFrame? = nil
local wedges: { BasePart } = {} -- shared out between the pieces of each break
local bevels: { BasePart } = {}
local pieces: { Piece } = {}
local glassColor = Color3.new()
local bevelColor = Color3.new()
local flashFrame: Frame? = nil
local flashCorner: UICorner? = nil
local flashSize = Vector2.zero
local flashAge = math.huge
local crackHolder: Frame? = nil
local crackLines: { Frame } = {}
local sparkFrames: { Frame } = {}
local pool = Sparks.new(SPARKS)
local rings: { Ring } = {}
local letters: { Letter } = {}
local press: Press? = nil
local flying: Shatter.Break? = nil
local flyingFrom = Vector2.zero -- centre of the broken button on screen
local flyingAge = 0
local connection: RBXScriptConnection? = nil
local seed = 0

local function newPart(parent: Instance, class: string, name: string): BasePart
	local p = Instance.new(class) :: BasePart
	p.Name = name
	p.Anchored = true
	p.CastShadow = false
	p.Material = Enum.Material.Neon -- flat colour: the glints are worked out here
	p.CFrame = FAR_AWAY
	p.Parent = parent
	return p
end

function GlassFx.start()
	if root then
		return
	end
	local gui = Instance.new("ScreenGui")
	gui.Name = "GlassFx"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 5 -- over the HUD
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	local holder = Instance.new("Frame")
	holder.Name = "Root"
	holder.Size = UDim2.fromScale(1, 1)
	holder.BackgroundTransparency = 1
	holder.Active = false
	holder.Parent = gui

	local view = Instance.new("ViewportFrame")
	view.Name = "Pieces"
	view.Size = UDim2.fromScale(1, 1)
	view.BackgroundTransparency = 1
	view.Visible = false
	view.ZIndex = 2
	view.Parent = holder
	local camera = Instance.new("Camera")
	camera.FieldOfView = FOV
	camera.CFrame = CFrame.new(0, 0, DEPTH)
	camera.Parent = view
	view.CurrentCamera = camera
	for i = 1, 2 * Shatter.TRIANGLES do
		wedges[i] = newPart(view, "WedgePart", "Glass")
	end
	for i = 1, BEVELS * Shatter.SHARDS do
		bevels[i] = newPart(view, "Part", "Bevel")
	end

	local flash = Instance.new("Frame")
	flash.Name = "Flash"
	flash.AnchorPoint = Vector2.new(0.5, 0.5)
	flash.BorderSizePixel = 0
	flash.Visible = false
	flash.ZIndex = 1
	flash.Parent = holder
	local rounding = Instance.new("UICorner")
	rounding.Parent = flash
	flashFrame = flash
	flashCorner = rounding

	local cracks = Instance.new("Frame")
	cracks.Name = "Cracks"
	cracks.AnchorPoint = Vector2.new(0.5, 0.5)
	cracks.BackgroundTransparency = 1
	cracks.Visible = false
	cracks.ZIndex = 1
	cracks.Parent = holder
	for i = 1, Shatter.CRACKS do
		local line = Instance.new("Frame")
		line.Name = "Crack"
		line.AnchorPoint = Vector2.new(0.5, 0.5)
		line.BackgroundColor3 = GLEAM
		line.BorderSizePixel = 0
		line.Parent = cracks
		crackLines[i] = line
	end

	for i = 1, SPARKS do
		local f = Instance.new("Frame")
		f.Name = "Spark"
		f.AnchorPoint = Vector2.new(0.5, 0.5)
		f.BorderSizePixel = 0
		f.Visible = false
		f.ZIndex = 3
		f.Parent = holder
		sparkFrames[i] = f
	end
	for i = 1, RINGS do
		local f = Instance.new("Frame")
		f.Name = "Ring"
		f.AnchorPoint = Vector2.new(0.5, 0.5)
		f.BackgroundTransparency = 1
		f.Visible = false
		f.ZIndex = 3
		f.Parent = holder
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0.5, 0)
		corner.Parent = f
		local stroke = Instance.new("UIStroke")
		stroke.Parent = f
		rings[i] = { frame = f, stroke = stroke, age = math.huge, size = 0 }
	end

	Skin.bind(function(colors)
		for _, ring in rings do
			ring.stroke.Color = colors.outline
		end
		flash.BackgroundColor3 = colors.outline:Lerp(GLEAM, 0.35)
	end)

	root = holder
	viewport = view
	crackHolder = cracks
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
end

-- Pieces ---------------------------------------------------------------------------

-- Add the two right-angled wedges that make up the triangle a, b, c. Returns how many
-- wedges are in use.
local function addTriangle(piece: Piece, used: number, a: Vector3, b: Vector3, c: Vector3): number
	local ab, ac, bc = b - a, c - a, c - b
	if ab:Cross(ac).Magnitude < 1e-3 then
		return used -- a sliver with no direction to face
	end
	local abd, acd, bcd = ab:Dot(ab), ac:Dot(ac), bc:Dot(bc)
	-- Put the longest side at the bottom (b to c).
	if abd > acd and abd > bcd then
		c, a = a, c
	elseif acd > bcd and acd > abd then
		a, b = b, a
	end
	ab, ac, bc = b - a, c - a, c - b
	local right = ac:Cross(ab).Unit
	local up = bc:Cross(right).Unit
	local back = bc.Unit
	local height = math.abs(ab:Dot(up))
	local one, two = wedges[used + 1], wedges[used + 2]
	one.Size = Vector3.new(THICK, height, math.abs(ab:Dot(back)))
	two.Size = Vector3.new(THICK, height, math.abs(ac:Dot(back)))
	table.insert(piece.glass, { part = one, offset = CFrame.fromMatrix((a + b) / 2, right, up, back) })
	table.insert(piece.glass, { part = two, offset = CFrame.fromMatrix((a + c) / 2, -right, up, -back) })
	return used + 2
end

-- A bright line just inside each side of the piece that faces the light, brightest first.
local function addBevels(piece: Piece, used: number, corners: { Vector3 }): number
	local sides: { Side } = {}
	for i, a in corners do
		local b = corners[i % #corners + 1]
		local d = b - a
		if d.Magnitude > BEVEL then
			-- Corners run clockwise as seen, so this points outwards.
			local lit = (-d.Y * LIT.X + d.X * LIT.Y) / d.Magnitude
			if lit > 0.1 then
				table.insert(sides, { from = a, to = b, lit = lit })
			end
		end
	end
	table.sort(sides, function(p: Side, q: Side): boolean
		return p.lit > q.lit
	end)
	for i = 1, math.min(#sides, BEVELS) do
		local side = sides[i]
		local d = side.to - side.from
		local width = BEVEL * (0.5 + 0.7 * side.lit)
		local part = bevels[used + 1]
		used += 1
		part.Size = Vector3.new(d.Magnitude, width, THICK)
		table.insert(piece.bevels, {
			part = part,
			offset = CFrame.new((side.from + side.to) / 2)
				* CFrame.Angles(0, 0, math.atan2(d.Y, d.X))
				* CFrame.new(0, -width / 2, THICK),
		})
	end
	return used
end

-- Share the parts out between the pieces of a fresh break.
local function buildPieces(broken: Shatter.Break, studs: number)
	table.clear(pieces)
	local usedWedges, usedBevels = 0, 0
	for i, s in broken.shards do
		local piece: Piece = { glass = {}, bevels = {}, glint = -1, alpha = -1 }
		local corners: { Vector3 } = {}
		for k, c in s.points do
			corners[k] = Vector3.new(c.x * studs, -c.y * studs, 0)
		end
		for k = 2, #corners - 1 do
			usedWedges = addTriangle(piece, usedWedges, corners[1], corners[k], corners[k + 1])
		end
		usedBevels = addBevels(piece, usedBevels, corners)
		pieces[i] = piece
	end
	for i = usedWedges + 1, #wedges do
		wedges[i].CFrame = FAR_AWAY
	end
	for i = usedBevels + 1, #bevels do
		bevels[i].CFrame = FAR_AWAY
	end
end

-- Colour a piece for how it catches the light and how far it has faded.
local function shade(piece: Piece, glint: number, alpha: number)
	if math.abs(glint - piece.glint) < 0.015 and math.abs(alpha - piece.alpha) < 0.015 then
		return
	end
	piece.glint, piece.alpha = glint, alpha
	-- Through the skin's neon colour to white, so a half-lit piece never looks grey.
	local glass = glassColor:Lerp(bevelColor, math.min(1, 1.6 * glint)):Lerp(GLEAM, glint * glint)
	local seeGlass = 1 - (1 - GLASS * (1 - glint)) * alpha
	for _, g in piece.glass do
		g.part.Color = glass
		g.part.Transparency = seeGlass
	end
	local bevel = bevelColor:Lerp(GLEAM, 0.3 + 0.7 * glint)
	for _, b in piece.bevels do
		b.part.Color = bevel
		b.part.Transparency = 1 - alpha
	end
end

local function placePieces(height: number, width: number)
	local broken = flying
	if not broken then
		return
	end
	local studs = WORLD / height
	for i, s in broken.shards do
		local piece = pieces[i]
		local alpha = Shatter.alpha(s, flyingAge)
		if alpha <= 0 and piece.alpha == 0 then
			continue
		end
		local x, y, z, rx, ry, rz = Shatter.pose(s, flyingAge)
		local cf = CFrame.new(
			(flyingFrom.X + s.x - width / 2) * studs + x * WORLD,
			-(flyingFrom.Y + s.y - height / 2) * studs - y * WORLD,
			z * WORLD
		) * CFrame.Angles(rx, ry, rz)
		for _, g in piece.glass do
			g.part.CFrame = cf * g.offset
		end
		for _, b in piece.bevels do
			b.part.CFrame = cf * b.offset
		end
		local face = cf.ZVector
		shade(piece, Shatter.glint(face.X, face.Y, face.Z), alpha)
	end
end

-- The words on the button come loose one letter at a time.
local function throwLetters(source: TextLabel, impact: Vector2, height: number)
	local holder = root
	local text = source.Text
	if not holder or text == "" or source.TextTransparency >= 1 then
		return
	end
	local unbounded = Vector2.new(1e5, 1e5)
	-- Font weights with no Enum.Font can't be measured. Widths are only used as shares of the
	-- real TextBounds, so a close font will do.
	local measure = if source.Font == Enum.Font.Unknown then Enum.Font.Sarpanch else source.Font
	local full = TextService:GetTextSize(text, 100, measure, unbounded).X
	if full <= 0 then
		return
	end
	local width = source.TextBounds.X
	local size = 100 * width / full
	local origin = source.AbsolutePosition - holder.AbsolutePosition
	local left = origin.X
	if source.TextXAlignment == Enum.TextXAlignment.Center then
		left += (source.AbsoluteSize.X - width) / 2
	end
	local y = origin.Y + source.AbsoluteSize.Y / 2
	for i, first in utf8.codes(text) do
		local char = utf8.char(first)
		if char == " " or #letters >= MAX_LETTERS then
			continue
		end
		-- Measured up to the letter, so kerning can't pile up.
		local before = TextService:GetTextSize(string.sub(text, 1, i - 1), 100, measure, unbounded).X
		local own = TextService:GetTextSize(char, 100, measure, unbounded).X
		local l = Instance.new("TextLabel")
		l.Name = "Letter"
		l.AnchorPoint = Vector2.new(0.5, 0.5)
		l.BackgroundTransparency = 1
		l.FontFace = source.FontFace
		l.Text = char
		l.TextSize = size
		l.TextColor3 = source.TextColor3
		l.Size = UDim2.fromOffset(size * 1.3, size * 1.3)
		l.ZIndex = 4
		local x = left + (before + own / 2) * width / full
		l.Position = UDim2.fromOffset(x, y)
		l.Parent = holder
		local away = (Vector2.new(x, y) - impact) / height
		local side = if i % 2 == 0 then 1 else -1
		table.insert(letters, {
			label = l,
			x = x,
			y = y,
			vx = (away.X * 5 + 0.15 * side) * height,
			vy = (away.Y * 5 - 0.9 - 0.2 * (i % 3)) * height,
			spin = side * (110 + 60 * (i % 3)),
		})
	end
end

-- Every frame while something is moving ----------------------------------------------

local function clearLetters()
	for _, l in letters do
		l.label:Destroy()
	end
	table.clear(letters)
end

local function stepCracks(dt: number): boolean
	local p, holder, cracks = press, root, crackHolder
	if not p or not holder or not cracks then
		return false
	end
	p.age += dt
	local b = p.button
	if (b.AbsolutePosition + b.AbsoluteSize / 2 - p.at).Magnitude > 8 and p.healing == nil then
		p.healing = 0
	end
	local healing = p.healing
	if healing then
		healing += dt
		p.healing = healing
		if healing >= HEAL then
			press = nil
			cracks.Visible = false
			return false
		end
	end
	local centre = b.AbsolutePosition + b.AbsoluteSize / 2 - holder.AbsolutePosition
	cracks.Position = UDim2.fromOffset(centre.X, centre.Y)
	cracks.Visible = true
	local fade = if healing then healing / HEAL else 0
	local squash = b.AbsoluteSize.X / p.width
	for i, line in crackLines do
		local c = p.broken.cracks[i]
		if not c then
			line.Visible = false
			continue
		end
		local grown = Shatter.grown(c, p.age)
		local dx, dy = (c.to.x - c.from.x) * grown * squash, (c.to.y - c.from.y) * grown * squash
		line.Visible = grown > 0
		line.Position = UDim2.new(0.5, c.from.x * squash + dx / 2, 0.5, c.from.y * squash + dy / 2)
		-- Heavy where you hit it, hairlines at the far end.
		line.Size = UDim2.fromOffset(math.sqrt(dx * dx + dy * dy), if c.weight > 0.55 then 2 else 1)
		line.Rotation = math.deg(math.atan2(dy, dx))
		line.BackgroundTransparency = 1 - (0.4 + 0.6 * c.weight) * (1 - fade)
	end
	return true
end

local function stepPieces(dt: number, size: Vector2): boolean
	local view = viewport
	if not flying or not view then
		return false
	end
	flyingAge += dt
	if flyingAge >= Shatter.DURATION then
		flying = nil
		view.Visible = false
		clearLetters()
		return false
	end
	placePieces(size.Y, size.X)
	-- The letters move like the pieces do, and are gone sooner so the next title is clear.
	local keep = math.exp(-4.5 * dt)
	local left = math.min(flyingAge / LETTER_TIME, 1)
	for _, l in letters do
		l.vx *= keep
		l.vy = l.vy * keep + 2.2 * size.Y * dt
		l.x += l.vx * dt
		l.y += l.vy * dt
		l.label.Position = UDim2.fromOffset(l.x, l.y)
		l.label.Rotation += l.spin * dt
		l.label.TextTransparency = left * left
	end
	return true
end

-- The button's own shape, lit up and swelling a little as it lets go.
local function stepFlash(dt: number): boolean
	local f = flashFrame
	if not f or flashAge >= FLASH_TIME then
		return false
	end
	flashAge += dt
	local p = math.min(flashAge / FLASH_TIME, 1)
	local grow = 1 + 0.07 * (1 - (1 - p) ^ 3)
	f.Size = UDim2.fromOffset(flashSize.X * grow, flashSize.Y * grow)
	f.BackgroundTransparency = 0.1 + 0.9 * (1 - (1 - p) ^ 2)
	f.Visible = p < 1
	return p < 1
end

local function stepSparks(dt: number, height: number): boolean
	Sparks.step(pool, dt)
	local live = false
	for i, s in pool.slots do
		local f = sparkFrames[i]
		f.Visible = s.alive
		if s.alive then
			live = true
			local len, angle, transparency, width, heat = Sparks.look(s)
			-- Sparks count y upwards, the screen counts it down.
			f.Position = UDim2.fromOffset(s.x, height - s.y)
			f.Size = UDim2.fromOffset(len, math.max(1, width))
			f.Rotation = -math.deg(angle)
			f.BackgroundTransparency = transparency
			f.BackgroundColor3 = if s.tint == "white"
				then Theme.text
				else Skin.colors().outline:Lerp(Theme.text, heat)
		end
	end
	return live
end

local RING_TIME = 0.32

local function stepRings(dt: number): boolean
	local live = false
	for _, r in rings do
		if r.age < RING_TIME then
			r.age += dt
			local p = math.min(r.age / RING_TIME, 1)
			local out = 1 - (1 - p) ^ 3
			r.frame.Visible = p < 1
			r.frame.Size = UDim2.fromOffset(r.size * out, r.size * out)
			r.stroke.Thickness = 0.75 + 2.25 * (1 - p) ^ 2
			r.stroke.Transparency = 0.2 + 0.8 * p
			live = live or p < 1
		end
	end
	return live
end

local function step(dt: number)
	local holder = root
	if not holder then
		return
	end
	dt = math.min(dt, MAX_STEP)
	local size = holder.AbsoluteSize
	local a = stepCracks(dt)
	local b = stepPieces(dt, size)
	local c = stepSparks(dt, size.Y)
	local d = stepRings(dt)
	local e = stepFlash(dt)
	if not (a or b or c or d or e) and connection then
		connection:Disconnect()
		connection = nil
	end
end

local function wake()
	if not connection then
		connection = RunService.RenderStepped:Connect(step)
	end
end

-- Effects ----------------------------------------------------------------------------

local function ready(): boolean
	return root ~= nil and not GuiService.ReducedMotionEnabled
end

-- Where an input hit a button, from its centre. The middle for keyboard and gamepad.
local function hitPoint(b: GuiObject, input: InputObject?): Vector2
	local centre = b.AbsolutePosition + b.AbsoluteSize / 2
	if input then
		local kind = input.UserInputType
		if kind == Enum.UserInputType.MouseButton1 or kind == Enum.UserInputType.Touch then
			local d = Vector2.new(input.Position.X, input.Position.Y) - centre
			if math.abs(d.X) <= b.AbsoluteSize.X / 2 and math.abs(d.Y) <= b.AbsoluteSize.Y / 2 then
				return d
			end
		end
	end
	return Vector2.zero
end

-- Throw sparks from `at` (pixels on this layer).
local function sparksAt(at: Vector2, count: number, height: number, power: number)
	local y = height - at.Y
	for i, tint in { "cyan", "white" } do
		Sparks.burst(pool, at.X, y, {
			count = math.ceil(count * (if i == 1 then 0.65 else 0.35)),
			tint = tint,
			speed = height * power,
			spread = math.pi,
			life = 0.3,
			gravity = height * 0.9,
			drag = 4,
			width = 2,
			stretch = 0.035,
			minLength = 3,
			transparency = 0,
		})
	end
end

local function ringAt(at: Vector2, size: number)
	local oldest = rings[1]
	for _, r in rings do
		if r.age > oldest.age then
			oldest = r
		end
	end
	oldest.age = 0
	oldest.size = size
	oldest.frame.Position = UDim2.fromOffset(at.X, at.Y)
end

-- A small ring and a few sparks where a button was hit.
function GlassFx.tap(b: GuiObject, input: InputObject?)
	local holder = root
	if not holder or not ready() then
		return
	end
	local at = b.AbsolutePosition + b.AbsoluteSize / 2 + hitPoint(b, input) - holder.AbsolutePosition
	local height = holder.AbsoluteSize.Y
	ringAt(at, height * 0.09)
	sparksAt(at, 8, height, 0.28)
	wake()
end

-- A bigger burst from the middle of `obj`, for good news.
function GlassFx.celebrate(obj: GuiObject)
	local holder = root
	if not holder or not ready() then
		return
	end
	local at = obj.AbsolutePosition + obj.AbsoluteSize / 2 - holder.AbsolutePosition
	local height = holder.AbsoluteSize.Y
	ringAt(at, height * 0.7)
	sparksAt(at, 44, height, 0.95)
	wake()
end

-- Make `b` crack while it is held down. Call GlassFx.shatter when it is used.
function GlassFx.breakable(b: GuiButton)
	local function heal()
		local p = press
		if p and p.button == b and p.healing == nil then
			p.healing = 0
		end
	end
	b.InputBegan:Connect(function(input: InputObject)
		local kind = input.UserInputType
		if kind ~= Enum.UserInputType.MouseButton1 and kind ~= Enum.UserInputType.Touch then
			return
		end
		if not ready() then
			return
		end
		seed += 1
		local size = b.AbsoluteSize
		local hit = hitPoint(b, input)
		press = {
			button = b,
			broken = Shatter.new(seed, size.X, size.Y, hit.X, hit.Y),
			width = size.X,
			at = b.AbsolutePosition + size / 2,
			age = 0,
		}
		wake()
	end)
	b.InputEnded:Connect(function(input: InputObject)
		local kind = input.UserInputType
		if kind == Enum.UserInputType.MouseButton1 or kind == Enum.UserInputType.Touch then
			heal()
		end
	end)
	b.MouseLeave:Connect(heal)
end

-- Burst `b` into pieces and hide it. It comes back by itself once they are gone, so the
-- screen it is on should be on its way out. Returns the impact as a share of the screen,
-- or nil if effects are off.
function GlassFx.shatter(b: GuiButton, input: InputObject?): Vector2?
	local holder, view = root, viewport
	if not holder or not view or not ready() then
		return nil
	end
	local size = b.AbsoluteSize
	local screen = holder.AbsoluteSize
	if size.X <= 0 or size.Y <= 0 or screen.Y <= 0 then
		return nil
	end
	local p = press
	local broken: Shatter.Break
	if p and p.button == b then
		broken = p.broken -- along the cracks already showing
	else
		seed += 1
		local hit = hitPoint(b, input)
		broken = Shatter.new(seed, size.X, size.Y, hit.X, hit.Y)
	end
	press = nil
	if crackHolder then
		crackHolder.Visible = false
	end

	local studs = WORLD / screen.Y
	local outline = Skin.colors().outline
	glassColor = b.BackgroundColor3:Lerp(outline, 0.4)
	bevelColor = outline
	buildPieces(broken, studs)
	local centre = b.AbsolutePosition + size / 2 - holder.AbsolutePosition
	local impact = centre + Vector2.new(broken.impact.x, broken.impact.y)
	flying = broken
	flyingFrom = centre
	flyingAge = 0
	view.Visible = true
	placePieces(screen.Y, screen.X)

	local flash, rounding = flashFrame, flashCorner
	if flash and rounding then
		local corner = b:FindFirstChildOfClass("UICorner")
		rounding.CornerRadius = if corner then (corner :: UICorner).CornerRadius else UDim.new(0, 0)
		flash.Position = UDim2.fromOffset(centre.X, centre.Y)
		flashSize = size
		flashAge = 0
		stepFlash(0)
	end

	clearLetters()
	if b:IsA("TextButton") then
		throwLetters((b :: any) :: TextLabel, impact, screen.Y)
	end
	local label = b:FindFirstChild("Label", true)
	if label and label:IsA("TextLabel") then
		throwLetters(label :: TextLabel, impact, screen.Y)
	end
	ringAt(impact, screen.Y * 0.5)
	Sfx.play("land3", 1.1, 0.8)
	Sfx.play("chime", 1.8, 0.5)
	sparksAt(impact, 22, screen.Y, 0.9)
	-- Glass dust off every piece, thrown the way that piece goes.
	for i, s in broken.shards do
		Sparks.burst(pool, centre.X + s.x, screen.Y - (centre.Y + s.y), {
			count = 2,
			tint = if i % 3 == 0 then "cyan" else "white",
			speed = 0.45 * screen.Y,
			angle = math.atan2(-s.vy, s.vx),
			spread = 0.7,
			life = 0.5,
			gravity = 1.1 * screen.Y,
			drag = 4,
			width = 2,
			stretch = 0.012,
			minLength = 2,
			transparency = 0.1,
		})
	end
	wake()

	b.Visible = false
	task.delay(Shatter.DURATION, function()
		b.Visible = true
	end)
	return Vector2.new(impact.X / screen.X, impact.Y / screen.Y)
end

return GlassFx
