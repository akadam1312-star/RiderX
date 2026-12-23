--!strict
-- Shock rings: a fixed pool of circles that burst open, thin out and fade (cosmetic
-- only). They open fast and slow down, which is what makes a hit feel like a hit.
-- Pure maths so it can be tested headless; client/Fx draws them as neon strokes.

export type Ring = {
	alive: boolean,
	x: number,
	y: number,
	vx: number, -- drift: the ride is fast, so a ring is carried along with it
	vy: number,
	angle: number, -- which way "up" leans: 0 = level ground
	arc: number, -- radians drawn, centred on up (2 pi = a full circle)
	lean: number?, -- full circles only: the direction it is heaviest in (radians)
	squash: number, -- height over width; under 1 hugs the ground
	from: number,
	to: number,
	width: number,
	age: number, -- negative while it waits its turn
	life: number,
	tint: string,
	transparency: number, -- at birth; fades to 1
}

export type Pool = { slots: { Ring } }

export type Options = {
	to: number,
	tint: string,
	from: number?,
	angle: number?,
	arc: number?,
	lean: number?,
	squash: number?,
	width: number?,
	life: number?,
	delay: number?,
	vx: number?,
	vy: number?,
	transparency: number?,
}

local Rings = {}

local DRAG = 2.5 -- how fast the drift dies, per second

function Rings.new(size: number): Pool
	local slots: { Ring } = {}
	for i = 1, size do
		slots[i] = {
			alive = false,
			x = 0,
			y = 0,
			vx = 0,
			vy = 0,
			angle = 0,
			arc = 2 * math.pi,
			squash = 1,
			from = 0,
			to = 1,
			width = 0.3,
			age = 0,
			life = 1,
			tint = "white",
			transparency = 0,
		}
	end
	return { slots = slots }
end

-- A free slot, or the one nearest its end.
local function claim(pool: Pool): Ring
	local best = pool.slots[1]
	local most = -math.huge
	for _, r in pool.slots do
		if not r.alive then
			return r
		end
		local done = r.age / r.life
		if done > most then
			best, most = r, done
		end
	end
	return best
end

function Rings.burst(pool: Pool, x: number, y: number, o: Options)
	local r = claim(pool)
	r.alive = true
	r.x, r.y = x, y
	r.vx, r.vy = o.vx or 0, o.vy or 0
	r.angle = o.angle or 0
	r.arc = o.arc or 2 * math.pi
	r.lean = o.lean
	r.squash = o.squash or 1
	r.from = o.from or 0.8
	r.to = o.to
	r.width = o.width or 0.35
	r.age = -(o.delay or 0)
	r.life = o.life or 0.4
	r.tint = o.tint
	r.transparency = o.transparency or 0.2
end

function Rings.step(pool: Pool, dt: number)
	local keep = math.exp(-DRAG * math.max(0, dt))
	for _, r in pool.slots do
		if r.alive then
			r.age += math.max(0, dt)
			r.x += r.vx * math.max(0, dt)
			r.y += r.vy * math.max(0, dt)
			r.vx *= keep
			r.vy *= keep
			if r.age >= r.life then
				r.alive = false
			end
		end
	end
end

-- Radius, stroke width and transparency now.
function Rings.look(r: Ring): (number, number, number)
	if r.age < 0 then
		return r.from, r.width, 1
	end
	local t = math.clamp(r.age / r.life, 0, 1)
	local open = 1 - (1 - t) ^ 3
	return r.from + (r.to - r.from) * open, r.width * (1 - 0.8 * t), r.transparency + (1 - r.transparency) * t * t
end

-- Stroke `i` of `n` round the ring at `radius`: its middle, length and angle.
function Rings.stroke(r: Ring, radius: number, i: number, n: number): (number, number, number, number)
	local a0 = math.pi / 2 + r.arc * ((i - 1) / n - 0.5)
	local a1 = a0 + r.arc / n
	local x0, y0 = math.cos(a0) * radius, math.sin(a0) * radius * r.squash
	local x1, y1 = math.cos(a1) * radius, math.sin(a1) * radius * r.squash
	local c, s = math.cos(r.angle), math.sin(r.angle)
	local mx, my = (x0 + x1) / 2, (y0 + y1) / 2
	local dx, dy = x1 - x0, y1 - y0
	return r.x + mx * c - my * s, r.y + mx * s + my * c, math.sqrt(dx * dx + dy * dy), math.atan2(dy, dx) + r.angle
end

-- How much of its full width stroke `i` of `n` has. A dome melts into the ground at both
-- ends. A full circle is even all round, or a crescent when it leans one way: that reads as
-- a wave thrown in a direction, where an even circle reads as a target.
function Rings.taper(r: Ring, i: number, n: number): number
	if r.arc < 2 * math.pi - 1e-3 then
		return 0.12 + 0.88 * math.sin(math.pi * (i - 0.5) / n) ^ 0.8
	end
	local lean = r.lean
	if not lean then
		return 1
	end
	local a = math.pi / 2 + r.arc * ((i - 0.5) / n - 0.5) + r.angle
	return 0.1 + 0.9 * (0.5 + 0.5 * math.cos(a - lean)) ^ 1.5
end

function Rings.clear(pool: Pool)
	for _, r in pool.slots do
		r.alive = false
	end
end

return Rings
