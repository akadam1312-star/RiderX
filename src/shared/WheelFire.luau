--!strict
-- How the wheel fire moves (cosmetic only, drawn by BikeView).
-- The flames are blown by the air the ride moves through: they point away from the
-- ride's velocity (forward speed streams them back, falling throws them up, a
-- launch drags them down a little), with heat always lifting them. The direction
-- sits on a soft spring, so when the motion changes (a landing, a kicker, a
-- bounce) the flames whip round, overshoot and settle; the tips follow the base
-- on a looser spring, so they lag and curl. Wheel spin drags the flames round the
-- rim a little. Each burning wheel also drops a short trail of fire puffs that
-- drift, lift and burn out in a fraction of a second.
-- Pure maths so it can be tested headless.

export type Puff = {
	x: number,
	y: number,
	vx: number,
	vy: number,
	age: number, -- seconds; dead once age >= PUFF_LIFE
	size: number, -- size at birth (studs)
}

export type State = {
	dirX: number, -- where the flame base points (not quite unit while it swings)
	dirY: number,
	dirVX: number,
	dirVY: number,
	tipX: number, -- where the flame tips point (lags the base)
	tipY: number,
	tipVX: number,
	tipVY: number,
	stretch: number, -- flame length scale: faster air = longer flames
	swirl: number, -- radians the flames are dragged round the rim by spin
	puffs: { { Puff } }, -- per wheel, fixed ring of puffs
	nextPuff: { number },
	travel: { number }, -- distance each wheel moved since its last puff
	sinceLast: { number }, -- time since each wheel's last puff
	lastX: { number },
	lastY: { number },
	wasLit: boolean,
	primed: boolean,
}

local WheelFire = {}

WheelFire.PUFFS_PER_WHEEL = 12
WheelFire.PUFF_LIFE = 0.3

local BUOYANCY = 24 -- studs/s of "lift": standing still the flames just rise
local DRAG = 1 -- how strongly the air the ride moves through bends them
local MIN_DOWN = -0.34 -- flames never point more than ~20 deg below level
local DIR_STIFFNESS = 110
local DIR_DAMPING = 12 -- under-damped: a sharp change swings past and settles
local TIP_STIFFNESS = 45
local TIP_DAMPING = 7.5
local STRETCH_RATE = 6
local SWIRL_PER_SPIN = 0.012 -- radians of drag per rad/s of wheel spin
local MAX_SWIRL = 0.35
local PUFF_SPACING = 1.3 -- studs of travel between puffs
local PUFF_EVERY = 0.06 -- and at least this often, even standing still
local PUFF_DRAG = 7 -- puffs lose their speed fast (air stops them)
local PUFF_LIFT = 20 -- studs/s^2 of rise
local MAX_STEP = 1 / 60
local TELEPORT = 50

function WheelFire.new(wheels: number): State
	local s: State = {
		dirX = 0,
		dirY = 1,
		dirVX = 0,
		dirVY = 0,
		tipX = 0,
		tipY = 1,
		tipVX = 0,
		tipVY = 0,
		stretch = 1,
		swirl = 0,
		puffs = {},
		nextPuff = {},
		travel = {},
		sinceLast = {},
		lastX = {},
		lastY = {},
		wasLit = false,
		primed = false,
	}
	for w = 1, wheels do
		local ring = table.create(WheelFire.PUFFS_PER_WHEEL) :: { Puff }
		for i = 1, WheelFire.PUFFS_PER_WHEEL do
			ring[i] = { x = 0, y = 0, vx = 0, vy = 0, age = math.huge, size = 0 }
		end
		s.puffs[w] = ring
		s.nextPuff[w] = 1
		s.travel[w] = 0
		s.sinceLast[w] = 0
		s.lastX[w] = 0
		s.lastY[w] = 0
	end
	return s
end

-- Where the air pushes the flames for a ride moving at (velX, velY): unit vector and
-- the strength of the flow.
function WheelFire.target(velX: number, velY: number): (number, number, number)
	local tx, ty = -velX * DRAG, BUOYANCY - velY * DRAG
	local m = math.sqrt(tx * tx + ty * ty)
	if m < 1e-6 then
		return 0, 1, 0
	end
	local ux, uy = tx / m, ty / m
	if uy < MIN_DOWN then
		-- Don't dig into the ground behind on a climb or a launch.
		uy = MIN_DOWN
		ux = (if ux < 0 then -1 else 1) * math.sqrt(1 - uy * uy)
	end
	return ux, uy, m
end

-- Snuff the trail and settle the flames (respawn, teleport).
function WheelFire.reset(s: State)
	s.dirX, s.dirY, s.dirVX, s.dirVY = 0, 1, 0, 0
	s.tipX, s.tipY, s.tipVX, s.tipVY = 0, 1, 0, 0
	s.stretch, s.swirl = 1, 0
	for _, ring in s.puffs do
		for _, p in ring do
			p.age = math.huge
		end
	end
	s.primed = false
end

