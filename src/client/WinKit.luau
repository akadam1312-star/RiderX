--!strict
-- What the win animations share: glowing parts, the finish gate and the ride as loose
-- pieces, impact frames, sparks. client/WinFx plays the animations; the biggest ones have
-- files of their own (WinBlackHole, WinCuts, WinDragon).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BikeView = require("./BikeView")
local Config = require(ReplicatedStorage.Shared.Config)
local Ink = require(ReplicatedStorage.Shared.Ink)
local LevelView = require("./LevelView")
local Theme = require("./Theme")
local Track = require(ReplicatedStorage.Shared.Track)
local World = require("./World")

export type Context = {
	bike: BikeView.BikeView,
	level: Track.CompiledLevel,
	x: number,
	y: number,
	angle: number,
	-- A level finish: the time, stars and points fill the middle of the screen, so the
	-- action is framed below them, YOU WON stays off and flashes go behind the numbers.
	underHud: boolean?,
}

local R = Config.Bike.wheelRadius
local NEAR_FINISH = 60 -- studs; further from the finish than this (the debug menu) there is no gate
local WHITE = Color3.new(1, 1, 1)

-- A colour as black, white or a grey between them, with hard contrast.
local function inkOf(c: Color3): Color3
	local v = Ink.smooth((0.3 * c.R + 0.59 * c.G + 0.11 * c.B - 0.05) / 0.85)
	return Color3.new(v, v, v)
end

-- On a level finish the camera is this much nearer than the animations ask for: they are
-- laid out small, for the part of the screen below the numbers.
local LEVEL_ZOOM = 0.55

export type Step = (t: number, dt: number) -> ()

export type Show = {
	folder: Folder,
	gui: ScreenGui,
	flash: Frame,
	won: TextLabel,
	wonScale: UIScale,
	wonAt: number?,
	focus: Vector3,
	distance: number,
	view: CFrame?, -- set by an animation that places the camera itself
	low: number?, -- on a level finish: how far below mid-screen the ground sits, as a share of the screen (GROUND_DROP if not set)
	quick: number?, -- how fast the camera follows focus and distance (6 if not set)
	undo: (() -> ())?, -- gives back what an animation changed outside its folder
	shakeUntil: number,
	jolt: Vector3, -- shoves the camera by this much, on top of any shake (Z = roll, radians)
	hiddenFinish: { BasePart },
	hiddenSigns: { BillboardGui },
	bike: BikeView.BikeView,
	extraViews: { BikeView.BikeView },
	started: number,
	step: Step,
}

local rng = Random.new()

local function neon(name: string, size: Vector3, cf: CFrame, color: Color3, parent: Instance, shape: Enum.PartType?): Part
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
	p.CFrame = cf
	if shape then
		p.Shape = shape
	end
	p.Parent = parent
	return p
end

local function easeOutBack(u: number): number
	local c = 2.2
	local v = u - 1
	return 1 + (c + 1) * v * v * v + c * v * v
end

local function clamp01(u: number): number
	return math.clamp(u, 0, 1)
end

-- Slam "YOU WON" onto the screen.
local function showWon(fx: Show)
	fx.wonAt = os.clock()
end

-- An impact frame: a white flash, a hard black frame, then fade back.
local function impactFrame(fx: Show, t: number, at: number)
	local dt = t - at
	if dt < 0 then
		return
	elseif dt < 0.05 then
		fx.flash.BackgroundColor3 = WHITE
		fx.flash.BackgroundTransparency = 0
	elseif dt < 0.12 then
		fx.flash.BackgroundColor3 = Color3.new(0, 0, 0)
		fx.flash.BackgroundTransparency = 0.05
	elseif dt < 0.2 then
		fx.flash.BackgroundColor3 = WHITE
		fx.flash.BackgroundTransparency = 0.3
	else
		fx.flash.BackgroundTransparency = math.min(1, 0.3 + (dt - 0.2) * 3)
	end
end

local function shake(fx: Show, seconds: number)
	fx.shakeUntil = os.clock() + seconds
end

