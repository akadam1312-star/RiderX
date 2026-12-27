--!strict
-- Headless tests for the shared simulation. Run with `cd tools && npm test`.

local BikeSim = require("../src/shared/BikeSim")
local Config = require("../src/shared/Config")
local Ghost = require("../src/shared/Ghost")
local InputCodec = require("../src/shared/InputCodec")
local LevelRegistry = require("../src/shared/LevelRegistry")
local Track = require("../src/shared/Track")
local Types = require("../src/shared/Types")

-- The tutorial's track as an ordinary level, where a crash ends the run (tests/Tutorial.spec
-- has its checkpoints).
local plain = table.clone((LevelRegistry.get("tutorial") :: Track.CompiledLevel).def)
plain.checkpoints, plain.cues = nil, nil
local level = Track.compile(plain)
local HOLD, PHASE = BikeSim.INPUT_HOLD, BikeSim.INPUT_PHASE
local TAU = 2 * math.pi

local function check(cond: boolean, msg: string)
	if not cond then
		error(msg, 2)
	end
end

local function test(name: string, fn: () -> ())
	local ok, err = pcall(fn)
	if not ok then
		error(`{name}: {err}`, 0)
	end
	print(`  ok  {name}`)
end

-- Air policy: spin until `target` rotation will be reached after letting go.
local function airInput(s: Types.BikeState, target: number): number
	local coast = s.angVel / Config.Physics.spinDamping
	return if s.airRotation + coast < target then HOLD else 0
end

local function spikeAhead(s: Types.BikeState): boolean
	for i, sp in level.def.spikes do
		local d = sp.x - s.x
		if d > 0 and d < 22 and not table.find(s.passedSpikes, i) then
			return true
		end
	end
	return false
end

-- A simple bot: full throttle, phase before spikes, and for each jump pick the
-- most flips it can land cleanly (found by simulating ahead on a copy).
local function runBot(maxFlipsPerJump: number, usePhase: boolean): (Types.BikeState, string, { Types.SimEvent })
	local s = BikeSim.newState(level)
	local inputs = {}
	local events: { Types.SimEvent } = {}
	local jumpTarget = 0
	local wasGrounded = true
	while s.status == "running" and s.tick < 60 * 120 do
		if wasGrounded and not s.grounded then
			jumpTarget = 0
			local found = false
			for k = maxFlipsPerJump, 0, -1 do
				for offset = -1.2, 1.2, 0.1 do
					local probe = BikeSim.clone(s)
					local target = k * TAU + offset
					while probe.status == "running" and not probe.grounded do
						BikeSim.step(probe, airInput(probe, target), level)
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
		local input = if s.grounded then HOLD else airInput(s, jumpTarget)
		if usePhase and s.meter >= 1 and s.phaseTime <= 0 and spikeAhead(s) then
			input += PHASE
		end
		table.insert(inputs, InputCodec.encode(input))
		BikeSim.step(s, input, level, events)
	end
	return s, table.concat(inputs), events
end

local function replay(inputs: string): Types.BikeState
	local s = BikeSim.newState(level)
	for i = 1, #inputs do
		BikeSim.step(s, InputCodec.at(inputs, i), level)
	end
	return s
end

print("BikeSim")

test("starts at rest on the ground", function()
	local s = BikeSim.newState(level)
	check(s.grounded and s.speed == 0 and s.meter == 0, "bad initial state")
end)

test("holding accelerates on the ground", function()
	local s = BikeSim.newState(level)
	for _ = 1, 30 do
		BikeSim.step(s, HOLD, level)
	end
	check(s.speed > 20 and s.x > level.def.startX, `speed {s.speed}`)
end)

test("phase needs a full meter", function()
	local s = BikeSim.newState(level)
	BikeSim.step(s, PHASE, level)
	check(s.phaseTime == 0, "phased with empty meter")
end)

test("meter fills with distance", function()
	local s = BikeSim.newState(level)
	for _ = 1, 60 do
		BikeSim.step(s, HOLD, level)
	end
	local expected = (s.maxX - level.def.startX) / Config.Phase.fillDistance
	check(math.abs(s.meter - expected) < 1e-6 and s.meter > 0, `meter {s.meter}`)
end)

test("holding through a whole jump over-rotates and crashes", function()
	local s = BikeSim.newState(level)
	local events: { Types.SimEvent } = {}
	while s.status == "running" and s.tick < 60 * 20 do
		BikeSim.step(s, HOLD, level, events)
	end
	check(s.status == "crashed", `status {s.status} at x={s.x}`)
end)

