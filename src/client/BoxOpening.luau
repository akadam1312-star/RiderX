--!strict
-- Loot box opening: a full-screen 3D crate you tap to open. It drops in, every tap makes
-- it hop and pops the lid wider with more light pouring out, the last tap winds it up,
-- then the walls blow open and the prize rises out as a shape of light that cools into
-- its real colours. The light climbs through the rarities, and rarer prizes take more
-- taps, wind up longer and burst harder. A recolor comes out in the ordinary paint first,
-- then its own sweeps over it.
-- The timing and movement are in shared/BoxShow; this draws them. The server already
-- picked and banked the reward; this only shows it.
-- With Roblox's Reduced Motion setting on there is no shake, flash, spinning or sparks.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local BikeView = require("./BikeView")
local RideModels = require("./RideModels")
local BoxShow = require(ReplicatedStorage.Shared.BoxShow)
local Motion = require("./Motion")
local Progression = require(ReplicatedStorage.Shared.Progression)
local Sfx = require("./Sfx")
local Shake = require(ReplicatedStorage.Shared.Shake)
local Theme = require("./Theme")
local UiMotion = require(ReplicatedStorage.Shared.UiMotion)
local Vehicles = require(ReplicatedStorage.Shared.Vehicles)

local BoxOpening = {}

local FONT = Enum.Font.GothamBlack
local WHITE = Color3.new(1, 1, 1)
local PANEL = Color3.fromRGB(20, 23, 33)
local INSET = Color3.fromRGB(32, 37, 52)
local METAL = Color3.fromRGB(88, 98, 116)
local TRIM = Color3.fromRGB(105, 118, 135) -- the neon edges before they light up
local SHARD_COLOR = Theme.shard

-- Crate size (studs): across, wall height, wall thickness. It stands on FLOOR.
local W, H, THICK = 4, 2.7, 0.3
local FLOOR = -1.9
local FOV = 34
local CAMERA_UP = 0.24 -- camera height per stud of distance
local MAX_SPARKS = 110
local MAX_SHARDS = 12 -- shards drawn circling, however many you win

type Tier = number

type Entry = { reward: Progression.Reward, onClosed: (() -> ())? }

local queue: { Entry } = {}
local playing = false

local function rgb(c: { number }): Color3
	return Color3.fromRGB(c[1], c[2], c[3])
end

local function tierOf(reward: Progression.Reward): (Tier, Color3, string, string)
	if reward.kind == "shards" then
		return 0, SHARD_COLOR, `+{reward.amount} SHARDS`, "SHARDS"
	end
	local v = Vehicles.get(reward.id)
	if not v then
		return 0, SHARD_COLOR, reward.id, ""
	end
	local tier = (table.find(Vehicles.RARITY_ORDER, v.rarity) or 1) :: number
	-- A recolor starts out as the ride it repaints; `playOne` gives it away later.
	local shown = Vehicles.get(Vehicles.baseId(v.id)) or v
	return tier, rgb(Vehicles.RARITY_COLORS[v.rarity]), shown.name, string.upper(v.rarity)
end

local function tierColor(tier: Tier, prize: Color3): Color3
	local rarity = Vehicles.RARITY_ORDER[tier]
	return if rarity then rgb(Vehicles.RARITY_COLORS[rarity]) else prize
end

-- Validates the server's reward payload.
function BoxOpening.parse(value: unknown): Progression.Reward?
	if typeof(value) ~= "table" then
		return nil
	end
	local t = value :: any
	if t.kind == "shards" and type(t.amount) == "number" and t.amount > 0 and t.amount < 1e6 then
		return { kind = "shards", amount = math.floor(t.amount) }
	end
	if t.kind == "ride" and type(t.id) == "string" and Vehicles.get(t.id) then
		local dup = if type(t.duplicate) == "number" and t.duplicate >= 0 and t.duplicate < 1e6
			then math.floor(t.duplicate)
			else nil
		return { kind = "ride", id = t.id, duplicate = dup }
	end
	return nil
end

-- The crate ------------------------------------------------------------------------

type Piece = {
	part: Part,
	size: Vector3,
	offset: CFrame, -- from its group's pivot (a wall's bottom edge, the lid's underside)
	diamond: boolean, -- turned 45 degrees, so it stretches evenly
}

type Crate = {
	walls: { { Piece } },
	lid: { Piece },
	floor: { Piece },
	core: Part, -- the light inside
	glows: { Part }, -- neon edges that take the light's colour
}

local function part(parent: Instance, size: Vector3, color: Color3, neon: boolean): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Size = size
	p.Color = color
	p.Material = if neon then Enum.Material.Neon else Enum.Material.SmoothPlastic
	p.Parent = parent
	return p
end

