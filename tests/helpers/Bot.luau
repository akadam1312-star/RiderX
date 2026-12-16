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

-- When set, the bot only throttles on the ground below this speed, like a player
-- holding a steady pace. Used to check that a section works at sensible speeds.
Bot.cruise = nil :: number?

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
		if d > -extent * 2 and d < Bot.lead and not table.find(s.passedSpikes, BikeSim.HAZARD_OBSTACLES + j) then
			return true
		end
	end
	local base = BikeSim.HAZARD_ROTORS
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
		local cruise = Bot.cruise
		local throttle = not inCoast(coasts, s.x) and (cruise == nil or s.speed < cruise)
		local input = if s.grounded then (if throttle then HOLD else 0) else airInput(s, jumpTarget)
		if usePhase and s.meter >= 1 and s.phaseTime <= 0 and hazardAhead(level, s) then
			input += PHASE
		end
		table.insert(inputs, InputCodec.encode(input))
		BikeSim.step(s, input, level, events)
	end
	return { state = s, inputs = table.concat(inputs), events = events, coasts = coasts }
end

-- Tries plain full throttle first, then greedily adds throttle-off windows before
-- wherever it fails, keeping any that get further; if that stalls, it tries longer
-- windows on a grid. Deterministic (fixed seed).
function Bot.solve(level: Track.CompiledLevel, maxFlips: number, attempts: number, usePhase: boolean?): Result
	local phase = usePhase ~= false
	-- Tiny LCG so the search is deterministic without Roblox's Random.
	local seed = 1234
	local function nextNumber(lo: number, hi: number): number
		seed = (seed * 1103515245 + 12345) % 2147483648
		return lo + (hi - lo) * seed / 2147483648
	end
	local best = Bot.run(level, maxFlips, phase, {})
	local function keep(r: Result): boolean
		if r.state.status == "finished" or r.state.x > best.state.x + 1 then
			best = r
			return true
		end
		return false
	end
	for _ = 1, 4 do
		local tries = 0
		while best.state.status ~= "finished" and tries < attempts do
			tries += 1
			local failX = best.state.x
			local coasts = table.clone(best.coasts)
			local x0 = failX - nextNumber(10, 260)
			table.insert(coasts, { x0 = x0, x1 = x0 + nextNumber(5, 90) })
			keep(Bot.run(level, maxFlips, phase, coasts))
		end
		if best.state.status == "finished" or attempts == 0 then
			break
		end
		-- Still stuck: try longer, evenly spread throttle-off windows, like a player
		-- easing right off on a run-out to time something (turning triangles).
		local failX = best.state.x
		local base = best.coasts
		local moved = false
		for d = 20, 300, 40 do
			for len = 40, 200, 40 do
				local coasts = table.clone(base)
				table.insert(coasts, { x0 = failX - d - len, x1 = failX - d })
				if keep(Bot.run(level, maxFlips, phase, coasts)) then
					moved = true
					break
				end
			end
			if moved then
				break
			end
		end
		if not moved then
			break
		end
	end
	return best
end

return Bot
