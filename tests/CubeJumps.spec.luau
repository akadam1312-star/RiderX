--!strict
-- Cube jumps (LevelKit.cubeJumps) must be real jumps a player can make, like the
-- triangle jumps:
-- 1. Makeable: whatever turn the cubes are in when you arrive, easing off by some amount
--    on the flat run-out gets the bot across, and most choices work.
-- 2. Real jumps: an open gap between every pair of cubes, and you hop across on them.
-- 3. Levels 8 and 10 use them (and no packed cube bridges), each after a flat run-out.

local Bot = require("./helpers/Bot")
local LevelKit = require("../src/shared/LevelKit")
local LevelRegistry = require("../src/shared/LevelRegistry")
local Track = require("../src/shared/Track")
local Types = require("../src/shared/Types")

print("CubeJumps")

local COUNT = 4
local TIMINGS = 12
local COASTS = { 0, 40, 80, 120, 160 }
local RUN_OUT = 150

local function ride(shift: number, coast: number): (Bot.Result, number, number)
	local k = LevelKit.new(-40, 0)
	LevelKit.flat(k, 300)
	local runOut = k.x
	LevelKit.flat(k, 200)
	local x0 = k.x
	LevelKit.cubeJumps(k, COUNT)
	local x1 = k.x
	LevelKit.flat(k, 200)
	local def = LevelKit.build(k, "cubes", "cubes", -40)
	for _, r in def.rotors or {} do
		local period = 2 * math.pi / 4 / math.abs(r.spin)
		r.angle = (r.angle or 0) + r.spin * period * shift
	end
	return Bot.run(Track.compile(def), 0, true, { { x0 = runOut, x1 = runOut + coast } }), x0, x1
end

local made, total = 0, 0
for i = 0, TIMINGS - 1 do
	local anyWay = false
	for _, coast in COASTS do
		local r, x0, x1 = ride(i / TIMINGS, coast)
		total += 1
		if r.state.status == "finished" then
			made += 1
			anyWay = true
			local hops = 0
			for _, e in r.events do
				if e.kind == "Land" then
					hops += 1
				end
			end
			if hops < 2 then
				error(`only {hops} landings across {COUNT} cube jumps ({x0}-{x1}), coast {coast}`, 0)
			end
		end
	end
	if not anyWay then
		error(`cube jumps: arriving {i}/{TIMINGS} of a turn later, no amount of easing off gets across`, 0)
	end
end
if made * 2 < total then
	error(`cube jumps too fussy: only {made}/{total} rides make it`, 0)
end
print(`  makeable whenever you arrive: {made}/{total} rides across`)

-- Levels 8 and 10 (cubes without spikes): every cube is part of a spaced jump run with a
-- flat run-out before it.
local function checkLevel(id: string)
	local def: Types.LevelDef = (LevelRegistry.get(id) :: Track.CompiledLevel).def
	local level = Track.compile(def)
	local runs: { { Types.RotorDef } } = {}
	local cur: { Types.RotorDef }? = nil
	local last: Types.RotorDef? = nil
	for _, r in def.rotors or {} do
		if r.sides ~= 4 then
			cur = nil
		elseif cur and last and r.x - last.x < 50 then
			table.insert(cur, r)
		else
			cur = { r }
			table.insert(runs, cur :: { Types.RotorDef })
		end
		last = r
	end
	if #runs < 2 then
		error(`{id}: expected at least 2 cube jump runs, found {#runs}`, 0)
	end
	for _, g in runs do
		for i = 2, #g do
			local gap = (g[i].x - g[i - 1].x) - g[i].radius - g[i - 1].radius
			if gap < 13.9 then
				error(`{id}: cubes at x={g[i - 1].x} and x={g[i].x} are too close ({gap} studs apart)`, 0)
			end
		end
		local motion = g[1].motion
		local edge = g[1].x - g[1].radius - 8 - (if motion then math.abs(motion.dx) else 0)
		local y0 = Track.heightAt(level, edge, 0)
		for x = edge - RUN_OUT, edge, 2 do
			local y = Track.heightAt(level, x, 0)
			if y == nil or y0 == nil or math.abs(y - y0) > 0.5 then
				error(`{id}: no flat run-out before the cubes at x={g[1].x} (ground changes at x={x})`, 0)
			end
		end
	end
	print(`  {id}: {#runs} cube jump runs, open gaps, flat run-outs: ok`)
end
checkLevel("level08")
checkLevel("level10")
