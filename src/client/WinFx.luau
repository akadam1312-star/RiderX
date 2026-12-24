--!strict
-- Win animations, played when you win a race or finish a level (and from the debug menu
-- to try them). On a level they run under the finish numbers: see Context.underHud.
-- Purely cosmetic: the run is already over, so these take over the bike's look and the
-- camera until the next run starts.
--
--   monster       the finish gate sweeps past you and you grow into a huge glowing
--                 monster truck with fire wheels
--   reassemble    you blow apart, the pieces slam back together up high (impact
--                 frame), then hang there glowing, swinging like a pendulum
--   squish        the gate slams down on you and squishes you flat (nothing breaks), and
--                 YOU WON rises out of the squished ride
--   breakthrough  you smash through the gate, the pieces burst round you, and you ride
--                 on with fire on the ground and your wheels until you leave the screen
--   fireworks     you pop a wheelie and hold it while shells go up and burst overhead
--   liftoff       you tip up onto the back wheel, engines fire, and you blast off out of
--                 the top of the screen; a starburst goes off where you left
--   slam          crouch, leap, three backflips, then slam down: shockwave, cracks, dust
--   blackhole     a black hole opens past the gate, swallows the gate and then you (in
--                 stretched pieces), snaps shut and spits you back out onto the track
--   headon        seen from the front: the camera swings round to face you, you charge
--                 straight at it and stop just short, between fire jets, with the gate
--                 standing across the road behind you

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local BikeView = require("./BikeView")
local FlameView = require("./FlameView")
local LevelArt = require(ReplicatedStorage.Shared.LevelArt)
local LevelView = require("./LevelView")
local Config = require(ReplicatedStorage.Shared.Config)
local Theme = require("./Theme")
local Track = require(ReplicatedStorage.Shared.Track)
local World = require("./World")

export type Kind = "monster" | "reassemble" | "squish" | "breakthrough" | "fireworks" | "liftoff" | "slam" | "blackhole" | "headon" | "basic"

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

local WinFx = {}

local R = Config.Bike.wheelRadius
local NEAR_FINISH = 60 -- studs; further from the finish than this (the debug menu) there is no gate
local CAMERA_DISTANCE = 80
local CAMERA_EASE = 0.35 -- seconds to move over from the riding camera
local GROUND_DROP = 0.34 -- on a level finish the ground sits this far below mid-screen
local RENDER_NAME = "PhaseFlipperWinFx"
local WHITE = Color3.new(1, 1, 1)

type Step = (t: number, dt: number) -> ()

type Player_ = {
	folder: Folder,
	gui: ScreenGui,
	flash: Frame,
	won: TextLabel,
	wonScale: UIScale,
	wonAt: number?,
	focus: Vector3,
	distance: number,
	view: CFrame?, -- set by an animation that places the camera itself
	shakeUntil: number,
	hiddenFinish: { BasePart },
	hiddenSigns: { BillboardGui },
	bike: BikeView.BikeView,
	extraViews: { BikeView.BikeView },
	started: number,
	step: Step,
}

local current: Player_? = nil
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

local function buildOverlay(): (ScreenGui, Frame, TextLabel, UIScale)
	local gui = Instance.new("ScreenGui")
	gui.Name = "WinFx"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 20
	local flash = Instance.new("Frame")
	flash.Size = UDim2.fromScale(1, 1)
	flash.BackgroundColor3 = WHITE
	flash.BackgroundTransparency = 1
	flash.BorderSizePixel = 0
	flash.Parent = gui
	local won = Instance.new("TextLabel")
	won.AnchorPoint = Vector2.new(0.5, 0.5)
	won.Position = UDim2.fromScale(0.5, 0.3)
	won.Size = UDim2.fromScale(0.7, 0.18)
	won.BackgroundTransparency = 1
	won.Font = Enum.Font.GothamBlack
	won.TextScaled = true
	won.Text = "YOU WON"
	won.TextColor3 = WHITE
	won.TextTransparency = 1
	won.Parent = gui
	local stroke = Instance.new("UIStroke")
	stroke.Color = World.colors.outline
	stroke.Thickness = 3
	stroke.Transparency = 1
	stroke.Parent = won
	local scale = Instance.new("UIScale")
	scale.Parent = won
	local player = Players.LocalPlayer
	gui.Parent = player and player:FindFirstChildOfClass("PlayerGui") or nil
	return gui, flash, won, scale
end

-- Slam "YOU WON" onto the screen.
local function showWon(fx: Player_)
	fx.wonAt = os.clock()
end

local function updateWon(fx: Player_)
	local at = fx.wonAt
	local stroke = fx.won:FindFirstChildOfClass("UIStroke") :: UIStroke?
	if not at then
		return
	end
	local u = clamp01((os.clock() - at) / 0.35)
	fx.wonScale.Scale = 2.4 - 1.4 * easeOutBack(u)
	fx.won.TextTransparency = 1 - u
	if stroke then
		stroke.Transparency = 1 - u
		-- A slow glow pulse once it has landed.
		stroke.Thickness = 3 + 1.5 * math.sin(os.clock() * 4)
	end
end

-- An impact frame: a white flash, a hard black frame, then fade back.
local function impactFrame(fx: Player_, t: number, at: number)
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

local function shake(fx: Player_, seconds: number)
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
type GatePiece = { part: BasePart, rel: CFrame, size: Vector3, clear: number }

-- The faint light hanging in the gate, which has nothing solid to break or fall.
local function isLight(g: GatePiece): boolean
	return g.clear > 0.5
end

-- A copy of the finish gate we can throw around, and where it stands (its line, on the
-- ground); the level's own one is hidden. Away from a finish it stands where you are.
local function takeGate(fx: Player_, ctx: Context): ({ GatePiece }, CFrame)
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
local function cutGate(fx: Player_, gate: { GatePiece }): { GatePiece }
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

type Piece = { part: BasePart, rel: CFrame, size: Vector3 }

-- A static copy of the bike as loose parts (positions relative to its pivot), with the
-- real bike hidden.
local function copyBike(fx: Player_): { Piece }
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

---------------------------------------------------------------------------------------
-- Monster truck

