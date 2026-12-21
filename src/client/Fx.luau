--!strict
-- World effects around the ride (cosmetic only; the simulation never sees them):
--  * sparks: thin neon strokes stretched along their motion, for landings, crashes,
--    pickups and the kick when phase starts
--  * speed streaks: faint cyan lines rushing past while you're over normal top speed
--  * motes: a few dim specks drifting far behind the track, for depth
--  * a soft dark vignette round the screen edges so the eye sits on the ride
-- Everything stays dim and thin so the landing surface is always the clearest thing on
-- screen; only perfect landings and crashes get white.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Sparks = require(ReplicatedStorage.Shared.Sparks)
local Theme = require("./Theme")

type Mote = { part: BasePart, x: number, y: number, z: number, phase: number, drift: number }

local Fx = {}

local POOL_SIZE = 96
local MOTE_COUNT = 34
local MOTE_SPAN_X = 220 -- motes wrap round within this window about the camera
local MOTE_SPAN_Y = 120
local STREAK_SPEED = Config.Physics.maxSpeed + 2 -- only above the normal cap (phase speed)
local STREAK_FULL = Config.Physics.phaseMaxSpeed
local WHEEL_DROP = Config.Bike.wheelRadius -- from the bike's pivot down to the ground

local TINTS: { [string]: Color3 } = {
	cyan = Theme.outline,
	white = Color3.new(1, 1, 1),
	ice = Theme.shard,
	teal = Theme.giver,
	pink = Theme.hazardMoving,
	streak = Theme.track,
}

local folder: Folder? = nil
local pool = Sparks.new(POOL_SIZE)
local parts: { BasePart } = {}
local motes: { Mote } = {}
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

-- A soft edge band that darkens toward the screen border.
local function edge(gui: ScreenGui, size: UDim2, position: UDim2, rotation: number)
	local f = Instance.new("Frame")
	f.Name = "Vignette"
	f.BackgroundColor3 = Color3.new(0, 0, 0)
	f.BorderSizePixel = 0
	f.Size = size
	f.Position = position
	f.Parent = gui
	local g = Instance.new("UIGradient")
	g.Rotation = rotation
	g.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.45),
		NumberSequenceKeypoint.new(1, 1),
	})
	g.Parent = f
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
	edge(gui, UDim2.fromScale(1, 0.18), UDim2.fromScale(0, 0), 90) -- top
	edge(gui, UDim2.fromScale(1, 0.18), UDim2.fromScale(0, 0.82), -90) -- bottom
	edge(gui, UDim2.fromScale(0.12, 1), UDim2.fromScale(0, 0), 0) -- left
	edge(gui, UDim2.fromScale(0.12, 1), UDim2.fromScale(0.88, 0), 180) -- right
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
	for i = 1, MOTE_COUNT do
		local p = newStroke(f, `Mote{i}`)
		local s = 0.18 + 0.22 * hash(i, 1)
		p.Size = Vector3.new(s, s, s)
		p.Color = if hash(i, 2) < 0.7 then Theme.glow else Theme.moverGlow
		p.Transparency = 0.35 + 0.4 * hash(i, 3)
		table.insert(motes, {
			part = p,
			x = (hash(i, 4) - 0.5) * MOTE_SPAN_X,
			y = (hash(i, 5) - 0.5) * MOTE_SPAN_Y,
			z = -20 - 30 * hash(i, 6), -- well behind the track: they slide past slower
			phase = hash(i, 7) * 6.28,
			drift = 0.6 + 1.2 * hash(i, 8),
		})
		table.insert(moverParts, p)
		table.insert(moverFrames, CFrame.identity)
	end
	buildVignette()
end

-- Landing a jump with flips: a low fan of cyan sparks off the wheels; a perfect one
-- adds a brighter white spray.
function Fx.landing(x: number, y: number, angle: number, vx: number, perfect: boolean)
	local gx = x + math.sin(angle) * WHEEL_DROP
	local gy = y - math.cos(angle) * WHEEL_DROP
	local up = angle + math.pi / 2
	Sparks.burst(pool, gx, gy, {
		count = 8,
		tint = "cyan",
		speed = 16,
		angle = up,
		spread = 1.2,
		life = 0.35,
		gravity = 50,
		inheritX = vx * 0.3,
		transparency = 0.35,
	})
	if perfect then
		Sparks.burst(pool, gx, gy, {
			count = 14,
			tint = "white",
			speed = 26,
			angle = up,
			spread = 1.35,
			life = 0.5,
			gravity = 45,
			inheritX = vx * 0.3,
			width = 0.09,
			transparency = 0.1,
		})
	end
