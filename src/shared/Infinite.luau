--!strict
-- Infinite mode: a long random course stitched together from short sections, most of
-- them simplified bits of the normal levels plus a few harder ones made just for this
-- mode. The course comes from a seed, so the server and the client build exactly the
-- same one. Early sections are mostly the easy ones; the further you get, the more
-- likely the hard ones are. No timer: you score flip points plus distance.

local Config = require("./Config")
local InfiniteGadgets = require("./InfiniteGadgets")
local InfiniteHard = require("./InfiniteHard")
local InfiniteTricky = require("./InfiniteTricky")
local LevelKit = require("./LevelKit")
local Track = require("./Track")
local Types = require("./Types")

type Kit = LevelKit.Kit

export type Chunk = {
	name: string,
	tier: number, -- 1 easy (levels 1-3) .. 3 hard (levels 7-10), 4 infinite-only,
	-- 5 levels 21-30, 6 the hardest daily levels (both in InfiniteHard)
	drops: boolean?, -- ends far lower than it starts
	show: boolean?, -- a big fall, only used as a breather between the others (see SHOW_EVERY)
	family: string?, -- what it's made of (worked out below): the same kind is rarely twice in a row
	-- Needs normal speed going in (moving platforms, bridges, peaks): never placed right
	-- after a phase section, where you can still be going at phase speed.
	fussy: boolean?,
	-- Has a phase block, but ends so long after it that you're back at normal speed: a
	-- fussy section can follow.
	settled: boolean?,
	-- Fussy, but nothing in it moves: needs a sensible speed and no exact moment, so it can
	-- follow the section before closely.
	still: boolean?,
	often: number?, -- comes up this many times as often as others of its tier (1)
	build: (Kit) -> (),
}

local Infinite = {}

Infinite.ID = "infinite"
Infinite.NAME = "Infinite"
Infinite.PAGE_SECTIONS = 4 -- sections added at a time as you ride
-- Falling this far below the last ground you touched ends the run (there is no fixed
-- floor, because the course wanders up and down).
Infinite.FALL_DEPTH = 200

local function saw(k: Kit, offset: number, bob: number, period: number, phase: number, r: number?)
	LevelKit.obstacle(k, offset, 3, {
		kind = "saw",
		hx = r or 3.5,
		spin = 6,
		motion = { dx = 0, dy = bob, period = period, phase = phase },
	})
end

