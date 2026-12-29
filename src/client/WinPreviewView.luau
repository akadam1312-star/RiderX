--!strict
-- Draws a shop win-animation preview (shared/WinPreview) in a small 3D window: the
-- player's own ride, a finish bar and a few flames, posed each frame from the pure maths.
-- Nothing here touches the level or the real bike.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Accretion = require(ReplicatedStorage.Shared.Accretion)
local BikeView = require("./BikeView")
local Brush = require("./Brush")
local RideModels = require("./RideModels")
local CutStorm = require(ReplicatedStorage.Shared.CutStorm)
local DragonRide = require(ReplicatedStorage.Shared.DragonRide)
local HellPit = require(ReplicatedStorage.Shared.HellPit)
local Ink = require(ReplicatedStorage.Shared.Ink)
local KrampusGiant = require(ReplicatedStorage.Shared.KrampusGiant)
local Paint = require(ReplicatedStorage.Shared.Paint)
local Skin = require("./Skin")
local SnowGlobe = require(ReplicatedStorage.Shared.SnowGlobe)
local Theme = require("./Theme")
local WinKit = require("./WinKit")
local WinPreview = require(ReplicatedStorage.Shared.WinPreview)
local World = require("./World")

export type Rig = {
	kind: string,
	frame: ViewportFrame,
	world: WorldModel,
	bike: BikeView.BikeView?,
	wanted: string?, -- the ride to put in, once someone looks (see WinPreviewView.fill)
	parts: { BasePart }, -- the ride's visible parts
	offsets: { CFrame },
	sizes: { Vector3 },
	colors: { Color3 },
	alphas: { number },
	dirs: { Vector3 }, -- which way each part flies when it blows apart
	spins: { number },
	ground: BasePart, -- the strip of track
	bar: { BasePart }, -- three stacked pieces so it can break
	flames: { BasePart },
	ring: BasePart, -- ground shockwave
	shellParts: { { BasePart } }, -- per firework: the rocket head, then its sparks
	hole: BasePart, -- black hole: the dark core
	brush: Brush.Brush, -- draws its disc, the cuts and the dragon
	exhaust: { BasePart }, -- rocket flames out of the back of the ride
	jets: { BasePart }, -- fire jets, alternating sides
	camera: Camera,
	flash: Frame,
	won: TextLabel,
}

local WinPreviewView = {}

local WHITE = Color3.new(1, 1, 1)
local BAR_PIECES = 3
local FIRE = Color3.fromRGB(150, 165, 180) -- white fire, like the wheels'
local FIRE_HOT = Color3.fromRGB(235, 240, 245)
local CAMERA_AT = Vector3.new(0.5, 2.2, 0)
local SPARKS = 12 -- per firework
-- Firework colours (WinPreview.Shell.color indexes this).
local SHELL_COLORS = {
	Color3.fromRGB(0, 230, 255),
	Color3.fromRGB(255, 214, 110),
	Color3.fromRGB(240, 90, 200),
}
local VOID = Color3.fromRGB(4, 0, 10)
local CAMERA_DISTANCE = 21
local CLOSE = 0.5 -- share of that when it zooms in on the ride
local JETS = 12
local rng = Random.new(7)

-- The Christmas ones come with their own colours.
local HELL: Brush.Paints = table.clone(HellPit.PAINTS)
for tint, c in KrampusGiant.PAINTS do
	HELL[tint] = c
end
local PAINTS: { [string]: Brush.Paints } = { naughty = HELL, snowglobe = SnowGlobe.PAINTS }

local function neon(name: string, color: Color3, parent: Instance): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CastShadow = false
	p.Material = Enum.Material.Neon
	p.Color = color
	p.Size = Vector3.new(0.4, 0.4, 0.4)
	p.Parent = parent
	return p
end