local function monster(fx: Player_, ctx: Context): Step
	local x0 = ctx.x
	local ground = groundAt(ctx.level, x0, ctx.y - R)
	local gate, gateAt = takeGate(fx, ctx)
	local pieces = copyBike(fx)
	local truck: BikeView.BikeView? = nil
	local x = x0
	local lastPulse = 0
	local SIZE = 3.2
	return function(t, dt)
		-- 0 - 0.45: the gate sweeps back past you while you flash white.
		if t < 0.45 then
			local u = clamp01(t / 0.45)
			for _, g in gate do
				g.part.CFrame = gateAt * CFrame.new(-65 * u * u, 0, 0) * g.rel
				fadeGate(g, u * 0.8)
			end
			for _, pc in pieces do
				pc.part.Color = pc.part.Color:Lerp(WHITE, clamp01(dt * 8))
			end
			placePieces(pieces, CFrame.new(ctx.x, ctx.y, 0) * CFrame.Angles(0, 0, ctx.angle))
			fx.focus = Vector3.new(x0 + 8, ground + 6, 0)
			return
		end
		-- Then: a flash, and the huge glowing truck grows out of where you were.
		if not truck then
			for _, pc in pieces do
				pc.part:Destroy()
			end
			table.clear(pieces)
			for _, g in gate do
				g.part:Destroy()
			end
			local view = BikeView.new(false, "monster", fx.folder)
			table.insert(fx.extraViews, view)
			truck = view
			shake(fx, 0.35)
		end
		local view = truck :: BikeView.BikeView
		local g = clamp01((t - 0.45) / 0.8)
		local s = 0.4 + (SIZE - 0.4) * easeOutBack(g)
		BikeView.setScale(view, s)
		x += (if t > 1.3 then 8 else 0) * dt
		local gy = groundAt(ctx.level, x, ground)
		BikeView.update(view, x, gy + R * s, 0, 99, false, dt)
		if t - lastPulse > 0.55 and t > 0.8 then
			lastPulse = t
			BikeView.popPerfect(view)
		end
		if t > 1.15 and not fx.wonAt then
			showWon(fx)
		end
		fx.focus = Vector3.new(x + 6, gy + 3.2 * s, 0)
		fx.distance = CAMERA_DISTANCE + 60 * g
	end
end

---------------------------------------------------------------------------------------
-- Explode and reassemble, with an impact frame, then a glowing pendulum swing.

local function reassemble(fx: Player_, ctx: Context): Step
	local start = CFrame.new(ctx.x, ctx.y, 0) * CFrame.Angles(0, 0, ctx.angle)
	local ground = groundAt(ctx.level, ctx.x, ctx.y - R)
	local pieces = copyBike(fx)
	local centre = start.Position
	type Fly = { pos: CFrame, vel: Vector3, spin: number }
	local flying: { Fly } = {}
	for _, pc in pieces do
		local from = start * pc.rel
		local out = from.Position - centre
		if out.Magnitude < 0.1 then
			out = Vector3.new(rng:NextNumber(-1, 1), 1, 0)
		end
		local dir = Vector3.new(out.X, out.Y, 0).Unit
		table.insert(flying, {
			pos = from,
			vel = dir * rng:NextNumber(30, 55) + Vector3.new(0, rng:NextNumber(10, 25), 0),
			spin = rng:NextNumber(-14, 14),
		})
	end
	-- The blast: a white ball and a ring that grow and fade, plus sparks.
	local ball = neon("Blast", Vector3.one, CFrame.new(centre), WHITE, fx.folder, Enum.PartType.Ball)
	local ring = neon(
		"Ring",
		Vector3.new(0.3, 1, 1),
		CFrame.new(centre) * CFrame.Angles(0, math.pi / 2, 0),
		World.colors.outline,
		fx.folder,
		Enum.PartType.Cylinder
	)
	type Spark = { part: BasePart, vel: Vector3 }
	local sparks: { Spark } = {}
	for i = 1, 16 do
		local a = i / 16 * 2 * math.pi + rng:NextNumber(-0.2, 0.2)
		local sp = neon("Spark", Vector3.new(0.5, 0.5, 0.5), CFrame.new(centre), WHITE, fx.folder)
		table.insert(sparks, { part = sp, vel = Vector3.new(math.cos(a), math.sin(a), 0) * rng:NextNumber(40, 75) })
	end
	shake(fx, 0.3)

	local top = CFrame.new(ctx.x + 4, ground + (if ctx.underHud then 9 else 24), 0) -- below the numbers on a level
	local snapshot: { CFrame }? = nil
	local slammed = false
	local SLAM_AT = 1.25
	local rope: BasePart? = nil
	return function(t, dt)
		-- Blast effects.
		local b = clamp01(t / 0.3)
		ball.Size = Vector3.one * (2 + 16 * b)
		ball.Transparency = 0.1 + 0.9 * b
		local rb = clamp01(t / 0.45)
		ring.Size = Vector3.new(0.3, 3 + 34 * rb, 3 + 34 * rb)
		ring.Transparency = 0.2 + 0.8 * rb
		for _, sp in sparks do
			sp.part.CFrame = CFrame.new(sp.part.Position + sp.vel * dt)
			sp.vel *= math.exp(-3 * dt)
			sp.part.Transparency = clamp01(t / 0.6)
		end

		if t < 0.8 then
			-- Pieces fly out, spinning.
			for i, f in flying do
				f.vel -= Vector3.new(0, 40 * dt, 0)
				f.vel *= math.exp(-1.2 * dt)
				f.pos = (f.pos + f.vel * dt) * CFrame.Angles(0, 0, f.spin * dt)
				pieces[i].part.CFrame = f.pos
			end
			fx.focus = Vector3.new(ctx.x, ground + 10, 0)
			fx.distance = 95
			return
		end
		if t < SLAM_AT then
			-- They get pulled together up high, faster and faster.
			if not snapshot then
				local snap = {}
				for i, pc in pieces do
					snap[i] = pc.part.CFrame
				end
				snapshot = snap
			end
			local u = (t - 0.8) / (SLAM_AT - 0.8)
			local e = u * u * u
			for i, pc in pieces do
				pc.part.CFrame = (snapshot :: { CFrame })[i]:Lerp(top * pc.rel, e)
			end
			fx.focus = Vector3.new(ctx.x + 4, ground + 14, 0)
			return
		end
		if not slammed then
			slammed = true
			shake(fx, 0.45)
			showWon(fx)
			for _, pc in pieces do
				pc.part.Material = Enum.Material.Neon
			end
			local r = neon("Rope", Vector3.new(0.15, 7, 0.15), top, WHITE, fx.folder)
			r.Transparency = 0.6
			rope = r
		end
		impactFrame(fx, t, SLAM_AT)
		-- Hanging from a point above, swinging like a pendulum and glowing.
		local tt = t - SLAM_AT
		local theta = 0.7 * math.exp(-0.3 * tt) * math.sin(4 * tt) + 0.06 * math.sin(4 * tt)
		local anchor = top.Position + Vector3.new(0, 7, 0)
		local swing = CFrame.new(anchor) * CFrame.Angles(0, 0, theta)
		local pivot = swing * CFrame.new(0, -7, 0)
		placePieces(pieces, pivot)
		local ropeCf = swing * CFrame.new(0, -3.5, 0)
		local rp = rope
		if rp then
			rp.CFrame = ropeCf
		end
		local glow = 0.5 + 0.5 * math.sin(t * 6)
		for _, pc in pieces do
			pc.part.Transparency = 0.15 * glow
		end
		fx.focus = Vector3.new(ctx.x + 4, ground + 15, 0)
	end
end

---------------------------------------------------------------------------------------
-- The gate slams down and squishes you; YOU WON climbs out of the squished ride.

