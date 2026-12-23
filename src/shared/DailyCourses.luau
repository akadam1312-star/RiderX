--!strict
-- Builds daily level courses. Every level is one idea with a few numbers left open; a
-- version's seed fills those in, the same on the server and every client. Seed 0 is the
-- level as it was designed.

local Track = require("./Track")
local Types = require("./Types")

export type Pick = (number, number, number) -> number
export type Level = { key: string, name: string, tip: string, build: (Pick) -> Types.LevelDef }

local DailyCourses = {}

DailyCourses.LEVELS = {
	require("./Levels/Daily/GreenLight"),
	require("./Levels/Daily/Crossroads"),
	require("./Levels/Daily/Geysers"),
	require("./Levels/Daily/HeavyLight"),
	require("./Levels/Daily/Domino"),
	require("./Levels/Daily/SawLoops"),
	require("./Levels/Daily/Chase"),
	require("./Levels/Daily/Tower"),
} :: { Level }

function DailyCourses.find(key: string): Level?
	for _, level in DailyCourses.LEVELS do
		if level.key == key then
			return level
		end
	end
	return nil
end

function DailyCourses.build(level: Level, seed: number, id: string): Track.CompiledLevel
	local state = (seed * 7919 + 104729) % 2147483647
	local function pick(designed: number, lo: number, hi: number): number
		if seed == 0 then
			return designed
		end
		state = (state * 48271) % 2147483647
		-- Rounded, so the server and the client can't differ in the last digits.
		return math.floor((lo + (hi - lo) * state / 2147483647) * 100 + 0.5) / 100
	end
	local def = level.build(pick)
	def.id = id
	return Track.compile(def)
end

return DailyCourses