local function groundAt(level: Track.CompiledLevel, x: number, fallback: number): number
	return Track.heightAt(level, x) or fallback
end

-- The level's own parts called `name` near x.
local function finishParts(name: string, x: number): { BasePart }
	local found: { BasePart } = {}
	local level = workspace:FindFirstChild("Level")
	if level then
		for _, d in level:GetDescendants() do
			if d:IsA("BasePart") and d.Name == name and math.abs((d :: BasePart).Position.X - x) < NEAR_FINISH then
				table.insert(found, d :: BasePart)
			end
		end
	end
	return found
end

-- A part of the finish gate: where it sits in the gate, its size and how see-through it is.
export type GatePiece = { part: BasePart, rel: CFrame, size: Vector3, clear: number }

-- The faint light hanging in the gate, which has nothing solid to break or fall.
local function isLight(g: GatePiece): boolean
	return g.clear > 0.5
end

-- A copy of the finish gate we can throw around, and where it stands (its line, on the
-- ground); the level's own one is hidden. Away from a finish it stands where you are.
local function takeGate(fx: Show, ctx: Context): ({ GatePiece }, CFrame)
	local finishX = ctx.level.def.finishX
	local x = if math.abs(finishX - ctx.x) < NEAR_FINISH then finishX else ctx.x
	local at = CFrame.new(x, groundAt(ctx.level, x, ctx.y - R), 0)
	local pieces: { GatePiece } = {}
	for _, part in LevelView.gate(at, "WinGate", fx.folder) do
		table.insert(pieces, { part = part, rel = at:Inverse() * part.CFrame, size = part.Size, clear = part.Transparency })
	end
	for _, part in finishParts("Finish", ctx.x) do
		part.LocalTransparencyModifier = 1
		table.insert(fx.hiddenFinish, part)
	end
	return pieces, at
end

-- The gate cut into chunks, for when it comes apart. It looks the same until they move.
local function cutGate(fx: Show, gate: { GatePiece }): { GatePiece }
	local chunks: { GatePiece } = {}
	for _, g in gate do
		local tall = g.size.Y > g.size.X
		local count = if isLight(g) then 1 else math.max(1, math.round(math.max(g.size.X, g.size.Y) / 3))
		local step = if tall then Vector3.new(0, g.size.Y / count, 0) else Vector3.new(g.size.X / count, 0, 0)
		local size = if tall then Vector3.new(g.size.X, step.Y, g.size.Z) else Vector3.new(step.X, g.size.Y, g.size.Z)
		for i = 1, count do
			local part = if i == 1 then g.part else g.part:Clone() :: BasePart
			part.Size = size
			part.Parent = fx.folder
			table.insert(chunks, { part = part, rel = g.rel * CFrame.new(step * (i - (count + 1) / 2)), size = size, clear = g.clear })
		end
	end
	return chunks
end

-- Fade a piece: 0 as it was, 1 gone.
local function fadeGate(g: GatePiece, fade: number)
	g.part.Transparency = g.clear + (1 - g.clear) * fade
end

export type Piece = { part: BasePart, rel: CFrame, size: Vector3 }

-- A static copy of the bike as loose parts (positions relative to its pivot), with the
-- real bike hidden.
local function copyBike(fx: Show): { Piece }
	local bike = fx.bike
	local pieces: { Piece } = {}
	local inv = bike.pivot:Inverse()
	BikeView.steadyGlow(bike, 0) -- copy its real paint, even in the middle of a flash
	for _, p in bike.parts do
		if p.Transparency < 1 then
			local c = p:Clone() :: BasePart
			for _, child in c:GetChildren() do
				if not child:IsA("SpecialMesh") then -- round helmets keep their shape
					child:Destroy()
				end
			end
			c.Parent = fx.folder
			table.insert(pieces, { part = c, rel = inv * p.CFrame, size = p.Size })
		end
	end
	BikeView.setVisible(bike, false)
	return pieces
end

local function placePieces(pieces: { Piece }, pivot: CFrame)
	for _, pc in pieces do
		pc.part.CFrame = pivot * pc.rel
	end
end

