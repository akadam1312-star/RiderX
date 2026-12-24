--!strict
-- The bike's look: a cyan neon frame and rider on two ring wheels.
-- Also owns the bike's effects: subtle cyan flip outlines, a white outline burst on a
-- perfect landing, white flames round the wheels at 3+ flips in a chain (the wheels
-- themselves keep their dim glow), phase shimmer (mythics turn into a
-- spirit instead, shared/PhaseSpirit) and the crash break-apart.
-- Used for both the player and the ghost.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Graphics = require("./Graphics")
local Theme = require("./Theme")
local HeadWobble = require(ReplicatedStorage.Shared.HeadWobble)
local Impact = require(ReplicatedStorage.Shared.Impact)
local Outline = require(ReplicatedStorage.Shared.Outline)
local PhaseSpirit = require(ReplicatedStorage.Shared.PhaseSpirit)
local SpiritAura = require(ReplicatedStorage.Shared.SpiritAura)
local Vehicles = require(ReplicatedStorage.Shared.Vehicles)
local WheelFire = require(ReplicatedStorage.Shared.WheelFire)
local World = require("./World")

-- A piece of a head: the neck it wobbles about, and for drivers how much room they have.
type HeadPart = { neck: Vector2, room: Vehicles.Room? }

-- One straight stroke of the ride's outline, in body space.
type Edge = { cf: CFrame, len: number }

type Shell = {
	parts: { BasePart },
	edges: { Edge },
	born: number,
	maxScale: number,
	lifetime: number,
	startTransparency: number,
}

-- A faint outline left behind while phasing; a few are reused round-robin.
type Echo = { parts: { BasePart }, born: number, anchor: CFrame }

type Debris = {
	part: BasePart,
	velocity: Vector3,
	spin: Vector3,
}

-- Wheel fire, per wheel: a burning band hugging the back of the rim, flame tongues
-- streaming back off it (an outer soft layer and a bright core), embers, and a
-- short trail of puffs left behind. shared/WheelFire says which way the air blows
-- them; this file draws it.
type Flame = { wheel: number, index: number, left: WedgePart, right: WedgePart, core: boolean, tip: boolean }
type Band = { wheel: number, index: number, part: BasePart }
type Ember = { wheel: number, index: number, part: BasePart }

export type BikeView = {
	model: Model,
	home: Instance,
	isGhost: boolean,
	vehicleId: string,
	baseTransparency: { number },
	paint: { Color3 }, -- each part's own colour
	paintBright: { number }, -- and how bright that is, 0..1
	white: Color3, -- the white of its fire and perfect-landing outline, softer on bright rides
	glowFlash: number, -- the screen flash the paint is turned down for
	wheelRadii: { number },
	parts: { BasePart },
	offsets: { CFrame }, -- body-space CFrame for each part (wheels re-computed per frame)
	outlineParts: { number }, -- indices of the parts that make up the outline
	outlineEdges: { Edge }?, -- the ride's silhouette as thin strokes, made on first pop
	wheelParts: { BasePart },
	wheelAxles: { Vector3 },
	wheelSpokes: { BasePart },
	spokeOf: { [number]: number }, -- part index -> spoke index
	spokeWheel: { number }, -- wheel index of each spoke
	spokeAt: { Vector3 }, -- centre of each spoke
	spokeAngle: { number }, -- resting angle of each spoke
	speedX: number, -- smoothed world velocity, for which way flames stream
	speedY: number,
	wheelSpin: number,
	lastX: number,
	flames: { Flame },
	bands: { Band },
	embers: { Ember },
	flameParts: { BasePart },
	flamesLit: boolean,
	fire: WheelFire.State,
	trailParts: { BasePart }, -- WheelFire puffs, wheel by wheel
	trailShown: boolean,
	shells: { Shell },
	spareShells: { { BasePart } }, -- outline strokes of shells that are done, to use again
	echoes: { Echo }, -- phase afterimages (made on first phase)
	nextEcho: number,
	echoAt: number, -- when the last afterimage was dropped
	debris: { Debris }?,
	debrisAge: number, -- seconds since the crash
	bodyParts: number, -- the first this many parts are the body; the rest are wheels
	dip: number, -- how far the body has sunk onto its wheels, studs
	dipSpeed: number,
	pivot: CFrame,
	cframes: { CFrame }, -- reused buffer for BulkMoveTo
	scale: number, -- drawn size (win animations grow the ride); physics never sees it
	baseSizes: { Vector3 },
	headParts: { [number]: HeadPart },
	spirit: PhaseSpirit.State?, -- mythic rides: what they turn into while phasing
	spiritParts: { BasePart }, -- its strokes, made on the first phase
	aura: SpiritAura.State?, -- and what drifts off that
	auraParts: { BasePart },
	auraShown: boolean,
	spiritColors: { [PhaseSpirit.Tint]: Color3 },
	spiritShown: boolean,
	veil: number, -- 0..1: how far a mythic's body has faded into its spirit
	glowing: { [number]: boolean }, -- the parts that stay lit when it does
	outlineZ: number, -- flip outlines float just in front of the ride
	head: HeadWobble.State,
	lastY: number,
	lastAngle: number,
	moved: boolean,
}

local BikeView = {}

local R = Config.Bike.wheelRadius
local WHEEL_TURN = CFrame.Angles(0, math.pi / 2, 0) -- cylinder axis X -> Z
local SHELL_LIFETIME = 0.45
local SHELL_STAGGER = 0.07
local MAX_SHELLS_PER_FLIP = 3
local ECHO_COUNT = 4 -- phase afterimages alive at once
local ECHO_EVERY = 0.06 -- seconds between afterimages
local ECHO_LIFETIME = ECHO_COUNT * ECHO_EVERY
local ECHO_TRANSPARENCY = 0.55 -- at birth; fades to gone
-- A mythic's body fades into the dark while its eyes, gills or horns stay lit, with a soft
-- band of light running back along it: smooth, where other rides flicker.
local VEIL = 0.72 -- how see-through the body gets
local VEIL_IN = 7 -- per second
local VEIL_OUT = 14 -- back to solid quickly: you can crash again
local VEIL_BAND = 1.5 -- studs, half the width of the band of light
local VEIL_SPEED = 13 -- studs a second
local DIP_STIFF = 420 -- suspension: down and back up in about a sixth of a second
local DIP_DAMP = 20
local DIP_MAX = 0.24 -- studs; the belly rides 0.3 off the ground
-- A crash hangs for a moment before the pieces fly.
local CRASH_HANG = 0.1 -- seconds of near stillness
local CRASH_RAMP = 0.3 -- then this long to get back to full speed
local CRASH_SLOW = 0.08
local OUTLINE_WIDTH = 0.07 -- flip outline stroke: slim, clean lines
local OUTLINE_GAP = 0.1 -- how far in front of the ride they float
local FLAME_TONGUES = 6
local FLAME_BAND = 9 -- pieces in the burning band round the rim
local FLAME_EMBERS = 5
local RIM_SEGMENTS = 18
local TAU = 2 * math.pi
local HALF_PI = math.pi / 2

