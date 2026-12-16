--!strict
-- Infinite mode: a long random course stitched together from short sections, most of
-- them simplified bits of the normal levels plus a few harder ones made just for this
-- mode. The course comes from a seed, so the server and the client build exactly the
-- same one. Early sections are mostly the easy ones; the further you get, the more
-- likely the hard ones are. No timer: you score flip points plus distance.

local LevelKit = require("./LevelKit")
local Track = require("./Track")
local Types = require("./Types")

type Kit = LevelKit.Kit

export type Chunk = {
	name: string,
	tier: number, -- 1 easy (levels 1-3) .. 3 hard (levels 7-10), 4 infinite-only
	drops: boolean?, -- ends far lower than it starts; skipped when the course is already low
	-- Needs normal speed going in (moving platforms, bridges, peaks): never placed right
	-- after a phase section, where you can still be going at phase speed.
	fussy: boolean?,
	build: (Kit) -> (),
}

local Infinite = {}

Infinite.ID = "infinite"
Infinite.NAME = "Infinite"
Infinite.SECTIONS = 120
-- Falling this far below the last ground you touched ends the run (there is no fixed
-- floor, because the course wanders up and down).
Infinite.FALL_DEPTH = 200
Infinite.DISTANCE_PER_POINT = 50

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
			LevelKit.kicker(k, 30, 6)
			LevelKit.spikes(k, 14, 3)
			LevelKit.flat(k, 70)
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
			LevelKit.kicker(k, 50, 18)
			LevelKit.gap(k, 70, -5)
			LevelKit.landing(k, 70, 45)
			LevelKit.flat(k, 50)
		end,
	},
	{
		name = "double hop",
		tier = 1,
		fussy = true,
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
		tier = 2,
		fussy = true,
		build = function(k)
			LevelKit.flat(k, 40)
			LevelKit.peak(k, 30, 60)
			LevelKit.flat(k, 45)
			LevelKit.peak(k, 30, 60)
			LevelKit.flat(k, 50)
		end,
	},
	{
		name = "steep peak",
		tier = 1,
		build = function(k)
			LevelKit.flat(k, 40)
			LevelKit.peak(k, 30, 60)
			LevelKit.flat(k, 50)
		end,
	},
	{
		name = "spin bar",
		tier = 2,
		build = function(k)
			LevelKit.flat(k, 50)
			LevelKit.spinBar(k, 50, 9, 17, 1.1)
			LevelKit.flat(k, 110)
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
			LevelKit.kicker(k, 55, 22)
			LevelKit.gap(k, 85, -15)
			LevelKit.landing(k, 80, 50)
			LevelKit.flat(k, 50)
		end,
	},
	-- Tier 3: pistons and turning squares (levels 6-10).
	{
		name = "pistons",
		tier = 3,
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
			LevelKit.flat(k, 60)
			LevelKit.rotorBridge(k, 5, { spin = 0.5 })
			LevelKit.flat(k, 80)
		end,
	},
	{
		name = "triangles",
		tier = 3,
		fussy = true,
		build = function(k)
			LevelKit.hill(k, 120, -30)
			LevelKit.flat(k, 60)
			LevelKit.rotorBridge(k, 6, { sides = 3, spin = 0.5, gap = 11 })
			LevelKit.flat(k, 80)
		end,
	},
	{
		name = "spiked square",
		tier = 3,
		build = function(k)
			LevelKit.flat(k, 70)
			LevelKit.giver(k, -25)
			LevelKit.rotorBridge(k, 6, { spiked = { 3 } })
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
		tier = 3,
		drops = true,
		build = function(k)
			LevelKit.flat(k, 80)
			LevelKit.peak(k, 34, 100, 120)
			LevelKit.flat(k, 50)
		end,
	},
	-- Tier 4: harder sections that only show up in infinite.
	{
		name = "bar pair",
		tier = 4,
		build = function(k)
			LevelKit.flat(k, 60)
			LevelKit.spinBar(k, 40, 9, 17, 1.3)
			LevelKit.spinBar(k, 170, 9, 17, -1.3, 1)
			LevelKit.flat(k, 240)
		end,
	},
	{
		name = "spiked pair",
		tier = 4,
		build = function(k)
			LevelKit.flat(k, 70)
			LevelKit.giver(k, -25)
			LevelKit.rotorBridge(k, 7, { spiked = { 3, 4 }, spin = 0.5 })
			LevelKit.flat(k, 130)
		end,
	},
	{
		name = "fast squares",
		tier = 4,
		fussy = true,
		build = function(k)
			LevelKit.hill(k, 120, -30)
			LevelKit.flat(k, 60)
			LevelKit.rotorBridge(k, 7, { spin = 0.8 })
			LevelKit.flat(k, 100)
		end,
	},
	{
		name = "spiked triangles",
		tier = 4,
		build = function(k)
			LevelKit.flat(k, 70)
			LevelKit.giver(k, -25)
			LevelKit.rotorBridge(k, 6, { sides = 3, spin = 0.6, gap = 12, spiked = { 2, 5 } })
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
		tier = 4,
		build = function(k)
			LevelKit.flat(k, 40)
			LevelKit.giver(k, 10)
			saw(k, 40, 5, 1.2, 0, 4)
			saw(k, 65, 5, 1.2, 0.33, 4)
			saw(k, 90, 5, 1.2, 0.66, 4)
			LevelKit.flat(k, 140)
		end,
	},
} :: { Chunk }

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