Infinite.CHUNKS = {
	-- Tier 1: terrain and momentum (levels 1-3).
	{
		name = "hop",
		tier = 1,
		build = function(k)
			LevelKit.kicker(k, 40, 10)
			LevelKit.gap(k, 60, -10)
			LevelKit.landing(k, 60, 30)
			LevelKit.flat(k, 40)
		end,
	},
	{
		name = "spike hop",
		tier = 1,
		build = function(k)
			LevelKit.flat(k, 30)
			LevelKit.kicker(k, 32, 11)
			LevelKit.spikes(k, 14, 3)
			LevelKit.flat(k, 130, -5)
		end,
	},
	{
		name = "phase spikes",
		tier = 1,
		build = function(k)
			LevelKit.flat(k, 40)
			LevelKit.giver(k, 10)
			LevelKit.spikes(k, 50, 3)
			LevelKit.flat(k, 130)
		end,
	},
	{
		name = "big air",
		tier = 1,
		drops = true,
		build = function(k)
			LevelKit.cliff(k, 10, 60, 22, 110, 55)
			LevelKit.flat(k, 50)
		end,
	},
	{
		name = "double hop",
		tier = 1,
		fussy = true,
		still = true,
		build = function(k)
			for _ = 1, 2 do
				LevelKit.kicker(k, 35, 8)
				LevelKit.gap(k, 45, -8)
				LevelKit.landing(k, 45, 20)
				LevelKit.flat(k, 35)
			end
		end,
	},
	{
		name = "drop kick",
		tier = 1,
		build = function(k)
			LevelKit.hill(k, 100, -40)
			LevelKit.flat(k, 30)
			LevelKit.kicker(k, 40, 12)
			LevelKit.gap(k, 60, -10)
			LevelKit.landing(k, 60, 30)
			LevelKit.flat(k, 40)
		end,
	},
	-- Tier 2: timing and moving ground (levels 2-6).
	{
		name = "peak chain",
		tier = 5,
		fussy = true,
		still = true,
		build = function(k)
			LevelKit.flat(k, 40)
			LevelKit.peak(k, 30, 60)
			LevelKit.flat(k, 65)
			LevelKit.peak(k, 30, 60)
			LevelKit.flat(k, 50)
		end,
	},
	{
		name = "steep peak",
		tier = 3,
		build = function(k)
			LevelKit.flat(k, 40)
			LevelKit.peak(k, 30, 60)
			LevelKit.flat(k, 50)
		end,
	},
	{
		name = "spin bar",
		tier = 2,
		-- Timing only, no phase block: never straight after a phase section.
		fussy = true,
		build = function(k)
			LevelKit.flat(k, 50)
			LevelKit.spinBar(k, 50, 9, 17, 1.1)
			LevelKit.flat(k, 110)
		end,
	},
	{
		name = "orbit bar",
		tier = 2,
		-- Timing only, no phase block: never straight after a phase section.
		fussy = true,
		build = function(k)
			LevelKit.flat(k, 60)
			-- Circles twice as fast as it turns, so it dips low while still upright.
			LevelKit.orbitBar(k, 55, { height = 11, radius = 4, length = 13.5, spin = 1, orbit = -2, angle = 0.8 })
			LevelKit.flat(k, 120)
		end,
	},
	{
		name = "popper",
		tier = 2,
		build = function(k)
			-- Time it, or grab the block and phase if you got the timing wrong.
			LevelKit.flat(k, 40)
			LevelKit.giver(k, 0)
			LevelKit.popper(k, 50, 2, 2.2)
			LevelKit.flat(k, 130)
		end,
	},
	{
		name = "lift",
		tier = 2,
		fussy = true,
		build = function(k)
			LevelKit.kicker(k, 40, 10)
			LevelKit.platform(k, 40, -4, 70, 0, 6, 3)
			LevelKit.gap(k, 125, -8)
			LevelKit.landing(k, 40, 14)
			LevelKit.flat(k, 50)
		end,
	},
	{
		name = "shuttle",
		tier = 2,
		fussy = true,
		build = function(k)
			LevelKit.kicker(k, 40, 10)
			LevelKit.platform(k, 60, -4, 80, 20, 0, 4)
			LevelKit.gap(k, 175, -16)
			LevelKit.flat(k, 20)
			LevelKit.landing(k, 40, 8)
			LevelKit.flat(k, 50)
		end,
	},
	{
		name = "phase jump",
		tier = 2,
		build = function(k)
			LevelKit.hill(k, 80, 38)
			LevelKit.flat(k, 220)
			LevelKit.giver(k, -40)
			LevelKit.boost(k, -28)
			LevelKit.kicker(k, 45, 14)
			LevelKit.gap(k, 140, -20)
			LevelKit.landing(k, 70, 40)
			LevelKit.flat(k, 120)
		end,
	},
	{
		name = "saws",
		tier = 2,
		build = function(k)
			LevelKit.flat(k, 40)
			LevelKit.giver(k, 10)
			saw(k, 45, 4, 1.6, 0)
			saw(k, 75, 4, 1.6, 0.5)
			LevelKit.flat(k, 130)
		end,
	},
	{
		name = "huge air",
		tier = 2,
		drops = true,
		build = function(k)
			LevelKit.cliff(k, 9, 80, 40, 130, 70)
			LevelKit.flat(k, 50)
		end,
	},
	-- Tier 3: pistons and turning squares (levels 6-10).
	{
		name = "pistons",
		tier = 2,
		fussy = true,
		build = function(k)
			LevelKit.flat(k, 40)
			for i = 0, 3 do
				LevelKit.platform(k, 8 + i * 50, -2 - i * 2, 50, 0, 2, 2.4, i * 0.12)
			end
			LevelKit.gap(k, 215, -18)
			LevelKit.flat(k, 30)
			LevelKit.hill(k, 60, 8)
			LevelKit.flat(k, 40)
		end,
	},
	{
		name = "squares",
		tier = 3,
		fussy = true,
		build = function(k)
			LevelKit.hill(k, 120, -30)
			LevelKit.flat(k, 170)
			LevelKit.cubeJumps(k, 3)
			LevelKit.flat(k, 80)
		end,
	},
	{
		name = "triangles",
		tier = 3,
		fussy = true,
		build = function(k)
			LevelKit.hill(k, 120, -30)
			LevelKit.flat(k, 170)
			LevelKit.triangleJumps(k, 4)
			LevelKit.flat(k, 80)
		end,
	},
	{
		name = "spiked square",
		tier = 3,
		fussy = true, -- needs normal speed going in
		build = function(k)
			LevelKit.flat(k, 70)
			LevelKit.giver(k, -25)
			LevelKit.cubeJumps(k, 4, { spiked = { 3 } })
			LevelKit.flat(k, 130)
		end,
	},
	{
		name = "big drop",
		tier = 3,
		drops = true,
		build = function(k)
			LevelKit.flat(k, 60)
			LevelKit.kicker(k, 50, 20)
			LevelKit.gap(k, 90, -80)
			LevelKit.landing(k, 130, 70)
			LevelKit.flat(k, 70)
		end,
	},
	{
		name = "big peak",
		tier = 4,
		drops = true,
		build = function(k)
			LevelKit.flat(k, 80)
			LevelKit.peak(k, 34, 100, 120)
			LevelKit.flat(k, 50)
		end,
	},
	-- Harder sections that only show up in infinite.
	{
		name = "bar pair",
		tier = 4,
		-- Timing only, no phase block: never straight after a phase section.
		fussy = true,
		build = function(k)
			LevelKit.flat(k, 60)
			LevelKit.spinBar(k, 40, 9, 17, 1.3)
			LevelKit.spinBar(k, 170, 9, 17, -1.3, 1)
			LevelKit.flat(k, 240)
		end,
	},
	{
		name = "orbit pair",
		tier = 3,
		fussy = true,
		build = function(k)
			-- Two orbiters turning opposite ways; the block is there if the timing is off.
			LevelKit.flat(k, 60)
			LevelKit.giver(k, -10)
			LevelKit.orbitBar(k, 45, { height = 11, radius = 4, length = 13.5, spin = 1, orbit = -2, angle = 0.8 })
			LevelKit.orbitBar(k, 95, {
				height = 11,
				radius = 4,
				length = 13.5,
				spin = -1,
				orbit = 2,
				angle = -0.8,
				phase = math.pi,
			})
			LevelKit.flat(k, 200)
		end,
	},
	{
		name = "spiked pair",
		tier = 4,
		fussy = true, -- needs normal speed going in
		build = function(k)
			LevelKit.flat(k, 70)
			LevelKit.giver(k, -25)
			LevelKit.cubeJumps(k, 5, { spiked = { 3, 4 } })
			LevelKit.flat(k, 130)
		end,
	},
	{
		name = "fast squares",
		tier = 4,
		fussy = true,
		build = function(k)
			LevelKit.hill(k, 120, -30)
			LevelKit.flat(k, 170)
			LevelKit.cubeJumps(k, 5, { spin = -0.9 })
			LevelKit.flat(k, 100)
		end,
	},
	{
		name = "spiked triangles",
		tier = 4,
		fussy = true, -- needs normal speed going in
		build = function(k)
			LevelKit.flat(k, 70)
			LevelKit.giver(k, -25)
			LevelKit.triangleJumps(k, 4, { spiked = { 2 } })
			LevelKit.flat(k, 130)
		end,
	},
	{
		name = "double shuttle",
		tier = 4,
		fussy = true,
		build = function(k)
			LevelKit.hill(k, 120, -30)
			LevelKit.flat(k, 30)
			LevelKit.kicker(k, 45, 14)
			LevelKit.platform(k, 55, -6, 80, 15, 0, 3.5)
			LevelKit.platform(k, 150, -14, 70, 15, 0, 3.5, 0.5)
			LevelKit.gap(k, 250, -28)
			LevelKit.flat(k, 20)
			LevelKit.landing(k, 40, 8)
			LevelKit.flat(k, 50)
		end,
	},
	{
		name = "saw row",
		tier = 2,
		build = function(k)
			LevelKit.flat(k, 40)
			LevelKit.giver(k, 10)
			saw(k, 40, 5, 1.2, 0, 4)
			saw(k, 65, 5, 1.2, 0.33, 4)
			saw(k, 90, 5, 1.2, 0.66, 4)
			LevelKit.flat(k, 140)
		end,
	},
	-- Loops and swoops: momentum terrain. A loop needs speed going in; a swoop drops you
	-- into a deep curve that throws you up a ramp into a big jump.
	{
		name = "loop",
		tier = 1,
		build = function(k)
			LevelKit.flat(k, 50)
			LevelKit.loop(k, 13)
			LevelKit.flat(k, 30)
		end,
	},
	{
		name = "swoop",
		tier = 2,
		drops = true,
		build = function(k)
			LevelKit.kicker(k, 40, 12)
			LevelKit.gap(k, 55, -6)
			-- Land on the top of a deep curve that bottoms out and sweeps up into a kicker.
			LevelKit.landing(k, 70, 45)
			-- No gap after the ramp: a slow bike just rolls over the top and down.
			LevelKit.curve(k, 35, 0, 60, 22)
			LevelKit.landing(k, 120, 60)
			LevelKit.flat(k, 50)
		end,
	},
	{
		name = "loop kick",
		tier = 3,
		build = function(k)
			LevelKit.flat(k, 50)
			LevelKit.loop(k, 13)
			LevelKit.kicker(k, 45, 14)
			LevelKit.gap(k, 65, -10)
			LevelKit.landing(k, 65, 35)
			LevelKit.flat(k, 50)
		end,
	},
	{
		name = "swoop loop",
		tier = 4,
		drops = true,
		build = function(k)
			LevelKit.hill(k, 90, -45)
			LevelKit.loop(k, 14)
			LevelKit.kicker(k, 45, 18)
			LevelKit.gap(k, 75, -8)
			LevelKit.landing(k, 75, 45)
			LevelKit.flat(k, 50)
		end,
	},
	-- Jumps, diagonal movers, bow loops and discs (v0.28).
	{
		name = "gap jumps",
		tier = 1,
		fussy = true,
		still = true,
		build = function(k)
			for _ = 1, 3 do
				LevelKit.kicker(k, 30, 8)
				LevelKit.gap(k, 45, -8)
				LevelKit.landing(k, 40, 12)
				LevelKit.flat(k, 40)
			end
		end,
	},
	{
		name = "step up",
		tier = 1,
		build = function(k)
			LevelKit.flat(k, 30)
			LevelKit.kicker(k, 45, 16)
			LevelKit.gap(k, 55, -4)
			LevelKit.flat(k, 70)
		end,
	},
	{
		name = "pit jump",
		tier = 2,
		build = function(k)
			LevelKit.flat(k, 20)
			LevelKit.kicker(k, 45, 9)
			LevelKit.pit(k, 62, 45, -18)
			LevelKit.landing(k, 75, 34)
			LevelKit.flat(k, 50)
		end,
	},
	{
		name = "diagonal lift",
		tier = 2,
		fussy = true,
		build = function(k)
			LevelKit.flat(k, 30)
			LevelKit.platform(k, 14, -20, 76, 12, 9, 3.2)
			LevelKit.pit(k, 118, 70, -44)
			LevelKit.flat(k, 60)
		end,
	},
	{
		name = "bow loop",
		tier = 2,
		build = function(k)
			LevelKit.flat(k, 60)
			LevelKit.bowLoop(k, 18)
			LevelKit.flat(k, 50)
		end,
	},
	{
		name = "diagonal steps",
		tier = 3,
		fussy = true,
		build = function(k)
			LevelKit.flat(k, 30)
			LevelKit.platform(k, 14, -18, 66, 12, 10, 3, 0)
			LevelKit.platform(k, 108, -38, 66, 12, -10, 3, 0.5)
			LevelKit.pit(k, 202, 90, -62)
			LevelKit.flat(k, 60)
		end,
	},
	{
		name = "disc hop",
		tier = 4,
		fussy = true,
		build = function(k)
			LevelKit.flat(k, 60)
			LevelKit.discRun(k, 2)
			LevelKit.flat(k, 60)
		end,
	},
	{
		name = "bow kick",
		tier = 3,
		build = function(k)
			LevelKit.flat(k, 60)
			LevelKit.bowLoop(k, 18)
			LevelKit.flat(k, 30)
			LevelKit.kicker(k, 45, 14)
			LevelKit.gap(k, 65, -10)
			LevelKit.landing(k, 65, 35)
			LevelKit.flat(k, 50)
		end,
	},
	{
		name = "disc chain",
		tier = 5,
		fussy = true,
		build = function(k)
			LevelKit.flat(k, 60)
			LevelKit.discRun(k, 4)
			LevelKit.flat(k, 60)
		end,
	},
	{
		name = "swaying discs",
		tier = 5,
		fussy = true,
		build = function(k)
			LevelKit.flat(k, 60)
			LevelKit.discRun(k, 3, { sway = 6, spin = -2.5 })
			LevelKit.flat(k, 60)
		end,
	},
	{
		name = "bobbing discs",
		tier = 5,
		fussy = true,
		build = function(k)
			LevelKit.flat(k, 60)
			LevelKit.discRun(k, 3, { bob = 5, period = 2.6 })
			LevelKit.flat(k, 60)
		end,
	},
	{
		name = "big bow",
		tier = 2,
		build = function(k)
			LevelKit.flat(k, 60)
			LevelKit.bowLoop(k, 21)
			LevelKit.flat(k, 50)
		end,
	},
	-- Curved terrain (v0.45): bowls, dishes and overhangs.
	{
		name = "bowl",
		tier = 1,
		build = function(k)
			LevelKit.flat(k, 40)
			LevelKit.bowl(k, 20, 45, 45)
			LevelKit.gap(k, 45, -8)
			LevelKit.landing(k, 60, 25)
			LevelKit.flat(k, 50)
		end,
	},
	{
		name = "undercut",
		tier = 1,
		drops = true,
		build = function(k)
			LevelKit.flat(k, 50)
			LevelKit.undercut(k, 17, 115)
			LevelKit.flat(k, 90)
		end,
	},
	{
		name = "overhang",
		tier = 2,
		build = function(k)
			LevelKit.flat(k, 90)
			LevelKit.overhang(k, 17, 115)
			LevelKit.flat(k, 40)
			LevelKit.landing(k, 90, 45)
			LevelKit.flat(k, 50)
		end,
	},
	{
		name = "float",
		tier = 2,
		build = function(k)
			LevelKit.flat(k, 50)
			LevelKit.floatJump(k)
			LevelKit.flat(k, 50)
		end,
	},
	{
		name = "dishes",
		tier = 2,
		fussy = true,
		still = true,
		build = function(k)
			LevelKit.flat(k, 70)
			LevelKit.dishes(k, 3)
			LevelKit.flat(k, 60)
		end,
	},
	{
		name = "overhang drop",
		tier = 2,
		fussy = true,
		still = true,
		build = function(k)
			LevelKit.flat(k, 90)
			LevelKit.overhang(k, 19, 135)
			LevelKit.flat(k, 30)
			LevelKit.undercut(k, 19, 135)
			LevelKit.flat(k, 90)
		end,
	},
	-- Hold or let go? (v0.90): saws mark the wrong answer.
	{
		name = "split road",
		tier = 1,
		fussy = true,
		still = true,
		build = function(k)
			LevelKit.flat(k, 70)
			LevelKit.split(k)
			LevelKit.flat(k, 60)
		end,
	},
	{
		name = "humps",
		tier = 3,
		fussy = true,
		still = true,
		build = function(k)
			LevelKit.flat(k, 70)
			LevelKit.humps(k, 3)
			LevelKit.flat(k, 70)
		end,
	},
	{
		name = "split, high shut",
		tier = 3,
		fussy = true,
		still = true,
		build = function(k)
			LevelKit.flat(k, 80)
			LevelKit.split(k, "high")
			LevelKit.flat(k, 60)
		end,
	},
	{
		name = "switchback",
		tier = 2,
		fussy = true,
		still = true,
		build = function(k)
			LevelKit.flat(k, 70)
			LevelKit.switchback(k)
			LevelKit.flat(k, 40)
		end,
	},
	{
		name = "paperclip",
		tier = 3,
		drops = true,
		fussy = true,
		still = true,
		build = function(k)
			LevelKit.flat(k, 60)
			LevelKit.paperclip(k)
			LevelKit.flat(k, 40)
		end,
	},
	{
		name = "split, low shut",
		tier = 3,
		fussy = true,
		still = true,
		build = function(k)
			LevelKit.flat(k, 80)
			LevelKit.split(k, "low")
			LevelKit.flat(k, 60)
		end,
	},
	{
		name = "well",
		tier = 3,
		drops = true,
		fussy = true,
		still = true,
		build = function(k)
			LevelKit.flat(k, 80)
			LevelKit.well(k)
			LevelKit.flat(k, 60)
		end,
	},
	{
		name = "pillar",
		tier = 3,
		fussy = true,
		still = true,
		build = function(k)
			LevelKit.flat(k, 90)
			LevelKit.pillar(k)
			LevelKit.flat(k, 80)
		end,
	},
	{
		name = "updraft",
		tier = 2,
		fussy = true,
		build = function(k)
			LevelKit.flat(k, 60)
			LevelKit.updraft(k)
			LevelKit.flat(k, 30)
		end,
	},
	-- Crumbling track: falls a moment after you touch it, grows back later.
	{
		name = "crumble bridge",
		tier = 1,
		build = function(k)
			LevelKit.flat(k, 30)
			LevelKit.crumbleBridge(k, 96, -6)
			LevelKit.flat(k, 60)
		end,
	},
	{
		name = "crumble drop",
		tier = 2,
		build = function(k)
			LevelKit.kicker(k, 40, 10)
			LevelKit.gap(k, 40, -10)
			LevelKit.crumbleBridge(k, 120, -30)
			LevelKit.flat(k, 60)
		end,
	},
	-- Pieces from the rebuilt levels (v1.64).
	{
		name = "saw below",
		tier = 1,
		build = function(k)
			LevelKit.flat(k, 30)
			LevelKit.kicker(k, 45, 6)
			LevelKit.obstacle(k, 30, -20, { kind = "saw", hx = 9, spin = 4 })
			LevelKit.pit(k, 60, 60, -24)
			LevelKit.landing(k, 80, 40)
			LevelKit.flat(k, 50)
		end,
	},
	{
		name = "loop the loop",
		tier = 2,
		build = function(k)
			LevelKit.flat(k, 40)
			LevelKit.loop(k, 13)
			LevelKit.loop(k, 15)
			LevelKit.flat(k, 30)
		end,
	},
	{
		name = "first discs",
		tier = 2,
		fussy = true,
		still = true,
		build = function(k)
			LevelKit.flat(k, 50)
			LevelKit.discSteps(k, 2)
			LevelKit.flat(k, 50)
		end,
	},
	{
		name = "piston stairs",
		tier = 3,
		fussy = true,
		build = function(k)
			LevelKit.flat(k, 40)
			for i = 0, 2 do
				LevelKit.platform(k, 4 + i * 84, -20 - i * 21, 76, 0, 6, 2.6, i * 0.33)
			end
			LevelKit.pit(k, 260, 130, -82)
			LevelKit.flat(k, 60)
		end,
	},
	{
		name = "disc steps",
		tier = 3,
		fussy = true,
		build = function(k)
			LevelKit.flat(k, 60)
			LevelKit.discSteps(k, 3, { step = 33, drop = 18, top = 0, bob = 3 })
			LevelKit.flat(k, 60)
		end,
	},
	{
		name = "spiked gate",
		tier = 3,
		fussy = true,
		build = function(k)
			LevelKit.flat(k, 70)
			LevelKit.giver(k, -20)
			LevelKit.kicker(k, 45, 8)
			LevelKit.rotor(k, 38, -2, 12.5, 4, -0.8, { spiked = true })
			LevelKit.pit(k, 80, 60, -28)
			LevelKit.landing(k, 100, 46)
			LevelKit.flat(k, 90)
		end,
	},
	{
		name = "sliding cubes",
		tier = 4,
		fussy = true,
		build = function(k)
			LevelKit.flat(k, 170)
			for i = 0, 2 do
				local x = 15.5 + i * 31
				LevelKit.rotor(k, x, -5.5 - 18 * i, 7, 4, -0.5, {
					angle = 0.5 * x / 75,
					motion = { dx = 5, dy = 0, period = 3, phase = i * 0.5 },
				})
			end
			LevelKit.pit(k, 98, 80, -56)
			LevelKit.flat(k, 70)
		end,
	},
	{
		name = "wild discs",
		tier = 5,
		fussy = true,
		build = function(k)
			LevelKit.flat(k, 60)
			LevelKit.discSteps(k, 4, { step = 33, drop = 18, top = 0, sway = 4, bob = 3 })
			LevelKit.flat(k, 60)
		end,
	},
	{
		name = "saw wall",
		tier = 5,
		fussy = true,
		build = function(k)
			LevelKit.flat(k, 80)
			LevelKit.sawWall(k, 95, { { up = 42, period = 3, phase = 0.3 }, { up = 80, period = 2.6, phase = 0.6 } })
			LevelKit.flat(k, 20)
			LevelKit.cliff(k, 8, 70, 34, 120, 60)
			LevelKit.flat(k, 50)
		end,
	},
	-- Big falls: a breather every few sections, with room for as many flips as you dare.
	-- Nothing in them can hurt you but your own landing.
	{
		name = "cliff dive",
		tier = 1,
		show = true,
		build = function(k)
			LevelKit.flat(k, 20)
			LevelKit.cliff(k, 7, 60, 34, 110, 55)
			LevelKit.flat(k, 40)
		end,
	},
	{
		name = "long fall",
		tier = 2,
		show = true,
		build = function(k)
			LevelKit.flat(k, 20)
			LevelKit.cliff(k, 7, 80, 80, 180, 90)
			LevelKit.flat(k, 40)
		end,
	},
	{
		name = "stepping falls",
		tier = 2,
		show = true,
		build = function(k)
			LevelKit.flat(k, 20)
			LevelKit.cliff(k, 6, 55, 26, 95, 46)
			LevelKit.flat(k, 40)
			LevelKit.cliff(k, 7, 65, 44, 130, 68)
			LevelKit.flat(k, 40)
		end,
	},
	{
		name = "moon fall",
		tier = 3,
		show = true,
		build = function(k)
			local x0 = k.x
			LevelKit.flat(k, 20)
			LevelKit.kicker(k, 45, 9)
			LevelKit.zone(k, 6, 110, -40, 70, 0.35)
			LevelKit.gap(k, 165, -60)
			LevelKit.landing(k, 190, 95)
			table.insert(k.cameraZones, { x0 = x0, x1 = k.x - 70, distance = 140, lower = 28 })
			LevelKit.flat(k, 40)
		end,
	},
	{
		name = "skydive",
		tier = 4,
		show = true,
		build = function(k)
			LevelKit.flat(k, 20)
			LevelKit.cliff(k, 8, 100, 95, 230, 115)
			LevelKit.flat(k, 50)
		end,
	},
} :: { Chunk }

