--!strict
-- The map select before a race: which maps can be raced, and which one the picks add up
-- to. The rule is all in MapVote.decide. How long the screen lasts is Config.Race.selectTime.
-- Pure; the server (RaceService) decides, the client only shows it.

local LevelRegistry = require("./LevelRegistry")

-- How the map was settled, for the line under its name.
export type Why =
	"agreed" -- everyone picked it
	| "voted" -- picks differed: this one got the most
	| "drawn" -- a tie: one of the most picked, by luck
	| "only" -- some riders didn't pick, the rest wanted this one
	| "random" -- nobody picked

local MapVote = {}

-- Every level except the tutorial, in play order.
MapVote.MAPS = table.move(LevelRegistry.ORDER, 2, #LevelRegistry.ORDER, 1, {}) :: { string }

function MapVote.isMap(id: unknown): boolean
	return typeof(id) == "string" and table.find(MapVote.MAPS, id) ~= nil
end

-- The most picked maps: one, or several if they tie. In the order they were first picked.
function MapVote.leaders(picks: { string }): { string }
	local votes: { [string]: number } = {}
	local most = 0
	for _, id in picks do
		votes[id] = (votes[id] or 0) + 1
		most = math.max(most, votes[id])
	end
	local out: { string } = {}
	for _, id in picks do
		if votes[id] == most and not table.find(out, id) then
			table.insert(out, id)
		end
	end
	return out
end

-- The map to race on: the most picked one, and a tie is drawn. `picks` has one entry per
-- rider who picked. `pickIndex(n)` returns a whole number 1..n.
function MapVote.decide(picks: { string }, riders: number, pickIndex: (number) -> number): (string, Why)
	if #picks == 0 then
		return MapVote.MAPS[pickIndex(#MapVote.MAPS)], "random"
	end
	local leaders = MapVote.leaders(picks)
	if #leaders > 1 then
		return leaders[pickIndex(#leaders)], "drawn"
	end
	for _, id in picks do
		if id ~= leaders[1] then
			return leaders[1], "voted"
		end
	end
	return leaders[1], if #picks < riders then "only" else "agreed"
end

return MapVote
