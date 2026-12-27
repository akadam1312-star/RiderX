--!strict
-- Every level must be finishable by the bot through the real simulation, picking up
-- every shard on the way.

local BikeSim = require("../src/shared/BikeSim")
local Bot = require("./helpers/Bot")
local Config = require("../src/shared/Config")
local Fairness = require("./helpers/Fairness")
local LevelRegistry = require("../src/shared/LevelRegistry")
local Stars = require("../src/shared/Stars")
local Track = require("../src/shared/Track")
local Types = require("../src/shared/Types")

print("Levels")

-- Tutorial, then levels 1 to 30 in order, each named after its number.
assert(#LevelRegistry.ORDER == 31, `expected the tutorial and 30 levels, got {#LevelRegistry.ORDER}`)
for i, id in LevelRegistry.ORDER do
	if i > 1 then
		local n = i - 1
		assert(id == string.format("level%02d", n), `play order: {id} is at place {n}`)
		local name = (LevelRegistry.get(id) :: Track.CompiledLevel).def.name
		assert(string.find(name, `Level {n}: `, 1, true) == 1, `{id} is named "{name}"`)
	end
end

-- The bot takes the first landing that survives, so the kinder the landing rule, the
-- sloppier it lands and the fewer perfect landings it gets. The star thresholds were set
-- with it aiming within this much, so it plans with that; its run is then replayed and
-- rated under the game's real rule.
local AIM = math.rad(50)
local function solveCarefully(level: Track.CompiledLevel): (Bot.Result, Types.BikeState)
	local real = Config.Score.landTolerance
	assert(real >= AIM, "landings are stricter than the star thresholds were set for")
	Config.Score.landTolerance = AIM
	local r = Bot.solve(level, 3, 120)
	Config.Score.landTolerance = real
	local s = BikeSim.newState(level)
	for i = 1, #r.inputs do
		BikeSim.step(s, tonumber(string.sub(r.inputs, i, i)) :: number, level)
	end
	return r, s
end

local failed = {}
for _, id in LevelRegistry.ORDER do
	local level = LevelRegistry.get(id) :: Track.CompiledLevel
	local r, s = solveCarefully(level)
	print(
		string.format(
			"  %-9s %-9s %-12s x=%5.0f/%-5.0f t=%5.1fs flips=%2d phased=%d coasts=%d",
			id,
			s.status,
			tostring(s.crashReason or ""),
			s.x,
			level.def.finishX,
			s.tick / 60,
			s.totalFlips,
			#s.passedSpikes,
			#r.coasts
		)
	)
	if s.status ~= "finished" then
		table.insert(failed, id)
	else
		-- 3 stars must be reachable: the bot's run (max 3 flips, flat out) earns them.
		local rate = Stars.rate(id, s.score, s.finishTick or s.tick)
		if rate.stars < 3 then
			table.insert(failed, `{id} ({rate.stars} stars, rating {rate.rating}/{Stars.thresholds(id).three})`)
		end
	end
	-- Every shard must sit on a line the bot actually rides.
	local shards = level.def.shards or {}
	if #shards == 0 or #s.shards ~= #shards then
		table.insert(failed, `{id} (shards {#s.shards}/{#shards})`)
	end
end
if #failed > 0 then
	error(`not finishable: {table.concat(failed, ", ")}`, 0)
end

local function hasSpinners(def: Types.LevelDef): boolean
	for _, o in def.obstacles or {} do
		if o.spin then
			return true
		end
	end
	for _, r in def.rotors or {} do
		if r.spiked then
			return true
		end
	end
	return false
end

-- Levels with spinning hazards are meant to need phasing: without it the bot must not
-- get through, however it times its throttle. These are different on purpose: the saws in
-- 14 and 25 mark the wrong way through a curve, and the other way round is always open;
-- the bars in 17 and 27 are there to be timed.
local RIDE_AROUND = { level14 = true, level17 = true, level25 = true, level27 = true }
for _, id in LevelRegistry.ORDER do
	local level = LevelRegistry.get(id) :: Track.CompiledLevel
	if hasSpinners(level.def) and not RIDE_AROUND[id] then
		local r = Bot.solve(level, 0, 40, false)
		if r.state.status == "finished" then
			error(`{id} can be finished without phasing`, 0)
		end
	end
end
print("  hazard levels need phase: ok")

-- A phase jump must really need the phase. Each one is tried on its own, starting on its
-- run-up: flat out (the furthest a normal jump goes), with any number of flips, it must
-- fall short without the marks, and be clearable with them.
local function clears(def: Types.LevelDef, bx: number, marks: { number }?): boolean
	local copy = table.clone(def)
	copy.boosts = marks
	copy.startX = bx - 190
	copy.finishX = bx + 400
	local level = Track.compile(copy)
	for flips = 3, 0, -1 do
		if Bot.run(level, flips, true, {}).state.status == "finished" then
			return true
		end
	end
	return false
end
-- The first one ever, in level 2, has a valley instead of a pit: without the phase you ride
-- through it. There the phase has to carry you right over.
local function fliesOver(def: Types.LevelDef, bx: number, farSide: number): boolean
	local level = Track.compile(def)
	local s = BikeSim.newState(level)
	while s.status == "running" and s.x < farSide and not (s.x > bx + 100 and s.grounded) do
		local phase = s.x > bx and s.x < bx + 5
		BikeSim.step(s, BikeSim.INPUT_PHASE * (if phase then 1 else 0) + (if s.grounded then BikeSim.INPUT_HOLD else 0), level)
	end
	return s.x >= farSide
end
for _, id in LevelRegistry.ORDER do
	local def = (LevelRegistry.get(id) :: Track.CompiledLevel).def
	for _, bx in def.boosts or {} do
		if id == "level02" then
			assert(clears(def, bx, nil), "level02: missing the phase jump must not end the run")
			assert(fliesOver(def, bx, bx + 28 + 45 + 140), "level02: the phase doesn't carry you over the valley")
			continue
		end
		if clears(def, bx, nil) then
			error(`{id}: the phase jump at x={math.floor(bx)} can be cleared without phasing`, 0)
		end
		if not clears(def, bx, { bx }) then
			error(`{id}: the phase jump at x={math.floor(bx)} can't be cleared with a phase`, 0)
		end
	end
end
print("  phase jumps need phase: ok")

-- Fair phasing: every hazard group must fit in one phase (see helpers/Fairness).
for _, id in LevelRegistry.ORDER do
	Fairness.check(id, (LevelRegistry.get(id) :: Track.CompiledLevel).def)
end
print("  hazard groups fit in one phase: ok")