for _, list in { InfiniteHard, InfiniteTricky, InfiniteGadgets } do
	for _, c in list do
		table.insert(Infinite.CHUNKS, c)
	end
end

-- What a section is mostly made of, from what it puts on the road.
local function familyOf(c: Chunk): string
	local k = LevelKit.new(0, 0)
	c.build(k)
	if #k.gadgets > 0 then
		return k.gadgets[1].kind
	elseif #k.circles > 0 then
		return "discs"
	elseif #k.rotors > 0 then
		return "cubes"
	elseif #k.crumbles > 0 then
		return "crumble"
	elseif #k.obstacles > 0 then
		return k.obstacles[1].kind
	elseif #k.movers > 0 then
		return "lifts"
	elseif #k.zones > 0 then
		return "float"
	elseif #k.loops > 0 then
		return "loops"
	elseif #k.curves > 0 then
		return "curves"
	end
	return if #k.spikes > 0 then "spikes" else "jumps"
end
for _, c in Infinite.CHUNKS do
	c.family = familyOf(c)
end

-- Tiny deterministic RNG (same numbers on client and server, no Roblox Random needed).
local function rng(seed: number): () -> number
	local state = math.floor(seed) % 2147483647
	if state <= 0 then
		state += 2147483646
	end
	return function(): number
		state = (state * 48271) % 2147483647
		return state / 2147483647
	end
