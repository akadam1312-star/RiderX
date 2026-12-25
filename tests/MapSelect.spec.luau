--!strict
-- The map select before a race: how picks turn into a map, and the drawings of the maps.

local LevelRegistry = require("../src/shared/LevelRegistry")
local MapSketch = require("../src/shared/MapSketch")
local MapVote = require("../src/shared/MapVote")
local Track = require("../src/shared/Track")

print("MapSelect")

assert(#MapVote.MAPS == #LevelRegistry.ORDER - 1, "a map is missing")
assert(not MapVote.isMap("tutorial") and not MapVote.isMap("infinite") and not MapVote.isMap(nil), "that's not a map")
assert(MapVote.isMap("level01") and MapVote.isMap("level30"), "levels 1 and 30 are maps")

local function first(_: number): number
	return 1
end
local function last(n: number): number
	return n
end
local id, why = MapVote.decide({ "level03", "level07" }, 2, first)
assert(id == "level03" and why == "drawn", "a draw takes one of the picks")
id, why = MapVote.decide({ "level03", "level07" }, 2, last)
assert(id == "level07" and why == "drawn", "a draw can go either way")
id, why = MapVote.decide({ "level05", "level05" }, 2, last)
assert(id == "level05" and why == "agreed", "the same pick twice is that map")
id, why = MapVote.decide({ "level09" }, 2, last)
assert(id == "level09" and why == "only", "the one pick counts if the other didn't choose")
id, why = MapVote.decide({}, 2, last)
assert(MapVote.isMap(id) and why == "random", "no picks: any map")

-- Bigger races: the most votes wins, and only the most picked maps are in a draw.
id, why = MapVote.decide({ "level02", "level08", "level08" }, 3, first)
assert(id == "level08" and why == "voted", "two votes beat one")
local crowd = { "level02", "level08", "level04", "level08", "level04" }
assert(table.concat(MapVote.leaders(crowd), ",") == "level08,level04", "the tied maps")
id, why = MapVote.decide(crowd, 6, last)
assert(id == "level04" and why == "drawn", "a tie at the top is drawn")

-- Every map has a drawing that shows its track, stays inside its frame and is cheap.
for _, map in MapVote.MAPS do
	local sketch = MapSketch.draw(LevelRegistry.get(map) :: Track.CompiledLevel)
	local parts = #sketch.lines + #sketch.circles
	assert(parts <= MapSketch.MAX_PARTS, `{map}: {parts} parts in its drawing`)
	local track = 0
	for _, l in sketch.lines do
		if l.role == "ground" or l.role == "crumble" or l.role == "mover" then
			track += l.length
		end
		local a = math.rad(l.angle)
		local dx, dy = math.cos(a) * l.length / 2, math.sin(a) * l.length / 2 * MapSketch.ASPECT
		for _, s in { -1, 1 } do
			local x, y = l.x + dx * s, l.y + dy * s
			assert(x > -0.001 and x < 1.001 and y > -0.001 and y < 1.001, `{map}: a line leaves the frame`)
		end
	end
	assert(track > 0.35, `{map}: hardly any track in its drawing`)
end