local function buildCrate(parent: Instance): Crate
	local glows: { Part } = {}
	local function add(list: { Piece }, size: Vector3, color: Color3, offset: CFrame, diamond: boolean?)
		local neon = color == TRIM
		local p = part(parent, size, color, neon)
		if neon then
			table.insert(glows, p)
		end
		table.insert(list, { part = p, size = size, offset = offset, diamond = diamond == true })
	end
	local quarter = CFrame.Angles(0, 0, math.pi / 4)

	local walls: { { Piece } } = {}
	for _ = 1, 4 do
		local wall: { Piece } = {}
		add(wall, Vector3.new(W - 0.02, H, THICK), PANEL, CFrame.new(0, H / 2, -THICK / 2))
		add(wall, Vector3.new(W - 1, H - 0.9, 0.08), INSET, CFrame.new(0, H / 2, 0.02))
		-- Neon edges: bottom, the seam under the lid, and one corner post each.
		add(wall, Vector3.new(W, 0.14, 0.14), TRIM, CFrame.new(0, 0.07, 0.02))
		add(wall, Vector3.new(W, 0.14, 0.14), TRIM, CFrame.new(0, H - 0.07, 0.02))
		add(wall, Vector3.new(0.2, H, 0.2), TRIM, CFrame.new(-W / 2, H / 2, 0))
		for _, sx in { -1, 1 } do
			for _, y in { 0.45, H - 0.45 } do
				add(wall, Vector3.new(0.62, 0.62, 0.12), METAL, CFrame.new(sx * (W / 2 - 0.42), y, 0.03))
			end
		end
		-- Diamond emblem.
		add(wall, Vector3.new(1.05, 1.05, 0.1), TRIM, CFrame.new(0, H / 2, 0.08) * quarter, true)
		add(wall, Vector3.new(0.78, 0.78, 0.12), PANEL, CFrame.new(0, H / 2, 0.1) * quarter, true)
		add(wall, Vector3.new(0.36, 0.36, 0.14), TRIM, CFrame.new(0, H / 2, 0.12) * quarter, true)
		table.insert(walls, wall)
	end

	local lid: { Piece } = {}
	add(lid, Vector3.new(W + 0.36, 0.6, W + 0.36), PANEL, CFrame.new(0, 0.3, 0))
	add(lid, Vector3.new(W - 0.5, 0.24, W - 0.5), INSET, CFrame.new(0, 0.7, 0))
	for _, s in { -1, 1 } do
		add(lid, Vector3.new(W + 0.46, 0.13, 0.13), TRIM, CFrame.new(0, 0.6, s * (W + 0.36) / 2))
		add(lid, Vector3.new(0.13, 0.13, W + 0.46), TRIM, CFrame.new(s * (W + 0.36) / 2, 0.6, 0))
		for _, sz in { -1, 1 } do
			add(lid, Vector3.new(0.7, 0.5, 0.7), METAL, CFrame.new(s * (W / 2 - 0.12), 0.3, sz * (W / 2 - 0.12)))
		end
	end
	add(lid, Vector3.new(1.3, 0.1, 1.3), TRIM, CFrame.new(0, 0.84, 0) * CFrame.Angles(0, math.pi / 4, 0))
	add(lid, Vector3.new(0.9, 0.12, 0.9), PANEL, CFrame.new(0, 0.86, 0) * CFrame.Angles(0, math.pi / 4, 0))

	local floor: { Piece } = {}
	add(floor, Vector3.new(W - 0.1, 0.2, W - 0.1), PANEL, CFrame.new(0, 0.1, 0))

	local core = part(parent, Vector3.new(W - 0.8, H, W - 0.8), TRIM, true)
	return { walls = walls, lid = lid, floor = floor, core = core, glows = glows }
end

-- Pose one group. `wide` and `tall` squash it; `size` shrinks it away.
local function pose(list: { Piece }, pivot: CFrame, wide: number, tall: number, size: number)
	local even = (wide + tall) / 2
	for _, p in list do
		local s = p.size
		if p.diamond then
			p.part.Size = Vector3.new(s.X * even, s.Y * even, s.Z) * size
		else
			p.part.Size = Vector3.new(s.X * wide, s.Y * tall, s.Z * wide) * size
		end
		local at = p.offset.Position
		p.part.CFrame = pivot
			* CFrame.new(Vector3.new(at.X * wide, at.Y * tall, at.Z * wide) * size)
			* (p.offset - at)
	end
end

local function wallPivot(crate: CFrame, i: number, wide: number, out: number): CFrame
	return crate * CFrame.Angles(0, (i - 1) * math.pi / 2, 0) * CFrame.new(0, 0, W / 2 * wide + out)
end

local function destroyCrate(crate: Crate)
	for _, list in { crate.walls[1], crate.walls[2], crate.walls[3], crate.walls[4], crate.lid, crate.floor } do
		for _, p in list do
			p.part:Destroy()
		end
	end
	crate.core:Destroy()
end

-- Flat light on screen ---------------------------------------------------------------
-- Everything here lives in the "stage": a square as tall as the screen with the crate in
-- the middle, so sizes and speeds are fractions of the screen height on any device.

local function square(parent: Instance, z: number): Frame
	local f = Instance.new("Frame")
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	f.Position = UDim2.fromScale(0.5, 0.5)
	f.BorderSizePixel = 0
	f.BackgroundColor3 = WHITE
	f.ZIndex = z
	f.Parent = parent
	return f
end

local function round(f: Frame)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0.5, 0)
	c.Parent = f
end

-- A soft ball of light made of stacked faint circles. Returns a function to set it.
local GLOW_LAYERS = 22
local function softGlow(parent: Instance, z: number, flat: number, y: number): (Color3, number, number) -> ()
	local layers: { Frame } = {}
	for _ = 1, GLOW_LAYERS do
		local f = square(parent, z)
		f.Position = UDim2.fromScale(0.5, y)
		f.BackgroundTransparency = 1
		round(f)
		table.insert(layers, f)
	end
	return function(color: Color3, strength: number, size: number)
		for i, f in layers do
			local u = i / GLOW_LAYERS
			f.Size = UDim2.fromScale(size * u, size * u * flat)
			f.BackgroundColor3 = color
			-- The outer circles are the faintest, so there is no hard edge.
			f.BackgroundTransparency = 1 - 0.13 * (1.04 - u) * math.clamp(strength, 0, 1.5)
		end
	end
