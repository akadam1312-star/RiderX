--!strict
-- The tutorial's teaching aids, drawn in the world behind the track: boards with a moving
-- picture and a few words (they ride along above the bike, see Types.LessonDef), lit
-- stretches of track that say "now", and life-size drawings of the bike in the air.
-- Visuals only. client/LevelView builds and updates them with the level.

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Device = require("./Device")
local Graphics = require("./Graphics")
local LessonArt = require(ReplicatedStorage.Shared.LessonArt)
local Look = require("./Look")
local PhaseBar = require("./PhaseBar")
local Skin = require("./Skin")
local Theme = require("./Theme")
local Track = require(ReplicatedStorage.Shared.Track)
local Types = require(ReplicatedStorage.Shared.Types)
local World = require("./World")
local WorldSkins = require(ReplicatedStorage.Shared.WorldSkins)

export type Board = {
	def: Types.LessonDef,
	part: BasePart,
	picture: Frame,
	sheet: LessonArt.Sheet,
	cells: { PhaseBar.Cell },
	labels: { TextLabel },
	paintAt: number, -- os.clock() from when the picture may be drawn again
}

local LessonView = {}

local PIXELS = 19 -- of the board's sheet, per stud
local TITLE, LINE, PAD = 100, 80, 8 -- pixels: the words above and below the picture
local WIDTH = LessonArt.W + 2 * PAD
local HEIGHT = TITLE + LessonArt.H + LINE + 2 * PAD -- with a line; without one it's LINE less
local Z = -14 -- behind the ride, well in front of the scenery
local OVER = -6 -- where the board hangs from the middle of the view
local UP = 19.2
local BIKE = -16 -- the bike's place from the middle of the view (CameraController)
local VIEW = 80 -- the camera's usual distance (CameraController)
local SEEN = 110 -- studs from the middle of the view that a board can be seen at
local LOW_EVERY = 1 / 15 -- with low graphics, seconds from one drawing of a picture to the next
local HALF_PI = math.pi / 2

-- Words that change with what the player plays with, for as long as they're there.
local following: { [TextLabel]: () -> () } = {}
Device.bind(function()
	for _, draw in following do
		draw()
	end
end)

local function follow(l: TextLabel, draw: () -> ())
	following[l] = draw
	l.Destroying:Connect(function()
		following[l] = nil
	end)
	draw()
end

local function part(name: string, size: Vector3, cframe: CFrame, color: Color3, transparency: number, parent: Instance): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = Enum.Material.Neon
	p.Color = color
	p.Transparency = transparency
	p.Size = size
	p.CFrame = cframe
	p.Parent = parent
	return p
end

local function label(parent: Instance, font: Font): TextLabel
	local l = Instance.new("TextLabel")
	l.AnchorPoint = Vector2.new(0.5, 0.5)
	l.BackgroundTransparency = 1
	l.FontFace = font
	l.TextColor3 = Theme.text
	l.TextScaled = true
	l.Parent = parent
	return l
end

-- A sheet to draw on, on the side of `p` that faces the camera.
local function surface(p: BasePart, w: number, h: number): SurfaceGui
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Back
	gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	gui.CanvasSize = Vector2.new(w, h)
	gui.LightInfluence = 0
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Active = false -- never takes a click meant for the ride
	gui.Parent = p
	return gui
end

function LessonView.board(def: Types.LessonDef, parent: Instance): Board
	local line = def.text
	local height = if line then HEIGHT else HEIGHT - LINE
	local at = CFrame.new(def.x0 + OVER - BIKE, 0, Z)
	local p = part("Lesson", Vector3.new(WIDTH / PIXELS, height / PIXELS, 0.1), at, World.colors.skyTop, 1, parent)
	p.Material = Enum.Material.SmoothPlastic
	local card = Instance.new("Frame")
	card.Name = "Card"
	card.Size = UDim2.fromScale(1, 1)
	card.BackgroundColor3 = World.colors.skyTop:Lerp(Color3.new(0, 0, 0), 0.5)
	card.BackgroundTransparency = 0.22
	card.BorderSizePixel = 0
	Look.corner(card, 0.14)
	Look.edge(card, World.colors.giver, 0.2).Thickness = 4 -- of the sheet's pixels, so a hairline on screen
	card.Parent = surface(p, WIDTH, height)

	local title = label(card, Look.TITLE)
	title.Name = "Title"
	title.Position = UDim2.fromOffset(WIDTH / 2, PAD + TITLE / 2)
	title.Size = UDim2.fromOffset(WIDTH - 60, TITLE - 14)
	title.Text = WorldSkins.hint(Skin.id(), def.title)
	if line then
		local text = label(card, Look.BODY)
		text.Name = "Line"
		text.Position = UDim2.fromOffset(WIDTH / 2, height - PAD - LINE / 2)
		text.Size = UDim2.fromOffset(WIDTH - 60, LINE - 8)
		follow(text, function()
			text.Text = WorldSkins.hint(Skin.id(), Device.words(line, def.touchText))
		end)
	end

	local picture = Instance.new("Frame")
	picture.Name = "Picture"
	picture.BackgroundTransparency = 1
	picture.Position = UDim2.fromOffset(PAD, PAD + TITLE)
	picture.Size = UDim2.fromOffset(LessonArt.W, LessonArt.H)
	picture.Parent = card
	return { def = def, part = p, picture = picture, sheet = LessonArt.sheet(false), cells = {}, labels = {}, paintAt = 0 }
end