end

-- How hard a section you reach on so many points is: the tier it is most likely to come
-- from. Straight lines between these. 28 is levels 21-30, 70 the hardest daily levels.
Infinite.CURVE = {
	{ score = 0, d = 1 },
	{ score = 6, d = 2.4 },
	{ score = 15, d = 3.9 },
	{ score = 28, d = 5 },
	{ score = 48, d = 5.8 },
	{ score = 70, d = 6.4 },
}

function Infinite.difficultyForScore(score: number): number
	local from = Infinite.CURVE[1]
	for _, to in Infinite.CURVE do
		if score < to.score then
			return from.d + (to.d - from.d) * math.max(0, score - from.score) / (to.score - from.score)
		end
		from = to
	end
	return from.d
end

-- Fixed-length test courses: section `i` is as hard as one you reach on 2 points a section.
function Infinite.difficulty(i: number): number
	return Infinite.difficultyForScore(i * 2)
end

-- How many shards sections hand out goes by a curve of its own, so making the course
-- harder doesn't change what a run pays.
local function shardRichness(score: number): number
	return 1 + 3.2 * (1 - math.exp(-math.max(0, score) / 38))
end

local function weight(chunk: Chunk, d: number): number
	local off = chunk.tier - d
	return math.exp(-off * off / 0.45) * (chunk.often or 1)