local function newPart(model: Model, name: string, size: Vector3, color: Color3, shape: Enum.PartType?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = Enum.Material.Neon
	p.Color = color
	p.Size = size
	if shape then
		p.Shape = shape
	end
	p.Parent = model
	return p
end

local function addPart(view: BikeView, part: BasePart, offset: CFrame, outline: boolean)
	table.insert(view.parts, part)
	table.insert(view.offsets, offset)
	table.insert(view.cframes, offset)
	table.insert(view.baseSizes, part.Size)
	if outline then
		table.insert(view.outlineParts, #view.parts)
	end
end

-- Depth (into the screen) of each layer: wheels in front of everything so wheel
-- arches sit behind them, riders and drivers in front of the body.
local BODY_DEPTH = 1.1
local RIDER_DEPTH = 1.25
local WHEEL_DEPTH = 1.4
-- Rides are painted in layers (Shape.layer, Vehicles.layerDepth), each a little deeper than
-- the one before, and all behind the wheels.
local TREAD_INSET = 0.06 -- white rim left showing at each side of a car's tyre
local TYRE_WIDTH = 0.28 -- width of a car's tyre, as a share of the whole car's

local DARK = Color3.fromRGB(18, 18, 22)
local LIGHT = Color3.fromRGB(225, 235, 235)
local LIGHT_DIM = 0.95 -- headlights on bright rides
local GLASS = Color3.fromRGB(40, 90, 110)
local RIDER = Color3.fromRGB(150, 160, 165) -- dim: the rider shouldn't outshine the track
local SUIT = Color3.fromRGB(95, 104, 112)
local VISOR = Color3.fromRGB(25, 50, 62)
local SCREEN = Color3.fromRGB(30, 58, 72)
local TAIL = Color3.fromRGB(235, 45, 45)
local WHITE = Color3.new(1, 1, 1)
local BLACK = Color3.new(0, 0, 0)

local function rgb(c: { number }): Color3
	return Color3.fromRGB(c[1], c[2], c[3])
end

local function wheelDepthOf(wide: number?): number
	return if wide then Vehicles.trackWidth(wide) else WHEEL_DEPTH
end

-- Builds the ride `vehicleId` (see shared/Vehicles). `parent` defaults to the workspace;
-- the shop passes a ViewportFrame's WorldModel for previews.
function BikeView.new(isGhost: boolean, vehicleId: string?, parent: Instance?): BikeView
	local spec = Vehicles.get(vehicleId or Vehicles.STARTER_ID) or (Vehicles.get(Vehicles.STARTER_ID) :: Vehicles.Vehicle)
	local model = Instance.new("Model")
	model.Name = if isGhost then "GhostBike" else "Bike"
	local view: BikeView = {
		model = model,
		home = parent or workspace,
		isGhost = isGhost,
		vehicleId = spec.id,
		parts = {},
		offsets = {},
		baseTransparency = {},
		paint = {},
		paintBright = {},
		white = WHITE,
		glowFlash = 0,
		outlineParts = {},
		outlineEdges = nil,
		spirit = nil,
		aura = nil,
		auraParts = {},
		auraShown = false,
		spiritParts = {},
		spiritColors = {},
		spiritShown = false,
		veil = 0,
		glowing = {},
		outlineZ = wheelDepthOf(spec.wide) / 2 + OUTLINE_GAP,
		wheelParts = {},
		wheelAxles = {},
		wheelSpokes = {},
		spokeOf = {},
		spokeWheel = {},
		spokeAt = {},
		spokeAngle = {},
		speedX = 0,
		speedY = 0,
		wheelSpin = 0,
		wheelRadii = {},
		lastX = 0,
		flames = {},
		bands = {},
		embers = {},
		flameParts = {},
		flamesLit = false,
		fire = WheelFire.new(0),
		trailParts = {},
		trailShown = false,
		shells = {},
		spareShells = {},
		echoes = {},
		nextEcho = 1,
		echoAt = 0,
		debris = nil,
		debrisAge = 0,
		bodyParts = 0,
		dip = 0,
		dipSpeed = 0,
		pivot = CFrame.new(),
		cframes = {},
		scale = 1,
		baseSizes = {},
		headParts = {},
		head = HeadWobble.new(),
		lastY = 0,
		lastAngle = 0,
		moved = false,
	}
	-- White and very bright rides are turned down so they don't outglow everything else. The
	-- tones below all follow, so panels keep their contrast. Headlights stay the brightest
	-- part, but just under where the bloom starts; so do the white effects drawn on the ride.
	local bodyGlow = Vehicles.glowScale(spec.body)
	local accentGlow = if bodyGlow < 1 then Vehicles.glowScale(spec.accent) else 1 -- trim on a dim ride is fine
	view.white = BLACK:Lerp(WHITE, bodyGlow)
	local function body(toward: Color3, amount: number): Color3
		return BLACK:Lerp(rgb(spec.body):Lerp(toward, amount), bodyGlow)
	end
	local function accent(toward: Color3, amount: number): Color3
		return BLACK:Lerp(rgb(spec.accent):Lerp(toward, amount), accentGlow)
	end
	local colors: { [Vehicles.ColorKey]: Color3 } = {
		body = body(WHITE, 0),
		accent = accent(WHITE, 0),
		dark = DARK,
		light = if bodyGlow < 1 then BLACK:Lerp(LIGHT, LIGHT_DIM) else LIGHT,
		glass = GLASS,
		rider = RIDER,
		suit = SUIT,
		visor = VISOR,
		shade = body(BLACK, 0.45),
		shine = body(WHITE, 0.35),
		top = body(WHITE, 0.14),
		front = body(BLACK, 0.2),
		screen = SCREEN,
		shadeAccent = accent(BLACK, 0.3),
		tail = TAIL,
		glow = accent(BLACK, 0.35),
	}

	-- A spirit takes its colours from its ride, so a repainted ride has one to match.
	if spec.spirit and not isGhost then
		local function share(c: Color3): { number }
			return { c.R, c.G, c.B }
		end
		local look = PhaseSpirit.palette(share(rgb(spec.body)), share(colors.accent))
		for tint, c in look.colors do
			view.spiritColors[tint] = Color3.new(c[1], c[2], c[3])
		end
		view.spirit = PhaseSpirit.new(spec.spirit, look.solid, look.density)
		view.aura = SpiritAura.new()
	end

	local wide = spec.wide or 1
	local wheelDepth = wheelDepthOf(spec.wide)
	local seeThrough = spec.seeThrough or 0
	for i, shape in spec.shapes do
		local firstPart = #view.parts + 1
		local color = if isGhost then Theme.ghost else colors[shape.c]
		local outline = if shape.outline ~= nil then shape.outline else (shape.c == "body" or shape.c == "accent")
		local layer = shape.layer
		if isGhost and layer and not outline and not shape.onGhost then
			continue -- ghosts are a plain silhouette: stacked see-through details would muddy it
		end
		-- Riders and their visors (never outlined) sit in front of the body.
		local front = shape.outline == false or layer ~= nil
		local depth = shape.d or if front then RIDER_DEPTH + (if shape.c == "glass" then 0.05 else 0) else BODY_DEPTH
		local z = 0
		if layer then
			depth, z = Vehicles.across(shape, wide)
		end
		local part: BasePart
		local offset: CFrame
		if shape.kind == "bar" then
			local a = Vector2.new(shape.x, shape.y)
			local b = Vector2.new(shape.x2 or shape.x, shape.y2 or shape.y)
			local d = b - a
			local t = shape.t or 0.2
			local zt = if front then depth else t
			part = newPart(model, `Bar{i}`, Vector3.new(math.max(d.Magnitude, 0.01), t, zt), color)
			local mid = a + d / 2
			offset = CFrame.new(mid.X, mid.Y, z) * CFrame.Angles(0, 0, math.atan2(d.Y, d.X))
			-- Round ends, so frames and limbs join smoothly.
			for _, e in if shape.flat then {} else { a, b } do
				local cap = newPart(model, `Cap{i}`, Vector3.new(zt, t, t), color, Enum.PartType.Cylinder)
				if shape.c == "dark" and not isGhost then
					cap.Material = Enum.Material.SmoothPlastic
				end
				addPart(view, cap, CFrame.new(e.X, e.Y, z) * WHEEL_TURN, outline)
			end
		elseif shape.kind == "box" then
			part = newPart(model, `Box{i}`, Vector3.new(shape.w or 1, shape.h or 1, depth), color)
			offset = CFrame.new(shape.x, shape.y, z) * CFrame.Angles(0, 0, shape.rot or 0)
		elseif shape.kind == "tri" then
			-- A WedgePart's right angle is at its back bottom (+Z, -Y). Turning it a
			-- quarter about Y lays that corner at body +X or -X; a half turn about Z then
			-- moves it to the top.
			local wedge = Instance.new("WedgePart")
			wedge.Name = `Tri{i}`
			wedge.Anchored = true
			wedge.CanCollide = false
			wedge.CanQuery = false
			wedge.CanTouch = false
			wedge.CastShadow = false
			wedge.Material = Enum.Material.Neon
			wedge.Color = color
			wedge.Size = Vector3.new(depth, math.abs(shape.h or 1), math.abs(shape.w or 1))
			wedge.Parent = model
			part = wedge
			local corner = shape.corner or "bl"
			local turn = if corner == "br" or corner == "tl" then CFrame.Angles(0, HALF_PI, 0) else CFrame.Angles(0, -HALF_PI, 0)
			local flip = if corner == "tl" or corner == "tr" then CFrame.Angles(0, 0, math.pi) else CFrame.identity
			offset = CFrame.new(shape.x, shape.y, z) * flip * turn
		elseif shape.kind == "ball" then
			local dia = shape.w or 1
			-- A sphere mesh, not a Ball part: win animations squash rides, and a Ball can't be.
			part = newPart(model, `Ball{i}`, Vector3.new(dia, dia, dia), color)
			local mesh = Instance.new("SpecialMesh")
			mesh.MeshType = Enum.MeshType.Sphere
			mesh.Parent = part
			offset = CFrame.new(shape.x, shape.y, z)
		else
			local dia = shape.w or 1
			part = newPart(model, `Disc{i}`, Vector3.new(if layer then depth else depth + 0.05, dia, dia), color, Enum.PartType.Cylinder)
			offset = CFrame.new(shape.x, shape.y, z) * WHEEL_TURN
		end
		if shape.c == "dark" and not isGhost then
			part.Material = Enum.Material.SmoothPlastic
		end
		addPart(view, part, offset, outline)
		local neck = shape.neck
		if neck then
			local head: HeadPart = { neck = Vector2.new(neck[1], neck[2]), room = shape.room }
			for j = firstPart, #view.parts do
				view.headParts[j] = head
			end
		end
		if shape.c == "accent" or shape.c == "light" or shape.c == "tail" then
			for j = firstPart, #view.parts do
				view.glowing[j] = true
			end
		end
		if shape.c == "glass" then
			view.baseTransparency[#view.parts] = 0.45
		end
		if seeThrough > 0 then
			for j = firstPart, #view.parts do
				view.baseTransparency[j] = math.max(view.baseTransparency[j] or 0, seeThrough)
			end
		end
	end

	-- Wheels: a soft white rim made of short segments (so you see through to the frame
	-- on bikes), spokes that turn so spin reads, and on cars a dark tyre behind the rim.
	-- A wheel of radius r sits at y = r - R so it still meets the ground.
	view.bodyParts = #view.parts
	local hub: Vehicles.ColorKey = spec.hub or ("body" :: Vehicles.ColorKey)
	-- Coloured rims are what gives a recolor away from any distance.
	local rimColor = if spec.rims and not isGhost then rgb(spec.rims) else Theme.wheel
	local spokeColor = if isGhost then Theme.ghost else colors[hub]
	local solid = spec.solidWheels == true
	for i, w in spec.wheels do
		local r = w.r
		local axle = Vector3.new(w.x, r - R, 0)
		table.insert(view.wheelAxles, axle)
		table.insert(view.wheelRadii, r)
		local rimT = math.clamp(0.2 * r, 0.16, 0.32)
		-- Where the wheel's faces are across the ride: bikes have one narrow wheel (or one
		-- each side, for trikes and carts), cars a separate tyre on each side.
		local width = w.w or wheelDepth
		local sides = { 0 }
		if solid and wide > 1 then
			width = wheelDepth * TYRE_WIDTH
			sides = { (wheelDepth - width) / 2, (width - wheelDepth) / 2 }
		elseif w.z then
			sides = { w.z, -w.z }
		end
		if solid then
			for _, z in sides do
				local at = CFrame.new(axle + Vector3.new(0, 0, z)) * WHEEL_TURN
				-- Stacked discs: white rim, a dark tread round the outside (so from the front
				-- it's a tyre, not a white drum), and the dark face inside the rim.
				local function round(name: string, deep: number, size: number, color: Color3, rim: boolean): Part
					local p = newPart(model, name, Vector3.new(deep, size, size), color, Enum.PartType.Cylinder)
					addPart(view, p, at, rim)
					return p
				end
				local rim = round(`Rim{i}`, width, 2 * r, rimColor, true)
				if z == sides[1] then
					table.insert(view.wheelParts, rim)
				end
				round(`Tread{i}`, width - 2 * TREAD_INSET, 2 * r + 0.03, Theme.background, false).Material = Enum.Material.SmoothPlastic
				round(`Tyre{i}`, width + 0.02, 2 * (r - rimT), Theme.background, false).Material = Enum.Material.SmoothPlastic
				round(`Hubcap{i}`, width + 0.05, r * 0.55, spokeColor, false)
				view.baseTransparency[#view.parts] = 0.5
			end
		else
			local rimR = r - rimT / 2
			local segLen = TAU * rimR / RIM_SEGMENTS + 0.04
			for _, z in sides do
				local middle = axle + Vector3.new(0, 0, z)
				for k = 1, RIM_SEGMENTS do
					local a = (k - 0.5) / RIM_SEGMENTS * TAU
					local seg = newPart(model, `Rim{i}_{k}`, Vector3.new(segLen, rimT, width), rimColor)
					local o = CFrame.new(middle + Vector3.new(math.cos(a) * rimR, math.sin(a) * rimR, 0)) * CFrame.Angles(0, 0, a + HALF_PI)
					addPart(view, seg, o, true)
					if k == 1 and z == sides[1] then
						table.insert(view.wheelParts, seg)
					end
				end
				local axleCap = newPart(model, `Hub{i}`, Vector3.new(width + 0.04, r * 0.26, r * 0.26), spokeColor, Enum.PartType.Cylinder)
				addPart(view, axleCap, CFrame.new(middle) * WHEEL_TURN, false)
			end
		end
		local spokes = 3
		-- Proud of a car's solid tyre, but thin wires inside a bike's open rim.
		local spokeDepth = if solid then width + 0.1 else 0.1
		local spokeLen = 2 * (r - rimT)
		for _, z in sides do
			for k = 1, spokes do
				local spoke = newPart(model, `Spoke{i}_{k}`, Vector3.new(0.1, spokeLen, spokeDepth), spokeColor)
				local angle = (k - 1) / spokes * math.pi
				local at = axle + Vector3.new(0, 0, z)
				addPart(view, spoke, CFrame.new(at) * CFrame.Angles(0, 0, angle), false)
				table.insert(view.wheelSpokes, spoke)
				view.spokeOf[#view.parts] = #view.wheelSpokes
				table.insert(view.spokeWheel, i)
				table.insert(view.spokeAt, at)
				table.insert(view.spokeAngle, angle)
			end
		end
	end

	-- White fire on each wheel, lit at a 3+ flip chain (hidden until then).
	if not isGhost then
		local function firePart(name: string, wedge: boolean): BasePart
			local p: BasePart = if wedge then Instance.new("WedgePart") else Instance.new("Part")
			p.Name = name
			p.Anchored = true
			p.CanCollide = false
			p.CanQuery = false
			p.CanTouch = false
			p.CastShadow = false
			p.Material = Enum.Material.Neon
			p.Color = view.white
			p.Transparency = 1
			p.Size = Vector3.new(0.3, 0.3, 0.3)
			p.Parent = model
			table.insert(view.flameParts, p)
			return p
		end
		for w = 1, #view.wheelAxles do
			for k = 1, FLAME_BAND do
				table.insert(view.bands, { wheel = w, index = k, part = firePart(`Band{w}_{k}`, false) })
			end
			-- Each tongue is two wedges back to back (a triangle in side view); every
			-- other one is a short bright core inside a softer outer flame.
			-- A tongue is a wide base with a narrower tip on top that bends further up,
			-- so it curls like a flame.
			for t = 1, FLAME_TONGUES do
				for _, core in { false, true } do
					for _, tip in { false, true } do
						local left = firePart(`Flame{w}_{t}`, true) :: WedgePart
						local right = firePart(`Flame{w}_{t}`, true) :: WedgePart
						table.insert(view.flames, { wheel = w, index = t, left = left, right = right, core = core, tip = tip })
					end
				end
			end
			for k = 1, FLAME_EMBERS do
				table.insert(view.embers, { wheel = w, index = k, part = firePart(`Ember{w}_{k}`, false) })
			end
		end
		-- The trail outlives the flames by a moment, so it isn't in flameParts.
		view.fire = WheelFire.new(#view.wheelAxles)
		for w = 1, #view.wheelAxles do
			for k = 1, WheelFire.PUFFS_PER_WHEEL do
				local p = firePart(`Trail{w}_{k}`, false) :: Part
				table.remove(view.flameParts)
				p.Shape = Enum.PartType.Ball
				table.insert(view.trailParts, p)
			end
		end
	end

	for i, p in view.parts do
		local base = view.baseTransparency[i] or 0
		if isGhost then
			base = math.max(base, 0.7)
		end
		view.baseTransparency[i] = base
		local c = p.Color
		view.paint[i] = c
		view.paintBright[i] = Vehicles.brightness({ c.R * 255, c.G * 255, c.B * 255 })
		p.Transparency = base
	end
	model.Parent = view.home
	return view
end

local function setFlames(view: BikeView, on: boolean)
	if view.flamesLit == on then
		return
	end
	view.flamesLit = on
	if not on then
		for _, p in view.flameParts do
			p.Transparency = 1
		end
	end
end

local function hash(a: number, b: number): number
	local v = math.sin(a * 12.9898 + b * 78.233) * 43758.5453
	return v - math.floor(v)
end

-- Animate the fire. Everything is laid out in world space (flames rise and stream
-- back the way you came, whatever the bike's angle) and keeps changing shape.
local function updateFlames(view: BikeView, pivot: CFrame)
	if not view.flamesLit then
		return
	end
	local t = os.clock()
	-- Which way the air blows the fire (WheelFire): the base and the lagging tips,
	-- how long the flames are stretched and how far spin drags them round the rim.
	local fire = view.fire
	local bx, by = WheelFire.direction(fire)
	local tx, ty = WheelFire.tipDirection(fire)
	local trail = Vector3.new(bx, by, 0)
	local tipTrail = Vector3.new(tx, ty, 0)
	local stretch = fire.stretch
	local backAngle = math.atan2(by, bx) + fire.swirl
	local cframes = table.create(#view.flameParts) :: { CFrame }
	local centres = table.create(#view.wheelAxles) :: { Vector3 }
	for w, axle in view.wheelAxles do
		centres[w] = (pivot * CFrame.new(axle * view.scale)).Position
	end

	-- Burning band: thick flickering pieces round the trailing side of the rim.
	for _, b in view.bands do
		local r = view.wheelRadii[b.wheel] * view.scale
		local u = (b.index - 0.5) / FLAME_BAND
		local a = backAngle + (u - 0.5) * math.rad(170)
		local n = math.noise(t * 6, b.index * 0.9, b.wheel * 2.3)
		local thick = r * (0.22 + 0.16 * (n + 0.5)) * (1 - math.abs(u - 0.5) * 0.9)
		local rr = r + thick / 2 - 0.05
		local len = TAU * rr / FLAME_BAND * 1.25
		b.part.Size = Vector3.new(len, math.max(0.05, thick), 0.25)
		b.part.Transparency = 0.15 + 0.35 * math.abs(u - 0.5) * 2 + 0.15 * n
		local dir = Vector3.new(math.cos(a), math.sin(a), 0)
		table.insert(cframes, CFrame.new(centres[b.wheel] + dir * rr + Vector3.new(0, 0, 0.3)) * CFrame.Angles(0, 0, a + HALF_PI))
	end

	-- Tongues: leave the rim on the trailing side, bend back and up, keep stretching
	-- and swaying. Cores are shorter, narrower and brighter.
	local up = Vector3.new(0, 1, 0)
	for _, f in view.flames do
		local r = view.wheelRadii[f.wheel] * view.scale
		local u = (f.index - 0.5) / FLAME_TONGUES
		local seed = f.index * 1.7 + (if f.core then 5.3 else 0)
		local n = math.noise(t * 7, seed, f.wheel * 3.1)
		local a = backAngle + (u - 0.5) * math.rad(130) + n * 0.3
		local radial = Vector3.new(math.cos(a), math.sin(a), 0)
		local root = centres[f.wheel] + radial * (r * 0.9)
		local dir1 = (radial * 0.55 + trail * 0.6).Unit
		local middle = 1 - math.abs(u - 0.5) * 1.4
		local flick = 0.55 + 0.45 * (math.noise(t * 11, seed, f.wheel) + 0.5)
		local len = r * (0.8 + 1.0 * middle) * flick * stretch * (if f.core then 0.55 else 1)
		local halfW = r * (if f.core then 0.15 else 0.28) * (0.8 + 0.4 * middle)
		local dir = dir1
		if f.tip then
			-- The tip starts partway up the base and follows the lagging tip direction
			-- (so a swing curls it), still lifting a little with the heat.
			root += dir1 * (len * 0.45)
			dir = (dir1 * 0.35 + up * 0.25 + tipTrail * 0.7).Unit
			halfW *= 0.55
		end
		local segLen = len * 0.6
		local da = math.atan2(dir.Y, dir.X)
		local base = CFrame.new(root + dir * (segLen / 2) + Vector3.new(0, 0, if f.core then 0.45 else 0.35))
			* CFrame.Angles(0, 0, da - HALF_PI)
		local size = Vector3.new(0.2, math.max(0.1, segLen), halfW)
		f.left.Size = size
		f.right.Size = size
		local fade = (if f.core then 0.05 else 0.35) + 0.25 * math.abs(n)
		f.left.Transparency = fade
		f.right.Transparency = fade
		table.insert(cframes, base * CFrame.new(-halfW / 2, 0, 0) * CFrame.Angles(0, HALF_PI, 0))
		table.insert(cframes, base * CFrame.new(halfW / 2, 0, 0) * CFrame.Angles(0, -HALF_PI, 0))
	end

	-- Embers: little sparks that leave the rim, drift back and up, shrink and fade.
	for _, e in view.embers do
		local r = view.wheelRadii[e.wheel] * view.scale
		local life = 0.55
		local phase = t / life + e.index / FLAME_EMBERS + e.wheel * 0.37
		local cycle = math.floor(phase)
		local age = phase - cycle
		local a = backAngle + (hash(cycle, e.index + e.wheel * 7) - 0.5) * math.rad(160)
		local start = centres[e.wheel] + Vector3.new(math.cos(a), math.sin(a), 0) * r
		local drift = tipTrail * (age * r * 3.2 * stretch) + Vector3.new(0, age * age * r * 1.5, 0)
		local size = (0.22 * (1 - age) + 0.04) * view.scale
		e.part.Size = Vector3.new(size, size, size)
		e.part.Transparency = 0.1 + 0.9 * age
		table.insert(cframes, CFrame.new(start + drift + Vector3.new(0, 0, 0.5)) * CFrame.Angles(0, 0, age * 4 + e.index))
	end
	workspace:BulkMoveTo(view.flameParts, cframes, Enum.BulkMoveMode.FireCFrameChanged)
end

-- Feed the ride's motion into the fire and draw the trail of puffs: each starts as a
-- soft ball at the back of the rim, drifts and lifts, shrinks and burns out fast.
-- Kept faint so the track behind and below stays readable.
local TRAIL_Z = 0.25 -- just behind the flames
local function updateFire(view: BikeView, pivot: CFrame, dt: number)
	local fire = view.fire
	local wheels = #view.wheelAxles
	if #fire.puffs ~= wheels then
		return -- the ghost has no fire
	end
	local centres = table.create(wheels * 2) :: { number }
	local radii = table.create(wheels) :: { number }
	for w, axle in view.wheelAxles do
		local c = (pivot * CFrame.new(axle * view.scale)).Position
		centres[w * 2 - 1] = c.X
		centres[w * 2] = c.Y
		radii[w] = view.wheelRadii[w] * view.scale
	end
	-- The wheels roll at the ride's speed; anticlockwise is +.
	local spin = -view.speedX / R
	WheelFire.step(fire, view.speedX, view.speedY, spin, centres, radii, view.flamesLit, dt)

	local any = false
	local cframes = table.create(#view.trailParts) :: { CFrame }
	for w, ring in fire.puffs do
		for k, puff in ring do
			local p = view.trailParts[(w - 1) * WheelFire.PUFFS_PER_WHEEL + k]
			local fade = WheelFire.puffFade(puff)
			if fade < 1 then
				any = true
				local size = math.max(0.05, puff.size * (1 - fade * 0.85))
				p.Size = Vector3.new(size, size, size)
				p.Transparency = 0.45 + 0.55 * fade * fade
				table.insert(cframes, CFrame.new(puff.x, puff.y, TRAIL_Z))
			else
				if p.Transparency < 1 then
					p.Transparency = 1
				end
				table.insert(cframes, p.CFrame)
			end
		end
	end
	if any or view.trailShown then
		workspace:BulkMoveTo(view.trailParts, cframes, Enum.BulkMoveMode.FireCFrameChanged)
	end
	view.trailShown = any
end

local function hideTrail(view: BikeView)
	WheelFire.reset(view.fire)
	for _, p in view.trailParts do
		p.Transparency = 1
	end
	view.trailShown = false
end

-- Keep bright paint from flaring up with a screen flash of strength `flash` (0 = none).
function BikeView.steadyGlow(view: BikeView, flash: number)
	local level = if flash > 0.003 then flash else 0
	if level == view.glowFlash then
		return
	end
	view.glowFlash = level
	for i, p in view.parts do
		p.Color = BLACK:Lerp(view.paint[i], Impact.steady(view.paintBright[i], level))
	end
end

-- Draw a spirit's or its aura's strokes on `parts`, which are made the first time.
local function drawStrokes(view: BikeView, strokes: { PhaseSpirit.Stroke }, parts: { BasePart })
	if #parts == 0 then
		for _, st in strokes do
			local shape = if st.round then Enum.PartType.Cylinder else nil
			local p = newPart(view.model, "Spirit", Vector3.new(0.05, 0.1, 0.1), view.spiritColors[st.tint], shape)
			p.Transparency = 1
			table.insert(parts, p)
		end
	end
	local low = Graphics.isLow()
	local moved: { BasePart } = {}
	local cframes: { CFrame } = {}
	for i, st in strokes do
		local p = parts[i]
		if st.alpha > 0 and not (low and st.detail) then
			local at = CFrame.new(st.x, st.y, st.z)
			if st.round then
				p.Size = Vector3.new(0.05, st.width, st.width)
				at *= WHEEL_TURN
			else
				p.Size = Vector3.new(st.len, st.width, 0.05)
				at *= CFrame.Angles(0, 0, st.angle)
			end
			p.Transparency = 1 - st.alpha
			table.insert(moved, p)
			table.insert(cframes, at)
		elseif p.Transparency < 1 then
			p.Transparency = 1
		end
	end
	workspace:BulkMoveTo(moved, cframes, Enum.BulkMoveMode.FireCFrameChanged)
end

local function hideStrokes(parts: { BasePart })
	for _, p in parts do
		p.Transparency = 1
	end
end

-- The mythic version of setPhasing, plus the spirit itself.
local function updateSpirit(view: BikeView, spirit: PhaseSpirit.State, x: number, y: number, phasing: boolean, dt: number)
	PhaseSpirit.step(spirit, x, y, phasing, dt)
	if spirit.shown then
		drawStrokes(view, spirit.strokes, view.spiritParts)
	elseif view.spiritShown then
		hideStrokes(view.spiritParts)
	end
	view.spiritShown = spirit.shown
	local aura = view.aura
	if aura then
		SpiritAura.step(aura, spirit, x, y, dt)
		if aura.shown then
			drawStrokes(view, aura.strokes, view.auraParts)
		elseif view.auraShown then
			hideStrokes(view.auraParts)
		end
		view.auraShown = aura.shown
	end

	local before = view.veil
	view.veil += ((if phasing then 1 else 0) - before) * (1 - math.exp(-(if phasing then VEIL_IN else VEIL_OUT) * dt))
	if not phasing and view.veil < 0.02 then
		view.veil = 0
	end
	if view.veil == 0 and before == 0 then
		return
	end
	local span = 8 + 4 * VEIL_BAND
	local band = span / 2 - (spirit.time * VEIL_SPEED) % span
	for i, p in view.parts do
		local fade = 0
		if i <= view.bodyParts and not view.glowing[i] then
			local near = math.max(0, 1 - math.abs(view.offsets[i].X - band) / VEIL_BAND)
			fade = VEIL * view.veil * (1 - 0.45 * near * near * (3 - 2 * near))
		end
		p.Transparency = math.max(fade, view.baseTransparency[i])
	end
end

local function hideSpirit(view: BikeView)
	local spirit = view.spirit
	if spirit then
		PhaseSpirit.reset(spirit)
	end
	view.veil = 0
	if view.aura then
		SpiritAura.reset(view.aura)
	end
	view.spiritShown = false
	view.auraShown = false
	hideStrokes(view.spiritParts)
	hideStrokes(view.auraParts)
end

local function setPhasing(view: BikeView, phasing: boolean)
	if view.isGhost then
		return
	end
	local shimmer = if phasing then 0.45 + 0.25 * math.sin(os.clock() * 30) else 0
	for i, p in view.parts do
		p.Transparency = math.max(shimmer, view.baseTransparency[i])
	end
end

-- The ride's silhouette as strokes, worked out once per ride and shared.
local edgeCache: { [string]: { Edge } } = {}
local function outlineEdges(view: BikeView): { Edge }
	local have = view.outlineEdges
	if have then
		return have
	end
	local edges = edgeCache[view.vehicleId]
	if not edges then
		local spec = Vehicles.get(view.vehicleId) or (Vehicles.get(Vehicles.STARTER_ID) :: Vehicles.Vehicle)
		local list: { Edge } = {}
		for _, sg in Outline.of(spec, R) do
			local dx, dy = sg.bx - sg.ax, sg.by - sg.ay
			table.insert(list, {
				cf = CFrame.new((sg.ax + sg.bx) / 2, (sg.ay + sg.by) / 2, view.outlineZ) * CFrame.Angles(0, 0, math.atan2(dy, dx)),
				len = math.sqrt(dx * dx + dy * dy),
			})
		end
		edgeCache[view.vehicleId] = list
		edges = list
	end
	view.outlineEdges = edges
	return edges
end

local function addShell(
	view: BikeView,
	color: Color3,
	born: number,
	maxScale: number,
	lifetime: number,
	startTransparency: number
)
	local shell: Shell = {
		parts = {},
		edges = outlineEdges(view),
		born = born,
		maxScale = maxScale,
		lifetime = lifetime,
		startTransparency = startTransparency,
	}
	-- Every outline of a ride has the same strokes, so the ones of a finished one do again:
	-- making and destroying them on every flip makes a phone stutter.
	local spare = table.remove(view.spareShells)
	if spare then
		for _, p in spare do
			p.Color = color
		end
		shell.parts = spare
		table.insert(view.shells, shell)
		return
	end
	for _ in shell.edges do
		local p = Instance.new("Part")
		p.Name = "Outline"
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.Material = Enum.Material.Neon
		p.Color = color
		p.Transparency = 1
		p.Size = Vector3.new(0.1, OUTLINE_WIDTH, 0.05)
		p.Parent = view.model
		table.insert(shell.parts, p)
	end
	table.insert(view.shells, shell)
end

-- A thin cyan outline pops out per flip; the nth flip of a chain stacks n outlines
-- (capped at 3), kept small and faint like the reference.
function BikeView.popOutline(view: BikeView, chainCount: number)
	local count = math.min(chainCount, MAX_SHELLS_PER_FLIP)
	local color = World.colors.outline
	local now = os.clock()
	for i = 1, count do
		addShell(view, color, now + (i - 1) * SHELL_STAGGER, 1.1 + 0.08 * i, SHELL_LIFETIME, 0.25)
	end
end

-- Perfect landing: a white outline of the whole bike that swells out and fades. Bigger
-- jumps swell further, and from a double up a cyan one chases it.
function BikeView.popPerfect(view: BikeView, flips: number?)
	local extra = math.clamp((flips or 1) - 1, 0, 3)
	local now = os.clock()
	addShell(view, view.white, now, 1.9 + 0.35 * extra, 0.55, 0.1)
	if extra > 0 then
		addShell(view, World.colors.outline, now + 0.08, 1.6 + 0.3 * extra, 0.55, 0.2)
	end
end

-- The body sinks onto its wheels at `speed` (studs/s) and springs back up. The wheels
-- stay where the simulation put them.
function BikeView.sink(view: BikeView, speed: number)
	view.dipSpeed += speed
end

local function updateDip(view: BikeView, dt: number)
	local left = math.min(dt, 0.1)
	while left > 0 do
		local h = math.min(left, 1 / 120)
		left -= h
		view.dipSpeed += (-DIP_STIFF * view.dip - DIP_DAMP * view.dipSpeed) * h
		view.dip = math.clamp(view.dip + view.dipSpeed * h, -DIP_MAX / 2, DIP_MAX)
	end
end

local function putAway(view: BikeView, shell: Shell)
	for _, p in shell.parts do
		p.Transparency = 1
	end
	table.insert(view.spareShells, shell.parts)
end

local function updateShells(view: BikeView)
	local now = os.clock()
	for i = #view.shells, 1, -1 do
		local shell = view.shells[i]
		local age = now - shell.born
		if age >= shell.lifetime then
			putAway(view, shell)
			table.remove(view.shells, i)
		elseif age >= 0 then
			local t = age / shell.lifetime
			local ease = 1 - (1 - t) ^ 3
			local scale = (1 + (shell.maxScale - 1) * ease) * view.scale
			-- Strokes stay thin however far the outline has grown.
			local width = OUTLINE_WIDTH * math.sqrt(view.scale)
			local t0 = shell.startTransparency
			local transparency = t0 + (1 - t0) * t
			for j, p in shell.parts do
				local e = shell.edges[j]
				local o = e.cf
				p.Size = Vector3.new(e.len * scale + width, width, 0.05)
				p.CFrame = view.pivot * (o - o.Position + o.Position * scale)
				p.Transparency = transparency
			end
		end
	end
end

local function hideEchoes(view: BikeView)
	for _, echo in view.echoes do
		echo.born = -math.huge
		for _, p in echo.parts do
			p.Transparency = 1
		end
	end
end

-- Phase afterimages: while phasing, drop a faint copy of the outline where the ride
-- is every few frames and let it fade in place, so you see the path you blur along.
local function updateEchoes(view: BikeView, phasing: boolean)
	local now = os.clock()
	if phasing and now - view.echoAt >= ECHO_EVERY then
		view.echoAt = now
		if #view.echoes == 0 then
			for _ = 1, ECHO_COUNT do
				local echo: Echo = { parts = {}, born = -math.huge, anchor = CFrame.identity }
				for _ in outlineEdges(view) do
					local p = Instance.new("Part")
					p.Name = "Echo"
					p.Anchored = true
					p.CanCollide = false
					p.CanQuery = false
					p.CanTouch = false
					p.CastShadow = false
					p.Material = Enum.Material.Neon
					p.Transparency = 1
					p.Parent = view.model
					table.insert(echo.parts, p)
				end
				table.insert(view.echoes, echo)
			end
		end
		local echo = view.echoes[view.nextEcho]
		view.nextEcho = view.nextEcho % #view.echoes + 1
		echo.born = now
		echo.anchor = view.pivot
		local width = OUTLINE_WIDTH * math.sqrt(view.scale)
		for j, p in echo.parts do
			p.Color = World.colors.outline -- the skin may have changed since they were made
			local e = (view.outlineEdges :: { Edge })[j]
			local o = e.cf
			-- Sit just behind the ride so the real one always reads on top.
			local at = o.Position * view.scale - Vector3.new(0, 0, 2 * view.outlineZ)
			p.Size = Vector3.new(e.len * view.scale + width, width, 0.05)
			p.CFrame = echo.anchor * (o - o.Position + at)
		end
	end
	for _, echo in view.echoes do
		local age = now - echo.born
		if age < ECHO_LIFETIME then
			local t = age / ECHO_LIFETIME
			local transparency = ECHO_TRANSPARENCY + (1 - ECHO_TRANSPARENCY) * t
			for _, p in echo.parts do
				p.Transparency = transparency
			end
		elseif echo.parts[1] and echo.parts[1].Transparency < 1 then
			for _, p in echo.parts do
				p.Transparency = 1
			end
		end
	end
end

function BikeView.explode(view: BikeView)
	if view.debris then
		return
	end
	local debris: { Debris } = {}
	local rng = Random.new()
	for _, p in view.parts do
		table.insert(debris, {
			part = p,
			-- Thrown every way, but mostly on the way the ride was already going.
			velocity = Vector3.new(view.speedX * rng:NextNumber(0.2, 0.7) + rng:NextNumber(-28, 28), rng:NextNumber(12, 55), rng:NextNumber(-4, 14)),
			spin = Vector3.new(0, 0, rng:NextNumber(-18, 18)),
		})
	end
	view.debris = debris
	view.debrisAge = 0
	setFlames(view, false)
	hideTrail(view)
	hideEchoes(view)
	hideSpirit(view)
end

function BikeView.reset(view: BikeView)
	view.debris = nil
	view.wheelSpin = 0
	view.moved = false
	view.dip = 0
	view.dipSpeed = 0
	HeadWobble.reset(view.head)
	for _, shell in view.shells do
		putAway(view, shell)
	end
	table.clear(view.shells)
	hideEchoes(view)
	hideSpirit(view)
	setFlames(view, false)
	hideTrail(view)
	setPhasing(view, false)
	view.model.Parent = view.home
end

function BikeView.setVisible(view: BikeView, visible: boolean)
	view.model.Parent = if visible then view.home else nil
end

local function wrapAngle(a: number): number
	return (a + math.pi) % TAU - math.pi
end

-- Feed the ride's motion into the head spring. Big jumps (respawn, a new run) reset
-- it instead of flinging the head.
local function updateHead(view: BikeView, dx: number, y: number, angle: number, dt: number)
	local dy = y - view.lastY
	local da = wrapAngle(angle - view.lastAngle)
	view.lastY = y
	view.lastAngle = angle
	if dt <= 0 then
		return
	end
	if not view.moved or math.abs(dx) > 50 or math.abs(dy) > 50 then
		view.moved = true
		HeadWobble.reset(view.head)
		return
	end
	HeadWobble.step(view.head, dx / dt, dy / dt, da / dt, angle, dt)
end

-- Swing a head about its neck, then let it lag off the neck.
local function headOffset(head: HeadWobble.State, piece: HeadPart): CFrame
	local ox, oy, tilt = head.ox, head.oy, head.tilt
	local room = piece.room
	if room then
		ox, oy, tilt = HeadWobble.inWindow(head, room)
	end
	local n = CFrame.new(piece.neck.X, piece.neck.Y, 0)
	return CFrame.new(ox, oy, 0) * n * CFrame.Angles(0, 0, tilt) * n:Inverse()
end

-- Place the bike. `chain` lights the wheel flames and `phasing` the shimmer (pass
-- 0/false for the ghost).
function BikeView.update(
	view: BikeView,
	x: number,
	y: number,
	angle: number,
	chain: number,
	phasing: boolean,
	dt: number
)
	local debris = view.debris
	if debris then
		view.debrisAge += dt
		local rate = CRASH_SLOW + (1 - CRASH_SLOW) * math.clamp((view.debrisAge - CRASH_HANG) / CRASH_RAMP, 0, 1)
		local slow = dt * rate
		for _, d in debris do
			d.velocity -= Vector3.new(0, Config.Physics.gravity * slow, 0)
			d.part.CFrame = (d.part.CFrame + d.velocity * slow) * CFrame.Angles(0, 0, d.spin.Z * slow)
			d.part.Transparency = math.min(1, d.part.Transparency + dt * 0.8)
		end
		updateShells(view)
		return
	end

	local dx = x - view.lastX
	view.wheelSpin += dx / R
	view.lastX = x
	if dt > 0 and math.abs(dx) < 50 then
		local k = math.min(1, dt * 6)
		view.speedX += (dx / dt - view.speedX) * k
		local dy = y - view.lastY
		if math.abs(dy) < 50 then
			view.speedY += (dy / dt - view.speedY) * k
		end
	end
	updateHead(view, dx, y, angle, dt)
	updateDip(view, dt)
	local pivot = CFrame.new(x, y, 0) * CFrame.Angles(0, 0, angle)
	view.pivot = pivot

	-- Recompute wheel and spoke offsets with spin, and sink the body on its wheels.
	local dip = CFrame.new(0, -view.dip, 0)
	local sunk = math.abs(view.dip) > 0.002
	local cframes = view.cframes
	for i, o in view.offsets do
		local spokeIndex = view.spokeOf[i]
		if spokeIndex then
			-- Smaller wheels turn faster for the same distance.
			local w = view.spokeWheel[spokeIndex]
			local turn = view.wheelSpin * R / view.wheelRadii[w]
			o = CFrame.new(view.spokeAt[spokeIndex]) * CFrame.Angles(0, 0, view.spokeAngle[spokeIndex] - turn)
		else
			local piece = view.headParts[i]
			if piece then
				o = headOffset(view.head, piece) * o
			end
			if sunk and i <= view.bodyParts then
				o = dip * o
			end
		end
		cframes[i] = o
	end
	local world = table.create(#cframes) :: { CFrame }
	for i, o in cframes do
		world[i] = if view.scale == 1 then pivot * o else pivot * (o - o.Position + o.Position * view.scale)
	end
	workspace:BulkMoveTo(view.parts, world, Enum.BulkMoveMode.FireCFrameChanged)

	setFlames(view, chain >= Config.Score.flameChain)
	updateFire(view, pivot, dt)
	updateFlames(view, pivot)
	local spirit = view.spirit
	if spirit then
		updateSpirit(view, spirit, x, y, phasing, dt)
	else
		setPhasing(view, phasing)
		if not view.isGhost then
			updateEchoes(view, phasing and not Graphics.isLow())
		end
	end
	updateShells(view)
end

-- The colour a mythic's phase kicks in with; nil for other rides.
function BikeView.phaseColor(view: BikeView): Color3?
	return if view.spirit then view.spiritColors.accent else nil
end

-- Draw the ride `s` times its size (cosmetic only).
function BikeView.setScale(view: BikeView, s: number)
	view.scale = s
	for i, p in view.parts do
		p.Size = view.baseSizes[i] * s
	end
end

-- The ride's model parts (win animations take them over).
function BikeView.model(view: BikeView): Model
	return view.model
end

-- The camera for a ride's window in the shop and the inventory. It stands far back with a
-- long lens, slightly above: up close, the nearest wheel swells and the car looks pulled
-- out of shape as it turns.
local PREVIEW_AT = Vector3.new(0, 0.6, 0)
local PREVIEW_HEIGHT = 8 -- studs from the bottom of the window to the top
local PREVIEW_FOV = 12
local PREVIEW_PITCH = math.rad(9)
function BikeView.previewCamera(frame: ViewportFrame): Camera
	local camera = Instance.new("Camera")
	local distance = PREVIEW_HEIGHT / 2 / math.tan(math.rad(PREVIEW_FOV) / 2)
	camera.FieldOfView = PREVIEW_FOV
	camera.CFrame = CFrame.lookAt(PREVIEW_AT + Vector3.new(0, math.sin(PREVIEW_PITCH), math.cos(PREVIEW_PITCH)) * distance, PREVIEW_AT)
	camera.Parent = frame
	frame.CurrentCamera = camera
	return camera
end

-- Pose the ride once at `cframe` without the per-frame machinery (shop previews).
-- `bob` (0..1) rocks the head by that much, `t` seconds into the rocking.
function BikeView.placeStatic(view: BikeView, cframe: CFrame, bob: number?, t: number?)
	if bob then
		HeadWobble.rock(view.head, t or 0, bob)
	end
	for i, p in view.parts do
		local o = view.offsets[i]
		local piece = view.headParts[i]
		if piece and bob then
			o = headOffset(view.head, piece) * o
		end
		p.CFrame = cframe * (if view.scale == 1 then o else o - o.Position + o.Position * view.scale)
	end
end

function BikeView.destroy(view: BikeView)
	view.model:Destroy()
end

return BikeView
