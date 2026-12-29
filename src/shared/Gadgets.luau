--!strict
-- Things on the road that do something to you: cannons, ropes, trampolines, boost strips,
-- portals and saws that chase you (LevelDef.gadgets). The one button keeps its meaning
-- everywhere: hold to hold on, let go to fly.
--
-- This file knows where everything is and when; BikeSim does what happens to the bike.
-- Pure, no Roblox APIs. Cannons turn with run time and a chase starts from the tick saved
-- in the bike's state, so the client and the server always agree.

local Config = require("./Config")
local Track = require("./Track")
local Types = require("./Types")

type CompiledLevel = Track.CompiledLevel

local Gadgets = {}

local TAU = 2 * math.pi
local G = Config.Gadget

-- Which way a cannon points at run time t (radians, 0 = right).
function Gadgets.aim(c: Types.CannonDef, t: number): number
	local middle, swing = (c.from + c.to) / 2, (c.to - c.from) / 2
	return middle + swing * math.sin(TAU * (t / c.period + (c.phase or 0)))
end

-- Where a rope's rider is: `a` is the angle from hanging straight down, forwards positive.
function Gadgets.swingPose(r: Types.RopeDef, len: number, a: number): (number, number)
	return r.x + len * math.sin(a), r.y - len * math.cos(a)
end

-- Can a bike at (x, y) flying along at vx take hold of this rope? Only on the way in, so
-- letting go never catches the same rope again.
function Gadgets.canGrab(r: Types.RopeDef, x: number, y: number, vx: number): boolean
	local dx, dy = x - r.x, y - r.y
	local d2 = dx * dx + dy * dy
	return vx > 0 and dx < -1 and dy < 0 and d2 <= r.reach * r.reach and d2 >= G.ropeShortest ^ 2
end

-- The tick the chase of gadget `i` started, if it has.
function Gadgets.chaseStart(chases: { number }, i: number): number?
	for j = 1, #chases, 2 do
		if chases[j] == i then
			return chases[j + 1]
		end
	end
	return nil
end

-- How far below the road a saw is once its chase is over.
local SINK = 70 -- studs/s

-- Centre of a chasing saw `t` seconds into its chase. It rolls along the road (straight on
-- over gaps) as far as x1, then sinks into it. nil once it's gone.
function Gadgets.chaserPose(level: CompiledLevel, c: Types.ChaserDef, t: number): (number?, number)
	local x = c.x - c.behind + c.speed * t
	local over = x - c.x1
	if over > 0 then
		x = c.x1
	end
	-- Over a gap it stays level with the road before it.
	local ground: number? = nil
	for back = 0, 200, 4 do
		ground = Track.heightAt(level, x - back, 0)
		if ground then
			break
		end
	end
	local sunk = math.max(0, over) / c.speed * SINK
	if sunk > c.r * 2.5 then
		return nil, 0
	end
	return x, (ground or c.y) + c.r * 0.8 - sunk
end

return Gadgets
