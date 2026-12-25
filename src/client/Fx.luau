--!strict
-- World effects around the ride (cosmetic only; the simulation never sees them):
--  * sparks: thin neon strokes stretched along their motion, for flips, landings, crashes,
--    pickups, the kick when phase starts and off the back wheel while phasing
--  * shock rings (shared/Rings): a dome off the ground on a landing, full circles for a
--    crash, a pickup and phase
--  * grit and sparks off a crumbling plank as it cracks and breaks
--  * a white-hot glint for an instant, and a quick lift of the whole picture, on big hits
--  * speed streaks: cyan lines rushing past while you're over normal top speed
--  * a cyan glow round the screen edges while phasing, a red one on a crash
--  * motes: a few dim specks drifting far behind the track, for depth
--  * a soft dark vignette round the screen edges so the eye sits on the ride
-- How big each one is comes from shared/Impact, so effects grow with the moment. Big ones
-- are bright but brief, and rings and glints sit behind the track, so the landing surface
-- is always the clearest thing on screen.

local GuiService = game:GetService("GuiService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Graphics = require("./Graphics")
local Impact = require(ReplicatedStorage.Shared.Impact)
local Rings = require(ReplicatedStorage.Shared.Rings)
local Sparks = require(ReplicatedStorage.Shared.Sparks)
local Skin = require("./Skin")
local World = require("./World")

type Mote = { part: BasePart, x: number, y: number, z: number, phase: number, drift: number, opacity: number }

-- What the ride is doing this frame.
export type Ride = {
	x: number,
	y: number,
	angle: number,
	vx: number,
	vy: number,
	riding: boolean, -- false between runs (nothing new starts, but what's there finishes)
	grounded: boolean,
	phasing: boolean,
}

local Fx = {}

local POOL_SIZE = 240
local RING_COUNT = 6
local RING_STROKES = 40 -- enough that the biggest ring has no corners
local CARRY = 0.7 -- share of the ride's speed its rings keep, so it doesn't outrun them
local RING_Z = -2.4 -- behind the track and its glow
local CORE_LIFE = 0.14
-- The glint is a four-pointed star. Each ray is stacked strokes, longer as they get thinner,
-- so it narrows to a point: { length, thickness, 0 = along or 1 = across }.
local GLINT = { { 2.2, 0.28, 0 }, { 1.2, 0.6, 0 }, { 0.55, 1, 0 }, { 1.5, 0.28, 1 }, { 0.8, 0.6, 1 }, { 0.4, 1, 1 } }
local CROWN = 9 -- rays of light off a legendary's or a mythic's perfect landing
local DOME = math.pi * 1.05 -- a landing ring only shows above the ground
local FLASH_FADE = 9 -- per second
local EDGE_FADE = 5
local PHASE_EDGE = 0.3 -- how strong the edge glow is while phasing
local GRIND_RATE = 70 -- sparks a second off the back wheel while phasing on the ground
local MOTE_COUNT = 34
local MOTE_SPAN_X = 220 -- motes wrap round within this window about the camera
local MOTE_SPAN_Y = 120
local STREAK_SPEED = Config.Physics.maxSpeed + 2 -- only above the normal cap (phase speed)
local STREAK_FULL = Config.Physics.phaseMaxSpeed
local WHEEL_DROP = Config.Bike.wheelRadius -- from the bike's pivot down to the ground

-- What each spark and ring tint looks like; follows the skin that's on.
local TINTS: { [string]: Color3 } = {}

local folder: Folder? = nil
local pool = Sparks.new(POOL_SIZE)
local parts: { BasePart } = {}
local motes: { Mote } = {}
local ringPool = Rings.new(RING_COUNT)
local ringParts: { { BasePart } } = {}
local core: { BasePart } = {} -- see GLINT
local coreAge = CORE_LIFE
local coreSize = 0
local coreX, coreY, coreVx, coreAngle, coreCross = 0, 0, 0, 0, 0
local grade: ColorCorrectionEffect? = nil
local flash = 0
local flashedAt = -math.huge
local edges: { Frame } = {}
local edgeLevel = 0
local edgeColor = World.colors.outline
local grindDebt = 0
local streakDebt = 0
local moverParts: { BasePart } = {}
local moverFrames: { CFrame } = {}

local function newStroke(parent: Instance, name: string): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = Enum.Material.Neon
	p.Size = Vector3.new(0.2, 0.08, 0.05)
	p.Transparency = 1
	p.Parent = parent
	return p
end

local function hash(i: number, k: number): number
	local v = math.sin(i * 91.17 + k * 47.31) * 24634.6345
	return v - math.floor(v)
end

-- A soft edge band of `color`, strongest at the screen border.
local function edge(gui: ScreenGui, size: UDim2, position: UDim2, rotation: number, color: Color3, strongest: number): Frame
	local f = Instance.new("Frame")
	f.Name = "Vignette"
	f.BackgroundColor3 = color
	f.BorderSizePixel = 0
	f.Size = size
	f.Position = position
	f.Parent = gui
	local g = Instance.new("UIGradient")
	g.Rotation = rotation
	g.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, strongest),
		NumberSequenceKeypoint.new(1, 1),
	})
	g.Parent = f
	return f
