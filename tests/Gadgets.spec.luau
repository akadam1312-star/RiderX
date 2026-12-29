--!strict
-- Cannons, ropes, trampolines, boost strips, portals and chasing saws: each does what it
-- says, the one button always means the same, and nothing can be farmed or get you stuck.

local BikeSim = require("../src/shared/BikeSim")
local Bot = require("./helpers/Bot")
local Config = require("../src/shared/Config")
local GadgetArt = require("../src/shared/GadgetArt")
local GadgetPieces = require("../src/shared/GadgetPieces")
local Gadgets = require("../src/shared/Gadgets")
local Infinite = require("../src/shared/Infinite")
local InfiniteGadgets = require("../src/shared/InfiniteGadgets")
local LevelKit = require("../src/shared/LevelKit")
local Track = require("../src/shared/Track")
local Types = require("../src/shared/Types")

print("Gadgets")

local HOLD = BikeSim.INPUT_HOLD

local function course(build: (LevelKit.Kit) -> ()): Track.CompiledLevel
	local k = LevelKit.new(-40, 0)
	LevelKit.flat(k, 300)
	build(k)
	LevelKit.flat(k, 260)
	return Track.compile(LevelKit.build(k, "gadgets", "Gadgets", -80))
end

-- Rides on with `input` until `stop` says so. Fails if that never happens.
local function rideUntil(level: Track.CompiledLevel, s: Types.BikeState, input: number, stop: () -> boolean, events: { Types.SimEvent }?)
	for _ = 1, 1800 do
		if stop() then
			return
		end
		BikeSim.step(s, input, level, events)
	end
	error("never got there")
end

