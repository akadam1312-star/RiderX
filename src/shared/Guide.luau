--!strict
-- Shows a player who keeps crashing at the same spot how to get past it: a rider plays that
-- piece of the level, in slow motion, with what to press. The rides are recorded inputs
-- (shared/GuideRides, made by `node tools/luau.mjs guides`) played through the real
-- simulation, so they do exactly what a player can do. Pure; client/GuideView draws it.
--
-- A ride that no longer fits its level (the level was changed) is never shown.

local BikeSim = require("./BikeSim")
local Config = require("./Config")
local GuideRides = require("./GuideRides")
local InputCodec = require("./InputCodec")
local Track = require("./Track")
local Types = require("./Types")

local Guide = {}

Guide.AFTER = 3 -- crashes at one spot before it's shown, and again after as many more
Guide.SPOT = 80 -- studs: crashes this close together are the same spot
Guide.RATE = 0.65 -- how fast it plays

local KEEP = 20 -- ticks between the states it can start from
local BEFORE = 50 -- ticks it shows before the jump, or whatever it is, begins
local LONGEST_JUMP = 170 -- ticks: with more air than this it starts in the air
local AFTER_SPOT = 25 -- ticks it goes on past the spot, at least...
local SETTLED = 25 -- ...and until it has been on the ground this long...
local LAST = 170 -- ...but no longer than this
local SHORTEST = 9 -- ticks: presses and gaps shorter than this aren't worth showing
local PHASE_SHOWN = 32 -- ticks

----------------------------------------------------------------------
-- Which spot

export type Crashes = { levelId: string, spots: { { x: number, n: number } } }

function Guide.newCrashes(): Crashes
	return { levelId = "", spots = {} }
end

-- You crashed at `x`. Returns how often that has happened around there, on this visit to the
-- level.
function Guide.crashed(c: Crashes, levelId: string, x: number): number
	if c.levelId ~= levelId then
		c.levelId = levelId
		c.spots = {}
	end
	for _, spot in c.spots do
		if math.abs(spot.x - x) <= Guide.SPOT then
			spot.n += 1
			spot.x += (x - spot.x) / spot.n
			return spot.n
		end
	end
	table.insert(c.spots, { x = x, n = 1 })
	return 1
end

function Guide.forget(c: Crashes)
	c.levelId = ""
	c.spots = {}
end

function Guide.isDue(crashes: number): boolean
	return crashes > 0 and crashes % Guide.AFTER == 0
end

----------------------------------------------------------------------
-- The recorded rides: "1x90 0x12" is 90 ticks of input 1, then 12 of input 0.

function Guide.pack(inputs: string): string
	local out: { string } = {}
	local i = 1
	while i <= #inputs do
		local digit = string.sub(inputs, i, i)
		local j = i
		while string.sub(inputs, j + 1, j + 1) == digit do
			j += 1
		end
		table.insert(out, `{digit}x{j - i + 1}`)
		i = j + 1
	end
	return table.concat(out, " ")
end

function Guide.unpack(packed: string): string
	local out: { string } = {}
	for digit, count in string.gmatch(packed, "(%d)x(%d+)") do
		table.insert(out, string.rep(digit, tonumber(count) or 0))
	end
	return table.concat(out)
end

----------------------------------------------------------------------
-- The clip

export type Press = "hold" | "letgo" | "phase"

export type Clip = {
	level: Track.CompiledLevel,
	inputs: string,
	spotX: number,
	stage: "looking" | "ready" | "over" | "none",
	state: Types.BikeState,
	kept: { Types.BikeState }, -- while looking
	takeoff: number?, -- tick it last left the ground
	-- While playing:
	last: { x: number, y: number, angle: number }, -- where it was a tick ago
	accumulator: number,
	spotTick: number, -- when it gets to the spot
	grounded: number, -- ticks on the ground since then
	presses: { Press }, -- by tick
}

