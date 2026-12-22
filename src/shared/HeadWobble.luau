--!strict
-- A springy head for riders and drivers (cosmetic only, drawn by the client).
-- The head hangs off the neck on a damped spring. Each frame the ride's change in
-- velocity and spin kicks it the other way, so it lags when you speed up, bobs down
-- on a landing and swings round when a flip starts or stops, then settles.
-- Pure maths so it can be tested headless; BikeView applies the result.

export type State = {
	ox: number, -- head offset from rest, body space (studs)
	oy: number,
	vx: number,
	vy: number,
	tilt: number, -- head tilt about the neck (radians, + leans back)
	tiltVel: number,
	lastVx: number, -- the ride's last world velocity and spin
	lastVy: number,
	lastSpin: number,
	primed: boolean,
}

local HeadWobble = {}

local STIFFNESS = 170 -- spring pull back to rest
local DAMPING = 9 -- low enough to bounce a couple of times
local TILT_STIFFNESS = 140
local TILT_DAMPING = 8
local KICK = 0.06 -- head velocity per unit of ride velocity change
local NOD = 0.02 -- tilt speed per unit of forward velocity change
local SPIN_KICK = 0.05 -- tilt speed per unit of spin change
local MAX_KICK = 3 -- studs/s, so a huge landing doesn't fling the head off
local MAX_OFFSET = 0.22
local MAX_TILT = 0.45
local MAX_STEP = 1 / 60
local WINDOW_GAIN = 1.8
local WINDOW_NOD = 2.5 -- extra tilt per stud of bounce
local WINDOW_TILT = 0.7

function HeadWobble.new(): State
	return { ox = 0, oy = 0, vx = 0, vy = 0, tilt = 0, tiltVel = 0, lastVx = 0, lastVy = 0, lastSpin = 0, primed = false }
end

-- Forget motion (respawn, teleports) so the head doesn't jump.
function HeadWobble.reset(s: State)
	s.ox, s.oy, s.vx, s.vy, s.tilt, s.tiltVel = 0, 0, 0, 0, 0, 0
	s.primed = false
end

-- Advance one frame. `velX/velY` is the ride's world velocity, `spin` its angular
-- velocity (rad/s) and `angle` its current angle.
function HeadWobble.step(s: State, velX: number, velY: number, spin: number, angle: number, dt: number)
	if dt <= 0 then
		return
	end
	if not s.primed then
		s.lastVx, s.lastVy, s.lastSpin = velX, velY, spin
		s.primed = true
		return
	end
	-- The change in world velocity, turned into body space.
	local dvx, dvy = velX - s.lastVx, velY - s.lastVy
	local dspin = spin - s.lastSpin
	s.lastVx, s.lastVy, s.lastSpin = velX, velY, spin
	local c, sn = math.cos(angle), math.sin(angle)
	local bx, by = dvx * c + dvy * sn, -dvx * sn + dvy * c

	-- The head lags behind: kick it opposite to the ride's change.
	local kx, ky = -bx * KICK, -by * KICK
	local k = math.sqrt(kx * kx + ky * ky)
	if k > MAX_KICK then
		kx, ky = kx / k * MAX_KICK, ky / k * MAX_KICK
	end
	s.vx += kx
	s.vy += ky
	s.tiltVel += math.clamp(bx * NOD - dspin * SPIN_KICK, -MAX_KICK * 2, MAX_KICK * 2)

	-- Damped springs back to rest, in small steps so long frames stay stable.
	local left = math.min(dt, 0.1)
	while left > 0 do
		local h = math.min(left, MAX_STEP)
		left -= h
		s.vx += (-STIFFNESS * s.ox - DAMPING * s.vx) * h
		s.vy += (-STIFFNESS * s.oy - DAMPING * s.vy) * h
		s.tiltVel += (-TILT_STIFFNESS * s.tilt - TILT_DAMPING * s.tiltVel) * h
		s.ox += s.vx * h
		s.oy += s.vy * h
		s.tilt += s.tiltVel * h
	end
	local o = math.sqrt(s.ox * s.ox + s.oy * s.oy)
	if o > MAX_OFFSET then
		s.ox, s.oy = s.ox / o * MAX_OFFSET, s.oy / o * MAX_OFFSET
	end
	s.tilt = math.clamp(s.tilt, -MAX_TILT, MAX_TILT)
end

-- The same wobble for a driver behind a window, where there is little room to move. The
-- lag is bigger, bumps turn into nods, and the head stops at the edges of the window.
-- Returns the offset and tilt to draw.
function HeadWobble.inWindow(s: State, room: { back: number, front: number, up: number, down: number }): (number, number, number)
	local ox = math.clamp(s.ox * WINDOW_GAIN, -room.back, room.front)
	local oy = math.clamp(s.oy, -room.down, room.up)
	local tilt = math.clamp(s.tilt * WINDOW_GAIN + s.oy * WINDOW_NOD, -WINDOW_TILT, WINDOW_TILT)
	return ox, oy, tilt
end

-- Rock the head gently in place, `t` seconds in (shop previews). `amount` is 0..1.
function HeadWobble.rock(s: State, t: number, amount: number)
	s.ox = 0.09 * math.sin(t * 5) * amount
	s.oy = 0.04 * math.sin(t * 10) * amount
	s.tilt = 0.24 * math.sin(t * 5 - 0.7) * -amount
end

return HeadWobble
