--!strict
-- Compiled levels by id, in play order. Add new level modules here.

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

-- Short examples of what daily levels could be, to try out from the level picker. They
-- aren't part of the game proper: not in ORDER, so no races, stars, shards or "all levels
-- cleared" from them.
local EXAMPLE_DEFS: { Types.LevelDef } = {
	require("./Levels/Daily/OneJump"),
	require("./Levels/Daily/HeavyLight"),
	require("./Levels/Daily/Tower"),
	require("./Levels/Daily/Domino"),
}

local LevelRegistry = {}

local compiled: { [string]: Track.CompiledLevel } = {}
local order: { string } = {}
for _, def in DEFS do
	assert(compiled[def.id] == nil, `duplicate level id {def.id}`)
	compiled[def.id] = Track.compile(def)
	table.insert(order, def.id)
end
local examples: { string } = {}
for _, def in EXAMPLE_DEFS do
	assert(compiled[def.id] == nil, `duplicate level id {def.id}`)
	compiled[def.id] = Track.compile(def)
	table.insert(examples, def.id)
end

LevelRegistry.DEFAULT_ID = order[1]
LevelRegistry.ORDER = order
LevelRegistry.EXAMPLES = examples

function LevelRegistry.get(id: string): Track.CompiledLevel?
	return compiled[id]
end

-- Does this level count toward stars, shards and achievements?
function LevelRegistry.counts(id: string): boolean
	return table.find(order, id) ~= nil
end

-- The level after `id`, or nil after the last one.
function LevelRegistry.nextId(id: string): string?
	local i = table.find(order, id)
	return if i then order[i + 1] else nil
end

return LevelRegistry
