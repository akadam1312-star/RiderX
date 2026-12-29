--!strict
-- Recorded runs: packing and playing them, which ones a race gets, what a link says, and
-- riding infinite again on the road of a shared run.

local BikeSim = require("../src/shared/BikeSim")
local Ghost = require("../src/shared/Ghost")
local GhostPick = require("../src/shared/GhostPick")
local GhostRun = require("../src/shared/GhostRun")
local Infinite = require("../src/shared/Infinite")
local LevelPrint = require("../src/shared/LevelPrint")
local LevelRegistry = require("../src/shared/LevelRegistry")
local RunLink = require("../src/shared/RunLink")

print("GhostRun")

local function ok(name: string, cond: boolean)
	if not cond then
		error(`FAILED: {name}`, 0)
	end
	print(`  ok  {name}`)
end

local level = LevelRegistry.get("level01") :: any

do
	-- Ride with changing input and compare the recording with the ride.
	local s = BikeSim.newState(level)
	local rec, old = GhostRun.recorder(), Ghost.newRecording()
	local truth: { [number]: { x: number, y: number, angle: number, phasing: boolean } } = {}
	for i = 1, 900 do
		if s.status ~= "running" then
			break
		end
		local input = if i % 90 < 70 then BikeSim.INPUT_HOLD else 0
		if i == 200 then
			input += BikeSim.INPUT_PHASE
		end
		BikeSim.step(s, input, level)
		GhostRun.record(rec, s, BikeSim.displayChain(s))
		Ghost.record(old, s)
		truth[s.tick] = { x = s.x, y = s.y, angle = s.angle, phasing = s.phaseTime > 0 }
	end
	local run = GhostRun.pack(rec) :: GhostRun.Run
	ok("a recording is a valid run", GhostRun.isValid(run))
	ok("it's small", #run.data / (s.tick / 60) <= 106)
	ok("nothing needs escaping", string.find(run.data, '["\\%c]') == nil)
	local p = GhostRun.unpack(run) :: GhostRun.Player
	local worst, turned, phased = 0, 0, true
	for i = 1, p.count - 1 do
		local tick = i * GhostRun.EVERY
		local pose = GhostRun.at(p, tick) :: GhostRun.Pose
		local t = truth[tick]
		worst = math.max(worst, math.abs(pose.x - t.x), math.abs(pose.y - t.y))
		turned = math.max(turned, math.abs(BikeSim.wrapAngle(pose.angle - t.angle)))
		phased = phased and pose.phasing == t.phasing
	end
	ok(`it follows the ride (off by {string.format("%.3f", worst)})`, worst <= 0.03 and turned < 0.002 and phased)
	ok("it's gone when its run is over", GhostRun.at(p, p.count * GhostRun.EVERY + 1) == nil)
	ok("it stands at the start before GO", GhostRun.at(p, -30) ~= nil)
	local from = GhostRun.fromGhost(old) :: GhostRun.Run
	local a = GhostRun.at(GhostRun.unpack(from) :: any, 100) :: GhostRun.Pose
	ok("a best-time ghost can be turned into one", math.abs(a.x - truth[100].x) < 0.1 and math.abs(a.y - truth[100].y) < 0.1)
	ok("damaged data is refused", GhostRun.unpack({ every = 4, x = 0, y = 0, data = "\\\\\\\\\\\\\\" }) == nil)
	ok("so is anything else", not GhostRun.isValid(nil) and not GhostRun.isValid({ every = 4, x = 0, y = 0, data = "abc" }))
end

do
	-- Falling faster than one step can hold catches up instead of drifting away.
	local rec = GhostRun.recorder()
	local s = BikeSim.newState(level)
	for i, x in { 0, 5000, 5000, 5000, 5000, 5000, 5000, 5000, 5000, 5000, 5000, 5000, 5000, 5000, 5000, 5000, 5000, 5000, 5000, 5000, 5000, 5000, 5000, 5000, 5000, 5000, 5000 } do
		s.tick, s.x = i * GhostRun.EVERY, x
		GhostRun.record(rec, s, 0)
	end
	local p = GhostRun.unpack(GhostRun.pack(rec) :: any) :: GhostRun.Player
	ok("a jump too big for one step is caught up", p.x[p.count] == 5000 * 20)
end

local function entry(id: number, ticks: number, at: number?): GhostPick.Entry
	return {
		id = id,
		name = `P{id}`,
		vehicle = "phaser",
		ticks = ticks,
		at = at or 0,
		run = { every = 4, x = 0, y = 0, data = "#######" },
	}
end

do
	local list = GhostPick.join({ entry(1, 900), entry(2, 1000) }, { entry(1, 800), entry(3, 1200) })
	ok("one run per rider, the fastest, in order", #list == 3 and list[1].ticks == 800 and list[3].id == 3)
	ok("bad entries are dropped", #GhostPick.sanitize({ entry(1, 900), { id = 2 }, 7 } :: any) == 1)
	local many = {}
	for i = 1, 30 do
		table.insert(many, entry(i, if i <= 25 then 1000 + i else 1000 + i * 100))
	end
	local kept = GhostPick.trim(many, 10)
	ok("trimming keeps the spread", #kept == 10 and kept[10].ticks == 4000 and kept[6].ticks == 3600)
	local spread = {}
	for i = 1, 20 do
		table.insert(spread, entry(i, 1000 + i * 50))
	end
	local got = GhostPick.choose(spread, 1500, 3, { [9] = true })
	ok("ghosts are about as fast as you", #got == 3 and got[1].ticks < 1500 and got[3].ticks > 1600 and got[3].ticks < 1900)
	for _, e in got do
		ok(`never yourself ({e.id})`, e.id ~= 9)
	end
	local new = GhostPick.choose(spread, nil, 3, {})
	ok("a first-timer gets the slower half", #new == 3 and new[1].ticks >= 1500)
	ok("few or none is fine", #GhostPick.choose({ entry(1, 900) }, nil, 3, {}) == 1 and #GhostPick.choose({}, 900, 3, {}) == 0)
end

do
	local data = RunLink.data(1234567890, "level07")
	local id, on = RunLink.parse(data)
	ok("a link says whose run and where", id == 1234567890 and on == "level07" and #data <= 200)
	ok("other links aren't these", RunLink.parse("duel:12") == nil and RunLink.parse(nil) == nil and RunLink.parse("run:x:level01") == nil)
	local offer: RunLink.Offer = { name = "Bob", vehicle = "phaser", levelId = "level07", score = 9, ticks = 1200, run = entry(1, 1).run }
	local text, won = RunLink.verdict(offer, 0, 1100)
	ok("faster wins", won and string.find(text, "1.67") ~= nil)
	text, won = RunLink.verdict(offer, 99, 1200)
	ok("a tie doesn't", not won)
	offer.levelId = Infinite.ID
	text, won = RunLink.verdict(offer, 9)
	ok("in infinite the points count", not won and text == "1 more to beat Bob" and select(2, RunLink.verdict(offer, 10)))
	ok("times read well", RunLink.timeText(1500) == "25.00 s" and RunLink.timeText(3930) == "1:05.50")
	local r: any = entry(5, 700)
	r.levelId, r.print, r.score = "level02", "x", 3
	ok("a level record", RunLink.isRecord(r))
	r.levelId = Infinite.ID
	ok("infinite needs its road", not RunLink.isRecord(r))
	r.seed, r.pages = 5, { 3, 8 }
	ok("...and then it's one", RunLink.isRecord(r))
end

do
	local seen: { [string]: string } = {}
	for _, id in LevelRegistry.ORDER do
		local print = LevelPrint.of((LevelRegistry.get(id) :: any).def)
		ok(`{id} has its own fingerprint`, seen[print] == nil)
		seen[print] = id
	end
	local def = table.clone(level.def)
	def.name = "Another name"
	ok("a new name keeps the ghosts", LevelPrint.of(def) == LevelPrint.of(level.def))
	def.finishX += 2
	ok("a new road doesn't", LevelPrint.of(def) ~= LevelPrint.of(level.def))
end

do
	-- The road grown page by page during a run is the one a link rebuilds.
	local lv, gen = Infinite.newCourse(4242)
	local pages = { 6, 15, 31, 60 }
	for _, score in pages do
		Infinite.extend(lv, gen, score)
	end
	local again = Infinite.rebuild(4242, pages)
	ok("a shared infinite road is the same road", LevelPrint.of(lv.def) == LevelPrint.of(again.def))
	ok("another score makes another road", LevelPrint.of((Infinite.rebuild(4242, { 6, 15, 31, 90 })).def) ~= LevelPrint.of(lv.def))
end