-- Cannon: holds you as long as you hold (or don't), and fires when you let go.
do
	local level = course(function(k)
		GadgetPieces.cannonShot(k, 105, 0, 3)
	end)
	local s = BikeSim.newState(level)
	rideUntil(level, s, HOLD, function()
		return s.gadget ~= nil
	end)
	for _ = 1, 300 do
		BikeSim.step(s, HOLD, level)
	end
	assert(s.gadget and s.status == "running", "holding stays in the cannon")
	local cannon = (level.def.gadgets :: { Types.GadgetDef })[1]
	assert(cannon.kind == "cannon")
	local aim = Gadgets.aim(cannon, (s.tick + 1) * Config.DT)
	BikeSim.step(s, 0, level)
	assert(not s.gadget and not s.grounded, "letting go fires")
	assert(math.abs(math.atan2(s.vy, s.vx) - aim) < 0.01 and math.abs(s.speed - cannon.power) < 0.01, "the way it points")

	-- Rolling in without holding must not fire it by surprise.
	local slow = BikeSim.newState(level)
	rideUntil(level, slow, HOLD, function()
		return slow.x > 180
	end)
	rideUntil(level, slow, 0, function()
		return slow.gadget ~= nil
	end)
	for _ = 1, 200 do
		BikeSim.step(slow, 0, level)
	end
	assert(slow.gadget, "not holding yet: it waits for you")
	for _ = 1, Config.Gadget.cannonHold + 2 do
		BikeSim.step(slow, HOLD, level)
	end
	BikeSim.step(slow, 0, level)
	assert(not slow.gadget, "hold, then let go")
	print("  ok  a cannon waits for you and shoots where it points")
end

-- Rope: only caught while holding, let go to fly, and swinging gains nothing.
do
	local level = course(function(k)
		GadgetPieces.ropes(k, 1)
	end)
	local s = BikeSim.newState(level)
	rideUntil(level, s, HOLD, function()
		return s.gadget ~= nil
	end)
	local function energy(): number
		return s.speed * s.speed / 2 + Config.Physics.gravity * s.y
	end
	local before, flips = energy(), s.totalFlips
	for _ = 1, 600 do
		BikeSim.step(s, HOLD, level)
	end
	assert(s.gadget and s.status == "running", "holding stays on the rope")
	assert(math.abs(energy() - before) < 0.05 * math.abs(before) + 100, "swinging gains nothing")
	assert(s.totalFlips == flips, "going round on a rope is no flip")
	BikeSim.step(s, 0, level)
	assert(not s.gadget and not s.grounded, "letting go lets go")

	local missed = BikeSim.newState(level)
	rideUntil(level, missed, HOLD, function()
		return not missed.grounded
	end)
	rideUntil(level, missed, 0, function()
		assert(not missed.gadget, "a rope isn't grabbed without holding")
		return missed.status ~= "running" or missed.grounded
	end)
	print("  ok  a rope holds you while you hold")
end

-- Trampolines: same height every time, flips are banked on each, a bad landing is one.
do
	local level = course(function(k)
		GadgetPieces.trampolines(k, 3)
	end)
	local events: { Types.SimEvent } = {}
	local s = BikeSim.newState(level)
	rideUntil(level, s, HOLD, function()
		return not s.grounded
	end)
	rideUntil(level, s, 0, function()
		return s.status ~= "running" or s.grounded
	end, events)
	local bounces = 0
	for _, e in events do
		if e.kind == "Gadget" and e.what == "bounce" then
			bounces += 1
		end
	end
	assert(s.status == "running" and bounces == 3, `bounced {bounces} times`)
	local flat = BikeSim.newState(level)
	rideUntil(level, flat, HOLD, function()
		return not flat.grounded
	end)
	flat.angle = math.pi
	rideUntil(level, flat, 0, function()
		return flat.status ~= "running"
	end)
	assert(flat.crashReason == "Bad landing", "upside down on a trampoline is a crash")
	print("  ok  trampolines")
end

-- Boost strips and portals.
do
	local level = course(function(k)
		LevelKit.booster(k, 40, 150)
	end)
	local s = BikeSim.newState(level)
	rideUntil(level, s, HOLD, function()
		return s.x > 299
	end)
	assert(s.speed > 140, "a boost strip gives its speed")

	local ring = course(function(k)
		GadgetPieces.portalFall(k)
	end)
	local def = (ring.def.gadgets :: { Types.GadgetDef })[1]
	assert(def.kind == "portal")
	local p = BikeSim.newState(ring)
	rideUntil(ring, p, HOLD, function()
		return p.x > def.toX - 5
	end)
	assert(p.status == "running" and not p.grounded and p.speed >= def.least - 1, "out of the ring, flying")
	assert(math.abs(math.atan2(p.vy, p.vx) - def.angle) < 0.1, "the way it points")
	print("  ok  boost strips and portals")
end

-- A chasing saw only comes once you pass its mark, catches whoever stops, and goes away.
do
	local level = course(function(k)
		GadgetPieces.chase(k, 72)
	end)
	local s = BikeSim.newState(level)
	rideUntil(level, s, HOLD, function()
		return s.x > 250
	end)
	assert(#s.chases == 0, "not before its mark")
	rideUntil(level, s, HOLD, function()
		return #s.chases > 0
	end)
	local stopped = BikeSim.clone(s)
	assert(#stopped.chases == 2, "clone keeps the chase")
	rideUntil(level, stopped, 0, function()
		return stopped.status ~= "running"
	end)
	assert(stopped.crashReason == "Sawed", `stopping ended in {stopped.crashReason}`)
	local def = (level.def.gadgets :: { Types.GadgetDef })[1]
	assert(def.kind == "chaser")
	assert(Gadgets.chaserPose(level, def, 60) == nil, "it gives up in the end")
	assert(BikeSim.diverged(s, BikeSim.newState(level)), "a chase the server doesn't know is a difference")
	print("  ok  chasing saws")
end

-- The same inputs give the same ride, over all of them in a row.
do
	local level = course(function(k)
		GadgetPieces.cannonRing(k, 11, 2.6)
		LevelKit.flat(k, 120)
		GadgetPieces.ropes(k, 2)
		LevelKit.flat(k, 120)
		GadgetPieces.trampolines(k, 2)
		LevelKit.flat(k, 100)
		GadgetPieces.boostLoop(k, 30)
		LevelKit.flat(k, 100)
		GadgetPieces.chase(k, 70)
	end)
	local r = Bot.run(level, 1, true, {})
	local again = BikeSim.newState(level)
	for i = 1, #r.inputs do
		BikeSim.step(again, string.byte(r.inputs, i) - 48, level)
	end
	assert(not BikeSim.diverged(r.state, again), "replay diverged")
	assert(r.state.status == "finished", `all of them in a row: {r.state.crashReason} at {r.state.x}`)
	print("  ok  the same inputs give the same ride")
end

-- Every infinite section made of gadgets can be beaten at more than one pace.
for _, c in InfiniteGadgets do
	local level = course(function(k)
		c.build(k)
	end)
	level.def.fallDepth = Infinite.FALL_DEPTH
	local ways = 0
	Bot.reads = true
	for _, pace in { 90, 82, 74, 66, 58, 52 } do
		Bot.cruise = if pace == 90 then nil else pace
		if Bot.run(level, 0, true, {}).state.status == "finished" then
			ways += 1
		end
		if ways == 2 then
			break
		end
	end
	Bot.cruise, Bot.reads = nil, false
	assert(ways == 2, `{c.name}: only {ways} of 6 paces get through`)
end
print(`  ok  all {#InfiniteGadgets} sections can be beaten`)

-- And every cannon can be fired without phasing: let go at any moment of a swing and a good
-- part of them come down safely (or in the next cannon), some of them in a row. No flips
-- needed. The bot above only shows that there is one right moment.
for _, c in InfiniteGadgets do
	local k = LevelKit.new(-40, 0)
	LevelKit.flat(k, 100)
	c.build(k)
	LevelKit.flat(k, 300)
	local def = LevelKit.build(k, "gadgets", "Gadgets", -80)
	def.fallDepth = Infinite.FALL_DEPTH
	def.finishX = math.huge
	local level = Track.compile(def)
	for i, g in def.gadgets or {} do
		if g.kind ~= "cannon" then
			continue
		end
		-- Two whole swings, begun at several times, as saws may keep another time than the barrel.
		for _, start in { 0, 500, 1000 } do
			local s = BikeSim.newState(level)
			s.tick = start
			s.gadget, s.grounded, s.x, s.y, s.maxX = i, true, g.x, g.y, g.x
			for _ = 1, Config.Gadget.cannonHold do
				BikeSim.step(s, HOLD, level)
			end
			local shots, good, row, longest = 0, 0, 0, 0
			for _ = 1, math.floor(g.period * Config.TICK_RATE * 2), 3 do
				local shot = BikeSim.clone(s)
				BikeSim.step(shot, 0, level)
				while shot.status == "running" and not shot.grounded do
					BikeSim.step(shot, 0, level)
				end
				shots += 1
				if shot.status == "running" then
					good += 1
					row += 3
					longest = math.max(longest, row)
				else
					row = 0
				end
				for _ = 1, 3 do
					BikeSim.step(s, HOLD, level)
				end
			end
			assert(good / shots >= 0.35, `{c.name}: only {good} of {shots} moments to fire work without phasing`)
			assert(longest >= 0.5 * Config.TICK_RATE, `{c.name}: never more than {longest} ticks in a row to fire in`)
		end
	end
end
print("  ok  every cannon can be fired without phasing")

-- Drawing budgets.
assert(#GadgetArt.barrel() <= 12 and #GadgetArt.ring(13) <= 60 and #GadgetArt.springs(44) <= 16, "too many parts")
