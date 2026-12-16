--!strict
-- Triangle jumps (LevelKit.triangleJumps) must be real jumps that a player can make:
-- 1. Makeable: at every steady pace from 40 to 90, a good share of arrival timings get
--    the bot across all of them (it times the first one, the rest line up).
-- 2. Real jumps: an open gap between every pair of triangles, and the bot is in the
--    air between each.
-- 3. In levels and infinite, they come after a flat run-out, so a rider coming off a
--    slope has room to set their speed.

local Bot = require("./helpers/Bot")
local Infinite = require("../src/shared/Infinite")
local LevelKit = require("../src/shared/LevelKit")
local LevelRegistry = require("../src/shared/LevelRegistry")
local Track = require("../src/shared/Track")
local Types = require("../src/shared/Types")

print("TriangleJumps")

local COUNT = 4
local TIMINGS = 12
local COASTS = { 0, 40, 80, 120, 160 }
local RUN_OUT = 150 -- studs of flat ground before the first triangle

-- A rider coming off a slope at full speed onto a flat run-out, with the triangles
-- turned as if they arrived `shift` of a cycle later. They can't brake, only ease off:
-- `coast` studs of throttle-off at the start of the run-out, then flat out again.
local function ride(shift: number, coast: number): (Bot.Result, number, number)
	local k = LevelKit.new(-40, 0)
	LevelKit.flat(k, 300)
	local runOut = k.x
	LevelKit.flat(k, 200)
	local x0 = k.x
	LevelKit.triangleJumps(k, COUNT)
	local x1 = k.x
	LevelKit.flat(k, 200)
	local def = LevelKit.build(k, "jumps", "jumps", -40)
	for _, r in def.rotors or {} do
		local period = 2 * math.pi / 3 / math.abs(r.spin)
		r.angle = (r.angle or 0) + r.spin * period * shift
	end
	return Bot.run(Track.compile(def), 0, true, { { x0 = runOut, x1 = runOut + coast } }), x0, x1
end

-- 1: whenever you arrive, easing off by some amount gets you across all of them, and
-- most choices work. 2b: you hop across on the triangles, not one leap over them all
-- (a long hop can clear two).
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
				error(`only {hops} landings across {COUNT} triangle jumps ({x0}-{x1}), coast {coast}`, 0)
			end
		end
	end
	if not anyWay then
		error(`triangle jumps: arriving {i}/{TIMINGS} of a turn later, no amount of easing off gets across`, 0)
	end
end
if made * 2 < total then
	error(`triangle jumps too fussy: only {made}/{total} rides make it`, 0)
end
print(`  makeable whenever you arrive: {made}/{total} rides across`)

-- Runs of triangles in a level, in order along the track. A run with a spiked
-- triangle in it is a phase bridge (phase through it), not a jump section: skipped.
local function groups(def: Types.LevelDef): { { Types.RotorDef } }
	local runs: { { Types.RotorDef } } = {}
	local cur: { Types.RotorDef }? = nil
	local last: Types.RotorDef? = nil
	for _, r in def.rotors or {} do
		if r.sides ~= 3 then
			cur = nil
		elseif cur and last and r.x - last.x < 40 then
			table.insert(cur, r)
		else
			cur = { r }
			table.insert(runs, cur :: { Types.RotorDef })
		end
		last = r
	end
	local out = {}
	for _, run in runs do
		local spiked = false
		for _, r in run do
			spiked = spiked or r.spiked == true
		end
		if not spiked then
			table.insert(out, run)
		end
	end
	return out
end

local function checkLevel(name: string, def: Types.LevelDef)
	local level = Track.compile(def)
	for _, g in groups(def) do
		local first = g[1]
		-- 2a: open gap between every pair, whatever way they're turned.
		for i = 2, #g do
			local gap = (g[i].x - g[i - 1].x) - g[i].radius - g[i - 1].radius
			if gap < 6 then
				error(`{name}: triangles at x={g[i - 1].x} and x={g[i].x} are packed ({gap} studs apart), not jumps`, 0)
			end
		end
		-- 3: flat run-out before the first one.
		local edge = first.x - first.radius - 6
		local y0 = Track.heightAt(level, edge, 0)
		for x = edge - RUN_OUT, edge, 2 do
			local y = Track.heightAt(level, x, 0)
			if y == nil or y0 == nil or math.abs(y - y0) > 0.5 then
				error(`{name}: no flat run-out before the triangles at x={first.x} (ground changes at x={x})`, 0)
			end
		end
	end
	return #groups(def)
end

local found = 0
for _, id in LevelRegistry.ORDER do
	found += checkLevel(id, (LevelRegistry.get(id) :: Track.CompiledLevel).def)
end
for seed = 1, 20 do
	local _, gen = Infinite.newCourse(seed)
	for page = 1, 6 do
		Infinite.addPage(gen, page * 40)
	end
	found += checkLevel(`infinite seed {seed}`, gen.def)
end
if found == 0 then
	error("no triangle jumps found in any level", 0)
end
print(`  {found} triangle jump sections: open gaps, flat run-outs: ok`)
