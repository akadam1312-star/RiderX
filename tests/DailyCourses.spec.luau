--!strict
-- Every version of every daily level: short, fair, beatable, 3 stars in reach, and not
-- something you get through by just holding the button. The hard bits have to matter: the
-- saws on the Tower's wall, the narrow gap in Domino.

local BikeSim = require("../src/shared/BikeSim")
local Bot = require("./helpers/Bot")
local DailyCourses = require("../src/shared/DailyCourses")
local DailyLevels = require("../src/shared/DailyLevels")
local Fairness = require("./helpers/Fairness")
local Stars = require("../src/shared/Stars")
local Track = require("../src/shared/Track")

print("DailyCourses")

local MAX_SECONDS = 25
Bot.reads = true

local function holdOnly(level: Track.CompiledLevel): string
	local s = BikeSim.newState(level)
	while s.status == "running" and s.tick < 3600 do
		BikeSim.step(s, BikeSim.INPUT_HOLD, level)
	end
	return s.status
end

local function check(e: DailyLevels.Entry, v: number)
	local id = DailyLevels.versionId(e, v)
	local name = `{e.key} {v}`
	local level = DailyLevels.course(id) :: Track.CompiledLevel

	-- The Chase's giant saw follows you all the way: it's meant to be outrun, not phased.
	local def = table.clone(level.def)
	local obstacles = {}
	for _, o in def.obstacles or {} do
		if o.motion == nil or math.abs(o.motion.dx) < 100 then
			table.insert(obstacles, o)
		end
	end
	def.obstacles = obstacles
	Fairness.check(name, def)

	-- The same course every time it's built, so the server and the client agree.
	local course = DailyCourses.find(e.key) :: DailyCourses.Level
	local again = DailyCourses.build(course, e.versions[v].seed, id)
	assert(#again.segments == #level.segments and again.def.finishX == level.def.finishX, `{name} isn't built the same twice`)

	assert(holdOnly(level) == "crashed", `{name} can be finished by holding the button`)

	local finished, best = 0, 0
	for _, run in { { 70, 0 }, { 75, 2 }, { 85, 0 }, { 300, 1 }, { 300, 2 }, { 300, 3 }, { 70, 3 } } do
		Bot.cruise = run[1]
		local s = Bot.run(level, run[2], true, {}).state
		if s.status == "finished" then
			finished += 1
			assert(s.tick / 60 < MAX_SECONDS, `{name} is too long`)
			best = math.max(best, Stars.rate(id, s.score, s.tick).stars)
		end
	end
	Bot.cruise = nil
	print(`  {name}: {finished} of 7 rides finish, best {best} stars`)
	assert(finished >= 2, `{name}: hardly any ride gets through`)
	assert(best == 3, `{name}: a very good run isn't 3 stars`)
end

for _, e in DailyLevels.LEVELS do
	for v in e.versions do
		check(e, v)
	end
end

-- Climbing the Tower's wall without waiting for a saw is death, at any pace.
local tower = DailyLevels.LEVELS[#DailyLevels.LEVELS]
assert(tower.key == "tower")
for v in tower.versions do
	for _, cruise in { 55, 70, 85, 200 } do
		Bot.cruise = cruise
		Bot.late = function(): number
			return -1000 -- never waits
		end
		local s = Bot.run(DailyLevels.course(DailyLevels.versionId(tower, v)) :: Track.CompiledLevel, 0, true, {}).state
		Bot.late = nil
		assert(s.crashReason == "Sawed", `the wall of version {v} can be climbed blind at {cruise}`)
	end
end
Bot.cruise = nil