end

-- Beams through the centre, in two layers that turn against each other.
type Rays = { holders: { Frame }, beams: { Frame } }

local function buildRays(parent: Instance, tier: Tier): Rays
	local rays: Rays = { holders = {}, beams = {} }
	local count = 4 + tier
	for layer = 1, 2 do
		local holder = square(parent, 2)
		holder.Size = UDim2.fromScale(1, 1)
		holder.BackgroundTransparency = 1
		table.insert(rays.holders, holder)
		for i = 1, count do
			local r = square(holder, 2)
			local wide = if (i + layer) % 2 == 0 then 0.09 else 0.045
			r.Size = UDim2.fromScale(wide, 1.7 - 0.35 * (i % 3))
			r.Rotation = (i - 1 + layer * 0.37) * 180 / count
			r.BackgroundTransparency = 1
			local grad = Instance.new("UIGradient")
			grad.Rotation = 90
			grad.Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1),
				NumberSequenceKeypoint.new(0.5, 0),
				NumberSequenceKeypoint.new(1, 1),
			})
			grad.Parent = r
			table.insert(rays.beams, r)
		end
	end
	return rays
end

-- "streak": a spark drawn along its flight. "mote": drawn into the crate.
-- "paper": confetti that flutters down.
type SparkKind = "streak" | "mote" | "paper"
type Spark = {
	frame: Frame,
	kind: SparkKind,
	x: number, -- stage units from the centre, y down
	y: number,
	vx: number,
	vy: number,
	age: number,
	life: number,
	size: number,
	spin: number,
}

local function stepSpark(s: Spark, dt: number)
	s.age += dt
	local u = math.min(1, s.age / s.life)
	local x, y = s.x, s.y
	if s.kind == "mote" then
		local left = 1 - u * u
		x, y = s.x * left, s.y * left
		s.frame.Size = UDim2.fromScale(s.size, s.size)
		s.frame.BackgroundTransparency = 1 - 0.9 * math.min(1, u * 3)
	else
		local paper = s.kind == "paper"
		local slow = math.exp(-(if paper then 2.2 else 3) * dt)
		s.vx *= slow
		s.vy = s.vy * slow + (if paper then 0.75 else 0.5) * dt
		s.x += s.vx * dt
		s.y += s.vy * dt
		x, y = s.x, s.y
		if paper then
			x += 0.012 * math.sin(s.age * 5 + s.spin)
			s.frame.Size = UDim2.fromScale(s.size, s.size * (0.25 + 0.75 * math.abs(math.cos(s.age * s.spin))))
			s.frame.Rotation = s.spin * 40 * s.age
			s.frame.BackgroundTransparency = math.max(0, u * 3 - 2)
		else
			local speed = math.sqrt(s.vx * s.vx + s.vy * s.vy)
			s.frame.Size = UDim2.fromScale(s.size + speed * 0.045, s.size)
			s.frame.Rotation = math.deg(math.atan2(s.vy, s.vx))
			s.frame.BackgroundTransparency = u * u
		end
	end
	s.frame.Position = UDim2.fromScale(0.5 + x, 0.5 + y)
end

local function label(parent: Instance, value: string, y: number, width: number, height: number, color: Color3, edge: Color3?): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.AnchorPoint = Vector2.new(0.5, 0.5)
	l.Size = UDim2.fromScale(width, height)
	l.Position = UDim2.fromScale(0.5, y)
	l.Font = FONT
	l.TextScaled = true
	l.TextColor3 = color
	l.Text = value
	l.ZIndex = 5
	if edge then
		-- Its own outline in the prize's colour (see TextOutline).
		local stroke = Instance.new("UIStroke")
		stroke.Color = edge
		stroke.Thickness = 2
		stroke.Parent = l
	end
	l.Parent = parent
	return l
end

-- How much to scale a ride so that long and tall ones all fill the same space, and the
-- height of its middle.
local function fitRide(view: BikeView.BikeView): (number, number)
	local wide, low, high = 1, math.huge, -math.huge
	for i, o in view.offsets do
		local s = view.baseSizes[i]
		local rx, ry, rz = o.RightVector, o.UpVector, o.LookVector
		local hx = (math.abs(rx.X) * s.X + math.abs(ry.X) * s.Y + math.abs(rz.X) * s.Z) / 2
		local hy = (math.abs(rx.Y) * s.X + math.abs(ry.Y) * s.Y + math.abs(rz.Y) * s.Z) / 2
		wide = math.max(wide, math.abs(o.X) + hx)
		low = math.min(low, o.Y - hy)
		high = math.max(high, o.Y + hy)
	end
	return math.min(4.8 / wide, 5.2 / math.max(1, high - low)), (low + high) / 2
end

local function semitones(n: number): number
	return 2 ^ (n / 12)
end

-- The show ---------------------------------------------------------------------------

local tapTarget: GuiButton? = nil