end

local function buildVignette()
	local player = Players.LocalPlayer
	if not player then
		return
	end
	local gui = Instance.new("ScreenGui")
	gui.Name = "Vignette"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = -10 -- under the HUD
	gui.Parent = player:WaitForChild("PlayerGui")
	-- Gradients run from their 0 end (darkest) inward.
	-- The sides are lighter and narrower than the top and bottom: the road runs through
	-- them, and the right one is where you look for what's coming.
	local function frame(color: Color3, strongest: number, sides: number): { Frame }
		return {
			edge(gui, UDim2.fromScale(1, 0.18), UDim2.fromScale(0, 0), 90, color, strongest), -- top
			edge(gui, UDim2.fromScale(1, 0.18), UDim2.fromScale(0, 0.82), -90, color, strongest), -- bottom
			edge(gui, UDim2.fromScale(0.1, 1), UDim2.fromScale(0, 0), 0, color, sides), -- left
			edge(gui, UDim2.fromScale(0.07, 1), UDim2.fromScale(0.93, 0), 180, color, sides), -- right
		}
	end
	frame(Color3.new(0, 0, 0), 0.45, 0.72)
	-- The same bands again in colour, unseen until something lights them.
	edges = frame(edgeColor, 0, 0.35)
	for _, f in edges do
		f.Name = "EdgeGlow"
		f.BackgroundTransparency = 1
	end
end

