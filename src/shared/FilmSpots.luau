--!strict
-- Where a filming run can start instead of at the start line: just before any tricky part
-- of a level, on an infinite road that opens with the section you want, or a moment before
-- your last crash. The server decides the state a run starts in (server/FilmService); the
-- client uses the same lists for its buttons. Pure; no Roblox APIs.

local BikeSim = require("./BikeSim")
local Config = require("./Config")
local Infinite = require("./Infinite")
local LevelKit = require("./LevelKit")
local Track = require("./Track")
local Types = require("./Types")

export type Part = {
	name: string,
	x0: number, -- from the first hazard...
	x1: number, -- ...to the last
	start: number, -- where the ride is put
}

local FilmSpots = {}

FilmSpots.RUN_UP = 120 -- studs of road before the part
FilmSpots.SPEED = 65 -- how fast you're going there
FilmSpots.BEFORE_CRASH = 180 -- ticks
FilmSpots.KEEP = 600 -- ticks before a crash worth remembering
FilmSpots.EVERY = 12 -- remember a state this often

local SAME_PART = 60 -- hazards closer together than this are one part
local MIN_RUN_UP = 30
local CLEAR = 14 -- studs past the part before
local MAX_SLOPE = 0.5
local TEST_TICKS = 24 -- a start has to survive at least this long

type Item = { x0: number, x1: number, name: string, rank: number }

-- Everything on a level that can go wrong. The highest rank gives a part its name.
local function itemsOf(level: Track.CompiledLevel): { Item }
	local def = level.def
	local items: { Item } = {}
	local function add(name: string, rank: number, x0: number, x1: number)
		table.insert(items, { x0 = x0, x1 = x1, name = name, rank = rank })
	end
	for i = 2, #level.segments do
		local a, b = level.segments[i - 1], level.segments[i]
		if b.x0 - a.x1 > 1 then
			add("JUMP", 1, a.x1, b.x0)
		end
	end
	for _, m in level.movers do
		local dx = math.abs(m.def.motion.dx)
		add("MOVING ROAD", 3, m.minX - dx, m.maxX + dx)
	end
	for _, sp in def.spikes do
		add("SPIKES", 2, sp.x - sp.w / 2, sp.x + sp.w / 2)
	end
	for _, o in def.obstacles or {} do
		local reach = math.max(o.hx, o.hy)
			+ (if o.motion then math.abs(o.motion.dx) else 0)
			+ (if o.orbit then o.orbit.r else 0)
		if o.kind == "saw" then
			add("SAWS", 8, o.x - reach, o.x + reach)
		elseif o.kind == "bar" then
			add("SPINNING BAR", 7, o.x - reach, o.x + reach)
		else
			add("SPIKED BLOCKS", 6, o.x - reach, o.x + reach)
		end
	end
	for _, r in def.rotors or {} do
		local reach = r.radius + (if r.motion then math.abs(r.motion.dx) else 0)
		local shape = if r.sides == 3 then "TRIANGLES" else "CUBES"
		add(if r.spiked then `SPIKED {shape}` else shape, if r.spiked then 9 else 5, r.x - reach, r.x + reach)
	end
	for _, l in def.loops or {} do
		add(if l.exit then "OPEN LOOP" else "LOOP", 10, l.x - l.r, l.x + l.r)
	end
	for _, c in def.circles or {} do
		local reach = c.r + (if c.motion then math.abs(c.motion.dx) else 0)
		add("DISCS", 10, c.x - reach, c.x + reach)
	end
	for _, c in level.curves do
		add("CURVES", 9, c.minX, c.maxX)
	end
	for _, z in def.zones or {} do
		add("GRAVITY ZONE", 9, z.x0, z.x1)
	end
	for _, c in def.crumbles or {} do
		add("CRUMBLING ROAD", 4, c.x0, c.x1)
	end
	for _, g in def.gadgets or {} do
		if g.kind == "cannon" then
			add("CANNON", 10, g.x - Config.Gadget.cannonCatch, g.x + Config.Gadget.cannonCatch)
		elseif g.kind == "rope" then
			add("ROPE", 10, g.x - g.reach, g.x + g.reach)
		elseif g.kind == "bouncer" then
			add("TRAMPOLINE", 10, g.x0, g.x1)
		elseif g.kind == "booster" then
			add("BOOST", 4, g.x0, g.x1)
		elseif g.kind == "portal" then
			add("PORTAL", 10, g.x - g.r, math.max(g.x + g.r, g.toX))
		elseif g.kind == "chaser" then
			add("GIANT SAW", 11, g.x, g.x1)
		end
	end
	table.sort(items, function(a: Item, b: Item): boolean
		return if a.x0 == b.x0 then a.rank > b.rank else a.x0 < b.x0
	end)
	return items
end

-- Riding along the ground at `x`, with a full phase meter.
function FilmSpots.place(level: Track.CompiledLevel, x: number, speed: number): Types.BikeState?
	local y, angle = Track.restPose(level, x, 0)
	if not y then
		return nil
	end
	local s = BikeSim.newState(level)
	s.x, s.y, s.angle = x, y, angle
	s.speed = speed
	s.vx, s.vy = speed * math.cos(angle), speed * math.sin(angle)
	s.maxX = x
	s.lastGroundY = y
	s.meter = 1
	-- Moving things stand about where they'd be if you had ridden here.
	s.tick = math.max(0, math.floor((x - level.def.startX) / FilmSpots.SPEED * Config.TICK_RATE))
	return s
