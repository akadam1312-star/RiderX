--!strict
-- The bike's look: the smooth model of the ride (client/RideModels), or a version built from
-- plain blocks while that isn't ready and for ghosts.
-- Also owns the bike's effects: subtle cyan flip outlines, a white outline burst on a
-- perfect landing, flames round the wheels at 3+ flips in a chain (the wheels
-- themselves keep their dim glow), phase shimmer (legendaries add an effect of their own,
-- shared/LegendPhase; mythics turn into a spirit instead, shared/PhaseSpirit), the little
-- things that come off a legendary all the time (shared/RideAura), the light
-- trail legendaries and mythics leave after a perfect landing, and the crash break-apart.
-- Used for both the player and the ghost.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AuraModels = require("./AuraModels")
local AuraShapes = require(ReplicatedStorage.Shared.AuraShapes)
local Config = require(ReplicatedStorage.Shared.Config)
local FireColors = require(ReplicatedStorage.Shared.FireColors)
local FlameView = require("./FlameView")
local Graphics = require("./Graphics")
local Theme = require("./Theme")
local HeadWobble = require(ReplicatedStorage.Shared.HeadWobble)
local Impact = require(ReplicatedStorage.Shared.Impact)
local LegendPhase = require(ReplicatedStorage.Shared.LegendPhase)
local Outline = require(ReplicatedStorage.Shared.Outline)
local PhaseSpirit = require(ReplicatedStorage.Shared.PhaseSpirit)
local RideAura = require(ReplicatedStorage.Shared.RideAura)
local RideModels = require("./RideModels")
local SpiritAura = require(ReplicatedStorage.Shared.SpiritAura)
local Spotlight = require(ReplicatedStorage.Shared.Spotlight)
local Vehicles = require(ReplicatedStorage.Shared.Vehicles)
local Wake = require("./Wake")
local WheelFire = require(ReplicatedStorage.Shared.WheelFire)
local World = require("./World")

-- A piece of a head: the neck it wobbles about, and for drivers how much room they have.
type HeadPart = { neck: Vector2, room: Vehicles.Room? }

-- One straight stroke of the ride's outline, in body space.
type Edge = { cf: CFrame, len: number, turn: number }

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

-- How a ride is built: "auto" is smooth as soon as it can be, "blocks" stays blocky.
export type Build = "auto" | "blocks"

export type BikeView = {
	model: Model,
	home: Instance,
	isGhost: boolean,
	vehicleId: string,
	smooth: RideModels.Kit?, -- what it is built from; nil = blocks
	waiting: boolean, -- swaps its blocks for the smooth model when that is ready
	splinters: { BasePart }, -- little bits that fly off a smooth ride when it crashes
	baseTransparency: { number },
	paint: { Color3 }, -- each part's own colour
	paintBright: { number }, -- and how bright that is, 0..1
	white: Color3, -- the white of its perfect-landing outline, softer on bright rides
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
	spokeFace: { [number]: boolean }, -- spokes (whole smooth wheels) turned round to face away
	speedX: number, -- smoothed world velocity, for which way flames stream
	speedY: number,
	wheelSpin: number,
	lastX: number,
	flamesLit: boolean, -- wheel fire: shared/WheelFire says which way the air blows it,
	fire: WheelFire.State, -- client/FlameView draws it
	flames: FlameView.FlameView?, -- made the first time they burn
	fireRide: string, -- id of the ride whose fire colours it burns in (shared/FireColors): its own
	flameDepth: { number }, -- how far in front of the ride's middle each wheel's outer face is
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
	wake: Wake.Wake?, -- light streaming off it while phasing (not mythics), made when first lit
	own: Color3?, -- legendaries and mythics: the two colours of their fire, for their effects
	ownTip: Color3?,
	ownSecond: Color3?, -- mythics: their other fire
	spotlight: Spotlight.State?, -- mythics: what makes them easy to see in front of their spirit
	spotlightParts: { BasePart },
	spotlightShown: boolean,
	specks: { BasePart }, -- what comes off its light trail
	specksShown: boolean,
	trailLeft: number, -- seconds more it leaves a light trail after a perfect landing
	legend: LegendPhase.State?, -- legendaries: their small phase effect
	legendParts: { BasePart },
	legendShown: boolean,
	worn: RideAura.State?, -- legendaries: what comes off them all the time
	wornParts: { BasePart },
	wornColors: { [PhaseSpirit.Tint]: Color3 },
	wornShown: boolean,
	wornOff: boolean, -- until the next reset: a win animation has taken the ride over
	silk: Wake.Wake?, -- and the trail of the grandest one
	back: number, -- how far behind the track's middle it is drawn: race rivals pass behind you
	turn: number, -- turned about the upright, radians: 0 = riding right (the Snow Globe win animation)
	outlineZ: number, -- flip outlines float just in front of the ride
	head: HeadWobble.State,
	lastY: number,
	lastAngle: number,
	moved: boolean,
}