local function fireworkColors(): { Color3 }
	return {
		World.colors.outline,
		Theme.star,
		Color3.fromRGB(240, 90, 200),
		World.colors.zone,
		WHITE,
	}
end

export type Spark = { part: BasePart, vel: Vector3, born: number, life: number, drag: number, fall: number }

-- Loose glowing bits that fly, sag and fade; step them every frame.
local function stepSparks(sparks: { Spark }, t: number, dt: number)
	for i = #sparks, 1, -1 do
		local s = sparks[i]
		local age = t - s.born
		if age >= s.life then
			s.part:Destroy()
			table.remove(sparks, i)
		else
			s.vel -= Vector3.new(0, s.fall * dt, 0)
			s.vel *= math.exp(-s.drag * dt)
			s.part.CFrame = CFrame.new(s.part.Position + s.vel * dt)
			s.part.Transparency = (age / s.life) ^ 1.5
		end
	end
end

-- A ring of sparks bursting out from `at` (a firework, a starburst).
local function burstAt(fx: Show, sparks: { Spark }, at: Vector3, t: number, color: Color3, count: number, speed: number)
	for i = 1, count do
		local a = i / count * 2 * math.pi + rng:NextNumber(-0.1, 0.1)
		local sp = neon("Spark", Vector3.new(0.7, 0.7, 0.7), CFrame.new(at), color:Lerp(WHITE, rng:NextNumber(0, 0.4)), fx.folder, Enum.PartType.Ball)
		local v = speed * rng:NextNumber(0.8, 1.1)
		table.insert(sparks, {
			part = sp,
			vel = Vector3.new(math.cos(a) * v, math.sin(a) * v, rng:NextNumber(-4, 4)),
			born = t,
			life = rng:NextNumber(1.1, 1.6),
			drag = 2.2,
			fall = 14,
		})
	end
	-- A quick white core.
	local core = neon("Core", Vector3.one * 3, CFrame.new(at), WHITE, fx.folder, Enum.PartType.Ball)
	table.insert(sparks, { part = core, vel = Vector3.zero, born = t, life = 0.25, drag = 0, fall = 0 })
end

-- A band of light on the ground that shoots out both ways from x and fades.
export type Wave = { part: BasePart, born: number, x: number, y: number, width: number }
local function stepWave(w: Wave?, t: number)
	if not w then
		return
	end
	local u = clamp01((t - w.born) / 0.7)
	local d = 2 + w.width * (1 - (1 - u) ^ 2)
	w.part.Size = Vector3.new(d, 0.5 * (1 - u) + 0.1, 3)
	w.part.CFrame = CFrame.new(w.x, w.y + 0.1, 0)
	w.part.Transparency = 0.1 + 0.9 * u
end

-- Rear-wheel pivot height for a wheelie of `angle` (back wheel stays on the ground).
local REAR = 1.6
local function wheelieY(ground: number, angle: number): number
	return ground + R + REAR * math.sin(angle)
end

-- A dark sheet between the track and the scenery, so the light in front stands out. It
-- starts clear: set its Transparency.
local function newVeil(fx: Show, ctx: Context): BasePart
	local veil = neon("Veil", Vector3.new(700, 500, 0.2), CFrame.new(ctx.x, ctx.y, -8), Color3.new(0, 0, 0), fx.folder)
	veil.Material = Enum.Material.SmoothPlastic
	veil.Transparency = 1
	return veil
end

-- Slivers of light that fly, sag and fade, drawn with a brush (client/Brush), in its space.
export type Streak = {
	x: number,
	y: number,
	vx: number,
	vy: number,
	z: number,
	born: number,
	life: number,
	drag: number,
	fall: number,
	width: number,
	tint: Ink.Tint,
}

local SPRAY_TINTS: { Ink.Tint } = { "hot", "warm", "edge" }