-- Note the ride's parts and which way each flies when it blows apart.
local function takeParts(rig: Rig, view: BikeView.BikeView)
	table.clear(rig.parts)
	table.clear(rig.offsets)
	table.clear(rig.sizes)
	table.clear(rig.colors)
	table.clear(rig.alphas)
	table.clear(rig.dirs)
	table.clear(rig.spins)
	for i, p in view.parts do
		if p.Transparency >= 1 then
			continue -- flames, echoes and other parts that only show while riding
		end
		local off = view.offsets[i]
		table.insert(rig.parts, p)
		table.insert(rig.offsets, off)
		table.insert(rig.sizes, view.baseSizes[i])
		table.insert(rig.colors, p.Color)
		table.insert(rig.alphas, p.Transparency)
		local out = Vector3.new(off.Position.X, off.Position.Y + 0.4, 0)
		if out.Magnitude < 0.05 then
			out = Vector3.new(rng:NextNumber(-1, 1), 1, 0)
		end
		table.insert(rig.dirs, out.Unit * rng:NextNumber(4.5, 7.5))
		table.insert(rig.spins, rng:NextNumber(-6, 6))
	end
end

local function setRide(rig: Rig, vehicleId: string)
	local old = rig.bike
	if old then
		BikeView.destroy(old)
	end
	local view = BikeView.new(false, vehicleId, rig.world)
	rig.bike = view
	takeParts(rig, view)
end

-- A preview window inside `parent`, showing `vehicleId` doing the `kind` win animation.
function WinPreviewView.new(parent: GuiObject, kind: string, vehicleId: string): Rig
	local frame = Instance.new("ViewportFrame")
	frame.Name = "Preview"
	frame.Size = UDim2.fromScale(1, 1)
	frame.BackgroundTransparency = 1
	frame.Ambient = Color3.fromRGB(150, 150, 160)
	frame.LightColor = WHITE
	frame.ZIndex = parent.ZIndex + 1
	frame.Parent = parent
	local frameCorner = Instance.new("UICorner")
	frameCorner.CornerRadius = UDim.new(0.08, 0)
	frameCorner.Parent = frame
	local world = Instance.new("WorldModel")
	world.Parent = frame
	local camera = Instance.new("Camera")
	camera.FieldOfView = 30
	camera.Parent = frame
	frame.CurrentCamera = camera

	-- A strip of track to stand on.
	local ground = neon("Ground", World.colors.track, world)
	ground.Size = Vector3.new(60, 0.25, 0.6)
	ground.CFrame = CFrame.new(0, -0.125, 0)

	local bar: { BasePart } = {}
	for i = 1, BAR_PIECES do
		table.insert(bar, neon("Bar" .. i, Theme.finish, world))
	end
	local flames: { BasePart } = {}
	for i = 1, 6 do
		table.insert(flames, neon("Flame" .. i, FIRE, world))
	end

	local ring = neon("Ring", World.colors.outline, world)
	local shellParts: { { BasePart } } = {}
	for i = 1, 3 do
		local set: { BasePart } = {}
		for j = 0, SPARKS do
			local sp = neon(`Shell{i}_{j}`, WHITE, world)
			sp.Shape = Enum.PartType.Ball
			table.insert(set, sp)
		end
		table.insert(shellParts, set)
	end
	local hole = neon("Hole", VOID, world)
	hole.Material = Enum.Material.SmoothPlastic
	hole.Shape = Enum.PartType.Ball
	local brush = Brush.new(world, PAINTS[kind])
	local exhaust: { BasePart } = {}
	for i = 1, 4 do
		local e = neon("Exhaust" .. i, FIRE_HOT, world)
		e.Shape = Enum.PartType.Ball
		table.insert(exhaust, e)
	end
	local jets: { BasePart } = {}
	for i = 1, JETS do
		local j = neon("Jet" .. i, FIRE_HOT, world)
		j.Shape = Enum.PartType.Ball
		table.insert(jets, j)
	end

	local flash = Instance.new("Frame")
	flash.Name = "Flash"
	flash.Size = UDim2.fromScale(1, 1)
	flash.BackgroundColor3 = WHITE
	flash.BackgroundTransparency = 1
	flash.BorderSizePixel = 0
	flash.ZIndex = frame.ZIndex + 1
	flash.Parent = parent
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.08, 0)
	corner.Parent = flash

	local won = Instance.new("TextLabel")
	won.Name = "Won"
	won.BackgroundTransparency = 1
	won.Size = UDim2.fromScale(0.7, 0.22)
	-- The dragon coils where the words usually are.
	won.Position = UDim2.fromScale(0.15, if kind == "dragon" or kind == "naughty" then 0.77 elseif kind == "snowglobe" then 0.01 else 0.08)
	won.Font = Enum.Font.GothamBlack
	won.TextScaled = true
	won.Text = "YOU WON"
	won.TextColor3 = WHITE
	won.TextTransparency = 1
	won.ZIndex = frame.ZIndex + 2
	won.Parent = parent

	local rig: Rig = {
		kind = kind,
		frame = frame,
		world = world,
		bike = nil,
		wanted = vehicleId,
		parts = {},
		offsets = {},
		sizes = {},
		colors = {},
		alphas = {},
		dirs = {},
		spins = {},
		ground = ground,
		bar = bar,
		flames = flames,
		ring = ring,
		shellParts = shellParts,
		hole = hole,
		brush = brush,
		exhaust = exhaust,
		jets = jets,
		camera = camera,
		flash = flash,
		won = won,
	}
	WinPreviewView.show(rig, WinPreview.POSTER_T)
	Skin.bind(function()
		ground.Color = World.colors.track
		ring.Color = World.colors.outline
		brush.repaint()
	end)
	return rig
