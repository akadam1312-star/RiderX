--!strict
-- Compiled levels by id. Add new level modules here.

local Track = require("./Track")
local Level1 = require("./Levels/Level1")

local LevelRegistry = {}

local compiled: { [string]: Track.CompiledLevel } = {
	[Level1.id] = Track.compile(Level1),
}

LevelRegistry.DEFAULT_ID = Level1.id

function LevelRegistry.get(id: string): Track.CompiledLevel?
	return compiled[id]
end

return LevelRegistry
