--!strict
-- Camera shake (cosmetic only, applied by the client camera).
-- "Trauma" style: events add trauma, which decays on its own. The shake you see is
-- trauma squared, so small bumps barely move the camera and only crashes really jolt
-- it. Offsets come from smooth layered sines, not random jumps, so it wobbles rather
-- than jitters. Pure maths so it can be tested headless.

export type State = {
	trauma: number, -- 0..1
	time: number,
}

local Shake = {}

local DECAY = 1.6 -- trauma lost per second
local MAX_OFFSET = 1.1 -- studs, at full trauma
local MAX_ROLL = 0.035 -- radians, at full trauma
local SPEED = 22 -- how fast the wobble moves

function Shake.new(): State
	return { trauma = 0, time = 0 }
end

-- Add a jolt. 0.1 is a nudge, 0.3 a hard landing, 0.6 a crash.
function Shake.add(s: State, amount: number)
	s.trauma = math.clamp(s.trauma + math.max(0, amount), 0, 1)
end

function Shake.reset(s: State)
	s.trauma = 0
end

local function wobble(t: number, seed: number): number
	-- Two incommensurate sines: smooth, never repeats quickly, stays within -1..1.
	return 0.6 * math.sin(t * 1.0 + seed) + 0.4 * math.sin(t * 2.31 + seed * 1.7)
end

-- Advance by dt and return the camera offset (x, y in studs) and roll (radians).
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