end

-- Swap the ride (the shop shows your equipped one). It's built by the next `fill`.
function WinPreviewView.setVehicle(rig: Rig, vehicleId: string)
	rig.wanted = if rig.bike and rig.bike.vehicleId == vehicleId then nil else vehicleId
end

-- Build the ride if it isn't there yet, posed at `t`. Returns true if there was something
-- to build. A ride is over a hundred parts, so call this for one rig a frame, and only
-- for rigs on screen.
function WinPreviewView.fill(rig: Rig, t: number): boolean
	local wanted = rig.wanted
	if not wanted then
		return false
	end
	rig.wanted = nil
	setRide(rig, wanted)
	WinPreviewView.show(rig, t)
	return true
end

-- Redraw it once its ride's real model has been made; at rest nothing else would.
function WinPreviewView.refresh(rig: Rig, t: number): boolean
	local bike = rig.bike
	if not bike or not bike.waiting then
		return false
	end
	RideModels.show({ bike.vehicleId })
	if not RideModels.get(bike.vehicleId) then
		return false
	end
	WinPreviewView.show(rig, t)
	return true
end

-- Krampus, his pit and his chains. Coming down the pit is the pit going up past the window.
local function drawNaughty(rig: Rig, p: WinPreview.Pose, now: number)
	local brush, pit = rig.brush, WinPreview.PIT
	local pen = brush.pen
	local k, x = pit.k, WinPreview.PIT_X
	local risen = p.fall * pit.depth
	brush.start(x, risen)
	local open = math.min(1, p.krampus * 3 + p.fall * 20)
	rig.ground.Transparency = if open > 0 then 1 else 0
	if open > 0 then
		HellPit.still(pen, pit, false)
		for side = -1, 1, 2 do -- what's left of the road
			pen.line(side * pit.half * open, -0.125, side * 30, -0.125, 0.3, 0.25, 1, "edge")
		end
		if p.fall < 0.5 then
			HellPit.mouth(pen, pit, open, 1)
		end
		HellPit.slab(pen, pit, 0, 0, now, false)
		HellPit.alive(pen, pit, now, p.roar, false)
	end
	local rx, ry = p.x - x, p.y - risen
	if p.krampus > 0.01 or p.den > 0.01 then
		local below = p.den > 0.01
		local floor = -pit.depth
		local y = if below then floor + (-42 + 46.5 * p.den) * k else (-38 + 44 * p.krampus) * k - risen
		local hx = (if below then 11.4 else 11) * k
		local hy = if below then floor + (-30 + 31.4 * p.den) * k else y + 5 * k
		local a = if below then -1.55 else 1.4
		KrampusGiant.draw(pen, {
			x = 0,
			y = y,
			k = k,
			z = -4.2,
			handZ = if below and p.den < 0.6 then -3.1 else 2,
			hands = { { x = -hx, y = hy, a = a }, { x = hx, y = hy, a = math.pi - a } },
			grip = if below then 0.25 else 1,
			roar = p.roar,
			eyes = 1 + 0.4 * p.roar,
			lean = 0,
			bow = 0.4 + 0.5 * p.roar,
			alpha = 1,
		}, now, false)
		if not below then
			for side = -1, 1, 2 do
				Paint.chain(pen, side * hx, hy, rx, ry, 0.1, 0.3, 2.2, 1, true)
			end
		end
	elseif p.chain > 0 and p.fall == 0 then
		for side = -1, 1, 2 do
			local ax, ay = side * 0.4, -1.4
			Paint.chain(pen, ax, ay, ax + (rx - ax) * p.chain, ay + (ry - ay) * p.chain, 0, 0.3, 2.2, 1, true)
		end
	end
	if p.chain >= 1 then
		for i = -1, 1, 2 do
			Paint.chain(pen, rx - 0.9 * i * p.sx, ry - 0.6 * p.sy, rx + 0.5 * i * p.sx, ry + 0.9 * p.sy, 0, 0.3, 2.1, 1, false)
		end
	end
