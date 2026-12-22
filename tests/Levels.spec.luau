--!strict
-- Every level must be finishable by the bot through the real simulation, picking up
-- every shard on the way.

local Bot = require("./helpers/Bot")
local Fairness = require("./helpers/Fairness")
local LevelRegistry = require("../src/shared/LevelRegistry")
local Track = require("../src/shared/Track")
local Types = require("../src/shared/Types")

print("Levels")
local failed = {}
for _, id in LevelRegistry.ORDER do
	local level = LevelRegistry.get(id) :: Track.CompiledLevel
	local r = Bot.solve(level, 3, 120)
	local s = r.state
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
-- get through, however it times its throttle. Level 14's saw is different on purpose: it
-- fills the middle of a bowl, and riding the curl round it is the way through.
local RIDE_AROUND = { level14 = true }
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

-- A phase jump must really need the phase: with the marks removed the bot never phases
-- on those run-ups, and it must not make it.
for _, id in LevelRegistry.ORDER do
	local def = (LevelRegistry.get(id) :: Track.CompiledLevel).def
	if def.boosts then
		local copy = table.clone(def)
		copy.boosts = nil
		local r = Bot.solve(Track.compile(copy), 3, 40)
		if r.state.status == "finished" then
			error(`{id}: the phase jump can be cleared without phasing`, 0)
		end
	end
end
print("  phase jumps need phase: ok")

-- Fair phasing: every hazard group must fit in one phase (see helpers/Fairness).
for _, id in LevelRegistry.ORDER do
	Fairness.check(id, (LevelRegistry.get(id) :: Track.CompiledLevel).def)
end
print("  hazard groups fit in one phase: ok")
