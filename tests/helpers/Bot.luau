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
-- holding a steady pace (it still holds on curves, to stick to them). Used to check that a section works at sensible speeds.
Bot.cruise = nil :: number?

-- When set, every jump is turned this much further than planned (called once a jump), like
-- a player who doesn't stop the spin at exactly the right moment.
Bot.slip = nil :: (() -> number)?

-- When set, added to when the bot lets go on a wall and for how long, in ticks.
Bot.late = nil :: (() -> number)?

-- When true, the bot looks ahead on the ground and eases off if riding on would hit
-- something, like a player waiting for spikes to go down.
Bot.reads = false

-- When set, called before every tick of a run: lets a live infinite course grow as it's ridden.
Bot.onTick = nil :: ((Types.BikeState) -> ())?

local function airInput(s: Types.BikeState, target: number): number
	local coast = s.angVel / Config.Physics.spinDamping
	return if s.airRotation + coast < target then HOLD else 0
end

local function hazardAhead(level: Track.CompiledLevel, s: Types.BikeState): boolean
	local def = level.def
	if BikeSim.isWaiting(s, def) then
		return true
	end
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

local function ropeAhead(level: Track.CompiledLevel, x: number): boolean
	for _, g in level.def.gadgets or {} do
		if g.kind == "rope" and g.x > x and g.x - x < 160 then
			return true
		end
	end
	return false
end

-- Plays a jump out to its landing with a fixed rotation target. True if it lands (on
-- the ground or a disc) and is still riding a moment later.
local function airProbe(level: Track.CompiledLevel, probe: Types.BikeState, target: number, from: number?): boolean
	local air = probe.airTicks
	while probe.status == "running" and not probe.grounded and probe.airTicks >= air and probe.tick < 60 * 180 do
		air = probe.airTicks
		BikeSim.step(probe, airInput(probe, target), level)
	end
	if probe.status == "crashed" or (from ~= nil and probe.circle == from) then
		return false
	end
	-- Ride on a little: holding on a disc, full throttle on the ground.
	for _ = 1, 40 do
		if probe.status ~= "running" or not probe.grounded then
			break
		end
		BikeSim.step(probe, HOLD, level)
	end
	return probe.status ~= "crashed"
end

-- Landed on a curve: true if holding carries the bike along to a clean exit (a poor
-- angle or a landing right by the end can still go wrong), and it isn't stuck on it.
local function staysOnCurve(level: Track.CompiledLevel, probe: Types.BikeState): boolean
	for _ = 1, 180 do
		if probe.curve == nil or probe.status ~= "running" then
			break
		end
		BikeSim.step(probe, HOLD, level)
	end
	if probe.curve ~= nil or probe.status ~= "running" then
		return false
	end
	-- And comes down somewhere it can ride on from.
	return probe.grounded or airProbe(level, BikeSim.clone(probe), 0) or airProbe(level, BikeSim.clone(probe), -0.8)
		or airProbe(level, BikeSim.clone(probe), 0.8) or airProbe(level, probe, TAU)
end

-- On a disc: hold to stick and drive round, let go to fly off. Picks how many ticks to
-- hold before letting go so the jump lands on the next disc or back on the ground.
local function planRelease(level: Track.CompiledLevel, s: Types.BikeState): number
	local from = s.circle
	for n = 0, 150, 2 do
		local base = BikeSim.clone(s)
		for _ = 1, n do
			BikeSim.step(base, HOLD, level)
		end
		if base.status ~= "running" or base.circle ~= from then
			break
		end
		-- Let go; if that doesn't take it off the rim yet, it's not a jump.
		local off = BikeSim.clone(base)
		BikeSim.step(off, 0, level)
		if off.status == "running" and not off.grounded then
			for offset = 0, 1.2, 0.3 do
				for _, sign in { 1, -1 } do
					if airProbe(level, BikeSim.clone(off), offset * sign, from) then
						return s.tick + n
					end
				end
			end
		end
	end
	return math.huge
end

-- In a cannon or on a rope: the middle of the longest stretch of moments to let go that
-- come down somewhere good, like a player who has seen where it leads.
local function planLetGo(level: Track.CompiledLevel, s: Types.BikeState): number
	local held = BikeSim.clone(s)
	local bestFrom, bestLen, from, len = 0, 0, 0, 0
	for n = 0, 240, 2 do
		local good = false
		local off = BikeSim.clone(held)
		BikeSim.step(off, 0, level)
		if off.status == "running" and off.gadget == nil then
			for _, target in { 0, 0.6, -0.6, math.huge, TAU, 5.5, 1.2 } do
				local probe = BikeSim.clone(off)
				if airProbe(level, probe, target) and probe.x > s.x and probe.gadget ~= s.gadget then
					good = true
					break
				end
			end
		end
		if good then
			if len == 0 then
				from = n
			end
			len += 2
			if len > bestLen then
				bestFrom, bestLen = from, len
			end
		else
			len = 0
		end
		BikeSim.step(held, HOLD, level)
		BikeSim.step(held, HOLD, level)
		if held.status ~= "running" or held.gadget ~= s.gadget or (bestLen > 0 and len == 0 and n > bestFrom + bestLen + 40) then
			break
		end
	end
	return if bestLen > 0 then s.tick + bestFrom + bestLen // 2 else s.tick + 60
