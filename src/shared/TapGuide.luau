--!strict
-- Decides what the tutorial's hand shows on a phone and when, and slows the ride down in
-- the first jump and eases it to the stop at the first spikes, until you have done each once. Pure; client/TapView draws it. It goes by the level's
-- cues (where to phase) and poses (the first jump), so other levels have none of this.

local BikeSim = require("./BikeSim")
local Config = require("./Config")
local Types = require("./Types")

-- `spot` is where to press: anywhere on the screen, or the PHASE button. `down` is 0..1. `ready` is
-- the hand waiting over the button, not tapping yet; `t` is seconds since it came or began to tap.
export type Spot = "hold" | "phase"
export type Show = { spot: Spot, down: number, ready: boolean, t: number }

export type Guide = {
	t: number, -- seconds the hand has been up
	spot: Spot?,
	ready: boolean,
	idle: number, -- seconds without holding
	cue: number, -- the last cue that was phased at
	learned: boolean, -- has phased at a cue, so no more slowing down there
	flipped: boolean, -- the same for the first jump
	rate: number, -- how fast the ride runs, 1 = normal
	lost: number, -- seconds this run is behind the clock from slowing down
}

local TapGuide = {}

local SLOW, SLOW_JUMP = 0.3, 0.4
-- The server ends a run that is Config.Net.maxLagSeconds behind; leave it plenty of room.
TapGuide.MAX_LOST = 0.64 * Config.Net.maxLagSeconds
-- While the ride stands still anyway (waiting at a cue, or lying there after a crash) it makes
-- up for the time lost, so there's slow motion again for the next try.
local CATCH_UP = 1.8
local BRAKE = 45 -- studs before the end of a cue, where the ride stops, that it slows down
local EASE = 9 -- how quickly the ride slows and speeds up again
local IDLE = 0.5 -- seconds without holding before the hand asks for it
local WAIT = 75 -- studs before a cue that the hand comes to wait over the button
local LEAD = 45 -- studs before the first drawn bike that the hand presses along
local ONE_FLIP = 6.05 -- let go once the spin will carry the bike this far round
local REACT = 0.06 -- game seconds a thumb is behind the hand it follows

function TapGuide.new(): Guide
	return { t = 0, spot = nil, ready = false, idle = IDLE, cue = 0, learned = false, flipped = false, rate = 1, lost = 0 }
end

-- A new run; what was learned stays.
function TapGuide.restart(g: Guide)
	g.t, g.spot, g.idle, g.cue, g.rate, g.lost = 0, nil, IDLE, 0, 1, 0
end

-- Coming down and going up again, as a share of a loop.
local function press(u: number, from: number, to: number): number
	local d = math.min((u - from) / 0.12, (to - u) / 0.12)
	d = math.clamp(d, 0, 1)
	return d * d * (3 - 2 * d)
end

TapGuide.TAP, TapGuide.HOLD = 0.6, 1.9 -- seconds a loop takes

function TapGuide.step(g: Guide, def: Types.LevelDef, s: Types.BikeState, holding: boolean, dt: number): Show?
	local spot: Spot? = nil
	local ready = false
	local pace = 1
	local live: number? = nil
	g.idle = if holding then 0 else g.idle + dt
	if def.cues and s.status == "running" then
		for i, c in def.cues do
			if s.x > c.x0 - WAIT and s.x <= c.x1 and g.cue < i then
				if s.x < c.x0 - 10 then
					spot = "phase" :: Spot
					ready = true
				elseif s.phaseTime > 0 then
					g.cue = i
					g.learned = true
				elseif s.meter >= 1 and s.down == 0 then
					spot = "phase" :: Spot
					pace = if g.learned or s.x < c.x1 - BRAKE then 1 else SLOW
				end
			end
		end
		local poses = def.poses
		if spot == nil and s.down == 0 and poses and #poses > 0 and s.x > poses[1].x - LEAD and s.x < poses[#poses].x then
			-- The first jump, live: press, and let go when it's time to.
			local letGo = poses[#poses].x
			for _, p in poses do
				if not p.hold then
					letGo = p.x
					break
				end
			end
			spot = "hold" :: Spot
			live = if s.x < letGo and (s.grounded or s.airRotation + s.angVel * (1 / 7 + REACT) < ONE_FLIP) then 1 else 0
			if s.totalFlips > 0 and s.grounded then
				g.flipped = true
			elseif not s.grounded and not g.flipped then
				pace = SLOW_JUMP
			end
		elseif spot == nil and s.down == 0 and s.grounded and g.idle >= IDLE then
			spot = "hold" :: Spot
		end
	end
	local still = s.down > 0 or BikeSim.isWaiting(s, def)
	local want = if still then (if g.lost > 0 then CATCH_UP else 1) elseif g.lost < TapGuide.MAX_LOST then pace else 1
	g.rate += (want - g.rate) * (1 - math.exp(-EASE * dt))
	g.lost = math.max(0, g.lost + (1 - g.rate) * dt)
	if spot ~= g.spot or ready ~= g.ready then
		g.spot, g.ready = spot, ready
		g.t = 0
	else
		g.t += dt
	end
	if spot == nil then
		return nil
	end
	local down = live
	if down == nil then
		down = if ready
			then 0
			elseif spot == "phase"
			then press(g.t / TapGuide.TAP % 1, 0.2, 0.75)
			else press(g.t / TapGuide.HOLD % 1, 0.08, 0.86)
	end
	return { spot = spot :: Spot, down = down :: number, ready = ready, t = g.t }
end

return TapGuide
