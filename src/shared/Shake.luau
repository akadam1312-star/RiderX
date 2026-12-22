--!strict
-- Camera shake (cosmetic only, applied by the client camera).
-- "Trauma" style: events add trauma, which decays on its own. The shake you see is
-- trauma squared, so small bumps barely move the camera and only crashes really jolt
-- it. Offsets come from smooth layered sines, not random jumps, so it wobbles rather
-- than jitters.
-- A kick is separate: one shove in a known direction on a spring, so a landing drives the
-- view down and it bounces back. Pure maths so it can be tested headless.

export type State = {
	trauma: number, -- 0..1
	time: number,
	kickX: number, -- where the spring is now, studs
	kickY: number,
	kickVx: number,
	kickVy: number,
}

local Shake = {}

local DECAY = 1.6 -- trauma lost per second
local MAX_OFFSET = 1.8 -- studs, at full trauma
local MAX_ROLL = 0.035 -- radians, at full trauma
local SPEED = 26 -- how fast the wobble moves
local KICK_STIFF = 260 -- spring back to centre: about a quarter second there and back
local KICK_DAMP = 18
local KICK_MAX = 2.2 -- studs
local KICK_STEP = 1 / 120 -- the spring moves in steps this small, so a slow frame can't blow it up

function Shake.new(): State
	return { trauma = 0, time = 0, kickX = 0, kickY = 0, kickVx = 0, kickVy = 0 }
end

-- Add a jolt. 0.1 is a nudge, 0.3 a hard landing, 0.6 a crash.
function Shake.add(s: State, amount: number)
	s.trauma = math.clamp(s.trauma + math.max(0, amount), 0, 1)
end

-- Shove the view with this much speed (studs/s).
function Shake.kick(s: State, vx: number, vy: number)
	s.kickVx += vx
	s.kickVy += vy
end

function Shake.reset(s: State)
	s.trauma = 0
	s.kickX, s.kickY, s.kickVx, s.kickVy = 0, 0, 0, 0
end

local function wobble(t: number, seed: number): number
	-- Two incommensurate sines: smooth, never repeats quickly, stays within -1..1.
	return 0.6 * math.sin(t * 1.0 + seed) + 0.4 * math.sin(t * 2.31 + seed * 1.7)
end

-- The kick's offset (x, y in studs) after dt.
function Shake.stepKick(s: State, dt: number): (number, number)
	local left = math.clamp(dt, 0, 0.1)
	while left > 0 do
		local h = math.min(left, KICK_STEP)
		left -= h
		s.kickVx += (-KICK_STIFF * s.kickX - KICK_DAMP * s.kickVx) * h
		s.kickVy += (-KICK_STIFF * s.kickY - KICK_DAMP * s.kickVy) * h
		s.kickX = math.clamp(s.kickX + s.kickVx * h, -KICK_MAX, KICK_MAX)
		s.kickY = math.clamp(s.kickY + s.kickVy * h, -KICK_MAX, KICK_MAX)
	end
	return s.kickX, s.kickY
end

-- Advance the wobble by dt and return the camera offset (x, y in studs) and roll (radians).
function Shake.step(s: State, dt: number): (number, number, number)
	s.time += dt * SPEED
	s.trauma = math.max(0, s.trauma - DECAY * math.max(0, dt))
	local k = s.trauma * s.trauma
	if k <= 0 then
		return 0, 0, 0
	end
	local t = s.time
	return k * MAX_OFFSET * wobble(t, 0), k * MAX_OFFSET * wobble(t, 11.3), k * MAX_ROLL * wobble(t, 27.9)
end

return Shake