local function squish(fx: Player_, ctx: Context): Step
	local ground = groundAt(ctx.level, ctx.x, ctx.y - R)
	local pieces = copyBike(fx)
	local pivot0 = CFrame.new(ctx.x, ground + R, 0)
	local gate, gateAt = takeGate(fx, ctx)
	local slide = Vector3.new(ctx.x - LevelArt.GATE_WIDTH / 2, ground, 2.4) - gateAt.Position -- to right over you
	local BEAM = LevelArt.GATE_HEIGHT - 2.7 -- the banner and what's above it come down whole
	local DROP = BEAM - 1.1
	type Dust = { part: BasePart, vel: Vector3 }
	local dust: { Dust } = {}
	local hitAt: number? = nil
	local WIND, FALL = 0.25, 0.6
	local label: BillboardGui? = nil
	local anchor: BasePart? = nil
	return function(t, dt)
		-- The gate steps over you, stretches up, then its banner slams down like a press
		-- while the posts fold away under it.
		local over = 1 - (1 - clamp01(t / WIND)) ^ 2
		local f = clamp01((t - WIND) / (FALL - WIND))
		local bounce = if hitAt then 1.4 * math.exp(-7 * (t - hitAt)) * math.abs(math.sin(18 * (t - hitAt))) else 0
		local down = (DROP + 2) * f * f - 2 * over - bounce
		local at = gateAt + slide * over
		for _, g in gate do
			local p = g.rel.Position
			local top = p.Y + g.size.Y / 2 - down
			local bottom = p.Y - g.size.Y / 2
			if bottom > BEAM then
				bottom -= down
			elseif bottom > 0 then
				bottom *= 1 - down / BEAM
			end
			local height = math.max(0.05, top - bottom)
			g.part.Size = Vector3.new(g.size.X, height, g.size.Z)
			g.part.CFrame = at * CFrame.new(p.X, bottom + height / 2, p.Z)
			if isLight(g) then
				fadeGate(g, f)
			end
		end
		if t >= FALL and not hitAt then
			hitAt = t
			shake(fx, 0.35)
			for i = 1, 12 do
				local side = if i % 2 == 0 then 1 else -1
				local d = neon("Dust", Vector3.new(0.6, 0.6, 0.6), CFrame.new(ctx.x, ground + 0.4, 0), Theme.finish, fx.folder)
				table.insert(dust, { part = d, vel = Vector3.new(side * rng:NextNumber(10, 30), rng:NextNumber(2, 10), 0) })
			end
		end
		-- Squish: flatten toward the ground, wider, with a jelly wobble. Nothing breaks.
		local sy = 1
		if hitAt then
			local h = t - hitAt
			sy = 0.2 + 0.08 * math.exp(-5 * h) * math.sin(26 * h)
		end
		for _, pc in pieces do
			local cf = pivot0 * pc.rel
			local p = cf.Position
			local y = ground + (p.Y - ground) * sy
			pc.part.CFrame = cf - p + Vector3.new(p.X + (p.X - ctx.x) * (1 - sy) * 0.4, y, p.Z)
			pc.part.Size = Vector3.new(pc.size.X * (1 + (1 - sy) * 0.5), pc.size.Y * sy, pc.size.Z)
		end
		for _, d in dust do
			d.vel *= math.exp(-3 * dt)
			d.part.CFrame = CFrame.new(d.part.Position + d.vel * dt)
			d.part.Transparency = clamp01((t - FALL) / 0.8)
		end
		-- YOU WON comes up out of the squished ride.
		if hitAt and t - hitAt > 0.35 and not ctx.underHud then
			if not label then
				local a = neon("WonAnchor", Vector3.new(0.1, 0.1, 0.1), CFrame.new(ctx.x, ground + 0.5, 1), WHITE, fx.folder)
				a.Transparency = 1
				anchor = a
				local gui = Instance.new("BillboardGui")
				gui.Size = UDim2.new(2, 0, 0.6, 0)
				gui.AlwaysOnTop = true
				gui.LightInfluence = 0
				gui.Parent = a
				local text = Instance.new("TextLabel")
				text.Size = UDim2.fromScale(1, 1)
				text.BackgroundTransparency = 1
				text.Font = Enum.Font.GothamBlack
				text.TextScaled = true
				text.Text = "YOU WON"
				text.TextColor3 = WHITE
				text.Parent = gui
				local stroke = Instance.new("UIStroke")
				stroke.Color = World.colors.outline
				stroke.Thickness = 3
				stroke.Parent = text
				label = gui
			end
			local u = clamp01((t - hitAt - 0.35) / 0.9)
			local e = easeOutBack(u)
			local a = anchor :: BasePart
			a.CFrame = CFrame.new(ctx.x, ground + 0.5 + 11 * e, 1)
			local gui = label :: BillboardGui
			gui.Size = UDim2.new(2 + 22 * e, 0, 0.6 + 6 * e, 0)
		end
		fx.focus = Vector3.new(ctx.x, ground + 7, 0)
		fx.distance = 75
	end
end

---------------------------------------------------------------------------------------
-- Smash through the gate and ride off in flames.

local function breakthrough(fx: Player_, ctx: Context): Step
	local bike = fx.bike
	local x0 = ctx.x
	local ground0 = groundAt(ctx.level, x0, ctx.y - R)
	local camX = x0 + 12
	-- The gate breaks into chunks that burst forward and round you, each as you reach it.
	type Shard = { piece: GatePiece, vel: Vector3, spin: Vector3, cf: CFrame, at: number }
	local shards: { Shard } = {}
	local gate, gateAt = takeGate(fx, ctx)
	for _, g in cutGate(fx, gate) do
		local up = g.rel.Position.Y / LevelArt.GATE_HEIGHT
		table.insert(shards, {
			piece = g,
			cf = gateAt * g.rel,
			vel = Vector3.new(rng:NextNumber(20, 55), rng:NextNumber(-5, 25) + 20 * (1 - up), rng:NextNumber(-6, 6)),
			spin = Vector3.new(rng:NextNumber(-8, 8), rng:NextNumber(-8, 8), rng:NextNumber(-12, 12)),
			at = math.max(0, g.rel.Position.X) / 60,
		})
	end
	shake(fx, 0.3)
	-- Fire left burning on the ground behind you.
	type Flame = { plume: FlameView.Plume, born: number, x: number, y: number, seed: number }
	local flames: { Flame } = {}
	local spare: { FlameView.Plume } = {}
	local lastFlameX = x0
	local x = x0
	local speed = 55
	local gone = false
	return function(t, dt)
		for _, s in shards do
			if isLight(s.piece) then
				fadeGate(s.piece, clamp01(t / 0.2)) -- the light just goes out
			elseif t >= s.at then
				s.vel -= Vector3.new(0, 55 * dt, 0)
				s.cf = (s.cf + s.vel * dt) * CFrame.Angles(s.spin.X * dt, s.spin.Y * dt, s.spin.Z * dt)
				s.piece.part.CFrame = s.cf
				fadeGate(s.piece, clamp01((t - 0.8) / 1.2))
			end
		end
		-- Keep riding, faster, wheels on fire, until you leave the screen.
		if not gone then
			speed = math.min(95, speed + 30 * dt)
			x += speed * dt
			local gy = groundAt(ctx.level, x, ground0)
			local ahead = groundAt(ctx.level, x + 1.9, gy)
			local behind = groundAt(ctx.level, x - 1.9, gy)
			local angle = math.atan2(ahead - behind, 3.8)
			BikeView.setVisible(bike, true)
			BikeView.update(bike, x, gy + R, angle, 99, false, dt)
			while x - lastFlameX > 2.2 do
				lastFlameX += 2.2
				local fy = groundAt(ctx.level, lastFlameX, gy)
				local plume = table.remove(spare) or FlameView.plume(fx.folder, 3, true)
				table.insert(flames, { plume = plume, born = t, x = lastFlameX, y = fy, seed = rng:NextNumber(0, 100) })
			end
			if x > camX + 90 then
				gone = true
				BikeView.setVisible(bike, false)
			end
		end
		for i = #flames, 1, -1 do
			local fl = flames[i]
			local age = t - fl.born
			local left = 1 - age / 1.8
			local power = if left > 0 then math.min(1, age * 8) * math.sqrt(left) else 0
			FlameView.drawPlume(fl.plume, CFrame.new(fl.x, fl.y, 0.3), 3.6 * (0.4 + 0.6 * math.max(0, left)), 1.5, t + fl.seed, power)
			if left <= 0 then
				table.insert(spare, fl.plume)
				table.remove(flames, i)
			end
		end
		if t > 1.2 and not fx.wonAt then
			showWon(fx)
		end
		fx.focus = Vector3.new(camX, ground0 + 5, 0)
		fx.distance = CAMERA_DISTANCE
	end
