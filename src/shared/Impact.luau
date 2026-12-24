--!strict
-- How hard each moment of a run hits (cosmetic only; the simulation never sees it).
-- Every event becomes a "recipe" that the client's effects share, so the camera, the
-- sparks and the shock rings all agree on how big the moment was: a soft single flip is
-- a nudge, a perfect quad off a big drop shakes the screen.
-- Pure maths so it can be tested headless.

export type Recipe = {
	power: number, -- 0 (nothing to show) .. 1 (the biggest there is)
	shake: number, -- camera trauma (shared/Shake)
	kick: number, -- camera shove, studs/s, into the surface that was hit
	zoom: number, -- degrees the view snaps by: negative punches in, positive opens out
	flash: number, -- how much the whole picture brightens
	sparks: number,
	ring: number, -- radius the shock ring grows to, studs (0 = no ring)
	rings: number,
	dip: number, -- how hard the ride sinks onto its wheels, studs/s
}

local Impact = {}

-- Speed into the ground: below SOFT is just riding over a bump, SOFT + RANGE is a huge drop.
local SOFT = 24
local RANGE = 70
local MAX_FLIPS = 5 -- flips past this add nothing more

-- At least this long between two flashes, so the picture never strobes.
Impact.FLASH_GAP = 0.5
Impact.MAX_FLASH = 0.22

-- How a flash is drawn: brightness and contrast to add to the picture. Mostly contrast, so
-- the neon flares while the black background stays black.
function Impact.grade(flash: number): (number, number)
	return flash * 0.3, flash * 2
end

-- Contrast lifts whatever is already bright, so a white ride flared up on every good landing
-- and phase start. This is what to multiply a colour of `bright` (0..1) by during a flash
-- so it comes out no brighter than it already was. Paint below STEADY_FROM still flares, up
-- to there, so darker rides keep their pop.
Impact.STEADY_FROM = 0.7
function Impact.steady(bright: number, flash: number): number
	local lift, contrast = Impact.grade(flash)
	local most = math.max(Impact.STEADY_FROM, bright)
	if bright <= 0 or 0.5 + (bright - 0.5) * (1 + contrast) + lift <= most then
		return 1
	end
	return (0.5 + (most - lift - 0.5) / (1 + contrast)) / bright
end

-- How fast (vx, vy) runs into ground sloping at `angle`; 0 when moving away from it.
function Impact.closing(vx: number, vy: number, angle: number): number
	return math.max(0, vx * math.sin(angle) - vy * math.cos(angle))
end

-- Coming down from a jump. `closing` is the speed into the ground.
function Impact.landing(flips: number, perfect: boolean, closing: number): Recipe
	local hard = math.clamp((closing - SOFT) / RANGE, 0, 1)
	local power = 0.35 * hard
	if flips > 0 then
		power += 0.12 + 0.11 * math.min(flips, MAX_FLIPS)
		if perfect then
			power += 0.15
		end
	end
	power = math.min(power, 1)
	local r: Recipe = {
		power = power,
		shake = 0,
		kick = 0,
		zoom = 0,
		flash = 0,
		sparks = 0,
		ring = 0,
		rings = 0,
		dip = 5 * hard + 5 * power,
	}
	if power <= 0 then
		return r
	end
	r.shake = 0.12 + 0.5 * power
	r.kick = 45 * power
	r.zoom = -3.5 * power
	r.sparks = math.floor(4 + 26 * power)
	if flips > 0 then
		r.ring = 4 + 9 * power
		r.rings = if flips >= 3 then 2 else 1
		if perfect and flips >= 2 then
			r.flash = 0.04 + 0.08 * power
		end
	end
	return r
end

-- The biggest hit in the game. Faster crashes throw more.
function Impact.crash(speed: number): Recipe
	local fast = math.clamp(speed / 100, 0, 1)
	return {
		power = 1,
		shake = 0.85 + 0.15 * fast,
		kick = 30 + 30 * fast,
		zoom = -5,
		flash = Impact.MAX_FLASH,
		sparks = 26 + math.floor(16 * fast),
		ring = 16,
		rings = 2,
		dip = 0,
	}
end

-- Phase kicking in: the view opens out as the ride leaps forward.
function Impact.phase(): Recipe
	return {
		power = 0.7,
		shake = 0.35,
		kick = 35,
		zoom = 7,
		flash = 0.06,
		sparks = 22,
		ring = 9,
		rings = 1,
		dip = 0,
	}
end

return Impact
