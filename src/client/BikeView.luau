--!strict
-- The bike's look: a cyan neon frame and rider on two ring wheels.
-- Also owns the bike's effects: flip outline pops, white-hot wheels at 3+ flips,
-- phase shimmer and the crash break-apart. Used for both the player and the ghost.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Theme = require("./Theme")

type Shell = {
	parts: { BasePart },
	offsets: { CFrame },
	sizes: { Vector3 },
	born: number,
	maxScale: number,
}

type Debris = {
	part: BasePart,
	velocity: Vector3,
	spin: Vector3,
}

export type BikeView = {
	model: Model,
	isGhost: boolean,
	parts: { BasePart },
	offsets: { CFrame }, -- body-space CFrame for each part (wheels re-computed per frame)
	outlineParts: { number }, -- indices of parts copied into outline shells
	wheelParts: { BasePart },
	wheelAxles: { Vector3 },
	wheelSpokes: { BasePart },
	wheelSpin: number,
	lastX: number,
	hot: boolean,
	hotFx: { Instance },
	shells: { Shell },
	debris: { Debris }?,
	pivot: CFrame,
	cframes: { CFrame }, -- reused buffer for BulkMoveTo
}

local BikeView = {}

local R = Config.Bike.wheelRadius
local H = Config.Bike.halfWheelBase
local WHEEL_TURN = CFrame.Angles(0, math.pi / 2, 0) -- cylinder axis X -> Z
local SHELL_LIFETIME = 0.45
local SHELL_STAGGER = 0.07
local MAX_SHELLS_PER_FLIP = 5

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

local function addBar(view: BikeView, name: string, a: Vector2, b: Vector2, thickness: number, color: Color3)
	local d = b - a
	local len = d.Magnitude
	local mid = (a + b) / 2
	local part = newPart(view.model, name, Vector3.new(len, thickness, thickness), color)
	local offset = CFrame.new(mid.X, mid.Y, 0) * CFrame.Angles(0, 0, math.atan2(d.Y, d.X))
	addPart(view, part, offset, true)
end

function BikeView.new(isGhost: boolean): BikeView
	local model = Instance.new("Model")
	model.Name = if isGhost then "GhostBike" else "Bike"
	local view: BikeView = {
		model = model,
		isGhost = isGhost,
		parts = {},
		offsets = {},
		outlineParts = {},
		wheelParts = {},
		wheelAxles = {},
		wheelSpokes = {},
		wheelSpin = 0,
		lastX = 0,
		hot = false,
		hotFx = {},
		shells = {},
		debris = nil,
		pivot = CFrame.new(),
		cframes = {},
	}
	local color = if isGhost then Theme.ghost else Theme.bike
	local v2 = Vector2.new

	-- Frame
	addBar(view, "ChainStay", v2(-H, 0), v2(0, 0.4), 0.3, color)
	addBar(view, "SeatStay", v2(-H, 0), v2(-0.6, 1.4), 0.25, color)
	addBar(view, "SeatTube", v2(0, 0.4), v2(-0.6, 1.4), 0.3, color)
	addBar(view, "TopTube", v2(-0.6, 1.4), v2(1.3, 1.6), 0.3, color)
	addBar(view, "DownTube", v2(0, 0.4), v2(1.3, 1.6), 0.35, color)
	addBar(view, "Fork", v2(1.3, 1.6), v2(H, 0), 0.3, color)
	addBar(view, "Bars", v2(1.3, 1.6), v2(1.05, 2.2), 0.25, color)
	-- Rider
	addBar(view, "Torso", v2(-0.5, 1.7), v2(0.25, 2.75), 0.55, color)
	addBar(view, "Arm", v2(0.2, 2.55), v2(1.05, 2.15), 0.25, color)
	addBar(view, "Leg", v2(-0.4, 1.7), v2(0.2, 0.6), 0.3, color)
	local head = newPart(model, "Head", Vector3.new(0.9, 0.9, 0.9), color, Enum.PartType.Ball)
	addPart(view, head, CFrame.new(0.45, 3.15, 0), true)

	-- Wheels: a neon ring (outer disc with a dark disc in front of it) plus a spoke so spin reads.
	for i, axleX in { -H, H } do
		local axle = Vector3.new(axleX, 0, 0)
		local ring = newPart(model, `Wheel{i}`, Vector3.new(0.35, 2 * R, 2 * R), Theme.wheelIdle, Enum.PartType.Cylinder)
		addPart(view, ring, CFrame.new(axle) * WHEEL_TURN, true)
		table.insert(view.wheelParts, ring)
		table.insert(view.wheelAxles, axle)
		local hub = newPart(model, `Hub{i}`, Vector3.new(0.45, 2 * R - 0.45, 2 * R - 0.45), Theme.background, Enum.PartType.Cylinder)
		hub.Material = Enum.Material.SmoothPlastic
		addPart(view, hub, CFrame.new(axle) * WHEEL_TURN, false)
		local spoke = newPart(model, `Spoke{i}`, Vector3.new(0.15, 2 * R - 0.5, 0.5), color)
		addPart(view, spoke, CFrame.new(axle), false)
		table.insert(view.wheelSpokes, spoke)
	end

	if isGhost then
		for _, p in view.parts do
			p.Transparency = 0.7
		end
	end
	model.Parent = workspace
	return view