-- What to press, by tick. The bot taps to trim a spin; those taps are left out.
local function pressesOf(inputs: string): { Press }
	local n = #inputs
	local runs: { { from: number, to: number, hold: boolean } } = {}
	for i = 1, n do
		local hold = InputCodec.at(inputs, i) % 2 == 1
		local run = runs[#runs]
		if run and run.hold == hold then
			run.to = i
		else
			table.insert(runs, { from = i, to = i, hold = hold })
		end
	end
	local out: { Press } = table.create(n, "hold" :: Press)
	local shown = true
	for _, run in runs do
		if run.to - run.from + 1 >= SHORTEST then
			shown = run.hold
		end
		for i = run.from, run.to do
			out[i] = if shown then "hold" else "letgo"
		end
	end
	for i = 1, n do
		if InputCodec.at(inputs, i) >= BikeSim.INPUT_PHASE then
			for j = i, math.min(n, i + PHASE_SHOWN) do
				out[j] = "phase"
			end
		end
	end
	return out
end

-- A clip of how to get past `spotX`, or nil if there is no ride for this level. Call `look`
-- until it is ready.
function Guide.clip(level: Track.CompiledLevel, spotX: number, packed: string?): Clip?
	local ride = packed or GuideRides[level.def.id]
	if not ride then
		return nil
	end
	local inputs = Guide.unpack(ride)
	local state = BikeSim.newState(level)
	return {
		level = level,
		inputs = inputs,
		spotX = spotX,
		stage = "looking",
		state = state,
		kept = { BikeSim.clone(state) },
		takeoff = nil,
		last = { x = state.x, y = state.y, angle = state.angle },
		accumulator = 0,
		spotTick = 0,
		grounded = 0,
		presses = pressesOf(inputs),
	}
end

local function inputAt(c: Clip, tick: number): number
	return if tick <= #c.inputs then InputCodec.at(c.inputs, tick) else 0
end

-- Ride on towards the spot, at most `ticks` ticks (so it can be spread over frames).
function Guide.look(c: Clip, ticks: number)
	if c.stage ~= "looking" then
		return
	end
	local s = c.state
	for _ = 1, ticks do
		if s.x >= c.spotX then
			break
		end
		if s.status ~= "running" or s.tick >= #c.inputs then
			c.stage = "none" -- it doesn't get there: made for another version of the level
			c.kept = {}
			return
		end
		local wasGrounded = s.grounded
		BikeSim.step(s, inputAt(c, s.tick + 1), c.level)
		if wasGrounded and not s.grounded then
			c.takeoff = s.tick
		end
		if s.tick % KEEP == 0 then
			table.insert(c.kept, BikeSim.clone(s))
		end
	end
	if s.x < c.spotX then
		return
	end
	-- From before the jump that gets it there, or that it has just landed.
	c.spotTick = s.tick
	local from = s.tick - 2 * BEFORE
	local takeoff = c.takeoff
	if takeoff and s.tick - takeoff < LONGEST_JUMP then
		from = math.min(from, takeoff - BEFORE)
	end
	-- On the ground, unless that's far back.
	local start = c.kept[1]
	for _, k in c.kept do
		if k.tick <= from and (k.grounded or from - start.tick > LONGEST_JUMP) then
			start = k
		end
	end
	c.kept = {}
	c.state = start
	c.last = { x = start.x, y = start.y, angle = start.angle }
	c.stage = "ready"
end

-- Play `dt` seconds of it, slowed down.
function Guide.play(c: Clip, dt: number)
	if c.stage ~= "ready" then
		return
	end
	c.accumulator = math.min(c.accumulator + dt * Guide.RATE, 0.25)
	while c.accumulator >= Config.DT and c.stage == "ready" do
		c.accumulator -= Config.DT
		local s = c.state
		c.last = { x = s.x, y = s.y, angle = s.angle }
		BikeSim.step(s, inputAt(c, s.tick + 1), c.level)
		local since = s.tick - c.spotTick
		if since > 0 then
			-- On a loop, a curve or a disc it isn't past it yet.
			local plain = s.grounded and s.x > c.spotX and not (s.loop or s.curve or s.circle)
			c.grounded = if plain then c.grounded + 1 else 0
		end
		if s.status ~= "running" or (since >= LAST and s.x > c.spotX) or (since >= AFTER_SPOT and c.grounded >= SETTLED) then
			c.stage = "over"
		end
	end
end

-- Where to draw it, smooth at any frame rate, and the moment it shows (for moving pieces).
function Guide.pose(c: Clip): (number, number, number, number)
	local s, last = c.state, c.last
	local t = if c.stage == "ready" then c.accumulator / Config.DT else 1
	local angle = last.angle + BikeSim.wrapAngle(s.angle - last.angle) * t
	return last.x + (s.x - last.x) * t, last.y + (s.y - last.y) * t, angle, Guide.tick(c) * Config.DT
end

-- Where it is in `presses`, smooth like the pose.
function Guide.tick(c: Clip): number
	return c.state.tick - 1 + (if c.stage == "ready" then c.accumulator / Config.DT else 1)
end

function Guide.press(c: Clip): Press
	return c.presses[math.clamp(c.state.tick + 1, 1, #c.presses)] or "hold"
end

return Guide
