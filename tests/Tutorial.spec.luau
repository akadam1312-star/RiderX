--!strict
-- The teaching aids: boards, cues and drawings have to be true and readable.

local BikeSim = require("../src/shared/BikeSim")
local Config = require("../src/shared/Config")
local HudSkins = require("../src/shared/HudSkins")
local LessonArt = require("../src/shared/LessonArt")
local LevelRegistry = require("../src/shared/LevelRegistry")
local TapGuide = require("../src/shared/TapGuide")
local Track = require("../src/shared/Track")
local Types = require("../src/shared/Types")
local WorldSkins = require("../src/shared/WorldSkins")

local HOLD, PHASE = BikeSim.INPUT_HOLD, BikeSim.INPUT_PHASE
print("Tutorial")

local level = LevelRegistry.get("tutorial") :: Track.CompiledLevel
local def = level.def

-- Rides flat out, one flip a jump, pressing phase at each x in `presses`, up to `stop`.
local function ride(presses: { number }, stop: number, each: ((Types.BikeState) -> ())?): Types.BikeState
	local s = BikeSim.newState(level)
	local done = 0
	while s.status == "running" and s.x < stop and s.tick < 60 * 60 do
		local jumping = s.x < 1000 and s.airRotation + s.angVel / 7 < 5.8
		local input = if s.grounded or jumping then HOLD else 0
		if presses[done + 1] and s.x >= presses[done + 1] then
			done += 1
			input += PHASE
		end
		BikeSim.step(s, input, level)
		if each then
			each(s)
		end
	end
	return s
end

-- The drawings of the first jump are where the bike really goes.
local near: { number } = {}
ride({}, 460, function(s)
	for i, p in def.poses or {} do
		local turn = BikeSim.wrapAngle(s.angle - p.angle)
		if math.abs(turn) < 0.45 then
			near[i] = math.min(near[i] or math.huge, math.sqrt((s.x - p.x) ^ 2 + (s.y - p.y) ^ 2))
		end
	end
end)
for i in def.poses or {} do
	assert((near[i] or math.huge) < 4, `drawing {i} of the first jump is {near[i]} studs off the ride`)
end
print("  ok  the first jump goes the way it's drawn")