end

-- White-hot wheels: white neon, a light, and white sparks trailing off each wheel.
local function setHot(view: BikeView, hot: boolean)
	if view.hot == hot or view.isGhost then
		return
	end
	view.hot = hot
	for _, fx in view.hotFx do
		fx:Destroy()
	end
	table.clear(view.hotFx)
	for _, wheel in view.wheelParts do
		wheel.Color = if hot then Theme.wheelHot else Theme.wheelIdle
		if hot then
			local light = Instance.new("PointLight")
			light.Color = Theme.wheelHot
			light.Range = 9
			light.Brightness = 3
			light.Parent = wheel
			table.insert(view.hotFx, light)
			local att = Instance.new("Attachment")
			att.Parent = wheel
			table.insert(view.hotFx, att)
			local fire = Instance.new("ParticleEmitter")
			fire.Color = ColorSequence.new(Theme.wheelHot, Theme.bike)
			fire.LightEmission = 1
			fire.LightInfluence = 0
			fire.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.9), NumberSequenceKeypoint.new(1, 0) })
			fire.Transparency = NumberSequence.new(0, 1)
			fire.Lifetime = NumberRange.new(0.2, 0.35)
			fire.Rate = 80
			fire.Speed = NumberRange.new(1, 4)
			fire.SpreadAngle = Vector2.new(180, 180)
			fire.Parent = att
		end
	end
end

local function setPhasing(view: BikeView, phasing: boolean)
	if view.isGhost then
		return
	end
	local transparency = if phasing then 0.45 + 0.25 * math.sin(os.clock() * 30) else 0
	for _, p in view.parts do
		p.Transparency = transparency
	end
end

-- One outline pops out per flip; the nth flip of a chain stacks n outlines (capped).
function BikeView.popOutline(view: BikeView, chainCount: number)
	local count = math.min(chainCount, MAX_SHELLS_PER_FLIP)
	local color = if chainCount >= Config.Score.glowChain then Theme.wheelHot else Theme.bike
	local now = os.clock()
	for i = 1, count do
		local shell: Shell = { parts = {}, offsets = {}, sizes = {}, born = now + (i - 1) * SHELL_STAGGER, maxScale = 1.25 + 0.18 * i }
		for _, index in view.outlineParts do
			local src = view.parts[index]
			local copy = src:Clone() :: BasePart
			copy:ClearAllChildren()
			copy.Color = color
			copy.Transparency = 1
			copy.Parent = view.model
			table.insert(shell.parts, copy)
			table.insert(shell.offsets, view.cframes[index])
			table.insert(shell.sizes, src.Size)
		end
		table.insert(view.shells, shell)
	end
end

local function updateShells(view: BikeView)
	local now = os.clock()
	for i = #view.shells, 1, -1 do
		local shell = view.shells[i]
		local age = now - shell.born
		if age >= SHELL_LIFETIME then
			for _, p in shell.parts do
				p:Destroy()
			end
			table.remove(view.shells, i)
		elseif age >= 0 then
			local t = age / SHELL_LIFETIME
			local ease = 1 - (1 - t) ^ 3
			local scale = 1 + (shell.maxScale - 1) * ease
			for j, p in shell.parts do
				local o = shell.offsets[j]
				p.Size = shell.sizes[j] * scale
				p.CFrame = view.pivot * (o - o.Position + o.Position * scale)
				p.Transparency = 0.15 + 0.85 * t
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
	setHot(view, false)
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
	setHot(view, false)
	setPhasing(view, false)
	view.model.Parent = workspace
end

function BikeView.setVisible(view: BikeView, visible: boolean)
	view.model.Parent = if visible then workspace else nil
end

-- Place the bike. `chain` and `phasing` drive the effects (pass 0/false for the ghost).
function BikeView.update(view: BikeView, x: number, y: number, angle: number, chain: number, phasing: boolean, dt: number)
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
	local spin = CFrame.Angles(0, 0, -view.wheelSpin)
	local cframes = view.cframes
	for i, part in view.parts do
		local o = view.offsets[i]
		local wheelIndex = table.find(view.wheelSpokes, part)
		if wheelIndex then
			o = CFrame.new(view.wheelAxles[wheelIndex]) * spin
		end
		cframes[i] = o
	end
	local world = table.create(#cframes) :: { CFrame }
	for i, o in cframes do
		world[i] = pivot * o
	end
	workspace:BulkMoveTo(view.parts, world, Enum.BulkMoveMode.FireCFrameChanged)

	setHot(view, chain >= Config.Score.glowChain)
	setPhasing(view, phasing)
	updateShells(view)
end

function BikeView.destroy(view: BikeView)
	view.model:Destroy()
end

return BikeView