-- Throw `count` of them out of (x, y), between two angles.
local function spray(list: { Streak }, x: number, y: number, t: number, count: number, speed: number, from: number, to: number, life: number, fall: number, tints: { Ink.Tint }?)
	local paint = tints or SPRAY_TINTS
	for i = 1, count do
		local a = from + (to - from) * (i - rng:NextNumber(0, 1)) / count
		local v = speed * rng:NextNumber(0.35, 1.15)
		table.insert(list, {
			x = x,
			y = y,
			vx = math.cos(a) * v,
			vy = math.sin(a) * v,
			z = rng:NextNumber(-1, 3),
			born = t,
			life = life * rng:NextNumber(0.6, 1.2),
			drag = 2,
			fall = fall,
			width = rng:NextNumber(0.25, 0.55),
			tint = paint[(i - 1) % #paint + 1],
		})
	end
end

local function drawStreaks(line: Ink.Line, list: { Streak }, t: number, dt: number)
	for i = #list, 1, -1 do
		local s = list[i]
		local age = (t - s.born) / s.life
		if age >= 1 then
			list[i] = list[#list]
			list[#list] = nil
			continue
		end
		local slow = math.exp(-s.drag * dt)
		s.vx *= slow
		s.vy = s.vy * slow - s.fall * dt
		s.x += s.vx * dt
		s.y += s.vy * dt
		local tail = 0.055
		Ink.sliver(line, s.x - s.vx * tail, s.y - s.vy * tail, s.x, s.y, s.z, s.width * (1 - 0.5 * age), 1 - age ^ 2, s.tint, 2)
	end
end

-- A fireball: round puffs that swell out of a point and burn down to nothing. Set its
-- `step` going with its age in seconds.
type Puff = { part: BasePart, x: number, y: number, size: number, late: number }
local function newFireball(fx: Show, at: Vector3, size: number, count: number): (number) -> ()
	local puffs: { Puff } = {}
	for i = 1, count do
		local a = Ink.hash(i, 61) * 2 * math.pi
		local far = size * Ink.hash(i, 62) ^ 0.6
		local hot = i <= count // 3
		local p = neon("Puff", Vector3.one, CFrame.new(at), if hot then Color3.fromRGB(255, 248, 232) else Theme.star:Lerp(Color3.fromRGB(255, 130, 60), 0.6 * Ink.hash(i, 63)), fx.folder, Enum.PartType.Ball)
		p.Transparency = 1
		puffs[i] = { part = p, x = math.cos(a) * far * (if hot then 0.5 else 1), y = math.sin(a) * far * (if hot then 0.5 else 1), size = size * (0.45 + 0.5 * Ink.hash(i, 64)), late = 0.12 * Ink.hash(i, 65) }
	end
	return function(age: number)
		for i, p in puffs do
			local u = (age - p.late) / (0.4 + 0.3 * Ink.hash(i, 66))
			if u <= 0 or u >= 1 then
				p.part.Transparency = 1
				continue
			end
			local out = 1 - (1 - u) ^ 3
			p.part.Transparency = 0.1 + 0.9 * math.max(0, u - 0.45) / 0.55
			p.part.Size = Vector3.one * math.max(0.05, p.size * math.min(1, u * 7) * (1 - 0.6 * u))
			p.part.CFrame = CFrame.new(at + Vector3.new(p.x * (0.45 + 0.55 * out), p.y * (0.45 + 0.55 * out) + size * 0.5 * u * u, if i <= count // 3 then 1 else 0))
		end
	end
end

return {
	LEVEL_ZOOM = LEVEL_ZOOM,
	inkOf = inkOf,
	newFireball = newFireball,
	newVeil = newVeil,
	spray = spray,
	drawStreaks = drawStreaks,
	neon = neon,
	easeOutBack = easeOutBack,
	clamp01 = clamp01,
	showWon = showWon,
	impactFrame = impactFrame,
	shake = shake,
	groundAt = groundAt,
	finishParts = finishParts,
	isLight = isLight,
	takeGate = takeGate,
	cutGate = cutGate,
	fadeGate = fadeGate,
	copyBike = copyBike,
	placePieces = placePieces,
	fireworkColors = fireworkColors,
	stepSparks = stepSparks,
	burstAt = burstAt,
	stepWave = stepWave,
	wheelieY = wheelieY,
	rng = rng,
}