local BikeView = {}

local R = Config.Bike.wheelRadius
local WHEEL_TURN = CFrame.Angles(0, math.pi / 2, 0) -- cylinder axis X -> Z
-- A WedgePart's right angle, turned to its front (+X) or back (-X) bottom corner.
local WEDGE_FRONT, WEDGE_BACK = CFrame.Angles(0, math.pi / 2, 0), CFrame.Angles(0, -math.pi / 2, 0)
local SHELL_LIFETIME = 0.45
local SHELL_STAGGER = 0.07
local MAX_SHELLS_PER_FLIP = 3
local ECHO_COUNT = 4 -- phase afterimages alive at once
local ECHO_EVERY = 0.06 -- seconds between afterimages
local ECHO_LIFETIME = ECHO_COUNT * ECHO_EVERY
local ECHO_TRANSPARENCY = 0.55 -- at birth; fades to gone
local ECHO_FAINT = 0.8 -- the same for a legendary, so they don't clutter its trail
local TRAIL_TIME = 0.45 -- seconds of light trail after a perfect landing...
local TRAIL_PER_FLIP = 0.2 -- ...and more for each flip
local TRAIL_FLIPS = 4
-- A mythic's body fades into the dark while its eyes, gills or horns stay lit, with a soft
-- band of light running back along it: smooth, where other rides flicker.
local VEIL = 0.12 -- how see-through the body gets: it has to stand out from its spirit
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
local SPLINTERS = 26
local OUTLINE_WIDTH = 0.07 -- flip outline stroke: slim, clean lines
local OUTLINE_GAP = 0.1 -- how far in front of the ride they float
local RIM_SEGMENTS = 18
local TAU = 2 * math.pi
local HALF_PI = math.pi / 2
local HALF_TURN = CFrame.Angles(0, math.pi, 0)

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

local function newWedge(model: Model, name: string, size: Vector3, color: Color3): WedgePart
	local p = Instance.new("WedgePart")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = Enum.Material.Neon
	p.Color = color
	p.Size = size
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

-- What each part of a ride is painted, and how far bright paint is turned down.
local function paints(spec: Vehicles.Vehicle): ({ [Vehicles.ColorKey]: Color3 }, number)
	-- White and very bright rides are turned down so they don't outglow everything else. The
	-- tones below all follow, so panels keep their contrast. Headlights stay the brightest
	-- part, but just under where the bloom starts; so do the white effects drawn on the ride.
	local bodyGlow = Vehicles.glowScale(spec.body)
	local accentGlow = if bodyGlow < 1 then Vehicles.glowScale(spec.accent) else 1 -- trim on a dim ride is fine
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
	local leathers = spec.leathers
	if leathers then
		colors.rider, colors.suit, colors.visor = rgb(leathers.rider), rgb(leathers.suit), rgb(leathers.visor)
	end
	return colors, bodyGlow
end

-- The ride from plain blocks: ghosts always, and others until the smooth model is ready.
local function buildBlocks(view: BikeView, spec: Vehicles.Vehicle, colors: { [Vehicles.ColorKey]: Color3 })
	local isGhost, model = view.isGhost, view.model
	local wide = spec.wide or 1
	local wheelDepth = wheelDepthOf(spec.wide)
	local seeThrough = spec.seeThrough or 0
	for i, shape in spec.shapes do
		local firstPart = #view.parts + 1
		local color = if isGhost then Theme.ghost else colors[shape.c]
		if spec.leathers and shape.role == "figure" and shape.c == "accent" and not isGhost then
			color = rgb(spec.leathers.pads)
		end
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
			part = newWedge(model, `Tri{i}`, Vector3.new(depth, math.abs(shape.h or 1), math.abs(shape.w or 1)), color)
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

	-- Wheels: a white rim made of short segments (so you see through to the frame
	-- on bikes), spokes that turn so spin reads, and on cars a dark tyre behind the rim.
	-- A wheel of radius r sits at y = r - R so it still meets the ground.
	view.bodyParts = #view.parts
	local hub: Vehicles.ColorKey = spec.hub or ("body" :: Vehicles.ColorKey)
	-- Coloured rims are what gives a recolor away from any distance.
	local rimColor = if isGhost then Theme.ghostWheel elseif spec.rims then rgb(spec.rims) else Theme.wheel
	local spokeColor = if isGhost then Theme.ghost else colors[hub]
	local solid = spec.solidWheels == true
	for i, w in spec.wheels do
		local r = w.r
		local axle = Vector3.new(w.x, r - R, 0)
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
end