end

-- On a curve where holding on runs into something (a dead end, a saw): how many ticks to
-- hold before letting go so the jump comes down somewhere rideable (the middle of the
-- moments that work, like a player aiming for it). Otherwise never lets go.
local function planCurveRelease(level: Track.CompiledLevel, s: Types.BikeState): number
	local held = BikeSim.clone(s)
	while held.curve == s.curve and held.status == "running" and held.tick < s.tick + 300 do
		BikeSim.step(held, HOLD, level)
	end
	if held.status ~= "crashed" then
		return math.huge
	end
	local works: { number } = {}
	for n = 0, held.tick - s.tick, 2 do
		local off = BikeSim.clone(s)
		for _ = 1, n do
			BikeSim.step(off, HOLD, level)
		end
		for _ = 1, 10 do
			if off.curve then
				BikeSim.step(off, 0, level)
			end
		end
		if off.status == "running" and not off.grounded and airProbe(level, off, 0, nil) then
			table.insert(works, s.tick + n)
		end
	end
	return works[#works // 2 + 1] or math.huge
end

-- On a wall where holding on runs into something sliding across it, and there's nowhere to
-- jump to: when to let go and for how long, so gravity holds the bike back until the way is
-- clear. Picks the shortest wait that works; nil if none does (or none is needed).
local function planCurveWait(level: Track.CompiledLevel, s: Types.BikeState): (number?, number)
	local function getsPast(from: number, len: number): boolean
		local probe = BikeSim.clone(s)
		while probe.curve == s.curve and probe.status == "running" and probe.tick < s.tick + 600 do
			local n = probe.tick - s.tick
			BikeSim.step(probe, if n >= from and n < from + len then 0 else HOLD, level)
		end
		return probe.status == "running" and probe.x > s.x
	end
	if getsPast(0, 0) then
		return nil, 0
	end
	for len = 4, 90, 4 do
		for from = 0, 150, 6 do
			-- A little early or late has to work too.
			if getsPast(from, len) and getsPast(from, len + 3) and getsPast(from + 3, len) then
				return s.tick + from, len
			end
		end
	end
	return nil, 0
end

local function inCoast(coasts: { Coast }, x: number): boolean
	for _, c in coasts do
		if x >= c.x0 and x <= c.x1 then
			return true
		end
	end
	return false
end

-- Is there something ahead that comes and goes, so waiting for it can help?
local function timedAhead(level: Track.CompiledLevel, x: number): boolean
	for _, o in level.def.obstacles or {} do
		local reach = if o.orbit then o.orbit.r elseif o.motion then math.abs(o.motion.dx) else nil
		if reach and reach < 100 and o.x > x - 10 and o.x - reach < x + 170 then
			return true
		end
	end
	return false
end

-- How long to ease off, in ticks, to get past whatever is in the way on the next stretch
-- of ground: 0 if riding on is fine (or no wait helps). Looks as far as the next jump, one
-- hazard at a time. The second result says not to phase: the way is clear without it, and
-- phase speed would only spoil the timing of what comes after.
local function planEase(level: Track.CompiledLevel, s: Types.BikeState, usePhase: boolean): (number, boolean)
	if not timedAhead(level, s.x) then
		return 0, false
	end
	local cruise = Bot.cruise
	local function ride(wait: number, phase: boolean, untilX: number): Types.BikeState
		local probe = BikeSim.clone(s)
		for i = 1, 300 do
			local hold = i > wait and (cruise == nil or probe.loop ~= nil or probe.speed < cruise)
			local input = if hold then HOLD else 0
			if phase and probe.meter >= 1 and probe.phaseTime <= 0 and hazardAhead(level, probe) then
				input += PHASE
			end
			BikeSim.step(probe, input, level)
			if probe.status ~= "running" or probe.x > untilX or (not probe.grounded and i > wait) or probe.curve then
				break
			end
		end
		return probe
	end
	local on = ride(0, false, s.x + 170)
	if on.status ~= "crashed" then
		return 0, s.meter >= 1 and on.grounded and not on.curve
	end
	local past = on.x + 20
	for wait = 6, 150, 6 do
		if ride(wait, false, past).status ~= "crashed" and ride(wait + 4, false, past).status ~= "crashed" then
			return wait, true
		end
	end
	return 0, false -- can't be waited out: phase, if there's one ready
end

function Bot.run(level: Track.CompiledLevel, maxFlips: number, usePhase: boolean, coasts: { Coast }): Result
	local s = BikeSim.newState(level)
	local inputs = {}
	local events: { Types.SimEvent } = {}
	local jumpTarget = 0
	local wasGrounded = true
	local onCircle: number? = nil
	local releaseAt = math.huge
	local onCurve: number? = nil
	local curveReleaseAt = math.huge
	local easeUntil, lookAt = 0, 0
	local savePhase = false
	local waitAt: number?, waitFor = nil, 0
	local heldBy: number? = nil
	local letGoAt = math.huge
	local airBefore = 0
	local leaping = false -- jumping clear of a curve as planned: no phasing on the way
	while s.status == "running" and s.tick < 60 * 180 do
		local onTick = Bot.onTick
		if onTick then
			onTick(s)
		end
		-- Off the ground, or off a trampoline: a new jump to plan.
		local jumped = not s.grounded and (wasGrounded or s.airTicks < airBefore)
		airBefore = s.airTicks
		if jumped then
			jumpTarget = 0
			local found = false
			-- A rope to catch: just keep holding.
			if ropeAhead(level, s.x) then
				local probe = BikeSim.clone(s)
				found = airProbe(level, probe, math.huge) and probe.gadget ~= nil
				if found then
					jumpTarget = math.huge
				end
			end
			for k = maxFlips, 0, -1 do
				if found then
					break
				end
				for offset = -1.2, 1.2, 0.1 do
					local probe = BikeSim.clone(s)
					local target = k * TAU + offset
					local air = probe.airTicks
					while probe.status == "running" and not probe.grounded and probe.airTicks >= air do
						air = probe.airTicks
						local pin = airInput(probe, target)
						if usePhase and not leaping and probe.meter >= 1 and probe.phaseTime <= 0 and hazardAhead(level, probe) then
							pin += PHASE
						end
						BikeSim.step(probe, pin, level)
					end
					local good = probe.status == "running" and probe.totalFlips == s.totalFlips + k
					if good and probe.curve then
						good = staysOnCurve(level, probe)
					end
					if good then
						jumpTarget = target
						found = true
						break
					end
				end
				if found then
					break
				end
			end
			-- Off a steep ramp onto a down slope, only part of a turn may line up.
			for target = 1.2, TAU - 1.2, 0.2 do
				if found then
					break
				end
				if airProbe(level, BikeSim.clone(s), target) then
					jumpTarget = target
					found = true
				end
			end
		end
		local slip = Bot.slip
		if jumped and slip then
			jumpTarget += slip()
		end
		wasGrounded = s.grounded
		if s.circle ~= onCircle then
			onCircle = s.circle
			releaseAt = if s.circle then planRelease(level, s) else math.huge
		end
		if s.gadget ~= heldBy then
			heldBy = s.gadget
			if s.gadget then
				local late = Bot.late
				letGoAt = planLetGo(level, s) + (if late then late() else 0)
			end
		end
		if s.curve ~= onCurve then
			onCurve = s.curve
			if s.curve then
				curveReleaseAt = planCurveRelease(level, s)
				leaping = curveReleaseAt < math.huge
				waitAt, waitFor = nil, 0
				if not leaping then
					waitAt, waitFor = planCurveWait(level, s)
					local late = Bot.late
					if waitAt and late then
						waitAt += late()
						waitFor += late()
					end
				end
			end
		end
		local cruise = Bot.cruise
		if Bot.reads and s.grounded and not (s.curve or s.circle or s.loop) and s.tick >= lookAt then
			lookAt = s.tick + 8
			local wait, save = planEase(level, s, usePhase)
			savePhase = save
			if wait > 0 then
				local late = Bot.late
				easeUntil = s.tick + wait + (if late then late() else 0)
				lookAt = easeUntil
			end
		end
		local throttle = s.tick >= easeUntil
			and not inCoast(coasts, s.x)
			and (cruise == nil or s.curve ~= nil or s.speed < cruise)
		local input = if s.gadget
			then (if s.tick < letGoAt then HOLD else 0)
			elseif s.circle
			then (if s.tick < releaseAt then HOLD else 0)
			elseif s.curve and s.tick >= curveReleaseAt then 0
			elseif s.curve and waitAt and s.tick >= waitAt and s.tick < waitAt + waitFor then 0
			elseif s.grounded then (if throttle then HOLD else 0)
			else airInput(s, jumpTarget)
		if leaping and s.grounded and not s.curve then
			leaping = false
		end
		if usePhase and not (savePhase and s.grounded) and not leaping and s.meter >= 1 and s.phaseTime <= 0 and hazardAhead(level, s) then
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
local solveOnce: (Track.CompiledLevel, number, number, boolean) -> Result

function Bot.solve(level: Track.CompiledLevel, maxFlips: number, attempts: number, usePhase: boolean?): Result
	local phase = usePhase ~= false
	-- Doing fewer flips changes when the bot gets to timed pieces further on (as it
	-- would for a player), so if the most flips can't be timed, try fewer.
	local best = solveOnce(level, maxFlips, attempts, phase)
	for flips = maxFlips - 1, 0, -1 do
		if best.state.status == "finished" then
			break
		end
		local r = solveOnce(level, flips, attempts, phase)
		if r.state.status == "finished" or r.state.x > best.state.x then
			best = r
		end
	end
	return best
end

function solveOnce(level: Track.CompiledLevel, maxFlips: number, attempts: number, phase: boolean): Result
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
