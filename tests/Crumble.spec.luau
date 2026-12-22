--!strict
-- Crumbling track: planks hold while you keep moving, drop away a moment after you
-- touch them, and grow back. Same inputs, same result (server and client agree).

local BikeSim = require("../src/shared/BikeSim")
local Config = require("../src/shared/Config")
local LevelKit = require("../src/shared/LevelKit")
local Track = require("../src/shared/Track")

print("Crumble")

local function bridgeLevel(runIn: number, dy: number?): Track.CompiledLevel
	local k = LevelKit.new(-40, 0)
	LevelKit.flat(k, runIn)
	LevelKit.crumbleBridge(k, 96, dy)
	LevelKit.flat(k, 200)
	return Track.compile(LevelKit.build(k, "crumble-test", "Crumble", 100))
end

local function ride(level: Track.CompiledLevel, input: (s: any) -> number): any
	local s = BikeSim.newState(level)
	for _ = 1, 60 * 30 do
		BikeSim.step(s, input(s), level)
		if s.status ~= "running" then
			break
		end
	end
	return s
end

-- Full throttle: across, and the planks behind are falling.
local level = bridgeLevel(200)
local fast = ride(level, function()
	return 1
end)
assert(fast.status == "finished", `fast ride didn't cross: {fast.status} {fast.crashReason} x={fast.x}`)

-- Same again downhill.
local down = ride(bridgeLevel(200, -16), function()
	return 1
end)
assert(down.status == "finished", `downhill bridge: {down.status} {down.crashReason}`)

-- Roll on slowly and let go: the plank under you gives way and you fall in the pit.
local slow = ride(level, function(s)
	return if s.speed < 12 then 1 else 0
end)
local bridgeX = (level.def.crumbles :: any)[1].x0
assert(slow.status == "crashed" and slow.x > bridgeX, `slow ride: {slow.status} {slow.crashReason} x={slow.x}`)

-- Planks fall, then grow back.
local plank = (level.def.crumbles :: any)[1]
local s = BikeSim.newState(level)
local touchedAt: number? = nil
while s.status == "running" and s.tick < 60 * 10 do
	BikeSim.step(s, 1, level)
	touchedAt = touchedAt or Track.crumbleTouch(s.crumbled, 1)
end
assert(touchedAt, "first plank never touched")
local x = (plank.x0 + plank.x1) / 2
local probe = { 1, touchedAt :: number }
local function up(tick: number): boolean
	return Track.heightAt(level, x, tick * Config.DT, probe) ~= nil
end
assert(up(touchedAt :: number + Track.CRUMBLE_DELAY - 1), "plank fell too soon")
assert(not up(touchedAt :: number + Track.CRUMBLE_DELAY), "plank didn't fall")
assert(not up(touchedAt :: number + Track.CRUMBLE_BACK - 1), "plank came back too soon")
assert(up(touchedAt :: number + Track.CRUMBLE_BACK), "plank didn't grow back")

-- The list forgets grown-back planks, so it doesn't grow for the whole run.
local long = BikeSim.newState(level)
for _ = 1, 60 * 12 do
	BikeSim.step(long, 1, level)
end
assert(#long.crumbled == 0, `crumbled list kept {#long.crumbled / 2} planks`)

-- Deterministic: replaying the same inputs on a clone gives the same state.
local a = BikeSim.newState(level)
local b = BikeSim.newState(level)
for t = 1, 60 * 4 do
	local input = if t % 90 < 70 then 1 else 0
	BikeSim.step(a, input, level)
	BikeSim.step(b, input, level)
	b = BikeSim.clone(b)
end
assert(not BikeSim.diverged(a, b) and #a.crumbled == #b.crumbled, "replay diverged")

print(string.format("  fast: %d ticks, slow: %s at x=%.0f", fast.finishTick, slow.crashReason, slow.x))
