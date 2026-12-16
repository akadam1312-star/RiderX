--!strict
-- The bike's look: a cyan neon frame and rider on two ring wheels.
-- Also owns the bike's effects: subtle cyan flip outlines, a white outline burst on a
-- perfect landing, white flames round the wheels at 3+ flips in a chain (the wheels
-- themselves keep their dim glow), phase shimmer and the crash break-apart.
-- Used for both the player and the ghost.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Theme = require("./Theme")
local Vehicles = require(ReplicatedStorage.Shared.Vehicles)

type Shell = {
	parts: { BasePart },
	offsets: { CFrame },
	sizes: { Vector3 },
	born: number,
	maxScale: number,
	lifetime: number,
	startTransparency: number,
}

type Debris = {
	part: BasePart,
	velocity: Vector3,
	spin: Vector3,
}

type Flame = { wheel: number, index: number, left: WedgePart, right: WedgePart }

export type BikeView = {
	model: Model,
	home: Instance,
	isGhost: boolean,
	vehicleId: string,
	baseTransparency: { number },
	wheelRadii: { number },
	parts: { BasePart },
	offsets: { CFrame }, -- body-space CFrame for each part (wheels re-computed per frame)
	outlineParts: { number }, -- indices of parts copied into outline shells
	wheelParts: { BasePart },
	wheelAxles: { Vector3 },
	wheelSpokes: { BasePart },
	wheelSpin: number,
	lastX: number,
	flames: { Flame },
	flameParts: { BasePart },
	flamesLit: boolean,
	shells: { Shell },
	debris: { Debris }?,
	pivot: CFrame,
	cframes: { CFrame }, -- reused buffer for BulkMoveTo
}

local BikeView = {}

