--!strict
-- A test bot that plays a level through the real simulation. It throttles flat out,
-- phases when a hazard or a phase-jump mark is just ahead and the meter is full, picks the most flips it
-- can land on each jump (by simulating ahead on a copy), and if it still fails, it
-- searches for places to ease off the throttle (for timing moving pieces).

local BikeSim = require("../../src/shared/BikeSim")
local Config = require("../../src/shared/Config")
local InputCodec = require("../../src/shared/InputCodec")
local Track = require("../../src/shared/Track")
local Types = require("../../src/shared/Types")

local HOLD, PHASE = BikeSim.INPUT_HOLD, BikeSim.INPUT_PHASE
local TAU = 2 * math.pi

export type Coast = { x0: number, x1: number }
export type Result = {
	state: Types.BikeState,
	inputs: string,
	events: { Types.SimEvent },
	coasts: { Coast },
}

local Bot = {}

-- How far ahead of a hazard the bot presses phase. The fairness test raises this to
-- check that phasing early still gets you through.
Bot.lead = 24

local function airInput(s: Types.BikeState, target: number): number
	local coast = s.angVel / Config.Physics.spinDamping
	return if s.airRotation + coast < target then HOLD else 0
end

local function hazardAhead(level: Track.CompiledLevel, s: Types.BikeState): boolean
	local def = level.def
	for i, sp in def.spikes do
		local d = sp.x - s.x
		if d > -2 and d < Bot.lead and not table.find(s.passedSpikes, i) then
			return true
		end
	end
	local t = s.tick * Config.DT
	for j, o in def.obstacles or {} do
		local cx = Track.obstaclePose(o, t)
		local extent = math.max(o.hx, o.hy) * 1.42
		local d = cx - extent - s.x
		if d > -extent * 2 and d < Bot.lead and not table.find(s.passedSpikes, #def.spikes + j) then
			return true
		end
	end
	local base = #def.spikes + #(def.obstacles or {})
	for j, r in def.rotors or {} do
		if r.spiked then
			local cx = Track.motionOffset(r.motion, t) + r.x
			local d = cx - r.radius - s.x
			if d > -r.radius * 2 and d < Bot.lead and not table.find(s.passedSpikes, base + j) then
				return true
			end
		end
	end
	-- Phase-jump marks: phase on the run-up.
	for _, bx in def.boosts or {} do
		local d = s.x - bx
		if d > -4 and d < 12 then
			return true
		end
	end
	return false
end

local function inCoast(coasts: { Coast }, x: number): boolean
	for _, c in coasts do
		if x >= c.x0 and x <= c.x1 then
			return true
		end
	end
	return false
end

function Bot.run(level: Track.CompiledLevel, maxFlips: number, usePhase: boolean, coasts: { Coast }): Result
	local s = BikeSim.newState(level)
	local inputs = {}
	local events: { Types.SimEvent } = {}
	local jumpTarget = 0
	local wasGrounded = true
	while s.status == "running" and s.tick < 60 * 180 do
		if wasGrounded and not s.grounded then
			jumpTarget = 0
			local found = false
			for k = maxFlips, 0, -1 do
				for offset = -1.2, 1.2, 0.1 do
					local probe = BikeSim.clone(s)
					local target = k * TAU + offset
					while probe.status == "running" and not probe.grounded do
						local pin = airInput(probe, target)
						if usePhase and probe.meter >= 1 and probe.phaseTime <= 0 and hazardAhead(level, probe) then
							pin += PHASE
						end
						BikeSim.step(probe, pin, level)
					end
					if probe.status == "running" and probe.totalFlips == s.totalFlips + k then
						jumpTarget = target
						found = true
						break
					end
				end
				if found then
					break
				end
			end
		end
		wasGrounded = s.grounded
		local input = if s.grounded then (if inCoast(coasts, s.x) then 0 else HOLD) else airInput(s, jumpTarget)
		if usePhase and s.meter >= 1 and s.phaseTime <= 0 and hazardAhead(level, s) then
			input += PHASE
		end
		table.insert(inputs, InputCodec.encode(input))
		BikeSim.step(s, input, level, events)
	end
	return { state = s, inputs = table.concat(inputs), events = events, coasts = coasts }
end

-- Tries plain full throttle first, then greedily adds throttle-off windows before
-- wherever it fails, keeping any that get further. Deterministic (fixed seed).
function Bot.solve(level: Track.CompiledLevel, maxFlips: number, attempts: number, usePhase: boolean?): Result
	local phase = usePhase ~= false
	-- Tiny LCG so the search is deterministic without Roblox's Random.
	local seed = 1234
	local function nextNumber(lo: number, hi: number): number
		seed = (seed * 1103515245 + 12345) % 2147483648
		return lo + (hi - lo) * seed / 2147483648
	end
	local best = Bot.run(level, maxFlips, phase, {})
	local tries = 0
	while best.state.status ~= "finished" and tries < attempts do
		tries += 1
		local failX = best.state.x
		local coasts = table.clone(best.coasts)
		local x0 = failX - nextNumber(10, 260)
		table.insert(coasts, { x0 = x0, x1 = x0 + nextNumber(5, 90) })
		local r = Bot.run(level, maxFlips, phase, coasts)
		if r.state.status == "finished" or r.state.x > best.state.x + 1 then
			best = r
		end
	end
	return best
end

return Bot