-- Put the skin's colours on the effects, and its kind of specks in the air.
local function dress()
	local c = World.colors
	TINTS.cyan = c.outline
	TINTS.white = Color3.new(1, 1, 1)
	TINTS.ice = c.shard
	TINTS.teal = c.giver
	TINTS.pink = c.hazardMoving
	TINTS.streak = c.track
	TINTS.phase = c.phaseBright
	TINTS.red = c.hazardMoving
	TINTS.crumble = c.crumbleCrest
	TINTS.debris = c.crumble
	edgeColor = c.outline
	local look = World.motes()
	for i, m in motes do
		local s = look.min + (look.max - look.min) * hash(i, 1)
		m.part.Size = Vector3.new(s, s * look.tall, s)
		;(m.part :: Part).Shape = if look.round then Enum.PartType.Ball else Enum.PartType.Block
		m.part.Color = World.rgb(look.colors[1 + math.floor(hash(i, 2) * #look.colors)])
		m.opacity = look.opacity * (0.4 + 0.6 * hash(i, 3))
		m.part.Transparency = 1 - m.opacity
	end
end

function Fx.start()
	if folder then
		return
	end
	local f = Instance.new("Folder")
	f.Name = "Fx"
	f.Parent = workspace
	folder = f
	for i = 1, POOL_SIZE do
		table.insert(parts, newStroke(f, `Spark{i}`))
	end
	for i = 1, RING_COUNT do
		local strokes: { BasePart } = {}
		for k = 1, RING_STROKES do
			table.insert(strokes, newStroke(f, `Ring{i}_{k}`))
		end
		table.insert(ringParts, strokes)
	end
	for i = 1, #GLINT do
		core[i] = newStroke(f, `Glint{i}`)
	end
	for _, p in core do
		p.Color = Color3.new(1, 1, 1)
	end
	-- This player's own picture only, on top of the server's grade.
	local cc = Instance.new("ColorCorrectionEffect")
	cc.Name = "HitFlash"
	cc.Enabled = false
	cc.Parent = Lighting
	grade = cc
	for i = 1, MOTE_COUNT do
		local p = newStroke(f, `Mote{i}`)
		table.insert(motes, {
			part = p,
			x = (hash(i, 4) - 0.5) * MOTE_SPAN_X,
			y = (hash(i, 5) - 0.5) * MOTE_SPAN_Y,
			z = -20 - 30 * hash(i, 6), -- well behind the track: they slide past slower
			phase = hash(i, 7) * 6.28,
			drift = 0.6 + 1.2 * hash(i, 8),
			opacity = 0,
		})
		table.insert(moverParts, p)
		table.insert(moverFrames, CFrame.identity)
	end
	buildVignette()
	Skin.bind(dress)
	Graphics.bind(function(low)
		for _, m in motes do
			m.part.Parent = if low then nil else f
		end
	end)
end

-- Lift the whole picture for an instant. Never twice in quick succession, and not at all
-- with Reduced Motion on.
local function lift(amount: number)
	local now = os.clock()
	if amount <= 0 or GuiService.ReducedMotionEnabled or now - flashedAt < Impact.FLASH_GAP then
		return
	end
	flashedAt = now
	flash = math.min(amount, Impact.MAX_FLASH)
end

-- How strong the flash on screen is right now, for BikeView.steadyGlow.
function Fx.flashLevel(): number
	return flash
end

local function lightEdges(color: Color3, level: number)
	edgeColor = color
	edgeLevel = math.max(edgeLevel, level)
end

-- A white-hot glint that's gone almost before you see it: a star with its long rays along
-- `angle` and `cross` as much across it. It rides along at `vx`.
local function burn(x: number, y: number, vx: number, angle: number, size: number, cross: number)
	coreX, coreY, coreVx, coreAngle, coreSize, coreCross, coreAge = x, y, vx, angle, size, cross, 0
end

-- Each flip throws sparks off the spin; the longer the chain, the more of them.
function Fx.flip(x: number, y: number, angle: number, vx: number, chain: number)
	local n = math.min(chain, 5)
	-- Two opposite sprays, like a pinwheel.
	for side = 0, 1 do
		Sparks.burst(pool, x, y, {
			count = 2 + n,
			tint = if n >= 3 then "white" else "cyan",
			speed = 14 + 4 * n,
			angle = angle + side * math.pi,
			spread = 0.5,
			life = 0.35,
			gravity = 10,
			inheritX = vx * 0.6,
			transparency = 0.3,
		})
	end
	if n >= 2 then
		Rings.burst(ringPool, x, y, {
			to = 2.5 + 0.8 * n,
			from = 1.5,
			tint = "cyan",
			vx = vx * CARRY,
			width = 0.12 + 0.03 * n,
			life = 0.3,
			transparency = 0.45,
		})
	end
end

-- Touching down: sparks fan off the wheels and a ring bursts up off the ground. A hard
-- landing without flips just kicks up sparks. `main` and `tip` are for rides with colours of
-- their own: a perfect one bursts in those, with a crown of light standing up off the ground.
function Fx.landing(x: number, y: number, angle: number, vx: number, perfect: boolean, hit: Impact.Recipe, main: Color3?, tip: Color3?)
	if hit.power <= 0 then
		return
	end
	local gx = x + math.sin(angle) * WHEEL_DROP
	local gy = y - math.cos(angle) * WHEEL_DROP
	local up = angle + math.pi / 2
	local p = hit.power
	local own = perfect and hit.rings > 0 and main ~= nil
	if own then
		TINTS.own = main :: Color3
		TINTS.ownTip = tip or main :: Color3
	end
	-- Low sprays both ways along the ground, so the hit reads as wide as it is hard.
	for side = -1, 1, 2 do
		Sparks.burst(pool, gx, gy, {
			count = math.ceil(hit.sparks / 2),
			tint = if own then "ownTip" else "cyan",
			speed = 18 + 34 * p,
			angle = up - side * 1.05,
			spread = 0.45,
			life = 0.3 + 0.2 * p,
			gravity = 60,
			stretch = 0.045,
			inheritX = vx * 0.6,
			width = 0.08 + 0.06 * p,
			transparency = 0.25,
		})
	end
	for i = 1, if own then math.max(hit.rings, 2) else hit.rings do
		Rings.burst(ringPool, gx, gy, {
			to = hit.ring * (1 + 0.35 * (i - 1)),
			tint = if perfect and i == 1 then "white" elseif own then "own" else "cyan",
			angle = angle,
			arc = DOME,
			squash = 0.6,
			width = 0.2 + 0.35 * p,
			vx = vx * CARRY,
			vy = vx * CARRY * math.tan(math.clamp(angle, -1, 1)),
			life = 0.35 + 0.15 * p,
			delay = 0.07 * (i - 1),
			transparency = 0.15,
		})
	end
	if perfect and hit.rings > 0 then
		Sparks.burst(pool, gx, gy, {
			count = hit.sparks,
			tint = if own then "own" else "white",
			speed = 24 + 30 * p,
			angle = up,
			spread = 1.2,
			life = 0.5 + 0.2 * p,
			gravity = 45,
			stretch = 0.045,
			inheritX = vx * 0.6,
			width = 0.09 + 0.05 * p,
			transparency = 0.05,
		})
		if own then
			for i = 0, CROWN - 1 do
				local side = 2 * i / (CROWN - 1) - 1
				Sparks.burst(pool, gx, gy, {
					count = 1,
					tint = if i % 2 == 0 then "own" else "ownTip",
					speed = 62 + 45 * p,
					angle = up + 1.15 * side,
					spread = 0.04,
					life = 0.42 + 0.15 * p,
					gravity = 0,
					drag = 6,
					stretch = 0.075,
					minLength = 0.8,
					inheritX = vx * CARRY,
					width = 0.2 + 0.1 * p,
					transparency = 0,
					z = -1.9, -- behind the road, like the rings
				})
			end
		end
		if hit.flash > 0 then
			burn(gx, gy, vx, angle, 5 + 6 * p, 0.4)
		end
	end
	lift(hit.flash)
end

-- Crash: a white-hot core, two rings, and a long spray thrown on the way you were going.
function Fx.crash(x: number, y: number, vx: number, hit: Impact.Recipe)
	local ahead = if vx >= 0 then 0 else math.pi
	burn(x, y, 0, 0.5, 13, 0.9) -- tilted, so it doesn't sit square like a gun sight
	lift(hit.flash)
	lightEdges(World.colors.hazardMoving, 0.8)
	Rings.burst(ringPool, x, y, { to = hit.ring, tint = "white", width = 1, lean = ahead, life = 0.45, transparency = 0.05 })
	Rings.burst(ringPool, x, y, { to = hit.ring * 1.4, tint = "red", width = 0.6, lean = ahead + math.pi, life = 0.6, delay = 0.06, transparency = 0.15 })
	Sparks.burst(pool, x, y, {
		count = hit.sparks,
		tint = "white",
		speed = 75,
		spread = math.pi,
		life = 0.6,
		gravity = 35,
		drag = 3.5,
		stretch = 0.05,
		inheritX = vx * 0.35,
		width = 0.17,
		transparency = 0,
	})
	Sparks.burst(pool, x, y, {
		count = hit.sparks,
		tint = "cyan",
		speed = 32,
		spread = math.pi,
		life = 0.9,
		gravity = 45,
		inheritX = vx * 0.45,
		width = 0.1,
		transparency = 0.15,
	})
end

-- Picking something up: a ring and a floaty twinkle in its colour ("ice" or "teal").
function Fx.pickup(x: number, y: number, vx: number, tint: string)
	Rings.burst(ringPool, x, y, { to = 5, tint = tint, vx = vx * CARRY, width = 0.3, life = 0.4, transparency = 0.2 })
	Sparks.burst(pool, x, y, {
		count = 16,
		tint = tint,
		speed = 22,
		spread = math.pi,
		inheritX = vx * 0.5,
		life = 0.55,
		gravity = 0,
		drag = 4,
		stretch = 0.02,
		minLength = 0.22,
		width = 0.12,
		transparency = 0.1,
	})
end

-- A crumbling plank between two points starts to give: grit trickles off its underside.
function Fx.grit(x0: number, y0: number, x1: number, y1: number)
	local at = hash(os.clock() * 31.7, 1)
	Sparks.burst(pool, x0 + (x1 - x0) * at, y0 + (y1 - y0) * at - 0.9, {
		count = 1,
		tint = "debris",
		speed = 5,
		angle = -math.pi / 2,
		spread = 0.6,
		life = 0.5,
		gravity = 60,
		stretch = 0.012,
		minLength = 0.14,
		width = 0.13,
		transparency = 0.1,
	})
end

-- The plank breaks: a line of sparks along its top and grit falling with the pieces.
function Fx.crumble(x0: number, y0: number, x1: number, y1: number)
	local slope = math.atan2(y1 - y0, x1 - x0)
	for i = 1, 5 do
		local at = (i - 0.5) / 5
		local x, y = x0 + (x1 - x0) * at, y0 + (y1 - y0) * at
		Sparks.burst(pool, x, y - 0.1, {
			count = 2,
			tint = "crumble",
			speed = 13,
			angle = slope + math.pi / 2,
			spread = 1.1,
			life = 0.4,
			gravity = 55,
			width = 0.09,
			transparency = 0.1,
			z = -1.9, -- behind the road, so the next plank stays clear
		})
		Sparks.burst(pool, x, y - 1.2, {
			count = 2,
			tint = "debris",
			speed = 9,
			angle = -math.pi / 2,
			spread = 1.3,
			life = 0.65,
			gravity = 55,
			drag = 1,
			stretch = 0.01,
			minLength = 0.18,
			width = 0.16,
			transparency = 0.1,
		})
	end
end

-- Phase kicks in: a ring stands up behind the ride and a jet of streaks blasts backwards.
-- `color` is for rides with a phase of their own.
function Fx.phaseStart(x: number, y: number, vx: number, hit: Impact.Recipe, color: Color3?)
	local tint = "cyan"
	if color then
		TINTS.spirit = color
		tint = "spirit"
	end
	local back = if vx >= 0 then math.pi else 0
	burn(x, y, vx, 0, 9, 0.3)
	lift(hit.flash)
	lightEdges(World.colors.outline, 0.7)
	Rings.burst(ringPool, x, y, { to = hit.ring, tint = tint, vx = vx * CARRY, width = 0.75, lean = back, life = 0.45, transparency = 0.1 })
	Sparks.burst(pool, x, y, {
		count = hit.sparks,
		tint = tint,
		speed = 60,
		angle = back,
		spread = 0.4,
		life = 0.4,
		gravity = 0,
		drag = 3,
		stretch = 0.05,
		width = 0.12,
		transparency = 0.15,
	})
end

function Fx.clear()
	Sparks.clear(pool)
	Rings.clear(ringPool)
	streakDebt = 0
	grindDebt = 0
	coreAge = CORE_LIFE
	flash = 0
	edgeLevel = 0
end

-- Sparks streaming off the back wheel while phasing along the ground.
local function emitGrind(dt: number, ride: Ride)
	if not (ride.phasing and ride.grounded) then
		grindDebt = 0
		return
	end
	grindDebt += dt * GRIND_RATE
	local side = if ride.vx >= 0 then -1 else 1
	local along, down = Config.Bike.halfWheelBase * side, -WHEEL_DROP
	local c, s = math.cos(ride.angle), math.sin(ride.angle)
	local gx, gy = ride.x + along * c - down * s, ride.y + along * s + down * c
	while grindDebt >= 1 do
		grindDebt -= 1
		Sparks.burst(pool, gx, gy, {
			count = 1,
			tint = "phase",
			speed = 34,
			angle = ride.angle + math.pi / 2 - side * 1.15,
			spread = 0.3,
			life = 0.3,
			gravity = 50,
			inheritX = ride.vx * 0.4,
			width = 0.1,
			transparency = 0.15,
		})
	end
end

-- Speed lines past the ride, longer and more of them the faster you go over the cap.
local function emitStreaks(dt: number, x: number, y: number, vx: number, vy: number)
	local speed = math.sqrt(vx * vx + vy * vy)
	if speed < STREAK_SPEED then
		streakDebt = 0
		return
	end
	local k = math.clamp((speed - STREAK_SPEED) / (STREAK_FULL - STREAK_SPEED), 0, 1)
	streakDebt += dt * (14 + 56 * k)
	local dir = math.atan2(vy, vx)
	while streakDebt >= 1 do
		streakDebt -= 1
		local seed = os.clock() * 37.1 + streakDebt * 13.7
		local oy = (hash(seed, 1) - 0.5) * 30
		local ox = 10 + hash(seed, 2) * 22
		Sparks.burst(pool, x + ox * math.cos(dir), y + oy, {
			count = 1,
			tint = "streak",
			speed = speed * 0.55,
			angle = dir + math.pi, -- rush back past the ride
			spread = 0.02,
			life = 0.22,
			gravity = 0,
			drag = 0,
			width = 0.05 + 0.05 * k,
			stretch = 0.05 + 0.03 * k,
			minLength = 0.6 + k,
			transparency = 0.45 + 0.35 * (1 - k),
			z = -2.2 - hash(seed, 3) * 6, -- behind the track, so they never cover it
		})
	end
end

local function drawRings(dt: number)
	Rings.step(ringPool, dt)
	for i, ring in ringPool.slots do
		local strokes = ringParts[i]
		if ring.alive then
			local radius, width, transparency = Rings.look(ring)
			local color = TINTS[ring.tint] or TINTS.white
			for k, p in strokes do
				if transparency < 1 then
					local x, y, len, angle = Rings.stroke(ring, radius, k, RING_STROKES)
					local w = width * Rings.taper(ring, k, RING_STROKES)
					p.Color = color
					p.Size = Vector3.new(len + w * 0.3, w, 0.05)
					p.CFrame = CFrame.new(x, y, RING_Z) * CFrame.Angles(0, 0, angle)
				end
				p.Transparency = transparency
			end
		elseif strokes[1].Transparency < 1 then
			for _, p in strokes do
				p.Transparency = 1
			end
		end
	end
end

-- The core, the lift of the picture and the edge glow all just die away.
local function drawFlash(dt: number, phasing: boolean)
	if core[1] then
		coreAge += dt
		if coreAge < CORE_LIFE then
			local t = coreAge / CORE_LIFE
			coreX += coreVx * dt
			coreY += coreVx * math.tan(coreAngle) * dt
			local at = CFrame.new(coreX, coreY, RING_Z - 0.2) * CFrame.Angles(0, 0, coreAngle)
			local thick = 0.075 * coreSize * (1 - t) + 0.02
			for i, p in core do
				local ray = GLINT[i]
				if ray[3] == 0 then
					p.Size = Vector3.new(coreSize * ray[1] * (0.8 + 0.8 * t), thick * ray[2], 0.05)
				else
					p.Size = Vector3.new(thick * ray[2], coreSize * coreCross * ray[1] * (1 - 0.3 * t), 0.05)
				end
				p.CFrame = at
				p.Transparency = 0.02 + 0.98 * t * t
			end
		elseif core[1].Transparency < 1 then
			for _, p in core do
				p.Transparency = 1
			end
		end
	end
	flash *= math.exp(-FLASH_FADE * dt)
	local cc = grade
	if cc then
		cc.Enabled = flash > 0.003
		cc.Brightness, cc.Contrast = Impact.grade(flash)
		cc.Saturation = flash
	end
	local rest = if phasing then PHASE_EDGE else 0
	edgeLevel = rest + (edgeLevel - rest) * math.exp(-EDGE_FADE * dt)
	for _, f in edges do
		f.BackgroundColor3 = edgeColor
		f.BackgroundTransparency = if edgeLevel < 0.01 then 1 else 1 - 0.45 * edgeLevel
	end
end

-- Call once a frame with what the ride is doing and the camera focus.
function Fx.update(dt: number, ride: Ride, camX: number, camY: number)
	if not folder then
		return
	end
	local phasing = ride.riding and ride.phasing
	local low = Graphics.isLow()
	if ride.riding then
		if not low then
			emitStreaks(dt, ride.x, ride.y, ride.vx, ride.vy)
		end
		emitGrind(dt, ride)
	else
		streakDebt = 0
		grindDebt = 0
	end
	if phasing then
		edgeColor = edgeColor:Lerp(World.colors.outline, 1 - math.exp(-EDGE_FADE * dt))
	end
	drawRings(dt)
	drawFlash(dt, phasing)
	Sparks.step(pool, dt)
	for i, s in pool.slots do
		local p = parts[i]
		if s.alive and not (low and i % 2 == 0) then
			local len, ang, tr, width, heat = Sparks.look(s)
			local color = TINTS[s.tint] or TINTS.white
			p.Color = if s.tint == "streak" or s.tint == "debris" then color else color:Lerp(TINTS.white, 0.8 * heat)
			p.Size = Vector3.new(len, width, 0.05)
			p.CFrame = CFrame.new(s.x, s.y, s.z) * CFrame.Angles(0, 0, ang)
			p.Transparency = tr
		elseif p.Transparency < 1 then
			p.Transparency = 1
		end
	end
	if low then
		return -- no motes; the listener in Fx.start hid them
	end
	-- Motes wrap round the camera so there are always some in view.
	local t = os.clock()
	local look = World.motes()
	local calm = GuiService.ReducedMotionEnabled
	local rise, wind = if calm then 0 else look.rise * t, if calm then 0 else look.wind * t
	for i, m in motes do
		local swing = t * 0.3 * m.drift + m.phase
		-- Each at its own pace, so they don't move as one sheet.
		local pace = 0.7 + 0.4 * m.drift
		local wx = camX + (m.x + wind * pace + math.cos(swing * 1.3) * look.sway - camX) % MOTE_SPAN_X - MOTE_SPAN_X / 2
		local wy = camY + (m.y + rise * pace + math.sin(swing) * look.sway - camY) % MOTE_SPAN_Y - MOTE_SPAN_Y / 2
		local at = CFrame.new(wx, wy, m.z)
		moverFrames[i] = if look.tumble then at * CFrame.Angles(t * 0.4 * m.drift, t * 0.3, m.phase) else at
		if look.twinkle > 0 then
			local lit = 0.5 + 0.5 * math.sin(t * 1.6 * m.drift + m.phase * 3)
			m.part.Transparency = 1 - m.opacity * (1 - look.twinkle * lit)
		end
	end
	workspace:BulkMoveTo(moverParts, moverFrames, Enum.BulkMoveMode.FireCFrameChanged)
end

return Fx
