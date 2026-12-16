--!strict
-- Every level must be finishable by the bot through the real simulation, picking up
-- every shard on the way.

local Bot = require("./helpers/Bot")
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
-- get through, however it times its throttle.
for _, id in LevelRegistry.ORDER do
	local level = LevelRegistry.get(id) :: Track.CompiledLevel
	if hasSpinners(level.def) then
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

-- Fair phasing: hazards close together (less than 100 studs apart) form one group that
-- a single phase has to cover. Keep every group short, so a phase started a bit early
-- or at lower speed still clears it, and nothing deadly sits right where it runs out.
local MAX_GROUP = 90
for _, id in LevelRegistry.ORDER do
	local def = (LevelRegistry.get(id) :: Track.CompiledLevel).def
	local spans: { { number } } = {}
	for _, sp in def.spikes do
		table.insert(spans, { sp.x - sp.w / 2, sp.x + sp.w / 2 })
	end
	for _, o in def.obstacles or {} do
		local reach = math.max(o.hx, o.hy) * (if o.spin then 1.42 else 1)
			+ (if o.motion then math.abs(o.motion.dx) else 0)
		table.insert(spans, { o.x - reach, o.x + reach })
	end
	for _, r in def.rotors or {} do
		if r.spiked then
			local reach = r.radius + (if r.motion then math.abs(r.motion.dx) else 0)
			table.insert(spans, { r.x - reach, r.x + reach })
		end
	end
	table.sort(spans, function(a, b)
		return a[1] < b[1]
	end)
	local start, finish = nil :: number?, -math.huge
	local function close()
		if start and finish - start > MAX_GROUP then
			error(`{id}: hazards from x={math.floor(start)} to {math.floor(finish)} are too long for one phase`, 0)
		end
	end
	for _, s in spans do
		if start == nil or s[1] - finish >= 100 then
			close()
			start = s[1]
		end
		finish = math.max(finish, s[2])
	end
	close()
end
print("  hazard groups fit in one phase: ok")
