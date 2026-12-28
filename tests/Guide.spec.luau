--!strict
-- The rider that shows stuck players the way: it has a ride for every level that still
-- works, and what it shows is short and gets past the spot.
-- "no working ride": the level changed. Run `node tools/luau.mjs guides`.

local BikeSim = require("../src/shared/BikeSim")
local Config = require("../src/shared/Config")
local Guide = require("../src/shared/Guide")
local InputCodec = require("../src/shared/InputCodec")
local LevelRegistry = require("../src/shared/LevelRegistry")
local Track = require("../src/shared/Track")
local Types = require("../src/shared/Types")

print("Guide")

assert(Guide.unpack(Guide.pack("1110022311")) == "1110022311")

-- Does someone who does what it says, and nothing else, get past the spot too?
local function follows(level: Track.CompiledLevel, c: Guide.Clip, from: Types.BikeState): boolean
	local s = BikeSim.clone(from)
	while s.status == "running" and s.x < c.spotX + 30 do
		local tick = math.min(s.tick + 1, #c.presses)
		local press, before = c.presses[tick], c.presses[math.max(tick - 1, 1)]
		local input = if press == "hold" then 1 else 0
		if press == "phase" then -- and go on holding, or not
			input = InputCodec.at(c.inputs, tick) % 2 + (if before ~= "phase" then BikeSim.INPUT_PHASE else 0)
		end
		BikeSim.step(s, input, level)
	end
	return s.status ~= "crashed"
end

local clips, longest, total, airborne, followed = 0, 0, 0, 0, 0
for i, id in LevelRegistry.ORDER do
	local level = LevelRegistry.get(id) :: Track.CompiledLevel
	local def = level.def
	if i == 1 then
		assert(Guide.clip(level, 100) == nil, "the tutorial has its own help")
		continue
	end
	local length = def.finishX - def.startX
	for part = 1, 12 do
		local spot = def.startX + length * (part - 0.5) / 12
		local c = assert(Guide.clip(level, spot), `{id}: no working ride`)
		while c.stage == "looking" do
			Guide.look(c, 60)
		end
		assert(c.stage == "ready", `{id}: no working ride`)
		local from = c.state.x
		assert(from < spot, `{id} at {spot}: starts too late`)
		airborne += if c.state.grounded then 0 else 1
		if follows(level, c, c.state) then
			followed += 1
		else
			assert(i > 11, `{id} at {spot}: doing what it says crashes`)
		end
		local seconds = 0
		while c.stage == "ready" do
			Guide.play(c, 1 / 30)
			seconds += 1 / 30
			local x, _, _, t = Guide.pose(c)
			assert(math.abs(x - c.state.x) < 6 and t <= c.state.tick * Config.DT, "draws between two ticks")
		end
		assert(c.state.status ~= "crashed" and c.state.x > spot, `{id} at {spot}: doesn't get past it`)
		assert(seconds < 13, `{id} at {spot}: {seconds} s is too long`)
		clips += 1
		total += seconds
		longest = math.max(longest, seconds)
	end
	-- And the ride as a whole is good to the end.
	local last = assert(Guide.clip(level, def.finishX - 1))
	while last.stage == "looking" do
		Guide.look(last, 600)
	end
	while last.stage == "ready" do
		Guide.play(last, 1 / 30)
	end
	assert(last.state.status == "finished", `{id}: no working ride`)
end
print(string.format("  ok  %d clips, %.1f s on average, %.1f s at most, %d start in the air", clips, total / clips, longest, airborne))
assert(followed >= clips * 0.9, `doing what it says works in only {followed} of {clips}`)
assert(airborne <= clips * 0.03, "too many start halfway through a jump")

-- What it says to press follows the ride, without the taps that trim a spin.
do
	local level = LevelRegistry.get("level01") :: Track.CompiledLevel
	local c = assert(Guide.clip(level, 700))
	local switches, before = 0, ""
	for _, p in c.presses do
		if p ~= before then
			switches += 1
			before = p
		end
	end
	assert(switches >= 5 and switches <= 20, `{switches} changes in one short level`)
	assert(table.find(c.presses, "phase") and table.find(c.presses, "letgo"))
end

-- A ride made for another version of the level is not shown.
do
	local level = LevelRegistry.get("level06") :: Track.CompiledLevel
	local c = assert(Guide.clip(level, 1500, "1x3000"))
	while c.stage == "looking" do
		Guide.look(c, 60)
	end
	assert(c.stage == "none", "it crashes on the way")
end

-- Crashes near each other are one spot; every third one there brings it up.
do
	local n = Guide.newCrashes()
	local due = {}
	for i, x in { 400, 430, 900, 385, 410, 420, 400 } do
		if Guide.isDue(Guide.crashed(n, "a", x)) then
			table.insert(due, i)
		end
	end
	assert(table.concat(due, " ") == "4 7", table.concat(due, " "))
	assert(Guide.crashed(n, "b", 400) == 1 and Guide.crashed(n, "a", 400) == 1, "another level starts from zero")
	Guide.forget(n)
	assert(Guide.crashed(n, "a", 400) == 1 and not Guide.isDue(0))
end
assert(BikeSim.INPUT_PHASE == 2)
print("  ok  counts crashes by spot")
