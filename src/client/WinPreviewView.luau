--!strict
-- Draws a shop win-animation preview (shared/WinPreview) in a small 3D window: the
-- player's own ride, a finish bar and a few flames, posed each frame from the pure maths.
-- Nothing here touches the level or the real bike.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BikeView = require("./BikeView")
local Theme = require("./Theme")
local WinPreview = require(ReplicatedStorage.Shared.WinPreview)

export type Rig = {
	kind: string,
	frame: ViewportFrame,
	world: WorldModel,
	bike: BikeView.BikeView?,
	parts: { BasePart }, -- the ride's visible parts
	offsets: { CFrame },
	sizes: { Vector3 },
	colors: { Color3 },
	alphas: { number },
	dirs: { Vector3 }, -- which way each part flies when it blows apart
	spins: { number },
	bar: { BasePart }, -- three stacked pieces so it can break
	flames: { BasePart },
	flash: Frame,
	won: TextLabel,
}

local WinPreviewView = {}

local WHITE = Color3.new(1, 1, 1)
local BAR_PIECES = 3
local FIRE = Color3.fromRGB(255, 120, 30)
local FIRE_HOT = Color3.fromRGB(255, 210, 90)
local CAMERA_AT = Vector3.new(0.5, 2.2, 0)
local CAMERA_DISTANCE = 21
local rng = Random.new(7)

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

local function setRide(rig: Rig, vehicleId: string)
	local old = rig.bike
	if old then
		BikeView.destroy(old)
	end
	local view = BikeView.new(false, vehicleId, rig.world)
	rig.bike = view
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
	local world = Instance.new("WorldModel")
	world.Parent = frame
	local camera = Instance.new("Camera")
	camera.FieldOfView = 30
	camera.CFrame = CFrame.lookAt(CAMERA_AT + Vector3.new(0, 1.5, CAMERA_DISTANCE), CAMERA_AT)
	camera.Parent = frame
	frame.CurrentCamera = camera

	-- A strip of track to stand on.
	local ground = neon("Ground", Theme.track, world)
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
	won.Position = UDim2.fromScale(0.15, 0.08)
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
		parts = {},
		offsets = {},
		sizes = {},
		colors = {},
		alphas = {},
		dirs = {},
		spins = {},
		bar = bar,
		flames = flames,
		flash = flash,
		won = won,
	}
	setRide(rig, vehicleId)
	WinPreviewView.show(rig, WinPreview.POSTER_T)
	return rig
end

-- Swap the ride (the shop shows your equipped one).
function WinPreviewView.setVehicle(rig: Rig, vehicleId: string, t: number)
	if rig.bike and rig.bike.vehicleId == vehicleId then
		return
	end
	setRide(rig, vehicleId)
	WinPreviewView.show(rig, t)
end

-- Pose everything `t` seconds into the loop.
function WinPreviewView.show(rig: Rig, t: number)
	local p = WinPreview.pose(rig.kind, t)

	-- The ride: scaled about its pivot, pieces thrown out along their own directions.
	local pivot = CFrame.new(p.x, p.y, 0) * CFrame.Angles(0, 0, p.angle)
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
		part.Color = rig.colors[i]:Lerp(WHITE, p.tint)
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

	rig.flash.BackgroundTransparency = 1 - p.flash * 0.85
	rig.won.TextTransparency = 1 - p.won
end

return WinPreviewView