-- The smooth model. Every piece of a wheel's turns as one, like a spoke does.
local function buildSmooth(view: BikeView, spec: Vehicles.Vehicle, kit: RideModels.Kit)
	local function add(p: RideModels.Piece): BasePart
		local part = p.template:Clone() :: BasePart
		part.Parent = view.model
		addPart(view, part, CFrame.new(p.at), false)
		local base = if p.glass then part.Transparency else 0
		view.baseTransparency[#view.parts] = math.max(base, spec.seeThrough or 0)
		return part
	end
	for _, p in kit.pieces do
		if not p.wheel then
			add(p)
			local neck = p.neck
			if neck then
				view.headParts[#view.parts] = { neck = neck, room = p.room }
			end
			view.glowing[#view.parts] = p.lit or nil
		end
	end
	view.bodyParts = #view.parts
	for _, p in kit.pieces do
		local wheel = p.wheel
		if wheel then
			local part = add(p)
			table.insert(view.wheelParts, part)
			table.insert(view.wheelSpokes, part)
			local index = #view.wheelSpokes
			view.spokeOf[#view.parts] = index
			table.insert(view.spokeWheel, wheel)
			table.insert(view.spokeAt, p.at)
			table.insert(view.spokeAngle, 0)
			if p.turned then
				view.spokeFace[index] = true
				view.offsets[#view.parts] = CFrame.new(p.at) * HALF_TURN
			end
		end
	end
end

-- Notes how each part looks when nothing is happening to it.
local function settle(view: BikeView)
	local isGhost, kit = view.isGhost, view.smooth
	for i, p in view.parts do
		local base = view.baseTransparency[i] or 0
		if isGhost then
			base = math.max(base, 0.7)
		end
		view.baseTransparency[i] = base
		view.paint[i] = p.Color
		-- A smooth part is painted in its vertices, so go by the ride's main colour, or the
		-- white of its wheels.
		local c = if not kit then p.Color elseif i > view.bodyParts then Theme.wheel else kit.colors[1]
		view.paintBright[i] = Vehicles.brightness({ c.R * 255, c.G * 255, c.B * 255 })
		p.Transparency = base
	end
end

-- Swap the blocks for the smooth model once that is made. Returns true if it did, so anyone
-- holding on to the parts can pick up the new ones.
function BikeView.refresh(view: BikeView): boolean
	if not view.waiting or view.debris then
		return false
	end
	local kit = RideModels.get(view.vehicleId)
	if not kit then
		return false
	end
	view.waiting = false
	for _, p in view.parts do
		p:Destroy()
	end
	for _, list in { view.parts, view.offsets, view.cframes, view.baseSizes, view.outlineParts, view.wheelParts, view.wheelSpokes, view.spokeWheel, view.spokeAt, view.spokeAngle } :: { { any } } do
		table.clear(list)
	end
	for _, map in { view.spokeOf, view.headParts, view.glowing, view.baseTransparency, view.paint, view.paintBright } :: { { [number]: any } } do
		table.clear(map)
	end
	view.smooth = kit
	buildSmooth(view, Vehicles.get(view.vehicleId) :: Vehicles.Vehicle, kit)
	settle(view)
	view.glowFlash = 0
	if view.scale ~= 1 then
		BikeView.setScale(view, view.scale)
	end
	return true
end

-- The same for a ride standing still in a window, which nothing else would redraw.
function BikeView.refreshStatic(view: BikeView): boolean
	if not view.waiting or not RideModels.get(view.vehicleId) then
		return false
	end
	BikeView.placeStatic(view, CFrame.new())
	return true
end

-- Builds the ride `vehicleId` (see shared/Vehicles). `parent` defaults to the workspace;
-- the shop passes a ViewportFrame's WorldModel for previews.
-- It starts smooth if that model has been made, or turns smooth when it is.
function BikeView.new(isGhost: boolean, vehicleId: string?, parent: Instance?, build: Build?): BikeView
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
		smooth = nil,
		waiting = false,
		splinters = {},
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
		wake = nil,
		own = nil,
		ownTip = nil,
		ownSecond = nil,
		spotlight = nil,
		spotlightParts = {},
		spotlightShown = false,
		specks = {},
		specksShown = false,
		trailLeft = 0,
		legend = nil,
		legendParts = {},
		legendShown = false,
		worn = nil,
		wornParts = {},
		wornColors = {},
		wornShown = false,
		wornOff = false,
		silk = nil,
		back = 0,
		turn = 0,
		outlineZ = wheelDepthOf(spec.wide) / 2 + OUTLINE_GAP,
		wheelParts = {},
		wheelAxles = {},
		wheelSpokes = {},
		spokeOf = {},
		spokeWheel = {},
		spokeAt = {},
		spokeAngle = {},
		spokeFace = {},
		speedX = 0,
		speedY = 0,
		wheelSpin = 0,
		wheelRadii = {},
		lastX = 0,
		flamesLit = false,
		fire = WheelFire.new(#spec.wheels),
		flames = nil,
		fireRide = spec.id,
		flameDepth = {},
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
	local colors, bodyGlow = paints(spec)
	view.white = BLACK:Lerp(WHITE, bodyGlow)

	-- A spirit takes its colours from its ride, so a repainted ride has one to match.
	if spec.spirit and not isGhost then
		local function share(c: Color3): { number }
			return { c.R, c.G, c.B }
		end
		local look = PhaseSpirit.palette(share(rgb(spec.body)), share(colors.accent), spec.spirit)
		for tint, c in look.colors do
			view.spiritColors[tint] = Color3.new(c[1], c[2], c[3])
		end
		view.spiritColors.shade = BLACK
		view.spiritColors.rim = colors.accent:Lerp(WHITE, 0.7)
		view.spirit = PhaseSpirit.new(spec.spirit, look.solid, look.density)
		view.aura = SpiritAura.new(PhaseSpirit.painted(spec.spirit))
	end

	local fire = if isGhost then nil else FireColors.get(spec.id)
	if fire then
		local main = rgb(fire.main)
		view.own, view.ownTip = main, rgb(fire.tip)
		view.ownSecond = if fire.second then rgb(fire.second) else nil
		local style = LegendPhase.styleOf(spec.id)
		local worn = RideAura.styleOf(spec.id)
		if style and not RideAura.isGrand(worn) then
			view.legend = LegendPhase.new(style, view.outlineZ)
		end
		if worn then
			for tint, c in RideAura.palette(spec.id) do
				view.wornColors[tint :: PhaseSpirit.Tint] = rgb(c)
			end
		end
		-- What a legendary's effects are drawn in, and the specks in any light trail.
		local paint = view.spiritColors
		paint.accent = paint.accent or main
		paint.fine = paint.fine or rgb(fire.tip)
		paint.bone = paint.bone or main:Lerp(WHITE, 0.75)
		paint.hot = paint.hot or main:Lerp(WHITE, 0.9)
		if spec.stone then
			paint.hide = rgb(RideAura.stone(spec.id))
		end
	end

	-- A wheel of radius r sits at y = r - R so it still meets the ground.
	for _, w in spec.wheels do
		table.insert(view.wheelAxles, Vector3.new(w.x, w.r - R, 0))
		table.insert(view.wheelRadii, w.r)
		table.insert(view.flameDepth, (w.w or wheelDepthOf(spec.wide)) / 2 + (w.z or 0))
	end
	local smooth = not isGhost and build ~= "blocks"
	local kit = if smooth then RideModels.get(spec.id) else nil
	local inWorld = parent == nil or parent:IsDescendantOf(workspace)
	if kit then
		view.smooth = kit
		buildSmooth(view, spec, kit)
	else
		buildBlocks(view, spec, colors)
		if smooth and (inWorld or RideModels.inWindows()) then
			view.waiting = true
			RideModels.load(spec.id, inWorld)
		end
	end

	settle(view)
	model.Parent = view.home
	return view
end

-- Feed the ride's motion into the fire and draw it.
local function updateFire(view: BikeView, pivot: CFrame, lit: boolean, dt: number)
	view.flamesLit = lit
	if view.isGhost or not (lit or view.flames) then
		return
	end
	local wheels = #view.wheelAxles
	local centres = table.create(wheels * 2) :: { number }
	local radii = table.create(wheels) :: { number }
	for w, axle in view.wheelAxles do
		local c = (pivot * CFrame.new(axle * view.scale)).Position
		centres[w * 2 - 1] = c.X
		centres[w * 2] = c.Y
		radii[w] = view.wheelRadii[w] * view.scale
	end
	-- The wheels roll at the ride's speed; anticlockwise is +.
	WheelFire.step(view.fire, view.speedX, view.speedY, -view.speedX / R, centres, radii, lit, dt)
	local flames = view.flames
	if not flames then
		local spec = Vehicles.get(view.vehicleId)
		flames = FlameView.new(view.model, view.flameDepth, not (spec and spec.solidWheels), view.fireRide)
		view.flames = flames
	end
	(flames :: FlameView.FlameView).back = view.back
	FlameView.update(flames :: FlameView.FlameView, view.fire, centres, radii, view.scale, lit, dt)
end

local function putOut(view: BikeView)
	view.flamesLit = false
	WheelFire.reset(view.fire)
	if view.flames then
		FlameView.clear(view.flames)
	end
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

-- The part one stroke of an effect is drawn with. A shape that hasn't been made yet has a
-- stand-in, which only shows if it is something small.
local PLAIN_MOST = 0.7 -- studs: as a plain square, anything bigger would look broken
local function strokePart(view: BikeView, st: PhaseSpirit.Stroke, color: Color3): BasePart
	local p: BasePart
	local template = if st.shape then AuraModels.get(st.shape) else nil
	if template then
		p = template:Clone() :: MeshPart
		p.Color = color
		p.Parent = view.model
	elseif st.tri then
		p = newWedge(view.model, "Spirit", Vector3.new(0.05, 0.1, 0.1), color)
	else
		p = newPart(view.model, "Spirit", Vector3.new(0.05, 0.1, 0.1), color, if st.round then Enum.PartType.Cylinder else nil)
	end
	p.Transparency = 1
	return p
end

-- Draw the strokes of a spirit, its aura or a legendary's effects on `parts`, which are made
-- the first time. `from` moves the whole drawing (in a shop window).
local function drawStrokes(view: BikeView, strokes: { PhaseSpirit.Stroke }, parts: { BasePart }, paint: { [PhaseSpirit.Tint]: Color3 }?, from: CFrame?)
	local colors = paint or view.spiritColors
	if #parts == 0 then
		for _, st in strokes do
			if st.shape then
				AuraModels.load(st.shape)
			end
			table.insert(parts, strokePart(view, st, colors[st.tint]))
		end
	end
	-- A race rival's aura is drawn as simply as with low graphics.
	local low = Graphics.isLow() or (paint ~= nil and view.back > 0)
	local moved: { BasePart } = {}
	local cframes: { CFrame } = {}
	for i, st in strokes do
		local p = parts[i]
		if st.alpha > 0 and not (low and st.detail) then
			local at = CFrame.new(st.x, st.y, st.z - view.back)
			local size: Vector3
			local shape = st.shape
			if shape and not p:IsA("MeshPart") then
				if AuraModels.get(shape) then
					p:Destroy()
					p = strokePart(view, st, colors[st.tint])
					parts[i] = p
				elseif st.len > PLAIN_MOST then
					continue
				end
			end
			if shape and p:IsA("MeshPart") then
				local form = AuraShapes.get(shape :: AuraShapes.Name)
				local k = st.len
				size = Vector3.new(form.size[1], form.size[2], form.size[3]) * k
				at *= CFrame.Angles(0, 0, st.angle)
				if st.turnY or st.turnX then
					at *= CFrame.Angles(0, st.turnY or 0, 0) * CFrame.Angles(st.turnX or 0, 0, 0)
				end
				if st.roll then
					at *= CFrame.Angles(0, 0, st.roll)
				end
				at *= CFrame.new(form.at[1] * k, form.at[2] * k, form.at[3] * k)
			elseif shape then
				size = Vector3.new(st.len, st.len, 0.05)
				at *= CFrame.Angles(0, 0, st.angle + HALF_PI / 2)
			elseif st.round then
				size = Vector3.new(0.05, st.width, st.width)
				at *= WHEEL_TURN
			elseif st.tri then
				size = Vector3.new(0.05, st.width, st.len)
				at *= CFrame.Angles(0, 0, st.angle) * (if st.tri > 0 then WEDGE_FRONT else WEDGE_BACK)
			else
				size = Vector3.new(st.len, st.width, 0.05)
				at *= CFrame.Angles(0, 0, st.angle)
			end
			-- Resizing a part costs far more than moving it, and most of a spirit is stiff.
			local old = p.Size
			if from and view.scale ~= 1 then
				p.Size = size -- made bigger below
			elseif math.abs(old.X - size.X) + math.abs(old.Y - size.Y) + math.abs(old.Z - size.Z) > 0.012 then
				p.Size = size
			end
			local clear = 1 - st.alpha
			if math.abs(p.Transparency - clear) > 0.004 or clear == 0 then
				p.Transparency = clear
			end
			local heat = st.heat
			if heat then
				-- In steps, so a part is only repainted when it shows.
				local want = colors[st.tint]:Lerp(colors.hot, math.round(math.clamp(heat, 0, 1) * 12) / 12)
				if p.Color ~= want then
					p.Color = want
				end
			end
			if from and view.scale ~= 1 then
				p.Size *= view.scale
				at = at - at.Position + at.Position * view.scale
			end
			table.insert(moved, p)
			table.insert(cframes, if from then from * at else at)
		elseif p.Transparency < 1 then
			p.Transparency = 1
		end
	end
	if from then
		for i, p in moved do -- in a window, which isn't part of the workspace
			p.CFrame = cframes[i]
		end
	else
		workspace:BulkMoveTo(moved, cframes, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

local function hideStrokes(parts: { BasePart })
	for _, p in parts do
		p.Transparency = 1
	end
end

-- The mythic version of setPhasing, plus the spirit itself.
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
				turn = math.atan2(dy, dx),
			})
		end
		edgeCache[view.vehicleId] = list
		edges = list
	end
	view.outlineEdges = edges
	return edges
end

local function updateSpotlight(view: BikeView, x: number, y: number, angle: number)
	if view.veil == 0 and not view.spotlightShown then
		return
	end
	local light = view.spotlight
	if not light then
		local edges: { Spotlight.Edge } = {}
		for _, e in outlineEdges(view) do
			table.insert(edges, { x = e.cf.X, y = e.cf.Y, angle = e.turn, len = e.len })
		end
		light = Spotlight.new(edges, view.outlineZ)
		view.spotlight = light
	end
	local s = light :: Spotlight.State
	Spotlight.step(s, x, y, angle, view.veil)
	if s.shown then
		drawStrokes(view, s.strokes, view.spotlightParts)
	elseif view.spotlightShown then
		hideStrokes(view.spotlightParts)
	end
	view.spotlightShown = s.shown
end

local function updateSpirit(view: BikeView, spirit: PhaseSpirit.State, x: number, y: number, angle: number, phasing: boolean, dt: number)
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
	updateSpotlight(view, x, y, angle)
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
	view.spotlightShown = false
	hideStrokes(view.spotlightParts)
end

local function updateLegend(view: BikeView, legend: LegendPhase.State, x: number, y: number, angle: number, phasing: boolean, dt: number)
	LegendPhase.step(legend, x, y, angle, phasing and view.scale == 1, dt)
	if legend.shown then
		drawStrokes(view, legend.strokes, view.legendParts)
	elseif view.legendShown then
		hideStrokes(view.legendParts)
	end
	view.legendShown = legend.shown
end

local function hideLegend(view: BikeView)
	view.trailLeft = 0
	if view.legend then
		LegendPhase.reset(view.legend)
	end
	view.legendShown = false
	hideStrokes(view.legendParts)
end

-- What a legendary wears, made the first time it is seen.
local function wornState(view: BikeView): RideAura.State?
	if view.worn or view.isGhost then
		return view.worn
	end
	local style = RideAura.styleOf(view.vehicleId)
	if style then
		local edges: { RideAura.Edge } = {}
		if RideAura.isGrand(style) then
			for _, e in outlineEdges(view) do
				-- Not round the wheels, which are rounder than their outline.
				local tyre = false
				for w, axle in view.wheelAxles do
					tyre = tyre or (Vector2.new(e.cf.X - axle.X, e.cf.Y - axle.Y).Magnitude < view.wheelRadii[w] * 1.12)
				end
				if not tyre then
					table.insert(edges, { x = e.cf.X, y = e.cf.Y, angle = e.turn, len = e.len })
				end
			end
		end
		view.worn = RideAura.new(style, view.outlineZ, edges)
	end
	return view.worn
end

local function hideWorn(view: BikeView)
	if view.worn then
		RideAura.reset(view.worn)
	end
	if view.silk then
		Wake.clear(view.silk)
	end
	view.wornShown = false
	hideStrokes(view.wornParts)
end

local function updateWorn(view: BikeView, pivot: CFrame, x: number, y: number, angle: number, chain: number, phasing: boolean, jumped: boolean, dt: number)
	if view.wornOff or view.scale ~= 1 then
		if view.wornShown then
			hideWorn(view)
		end
		return
	end
	local worn = wornState(view)
	if not worn then
		return
	end
	RideAura.step(worn, x, y, angle, if phasing then 1 elseif chain >= Config.Score.flameChain then 0.6 else 0, dt)
	drawStrokes(view, worn.strokes, view.wornParts, view.wornColors)
	view.wornShown = true
	if RideAura.isGrand(worn.style) then
		if not view.silk then
			view.silk = Wake.new(view.model, view.wheelAxles, view.wheelRadii, view.vehicleId, view.outlineZ, RideAura.SILK)
		end
		-- The brighter trail of the phase and of a perfect landing takes over from it.
		Wake.update(view.silk :: Wake.Wake, pivot, angle, view.scale, not phasing and view.trailLeft <= 0, jumped, dt, view.own, view.ownTip)
	end
end

-- A win animation is about to take the ride over: nothing may hang in the air where it was.
function BikeView.takeOff(view: BikeView)
	view.wornOff = true
	hideWorn(view)
end

-- The animation is over.
function BikeView.putOn(view: BikeView)
	view.wornOff = false
end

-- Light streaming off the ride: while phasing, and for a moment after a perfect landing.
local function updateWake(view: BikeView, pivot: CFrame, angle: number, phasing: boolean, jumped: boolean, dt: number)
	local lit = phasing or view.trailLeft > 0
	view.trailLeft = math.max(0, view.trailLeft - dt)
	if lit and not view.wake then
		view.wake = Wake.new(view.model, view.wheelAxles, view.wheelRadii, view.fireRide, view.outlineZ)
	end
	local wake = view.wake
	if wake then
		Wake.update(wake, pivot, angle, view.scale, lit, jumped, dt, view.own, view.ownTip, view.ownSecond)
		if wake.weave.shown then
			drawStrokes(view, wake.weave.strokes, view.specks)
		elseif view.specksShown then
			hideStrokes(view.specks)
		end
		view.specksShown = wake.weave.shown
	end
end

local function clearWake(view: BikeView)
	if view.wake then
		Wake.clear(view.wake)
	end
	view.specksShown = false
	hideStrokes(view.specks)
end

local function setPhasing(view: BikeView, phasing: boolean)
	if view.isGhost then
		return
	end
	local shimmer = if phasing then 0.42 + 0.14 * math.sin(os.clock() * 14) else 0
	for i, p in view.parts do
		p.Transparency = math.max(shimmer, view.baseTransparency[i])
	end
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
-- jumps swell further, and from a double up a cyan one chases it. A legendary's or a
-- mythic's is in its own colour and there from the first flip.
function BikeView.popPerfect(view: BikeView, flips: number?)
	local extra = math.clamp((flips or 1) - 1, 0, 3)
	local now = os.clock()
	addShell(view, view.white, now, 1.9 + 0.35 * extra, 0.55, 0.1)
	if extra > 0 or view.own then
		addShell(view, view.own or World.colors.outline, now + 0.08, 1.6 + 0.3 * extra, 0.55, 0.2)
	end
end

-- Perfect landing in a run: legendaries and mythics leave a light trail for a moment.
function BikeView.lightTrail(view: BikeView, flips: number)
	if view.own then
		view.trailLeft = TRAIL_TIME + TRAIL_PER_FLIP * math.min(flips, TRAIL_FLIPS)
	end
	if view.worn then
		RideAura.flare(view.worn, flips)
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
			p.Color = view.own or World.colors.outline -- the skin may have changed since they were made
			local e = (view.outlineEdges :: { Edge })[j]
			local o = e.cf
			-- Sit just behind the ride so the real one always reads on top.
			local at = o.Position * view.scale - Vector3.new(0, 0, 2 * view.outlineZ)
			p.Size = Vector3.new(e.len * view.scale + width, width, 0.05)
			p.CFrame = echo.anchor * (o - o.Position + at)
		end
	end
	local birth = if view.own and view.ownTip then ECHO_FAINT else ECHO_TRANSPARENCY
	for _, echo in view.echoes do
		local age = now - echo.born
		if age < ECHO_LIFETIME then
			local t = age / ECHO_LIFETIME
			local transparency = birth + (1 - birth) * t
			-- A legendary's turn from its main colour into the other one.
			local tint = if view.own and view.ownTip then view.own:Lerp(view.ownTip, t) else nil
			for _, p in echo.parts do
				p.Transparency = transparency
				if tint then
					p.Color = tint
				end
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
	local flying = view.parts
	local kit = view.smooth
	if kit then
		-- A smooth ride comes apart in a few big pieces, so little ones fly off with them.
		flying = table.clone(flying)
		for i = 1, SPLINTERS do
			local size = Vector3.new(rng:NextNumber(0.12, 0.5), rng:NextNumber(0.08, 0.22), rng:NextNumber(0.08, 0.3)) * view.scale
			local p = newPart(view.model, "Splinter", size, kit.colors[(i - 1) % #kit.colors + 1])
			p.CFrame = view.pivot * CFrame.new(rng:NextNumber(-1.8, 1.8) * view.scale, rng:NextNumber(-0.6, 1.4) * view.scale, rng:NextNumber(-0.5, 0.5)) * CFrame.Angles(0, 0, rng:NextNumber(0, TAU))
			table.insert(view.splinters, p)
			table.insert(flying, p)
		end
	end
	for _, p in flying do
		table.insert(debris, {
			part = p,
			-- Thrown every way, but mostly on the way the ride was already going.
			velocity = Vector3.new(view.speedX * rng:NextNumber(0.2, 0.7) + rng:NextNumber(-28, 28), rng:NextNumber(12, 55), rng:NextNumber(-4, 14)),
			spin = Vector3.new(0, 0, rng:NextNumber(-18, 18)),
		})
	end
	view.debris = debris
	view.debrisAge = 0
	putOut(view)
	hideEchoes(view)
	hideSpirit(view)
	hideLegend(view)
	hideWorn(view)
	clearWake(view)
end

function BikeView.reset(view: BikeView)
	view.debris = nil
	for _, p in view.splinters do
		p:Destroy()
	end
	table.clear(view.splinters)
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
	hideLegend(view)
	view.wornOff = false
	hideWorn(view)
	putOut(view)
	clearWake(view)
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

	BikeView.refresh(view)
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
	local pivot = CFrame.new(x, y, -view.back) * CFrame.Angles(0, view.turn, 0) * CFrame.Angles(0, 0, angle)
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
			if view.spokeFace[spokeIndex] then
				o *= HALF_TURN
			end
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

	updateFire(view, pivot, chain >= Config.Score.flameChain, dt)
	local jumped = math.abs(dx) > 50
	local spirit = view.spirit
	if spirit then
		updateSpirit(view, spirit, x, y, angle, phasing, dt)
		updateWake(view, pivot, angle, false, jumped, dt)
	else
		setPhasing(view, phasing)
		if not view.isGhost then
			updateEchoes(view, phasing and not Graphics.isLow())
			updateWake(view, pivot, angle, phasing, jumped, dt)
			if view.legend then
				updateLegend(view, view.legend, x, y, angle, phasing, dt)
			end
			updateWorn(view, pivot, x, y, angle, chain, phasing, jumped, dt)
		end
	end
	updateShells(view)
end

-- The colour a legendary's or a mythic's phase kicks in with; nil for other rides.
function BikeView.phaseColor(view: BikeView): Color3?
	return if view.spirit then view.spiritColors.accent else view.own
end

-- The colours a legendary's or a mythic's perfect landing bursts in; nil for other rides.
function BikeView.burstColors(view: BikeView): (Color3?, Color3?)
	return view.own, view.ownTip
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
	BikeView.refresh(view)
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

-- A legendary in a window, showing off what it wears; call it every frame, after placeStatic.
-- `cframe` is where the ride is put.
function BikeView.showWorn(view: BikeView, cframe: CFrame, dt: number)
	local worn = if view.wornOff then nil else wornState(view)
	if worn then
		RideAura.step(worn, 0, 0, 0, 0, dt)
		drawStrokes(view, worn.strokes, view.wornParts, view.wornColors, cframe)
		view.wornShown = true
	end
end

-- The same window at rest again.
function BikeView.hideWorn(view: BikeView)
	if view.wornShown then
		hideWorn(view)
	end
end

function BikeView.destroy(view: BikeView)
	view.model:Destroy()
end

return BikeView