end

local function drawSnowGlobe(rig: Rig, p: WinPreview.Pose, now: number)
	local brush, k = rig.brush, WinPreview.TREE
	local pen = brush.pen
	brush.start(WinPreview.TREE_X, 0)
	if p.tree <= 0 then
		rig.ground.Transparency = 0
		return
	end
	rig.ground.Transparency = 1
	local wide = 110
	SnowGlobe.still(pen, k, wide, false)
	-- This camera looks down a little: snow from the road back to the hills.
	pen.line(-wide * k, -1.5, wide * k, -1.5, -4.9, 3, 1, "snowDark")
	SnowGlobe.sky(pen, k, wide, now, p.lit, false)
	SnowGlobe.ground(pen, k, wide, p.tree)
	SnowGlobe.tree(pen, k, p.tree, p.strung, p.lit, now, false)
	SnowGlobe.presents(pen, k, p.lit, now, false)
	SnowGlobe.snowman(pen, k, p.lit, now)
	SnowGlobe.snow(pen, k, wide, now, 1, 0, 0, false)
	SnowGlobe.globe(pen, k, p.globe, p.globe, 3, false)
end

-- Pose everything `t` seconds into the loop.
function WinPreviewView.show(rig: Rig, t: number)
	local p = WinPreview.pose(rig.kind, t)
	local bike = rig.bike
	if bike and BikeView.refresh(bike) then
		takeParts(rig, bike) -- it has just turned into its smooth model
	end

	local round = p.front * math.pi / 2
	local at = CAMERA_AT:Lerp(Vector3.new(p.x, p.y + 0.2, 0), p.zoom)
	local far = CAMERA_DISTANCE * (1 - (1 - CLOSE) * p.zoom)
	rig.camera.CFrame = CFrame.lookAt(at + Vector3.new(math.sin(round) * far, 1.5, math.cos(round) * far), at)

	-- From the first cut until the bar blows up it is all black, white and red.
	local inked = p.cuts > 0 and p.barBreak == 0
	rig.frame.BackgroundColor3 = Theme.blood
	rig.frame.BackgroundTransparency = if inked then 0 else 1
	rig.ground.Color = if inked then WHITE else World.colors.track

	-- The ride: scaled about its pivot, pieces thrown out along their own directions.
	local pivot = CFrame.new(p.x, p.y, p.z) * CFrame.Angles(0, p.turn, 0) * CFrame.Angles(0, 0, p.angle)
	for i, part in rig.parts do
		local off = rig.offsets[i]
		local pos = off.Position
		local scaled = Vector3.new(pos.X * p.sx, pos.Y * p.sy, pos.Z * p.sx)
		local cf = pivot * CFrame.new(scaled + rig.dirs[i] * p.burst) * CFrame.Angles(0, 0, rig.spins[i] * p.burst) * off.Rotation
		part.CFrame = cf
		-- Size is in the part's own axes, so squash its own up axis by how upright it sits.
		local up = math.abs(off.Rotation.UpVector.Y)
		local sy = p.sx + (p.sy - p.sx) * up
		local base = rig.sizes[i]
		part.Size = Vector3.new(base.X * p.sx, base.Y * sy, base.Z * p.sx)
		part.Color = (if inked then WinKit.inkOf(rig.colors[i]) else rig.colors[i]):Lerp(WHITE, p.tint)
		part.Transparency = rig.alphas[i] + (1 - rig.alphas[i]) * p.hide
	end

	-- The finish bar: stands on its foot and tips over about it; breaks into flying pieces.
	local piece = WinPreview.BAR_HEIGHT / BAR_PIECES
	local foot = CFrame.new(p.barX, 0, 0) * CFrame.Angles(0, 0, p.barTilt)
	for i, part in rig.bar do
		local mid = (i - 0.5) * piece
		local spread = Vector3.new((i - 2) * 3.5 + 4, (i - 1.5) * 1.6, 0) * p.barBreak
		part.Size = Vector3.new(0.35, piece - 0.05, 0.35)
		part.CFrame = foot * CFrame.new(Vector3.new(0, mid, 0) + spread) * CFrame.Angles(0, 0, (i - 2) * 2.2 * p.barBreak)
		part.Transparency = p.barFade
	end

	-- Flames trail behind the ride along the ground (and lick up when it is huge).
	local now = os.clock()
	for i, f in rig.flames do
		local flicker = 0.6 + 0.4 * math.sin(now * 23 + i * 1.7)
		local h = (0.5 + 0.9 * flicker) * p.sy * p.fire
		f.Size = Vector3.new(0.45 * p.sx, math.max(0.05, h), 0.45)
		f.CFrame = CFrame.new(p.x - (i - 1) * 0.9 * p.sx, h / 2, 0.1 * (i % 2))
		f.Color = FIRE:Lerp(FIRE_HOT, flicker)
		f.Transparency = 1 - p.fire * (1 - p.hide) * (1 - (i - 1) / 8)
	end

	-- Shockwave: a band of light on the ground that shoots out both ways and fades.
	if p.ring > 0 and p.ring < 1 then
		local d = 1 + 11 * (1 - (1 - p.ring) ^ 2)
		rig.ring.Size = Vector3.new(d, 0.14 * (1 - p.ring) + 0.04, 0.7)
		rig.ring.CFrame = CFrame.new(p.x, 0.06, 0)
		rig.ring.Transparency = 0.2 + 0.8 * p.ring
	else
		rig.ring.Transparency = 1
	end

	-- Fireworks: a rocket head climbing, then a ring of sparks that spreads, sags and fades.
	local shells = WinPreview.shells(p.fw)
	for i, set in rig.shellParts do
		local s = shells[i]
		for j, part in set do
			if not s or (s.burst == 0 and j > 1) or (s.burst > 0 and j == 1) then
				part.Transparency = 1
				continue
			end
			local color = SHELL_COLORS[s.color] or WHITE
			if s.burst == 0 then
				part.Size = Vector3.new(0.3, 0.3, 0.3)
				part.CFrame = CFrame.new(s.x, s.y, -1)
				part.Color = WHITE
				part.Transparency = 0
			else
				local b = s.burst
				local a = (j - 1) / SPARKS * 2 * math.pi + i
				local r = 2.6 * (1 - (1 - b) ^ 3)
				part.Size = Vector3.new(0.26, 0.26, 0.26) * (1 - 0.6 * b)
				part.CFrame = CFrame.new(s.x + math.cos(a) * r, s.y + math.sin(a) * r - 1.6 * b * b, -1)
				part.Color = WHITE:Lerp(color, math.min(1, b * 4))
				part.Transparency = b ^ 1.5
			end
		end
	end

	-- Black hole: a dark core and its blazing disc.
	local brush = rig.brush
	brush.start(0, 0)
	local v = p.vortex
	if v > 0.01 then
		rig.hole.Size = Vector3.one * 2.4 * v
		rig.hole.CFrame = CFrame.new(WinPreview.HOLE_X, WinPreview.HOLE_Y, 0)
		rig.hole.Transparency = 0
		Accretion.draw(brush.line, WinPreview.HOLE_X, WinPreview.HOLE_Y, 0, 1.2 * v, now * 4, v, false)
	else
		rig.hole.Transparency = 1
	end

	-- The storm of cuts, gone once the bar has blown apart.
	if p.cuts > 0 and p.barBreak < 0.5 then
		local cuts = WinPreview.CUTS
		CutStorm.draw(brush.line, cuts, p.cuts * CutStorm.length(cuts), 1.5, 0.3, 0, p.barBreak * 2, false, true)
	end

	if rig.kind == "naughty" then
		drawNaughty(rig, p, now)
	elseif rig.kind == "snowglobe" then
		drawSnowGlobe(rig, p, now)
	end

	-- The dragon: its eyes under the ground, then all of it, and its fire.
	if p.eyes > 0 then
		local path = WinPreview.DRAGON
		local hole = DragonRide.body(path, path.surface, 0, 0, 0, 0)
		local wide = math.clamp((p.eyes - 0.5) / 0.08, 0, 1)
		brush.start(WinPreview.DRAGON_X, 0)
		DragonRide.eyes(brush.line, hole - 0.4, -1.3, 2, 0.62, 0.22 * Ink.smooth(p.eyes / 0.25) + 0.78 * wide, -wide, (p.eyes - 0.5) / 0.45, now, false)
	end
	if p.dragon > 0 then
		local path = WinPreview.DRAGON
		local head = WinPreview.dragonHead(p.dragon)
		brush.start(WinPreview.DRAGON_X, 0) -- alone in the window: nothing else is drawn with it
		DragonRide.draw(brush.line, path, head, now, { sway = 0, roar = p.roar, charge = 0, spark = 0 }, false)
		if p.roar > 0 then
			local mx, my, mz, a = DragonRide.mouth(path, head, now, 0)
			DragonRide.fire(brush.line, mx, my, mz + 1, a, 3.5, now, p.roar, false)
		end
	end
	brush.finish()

	-- Rocket flame: blobs streaming back out of the ride's tail.
	for i, e in rig.exhaust do
		local k = (i - 1) / #rig.exhaust
		local flicker = 0.75 + 0.25 * math.sin(now * 31 + i * 2.3)
		local size = (0.9 - 0.5 * k) * flicker * p.thrust * p.sx
		e.Size = Vector3.one * math.max(0.05, size)
		e.CFrame = pivot * CFrame.new(-(1.7 + 0.75 * i * flicker) * p.sx, -0.2 * p.sy, 0.1)
		e.Color = FIRE_HOT:Lerp(FIRE, k)
		e.Transparency = 1 - p.thrust * (1 - p.hide) * (1 - 0.7 * k)
	end

	-- Fire jets: blobs shooting up either side of the ride, shrinking as they climb.
	for i, j in rig.jets do
		local side = if i % 2 == 0 then 1 else -1
		local climb = (now * 2.4 + math.ceil(i / 2) / (JETS / 2)) % 1
		j.Size = Vector3.one * (0.75 - 0.5 * climb)
		j.CFrame = CFrame.new(p.x - 0.5, 0.2 + 3.6 * climb * p.jets, side * (2.7 + 0.15 * math.sin(now * 19 + i)))
		j.Color = FIRE_HOT:Lerp(FIRE, climb)
		j.Transparency = 1 - p.jets * (1 - climb)
	end

	rig.flash.BackgroundTransparency = 1 - p.flash * 0.85
	rig.won.TextTransparency = 1 - p.won
end

return WinPreviewView
