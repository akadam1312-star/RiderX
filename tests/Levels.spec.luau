--!strict
-- Every level must be finishable by the bot through the real simulation.

local Bot = require("./helpers/Bot")
local LevelRegistry = require("../src/shared/LevelRegistry")
local Track = require("../src/shared/Track")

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
end
if #failed > 0 then
	error(`not finishable: {table.concat(failed, ", ")}`, 0)
end

-- Levels with spinning/moving hazards are meant to need phasing: without it the bot
-- must not get through, however it times its throttle.
for _, id in LevelRegistry.ORDER do
	local level = LevelRegistry.get(id) :: Track.CompiledLevel
	if level.def.obstacles then
		local r = Bot.solve(level, 0, 40, false)
		if r.state.status == "finished" then
			error(`{id} can be finished without phasing`, 0)
		end
	end
end
print("  hazard levels need phase: ok")