end

-- What keeps a long run fresh. A section never comes back within NO_REPEAT others, one of
-- the same kind as the last is rare, and it goes in waves: harder and harder, then a big
-- fall to breathe and flip in.
Infinite.NO_REPEAT = 7
Infinite.SHOW_EVERY = 5
local SAME_KIND = 0.12
local WAVE = { -0.3, 0, 0.25, 0.5 } -- added to how hard the sections after a big fall are

export type Placed = { x: number, name: string, points: number }

-- Builds an infinite course a page at a time. The same seed and the same sequence of
-- addPage scores always give the same course, so the server (which decides the score)
-- and the client (told the score for each page) build identical tracks.
export type Generator = {
	rand: () -> number,
	kit: LevelKit.Kit,
	def: Types.LevelDef,
	recent: { Chunk }, -- the last few sections, newest last
	sinceShow: number, -- sections since the last big fall
	runOut: number,
	cut: number, -- road trimmed off the end of the last section
	afterPhase: boolean,
	layout: { Placed },
	pages: { number }, -- x where each page starts
}

-- Shards placed before a section, for a rider on `score`: none at first, up to 4 later.
local function shardCount(rand: () -> number, score: number): number
	local n = (shardRichness(score) - 1) * 1.3 + rand() * 0.8 - 0.3
	return math.clamp(math.floor(n), 0, 4)