local R = Config.Bike.wheelRadius
local WHEEL_TURN = CFrame.Angles(0, math.pi / 2, 0) -- cylinder axis X -> Z
local SHELL_LIFETIME = 0.45
local SHELL_STAGGER = 0.07
local MAX_SHELLS_PER_FLIP = 3
local FLAME_TONGUES = 6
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
	if outline then
		table.insert(view.outlineParts, #view.parts)
	end
end

local DARK = Color3.fromRGB(18, 18, 22)
local LIGHT = Color3.fromRGB(225, 235, 235)
local GLASS = Color3.fromRGB(40, 90, 110)

local function rgb(c: { number }): Color3
	return Color3.fromRGB(c[1], c[2], c[3])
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
		outlineParts = {},
		wheelParts = {},
		wheelAxles = {},
		wheelSpokes = {},
		wheelSpin = 0,
		wheelRadii = {},
		lastX = 0,
		flames = {},
		flameParts = {},
		flamesLit = false,
		shells = {},
		debris = nil,
		pivot = CFrame.new(),
		cframes = {},
	}
	local colors: { [Vehicles.ColorKey]: Color3 } = {
		body = rgb(spec.body),
		accent = rgb(spec.accent),
		dark = DARK,
		light = LIGHT,
		glass = GLASS,
	}

	for i, shape in spec.shapes do
		local color = if isGhost then Theme.ghost else colors[shape.c]
		local outline = if shape.outline ~= nil then shape.outline else (shape.c == "body" or shape.c == "accent")
		local part: Part
		local offset: CFrame
		if shape.kind == "bar" then
			local a = Vector2.new(shape.x, shape.y)
			local d = Vector2.new(shape.x2 or shape.x, shape.y2 or shape.y) - a
			local t = shape.t or 0.2
			part = newPart(model, `Bar{i}`, Vector3.new(math.max(d.Magnitude, t), t, t), color)
			local mid = a + d / 2
			offset = CFrame.new(mid.X, mid.Y, 0) * CFrame.Angles(0, 0, math.atan2(d.Y, d.X))
		elseif shape.kind == "box" then
			part = newPart(model, `Box{i}`, Vector3.new(shape.w or 1, shape.h or 1, 1.1), color)
			offset = CFrame.new(shape.x, shape.y, 0) * CFrame.Angles(0, 0, shape.rot or 0)
		else
			local dia = shape.w or 1
			part = newPart(model, `Disc{i}`, Vector3.new(1.15, dia, dia), color, Enum.PartType.Cylinder)
			offset = CFrame.new(shape.x, shape.y, 0) * WHEEL_TURN
		end
		if shape.c == "dark" and not isGhost then
			part.Material = Enum.Material.SmoothPlastic
		end
		addPart(view, part, offset, outline)
		if shape.c == "glass" then
			view.baseTransparency[#view.parts] = 0.45
		end
	end

	-- Wheels: a soft white ring (outer disc with a dark disc in front of it) plus a spoke
	-- so spin reads. A wheel of radius r sits at y = r - R so it still meets the ground.
	local spokeColor = if isGhost then Theme.ghost else colors.body
	for i, w in spec.wheels do
		local r = w.r
		local axle = Vector3.new(w.x, r - R, 0)
		local ring = newPart(model, `Wheel{i}`, Vector3.new(0.35, 2 * r, 2 * r), Theme.wheel, Enum.PartType.Cylinder)
		addPart(view, ring, CFrame.new(axle) * WHEEL_TURN, true)
		table.insert(view.wheelParts, ring)
		table.insert(view.wheelAxles, axle)
		table.insert(view.wheelRadii, r)
		local inner = math.max(0.3, 2 * r - 0.45 * math.min(1, r))
		local hub = newPart(model, `Hub{i}`, Vector3.new(0.45, inner, inner), Theme.background, Enum.PartType.Cylinder)
		hub.Material = Enum.Material.SmoothPlastic
		addPart(view, hub, CFrame.new(axle) * WHEEL_TURN, false)
		local spoke = newPart(model, `Spoke{i}`, Vector3.new(0.15, math.max(0.2, 2 * r - 0.5), 0.5), spokeColor)
		addPart(view, spoke, CFrame.new(axle), false)
		table.insert(view.wheelSpokes, spoke)
	end

	-- White fire on each wheel, lit at a 3+ flip chain: flame tongues round the back
	-- of the rim that keep changing shape, like the wheel itself is burning. Each tongue
	-- is two wedges back to back (a triangle in side view). Hidden until lit.
	if not isGhost then
		for w = 1, #view.wheelParts do
			for t = 1, FLAME_TONGUES do
				local pair = {}
				for side = 1, 2 do
					local wedge = Instance.new("WedgePart")
					wedge.Name = `Flame{w}_{t}_{side}`
					wedge.Anchored = true
					wedge.CanCollide = false
					wedge.CanQuery = false
					wedge.CanTouch = false
					wedge.CastShadow = false
					wedge.Material = Enum.Material.Neon
					wedge.Color = Color3.new(1, 1, 1)
					wedge.Transparency = 1
					wedge.Size = Vector3.new(0.3, 0.5, 0.15)
					wedge.Parent = model
					table.insert(pair, wedge)
					table.insert(view.flameParts, wedge)
				end
				table.insert(view.flames, { wheel = w, index = t, left = pair[1], right = pair[2] })
			end
		end
	end

	for i, p in view.parts do
		local base = view.baseTransparency[i] or 0
		if isGhost then
			base = math.max(base, 0.7)
		end
		view.baseTransparency[i] = base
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

-- Move the flame tongues: they sit round the back half of each wheel (opposite the way
-- you ride, leaning up), and each one keeps stretching, shrinking and swaying.
local function updateFlames(view: BikeView, pivot: CFrame)
	if not view.flamesLit then
		return
	end
	local t = os.clock()
	local cframes: { CFrame } = {}
	for _, f in view.flames do
		local r = view.wheelRadii[f.wheel]
		local centre = (pivot * CFrame.new(view.wheelAxles[f.wheel])).Position
		-- Spread from straight up-back round to down-back, in world space.
		local u = (f.index - 0.5) / FLAME_TONGUES
		local n = math.noise(t * 7, f.index * 1.7, f.wheel * 3.1)
		local a = math.rad(70 + 170 * u) + n * 0.35
		local dir = Vector3.new(math.cos(a), math.sin(a), 0)
		-- Tongues near the top of the arc are the longest, like flames rising.
		local rise = 0.6 + 0.6 * math.max(0, math.sin(a))
		local len = r * rise * (0.55 + 0.45 * (math.noise(t * 11, f.index, f.wheel) + 0.5))
		local halfW = r * 0.22
		local base = CFrame.new(centre + dir * (r * 0.8 + len / 2)) * CFrame.Angles(0, 0, a - HALF_PI)
		local size = Vector3.new(0.3, math.max(0.1, len), halfW)
		f.left.Size = size
		f.right.Size = size
		local fade = 0.15 + 0.3 * math.abs(n)
		f.left.Transparency = fade
		f.right.Transparency = fade
		table.insert(cframes, base * CFrame.new(-halfW / 2, 0, 0.25) * CFrame.Angles(0, HALF_PI, 0))
		table.insert(cframes, base * CFrame.new(halfW / 2, 0, 0.25) * CFrame.Angles(0, -HALF_PI, 0))
	end
	workspace:BulkMoveTo(view.flameParts, cframes, Enum.BulkMoveMode.FireCFrameChanged)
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
		offsets = {},
		sizes = {},
		born = born,
		maxScale = maxScale,
		lifetime = lifetime,
		startTransparency = startTransparency,
	}
	for _, index in view.outlineParts do
		local src = view.parts[index]
		local copy = src:Clone() :: BasePart
		copy:ClearAllChildren()
		copy.Color = color
		copy.Material = Enum.Material.Neon
		copy.Transparency = 1
		copy.Parent = view.model
		table.insert(shell.parts, copy)
		table.insert(shell.offsets, view.cframes[index])
		table.insert(shell.sizes, src.Size)
	end
	table.insert(view.shells, shell)