local function playOne(reward: Progression.Reward, onDone: () -> ())
	local player = Players.LocalPlayer
	local playerGui = player and player:FindFirstChildOfClass("PlayerGui")
	if not playerGui then
		onDone()
		return
	end
	local tier, color, prizeName, rarityName = tierOf(reward)
	local taps = BoxShow.tapsFor(tier)
	local power = tier / 4
	local calm = Motion.reduced()
	local won = if reward.kind == "ride" then Vehicles.get(reward.id) else nil
	local recolor = if won and won.recolorOf then won else nil
	local repaints = recolor ~= nil and not calm -- with Reduced Motion it's there from the start
	if recolor and calm then
		prizeName, rarityName = recolor.name, `{rarityName} RECOLOR`
	end

	local gui = Instance.new("ScreenGui")
	gui.Name = "BoxOpening"
	gui.DisplayOrder = 25
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = playerGui

	local shade = Instance.new("TextButton")
	shade.Name = "Tap"
	shade.Size = UDim2.fromScale(1, 1)
	shade.BackgroundColor3 = Color3.fromRGB(2, 3, 8)
	shade.BackgroundTransparency = 1
	shade.AutoButtonColor = false
	shade.Text = ""
	shade.Parent = gui
	-- It fills the screen, so no frame round it when a controller has it selected.
	local noFrame = Instance.new("Frame")
	noFrame.BackgroundTransparency = 1
	noFrame.Parent = shade
	shade.SelectionImageObject = noFrame
	tapTarget = shade

	local function stageFrame(z: number): Frame
		local f = square(gui, z)
		f.Size = UDim2.fromScale(1, 1)
		f.BackgroundTransparency = 1
		local keep = Instance.new("UIAspectRatioConstraint")
		keep.Parent = f
		return f
	end
	local back = stageFrame(2) -- light behind the crate
	local front = stageFrame(4) -- sparks and words in front of it

	local viewport = Instance.new("ViewportFrame")
	viewport.Size = UDim2.fromScale(1, 1)
	viewport.BackgroundTransparency = 1
	viewport.Ambient = Color3.fromRGB(125, 125, 145)
	viewport.LightColor = WHITE
	viewport.LightDirection = Vector3.new(-0.5, -1, -0.6)
	viewport.ZIndex = 3
	viewport.Parent = gui
	local world = Instance.new("WorldModel")
	world.Parent = viewport
	local camera = Instance.new("Camera")
	camera.FieldOfView = FOV
	camera.Parent = viewport
	viewport.CurrentCamera = camera

	local flash = square(gui, 6)
	flash.Size = UDim2.fromScale(1, 1)
	flash.BackgroundTransparency = 1

	local setPool = softGlow(back, 1, 0.22, 0.66) -- light on the floor under the crate
	local setGlow = softGlow(back, 1, 1, 0.5)
	local rays = buildRays(back, tier)
	local title = label(front, "LOOT BOX", 0.13, 0.7, 0.07, Theme.text)
	local hint = label(front, "TAP TO OPEN", 0.935, 0.7, 0.05, Theme.text)
	Motion.pop(title, 0.3)
	local hintPulse = Motion.loop(Motion.scaleOf(hint), 0.5, { Scale = 1.1 })
	if not calm then
		hintPulse:Play()
	end

	local crate: Crate? = buildCrate(world)
	local sparks: { Spark } = {}
	local shake = Shake.new()

	local t = if calm then BoxShow.DROP + 1 else 0 -- seconds since the crate appeared
	local landed = calm
	local tap = 0
	local tapped = 10 -- seconds since the last tap
	local charge = 0 -- 0..1 through the wind-up after the last tap
	local burstT = -1 -- seconds since the burst, or -1
	local closing = -1 -- seconds since it was dismissed, or -1
	local closable = false
	local glow = 0 -- how much light is showing, eased
	local tint = WHITE
	local distance = 23
	local flashLeft = 0
	local moteWait = 0
	local confettiLeft = 0

	if won then
		RideModels.load(won.id, true)
	end
	if recolor then
		RideModels.load(recolor.recolorOf :: string, true)
	end
	local ride: BikeView.BikeView? = nil
	local rideColors: { Color3 } = {}
	-- A recolor: its paint, and where each part is from nose (0) to tail (1).
	local newColors: { Color3 }? = nil
	local rideAlong: { number } = {}
	local before: BikeView.BikeView? = nil -- a smooth recolor: the same ride in its ordinary paint
	local rideFit, rideMiddle = 1, 0
	local rideScale, rideLight = -1, -1
	local shards: { Part } = {}
	local amount: TextLabel? = nil
	local nameLabel: TextLabel? = nil
	local rarityLabel: TextLabel? = nil
	local cues: { { at: number, run: () -> () } } = {}

	-- Effects -------------------------------------------------------------------------

	local function spark(kind: SparkKind, x: number, y: number, vx: number, vy: number, life: number, size: number, c: Color3)
		if calm or #sparks >= MAX_SPARKS then
			return
		end
		local f = square(front, if kind == "mote" then 1 else 4)
		f.BackgroundColor3 = c
		if kind == "mote" then
			f.Rotation = 45
		end
		local s: Spark = {
			frame = f,
			kind = kind,
			x = x,
			y = y,
			vx = vx,
			vy = vy,
			age = 0,
			life = life,
			size = size,
			spin = 3 + math.random() * 5,
		}
		stepSpark(s, 0)
		table.insert(sparks, s)
	end

	local function burstSparks(n: number, speed: number, life: number, y: number)
		for _ = 1, n do
			local a = math.random() * math.pi * 2
			local v = speed * (0.35 + math.random() * 0.8)
			local c = if math.random() < 0.35 then WHITE else tint
			local r = 0.06 + math.random() * 0.05
			spark(
				"streak",
				math.cos(a) * r,
				y + math.sin(a) * r,
				math.cos(a) * v,
				math.sin(a) * v,
				life * (0.6 + math.random() * 0.5),
				0.004 + math.random() * 0.004,
				c
			)
		end
	end

	local function paper(x: number, y: number, vx: number, vy: number)
		local pick = math.random(1, 3)
		local c = if pick == 1 then WHITE elseif pick == 2 then color else color:Lerp(WHITE, 0.45)
		spark("paper", x, y, vx, vy, 2.2 + math.random(), 0.012 + math.random() * 0.012, c)
	end

	-- A ring of light that races outward.
	local function wave(size: number, seconds: number, thickness: number, c: Color3)
		if calm then
			return
		end
		local f = square(back, 3)
		f.Size = UDim2.fromScale(0.12, 0.12)
		f.BackgroundTransparency = 1
		round(f)
		local stroke = Instance.new("UIStroke")
		stroke.Color = c
		stroke.Thickness = thickness
		stroke.Parent = f
		local info = TweenInfo.new(seconds, Enum.EasingStyle.Quart, Enum.EasingDirection.Out)
		Motion.tween(f, info, { Size = UDim2.fromScale(size, size) })
		Motion.tween(stroke, info, { Transparency = 1, Thickness = 0 })
		task.delay(seconds, function()
			f:Destroy()
		end)
	end

	local function flashScreen(c: Color3, strength: number)
		if not calm then
			flash.BackgroundColor3 = c
			flashLeft = strength
		end
	end

	local function jolt(strength: number)
		if not calm then
			Shake.add(shake, strength)
		end
	end

	-- The burst and the prize ------------------------------------------------------------

	local function showPrize()
		if reward.kind == "ride" then
			-- Smooth, if the models were made while the box was being opened. A recolor needs
			-- both paints for its change of colour.
			local base = if recolor then recolor.recolorOf else nil
			local sweep = base ~= nil and not calm
			local smooth = RideModels.get(reward.id) ~= nil and (not sweep or RideModels.get(base :: string) ~= nil)
			local build: BikeView.Build = if smooth then "auto" else "blocks"
			local view = BikeView.new(false, reward.id, world, build)
			for i, p in view.parts do
				rideColors[i] = p.Color
			end
			if base and sweep then
				-- The ordinary ride is built from the same parts, so its paint can be read off one.
				newColors = rideColors
				rideColors = {}
				local plain = BikeView.new(false, base, world, build)
				local back, nose = math.huge, -math.huge
				for i, p in plain.parts do
					rideColors[i] = p.Color
					back = math.min(back, plain.offsets[i].X)
					nose = math.max(nose, plain.offsets[i].X)
				end
				for i in plain.parts do
					rideAlong[i] = (nose - plain.offsets[i].X) / math.max(1, nose - back)
				end
				if smooth then
					before = plain -- paint is part of a smooth model, so its pieces are swapped one by one
				else
					BikeView.destroy(plain)
				end
			end
			rideFit, rideMiddle = fitRide(view)
			ride = view
			table.insert(cues, {
				at = 0.55,
				run = function()
					nameLabel = label(front, prizeName, 0.79, 1.2, 0.085, Theme.text, color)
					Motion.pop(nameLabel, 2.2)
					Sfx.play("flip", semitones(5), 0.8)
				end,
			})
			table.insert(cues, {
				at = 0.75,
				run = function()
					rarityLabel = label(front, rarityName, 0.72, 0.6, 0.048, color, PANEL)
					Motion.pop(rarityLabel, 0.2)
				end,
			})
			-- What you actually got, where the title was.
			local dup = reward.duplicate
			local got = if dup
				then `YOU ALREADY HAVE IT:  +{dup} SHARDS`
				elseif recolor then "NEW RECOLOR!  IT'S IN YOUR INVENTORY"
				else "NEW RIDE!  IT'S IN YOUR INVENTORY"
			table.insert(cues, {
				at = if repaints then BoxShow.RECOLOR_AT + BoxShow.RECOLOR_SECONDS + 0.3 else 1,
				run = function()
					Motion.pop(label(front, got, 0.13, 1.1, 0.05, if dup then SHARD_COLOR else Theme.text, PANEL), 0.2)
				end,
			})
			if recolor and repaints then
				local newName, newTint = recolor.name, rgb(recolor.rims or recolor.accent)
				table.insert(cues, {
					at = BoxShow.RECOLOR_AT,
					run = function()
						Sfx.play("phaseStart", semitones(4), 0.8)
					end,
				})
				table.insert(cues, {
					at = BoxShow.RECOLOR_AT + BoxShow.RECOLOR_SECONDS * 0.7,
					run = function()
						-- The light behind it changes with the paint.
						tint = newTint
						wave(1.5, 0.8, 12, tint)
						flashScreen(tint, 0.25)
						jolt(0.3)
						burstSparks(26, 1.2, 0.8, 0)
						Sfx.play("perfect", semitones(3), 0.9)
						local l, r = nameLabel, rarityLabel
						if l and r then
							l.Text = newName
							local edge = l:FindFirstChildOfClass("UIStroke") :: UIStroke?
							if edge then
								edge.Color = tint
							end
							r.Text = `{rarityName} RECOLOR`
							Motion.pop(l, 1.6)
							Motion.pop(r, 1.6)
						end
					end,
				})
			end
			-- One diamond per rarity step, chiming upwards.
			for i = 1, tier do
				table.insert(cues, {
					at = 0.8 + 0.12 * i,
					run = function()
						local pip = square(front, 5)
						pip.Position = UDim2.fromScale(0.5 + (i - (tier + 1) / 2) * 0.045, 0.86)
						pip.Size = UDim2.fromScale(0.02, 0.02)
						pip.Rotation = 45
						pip.BackgroundColor3 = color
						Motion.pop(pip, 2.6)
						Sfx.play("chime", semitones(i * 3 - 3), 0.6)
					end,
				})
			end
		else
			for _ = 1, math.min(reward.amount, MAX_SHARDS) do
				table.insert(shards, part(world, Vector3.new(0.01, 0.01, 0.01), SHARD_COLOR, true))
			end
			local l = label(front, "", 0.485, 0.6, 0.17, Theme.text, color)
			amount = l
			Motion.pop(l, 0.2)
			table.insert(cues, {
				at = 0.55,
				run = function()
					Motion.pop(label(front, rarityName, 0.79, 0.8, 0.07, color, PANEL), 1.8)
				end,
			})
			table.insert(cues, {
				at = BoxShow.COUNT_FROM + BoxShow.COUNT_SECONDS,
				run = function()
					Motion.pop(l, 1.35)
					Sfx.play("chime", 1, 0.9)
				end,
			})
		end
		table.insert(cues, {
			at = if repaints then BoxShow.RECOLOR_SETTLE else BoxShow.SETTLE[tier] or 1,
			run = function()
				closable = true
				hint.Text = "TAP TO CLOSE"
			end,
		})
	end

	local function burst()
		burstT = 0
		tint = color
		-- Legendary and up go fully white for an instant before their colour.
		flashScreen(if tier >= 4 then WHITE else color:Lerp(WHITE, 0.4), 0.4 + 0.5 * power)
		jolt(0.45 + 0.5 * power)
		distance = 17
		wave(1.1 + 0.6 * power, 0.55 + 0.2 * power, 6 + 6 * power, WHITE)
		if tier >= 2 then
			wave(0.8 + 0.9 * power, 0.9 + 0.3 * power, 14, color)
		end
		burstSparks(16 + 12 * tier, 0.9 + 1.1 * power, 0.6 + 0.35 * power, 0)
		if tier >= 3 then
			for _ = 1, 8 * tier do
				local a = -math.pi / 2 + (math.random() - 0.5) * 1.9
				local v = 1.1 + math.random() * 1.1
				paper(0, 0, math.cos(a) * v, math.sin(a) * v)
			end
		end
		-- Legendary and up: confetti keeps falling for a while.
		confettiLeft = if tier >= 4 then 2.5 else 0
		Sfx.play(`land{math.clamp(tier, 1, 4)}`, 1, 1) -- land4 is the biggest there is
		if tier >= 2 then
			Sfx.play("perfect", 1, 0.5 + 0.5 * power)
		end
		showPrize()
	end

	-- After the last tap.
	local function wind()
		hint.Text = ""
		if calm then
			burst()
		else
			charge = 0.0001
			Sfx.play("phaseStart", 1 + 0.15 * (4 - tier), 0.9)
		end
	end

	-- Input --------------------------------------------------------------------------------

	shade.Activated:Connect(function()
		if closing >= 0 or not landed then
			return
		end
		if closable then
			closing = 0
			return
		end
		if burstT >= 0 or charge > 0 then
			return
		end
		tap += 1
		tapped = 0
		local k = tap / taps
		if tap == 1 then
			title.Text = ""
		end
		local before = BoxShow.hint(tier, tap - 1)
		local shown = BoxShow.hint(tier, tap)
		tint = tierColor(shown, color)
		burstSparks(4 + math.floor(8 * k), 0.4 + 0.4 * k, 0.4, -0.06)
		wave(0.55 + 0.25 * k, 0.4, 3, tint)
		jolt(0.2 + 0.2 * k)
		Sfx.play("flip", semitones(tap * 3 - 3), 0.9)
		if tap > 1 and shown > before then
			-- The light just stepped up a rarity: make sure it's noticed.
			wave(1.1, 0.6, 10, tint)
			flashScreen(tint, 0.22)
			Sfx.play("chime", semitones(shown * 3), 0.8)
		end
		if tap >= taps then
			wind()
			return
		end
		hint.Text = if tap == taps - 1 then "ONE MORE!" else "AGAIN!"
	end)

	-- Every frame ---------------------------------------------------------------------------

	local conn: RBXScriptConnection

	local function finish()
		conn:Disconnect()
		hintPulse:Cancel()
		local v = ride
		if v then
			BikeView.destroy(v)
		end
		gui:Destroy()
		onDone()
	end

	local function drawCrate(c: Crate, dt: number)
		if burstT < 0 and not landed and t >= BoxShow.DROP then
			landed = true
			jolt(0.45)
			wave(0.8, 0.45, 4, TRIM)
			for i = 1, 12 do
				local side = if i % 2 == 0 then 1 else -1
				spark("streak", side * 0.12, 0.13, side * (0.3 + math.random() * 0.6), -math.random() * 0.25, 0.45, 0.005, METAL)
			end
			Sfx.play("land1", 0.8, 0.8)
		end
		local now = if calm then BoxShow.DROP + 1.2 else t
		local p = BoxShow.crate(tier, now, tap, if calm then 10 else tapped, if burstT >= 0 and not calm then 1 else charge)
		local x = 0
		if charge > 0 and burstT < 0 then
			-- Trembles harder and harder as it winds up.
			x = (0.03 + 0.06 * power) * charge * math.sin(t * 71)
		end
		local base = CFrame.new(x, FLOOR + p.y, 0) * CFrame.Angles(0, p.yaw, 0)
		if burstT < 0 then
			for i, wall in c.walls do
				pose(wall, wallPivot(base, i, p.wide, 0), p.wide, p.tall, 1)
			end
			pose(c.floor, base, p.wide, p.tall, 1)
			pose(
				c.lid,
				base * CFrame.new(0, H * p.tall + p.gap, 0) * CFrame.Angles(0, 0, p.lidTilt),
				p.wide,
				p.tall,
				1
			)
			-- The light inside swells up into the gap under the lid.
			local tall = H * p.tall + p.gap * 0.8
			c.core.Size = Vector3.new((W - 0.8) * p.wide, tall, (W - 0.8) * p.wide)
			c.core.CFrame = base * CFrame.new(0, tall / 2, 0)
			c.core.Color = tint:Lerp(WHITE, 0.45)
			local pulse = 0.85 + 0.15 * math.sin(t * (5 + 12 * charge))
			local lit = TRIM:Lerp(tint, math.min(1, glow * 1.6) * pulse)
			for _, g in c.glows do
				g.Color = lit:Lerp(WHITE, 0.6 * charge)
			end
			return
		end
		c.core.Size = Vector3.new(0.01, 0.01, 0.01)
		local w = BoxShow.wall(tier, burstT)
		if calm or w.fade >= 1 then
			destroyCrate(c)
			crate = nil
			return
		end
		for i, wall in c.walls do
			-- Each wall tumbles a little differently, so it doesn't look stamped.
			local own = 1 + 0.12 * ((i * 2) % 3 - 1)
			local pivot = wallPivot(base, i, p.wide, w.x * own) * CFrame.new(0, w.y * own, 0)
			pose(wall, pivot * CFrame.Angles(w.turn * own, 0, 0), p.wide, p.tall, 1 - w.fade)
		end
		pose(c.floor, base * CFrame.new(0, w.y - 3 * burstT, 0), p.wide, p.tall, 1 - w.fade)
		local l = BoxShow.lid(tier, burstT)
		pose(
			c.lid,
			base * CFrame.new(l.x, H * p.tall + l.y, 0) * CFrame.Angles(l.turn * 0.6, l.turn * 0.2, -l.turn),
			p.wide,
			p.tall,
			1 - l.fade
		)
	end

	local function drawPrize(out: number)
		local view = ride
		if view then
			local p = BoxShow.ride(tier, burstT)
			if calm then
				p = { scale = 1, y = 0, yaw = 0, light = 0 }
			end
			local scale = math.max(0.01, p.scale * rideFit * out)
			if scale ~= rideScale then
				rideScale = scale
				BikeView.setScale(view, scale)
				if before then
					BikeView.setScale(before, scale)
				end
			end
			if p.light ~= rideLight then
				rideLight = p.light
				for i, q in view.parts do
					q.Color = rideColors[i]:Lerp(WHITE, p.light)
				end
			end
			local new = newColors
			local plain = before
			if plain then
				local done = true
				for i, q in view.parts do
					local turned = burstT >= BoxShow.RECOLOR_AT and BoxShow.repaint(rideAlong[i], burstT) >= 0.5
					done = done and turned
					q.Transparency = if turned then view.baseTransparency[i] else 1
					plain.parts[i].Transparency = if turned then 1 else plain.baseTransparency[i]
				end
				if done then
					BikeView.destroy(plain)
					before = nil
					newColors = nil
				end
			elseif new and burstT >= BoxShow.RECOLOR_AT then
				for i, q in view.parts do
					local mix, hot = BoxShow.repaint(rideAlong[i], burstT)
					q.Color = rideColors[i]:Lerp(new[i], mix):Lerp(WHITE, hot)
				end
				if burstT > BoxShow.RECOLOR_AT + BoxShow.RECOLOR_SECONDS + 0.4 then
					for i, q in view.parts do
						q.Color = new[i]
					end
					rideColors = new
					newColors = nil
				end
			end
			local at = CFrame.new(0, p.y, 0) * CFrame.Angles(0, p.yaw, 0) * CFrame.new(0, -rideMiddle * scale, 0)
			BikeView.placeStatic(view, at)
			if before then
				BikeView.placeStatic(before, at)
			end
		end
		for i, s in shards do
			local x, y, z, scale = BoxShow.shard(i, #shards, if calm then 5 else burstT)
			s.Size = Vector3.new(0.9, 1.5, 0.4) * math.max(0.01, scale * out * 0.8)
			s.CFrame = CFrame.new(x, y, z) * CFrame.Angles(0, burstT * 2.2 + i, math.pi / 4)
		end
		local l = amount
		if l and reward.kind == "shards" then
			local n = UiMotion.countAt(0, reward.amount, burstT - BoxShow.COUNT_FROM, BoxShow.COUNT_SECONDS)
			l.Text = if calm then `+{reward.amount}` elseif burstT < BoxShow.COUNT_FROM then "" else `+{n}`
		end
	end

	conn = RunService.RenderStepped:Connect(function(dt)
		t += dt
		tapped += dt
		if charge > 0 and burstT < 0 then
			charge = math.min(1, charge + dt / (BoxShow.CHARGE[tier] or 0.5))
			jolt(dt * (1.8 + 0.5 * power) * charge)
			if charge >= 1 then
				burst()
			end
		elseif burstT >= 0 then
			burstT += dt
			for i = #cues, 1, -1 do
				if burstT >= cues[i].at then
					local cue = table.remove(cues, i)
					if cue then
						cue.run()
					end
				end
			end
		end
		local out = 1 -- everything shrinks and fades on the way out
		if closing >= 0 then
			closing += dt
			out = 1 - math.clamp(closing / 0.22, 0, 1)
			if out <= 0 or calm then
				finish()
				return
			end
			front.Visible = false
		end

		-- Light: a bit more with every tap, a lot while winding up, sucked back in just
		-- before the burst, then steady behind the prize.
		local clench = math.clamp((charge - 0.82) / 0.18, 0, 1)
		local want = 0.1 + 0.45 * tap / taps + 0.5 * charge
		if burstT >= 0 then
			want = 0.65 + 0.35 * power
		elseif clench > 0 then
			want = 0.25
		end
		glow = UiMotion.approach(glow, want, if clench > 0 then 18 else 9, dt)
		local kick = if burstT >= 0 then math.exp(-4 * burstT) else 0
		setGlow(tint, (glow + kick) * out, (0.35 + 0.75 * glow + 0.6 * kick) * (0.5 + 0.5 * out))
		setPool(tint, if burstT >= 0 then 0 else glow * 0.9, 0.75 + 0.3 * glow)
		local beam = if burstT >= 0 then 0.16 + 0.2 * power + 0.3 * kick else 0.22 * math.max(0, glow - 0.2)
		for _, r in rays.beams do
			r.BackgroundColor3 = tint
			r.BackgroundTransparency = 1 - beam * out
		end
		if not calm then
			rays.holders[1].Rotation += dt * (10 + 8 * tier + 140 * charge * (1 - math.min(1, math.max(0, burstT) * 2)))
			rays.holders[2].Rotation -= dt * (7 + 5 * tier)
		end
		local dark = math.min(1, t / 0.3) * out
		shade.BackgroundTransparency = 1 - dark * (0.8 + 0.12 * charge)
		flashLeft = math.max(0, flashLeft - dt * (1.4 + 2.5 * flashLeft))
		flash.BackgroundTransparency = 1 - flashLeft

		-- Motes stream into the crate while it winds up.
		if charge > 0 and burstT < 0 and clench <= 0 then
			moteWait -= dt
			while moteWait <= 0 do
				moteWait += 0.045 - 0.007 * tier
				local a = math.random() * math.pi * 2
				local r = 0.4 + math.random() * 0.3
				spark("mote", math.cos(a) * r, math.sin(a) * r, 0, 0, 0.35 + math.random() * 0.15, 0.007 + math.random() * 0.007, tint:Lerp(WHITE, math.random() * 0.6))
			end
		end
		if confettiLeft > 0 and burstT > 0.5 then
			confettiLeft -= dt
			if math.random() < dt * 26 then
				paper((math.random() - 0.5) * 1.7, -0.55, 0, 0.1)
			end
		end
		for i = #sparks, 1, -1 do
			local s = sparks[i]
			stepSpark(s, dt)
			if s.age >= s.life then
				s.frame:Destroy()
				sparks[i] = sparks[#sparks]
				sparks[#sparks] = nil
			end
		end

		-- Camera: leans in with every tap, thrown back by the burst.
		local near = if burstT >= 0 then 22 else 21.5 - 2.5 * tap / taps - 1.5 * charge
		distance = if calm then 22 else UiMotion.approach(distance, near, if burstT >= 0 then 5 else 8, dt)
		local size = viewport.AbsoluteSize
		-- On a tall screen, back off until the prize fits across it.
		local d = distance * math.max(1, 0.85 * size.Y / math.max(1, size.X))
		local sx, sy, roll = Shake.step(shake, dt)
		camera.CFrame = CFrame.lookAt(Vector3.new(sx, d * CAMERA_UP + sy, d), Vector3.new(sx, sy, 0)) * CFrame.Angles(0, 0, roll)

		local c = crate
		if c then
			drawCrate(c, dt)
		end
		if burstT >= 0 then
			drawPrize(out)
		end
	end)
end

-- What a tap goes to, for a controller.
function BoxOpening.target(): GuiButton?
	return tapTarget
end

local function pump()
	if playing then
		return
	end
	local nextReward = table.remove(queue, 1)
	if not nextReward then
		return
	end
	playing = true
	playOne(nextReward.reward, function()
		playing = false
		tapTarget = nil
		if nextReward.onClosed then
			nextReward.onClosed()
		end
		pump()
	end)
end

-- Shows a box opening for `reward`; several in a row play one after another. `onClosed`
-- runs when this one is off the screen.
function BoxOpening.play(reward: Progression.Reward, onClosed: (() -> ())?)
	table.insert(queue, { reward = reward, onClosed = onClosed })
	pump()
end

function BoxOpening.isOpen(): boolean
	return playing
end

return BoxOpening