end

local function isGood(level: Track.CompiledLevel, x: number): boolean
	for dx = -6, 6, 3 do
		-- Only plain road, nothing that moves or crumbles.
		local found = false
		for _, seg in level.segments do
			if x + dx >= seg.x0 and x + dx <= seg.x1 then
				found = math.abs(seg.slope) < MAX_SLOPE
				break
			end
		end
		if not found then
			return false
		end
	end
	for _, input in { 0, BikeSim.INPUT_HOLD } do
		local s = FilmSpots.place(level, x, FilmSpots.SPEED)
		if not s then
			return false
		end
		for _ = 1, TEST_TICKS do
			BikeSim.step(s, input, level)
		end
		if s.status ~= "running" then
			return false
		end
	end
	return true
end

-- The best place to start between lo and hi, closest to `want`.
local function findStart(level: Track.CompiledLevel, want: number, lo: number, hi: number): number?
	for off = 0, hi - lo, 4 do
		for _, x in { want - off, want + off } do
			if x >= lo and x <= hi and isGood(level, x) then
				return x
			end
		end
	end
	return nil
end

local partsOf: { [string]: { Part } } = {}

-- The tricky parts of a level, in order. None for infinite (see `sections`) or for levels
-- with checkpoints (the tutorial), where a crash doesn't end the run anyway.
function FilmSpots.parts(level: Track.CompiledLevel): { Part }
	local def = level.def
	if def.id == Infinite.ID or def.checkpoints then
		return {}
	end
	local known = partsOf[def.id]
	if known then
		return known
	end
	local parts: { Part } = {}
	local rank = 0
	for _, item in itemsOf(level) do
		local last = parts[#parts]
		local start: number? = nil
		if not last or item.x0 - last.x1 > SAME_PART then
			local lo = if last then last.x1 + CLEAR else def.startX
			local hi = item.x0 - MIN_RUN_UP
			start = findStart(level, math.clamp(item.x0 - FilmSpots.RUN_UP, lo, math.max(lo, hi)), lo, hi)
		end
		if start then
			table.insert(parts, { name = item.name, x0 = item.x0, x1 = item.x1, start = start })
			rank = item.rank
		elseif last then
			last.x1 = math.max(last.x1, item.x1)
			if item.rank > rank then
				last.name, rank = item.name, item.rank
			end
		end
	end
	partsOf[def.id] = parts
	return parts
end

-- Infinite: the sections a road can open with, easiest first, as indices into
-- Infinite.CHUNKS.
function FilmSpots.sections(): { number }
	local list = {}
	for i in Infinite.CHUNKS do
		table.insert(list, i)
	end
	table.sort(list, function(a: number, b: number): boolean
		local ta, tb = Infinite.CHUNKS[a].tier, Infinite.CHUNKS[b].tier
		return if ta == tb then a < b else ta < tb
	end)
	return list
end

-- The infinite road of `seed`, with section `section` put in front of it if there is one.
-- `pages`: the score each page after the first two was added at (as Infinite.rebuild).
function FilmSpots.course(seed: number, section: number?, pages: { number }): (Track.CompiledLevel, Infinite.Generator)
	local chunk = if section then Infinite.CHUNKS[section] else nil
	if not chunk then
		return Infinite.rebuild(seed, pages)
	end
	local gen = Infinite.newGenerator(seed)
	local k = gen.kit
	LevelKit.flat(k, 80)
	table.insert(gen.layout, { x = k.x, name = chunk.name, points = Infinite.sectionPoints(chunk) })
	chunk.build(k)
	table.insert(gen.recent, chunk)
	gen.afterPhase = true -- leave the long stretch of road after it, whatever it was
	gen.runOut = 75
	Infinite.addPage(gen, 0)
	Infinite.addPage(gen, 0)
	for _, score in pages do
		Infinite.addPage(gen, score)
	end
	return Track.compile(gen.def), gen
end

-- Where a run on a road that opens with a section starts.
function FilmSpots.beforeSection(level: Track.CompiledLevel, gen: Infinite.Generator): Types.BikeState?
	return FilmSpots.place(level, gen.layout[1].x - FilmSpots.RUN_UP, FilmSpots.SPEED)
end

-- Can a run start in this state? Only standing on the road with nothing going on.
function FilmSpots.isCalm(s: Types.BikeState): boolean
	return s.status == "running"
		and s.grounded
		and s.phaseTime <= 0
		and s.down == 0
		and s.loop == nil
		and s.circle == nil
		and s.curve == nil
		and s.gadget == nil
end

-- From calm states in the order they were ridden, the one to go back to after a crash in
-- `crashTick`: the last that leaves enough time, or else the first there is.
function FilmSpots.beforeCrash(states: { Types.BikeState }, crashTick: number): Types.BikeState?
	for i = #states, 1, -1 do
		if crashTick - states[i].tick >= FilmSpots.BEFORE_CRASH then
			return states[i]
		end
	end
	return states[1]
end

return FilmSpots