-- How hard the course is around section `i`: 1 at the start, approaching 4.2.
function Infinite.difficulty(i: number): number
	return 1 + 3.2 * (1 - math.exp(-i / 30))
end

local function weight(chunk: Chunk, d: number): number
	local off = chunk.tier - d
	return math.exp(-off * off / 0.7)
end

export type Placed = { x: number, name: string }

-- Build the course for `seed`. `sections` defaults to Infinite.SECTIONS. `skip` starts
-- the difficulty that many sections in (tests use it to try the hard end on a short
-- course). Also returns where each section starts (for tests and debugging).
function Infinite.generate(seed: number, sections: number?, skip: number?): (Types.LevelDef, { Placed })
	local count = sections or Infinite.SECTIONS
	local rand = rng(seed)
	local k = LevelKit.new(-40, 0)
	LevelKit.flat(k, 100)
	LevelKit.hint(k, 0, "INFINITE: flips score the points. Chain them!")
	LevelKit.flat(k, 40)
	local last: Chunk? = nil
	local layout: { Placed } = {}
	local runOut = 30
	local afterPhase = false
	for i = 1, count do
		-- Between sections: a run-up (longer after a phase section, so phase speed has
		-- worn off before the next jump), and a slope back toward height 0 so the course
		-- doesn't wander off forever.
		if math.abs(k.y) > 70 then
			LevelKit.flat(k, 30)
			LevelKit.hill(k, 140, math.clamp(-k.y * 0.7, -50, 40))
		end
		LevelKit.flat(k, runOut)
		local d = Infinite.difficulty(i - 1 + (skip or 0))
		local total = 0
		local pool: { Chunk } = {}
		local weights: { number } = {}
		for _, c in Infinite.CHUNKS do
			if c ~= last and not (c.drops and k.y < -90) and not (c.fussy and afterPhase) then
				local w = weight(c, d)
				table.insert(pool, c)
				table.insert(weights, w)
				total += w
			end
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
		table.insert(layout, { x = k.x, name = chosen.name })
		local giversBefore = #k.givers
		chosen.build(k)
		last = chosen
		afterPhase = #k.givers > giversBefore
		runOut = if afterPhase then 120 else 30
	end
	LevelKit.flat(k, 260)
	local def = LevelKit.build(k, Infinite.ID, Infinite.NAME, -80)
	def.killY = -math.huge
	def.fallDepth = Infinite.FALL_DEPTH
	return def, layout
end

function Infinite.compile(seed: number, sections: number?): Track.CompiledLevel
	local def = Infinite.generate(seed, sections)
	return Track.compile(def)
end

-- Points for a run: flip points (the main thing) plus a trickle for distance, one per
-- DISTANCE_PER_POINT studs.
function Infinite.score(s: Types.BikeState, startX: number?): number
	local dist = math.max(0, s.maxX - (startX or -40))
	return s.score + math.floor(dist / Infinite.DISTANCE_PER_POINT)
end

function Infinite.isSeed(seed: unknown): boolean
	return typeof(seed) == "number" and seed % 1 == 0 and seed >= 1 and seed < 2147483647
end

return Infinite
