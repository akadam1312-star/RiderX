--!strict
-- The map select before a race: which maps can be raced, and which one the picks add up
-- to. The rule is all in MapVote.decide. How long the screen lasts is Config.Race.selectTime.
-- Pure; the server (RaceService) decides, the client only shows it.

local LevelRegistry = require("./LevelRegistry")

-- How the map was settled, for the line under its name.
export type Why =
	"agreed" -- everyone picked it
	| "drawn" -- picks differed: one of them, by luck
	| "only" -- some riders didn't pick, the rest wanted this one
	| "random" -- nobody picked

local MapVote = {}

-- Every level except the tutorial, in play order.
MapVote.MAPS = table.move(LevelRegistry.ORDER, 2, #LevelRegistry.ORDER, 1, {}) :: { string }

function MapVote.isMap(id: unknown): boolean
	return typeof(id) == "string" and table.find(MapVote.MAPS, id) ~= nil
end

-- The map to race on. `picks` has one entry per rider who picked, so in a bigger race a
-- map two riders want is twice as likely. `pickIndex(n)` returns a whole number 1..n.
function MapVote.decide(picks: { string }, riders: number, pickIndex: (number) -> number): (string, Why)
	if #picks == 0 then
		return MapVote.MAPS[pickIndex(#MapVote.MAPS)], "random"
	end
	local first = picks[1]
	for _, id in picks do
		if id ~= first then
			return picks[pickIndex(#picks)], "drawn"
		end
	end
	return first, if #picks < riders then "only" else "agreed"
end

return MapVote
