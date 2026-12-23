--!strict
-- A small fixed-size particle system for the client's sparks and speed streaks
-- (cosmetic only). It is pure maths over a pool of slots so it can be tested headless;
-- client/Fx draws each live slot as a thin neon stroke stretched along its velocity.
-- The pool never grows: when it is full, new sparks replace the oldest ones.

export type Spark = {
	alive: boolean,
	x: number,
	y: number,
	z: number,
	vx: number,
	vy: number,
	age: number,
	life: number,
	gravity: number,
	drag: number,
	width: number,
	stretch: number, -- stroke length per unit of speed
	minLength: number,
	tint: string, -- palette key; the client maps it to a colour
	startTransparency: number,
}

export type Pool = {
	slots: { Spark },
	next: number, -- slot to reuse when the pool is full
	seed: number,
}

export type BurstOptions = {
	count: number,
	tint: string,
	speed: number, -- average launch speed (studs/s)
	spread: number?, -- radians either side of `angle`; default a half circle (up)
	angle: number?, -- launch direction (radians, 0 = +X); default straight up
	life: number?, -- seconds
	gravity: number?,
	drag: number?, -- fraction of speed lost per second
	width: number?,
	stretch: number?,
	minLength: number?,
	transparency: number?, -- at birth; fades to 1
	z: number?,
	inheritX: number?, -- carried along with the bike
}

local Sparks = {}

function Sparks.new(size: number): Pool
	local slots = table.create(size) :: { Spark }
	for i = 1, size do
		slots[i] = {
			alive = false,
			x = 0,
			y = 0,
			z = 0,
			vx = 0,
			vy = 0,
			age = 0,
			life = 1,
			gravity = 0,
			drag = 0,
			width = 0.08,
			stretch = 0,
			minLength = 0.1,
			tint = "white",
			startTransparency = 0,
		}
	end
	return { slots = slots, next = 1, seed = 0 }
end

-- Cheap deterministic noise in 0..1, so tests are repeatable.
local function rand(pool: Pool): number
	pool.seed += 1
	local v = math.sin(pool.seed * 12.9898 + 4.1414) * 43758.5453
	return v - math.floor(v)
end

local function claim(pool: Pool): Spark
	for _, s in pool.slots do
		if not s.alive then
			return s
		end
	end
	-- Full: recycle in turn, so the oldest-ish go first.
	local s = pool.slots[pool.next]
	pool.next = pool.next % #pool.slots + 1
	return s
end

function Sparks.burst(pool: Pool, x: number, y: number, o: BurstOptions)
	local spread = o.spread or math.pi / 2
	local angle = o.angle or math.pi / 2
	local life = o.life or 0.45
	for _ = 1, o.count do
		local s = claim(pool)
		local a = angle + (rand(pool) * 2 - 1) * spread
		local speed = o.speed * (0.45 + 0.85 * rand(pool))
		s.alive = true
		s.x, s.y, s.z = x, y, o.z or 0.9
		s.vx = math.cos(a) * speed + (o.inheritX or 0)
		s.vy = math.sin(a) * speed
		s.age = 0
		s.life = life * (0.6 + 0.6 * rand(pool))
		s.gravity = o.gravity or 40
		s.drag = o.drag or 2.5
		s.width = o.width or 0.08
		s.stretch = o.stretch or 0.03
		s.minLength = o.minLength or 0.12
		s.tint = o.tint
		s.startTransparency = o.transparency or 0.15
	end
end

function Sparks.step(pool: Pool, dt: number)
	if dt <= 0 then
		return
	end
	local keep = math.exp(-dt)
	for _, s in pool.slots do
		if s.alive then
			s.age += dt
			if s.age >= s.life then
				s.alive = false
			else
				local damp = keep ^ s.drag
				s.vx *= damp
				s.vy = s.vy * damp - s.gravity * dt
				s.x += s.vx * dt
				s.y += s.vy * dt
			end
		end
	end
end

-- How a live spark is drawn: stroke length, angle, transparency, stroke width, and how
-- white-hot it still is (1 at birth .. 0). It thins to a point instead of only fading, so
-- the last thing you see is a fine line and not a grey block.
function Sparks.look(s: Spark): (number, number, number, number, number)
	local speed = math.sqrt(s.vx * s.vx + s.vy * s.vy)
	local t = math.min(s.age / s.life, 1)
	local left = 1 - t * t
	local len = s.minLength + speed * s.stretch * (0.4 + 0.6 * left)
	local transparency = s.startTransparency + (1 - s.startTransparency) * t * t * t
	return len, math.atan2(s.vy, s.vx), transparency, s.width * (0.25 + 0.75 * left), math.max(0, 1 - 3.5 * t)
end

function Sparks.liveCount(pool: Pool): number
	local n = 0
	for _, s in pool.slots do
		if s.alive then
			n += 1
		end
	end
	return n
end

function Sparks.clear(pool: Pool)
	for _, s in pool.slots do
		s.alive = false
	end
end

return Sparks