end

---------------------------------------------------------------------------------------
-- Shared bits for the newer animations.

local function fireworkColors(): { Color3 }
	return {
		World.colors.outline,
		Theme.star,
		Color3.fromRGB(240, 90, 200),
		World.colors.zone,
		WHITE,
	}
end

type Spark = { part: BasePart, vel: Vector3, born: number, life: number, drag: number, fall: number }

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
local function burstAt(fx: Player_, sparks: { Spark }, at: Vector3, t: number, color: Color3, count: number, speed: number)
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
type Wave = { part: BasePart, born: number, x: number, y: number, width: number }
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

---------------------------------------------------------------------------------------
-- Fireworks: hold a wheelie while shells go up and burst overhead.

local function fireworks(fx: Player_, ctx: Context): Step
	local bike = fx.bike
	local ground = groundAt(ctx.level, ctx.x, ctx.y - R)
	type Rocket = { part: BasePart, from: Vector3, to: Vector3, at: number, color: Color3, burst: boolean }
	local rockets: { Rocket } = {}
	local colors = fireworkColors()
	for i = 1, 7 do
		local x = ctx.x + rng:NextNumber(-26, 34)
		local launch = 0.25 + (i - 1) * 0.32 + rng:NextNumber(-0.05, 0.05)
		table.insert(rockets, {
			part = neon("Rocket", Vector3.new(0.5, 1.6, 0.5), CFrame.new(x, ground, -6), WHITE, fx.folder),
			from = Vector3.new(x, ground, -6),
			to = Vector3.new(x + rng:NextNumber(-4, 4), ground + rng:NextNumber(28, 44), -6),
			at = launch,
			color = colors[(i - 1) % #colors + 1],
			burst = false,
		})
		rockets[i].part.Transparency = 1
	end
	local sparks: { Spark } = {}
	local CLIMB = 0.55
	return function(t, dt)
		-- Wheelie up, then hold it with a little bob.
		local angle = ctx.angle + (0.45 - ctx.angle) * clamp01(t / 0.35) + 0.05 * math.sin(math.max(0, t - 0.35) * 5)
		BikeView.update(bike, ctx.x, wheelieY(ground, angle), angle, 0, false, dt)
		for _, r in rockets do
			local u = (t - r.at) / CLIMB
			if u < 0 or r.burst then
				continue
			end
			if u < 1 then
				local e = 1 - (1 - u) ^ 2
				r.part.Transparency = 0
				r.part.CFrame = CFrame.new(r.from:Lerp(r.to, e))
				-- A short fading trail behind the head.
				local tr = neon("Trail", Vector3.new(0.35, 0.35, 0.35), r.part.CFrame, r.color, fx.folder, Enum.PartType.Ball)
				table.insert(sparks, { part = tr, vel = Vector3.zero, born = t, life = 0.3, drag = 0, fall = 4 })
			else
				r.burst = true
				r.part:Destroy()
				burstAt(fx, sparks, r.to, t, r.color, 26, 30)
				BikeView.popPerfect(bike)
				if not fx.wonAt then
					showWon(fx)
				end
			end
		end
		stepSparks(sparks, t, dt)
		fx.focus = Vector3.new(ctx.x + 4, ground + 18, 0)
		fx.distance = 105
	end
end

---------------------------------------------------------------------------------------
-- Liftoff: tip up, fire the engines, blast off out of the top of the screen.

local function liftoff(fx: Player_, ctx: Context): Step
	local bike = fx.bike
	local ground = groundAt(ctx.level, ctx.x, ctx.y - R)
	local LAUNCH = 0.8
	local TIP = 1.15
	local sparks: { Spark } = {}
	local wave: Wave? = nil
	local x: number = ctx.x
	local y: number = ctx.y
	local speed = 0
	local lastPuff = 0
	local starburst = false
	local camY = ground + 8
	local engine = FlameView.plume(fx.folder, 7, false)
	return function(t, dt)
		local angle = ctx.angle + (TIP - ctx.angle) * (1 - (1 - clamp01(t / 0.5)) ^ 2)
		local pivot: CFrame
		if t < LAUNCH then
			local rumble = if t > 0.3 then 0.12 * math.sin(t * 90) else 0
			x = ctx.x + rumble
			y = wheelieY(ground, angle)
		else
			if not wave then
				shake(fx, 0.35)
				local w: Wave = { part = neon("Wave", Vector3.one, CFrame.new(ctx.x, ground, 0), World.colors.outline, fx.folder), born = t, x = ctx.x, y = ground, width = 46 }
				wave = w
				for i = 1, 14 do
					local side = if i % 2 == 0 then 1 else -1
					local d = neon("Dust", Vector3.new(1.4, 1.4, 1.4), CFrame.new(ctx.x, ground + 0.6, 0), Theme.finish, fx.folder, Enum.PartType.Ball)
					table.insert(sparks, { part = d, vel = Vector3.new(side * rng:NextNumber(12, 34), rng:NextNumber(2, 9), rng:NextNumber(-3, 3)), born = t, life = 1.0, drag = 2.5, fall = 6 })
				end
			end
			speed += 75 * dt
			x += math.cos(angle) * speed * dt
			y += math.sin(angle) * speed * dt
		end
		pivot = CFrame.new(x, y, 0) * CFrame.Angles(0, 0, angle)
		BikeView.update(bike, x, y, angle, 0, false, dt)
		-- Engine flame out of the tail, and puffs of smoke left behind once it's moving.
		local thrust = if y > camY + 60 or starburst then 0 else clamp01((t - 0.3) / 0.25) * (if t < LAUNCH then 0.6 else 1)
		local tail = pivot * CFrame.new(-2.1, -0.3, 0)
		FlameView.drawPlume(engine, tail * CFrame.Angles(0, 0, math.pi / 2), if t < LAUNCH then 4.5 else 9, 2.4, t * 1.6, thrust)
		if t > LAUNCH and t - lastPuff > 0.03 then
			lastPuff = t
			local puff = neon("Smoke", Vector3.one * rng:NextNumber(2, 3.5), CFrame.new(tail.Position), Color3.fromRGB(70, 80, 90), fx.folder, Enum.PartType.Ball)
			puff.Material = Enum.Material.SmoothPlastic
			table.insert(sparks, { part = puff, vel = Vector3.new(rng:NextNumber(-3, 3), rng:NextNumber(-2, 2), 0), born = t, life = 1.2, drag = 1, fall = -2 })
		end
		stepSparks(sparks, t, dt)
		stepWave(wave, t)
		-- The camera follows a little way up, then lets you go.
		camY = math.min(ground + 40, math.max(camY, y - 10))
		if y > camY + 60 and not starburst then
			starburst = true
			BikeView.setVisible(bike, false)
			burstAt(fx, sparks, Vector3.new(x - 4, camY + 26, -4), t, Theme.star, 30, 34)
		end
		if t > 1.3 and not fx.wonAt then
			showWon(fx)
		end
		fx.focus = Vector3.new(ctx.x + 8, camY, 0)
		fx.distance = 95
	end
end

---------------------------------------------------------------------------------------
-- Stunt slam: crouch, leap, three backflips, slam the ground.

local function slam(fx: Player_, ctx: Context): Step
	local bike = fx.bike
	local ground = groundAt(ctx.level, ctx.x, ctx.y - R)
	local JUMP, LAND = 0.25, 1.45
	local HEIGHT = 26
	local flips = 0
	local landed = false
	local sparks: { Spark } = {}
	local wave: Wave? = nil
	type Crack = { part: BasePart, len: number, a: number }
	local cracks: { Crack } = {}
	return function(t, dt)
		local x, y, angle = ctx.x, ground + R, 0
		local s = 1
		if t < JUMP then
			-- Crouch down into the jump.
			s = 1 - 0.18 * math.sin(math.pi * t / JUMP)
			angle = ctx.angle * (1 - t / JUMP)
			y = ground + R * s
		elseif t < LAND then
			local u = (t - JUMP) / (LAND - JUMP)
			y = ground + R + HEIGHT * 4 * u * (1 - u)
			x = ctx.x + 6 * u
			local e = u * u * (3 - 2 * u)
			angle = 3 * 2 * math.pi * e
			-- An outline pops off you at each full turn.
			while flips < 3 and angle >= (flips + 1) * 2 * math.pi - 0.2 do
				flips += 1
				BikeView.popOutline(bike, flips)
			end
		else
			x = ctx.x + 6
			local d = t - LAND
			if not landed then
				landed = true
				shake(fx, 0.5)
				if not fx.wonAt then
					showWon(fx)
				end
				BikeView.popPerfect(bike)
				local w: Wave = { part = neon("Wave", Vector3.one, CFrame.new(x, ground, 0), World.colors.outline, fx.folder), born = t, x = x, y = ground, width = 60 }
				wave = w
				for i = 1, 18 do
					local side = if i % 2 == 0 then 1 else -1
					local dust = neon("Dust", Vector3.new(1.2, 1.2, 1.2), CFrame.new(x, ground + 0.6, 0), Theme.finish, fx.folder, Enum.PartType.Ball)
					table.insert(sparks, { part = dust, vel = Vector3.new(side * rng:NextNumber(14, 40), rng:NextNumber(4, 18), rng:NextNumber(-4, 4)), born = t, life = 1.1, drag = 2.2, fall = 30 })
				end
				-- Cracks splitting out along the ground.
				for i = 1, 6 do
					local a = (if i % 2 == 0 then 0 else math.pi) + rng:NextNumber(-0.25, 0.25)
					local c = neon("Crack", Vector3.new(0.3, 0.3, 0.3), CFrame.new(x, ground, 0.5), World.colors.outline, fx.folder)
					table.insert(cracks, { part = c, len = rng:NextNumber(6, 16), a = a })
				end
			end
			impactFrame(fx, t, LAND)
			-- Squash and wobble back up (drawn as a size pulse).
			local wobble = math.exp(-d * 7) * math.cos(d * 24)
			s = 1 + 0.25 * wobble
			y = ground + R * math.max(0.6, 1 - 0.4 * wobble)
			for _, c in cracks do
				local u = clamp01(d / 0.25)
				local len = c.len * u
				c.part.Size = Vector3.new(len, 0.25, 0.3)
				local dir = Vector3.new(math.cos(c.a), 0, 0)
				c.part.CFrame = CFrame.new(Vector3.new(x, ground + 0.05, 0.5) + dir * len / 2) * CFrame.Angles(0, 0, if dir.X > 0 then c.a else c.a - math.pi)
				c.part.Transparency = clamp01((d - 0.8) / 1.2)
			end
		end
		BikeView.setScale(bike, s)
		BikeView.update(bike, x, y, angle, if t > JUMP and t < LAND then 99 else 0, false, dt)
		stepSparks(sparks, t, dt)
		stepWave(wave, t)
		fx.focus = Vector3.new(ctx.x + 4, ground + 12, 0)
		fx.distance = 90
	end
end

---------------------------------------------------------------------------------------
-- Black hole: swallows the gate, then you, snaps shut and spits you back out.

local function blackhole(fx: Player_, ctx: Context): Step
	local bike = fx.bike
	local ground = groundAt(ctx.level, ctx.x, ctx.y - R)
	local hole = Vector3.new(ctx.x + 20, ground + 9, -1)
	local uncut, gateAt = takeGate(fx, ctx)
	local gate = cutGate(fx, uncut)
	local core = neon("Core", Vector3.one, CFrame.new(hole), Color3.fromRGB(4, 0, 10), fx.folder, Enum.PartType.Ball)
	core.Material = Enum.Material.SmoothPlastic
	local rim = neon("Rim", Vector3.one, CFrame.new(hole), World.colors.zone, fx.folder, Enum.PartType.Cylinder)
	local glow = neon("Glow", Vector3.one, CFrame.new(hole), World.colors.zoneGlow, fx.folder, Enum.PartType.Cylinder)
	type Bit = { part: BasePart, a: number, r: number, speed: number }
	local bits: { Bit } = {}
	for i = 1, 26 do
		local b = neon("Bit", Vector3.new(0.5, 0.5, 0.5), CFrame.new(hole), World.colors.zone:Lerp(WHITE, rng:NextNumber(0, 0.7)), fx.folder)
		table.insert(bits, { part = b, a = rng:NextNumber(0, 2 * math.pi), r = rng:NextNumber(0, 1), speed = rng:NextNumber(0.6, 1.2) })
	end
	local start = CFrame.new(ctx.x, ctx.y, 0) * CFrame.Angles(0, 0, ctx.angle)
	local pieces: { Piece }? = nil
	local delays: { number } = {}
	local SWALLOW, SHUT, SPIT, LANDED = 0.55, 1.6, 1.85, 2.5
	local spat, landed = false, false
	local sparks: { Spark } = {}
	return function(t, dt)
		-- The hole: opens, holds, snaps shut, gone.
		local size = if t < SHUT then 12 * (1 - (1 - clamp01(t / 0.5)) ^ 3) else 12 * (1 - clamp01((t - SHUT) / (SPIT - SHUT)) ^ 2)
		local open = size > 0.05
		core.Transparency = if open then 0 else 1
		rim.Transparency = if open then 0.25 + 0.15 * math.sin(t * 10) else 1
		glow.Transparency = if open then 0.6 else 1
		core.Size = Vector3.one * math.max(0.05, size)
		rim.Size = Vector3.new(0.2, size * 1.45, size * 1.45)
		rim.CFrame = CFrame.new(hole + Vector3.new(0, 0, -0.3)) * CFrame.Angles(0, math.pi / 2, 0)
		glow.Size = Vector3.new(0.1, size * 2.2, size * 2.2)
		glow.CFrame = CFrame.new(hole + Vector3.new(0, 0, -0.6)) * CFrame.Angles(0, math.pi / 2, 0)
		for _, b in bits do
			b.r -= dt * b.speed
			if b.r <= 0 then
				b.r += 1
			end
			b.a += dt * (2 + 6 * (1 - b.r))
			local rad = size * (0.55 + 1.3 * b.r)
			b.part.CFrame = CFrame.new(hole + Vector3.new(math.cos(b.a) * rad, math.sin(b.a) * rad, 0.4)) * CFrame.Angles(0, 0, b.a)
			b.part.Transparency = if open then 1 - math.sin(b.r * math.pi) * 0.9 else 1
		end

		-- The gate gets torn in first, the nearest chunks leading, spinning and shrinking.
		for _, g in gate do
			local from = gateAt * g.rel
			local u = clamp01((t - 0.15 - 0.3 * clamp01((hole - from.Position).Magnitude / 24)) / 0.45)
			local e = u * u * u
			if isLight(g) then
				fadeGate(g, clamp01(t / 0.4))
			else
				g.part.CFrame = from:Lerp(CFrame.new(hole), e) * CFrame.Angles(0, 0, -8 * e)
				g.part.Size = g.size * (1 - 0.95 * e)
				fadeGate(g, if u >= 1 then 1 else 0)
			end
		end

		-- Then you: pulled in as stretched pieces, the nearest ones first.
		if t >= SWALLOW and t < SPIT then
			if not pieces then
				local ps = copyBike(fx)
				for i, pc in ps do
					local p = (start * pc.rel).Position
					delays[i] = 0.25 * clamp01(1 - (hole - p).Magnitude / 30)
				end
				pieces = ps
			end
			for i, pc in pieces :: { Piece } do
				local u = clamp01((t - SWALLOW - 0.25 + delays[i]) / (SHUT - SWALLOW - 0.3))
				local e = u ^ 2.4
				local from = start * pc.rel
				local spin = CFrame.Angles(0, 0, -10 * e)
				pc.part.CFrame = from:Lerp(CFrame.new(hole), e) * spin
				-- Stretched toward the hole as it goes in.
				local k = 1 - e
				pc.part.Size = Vector3.new(pc.size.X * (1 + 2.5 * e) * math.max(0.05, k), pc.size.Y * math.max(0.05, k), pc.size.Z * math.max(0.05, k))
				pc.part.Transparency = if u >= 1 then 1 else 0
			end
		end
		-- Snaps shut, a flash, and you come flying back out.
		if t >= SPIT then
			if not spat then
				spat = true
				if pieces then
					for _, pc in pieces do
						pc.part:Destroy()
					end
				end
				shake(fx, 0.4)
				burstAt(fx, sparks, hole, t, World.colors.zone, 28, 40)
				BikeView.setVisible(bike, true)
			end
			impactFrame(fx, t, SPIT)
			local u = clamp01((t - SPIT) / (LANDED - SPIT))
			local x = hole.X + (ctx.x - hole.X) * u
			local gy = groundAt(ctx.level, x, ground)
			local y = hole.Y + (gy + R - hole.Y) * u + 14 * 4 * u * (1 - u)
			local s = 0.2 + 0.8 * easeOutBack(math.min(1, u * 1.2))
			BikeView.setScale(bike, s)
			BikeView.update(bike, x, y, 2 * math.pi * (1 - u) ^ 2, 0, false, dt)
			if u >= 1 and not landed then
				landed = true
				BikeView.popPerfect(bike)
				if not fx.wonAt then
					showWon(fx)
				end
				shake(fx, 0.2)
			end
		end
		stepSparks(sparks, t, dt)
		fx.focus = Vector3.new(ctx.x + 10, ground + 9, 0)
		fx.distance = 85
	end
end

---------------------------------------------------------------------------------------
-- Head on: the camera swings round to face you, you burn out, then charge straight at it
-- and stop just short, nose down, between fire jets.

local function headon(fx: Player_, ctx: Context): Step
	local bike = fx.bike
	local x0 = ctx.x
	local ground = groundAt(ctx.level, x0, ctx.y - R)
	local SWING, GO, STOP = 0.9, 1.0, 1.55
	local RUN = 24 -- how far you charge
	local STAND_OFF = if ctx.underHud then 20 else 15 -- from where you stop to the camera
	local drop = math.max(0, ctx.y - R - ground) -- finished in the air: come down first
	local lean = math.atan2(math.sin(ctx.angle), math.cos(ctx.angle))
	-- How far below mid-screen the ride sits, as a share of the screen, and the tilt for it.
	local low = if ctx.underHud then 0.27 else 0.1
	local tilt = math.atan(low * 2 * math.tan(math.rad(workspace.CurrentCamera.FieldOfView) / 2))

	-- A black stage with a low sun behind you, since the level is only dressed for the
	-- side view. It fades in as the camera comes round.
	type Dress = { part: BasePart, from: number, alpha: number }
	local stage: { Dress } = {}
	local function dress(size: Vector3, cf: CFrame, color: Color3, alpha: number, shape: Enum.PartType?)
		local p = neon("Stage", size, cf, color, fx.folder, shape)
		if shape == nil then
			p.Material = Enum.Material.SmoothPlastic
		end
		p.Transparency = 1
		table.insert(stage, { part = p, from = 0.45, alpha = alpha })
	end
	dress(Vector3.new(1, 300, 260), CFrame.new(x0 - 62, ground, 0), Theme.background, 0)
	dress(Vector3.new(260, 300, 1), CFrame.new(x0 + 60, ground, -40), Theme.background, 0)
	dress(Vector3.new(260, 300, 1), CFrame.new(x0 + 60, ground, 60), Theme.background, 0)
	dress(Vector3.new(0.2, 46, 46), CFrame.new(x0 - 58, ground + 4, 0), World.colors.glow, 0.8, Enum.PartType.Cylinder)
	dress(Vector3.new(0.2, 32, 32), CFrame.new(x0 - 57, ground + 4, 0), World.colors.glow, 0.55, Enum.PartType.Cylinder)

	-- The finish gate, which turns to stand across the road behind you.
	local gate, gateAt = takeGate(fx, ctx)
	local gateMiddle = CFrame.new(LevelArt.GATE_WIDTH / 2, 0, 0)
	local gateFrom = (gateAt * gateMiddle).Position
	local gateTo = Vector3.new(x0 - 1, ground, 0)

	-- Runway lights either side of the track, running toward the camera.
	local LIGHTS = 14
	local lights: { BasePart } = {}
	for i = 1, LIGHTS do
		for side = -1, 1, 2 do
			local x = x0 - 18 + i * 4
			local p = neon("Light", Vector3.new(1.8, 0.25, 0.4), CFrame.new(x, groundAt(ctx.level, x, ground), side * 4), World.colors.outline, fx.folder)
			p.Transparency = 1
			table.insert(lights, p)
		end
	end

	-- The glint off your nose just before you go.
	local glint = {
		neon("Glint", Vector3.one, CFrame.new(x0, ground, 0), WHITE, fx.folder),
		neon("Glint", Vector3.one, CFrame.new(x0, ground, 0), WHITE, fx.folder),
	}
	local ring = neon("Ring", Vector3.one, CFrame.new(x0, ground, 0), World.colors.outline, fx.folder, Enum.PartType.Cylinder)
	ring.Transparency = 1

	local sparks: { Spark } = {}
	local lastPuff, lastStreak = 0, 0
	local jets: { FlameView.Plume } = {}
	for i = 1, 4 do
		jets[i] = FlameView.plume(fx.folder, 6, false)
	end
	local stopped = false
	return function(t, dt)
		-- The ride: settle and burn out, charge with the nose up, then stop on the front wheel.
		local x, y, angle = x0, ground + R, 0
		if t < GO then
			local settle = clamp01(t / 0.35)
			y += drop * (1 - settle * settle)
			angle = lean * (1 - settle)
			if t > 0.35 then
				y += 0.05 * math.sin(t * 95) -- revving
				bike.wheelSpin += 45 * dt
			end
		elseif t < STOP then
			local u = (t - GO) / (STOP - GO)
			x = x0 + RUN * u ^ 2.2
			angle = 0.32 * math.sin(math.pi * u)
			y = wheelieY(groundAt(ctx.level, x, ground), angle)
		else
			local d = t - STOP
			x = x0 + RUN + 1.5 * (1 - math.exp(-10 * d))
			local dive = 0.45 * clamp01(d / 0.1) * math.exp(-4.5 * d)
			angle = -dive
			y = wheelieY(groundAt(ctx.level, x, ground), dive)
		end
		BikeView.update(bike, x, y, angle, if t >= GO and t < STOP then 99 else 0, false, dt)

		-- Tyre smoke while the wheels spin and as you leave.
		if t > 0.35 and t < GO + 0.2 and t - lastPuff > 0.04 then
			lastPuff = t
			for side = -1, 1, 2 do
				local puff: BasePart = neon("Smoke", Vector3.one * rng:NextNumber(1.2, 2.4), CFrame.new(x - 2, ground + 0.6, side * 0.6), Color3.fromRGB(80, 92, 102), fx.folder, Enum.PartType.Ball)
				puff.Material = Enum.Material.SmoothPlastic
				table.insert(sparks, { part = puff, vel = Vector3.new(rng:NextNumber(-14, -4), rng:NextNumber(1, 5), side * rng:NextNumber(3, 11)), born = t, life = 0.9, drag = 1.6, fall = -3 })
			end
		end
		-- Streaks of light rushing past you into the camera.
		if t > GO - 0.1 and t < STOP and t - lastStreak > 0.015 then
			lastStreak = t
			local a = rng:NextNumber(-0.15, math.pi + 0.15)
			local r = rng:NextNumber(5, 13)
			local s: BasePart = neon("Streak", Vector3.new(7, 0.12, 0.12), CFrame.new(x - 12, ground + 1 + math.sin(a) * r, math.cos(a) * r), World.colors.outline:Lerp(WHITE, rng:NextNumber(0, 0.6)), fx.folder)
			table.insert(sparks, { part = s, vel = Vector3.new(rng:NextNumber(110, 160), 0, 0), born = t, life = 0.4, drag = 0, fall = 0 })
		end

		if t >= STOP and not stopped then
			stopped = true
			shake(fx, 0.45)
			showWon(fx)
			-- Sparks sprayed out round you, off the tyres.
			for i = 1, 26 do
				local a = i / 26 * 2 * math.pi + rng:NextNumber(-0.1, 0.1)
				local sp: BasePart = neon("Spark", Vector3.one * rng:NextNumber(0.2, 0.4), CFrame.new(x, ground + 1.5, 0), Theme.star:Lerp(WHITE, rng:NextNumber(0, 0.6)), fx.folder, Enum.PartType.Ball)
				local v = rng:NextNumber(14, 26)
				table.insert(sparks, { part = sp, vel = Vector3.new(rng:NextNumber(0, 8), math.abs(math.sin(a)) * v, math.cos(a) * v), born = t, life = rng:NextNumber(0.6, 1), drag = 1.8, fall = 26 })
			end
		end
		impactFrame(fx, t, STOP)

		-- A ring thrown out behind you as you stop.
		local ru = clamp01((t - STOP) / 0.5)
		if t >= STOP then
			local d = 2 + 26 * (1 - (1 - ru) ^ 2)
			ring.Size = Vector3.new(0.1, d, d)
			ring.CFrame = CFrame.new(x0 + RUN - 3, ground + 2, 0)
			ring.Transparency = 0.65 + 0.35 * ru
		end

		-- Fire jets either side: a big blast as you stop, then bursts.
		if t >= STOP then
			local d = t - STOP
			local power = if d < 0.9 then clamp01(d / 0.08) else 0.75 * math.max(0, math.sin((d - 0.9) * 4.5)) ^ 2
			for i, jet in jets do
				local side = if i % 2 == 0 then 1 else -1
				local k = (i - 1) // 2
				local foot = CFrame.new(x0 + RUN - 1 - 3 * k, ground + 0.1, side * (4.6 + 3 * k))
				-- They face down the track, where the camera is.
				FlameView.drawPlume(jet, foot * CFrame.Angles(0, math.pi / 2, 0), 4 + 5 * power, 2.2, t * 1.4 + i * 1.7, power)
			end
		end
		stepSparks(sparks, t, dt)

		-- The camera comes round from the side, waits up the track, then drifts a little.
		local s = clamp01(t / SWING)
		s = s * s * (3 - 2 * s)
		for _, d in stage do
			d.part.Transparency = 1 - (1 - d.alpha) * clamp01((s - d.from) / 0.3)
		end
		local turn = clamp01((t - 0.15) / 0.65)
		turn = turn * turn * (3 - 2 * turn)
		local stand = CFrame.new(gateFrom:Lerp(gateTo, turn)) * CFrame.Angles(0, math.pi / 2 * turn, 0) * gateMiddle:Inverse()
		for _, g in gate do
			g.part.CFrame = stand * g.rel
			-- Its light would sit right behind the words, and so would the banner on a level.
			fadeGate(g, turn * (if isLight(g) then 1 elseif ctx.underHud then 0.75 else 0))
		end
		for i, p in lights do
			local k = math.ceil(i / 2) / LIGHTS
			local pulse = math.max(0, math.cos((k - t * 1.6) * 2 * math.pi)) ^ 3
			p.Transparency = 1 - s * (0.25 + 0.7 * pulse)
		end
		local gu = clamp01((t - (GO - 0.3)) / 0.35)
		local g = math.sin(math.pi * gu)
		local nose = CFrame.new(x + 2.8, y + 0.4, 0)
		glint[1].Size = Vector3.new(0.05, 0.02 + 0.22 * g, 0.02 + 20 * g)
		glint[2].Size = Vector3.new(0.05, 0.02 + 9 * g, 0.02 + 0.22 * g)
		for _, p in glint do
			p.CFrame = nose
			p.Transparency = if g > 0.01 then 0.1 else 1
		end

		local lateness = math.max(0, t - STOP)
		local round = math.pi / 2 * s + 0.2 * math.sin(lateness * 0.7) * clamp01(lateness)
		-- It circles the ride at first and the spot where you'll stop in the end.
		local at = Vector3.new(x0 + RUN * s, ground + 2, 0)
		local distance = CAMERA_DISTANCE + (STAND_OFF - CAMERA_DISTANCE) * s
		local look = CFrame.lookAt(at + Vector3.new(math.sin(round) * distance, 0.6, math.cos(round) * distance), at)
		-- Tilted up, so you're low on screen both far up the track and right in front.
		fx.view = look * CFrame.Angles(tilt * s, 0, 0)
	end
end

---------------------------------------------------------------------------------------
-- Plain (no win animation equipped): a white outline swells off you and YOU WON lands.

local function basic(fx: Player_, ctx: Context): Step
	local popped = 0
	return function(t, dt)
		BikeView.update(fx.bike, ctx.x, ctx.y, ctx.angle, 0, false, dt)
		if popped < 2 and t > popped * 0.35 then
			popped += 1
			BikeView.popPerfect(fx.bike)
		end
		if t > 0.15 and not fx.wonAt then
			showWon(fx)
		end
		fx.focus = Vector3.new(ctx.x + 8, ctx.y + 4, 0)
	end
end

---------------------------------------------------------------------------------------

local BUILDERS: { [Kind]: (Player_, Context) -> Step } = {
	monster = monster,
	reassemble = reassemble,
	squish = squish,
	breakthrough = breakthrough,
	fireworks = fireworks,
	liftoff = liftoff,
	slam = slam,
	blackhole = blackhole,
	headon = headon,
	basic = basic,
}

function WinFx.isPlaying(): boolean
	return current ~= nil
end

-- End the animation and give the bike and the level back.
function WinFx.stop()
	local fx = current
	if not fx then
		return
	end
	current = nil
	RunService:UnbindFromRenderStep(RENDER_NAME)
	for _, view in fx.extraViews do
		BikeView.destroy(view)
	end
	for _, p in fx.hiddenFinish do
		p.LocalTransparencyModifier = 0
	end
	for _, sign in fx.hiddenSigns do
		sign.Enabled = true
	end
	fx.folder:Destroy()
	fx.gui:Destroy()
	BikeView.setScale(fx.bike, 1)
	BikeView.setVisible(fx.bike, true)
end

function WinFx.isKind(id: string): boolean
	return BUILDERS[id :: Kind] ~= nil
end

function WinFx.play(kind: Kind, ctx: Context)
	WinFx.stop()
	local folder = Instance.new("Folder")
	folder.Name = "WinFx"
	folder.Parent = workspace
	local gui, flash, won, wonScale = buildOverlay()
	local fx: Player_ = {
		folder = folder,
		gui = gui,
		flash = flash,
		won = won,
		wonScale = wonScale,
		wonAt = nil,
		focus = Vector3.new(ctx.x, ctx.y, 0),
		distance = CAMERA_DISTANCE,
		view = nil,
		shakeUntil = 0,
		hiddenFinish = {},
		hiddenSigns = {},
		bike = ctx.bike,
		extraViews = {},
		started = os.clock(),
		step = function() end,
	}
	current = fx
	if ctx.underHud then
		gui.DisplayOrder = -1 -- over the vignette, under the HUD
		won.Visible = false
	end
	-- FINISH would hang there without its gate, or sit behind YOU WON or the finish time.
	for _, part in finishParts("FinishSign", ctx.x) do
		local sign = part:FindFirstChildOfClass("BillboardGui") :: BillboardGui?
		if sign then
			sign.Enabled = false
			table.insert(fx.hiddenSigns, sign)
		end
	end
	local ground = groundAt(ctx.level, ctx.x, ctx.y - R)
	local cameraFrom = workspace.CurrentCamera.CFrame
	fx.step = BUILDERS[kind](fx, ctx)
	local smoothFocus = fx.focus
	local smoothDistance = fx.distance
	-- After the normal camera, so this one wins.
	RunService:BindToRenderStep(RENDER_NAME, Enum.RenderPriority.Camera.Value + 2, function(dt: number)
		if current ~= fx then
			return
		end
		local t = os.clock() - fx.started
		fx.step(t, dt)
		updateWon(fx)
		local k = 1 - math.exp(-6 * dt)
		smoothFocus = smoothFocus:Lerp(fx.focus, k)
		smoothDistance += (fx.distance - smoothDistance) * k
		local offset = Vector3.zero
		local left = fx.shakeUntil - os.clock()
		if left > 0 then
			local m = math.min(1, left * 3) * 1.2
			offset = Vector3.new(rng:NextNumber(-m, m), rng:NextNumber(-m, m), 0)
		end
		local camera = workspace.CurrentCamera
		camera.CameraType = Enum.CameraType.Scriptable
		local target: CFrame
		local view = fx.view
		if view then
			target = view * CFrame.new(offset * 0.3)
		else
			local focus = smoothFocus + offset
			if ctx.underHud then
				-- Keep the ground low on screen, clear of the numbers.
				local viewHeight = 2 * smoothDistance * math.tan(math.rad(camera.FieldOfView) / 2)
				focus = Vector3.new(focus.X, math.max(focus.Y, ground + GROUND_DROP * viewHeight + offset.Y), focus.Z)
			end
			target = CFrame.lookAt(focus + Vector3.new(0, 2, smoothDistance), focus)
		end
		-- Ease over from wherever the camera was instead of cutting.
		local e = clamp01(t / CAMERA_EASE)
		camera.CFrame = if e < 1 then cameraFrom:Lerp(target, e * e * (3 - 2 * e)) else target
	end)
end

return WinFx
