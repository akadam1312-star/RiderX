--!strict
-- Compiled levels by id, in play order. Add new level modules here.

local DailyLevels = require("./DailyLevels")
local Track = require("./Track")
local Types = require("./Types")

local DEFS: { Types.LevelDef } = {
	require("./Levels/Tutorial"),
	require("./Levels/Level01"),
	require("./Levels/Level02"),
	require("./Levels/Level03"),
	require("./Levels/Level04"),
	require("./Levels/Level05"),
	require("./Levels/Level06"),
	require("./Levels/Level07"),
	require("./Levels/Level08"),
	require("./Levels/Level09"),
	require("./Levels/Level10"),
	require("./Levels/Level11"),
	require("./Levels/Level12"),
	require("./Levels/Level13"),
	require("./Levels/Level14"),
	require("./Levels/Level15"),
	require("./Levels/Level16"),
	require("./Levels/Level17"),
	require("./Levels/Level18"),
	require("./Levels/Level19"),
	require("./Levels/Level20"),
	require("./Levels/Level21"),
	require("./Levels/Level22"),
	require("./Levels/Level23"),
	require("./Levels/Level24"),
	require("./Levels/Level25"),
	require("./Levels/Level26"),
	require("./Levels/Level27"),
	require("./Levels/Level28"),
	require("./Levels/Level29"),
	require("./Levels/Level30"),
}

local LevelRegistry = {}

local compiled: { [string]: Track.CompiledLevel } = {}
local order: { string } = {}
for _, def in DEFS do
	assert(compiled[def.id] == nil, `duplicate level id {def.id}`)
	compiled[def.id] = Track.compile(def)
	table.insert(order, def.id)
end

LevelRegistry.DEFAULT_ID = order[1]
LevelRegistry.ORDER = order

-- A level by id. Daily levels are built when they're first asked for.
function LevelRegistry.get(id: string): Track.CompiledLevel?
	return compiled[id] or DailyLevels.course(id)
end

-- Is this one of the game's own levels? Daily levels aren't in ORDER: they're rated and
-- paid by themselves, and don't count for "all levels cleared" or races.
function LevelRegistry.counts(id: string): boolean
	return table.find(order, id) ~= nil
end

-- The level after `id`, or nil after the last one.
function LevelRegistry.nextId(id: string): string?
	local i = table.find(order, id)
	return if i then order[i + 1] else nil
end

return LevelRegistry