end

-- Getting past a section is worth 2 (easy) up to 7 (the hardest).
function Infinite.sectionPoints(chunk: Chunk): number
	return chunk.tier + 1
end

-- Cuts the empty road at the end of a section down to `keep` studs, so the next one comes
-- sooner. Never closer than CLEAR to a hazard: one phase has to cover hazards that are
-- close together, so two sections' hazards must not run into one group. Returns how much
-- it cut.
local CLEAR = 75
local function trimTail(k: Kit, keep: number): number
	local piece = k.piece
	local last, before = piece[#piece], piece[#piece - 1]
	if not before or last.y ~= before.y then
		return 0
	end
	local x = before.x + keep
	local function clear(at: number, reach: number)
		x = math.max(x, at + reach + CLEAR)
	end
	for _, sp in k.spikes do
		clear(sp.x, sp.w / 2)
	end
	for _, o in k.obstacles do
		local reach = math.max(o.hx, o.hy) * 1.42
		clear(o.x, reach + (if o.motion then math.abs(o.motion.dx) else 0) + (if o.orbit then o.orbit.r else 0))
	end
	for _, r in k.rotors do
		clear(r.x, r.radius + (if r.motion then math.abs(r.motion.dx) else 0))
	end
	local cut = math.max(0, last.x - x)
	last.x -= cut
	k.x = last.x
	return cut
end

-- `d`: how hard, `score`: what the shards go by.
local function addSection(gen: Generator, d: number, score: number)
	local k = gen.kit
	local rand = gen.rand
	-- Between sections: a run-up (longer after a phase section, so phase speed has worn off
	-- before the next jump). Shards sit on the run-up. The course may wander as far up or
	-- down as it likes: everything around it moves with the camera.
	local shards = shardCount(rand, score)
	local runOut = math.max(gen.runOut, 10 + shards * 8)
	local total = 0
	local pool: { Chunk } = {}
	local weights: { number } = {}
	-- The first few sections are left alone: they're the gentle start.
	local isShow = gen.sinceShow >= Infinite.SHOW_EVERY - 1 and not gen.afterPhase
	local aim = d + (if d > 1.5 and not isShow then WAVE[math.min(gen.sinceShow + 1, #WAVE)] else 0)
	local before = gen.recent[#gen.recent]
	local function collect(fresh: boolean)
		for _, c in Infinite.CHUNKS do
			local fits = not fresh or ((c.show == true) == isShow and not table.find(gen.recent, c))
			if fits and c ~= before and not (c.fussy and gen.afterPhase) then
				-- Falls get bigger with the score too, but not as strictly.
				local w = if isShow then math.exp(-((c.tier - math.min(d, 4)) ^ 2) / 2) else weight(c, aim)
				if before and c.family == before.family and not isShow then
					w *= SAME_KIND
				end
				table.insert(pool, c)
				table.insert(weights, w)
				total += w
			end
		end
	end
	collect(true)
	if #pool == 0 then
		collect(false) -- only with a cut-down list of sections (tests)
	end
	local r = rand() * total
	local chosen = pool[#pool]
	for j, c in pool do
		r -= weights[j]
		if r <= 0 then
			chosen = c
			break
		end
	end
	-- Sections that need timing get the full stretch of road to time them on.
	if chosen.fussy and not chosen.still then
		runOut = math.max(runOut, 30) + gen.cut
	end
	LevelKit.flat(k, runOut)
	for i = 1, shards do
		LevelKit.shard(k, -runOut + 2 + i * 8)
	end
	table.insert(gen.layout, { x = k.x, name = chosen.name, points = Infinite.sectionPoints(chosen) })
	local giversBefore = #k.givers
	chosen.build(k)
	table.insert(gen.recent, chosen)
	if #gen.recent > Infinite.NO_REPEAT then
		table.remove(gen.recent, 1)
	end
	gen.sinceShow = if chosen.show then 0 else gen.sinceShow + 1
	gen.afterPhase = #k.givers > giversBefore and not chosen.settled
	-- The further in, the less empty road between one section and the next.
	local busy = math.clamp((d - 1) / 3, 0, 1)
	gen.cut = 0
	if gen.afterPhase then
		gen.runOut = 75
	else
		gen.runOut = 25 - 13 * busy
		gen.cut = trimTail(k, 45 - 15 * busy)
	end
end

-- A new generator with just the opening stretch built.
function Infinite.newGenerator(seed: number): Generator
	local k = LevelKit.new(-40, 0)
	LevelKit.flat(k, 100)
	LevelKit.hint(k, 0, "INFINITE: flips score the points. Chain them!")
	LevelKit.flat(k, 40)
	-- The def shares the kit's lists, so sections added later show up in it.
	local def: Types.LevelDef = {
		id = Infinite.ID,
		name = Infinite.NAME,
		startX = 0,
		pieces = k.pieces,
		spikes = k.spikes,
		givers = k.givers,
		finishX = math.huge,
		killY = -math.huge,
		fallDepth = Infinite.FALL_DEPTH,
		hints = k.hints,
		movers = k.movers,
		obstacles = k.obstacles,
		boosts = k.boosts,
		arrows = k.arrows,
		shards = k.shards,
		rotors = k.rotors,
		pits = k.pits,
		loops = k.loops,
		circles = k.circles,
		curves = k.curves,
		zones = k.zones,
		crumbles = k.crumbles,
		gadgets = k.gadgets,
		cameraZones = k.cameraZones,
	}
	return {
		rand = rng(seed),
		kit = k,
		def = def,
		recent = {},
		sinceShow = 0,
		runOut = 30,
		cut = 0,
		afterPhase = false,
		layout = {},
		pages = {},
	}
end

-- Append one page of sections for a rider on `score` who is just starting the page before
-- it. By the time they reach a new section they've scored everything in between, so each
-- one is as hard as that later score calls for (flips on the way come on top).
function Infinite.addPage(gen: Generator, score: number)
	local layout = gen.layout
	local expected = score
	for i = math.max(1, #layout - Infinite.PAGE_SECTIONS + 1), #layout do
		expected += layout[i].points
	end
	table.insert(gen.pages, gen.kit.x)
	for _ = 1, Infinite.PAGE_SECTIONS do
		addSection(gen, Infinite.difficultyForScore(expected), score)
		expected += layout[#layout].points
	end
end

-- The course of a run that is already under way: its seed, and the score each page after
-- the first two was added at.
function Infinite.rebuild(seed: number, scores: { number }): (Track.CompiledLevel, Generator)
	local gen = Infinite.newGenerator(seed)
	Infinite.addPage(gen, 0)
	Infinite.addPage(gen, 0)
	for _, score in scores do
		Infinite.addPage(gen, score)
	end
	return Track.compile(gen.def), gen
end

-- Start a live infinite course: the opening plus two pages at score 0.
function Infinite.newCourse(seed: number): (Track.CompiledLevel, Generator)
	return Infinite.rebuild(seed, {})
end

-- The stretch every infinite run opens with, on its own: what's behind the main menu, and
-- on screen until the server sends the run's seed.
function Infinite.opening(): Track.CompiledLevel
	return Track.compile(Infinite.newGenerator(0).def)
end

-- True once the bike has reached the last page: time to add the next one.
function Infinite.needsPage(gen: Generator, x: number): boolean
	return x >= gen.pages[#gen.pages]
end

-- Add a page to a live course and update its compiled level in place.
function Infinite.extend(level: Track.CompiledLevel, gen: Generator, score: number)
	Infinite.addPage(gen, score)
	local fresh = Track.compile(gen.def)
	level.segments = fresh.segments
	level.movers = fresh.movers
	level.curves = fresh.curves
	level.cells = fresh.cells
end

-- A fixed-length course (tests): `sections` sections whose difficulty climbs with the
-- section number, starting `skip` sections in, then a finish. Also returns where each
-- section starts.
function Infinite.generate(seed: number, sections: number?, skip: number?): (Types.LevelDef, { Placed })
	local gen = Infinite.newGenerator(seed)
	for i = 1, sections or 120 do
		local at = i - 1 + (skip or 0)
		addSection(gen, Infinite.difficulty(at), at * 2)
	end
	LevelKit.flat(gen.kit, 260)
	gen.def.finishX = gen.kit.x - 80
	return gen.def, gen.layout
end

-- Points for getting past `layout`'s sections with the bike's furthest x at `maxX`: a
-- section counts once the bike reaches the start of the next one. Also returns how many.
function Infinite.clearedPoints(layout: { Placed }, maxX: number): (number, number)
	local total, count = 0, 0
	for i = 1, #layout - 1 do
		if layout[i + 1].x > maxX then
			break
		end
		total += layout[i].points
		count += 1
	end
	return total, count
end

-- Points for distance: one per Config.Score.distanceMeters of furthest progress.
function Infinite.distancePoints(maxX: number): number
	local S = Config.Score
	return math.floor(math.max(0, maxX) / (S.distanceMeters * S.studsPerMeter))
end

-- Points for a run: flip points, plus points for every section you got past (more for
-- harder ones), plus distance points. `layout` is the course's section list (nil: flips
-- and distance only).
function Infinite.score(s: Types.BikeState, layout: { Placed }?): number
	local cleared = if layout then Infinite.clearedPoints(layout, s.maxX) else 0
	return s.score + cleared + Infinite.distancePoints(s.maxX)
end

-- Where the points of a run came from, for the end screen. The three kinds of points add
-- up to Infinite.score.
function Infinite.breakdown(s: Types.BikeState, layout: { Placed }?, previousBest: number): Types.InfiniteBreakdown
	local cleared, sections = 0, 0
	if layout then
		cleared, sections = Infinite.clearedPoints(layout, s.maxX)
	end
	return {
		flips = s.totalFlips,
		flipPoints = s.score,
		sections = sections,
		sectionPoints = cleared,
		meters = math.floor(math.max(0, s.maxX) / Config.Score.studsPerMeter),
		distancePoints = Infinite.distancePoints(s.maxX),
		previousBest = previousBest,
	}
end

function Infinite.isSeed(seed: unknown): boolean
	return typeof(seed) == "number" and seed % 1 == 0 and seed >= 1 and seed < 2147483647
end

return Infinite