-- Pressing anywhere on a lit stretch gets you through the spikes after it, also for
-- someone who used up the meter on the way there.
local cues = assert(def.cues)
assert(#cues == 3, "a cue for each spike floor")
for i, c in cues do
	local ends = c.x1
	for _, sp in def.spikes do
		if sp.x > c.x1 and sp.x < c.x1 + 120 then
			ends = math.max(ends, sp.x + sp.w)
		end
	end
	assert(ends > c.x1, "spikes right after the cue")
	local filled = false
	for _, g in def.givers do
		filled = filled or (g.x <= c.x0 and g.x > c.x0 - 30)
	end
	assert(filled, `cue {i} has a phase block just before it`)
	-- On its own, from the block to past the spikes.
	local copy = table.clone(def)
	copy.startX = c.x0 - 25
	local part = Track.compile(copy)
	for at = c.x0, c.x1, 5 do
		local s = BikeSim.newState(part)
		s.speed = 75 -- a bit under full speed
		local pressed = false
		while s.status == "running" and s.x < ends + 4 do
			local press = not pressed and s.x >= at
			pressed = pressed or press
			BikeSim.step(s, HOLD + (if press then PHASE else 0), part)
		end
		assert(s.status ~= "crashed", `pressing at x={at} on cue {i}: {s.crashReason} at {math.floor(s.x)}`)
	end
end
print("  ok  phasing anywhere on the lit track clears the spikes")

-- Boards on every level.
local count = 0
for _, id in LevelRegistry.ORDER do
	local d = (LevelRegistry.get(id) :: Track.CompiledLevel).def
	local before = -math.huge
	for i, l in d.lessons or {} do
		count += 1
		local name = `{id} board {i}`
		assert(LessonArt.has(l.picture), `{name}: no picture "{l.picture}"`)
		assert(l.x0 >= before + 56, `{name} runs into the one before`)
		assert(l.x1 - l.x0 >= 80, `{name} passes too fast to read`)
		before = l.x1
		assert(#l.title <= 25, `{name}: title too long: "{l.title}"`)
		for _, text in { l.text or "", l.touchText or "" } do
			local shown = WorldSkins.hint("", text)
			assert(#shown <= 48, `{name}: too much to read: "{shown}"`)
			assert(not string.find(shown, "[%[%]]"), `{name}: unknown colour name`)
		end
		local words = l.title .. (l.text or "")
		if string.find(words, "SPACE") or string.find(words, "click") then
			assert(l.touchText, `{name} needs wording for phones`)
		end
		for _, h in d.hints or {} do
			assert(h.x > l.x1 or h.x + 140 < l.x0, `{name} is up together with the tip "{h.text}"`)
		end
	end
end
print(`  ok  {count} boards are short, apart and have a picture`)

-- Every picture, in every skin, at every moment: on its sheet and cheap.
local most = 0
local pictures: { [string]: boolean } = {}
for _, id in LevelRegistry.ORDER do
	for _, l in (LevelRegistry.get(id) :: Track.CompiledLevel).def.lessons or {} do
		pictures[l.picture] = true
	end
end
for picture in pictures do
	for _, touch in { false, true } do
		local sheet = LessonArt.sheet(touch)
		for i = 0, 60 do
			local skin = HudSkins.LIST[i % #HudSkins.LIST + 1].id
			LessonArt.paint(sheet, picture, skin, LessonArt.length(picture) * i / 60)
			most = math.max(most, sheet.canvas.count)
			for j = 1, sheet.canvas.count do
				local s = sheet.canvas.shapes[j]
				assert(s.x == s.x and s.y == s.y and s.w == s.w, `{picture}: not a number`)
				assert(
					s.x > -20 and s.x < LessonArt.W + 20 and s.y > -30 and s.y < LessonArt.H + 30,
					`{picture} draws off its sheet at {i}: {s.x}, {s.y}`
				)
			end
			assert(#sheet.words <= 3, "too many words")
		end
	end
end
assert(most <= 75, `{most} shapes in one picture`)
print(`  ok  pictures stay on their sheet ({most} shapes at most)`)

-- Sitting still from here on brings the bike down safely.
local function landsWell(s: Types.BikeState): boolean
	local p = BikeSim.clone(s)
	while p.status == "running" and not p.grounded do
		BikeSim.step(p, 0, level)
	end
	return p.status == "running"
end

-- The hand on a phone: someone who only does what it says, a moment late, gets through the
-- first jump and all the spikes.
local function follow(phases: boolean, late: number, each: ((TapGuide.Guide, TapGuide.Show?, Types.BikeState) -> ())?): (Types.BikeState, TapGuide.Guide)
	local s = BikeSim.newState(level)
	local g = TapGuide.new()
	local time, holding, wasDown = 0, false, false
	local queue: { { at: number, hold: boolean, phase: boolean } } = {}
	local press = false
	local owed = 0
	while s.status == "running" and time < 90 do
		time += Config.DT * 0.5
		local show = TapGuide.step(g, def, s, holding, Config.DT * 0.5)
		local tapping = show ~= nil and show.spot == "phase" and show.down > 0.9
		-- Away from the hand (the later jumps) they know how to land.
		local hold = if show and show.spot == "hold" then (holding and show.t < 1 and s.x < 200) or show.down > 0.5 else s.grounded or not landsWell(s)
		table.insert(queue, { at = time + late, hold = hold, phase = phases and tapping and not wasDown })
		wasDown = tapping
		while queue[1] and queue[1].at <= time do
			local q = table.remove(queue, 1) :: { at: number, hold: boolean, phase: boolean }
			holding = q.hold
			press = press or q.phase
		end
		if show == nil then
			holding = hold -- not following anything, so not late either
		end
		if each then
			each(g, show, s)
		end
		-- The ride runs at the guide's pace.
		owed += g.rate * 0.5
		if owed >= 1 then
			owed -= 1
			BikeSim.step(s, (if holding then HOLD else 0) + (if press then PHASE else 0), level)
			press = false
		end
	end
	return s, g
end
for _, late in { 0, 0.1, 0.2, 0.25 } do
	local slowest = 1
	local flips = 0
	local s = follow(true, late, function(g, _, now)
		if now.x < 640 then
			flips = now.totalFlips
		else
			slowest = math.min(slowest, g.rate)
		end
	end)
	assert(s.status == "finished", `following the hand {late} s late: {s.crashReason} at {math.floor(s.x)}`)
	assert(flips == 1, "the hand gets you a flip on the first jump")
	assert(late < 0.2 or slowest < 0.4, "the first spikes come in slow motion")
end
print("  ok  doing what the hand shows gets you to the finish")

local seen = 0
local _, g = follow(false, 0, function(_, show, s)
	if show and show.spot == "phase" and not show.ready then
		assert(s.meter >= 1 and s.phaseTime <= 0, "only taps when phase works")
		seen += 1
	end
end)
assert(seen > 60, "the hand is up long enough to see")
assert(g.lost <= TapGuide.MAX_LOST + 0.2 and g.lost < Config.Net.maxLagSeconds - 1.5, `slow motion costs {g.lost} s`)
print("  ok  slow motion stays within what the server allows")

for _, id in LevelRegistry.ORDER do
	local d = (LevelRegistry.get(id) :: Track.CompiledLevel).def
	assert(id == "tutorial" or not d.cues, `{id}: cues bring the tutorial's hand and slow motion`)
end