end

-- A thin cyan outline pops out per flip; the nth flip of a chain stacks n outlines
-- (capped at 3), kept small and faint like the reference.
function BikeView.popOutline(view: BikeView, chainCount: number)
	local count = math.min(chainCount, MAX_SHELLS_PER_FLIP)
	local color = Theme.outline
	local now = os.clock()
	for i = 1, count do
		addShell(view, color, now + (i - 1) * SHELL_STAGGER, 1.1 + 0.08 * i, SHELL_LIFETIME, 0.4)
	end
end

-- Perfect landing: one white outline of the whole bike that swells out and fades.
function BikeView.popPerfect(view: BikeView)
	addShell(view, Color3.new(1, 1, 1), os.clock(), 1.9, 0.55, 0.1)
end

local function updateShells(view: BikeView)
	local now = os.clock()
	for i = #view.shells, 1, -1 do
		local shell = view.shells[i]
		local age = now - shell.born
		if age >= shell.lifetime then
			for _, p in shell.parts do
				p:Destroy()
			end
			table.remove(view.shells, i)
		elseif age >= 0 then
			local t = age / shell.lifetime
			local ease = 1 - (1 - t) ^ 3
			local scale = 1 + (shell.maxScale - 1) * ease
			for j, p in shell.parts do
				local o = shell.offsets[j]
				p.Size = shell.sizes[j] * scale
				p.CFrame = view.pivot * (o - o.Position + o.Position * scale)
				local t0 = shell.startTransparency
				p.Transparency = t0 + (1 - t0) * t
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
			velocity = Vector3.new(rng:NextNumber(-25, 25), rng:NextNumber(10, 40), 0),
			spin = Vector3.new(0, 0, rng:NextNumber(-12, 12)),
		})
	end
	view.debris = debris
	setFlames(view, false)
end

function BikeView.reset(view: BikeView)
	view.debris = nil
	view.wheelSpin = 0
	for _, shell in view.shells do
		for _, p in shell.parts do
			p:Destroy()
		end
	end
	table.clear(view.shells)
	setFlames(view, false)
	setPhasing(view, false)
	view.model.Parent = view.home
end

function BikeView.setVisible(view: BikeView, visible: boolean)
	view.model.Parent = if visible then view.home else nil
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
		for _, d in debris do
			d.velocity -= Vector3.new(0, Config.Physics.gravity * dt, 0)
			d.part.CFrame = (d.part.CFrame + d.velocity * dt) * CFrame.Angles(0, 0, d.spin.Z * dt)
			d.part.Transparency = math.min(1, d.part.Transparency + dt * 0.8)
		end
		updateShells(view)
		return
	end

	view.wheelSpin += (x - view.lastX) / R
	view.lastX = x
	local pivot = CFrame.new(x, y, 0) * CFrame.Angles(0, 0, angle)
	view.pivot = pivot

	-- Recompute wheel and spoke offsets with spin.
	local cframes = view.cframes
	for i, part in view.parts do
		local o = view.offsets[i]
		local wheelIndex = table.find(view.wheelSpokes, part)
		if wheelIndex then
			-- Smaller wheels turn faster for the same distance.
			local turn = view.wheelSpin * R / view.wheelRadii[wheelIndex]
			o = CFrame.new(view.wheelAxles[wheelIndex]) * CFrame.Angles(0, 0, -turn)
		end
		cframes[i] = o
	end
	local world = table.create(#cframes) :: { CFrame }
	for i, o in cframes do
		world[i] = pivot * o
	end
	workspace:BulkMoveTo(view.parts, world, Enum.BulkMoveMode.FireCFrameChanged)

	setFlames(view, chain >= Config.Score.flameChain)
	updateFlames(view, pivot)
	setPhasing(view, phasing)
	updateShells(view)
end

-- Pose the ride once at `cframe` without the per-frame machinery (shop previews).
function BikeView.placeStatic(view: BikeView, cframe: CFrame)
	for i, p in view.parts do
		p.CFrame = cframe * view.offsets[i]
	end
end

function BikeView.destroy(view: BikeView)
	view.model:Destroy()
end

return BikeView