-- Move the board along with the view and draw its picture, if it can be seen.
function LessonView.update(b: Board, cameraX: number, cameraY: number, t: number)
	local bikeX = math.clamp(cameraX + BIKE, b.def.x0, b.def.x1)
	local x = bikeX - BIKE + OVER
	-- When the view pulls back for a big jump the board goes up with it, clear of the bike.
	local far = (workspace.CurrentCamera.CFrame.Position.Z - Z) / (VIEW - Z)
	b.part.CFrame = CFrame.new(x, cameraY + UP * far + (HEIGHT / PIXELS - b.part.Size.Y) / 2, Z) -- all hang from the same height
	if math.abs(x - cameraX) > SEEN then
		return
	end
	local now = os.clock()
	if now < b.paintAt then
		return
	end
	b.paintAt = if Graphics.isLow() then now + LOW_EVERY else 0
	b.sheet.touch, b.sheet.pad = Device.isTouch(), Device.padKeys()
	LessonArt.paint(b.sheet, b.def.picture, Skin.id(), t, GuiService.ReducedMotionEnabled)
	PhaseBar.show(b.picture, b.sheet.canvas, b.cells)
	for i, w in b.sheet.words do
		local l = b.labels[i]
		if not l then
			l = label(b.picture, Look.LOUD)
			l.ZIndex = 2 -- over the shapes
			b.labels[i] = l
		end
		l.Visible = true
		l.Text = w.text
		l.Position = UDim2.fromOffset(w.x, w.y)
		l.Size = UDim2.fromOffset(260, w.size)
		l.TextColor3 = Color3.fromRGB(w.color[1], w.color[2], w.color[3])
		l.TextTransparency = 1 - w.alpha
	end
	for i = #b.sheet.words + 1, #b.labels do
		b.labels[i].Visible = false
	end
end

-- A word standing in the world, `tall` studs high.
local function sign(text: string, x: number, y: number, tall: number, color: Color3, parent: Instance): TextLabel
	local wide = tall * 6
	local p = part("LessonWord", Vector3.new(wide, tall, 0.1), CFrame.new(x, y, -3), color, 1, parent)
	local l = label(surface(p, wide * PIXELS, tall * PIXELS), Look.TITLE)
	l.Position = UDim2.fromScale(0.5, 0.5)
	l.Size = UDim2.fromScale(1, 1)
	l.TextColor3 = color
	l.Text = text
	return l
end

-- A lit stretch of track: a glowing strip on the ground, arrows along it, and the key to press.
local ARROWS = 14 -- studs from one arrow to the next
function LessonView.cue(level: Track.CompiledLevel, c: Types.CueDef, parent: Instance)
	local color = World.colors.giver
	local function height(x: number): number
		return Track.heightAt(level, x) or 0
	end
	local x = c.x0
	while x < c.x1 do
		local to = math.min(x + 5, c.x1)
		local y0, y1 = height(x), height(to)
		local dx, dy = to - x, y1 - y0
		part(
			"LessonCue",
			Vector3.new(math.sqrt(dx * dx + dy * dy) + 0.05, 0.35, 3.3),
			CFrame.new((x + to) / 2, (y0 + y1) / 2 - 0.1, 0) * CFrame.Angles(0, 0, math.atan2(dy, dx)),
			color,
			0,
			parent
		)
		x = to
	end
	for ax = c.x0 + 4, c.x1 - 2, ARROWS do
		for side = -1, 1, 2 do
			part(
				"LessonArrow",
				Vector3.new(2.6, 0.5, 0.2),
				CFrame.new(ax, height(ax) + 3.4 + side * 0.8, -3) * CFrame.Angles(0, 0, -side * math.rad(45)),
				color,
				0.35,
				parent
			)
		end
	end
	local l = sign(c.text, c.x1, height(c.x1) + 8, 4, color, parent) -- where the ride stops and waits for it
	follow(l, function()
		l.Visible = not Device.isTouch() -- on a phone a hand taps the button instead
		l.Text = Device.words(c.text)
	end)
end

-- The bike as a line drawing, the size of the real one.
function LessonView.pose(d: Types.PoseDef, parent: Instance)
	local color = if d.hold then World.colors.giver else Theme.text
	local see = 0.45
	local at = CFrame.new(d.x, d.y, -3) * CFrame.Angles(0, 0, d.angle)
	local function bar(x0: number, y0: number, x1: number, y1: number, thick: number)
		local dx, dy = x1 - x0, y1 - y0
		part(
			"LessonPose",
			Vector3.new(math.sqrt(dx * dx + dy * dy), thick, 0.1),
			at * CFrame.new((x0 + x1) / 2, (y0 + y1) / 2, 0) * CFrame.Angles(0, 0, math.atan2(dy, dx)),
			color,
			see,
			parent
		)
	end
	-- Wheels are rings: short bars round a circle.
	for side = -1, 1, 2 do
		for i = 0, 7 do
			local a0, a1 = i / 8 * 2 * math.pi, (i + 1) / 8 * 2 * math.pi
			local cx = side * 1.9
			bar(cx + 0.9 * math.cos(a0), 0.9 * math.sin(a0), cx + 0.9 * math.cos(a1), 0.9 * math.sin(a1), 0.28)
		end
	end
	bar(-1.9, 0, -0.3, 1.2, 0.4)
	bar(-0.3, 1.2, 1.2, 1.3, 0.5)
	bar(1.2, 1.3, 1.9, 0, 0.35)
	bar(-0.8, 1.4, -0.1, 2.9, 0.5)
	bar(-0.1, 2.6, 1.2, 1.8, 0.35)
	local head = part("LessonPose", Vector3.new(0.1, 1.1, 1.1), at * CFrame.new(0.3, 3.6, 0) * CFrame.Angles(0, HALF_PI, 0), color, see, parent)
	head.Shape = Enum.PartType.Cylinder
	if d.text then
		sign(d.text, d.x, d.y + 7, 3.2, color, parent)
	end
end

return LessonView