-- Advance one frame. `velX/velY` is the ride's world velocity, `spin` the wheels'
-- angular velocity (rad/s, + is anticlockwise), `centres` the wheel centres as
-- {x1, y1, x2, y2, ...} and `radii` their radii. `lit` = the wheels are burning
-- (a dying trail still burns out when they go out).
function WheelFire.step(
	s: State,
	velX: number,
	velY: number,
	spin: number,
	centres: { number },
	radii: { number },
	lit: boolean,
	dt: number
)
	if dt <= 0 then
		return
	end
	local wheels = #s.puffs
	local jumped = false
	for w = 1, wheels do
		local cx, cy = centres[w * 2 - 1], centres[w * 2]
		if s.primed and (math.abs(cx - s.lastX[w]) > TELEPORT or math.abs(cy - s.lastY[w]) > TELEPORT) then
			jumped = true
		end
	end
	if jumped then
		WheelFire.reset(s)
	end

	local ux, uy, flow = WheelFire.target(velX, velY)
	if not s.primed or lit and not s.wasLit then
		-- Light straight into the current pose rather than swinging in from upright.
		s.dirX, s.dirY, s.tipX, s.tipY = ux, uy, ux, uy
		s.dirVX, s.dirVY, s.tipVX, s.tipVY = 0, 0, 0, 0
	end
	s.wasLit = lit
	local stretchGoal = math.clamp(0.75 + flow / 110, 0.75, 1.5)
	local swirlGoal = math.clamp(spin * SWIRL_PER_SPIN, -MAX_SWIRL, MAX_SWIRL)

	-- Springs, in small steps so long frames stay stable.
	local left = math.min(dt, 0.1)
	while left > 0 do
		local h = math.min(left, MAX_STEP)
		left -= h
		s.dirVX += (DIR_STIFFNESS * (ux - s.dirX) - DIR_DAMPING * s.dirVX) * h
		s.dirVY += (DIR_STIFFNESS * (uy - s.dirY) - DIR_DAMPING * s.dirVY) * h
		s.dirX += s.dirVX * h
		s.dirY += s.dirVY * h
		s.tipVX += (TIP_STIFFNESS * (s.dirX - s.tipX) - TIP_DAMPING * s.tipVX) * h
		s.tipVY += (TIP_STIFFNESS * (s.dirY - s.tipY) - TIP_DAMPING * s.tipVY) * h
		s.tipX += s.tipVX * h
		s.tipY += s.tipVY * h
	end
	local a = math.min(1, dt * STRETCH_RATE)
	s.stretch += (stretchGoal - s.stretch) * a
	s.swirl += (swirlGoal - s.swirl) * a

	-- Trail: age the puffs, then drop new ones at the trailing edge of each rim.
	local drag = math.exp(-PUFF_DRAG * dt)
	local dx, dy = WheelFire.direction(s)
	for w = 1, wheels do
		local ring = s.puffs[w]
		for _, p in ring do
			if p.age < WheelFire.PUFF_LIFE then
				p.age += dt
				p.vx *= drag
				p.vy = p.vy * drag + PUFF_LIFT * dt
				p.x += p.vx * dt
				p.y += p.vy * dt
			end
		end
		local cx, cy = centres[w * 2 - 1], centres[w * 2]
		local r = radii[w] or 1
		if s.primed then
			s.travel[w] += math.sqrt((cx - s.lastX[w]) ^ 2 + (cy - s.lastY[w]) ^ 2)
		end
		s.sinceLast[w] += dt
		s.lastX[w], s.lastY[w] = cx, cy
		if lit and (s.travel[w] >= PUFF_SPACING or s.sinceLast[w] >= PUFF_EVERY) then
			s.travel[w] = 0
			s.sinceLast[w] = 0
			local i = s.nextPuff[w]
			s.nextPuff[w] = i % WheelFire.PUFFS_PER_WHEEL + 1
			local p = ring[i]
			p.x, p.y = cx + dx * r * 1.05, cy + dy * r * 1.05
			-- Keeps a little of the ride's speed and a puff along the flame.
			p.vx = velX * 0.12 + dx * 5
			p.vy = velY * 0.12 + dy * 5
			p.age = 0
			p.size = r * (0.45 + 0.15 * s.stretch)
		end
	end
	s.primed = true
end

-- The flame base direction as a unit vector.
function WheelFire.direction(s: State): (number, number)
	local m = math.sqrt(s.dirX * s.dirX + s.dirY * s.dirY)
	if m < 1e-6 then
		return 0, 1
	end
	return s.dirX / m, s.dirY / m
end

-- The flame tip direction as a unit vector.
function WheelFire.tipDirection(s: State): (number, number)
	local m = math.sqrt(s.tipX * s.tipX + s.tipY * s.tipY)
	if m < 1e-6 then
		return 0, 1
	end
	return s.tipX / m, s.tipY / m
end

-- How burnt out a puff is: 0 at birth, 1 when gone.
function WheelFire.puffFade(p: Puff): number
	return math.clamp(p.age / WheelFire.PUFF_LIFE, 0, 1)
end

return WheelFire