test("running into spikes without phase crashes", function()
	local s = runBot(0, false)
	check(s.status == "crashed", `status {s.status}`)
	check(s.crashReason == "Spiked", `reason {s.crashReason} at x={s.x}`)
end)

local botState, botInputs, botEvents = runBot(3, true)
print(
	`  bot: status={botState.status} reason={botState.crashReason} x={math.floor(botState.x)} `
		.. `time={botState.tick / 60}s score={botState.score} flips={botState.totalFlips}`
)

test("the level can be finished with flips and phase", function()
	check(botState.status == "finished", `bot {botState.status} ({botState.crashReason}) at x={botState.x}`)
	check(botState.totalFlips >= 3, `only {botState.totalFlips} flips`)
	check(#botState.passedSpikes > 0, "never phased through spikes")
	check(#botState.usedGivers > 0, "never picked up a phase block")
end)

test("flip events fire and each flip scores", function()
	local flips, maxCount = 0, 0
	for _, e in botEvents do
		if e.kind == "Flip" then
			flips += 1
			maxCount = math.max(maxCount, e.count)
		end
	end
	check(flips == botState.totalFlips, `flip events {flips} vs {botState.totalFlips}`)
	check(botState.score >= botState.totalFlips * Config.Score.flipPoints, "score too low")
end)

test("replaying the same inputs is deterministic", function()
	local again = replay(botInputs)
	check(not BikeSim.diverged(again, botState), "replay diverged")
	check(again.x == botState.x and again.score == botState.score, "replay not bit-identical")
end)

test("clone does not share arrays", function()
	local s = BikeSim.newState(level)
	local c = BikeSim.clone(s)
	table.insert(c.usedGivers, 1)
	check(#s.usedGivers == 0, "clone shares usedGivers")
end)

test("ghost records and plays back", function()
	local g = Ghost.newRecording()
	local s = BikeSim.newState(level)
	for i = 1, #botInputs do
		BikeSim.step(s, InputCodec.at(botInputs, i), level)
		Ghost.record(g, s)
	end
	check(Ghost.isValid(g), "invalid ghost")
	local x, y = Ghost.poseAt(g, 100)
	check(x ~= nil and math.abs((x :: number) - 0) >= 0 and y ~= nil, "no pose")
	local endX = Ghost.poseAt(g, #botInputs + 10)
	check(endX == nil, "ghost should end")
end)

test("input codec validates", function()
	check(InputCodec.isValid("0123", 10), "valid rejected")
	check(not InputCodec.isValid("0124", 10), "bad digit accepted")
	check(not InputCodec.isValid("", 10), "empty accepted")
	check(not InputCodec.isValid("00000000000", 10), "too long accepted")
end)

-- Scoring: a perfect landing doubles the jump's flip points; any other clean landing
-- pays the plain flip points.
do
	local S = Config.Score
	local s = BikeSim.newState(level)
	s.jumpFlips = 2
	BikeSim.bankLanding(s, 0)
	assert(s.score == 2 * S.flipPoints * S.perfectMultiplier, `perfect double scored {s.score}`)
	local t = BikeSim.newState(level)
	t.jumpFlips = 2
	BikeSim.bankLanding(t, S.perfectTolerance + math.rad(5))
	assert(t.score == 2 * S.flipPoints, `plain double scored {t.score}`)
	print("  scoring: perfect landings double flip points")
end

-- Landing on your side: dropped onto flat ground, up to 60 degrees off is saved, nose or
-- tail first, and further than that still ends the run.
do
	local flat = Track.compile({
		id = "flat",
		name = "Flat",
		startX = 0,
		pieces = { { { x = -20, y = 0 }, { x = 400, y = 0 } } },
		spikes = {},
		givers = {},
		finishX = 380,
		killY = -60,
	})
	for _, case in { { 58, true }, { -58, true }, { 63, false }, { -63, false } } do
		local degrees, lands = case[1] :: number, case[2] :: boolean
		local s = BikeSim.newState(flat)
		s.grounded, s.airTicks = false, 30
		s.x, s.y, s.vx, s.vy = 60, 8, 50, -20
		s.angle, s.angVel = math.rad(degrees), 0
		while s.status == "running" and not s.grounded do
			BikeSim.step(s, 0, flat)
		end
		assert((s.status == "running") == lands, `landing {degrees} degrees off: {s.status}`)
	end
	print("  landing: 60 degrees off is saved, more is not")
end