end

-- Crash: a sharp spray every way, white core and cyan edges.
function Fx.crash(x: number, y: number, vx: number)
	Sparks.burst(pool, x, y, {
		count = 18,
		tint = "white",
		speed = 34,
		spread = math.pi,
		life = 0.55,
		gravity = 35,
		inheritX = vx * 0.25,
		width = 0.1,
		transparency = 0.05,
	})
	Sparks.burst(pool, x, y, {
		count = 14,
		tint = "cyan",
		speed = 22,
		spread = math.pi,
		life = 0.7,
		gravity = 40,
		inheritX = vx * 0.25,
		transparency = 0.25,
	})
end

-- Picking something up: a small floaty twinkle in its colour ("ice" or "teal").
function Fx.pickup(x: number, y: number, tint: string)
	Sparks.burst(pool, x, y, {
		count = 10,
		tint = tint,
		speed = 12,
		spread = math.pi,
		life = 0.5,
		gravity = 0,
		drag = 4,
		stretch = 0.02,
		minLength = 0.18,
		transparency = 0.2,
	})
end

-- Phase kicks in: a quick backwards puff of streaks.
function Fx.phaseStart(x: number, y: number, vx: number)
	local back = if vx >= 0 then math.pi else 0
	Sparks.burst(pool, x, y, {
		count = 10,
		tint = "cyan",
		speed = 30,
		angle = back,
		spread = 0.45,
		life = 0.3,
		gravity = 0,
		drag = 3,
		stretch = 0.05,
		transparency = 0.4,
	})
end

function Fx.clear()
	Sparks.clear(pool)
	streakDebt = 0
end

-- Faint speed lines past the ride, more of them the faster you go over the cap.
local function emitStreaks(dt: number, x: number, y: number, vx: number, vy: number)
	local speed = math.sqrt(vx * vx + vy * vy)
	if speed < STREAK_SPEED then
		streakDebt = 0
		return
	end
	local k = math.clamp((speed - STREAK_SPEED) / (STREAK_FULL - STREAK_SPEED), 0, 1)
	streakDebt += dt * (10 + 30 * k)
	local dir = math.atan2(vy, vx)
	while streakDebt >= 1 do
		streakDebt -= 1
		local seed = os.clock() * 37.1 + streakDebt * 13.7
		local oy = (hash(seed, 1) - 0.5) * 10
		local ox = 6 + hash(seed, 2) * 10
		Sparks.burst(pool, x + ox * math.cos(dir), y + oy, {
			count = 1,
			tint = "streak",
			speed = speed * 0.55,
			angle = dir + math.pi, -- rush back past the ride
			spread = 0.02,
			life = 0.22,
			gravity = 0,
			drag = 0,
			width = 0.05,
			stretch = 0.05,
			minLength = 0.6,
			transparency = 0.55 + 0.25 * (1 - k),
			z = -1.5 + hash(seed, 3) * 3,
		})
	end
end

-- Call once a frame with the bike's pose and velocity and the camera focus. `active`
-- is false between runs (no new streaks, but existing sparks finish).
function Fx.update(dt: number, x: number, y: number, vx: number, vy: number, active: boolean, camX: number, camY: number)
	if not folder then
		return
	end
	if active then
		emitStreaks(dt, x, y, vx, vy)
	else
		streakDebt = 0
	end
	Sparks.step(pool, dt)
	for i, s in pool.slots do
		local p = parts[i]
		if s.alive then
			local len, ang, tr = Sparks.look(s)
			p.Color = TINTS[s.tint] or TINTS.white
			p.Size = Vector3.new(len, s.width, 0.05)
			p.CFrame = CFrame.new(s.x, s.y, s.z) * CFrame.Angles(0, 0, ang)
			p.Transparency = tr
		elseif p.Transparency < 1 then
			p.Transparency = 1
		end
	end
	-- Motes wrap round the camera so there are always some in view.
	local t = os.clock()
	for i, m in motes do
		local wx = camX + (m.x - camX) % MOTE_SPAN_X - MOTE_SPAN_X / 2
		local bob = math.sin(t * 0.3 * m.drift + m.phase) * 2
		local wy = camY + (m.y + bob - camY) % MOTE_SPAN_Y - MOTE_SPAN_Y / 2
		moverFrames[i] = CFrame.new(wx, wy, m.z) * CFrame.Angles(t * 0.4 * m.drift, t * 0.3, m.phase)
	end
	workspace:BulkMoveTo(moverParts, moverFrames, Enum.BulkMoveMode.FireCFrameChanged)
end

return Fx
