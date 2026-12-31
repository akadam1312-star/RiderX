--!strict
-- Runs the bike on the client for instant response, sends inputs to the server,
-- and rewinds to the server's state whenever they disagree (the server's
-- simulation is the one that counts). Also drives the ghost, HUD and effects, and
-- switches levels (level picker, and "next level" after a finish).

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local BikeSim = require(ReplicatedStorage.Shared.BikeSim)
local CameraFrame = require(ReplicatedStorage.Shared.CameraFrame)
local BikeView = require("./BikeView")
local CameraController = require("./CameraController")
local CrashTips = require(ReplicatedStorage.Shared.CrashTips)
local FailReplay = require(ReplicatedStorage.Shared.FailReplay)
local FilmSpots = require(ReplicatedStorage.Shared.FilmSpots)
local Friends = require(ReplicatedStorage.Shared.Friends)
local Fx = require("./Fx")
local GlassFx = require("./GlassFx")
local Graphics = require("./Graphics")
local Config = require(ReplicatedStorage.Shared.Config)
local DailyLevels = require(ReplicatedStorage.Shared.DailyLevels)
local Ghost = require(ReplicatedStorage.Shared.Ghost)
local Guide = require(ReplicatedStorage.Shared.Guide)
local Device = require("./Device")
local Hud = require("./Hud")
local Impact = require(ReplicatedStorage.Shared.Impact)
local Infinite = require(ReplicatedStorage.Shared.Infinite)
local InfiniteOffer = require(ReplicatedStorage.Shared.InfiniteOffer)
local InputCodec = require(ReplicatedStorage.Shared.InputCodec)
local HoldReadout = require("./HoldReadout")
local InputController = require("./InputController")
local LeaderboardUi = require("./LeaderboardUi")
local LevelNudge = require(ReplicatedStorage.Shared.LevelNudge)
local LevelRegistry = require(ReplicatedStorage.Shared.LevelRegistry)
local NextGoal = require(ReplicatedStorage.Shared.NextGoal)
local MusicMix = require(ReplicatedStorage.Shared.MusicMix)
local MusicConfig = require(ReplicatedStorage.Shared.MusicConfig)
local LevelView = require("./LevelView")
local MapSketch = require(ReplicatedStorage.Shared.MapSketch)
local MapVote = require(ReplicatedStorage.Shared.MapVote)
local MenuUi = require("./MenuUi")
local Music = require("./Music")
local PadMenu = require("./PadMenu")
local RaceUi = require("./RaceUi")
local WinFx = require("./WinFx")
local BoxOpening = require("./BoxOpening")
local Progression = require(ReplicatedStorage.Shared.Progression)
local RaceView = require("./RaceView")
local RunLink = require(ReplicatedStorage.Shared.RunLink)
local Recording = require("./Recording")
local Playback = require(ReplicatedStorage.Shared.Playback)
local PlayerStats = require(ReplicatedStorage.Shared.PlayerStats)
local Prediction = require(ReplicatedStorage.Shared.Prediction)
local Challenges = require(ReplicatedStorage.Shared.Challenges)
local Remotes = require("./Remotes")
local RunTape = require(ReplicatedStorage.Shared.RunTape)
local Sfx = require("./Sfx")
local Skin = require("./Skin")
local ScoreLines = require(ReplicatedStorage.Shared.ScoreLines)
local ScoreLineView = require("./ScoreLineView")
local Stars = require(ReplicatedStorage.Shared.Stars)
local Streak = require(ReplicatedStorage.Shared.Streak)
local TapGuide = require(ReplicatedStorage.Shared.TapGuide)
local TapView = require("./TapView")
local Theme = require("./Theme")
local Track = require(ReplicatedStorage.Shared.Track)
local Types = require(ReplicatedStorage.Shared.Types)
local Unlocks = require(ReplicatedStorage.Shared.Unlocks)
local Vehicles = require(ReplicatedStorage.Shared.Vehicles)
local Weekly = require(ReplicatedStorage.Shared.Weekly)

-- One table each for things that go together, here and below: Luau allows 200 locals in a
-- file, and Roblox won't run it with more (`luau.mjs check` tells).
local Panels = {
	AchievementsUi = require("./AchievementsUi"),
	ChallengesUi = require("./ChallengesUi"),
	Clips = require("./Clips"),
	DebugUi = require("./DebugUi"),
	FilmUi = require("./FilmUi"),
	FinishUi = require("./FinishUi"),
	FirstRideUi = require("./FirstRideUi"),
	GuideView = require("./GuideView"),
	InfiniteEndUi = require("./InfiniteEndUi"),
	InfiniteOfferUi = require("./InfiniteOfferUi"),
	InventoryUi = require("./InventoryUi"),
	LevelNudgeUi = require("./LevelNudgeUi"),
	LookupUi = require("./LookupUi"),
	RivalUi = require("./RivalUi"),
	SettingsUi = require("./SettingsUi"),
	ShardsUi = require("./ShardsUi"),
	ShareUi = require("./ShareUi"),
	ShopUi = require("./ShopUi"),
	SpectateUi = require("./SpectateUi"),
	StreakUi = require("./StreakUi"),
}

local RunController = {}

-- Numbers to tune.
local K = {
	HISTORY_TICKS = 300, -- how far back the client can rewind
	CRASH_RETRY_DELAY = 1.2,
	RESULT_TIMEOUT = 4,
	-- The view of a map behind the map select.
	FLY_SPEED = 55, -- studs/s
	FLY_RUN_UP = 60, -- studs before the part its tile shows
	FLY_LOOK = 60, -- studs ahead to look for ground when over a gap
	FLY_FOLLOW = 3.5, -- how fast the view follows the ground up and down (per second)
	FLY_DISTANCE = 115,
	FLY_LOWER = 0.13, -- how far below the track to look, as a share of the distance
	MIN_RETRY_DELAY = 0.35,
	LOOK_TICKS = 150, -- how much of its ride to work out per frame, while the crash plays
	-- The rider that shows the way after a few crashes at one spot (shared/Guide).
	GUIDE_SETTLE = 1.2, -- seconds before a press skips it, so pressing to ride again doesn't
	GUIDE_REST = 0.5, -- seconds it stays after it's done
	START_RETRY = 1.5, -- re-send RequestStart if the server hasn't answered by then
	MILESTONE = 25,
	TAIL = 1.6, -- seconds filmed after the crash or the finish
	WIN_TAIL = 6, -- and with a win animation
	WATCH_IDLE = 3, -- seconds after a run before it says they're between runs
	FILM_STILL = 0.35, -- seconds it stands there at least
	SLOW_MO_DISTANCE = 52, -- the camera comes closer for it
	CANNON_WAIT = 2.5, -- seconds in a cannon before it says how to fire
}

local levelId = LevelRegistry.DEFAULT_ID
local level = LevelRegistry.get(levelId) :: Track.CompiledLevel
local opening = Infinite.opening() -- behind the main menu, and until an infinite run starts
local infiniteGen: Infinite.Generator? = nil -- builds the infinite course page by page
-- Infinite: what has been shown this run, and the scores to beat.
local marks = {
	cleared = 0, -- section points already popped this run
	dist = 0, -- distance points already popped this run
	milestone = 0, -- the last round score (MILESTONE, twice that...) cheered this run
	record = false, -- said that the high score is beaten, this run
	goal = false, -- said that the offer's goal is reached, this run
	best = 0, -- your own scores, as they were at the start of the run (showScoreLines)
	recent = {} :: { number },
	friend = nil :: ScoreLines.Friend?, -- the friend to go after in infinite
}
local raceFinishTicks: number? = nil -- race clock when you crossed the line

local lastLevelId = levelId -- the last level you were on (never infinite or a daily level)
local dailyTier: DailyLevels.Tier? = nil -- set while on a daily level
local menuState: Types.BikeState? = nil -- the parked bike behind the main menu
local startState: Types.BikeState? = nil -- the parked bike until the run starts
-- The map flying past behind the map select: where the view is, and the untouched level.
type Flyover = { x: number, y: number, state: Types.BikeState }
local flyover: Flyover? = nil

local runId: number? = nil
local predictor: Prediction.Predictor? = nil
local pending: { string } = {}
local pendingFirst = 1
local accumulator = 0
local tapGuide = TapGuide.new() -- the tutorial's hand, and its slow motion
local landSpeed = 0 -- how fast the ride last ran into the ground

local endedAt: number? = nil -- when the local run stopped (crash or finish)
local result: Types.RunResult? = nil
local resultAt = 0
local pressesAtEnd = 0
local awaitingStart = false
local requestedAt = -math.huge

local tape: RunTape.Tape? = nil -- the end of your run
-- Riding it again for a clip (client/Clips). It goes through `predictor` like a run of your
-- own, with no `runId`. The run stays over: `result` is still the one of the real thing.
type Take = { ride: RunTape.Take, presses: number, wrapAt: number? }
local take: Take? = nil

local ghostData: Types.GhostData? = nil
local bestTicks: number? = nil
-- Bests and ghosts the server has sent, per level, so switching back shows them again.
type Best = { ghost: Types.GhostData?, ticks: number? }
local bests: { [string]: Best } = {}

-- Crashing again and again at one spot.
local stuck = {
	crashes = Guide.newCrashes(), -- on this level, by spot
	here = 0, -- at the spot of the last crash, that one included
	clip = nil :: Guide.Clip?, -- the way past that spot, to show before the next run
	from = nil :: number?, -- os.clock() when it came on screen
	over = nil :: number?, -- and when it was done
}
-- The run from a friend's link that you're racing now. On a level your own runs are ordinary
-- ones; infinite is ridden on the road of theirs.
local rival: RunLink.Offer? = nil

-- Profile from the server: shards, rides, and which shards are banked per level.
type ProfileView = {
	shards: number,
	owned: { string },
	equipped: string,
	collected: { [string]: { number } },
	bestInfinite: number,
	weekly: LeaderboardUi.Week, -- this week's race
	recentInfinite: { number },
	infiniteOffer: InfiniteOffer.State,
	firstRide: boolean, -- due the PICK YOUR FIRST RIDE card
	xp: number,
	boxes: number,
	ownedFx: { string },
	equippedFx: string,
	ownedSkins: { string },
	equippedSkin: string,
	achieved: { string },
	stats: { [string]: number },
	stars: { [string]: number }, -- best star rating per level
	dailyStars: { [string]: number }, -- best stars on today's daily levels
	challenges: Challenges.Progress,
	streak: Streak.State,
	nextLevel: string?, -- the first level not beaten yet
	levelCount: number,
	tutorialDone: boolean,
	levelsDone: number,
	unlocked: { string }, -- menu features (shared/Unlocks)
	debug: boolean,
}
local profile: ProfileView? = nil

-- Spectating (only the owner of the game can): whose rides are on screen in place of yours.
-- The run itself goes through `level` and `predictor` like your own, with no `runId`.
type Watching = {
	id: number, -- user id
	name: string,
	vehicle: string,
	playback: Playback.Playback?, -- nil until they ride
	over: { at: number, reason: string? }?, -- their run ended; the next one hasn't begun
}
local watching: Watching? = nil

-- Filming (client/FilmUi, only for the owner).
local filming = {
	run = false, -- this run started halfway and counts for nothing
	wait = nil :: number?, -- since when it has been standing there, until you hold
	paused = false, -- the panel stopped the run; closing it starts another
	slowMo = nil :: FailReplay.Replay?, -- the crash again, in slow motion
	seen = false, -- this run's crash has had its replay
	presses = 0,
	held = nil :: Types.RunResult?, -- waits for that replay
}

local hud: Hud.Hud
local bike: BikeView.BikeView = nil :: any
local ghostBike: BikeView.BikeView = nil :: any
local levelView: LevelView.LevelView? = nil

local function requestStart()
	local now = os.clock()
	if now - requestedAt < Config.Net.startCooldown + 0.05 then
		return
	end
	requestedAt = now
	awaitingStart = true
	Remotes.RequestStart:FireServer(levelId, rival ~= nil)
end

local function serverTime(): number
	return workspace:GetServerTimeNow()
end

local function dailyStars(id: string): number
	local prof = profile
	return if prof then prof.dailyStars[id] or 0 else 0
end

-- After a daily level: the other one of today's, if you haven't finished it yet.
local function otherDaily(): string?
	if dailyTier then
		for _, d in DailyLevels.on(DailyLevels.dayOf(serverTime())) do
			if d.id ~= levelId and d.tier ~= dailyTier and dailyStars(d.id) == 0 then
				return d.id
			end
		end
	end
	return nil
end

-- A daily level whose day is over: the server won't start it any more.
local function dailyIsOver(): boolean
	local prof = profile
	return dailyTier ~= nil and not (prof and prof.debug) and not DailyLevels.isOpen(levelId, serverTime())
end

-- Infinite mode or the weekly race: they ride the same.
local function isInfinite(): boolean
	return Weekly.isEndless(levelId)
end

local function endlessName(): string
	return if levelId == Infinite.ID then Infinite.NAME else Weekly.NAME
end

-- A weekly race whose week is over: the server won't start it any more.
local function weeklyIsOver(): boolean
	return Weekly.parse(levelId) ~= nil and not Weekly.isOpen(levelId, serverTime())
end

local function clearEndScreens()
	Panels.FirstRideUi.close()
	take = nil
	Panels.Clips.clear()
	filming.slowMo = nil
	filming.held = nil
	Panels.InfiniteOfferUi.close()
	Panels.LevelNudgeUi.close()
	Panels.ShareUi.clear()
	Panels.FinishUi.clear()
	Panels.InfiniteEndUi.clear()
end

-- The scores to beat in the infinite run that starts now. Your own stay as they were at
-- the start of it.
local function showScoreLines()
	local against = rival
	if against then
		-- On a friend's road only their score counts.
		ScoreLineView.set(ScoreLines.goals(0, {}, { name = against.name, score = against.score }))
	else
		ScoreLineView.set(ScoreLines.goals(marks.best, marks.recent, if levelId == Infinite.ID then marks.friend else nil))
	end
end

-- Shards already yours, drawn faint. On a friend's infinite road none of them count.
local function bankedShards(): { number }
	local prof, def = profile, level.def
	if rival and isInfinite() then
		local all: { number } = {}
		for i in def.shards or {} do
			table.insert(all, i)
		end
		return all
	end
	return if prof then prof.collected[levelId] or {} else {}
end

local function showLevel(lv: Track.CompiledLevel)
	level = lv
	ScoreLineView.clear()
	Panels.FilmUi.showing(level)
	if levelView then
		LevelView.destroy(levelView)
	end
	local view = LevelView.build(lv)
	levelView = view
	view.banked = bankedShards()
end

-- Swap the player's ride (and the ghost's) for `vehicleId`.
local function setVehicle(vehicleId: string)
	if bike and bike.vehicleId == vehicleId then
		return
	end
	local crashed = bike ~= nil and bike.debris ~= nil
	WinFx.stop() -- it may be holding the old ride
	if bike then
		BikeView.destroy(bike)
	end
	if ghostBike then
		BikeView.destroy(ghostBike)
	end
	ghostBike = BikeView.new(true, vehicleId)
	BikeView.setVisible(ghostBike, false)
	bike = BikeView.new(false, vehicleId)
	if crashed then
		BikeView.setVisible(bike, false)
	end
end

-- The ride that belongs on screen: the one being filmed or watched, or your own.
local function showVehicle()
	local w, prof = watching, profile
	setVehicle(Recording.ride() or (if w then w.vehicle elseif prof then prof.equipped else Vehicles.STARTER_ID))
end

local function dropClip()
	local view = levelView
	if stuck.from and view then
		LevelView.showBoards(view, true)
	end
	stuck.clip, stuck.from, stuck.over = nil, nil, nil
	Panels.GuideView.close()
end

-- Stop spectating. Whatever comes next loads its own level.
local function stopWatching()
	if not watching then
		return
	end
	watching = nil
	Remotes.Spectate:FireServer("stop")
	Panels.SpectateUi.show(nil)
	MenuUi.spectating()
	hud.phaseButton.Visible = hud.isTouch and not MenuUi.isOpen()
	showVehicle()
end

local stayOnLevel = false -- after a race, a click rides the same level again

-- `waitForServer`: a race level; the server starts the run itself at GO. `against`: the
-- shared run to race there.
local function loadLevel(id: string, waitForServer: boolean?, against: RunLink.Offer?)
	stopWatching()
	rival = against
	if against then
		Panels.RivalUi.setGhost(against)
	else
		Panels.RivalUi.clearGhost()
	end
	stayOnLevel = false
	filming.run = false
	filming.wait = nil
	filming.paused = false
	Panels.FilmUi.levelChanged()
	flyover = nil
	startState = nil
	CameraController.standBack()
	WinFx.stop()
	dropClip()
	clearEndScreens()
	if Weekly.isEndless(id) then
		-- The course is built once the server sends the seed (in infinite a new one every run). They all
		-- open the same way, so from the main menu this changes nothing on screen.
		levelId = id
		dailyTier = nil
		infiniteGen = nil
		if level ~= opening or not levelView then
			showLevel(opening)
		end
	else
		local nextLevel = LevelRegistry.get(id)
		if not nextLevel then
			return
		end
		levelId = id
		local daily = DailyLevels.parse(id)
		dailyTier = if daily then daily.tier else nil
		if not daily then
			lastLevelId = id
		end
		showLevel(nextLevel)
	end
	local b = bests[id]
	ghostData = if b then b.ghost else nil
	bestTicks = if b then b.ticks else nil
	runId = nil
	predictor = nil
	tape = nil
	endedAt = nil
	result = nil
	BikeView.reset(bike)
	BikeView.setVisible(bike, true) -- the map select hides it
	BikeView.setVisible(ghostBike, false)
	local name = if isInfinite() then endlessName() else level.def.name
	Hud.setLevelName(hud, name)
	LeaderboardUi.focus(levelId)
	requestedAt = -math.huge
	if waitForServer then
		awaitingStart = false
		return
	end
	startState = BikeSim.newState(level)
	local tip: string? = if level.def.cues then nil else "Hold to ride" -- the tutorial shows it
	local prof = profile
	if against then
		tip = `Beat {against.name}: {RunLink.goal(id, against.score, against.ticks)}`
	elseif id == Infinite.ID and prof and prof.infiniteOffer == "open" then
		tip = `Reach {InfiniteOffer.TARGET} points for {InfiniteOffer.SHARDS} shards`
	elseif Weekly.parse(id) then
		tip = "Same track for everyone, all week"
	end
	if dailyTier then
		for _, d in DailyLevels.on(DailyLevels.dayOf(serverTime())) do
			if d.id == id then
				tip = d.tip
			end
		end
	end
	Hud.showMessage(hud, string.upper(name), tip)
	requestStart()
end

-- What PLAY on the main menu rides, and its name: infinite once the tutorial has been
-- finished, the last level (the tutorial for a new player) until then.
local function playTarget(): (string, string)
	local prof = profile
	if prof and prof.tutorialDone then
		return Infinite.ID, Infinite.NAME
	end
	local last = LevelRegistry.get(lastLevelId) :: Track.CompiledLevel
	return lastLevelId, last.def.name
end

-- Drop whatever is going on and show the main menu over the start of an infinite run,
-- with your ride up close. The last level stays picked, but every way out of the menu
-- loads its level again.
local function openMenu()
	RaceUi.leave()
	Remotes.RequestStart:FireServer("") -- ends the run on the server too, so it counts right away
	local rode = levelId
	loadLevel(lastLevelId, true)
	LeaderboardUi.focus(rode) -- the leaderboard opens on what you just rode
	Hud.hideMessage(hud)
	CameraController.snap()
	CameraController.closeUp()
	showLevel(opening)
	menuState = BikeSim.newState(level)
	local _, playName = playTarget()
	MenuUi.open(playName)
end

-- Leave the menu and ride `id`, against a shared run if there is one: the camera pulls back
-- from the ride into the run.
local function leaveMenu(id: string, against: RunLink.Offer?)
	MenuUi.close()
	RaceUi.leave()
	loadLevel(id, false, against)
	if not GuiService.ReducedMotionEnabled then
		CameraController.launch()
	end
end

local function playFromMenu(id: string)
	leaveMenu(id, nil)
end

-- Fly past `id` behind the map select, from just before the part that its tile shows.
local function startFlyover(id: string)
	local map = LevelRegistry.get(id)
	if not map then
		return
	end
	showLevel(map)
	local x = math.max(map.def.startX, MapSketch.frame(map).x0 - K.FLY_RUN_UP)
	flyover = { x = x, y = Track.heightAt(map, x, 0) or 0, state = BikeSim.newState(map) }
	CameraController.snap()
end

local function flyPast(f: Flyover, dt: number)
	f.x += K.FLY_SPEED * dt
	if f.x > level.def.finishX then
		f.x = level.def.startX
		f.y = Track.heightAt(level, f.x, 0) or f.y
		CameraController.snap()
	end
	-- Follow the ground, or what's coming after a gap.
	local ground = Track.heightAt(level, f.x, 0) or Track.heightAt(level, f.x + K.FLY_LOOK, 0)
	if ground then
		f.y += (ground - f.y) * (1 - math.exp(-K.FLY_FOLLOW * dt))
	end
	local distance = math.max(K.FLY_DISTANCE, (CameraFrame.target(level, f.x, f.y, true)))
	-- The tiles cover the bottom of the screen, so the track sits above the middle.
	CameraController.update(f.x, f.y, dt, nil, distance, distance * K.FLY_LOWER)
	local view = levelView
	if view then
		LevelView.update(view, f.state, level, CameraController.focusX(), f.y, os.clock())
	end
end

local function onRunStarted(id: unknown, startedLevel: unknown, seed: unknown, raceId: unknown, film: unknown)
	-- A start that was still on its way when the menu opened.
	if MenuUi.isOpen() or watching or filming.paused then
		return
	end
	if typeof(id) ~= "number" or typeof(startedLevel) ~= "string" then
		return
	end
	WinFx.stop()
	dropClip()
	clearEndScreens()
	if startedLevel ~= levelId then
		-- The server can start a race run on another level; otherwise it's stale.
		if typeof(raceId) ~= "number" or not LevelRegistry.get(startedLevel) then
			return
		end
		loadLevel(startedLevel, true)
	end
	if isInfinite() then
		if not Infinite.isSeed(seed) then
			return
		end
		-- A fresh course every run (the weekly race: the same one); more pages arrive from the server as the bike goes.
		local lv, gen
		if typeof(film) == "table" then
			local f = film :: any
			lv, gen = FilmSpots.course(seed :: number, f.section, f.pages)
			marks.cleared = (Infinite.clearedPoints(gen.layout, f.state.maxX))
			marks.dist = Infinite.distancePoints(f.state.maxX)
		else
			lv, gen = Infinite.newCourse(seed :: number)
			marks.cleared = 0
			marks.dist = 0
		end
		infiniteGen = gen
		marks.goal = false
		marks.milestone = 0
		if typeof(film) == "table" then -- don't cheer for points it starts with
			marks.milestone = (marks.cleared + marks.dist + (film :: any).state.score) // K.MILESTONE * K.MILESTONE
		end
		marks.record = false
		showLevel(lv)
		local prof = profile
		local weekly = levelId ~= Infinite.ID
		if prof and not weekly then
			marks.best, marks.recent = prof.bestInfinite, prof.recentInfinite
		else
			-- The weekly race is a course of its own, with only its own best to beat.
			marks.best, marks.recent = if prof and prof.weekly.id == levelId then prof.weekly.best else 0, {}
		end
		showScoreLines()
	end
	runId = id
	local mine = Prediction.new(level, K.HISTORY_TICKS)
	predictor = mine
	filming.run = typeof(film) == "table"
	filming.wait = nil
	filming.seen = false
	if filming.run then
		local from = (film :: any).state :: Types.BikeState
		mine.state = BikeSim.clone(from)
		table.clear(mine.history)
		mine.history[from.tick] = BikeSim.clone(from)
		filming.wait = os.clock()
	end
	if raceId == nil then
		Panels.FilmUi.runStarted(level, mine.state.x, mine.state.y, filming.run)
	else
		Panels.FilmUi.showing(level)
	end
	tape = RunTape.new(mine.state)
	table.clear(pending)
	pendingFirst = 1
	accumulator = 0
	TapGuide.restart(tapGuide)
	endedAt = nil
	result = nil
	awaitingStart = false
	BikeView.reset(bike)
	CameraController.snap()
	Fx.clear()
	Hud.hideMessage(hud)
end

-- Where the bike is drawn and how fast it's going, for effects.
local function bikePose(): (number, number, number, number)
	local pos = bike.pivot.Position
	local p = predictor
	local vx = if p then p.state.vx else 0
	local _, _, angle = bike.pivot:ToOrientation()
	return pos.X, pos.Y, angle, vx
end

-- What the crash message says: why, and that shards picked up on a level are lost.
local function crashLine(reason: string?): string?
	if watching then
		return reason
	end
	local p, view = predictor, levelView
	local lost = 0
	if p and view and not isInfinite() and not filming.run then
		for _, i in p.state.shards do
			if not table.find(view.banked, i) then
				lost += 1
			end
		end
	end
	-- The tutorial says what to do better; that matters more than anything else here.
	local help = if reason and level.def.crashTips then level.def.crashTips[reason] else nil
	if help then
		return Device.words(help.text, help.touchText)
	end
	-- Elsewhere too, unless there are shards to tell about; but the second time in a row that
	-- it goes wrong at one spot, how to get past it comes first.
	if p and p.state.status == "crashed" and (lost == 0 or stuck.here >= 2) then
		local better = CrashTips.get(level, p.state)
		if better then
			return Device.words(better.text, better.touchText)
		end
	end
	if lost == 0 then
		return reason
	end
	local tip = `finish to keep {if lost == 1 then "that shard" else `those {lost} shards`}`
	return if reason then `{reason}  ·  {tip}` else tip
end

-- Remember where you crashed. The third time at one spot, a rider will show the way.
local function countCrash()
	stuck.here = 0
	local p = predictor
	if not p or watching or rival or filming.run or Panels.FilmUi.isFilming() or isInfinite() or RaceUi.isRacing() or level.def.checkpoints or Recording.isOn() then
		return
	end
	stuck.here = Guide.crashed(stuck.crashes, levelId, p.state.x)
	stuck.clip = if Guide.isDue(stuck.here) then Guide.clip(level, p.state.x) else nil
end

local function onCrash(reason: string?)
	if take then
		return -- no news, and in the way
	end
	countCrash()
	if isInfinite() and not watching and not filming.run then
		Hud.hold(hud) -- the XP and shards land during the end screen
	end
	Hud.showMessage(hud, "CRASHED", crashLine(reason), "crash")
end

local function crashFx()
	local x, y, _, vx = bikePose()
	local hit = Impact.crash(math.abs(vx))
	Fx.crash(x, y, vx, hit)
	-- Everything stops dead, so the view is thrown on the way you were going.
	CameraController.impact(hit, if vx >= 0 then 1 else -1, 0)
end

local wasInFront = false -- leading the race, last frame

local cannon = {
	told = false,
	gadget = nil :: number?,
	since = 0,
}

local function handleEvent(e: Types.SimEvent)
	Sfx.onEvent(e)
	if e.kind == "Flip" then
		BikeView.popOutline(bike, e.count)
		local x, y, angle, vx = bikePose()
		Fx.flip(x, y, angle, vx, e.count)
		Hud.popAtWorld(hud, bike.pivot.Position, "+1")
	elseif e.kind == "Land" then
		local hit = Impact.landing(e.flips, e.perfect, landSpeed)
		local x, y, angle, vx = bikePose()
		if e.flips > 0 then
			Hud.popLanding(hud, bike.pivot.Position, Hud.flipName(e.flips, e.perfect), hit.power)
			if e.perfect then
				BikeView.popPerfect(bike, e.flips)
				BikeView.lightTrail(bike, e.flips)
				if levelView then
					LevelView.celebrate(levelView, e.flips)
				end
			end
		end
		Fx.landing(x, y, angle, vx, e.perfect, hit, BikeView.burstColors(bike))
		BikeView.sink(bike, hit.dip)
		CameraController.impact(hit, math.sin(angle), -math.cos(angle)) -- into the ground
	elseif e.kind == "Crash" then
		BikeView.explode(bike)
		crashFx()
		if levelView then
			LevelView.crashed(levelView)
		end
		onCrash(e.reason)
	elseif e.kind == "Back" then
		-- At a checkpoint again (the tutorial): the run goes on.
		BikeView.reset(bike)
		CameraController.snap()
		Fx.clear()
		Hud.hideMessage(hud)
	elseif e.kind == "PhaseStart" then
		local x, y, _, vx = bikePose()
		local hit = Impact.phase()
		Fx.phaseStart(x, y, vx, hit, BikeView.phaseColor(bike))
		CameraController.impact(hit, if vx >= 0 then -1 else 1, 0) -- the ride leaps ahead of the view
	elseif e.kind == "ShardPickup" then
		local x, y, _, vx = bikePose()
		Fx.pickup(x, y, vx, "ice")
		-- Each shard on a level counts once, ever (faint ones are already yours).
		local view = levelView
		local had = view ~= nil and table.find(view.banked, e.index) ~= nil
		Hud.popAtWorld(hud, bike.pivot.Position, if had then "ALREADY YOURS" else "SHARD")
	elseif e.kind == "PhaseRefill" then
		local x, y, _, vx = bikePose()
		Fx.pickup(x, y, vx, "teal")
		Hud.popPoints(hud, "PHASE READY")
	elseif e.kind == "Gadget" then
		local view = levelView
		if view then
			LevelView.gadgetHit(view, e.index)
		end
		local x, y, _, vx = bikePose()
		if e.what == "chase" then
			Hud.popPoints(hud, "RUN!")
		elseif e.what ~= "enter" then
			Fx.pickup(x, y, vx, "teal")
		end
		if e.what == "fire" or e.what == "boost" then
			CameraController.impact(Impact.phase(), if vx >= 0 then -1 else 1, 0)
		end
	elseif e.kind == "ZoneFull" then
		Hud.popPoints(hud, "ZONE MAXED")
	elseif e.kind == "Finish" and not take then
		local go = RaceUi.goTime()
		local ticks = if go then math.max(0, math.floor((os.clock() - go) * Config.TICK_RATE)) else e.ticks
		Hud.showMessage(hud, Hud.formatTime(ticks), "FINISHED", "win")
		if not RaceUi.isRacing() and not watching and not filming.run then
			Hud.hold(hud) -- the XP and shards land during the finish sequence
		end
	end
end

local function onSnapshot(id: unknown, server: unknown)
	local p = predictor
	if id ~= runId or p == nil or typeof(server) ~= "table" then
		return
	end
	local authoritative = server :: Types.BikeState
	if typeof(authoritative.tick) ~= "number" then
		return
	end
	local wasRunning = p.state.status == "running"
	if not Prediction.reconcile(p, authoritative) then
		return
	end
	local fixed = p.state
	local recorded = tape
	if recorded then
		RunTape.fix(recorded, authoritative.tick, fixed.tick, p.history, not wasRunning and fixed.status == "running")
	end
	local lying = bike.debris ~= nil and fixed.down == 0
	if fixed.status == "running" and (lying or not wasRunning) then
		-- We predicted a crash the server didn't agree with; carry on.
		endedAt = nil
		dropClip()
		BikeView.reset(bike)
		clearEndScreens()
		Hud.hideMessage(hud)
	elseif fixed.status == "crashed" and wasRunning then
		BikeView.explode(bike)
		crashFx()
		Sfx.play("crash")
		onCrash(fixed.crashReason)
	end
	if fixed.status ~= "running" and endedAt == nil then
		endedAt = os.clock()
		pressesAtEnd = InputController.pressCount()
	end
end

-- The win animation you have equipped (the plain one if none).
local function equippedWin(): WinFx.Kind
	local prof = profile
	local id = if prof then prof.equippedFx else ""
	return if WinFx.isKind(id) then id :: WinFx.Kind else "basic"
end

-- Play a win animation where the bike is now. `underHud`: a level finish, with its
-- numbers on screen.
local function playWin(kind: WinFx.Kind, underHud: boolean?)
	local p = predictor
	local s = if p then p.state else nil
	if not s then
		return
	end
	WinFx.play(kind, { bike = bike, level = level, x = s.x, y = s.y, angle = s.angle, underHud = underHud })
end

local function offerClip(res: Types.RunResult)
	if RunTape.isGreat(res) and levelId ~= LevelRegistry.DEFAULT_ID and not RaceUi.isRacing() and not Recording.isOn() then
		Panels.Clips.offer()
	end
end

local function onRunResult(id: unknown, r: unknown)
	if id ~= runId or typeof(r) ~= "table" then
		return
	end
	local res = r :: Types.RunResult
	local toCome = Panels.FilmUi.isSlowMo() and not filming.seen and not RaceUi.isRacing()
	if res.kind == "crash" and (filming.slowMo or toCome) then
		-- After the slow motion. The ride may not have crashed here yet.
		filming.held = res
		local mine = predictor
		if mine and mine.state.status == "running" then
			mine.state.status = "crashed"
			endedAt = os.clock()
		end
		return
	end
	result = res
	resultAt = os.clock()
	if res.kind == "finish" then
		Panels.FilmUi.finished()
	end
	if typeof(res.bestTicks) == "number" then
		bestTicks = res.bestTicks
	end
	if res.film then
		-- Nothing to hand over, but it has to look like any other run.
		local mine = predictor
		if mine and mine.state.status == "running" then
			mine.state.status = if res.kind == "finish" then "finished" else "crashed"
			endedAt = os.clock()
		end
		if res.kind == "crash" then
			Hud.showMessage(hud, "CRASHED", res.reason, "crash")
		elseif res.kind == "invalid" then
			Hud.showMessage(hud, "RUN ENDED", res.reason)
		elseif res.ticks and res.stars and not isInfinite() then
			local th = Stars.thresholds(levelId)
			local win = equippedWin()
			local showWin = win ~= "basic" and not GuiService.ReducedMotionEnabled
			local nextId = LevelRegistry.nextId(levelId)
			local nextLevel = if nextId then LevelRegistry.get(nextId) else nil
			local nextName = if nextLevel then LevelNudge.shortName(nextLevel.def.name) else nil
			Hud.showMessage(hud, Hud.formatTime(res.ticks), "", nil)
			Panels.FinishUi.play({
				score = res.score,
				timeBonus = res.timeBonus or 0,
				stars = res.stars,
				two = th.two,
				three = th.three,
				xp = 0,
				shards = 0,
				raised = showWin,
			}, if nextName then "" else `{Device.press()} to ride again`, nil, nextName)
			if showWin then
				playWin(win, true)
			end
		end
		pressesAtEnd = InputController.pressCount()
		return
	end
	local xpGained = if typeof(res.xpGained) == "number" then res.xpGained else 0
	hud.friendXp = if typeof(res.friendXp) == "number" then res.friendXp else 0
	local shardsGained = if typeof(res.shardsGained) == "number" then res.shardsGained else 0
	-- A solo finish hands these over one by one (FinishUi), and so does an infinite run
	-- (InfiniteEndUi); any other run just shows them.
	local fullShow = res.kind == "finish" and res.ticks ~= nil and not isInfinite() and not RaceUi.isRacing()
	if not fullShow and not isInfinite() then
		clearEndScreens()
		Hud.gain(hud, "xp", xpGained)
		Hud.gain(hud, "shards", shardsGained)
	end
	local tap = Device.press()
	-- The server can end a run it couldn't follow while the bike is still going here. Stop
	-- it, or you'd ride on in a run that no longer counts.
	local p = predictor
	if p and p.state.status == "running" and (isInfinite() or res.kind == "invalid") then
		p.state.status = "crashed"
		endedAt = os.clock()
	end
	if isInfinite() then
		local breakdown = res.infinite
		if breakdown then
			local how = res.reason or "Run over"
			local paid = if typeof(res.offerShards) == "number" then res.offerShards else 0
			local goal: string?
			if levelId == Infinite.ID then
				goal = InfiniteOffer.line(if profile then profile.infiniteOffer else "none", res.score, paid)
			else
				goal = Weekly.line(res.bestScore or res.score, res.score, if typeof(res.weeklyShards) == "number" then res.weeklyShards else 0)
			end
			local against = rival
			if against then
				breakdown.previousBest = against.score -- the mark on the dial is theirs
			end
			local press = if res.tryLevel and not against then `{tap} to go on` else `{tap} to ride again`
			Panels.InfiniteEndUi.play(
				{ breakdown = breakdown, xp = xpGained, shards = shardsGained },
				how,
				if goal then `{goal}  ·  {press}` else press,
				res.standing,
				if against then against.name else nil
			)
			offerClip(res)
			if levelId == Infinite.ID and not Recording.isOn() then
				Panels.ShareUi.show(levelId)
			end
		end
		pressesAtEnd = InputController.pressCount()
		return
	end
	-- The end sequence has a button for the next level; anywhere else a line says it.
	local nextId = LevelRegistry.nextId(levelId)
	local nextLevel = if nextId then LevelRegistry.get(nextId) else nil
	local against = rival
	local verdict, won = nil, true
	if against and res.kind == "finish" and res.ticks then
		verdict, won = RunLink.verdict(against, res.score, res.ticks)
		stayOnLevel = not won -- a press tries again until you've beaten them
	end
	local nextName = if nextLevel and won then LevelNudge.shortName(nextLevel.def.name) else nil
	local retryHint = if otherDaily()
		then `{tap} for today's other daily level`
		elseif nextName then (if fullShow then nil else `{tap} for next level`)
		else `{tap} to ride again`
	if res.kind == "finish" and res.ticks then
		Guide.forget(stuck.crashes)
		local title = if res.isBest then `NEW BEST  {Hud.formatTime(res.ticks)}` else Hud.formatTime(res.ticks)
		local hints: { string } = {}
		local stars = if typeof(res.stars) == "number" then res.stars else 1
		local timeBonus = if typeof(res.timeBonus) == "number" then res.timeBonus else 0
		local th = Stars.thresholds(levelId)
		if verdict then
			table.insert(hints, verdict)
		elseif stars < Stars.MAX then
			-- What the next star needs, so it's clear what to chase.
			table.insert(hints, `{if stars >= 2 then th.three else th.two} for {Stars.text(stars + 1)}`)
		end
		if res.isBest then
			table.insert(hints, "Ghost saved")
		end
		if retryHint then
			table.insert(hints, retryHint)
		end
		local hint = table.concat(hints, "  ·  ")
		local mood: Hud.MessageMood? = if res.isBest then "win" else nil
		if fullShow then
			-- Your win animation plays below the numbers, which move up for it. With none
			-- equipped the finish stays as it is.
			local win = equippedWin()
			local showWin = win ~= "basic" and not GuiService.ReducedMotionEnabled
			Hud.showMessage(hud, title, "", mood)
			Panels.FinishUi.play({
				score = res.score,
				timeBonus = timeBonus,
				stars = stars,
				two = th.two,
				three = th.three,
				xp = xpGained,
				shards = shardsGained,
				raised = showWin,
			}, hint, res.standing, nextName)
			offerClip(res)
			if showWin then
				playWin(win, true)
			end
			if MapVote.isMap(levelId) and not Recording.isOn() then
				Panels.ShareUi.show(levelId)
			end
		else
			local points = if timeBonus > 0 then `{res.score} pts + {timeBonus} time` else `{res.score} pts`
			Hud.showMessage(hud, title, `{points}  ·  {hint}`, mood)
			Hud.showStars(hud, stars)
		end
	elseif res.kind == "crash" then
		Hud.showMessage(hud, "CRASHED", crashLine(res.reason), "crash")
	else
		Hud.showMessage(hud, "RUN ENDED", res.reason)
	end
	pressesAtEnd = InputController.pressCount()
end

-- The server built the next infinite page at `score`; build the same one here.
local function onInfinitePage(id: unknown, pageCount: unknown, score: unknown)
	local gen = infiniteGen
	if id ~= runId or not gen or not isInfinite() then
		return
	end
	if typeof(pageCount) ~= "number" or typeof(score) ~= "number" or pageCount ~= #gen.pages + 1 then
		return
	end
	Infinite.extend(level, gen, score)
	local view = levelView
	if view then
		if rival then
			view.banked = bankedShards()
		end
		LevelView.refresh(view, level)
	end
end

local function onGhost(id: unknown, data: unknown, ticks: unknown)
	if typeof(id) ~= "string" or not LevelRegistry.get(id) then
		return
	end
	local entry: Best = {
		ghost = if data ~= nil and Ghost.isValid(data) then data :: Types.GhostData else nil,
		ticks = if typeof(ticks) == "number" then ticks else nil,
	}
	bests[id] = entry
	if id == levelId and not watching then
		ghostData = entry.ghost
		bestTicks = entry.ticks
	end
end

local menuPreview = false -- the debug menu is showing another menu than your own

-- Say what just opened on the menu.
local function announceUnlock(features: { string })
	local pitch = ""
	for _, step in Unlocks.STEPS do
		if table.find(features, step.features[1]) then
			pitch = step.pitch
		end
	end
	local color = Skin.colors().outline
	Sfx.play("chime", 1.1, 0.6)
	Panels.AchievementsUi.banner({
		kind = "NEW ON THE MENU",
		name = Unlocks.title(features),
		desc = pitch,
		color = color,
		back = Skin.colors().panel,
	})
end

-- Show the menu features you have. `silent`: not news, just what was already there.
local function showUnlocked(unlocked: { string }, progress: Unlocks.Progress, silent: boolean)
	local new = MenuUi.setUnlocked(unlocked, progress, silent)
	if #new > 0 then
		announceUnlock(new)
	end
end

local function onProfile(data: unknown)
	if typeof(data) ~= "table" then
		return
	end
	local d = data :: any
	if typeof(d.shards) ~= "number" or typeof(d.owned) ~= "table" or typeof(d.equipped) ~= "string" then
		return
	end
	local view: ProfileView = {
		shards = d.shards,
		owned = d.owned,
		equipped = d.equipped,
		collected = if typeof(d.collected) == "table" then d.collected else {},
		bestInfinite = if typeof(d.bestInfinite) == "number" then d.bestInfinite else 0,
		firstRide = d.firstRide == true,
		weekly = LeaderboardUi.readWeek(d.weekly),
		recentInfinite = if typeof(d.recentInfinite) == "table" then d.recentInfinite else {},
		infiniteOffer = if typeof(d.infiniteOffer) == "string" then (d.infiniteOffer :: InfiniteOffer.State) else "none",
		xp = if typeof(d.xp) == "number" then d.xp else 0,
		boxes = if typeof(d.boxes) == "number" then d.boxes else 0,
		ownedFx = if typeof(d.ownedFx) == "table" then d.ownedFx else {},
		equippedFx = if typeof(d.equippedFx) == "string" then d.equippedFx else "",
		ownedSkins = if typeof(d.ownedSkins) == "table" then d.ownedSkins else {},
		equippedSkin = if typeof(d.equippedSkin) == "string" then d.equippedSkin else "",
		achieved = if typeof(d.achieved) == "table" then d.achieved else {},
		stats = if typeof(d.stats) == "table" then d.stats else {},
		stars = if typeof(d.stars) == "table" then d.stars else {},
		dailyStars = if typeof(d.dailyStars) == "table" then d.dailyStars else {},
		challenges = Challenges.sanitize(d.challenges),
		streak = Streak.sanitize(d.streak),
		nextLevel = if typeof(d.nextLevel) == "string" and LevelRegistry.get(d.nextLevel) then d.nextLevel else nil,
		levelCount = if typeof(d.levelCount) == "number" then d.levelCount else 1,
		tutorialDone = d.tutorialDone == true,
		levelsDone = if typeof(d.levelsDone) == "number" then d.levelsDone else 0,
		unlocked = if typeof(d.unlocked) == "table" then d.unlocked else Unlocks.upTo(),
		debug = d.debug == true,
	}
	local firstProfile = profile == nil
	profile = view
	if firstProfile and typeof(d.settings) == "table" then
		-- Saved settings apply once on join; after that the client's own toggles lead.
		Music.applySaved(d.settings)
		Graphics.applySaved(d.settings)
	end
	Hud.setSkin(hud, Recording.skin() or view.equippedSkin)
	Hud.setShards(hud, view.shards)
	Hud.setXp(hud, view.xp)
	Hud.setLevelStars(hud, view.stars)
	Hud.setNextLevel(hud, view.nextLevel)
	Panels.FinishUi.setGoal(NextGoal.pick(view, serverTime()))
	Panels.ShopUi.refresh(view)
	Panels.InventoryUi.refresh(view)
	Panels.AchievementsUi.refresh(view)
	MenuUi.refreshDaily()
	LeaderboardUi.refresh(view.weekly)
	Panels.ChallengesUi.refresh(view.challenges)
	Panels.StreakUi.refresh(view.streak)
	MenuUi.refreshStreak()
	MenuUi.setNextLevel(if view.nextLevel then (LevelRegistry.get(view.nextLevel) :: Track.CompiledLevel).def.name else nil)
	Panels.DebugUi.setAllowed(view.debug)
	showUnlocked(view.unlocked, {
		tutorialDone = view.tutorialDone,
		levels = view.levelsDone,
		playerLevel = (Progression.levelOf(view.xp)),
	}, firstProfile or menuPreview)
	menuPreview = false
	-- The menu opens before the saved profile arrives, so PLAY may change under it.
	local _, playName = playTarget()
	MenuUi.setPlayName(playName)
	local lv = levelView
	if lv and not watching then
		lv.banked = bankedShards()
	end
	showVehicle()
end

-- Spectate `player` (the owner of the game; the server refuses anyone else).
local function watchPlayer(player: Player)
	RaceUi.leave()
	Remotes.RequestStart:FireServer("") -- ends your own run
	loadLevel(Infinite.ID, true) -- a quiet place to wait until their run arrives
	MenuUi.close()
	Hud.closePanels(hud)
	watching = { id = player.UserId, name = player.DisplayName, vehicle = Vehicles.STARTER_ID }
	showVehicle()
	startState = BikeSim.newState(level)
	CameraController.snap()
	Fx.clear()
	hud.phaseButton.Visible = false -- it wouldn't do anything
	Panels.SpectateUi.show(player.UserId)
	MenuUi.spectating()
	Hud.setLevelName(hud, "Spectating")
	Hud.showMessage(hud, string.upper(player.DisplayName), "Between runs. The next one shows here")
	Remotes.Spectate:FireServer("watch", player.UserId)
end

-- Their run, from the start or from where they are now.
local function onWatchedRun(w: Watching, data: unknown)
	if typeof(data) ~= "table" then
		return
	end
	local d = data :: any
	if typeof(d.levelId) ~= "string" or typeof(d.state) ~= "table" then
		return
	end
	local id: string = d.levelId
	local lv: Track.CompiledLevel?
	local gen: Infinite.Generator? = nil
	if not Weekly.isEndless(id) then
		lv = LevelRegistry.get(id)
	elseif Infinite.isSeed(d.seed) then
		lv, gen = Infinite.rebuild(d.seed, d.pages)
	end
	if not lv then
		return
	end
	WinFx.stop()
	clearEndScreens()
	local daily = DailyLevels.parse(id)
	levelId = id
	dailyTier = if daily then daily.tier else nil
	infiniteGen = gen
	if level ~= lv or not levelView then
		showLevel(lv)
	end
	if levelView then
		levelView.banked = {}
	end
	local playback = Playback.new(lv, d.state)
	w.playback = playback
	w.over = nil
	w.vehicle = if typeof(d.vehicle) == "string" then d.vehicle else w.vehicle
	predictor = playback.predictor
	startState = nil
	accumulator = 0
	-- Joining halfway: don't pop the points they already had.
	marks.cleared = if gen then (Infinite.clearedPoints(gen.layout, d.state.maxX)) else 0
	marks.dist = Infinite.distancePoints(d.state.maxX)
	marks.milestone = math.huge -- someone else's run
	ghostData = nil
	bestTicks = nil
	endedAt = nil
	result = nil
	showVehicle()
	BikeView.reset(bike)
	CameraController.snap()
	Fx.clear()
	Hud.hideMessage(hud)
	Hud.setLevelName(hud, if gen then endlessName() else lv.def.name)
end

local function onSpectate(kind: unknown, a: unknown, b: unknown)
	if kind == "allowed" then
		Panels.SpectateUi.setAllowed()
		return
	end
	local w = watching
	if not w then
		return
	end
	local playback = w.playback
	if kind == "run" then
		onWatchedRun(w, a)
	elseif kind == "ticks" and playback and typeof(a) == "string" and typeof(b) == "table" then
		Playback.push(playback, a, b :: Types.BikeState)
	elseif kind == "page" and infiniteGen and typeof(a) == "number" then
		Infinite.extend(level, infiniteGen, a)
		if levelView then
			LevelView.refresh(levelView, level)
		end
	elseif kind == "over" then
		w.over = { at = os.clock(), reason = if typeof(a) == "string" then a else nil }
	elseif kind == "gone" and a == w.id then
		openMenu()
		Hud.showNotice(hud, `{w.name} left`)
	end
end

local function onFriendScore(name: unknown, score: unknown)
	if typeof(name) ~= "string" or typeof(score) ~= "number" then
		return
	end
	marks.friend = { name = name, score = score }
	if isInfinite() and runId and not watching then
		showScoreLines()
	end
end

local function onNotice(text: unknown)
	if typeof(text) == "string" and #text <= 120 then
		Hud.showNotice(hud, text)
	end
end

local function flushInputs(id: number)
	if #pending == 0 then
		return
	end
	local str = table.concat(pending)
	-- Respect the server's per-message cap.
	local maxLen = Config.Net.maxInputsPerMessage
	local offset = 0
	while offset < #str do
		local chunk = string.sub(str, offset + 1, offset + maxLen)
		Remotes.Inputs:FireServer(id, pendingFirst + offset, chunk)
		offset += #chunk
	end
	pendingFirst += #str
	table.clear(pending)
end

local function stepSimulation(p: Prediction.Predictor, id: number, dt: number)
	accumulator = math.min(accumulator + dt * tapGuide.rate, 0.25)
	local events: { Types.SimEvent } = {}
	local recorded = tape
	while accumulator >= Config.DT and p.state.status == "running" do
		accumulator -= Config.DT
		local input = 0
		if InputController.isHolding() then
			input += BikeSim.INPUT_HOLD
		end
		if InputController.consumePhase() then
			input += BikeSim.INPUT_PHASE
		end
		local before = p.state
		local wasAirborne, vx, vy = not before.grounded, before.vx, before.vy
		Prediction.step(p, input, events)
		local after = p.state
		if recorded then
			RunTape.add(recorded, input, after)
		end
		if wasAirborne and after.grounded then
			landSpeed = Impact.closing(vx, vy, after.angle)
		end
		table.insert(pending, InputCodec.encode(input))
	end
	flushInputs(id)
	for _, e in events do
		handleEvent(e)
	end
	if p.state.status ~= "running" and endedAt == nil then
		endedAt = os.clock()
		pressesAtEnd = InputController.pressCount()
	end
end

-- Play the run being watched up to now.
local function stepWatched(w: Watching, dt: number)
	local playback = w.playback
	if playback then
		local p = playback.predictor
		local wasRunning = p.state.status == "running"
		local events: { Types.SimEvent } = {}
		Playback.step(playback, dt, events)
		accumulator = math.min(playback.accumulator, Config.DT)
		local crashed = false
		for _, e in events do
			handleEvent(e)
			crashed = crashed or e.kind == "Crash"
		end
		if wasRunning and p.state.status ~= "running" then
			endedAt = os.clock()
			if p.state.status == "crashed" and not crashed then
				-- Only the server's state says so.
				BikeView.explode(bike)
				crashFx()
				Sfx.play("crash")
				onCrash(p.state.crashReason)
			end
		elseif p.state.status == "running" and (not wasRunning or (bike.debris and p.state.down == 0)) then
			endedAt = nil -- it looked like a crash here, but they rode on
			BikeView.reset(bike)
			Hud.hideMessage(hud)
		end
	end
	local over = w.over
	if over and os.clock() - over.at > K.WATCH_IDLE then
		w.over = nil
		Hud.showMessage(hud, string.upper(w.name), over.reason or "Between runs. The next one shows here")
	end
end

-- Put the ride back where the clip begins. It waits there until Roblox is filming.
local function startTake()
	local recorded = tape
	if not recorded then
		return
	end
	WinFx.stop()
	clearEndScreens()
	Hud.hideMessage(hud)
	local ride = RunTape.play(recorded, level)
	take = { ride = ride, presses = InputController.pressCount(), wrapAt = nil }
	predictor = ride.predictor
	runId = nil
	accumulator = 0
	endedAt = nil
	local s = ride.predictor.state
	marks.cleared = if infiniteGen then (Infinite.clearedPoints(infiniteGen.layout, s.maxX)) else 0
	marks.dist = Infinite.distancePoints(s.maxX)
	if levelView then
		levelView.banked = {} -- show the shards as they were
	end
	BikeView.reset(bike)
	BikeView.setVisible(bike, true)
	CameraController.snap()
	Fx.clear()
end

-- The clip is made, or it isn't going to be. Whatever comes next starts with a press, as it
-- does after any run.
local function endTake()
	take = nil
	Panels.Clips.clear()
	endedAt = endedAt or os.clock()
	pressesAtEnd = InputController.pressCount()
	local prof = profile
	if levelView then
		levelView.banked = if prof then prof.collected[levelId] or {} else {}
	end
end

local function stepTake(t: Take, dt: number)
	if InputController.pressCount() ~= t.presses then
		endTake()
		pressesAtEnd -= 1 -- this press goes on, like on any end screen
		return
	elseif not Panels.Clips.isFilming() then
		return
	end
	local ride = t.ride
	if not ride.over then
		local events: { Types.SimEvent } = {}
		RunTape.step(ride, dt, events)
		accumulator = ride.accumulator
		landSpeed = ride.landSpeed
		for _, e in events do
			handleEvent(e)
		end
	elseif not t.wrapAt then
		local now = os.clock()
		endedAt = now
		local win = equippedWin()
		if ride.predictor.state.status == "finished" and win ~= "basic" and not GuiService.ReducedMotionEnabled then
			playWin(win, true)
			t.wrapAt = now + K.WIN_TAIL
		else
			t.wrapAt = now + K.TAIL
		end
	elseif os.clock() >= t.wrapAt then
		Panels.Clips.wrap()
	end
end

-- After a level: go on to the next one (or the other daily level), or ride the last again.
local function goOn()
	local nextId = otherDaily() or LevelRegistry.nextId(levelId)
	if nextId then
		loadLevel(nextId)
	else
		requestStart()
	end
end

local function showInfiniteOffer()
	clearEndScreens()
	Hud.hideMessage(hud)
	local name = if isInfinite() then "" else level.def.name
	Panels.InfiniteOfferUi.open(string.upper(string.match(name, "^Level %d+") or "Level"))
end

-- Show the TRY INFINITE card if the player is due it, in place of going on. Once only.
local function offerInfinite(): boolean
	local prof = profile
	if not prof or prof.infiniteOffer ~= "ready" or dailyTier or Recording.isOn() or levelId == LevelRegistry.DEFAULT_ID then
		return false
	end
	prof.infiniteOffer = "open"
	Remotes.Shop:FireServer("offer")
	showInfiniteOffer()
	return true
end

local function showFirstRide()
	clearEndScreens()
	Hud.hideMessage(hud)
	local name = if isInfinite() then "" else level.def.name
	Panels.FirstRideUi.open(string.upper(string.match(name, "^Level %d+") or "Level"), if profile then profile.shards else 0)
end

-- Show the PICK YOUR FIRST RIDE card if the player is due it, in place of going on. Once only.
local function offerFirstRide(): boolean
	local prof = profile
	if not prof or not prof.firstRide or dailyTier or Recording.isOn() or levelId == LevelRegistry.DEFAULT_ID then
		return false
	end
	prof.firstRide = false
	Remotes.Shop:FireServer("firstRide")
	showFirstRide()
	return true
end

-- On to the next level after that card, on the new ride if one was picked.
local function goOnFromCard()
	-- From the debug menu there may be no finished level to go on from.
	local res = result
	if endedAt and res and res.kind == "finish" and not isInfinite() and not MenuUi.isOpen() then
		goOn()
	end
end

local function pickFirstRide(id: string)
	local v = Vehicles.get(id)
	local prof = profile
	if not v or not prof then
		return
	end
	Remotes.Shop:FireServer("buy", id)
	-- Ride off on it right away. If the server says no, its next profile puts the old one back.
	prof.equipped = id
	showVehicle()
	goOnFromCard()
	Sfx.play("chime", 1.1, 0.6)
	Panels.AchievementsUi.banner({
		kind = "YOUR NEW RIDE",
		name = v.name,
		desc = "There are more in the shop, on the menu",
		color = Skin.colors().outline,
		back = Skin.colors().panel,
	})
end

-- Have the rider show the way past the spot where you keep crashing, before the next run.
local function showTheWay(): boolean
	local c = stuck.clip
	if not c then
		return false
	end
	Guide.look(c, math.huge) -- whatever is left to work out
	if c.stage ~= "ready" then
		stuck.clip = nil
		return false
	end
	stuck.from = os.clock()
	pressesAtEnd = InputController.pressCount()
	Hud.hideMessage(hud)
	Panels.GuideView.open(hud)
	local view = levelView
	if view then
		LevelView.showBoards(view, false)
	end
	BikeView.setVisible(bike, false)
	BikeView.reset(ghostBike)
	Fx.clear()
	CameraController.snap()
	return true
end

-- Draw it: the rider, the level at that moment, and what to press.
local function drawClip(c: Guide.Clip, dt: number)
	local wasPhasing = c.state.phaseTime > 0
	Guide.play(c, dt)
	local s = c.state
	local x, y, angle, t = Guide.pose(c)
	BikeView.setVisible(ghostBike, true)
	BikeView.update(ghostBike, x, y, angle, 0, s.phaseTime > 0, dt)
	if s.phaseTime > 0 and not wasPhasing then
		Fx.phaseStart(x, y, s.vx, Impact.phase(), nil)
		Sfx.play("phaseStart")
	end
	local wantDistance, wantLower = CameraFrame.target(level, x, y, s.grounded, t)
	CameraController.update(x, y, dt, nil, wantDistance, wantLower)
	local view = levelView
	if view then
		LevelView.update(view, s, level, CameraController.focusX(), CameraController.focusY(), t)
	end
	Panels.GuideView.update(c, x, y, dt)
	if c.stage == "over" and not stuck.over then
		stuck.over = os.clock()
	end
end

-- Point a new player who crashed early in infinite at `id`, in place of riding again.
local function showLevelNudge(id: string)
	clearEndScreens()
	Hud.hideMessage(hud)
	Panels.LevelNudgeUi.open(id)
end

local function nudge(res: Types.RunResult): boolean
	local id = res.tryLevel
	if rival then
		return false
	end
	if typeof(id) ~= "string" or not LevelRegistry.get(id) or not isInfinite() or Recording.isOn() then
		return false
	end
	res.tryLevel = nil -- once per run
	Remotes.Shop:FireServer("nudge")
	showLevelNudge(id)
	return true
end

-- FILM was opened: stop riding, so nothing happens behind the panel.
local function pauseForFilm()
	filming.paused = true
	awaitingStart = false
	if runId and endedAt == nil then
		Remotes.Film:FireServer("pause")
		Panels.FilmUi.brokenOff()
	end
	clearEndScreens()
	dropClip()
	Hud.hideMessage(hud)
	runId = nil
end

local function resumeFromFilm()
	if filming.paused then
		filming.paused = false
		endedAt = nil
		result = nil
		requestedAt = -math.huge
		requestStart()
	end
end

-- The slow motion replay of a crash, if that's on: from the crash until the result shows.
local function stepSlowMo(p: Prediction.Predictor, dt: number)
	local replay = filming.slowMo
	if not replay then
		if filming.seen or p.state.status ~= "crashed" or endedAt == nil then
			return
		elseif not Panels.FilmUi.isSlowMo() or watching or RaceUi.isRacing() then
			return
		end
		replay = FailReplay.new(p.history, p.state.tick)
		filming.slowMo = replay
		filming.seen = true
	end
	local beat: FailReplay.Beat? = "done"
	if replay then
		local wasPlaying = FailReplay.isPlaying(replay)
		beat = FailReplay.step(replay, dt)
		if wasPlaying and InputController.pressCount() ~= filming.presses then
			beat = "done" -- a press skips the rest
		end
	end
	if beat == "start" then
		filming.presses = InputController.pressCount()
		WinFx.stop()
		Fx.clear()
		BikeView.reset(bike)
		Hud.hideMessage(hud)
	elseif beat == "hit" then
		BikeView.explode(bike)
		crashFx()
		Sfx.play("crash")
	elseif beat == "done" then
		filming.slowMo = nil
		if not bike.debris then
			BikeView.explode(bike)
		end
		pressesAtEnd = InputController.pressCount()
		local held = filming.held
		filming.held = nil
		if held then
			onRunResult(runId, held)
		else
			Hud.showMessage(hud, "CRASHED", crashLine(p.state.crashReason), "crash")
		end
	end
end

local function maybeRetry()
	if watching or take or filming.paused or filming.slowMo then
		return
	end
	local now = os.clock()
	if (awaitingStart or endedAt) and (dailyIsOver() or weeklyIsOver()) and not MenuUi.isOpen() then
		-- Midnight UTC passed: back to the menu, where the new pair (or race) is waiting.
		if awaitingStart or result == nil or now - resultAt > 4 then
			local news = if dailyTier then "New daily levels are out!" else "A new weekly race is out!"
			awaitingStart = false
			endedAt = nil
			openMenu()
			Hud.showNotice(hud, news)
		end
		return
	end
	if awaitingStart then
		if now - requestedAt > K.START_RETRY then
			requestStart() -- the request or its answer was lost (or hit the server cooldown)
		end
		return
	end
	local ended = endedAt
	if ended == nil or Panels.FirstRideUi.isOpen() or Panels.InfiniteOfferUi.isOpen() or Panels.LevelNudgeUi.isOpen() then
		return
	end
	local from = stuck.from
	if from then
		if now - from < K.GUIDE_SETTLE then
			pressesAtEnd = InputController.pressCount()
		end
		local over = stuck.over
		if InputController.pressCount() ~= pressesAtEnd or (over and now - over > K.GUIDE_REST) then
			requestStart()
		end
		return
	end
	local res = result
	local pressed = InputController.pressCount() ~= pressesAtEnd
	if res then
		local sinceResult = now - resultAt
		local autoRetry = (filming.run or not isInfinite()) and res.kind ~= "finish" and sinceResult > K.CRASH_RETRY_DELAY
		if res.kind == "finish" and RaceUi.isRacing() then
			return -- wait for the race to end
		elseif pressed and sinceResult > K.MIN_RETRY_DELAY and Panels.InfiniteEndUi.skip() then
			-- The first press shows the full score; the next one rides again.
			pressesAtEnd = InputController.pressCount()
		elseif pressed and sinceResult > K.MIN_RETRY_DELAY and res.kind == "finish" and not stayOnLevel and not filming.run then
			local prof = profile
			if Panels.RivalUi.isWaiting() and levelId == LevelRegistry.DEFAULT_ID and prof and prof.tutorialDone then
				openMenu() -- the card with a friend's run is there
			elseif not offerFirstRide() and not offerInfinite() then
				goOn()
			end
		elseif autoRetry or (pressed and sinceResult > K.MIN_RETRY_DELAY) then
			if not showTheWay() and not nudge(res) then
				requestStart()
			end
		end
	elseif now - ended > K.RESULT_TIMEOUT then
		requestStart() -- server result never arrived; start fresh anyway
	end
end

local function onRender(dt: number)
	local p = predictor
	local id = runId
	local still = filming.wait
	if still and os.clock() - still > K.FILM_STILL and InputController.isHolding() then
		still = nil
		filming.wait = nil
		Hud.hideMessage(hud)
	end
	if p and id and p.state.status == "running" and not still then
		stepSimulation(p, id, dt)
		if p.state.maxX > level.def.startX + PlayerStats.MOVED then
			Panels.FilmUi.moved()
		end
	else
		InputController.consumePhase() -- presses between runs don't carry into the next one
	end
	local ahead = stuck.clip
	if ahead and ahead.stage == "looking" then
		Guide.look(ahead, K.LOOK_TICKS)
	end
	if take then
		stepTake(take, dt)
	end
	if p and id and not filming.paused then
		stepSlowMo(p, dt)
		if p.state.status == "crashed" then
			Panels.FilmUi.crashed()
		end
	end
	maybeRetry()
	local watched = watching
	if watched then
		stepWatched(watched, dt)
	end

	local flying = flyover
	if flying then
		flyPast(flying, dt)
	end
	local parked = if MenuUi.isOpen() then menuState elseif p == nil then startState else nil
	if parked then
		BikeView.update(bike, parked.x, parked.y, parked.angle, 0, false, dt)
		CameraController.update(parked.x, parked.y, dt)
		local view = levelView
		if view then
			LevelView.update(view, parked, level, CameraController.focusX(), parked.y, os.clock())
		end
	end

	local s = if p then p.state else nil
	local showing = if stuck.from then stuck.clip else nil
	if showing then
		drawClip(showing, dt)
	elseif p and s then
		-- Interpolate between the last two ticks for smooth motion at any frame rate.
		local prev = p.history[s.tick - 1] or s
		local alpha = if s.status == "running" then accumulator / Config.DT else 1
		local replay = filming.slowMo
		local slow = replay ~= nil and FailReplay.isPlaying(replay)
		if replay and slow then
			prev, s, alpha = FailReplay.pose(replay)
		end
		if prev.down > 0 then
			prev = s -- just put back at a checkpoint: be there, don't slide there
		elseif math.abs(s.x - prev.x) > 20 then
			prev = s -- through a portal
		end
		local x = prev.x + (s.x - prev.x) * alpha
		local y = prev.y + (s.y - prev.y) * alpha
		local angle = prev.angle + BikeSim.wrapAngle(s.angle - prev.angle) * alpha
		if not WinFx.isPlaying() then -- a win animation has the bike and camera
			BikeView.update(bike, x, y, angle, BikeSim.displayChain(s), s.phaseTime > 0, dt)
			local wantDistance, wantLower = CameraFrame.target(level, x, y, s.grounded, s.tick * Config.DT)
			if slow then
				wantDistance = math.min(wantDistance, K.SLOW_MO_DISTANCE)
			end
			CameraController.update(x, y, dt, math.sqrt(s.vx * s.vx + s.vy * s.vy), wantDistance, wantLower)
		end
		-- Sitting in a cannon, not knowing what to do: say it once.
		if s.gadget and not cannon.told and not watching and not slow then
			local g = (level.def.gadgets or {})[s.gadget]
			if s.gadget ~= cannon.gadget then
				cannon.gadget, cannon.since = s.gadget, os.clock()
			elseif g and g.kind == "cannon" and os.clock() - cannon.since > K.CANNON_WAIT then
				cannon.told = true
				Hud.popPoints(hud, if InputController.isHolding() then "LET GO TO FIRE" else "HOLD, THEN LET GO")
			end
		elseif not s.gadget then
			cannon.gadget = nil
		end
		Fx.update(dt, {
			x = x,
			y = y,
			angle = angle,
			vx = s.vx,
			vy = s.vy,
			riding = s.status == "running" and s.down == 0,
			grounded = s.grounded,
			phasing = s.phaseTime > 0,
		}, CameraController.focusX(), y)
		BikeView.steadyGlow(bike, Fx.flashLevel())
		RaceView.render(dt, x)

		local g = ghostData
		local gx, gy, ga = nil, 0, 0
		if g then
			gx, gy, ga = Ghost.poseAt(g, s.tick + alpha)
		end
		Panels.RivalUi.render(s.tick + alpha, not take and not WinFx.isPlaying() and not watched, dt)
		-- One kind of ghost at a time: yours stays home when you race someone else's.
		if gx and not take and not rival and not RaceView.hasGhosts() and not WinFx.isPlaying() and not Recording.isOn() and not filming.run then
			BikeView.setVisible(ghostBike, true)
			BikeView.update(ghostBike, gx, gy, ga, 0, false, dt)
		else
			BikeView.setVisible(ghostBike, false)
		end
		-- Moving pieces are drawn at the same moment as the bike; after the run ends they
		-- keep going on the wall clock.
		local simTime = if s.status == "running"
			then (s.tick - 1 + alpha) * Config.DT
			else s.tick * Config.DT + (os.clock() - (endedAt or os.clock()))
		local view = levelView
		if view then
			LevelView.update(view, s, level, CameraController.focusX(), CameraController.focusY(), simTime)
		end
	end
	local ready = profile ~= nil and (profile :: ProfileView).tutorialDone
	Panels.RivalUi.show(ready and MenuUi.isOpen() and not RaceUi.isCalling() and not Hud.isAnyPanelOpen(hud))
	local levelIndex = table.find(LevelRegistry.ORDER, levelId)
	local levelNumber = MusicMix.levelNumber(levelId, if levelIndex then levelIndex - 1 else nil) -- ORDER[1] is the tutorial
	local musicMode: MusicConfig.Mode = if RaceUi.isRacing()
		then "race"
		elseif MenuUi.isOpen() then "menu"
		elseif isInfinite() then "infinite"
		elseif dailyTier then (if dailyTier == "hard" then "dailyHard" else "dailyEasy")
		else MusicMix.levelMode(levelNumber)
	Music.update(dt, musicMode, s, Sfx.musicShare())
	-- The background cheers when you take the lead.
	local inFront = Music.isLeading()
	if inFront and not wasInFront and levelView and s and s.status == "running" then
		LevelView.celebrate(levelView, 2)
	end
	wasInFront = inFront
	local prof = profile
	local gen = infiniteGen
	local infScore: number? = nil
	if isInfinite() and gen and s then
		-- Pop the points for each section you get past.
		local cleared = Infinite.clearedPoints(gen.layout, s.maxX)
		if cleared > marks.cleared then
			Hud.popPoints(hud, `+{cleared - marks.cleared}  CLEARED`)
			marks.cleared = cleared
		end
		local dist = Infinite.distancePoints(s.maxX)
		if dist > marks.dist then
			Hud.popPoints(hud, `+{dist - marks.dist}  {dist * Config.Score.distanceMeters} m`)
			marks.dist = dist
		end
		local score = s.score + cleared + dist
		infScore = score
		-- A cheer at every 25 points, and once when you pass your own high score.
		local best = if prof and not watched and not rival and not filming.run and levelId == Infinite.ID then prof.bestInfinite else 0
		if score >= marks.milestone + K.MILESTONE then
			marks.milestone = score // K.MILESTONE * K.MILESTONE
			if s.status == "running" then
				Hud.popPoints(hud, `{marks.milestone} POINTS!`)
				if levelView then
					LevelView.celebrate(levelView, 3)
				end
			end
		end
		if not marks.record and best > 0 and score > best and s.status == "running" then
			marks.record = true
			Sfx.play("chime", 1.2, 0.6)
			Panels.AchievementsUi.banner({
				kind = "NEW HIGH SCORE",
				name = `You passed {best}`,
				desc = "Keep going!",
				color = Theme.shard,
				back = Skin.colors().panel,
			})
		end
		if Recording.isOn() or take or filming.run then
			ScoreLineView.clear() -- back with the next run
		elseif not watched and not filming.slowMo then
			ScoreLineView.update(level, gen.layout, score, s.score, s.maxX, CameraController.focusX(), CameraController.focusY(), dt)
		end
		if levelId == Infinite.ID and not rival and not marks.goal and score >= InfiniteOffer.TARGET and not watched and not filming.run and prof and prof.infiniteOffer == "open" then
			marks.goal = true
			Sfx.play("chime", 1.1, 0.6)
			Panels.AchievementsUi.banner({
				kind = "GOAL REACHED",
				name = `{InfiniteOffer.TARGET} points`,
				desc = `+{InfiniteOffer.SHARDS} shards when this run ends`,
				color = Theme.shard,
				back = Skin.colors().panel,
			})
		end
	end
	-- Race clock: from GO, through crashes, frozen when you finish.
	local raceTicks: number? = nil
	local go = RaceUi.goTime()
	if go and s then
		if raceFinishTicks == nil and s.status == "finished" then
			raceFinishTicks = math.max(0, math.floor((os.clock() - go) * Config.TICK_RATE))
		end
		raceTicks = raceFinishTicks or math.max(0, math.floor((os.clock() - go) * Config.TICK_RATE))
	end
	local infBest = 0
	if prof and not watched then
		infBest = if levelId == Infinite.ID then prof.bestInfinite elseif prof.weekly.id == levelId then prof.weekly.best else 0
	end
	Hud.update(hud, s, bestTicks, if isInfinite() then infBest else nil, infScore, raceTicks)
	local bikePos: Vector3? = if s and not WinFx.isPlaying() then bike.pivot.Position else nil
	Hud.followBike(hud, s, bikePos, dt)
	Panels.FilmUi.update(if s and not MenuUi.isOpen() and not watched and not go and hud.score.Visible then s.x else nil)
	TapView.update(hud, if s and not watched then TapGuide.step(tapGuide, level.def, s, InputController.isHolding(), dt) else nil, dt)
	Hud.updateHint(hud, level.def.hints, if s then s.x else -math.huge, s ~= nil and s.status == "running")
	HoldReadout.update(Recording.isAllowed() and not Recording.isOn() and not Panels.FilmUi.isFilming() and not MenuUi.isOpen() and not watched, s)
end

function RunController.start()
	hud = Hud.new(UserInputService.TouchEnabled)
	InputController.start()
	InputController.bindPhaseButton(hud.phaseButton)
	InputController.bindPressButton(Panels.FinishUi.build(hud))
	Panels.InfiniteEndUi.build(hud, CameraController.shake)
	Panels.InfiniteOfferUi.build(hud, {
		play = function()
			playFromMenu(Infinite.ID)
		end,
		later = goOnFromCard,
	})
	Panels.FirstRideUi.build(hud, { pick = pickFirstRide, later = goOnFromCard })
	Panels.Clips.build(hud, {
		start = startTake,
		over = function(title: string, about: string)
			endTake()
			local press = `{Device.press()} to ride on`
			Hud.showMessage(hud, title, if about ~= "" then `{about}  ·  {press}` else press)
		end,
	})
	Panels.LevelNudgeUi.build(hud, {
		play = playFromMenu,
		again = function()
			-- From the debug menu there may be no infinite run to follow.
			if endedAt and result and isInfinite() and not MenuUi.isOpen() then
				requestStart()
			end
		end,
	})
	setVehicle(Vehicles.STARTER_ID)
	Panels.ShardsUi.build(hud)
	Panels.ShopUi.build(hud)
	Panels.InventoryUi.build(hud)
	Panels.AchievementsUi.build(hud)
	Panels.ChallengesUi.build(hud)
	Panels.StreakUi.build(hud)
	Remotes.Streak.OnClientEvent:Connect(function(count: unknown, shards: unknown)
		if typeof(count) == "number" and typeof(shards) == "number" then
			Panels.StreakUi.paid(count, shards)
		end
	end)
	LeaderboardUi.build(hud, function(id: string)
		Hud.closePanels(hud)
		playFromMenu(id)
	end)
	Remotes.Achievement.OnClientEvent:Connect(function(id: unknown)
		if typeof(id) == "string" and #id <= 32 then
			Panels.AchievementsUi.popup(id)
		end
	end)
	Panels.DebugUi.build(hud, {
		playWin = function(kind: WinFx.Kind)
			playWin(kind)
		end,
		playDaily = playFromMenu,
		tryMenu = function(steps: number)
			openMenu()
			local levels = if steps == 0 then 0 else Unlocks.STEPS[steps].levels
			local progress = { tutorialDone = steps > 0, levels = levels, playerLevel = 1 }
			showUnlocked(Unlocks.upTo(math.max(steps - 1, 0)), progress, true)
			showUnlocked(Unlocks.upTo(steps), progress, false)
			menuPreview = true
		end,
		testBox = function(reward: Progression.Reward)
			BoxOpening.play(reward)
		end,
		testMapSelect = RaceUi.testSelect,
		testRaceCall = RaceUi.testCall,
		testInfiniteOffer = showInfiniteOffer,
		testFirstRide = showFirstRide,
		testClip = function()
			if tape and result and endedAt and not MenuUi.isOpen() then
				Panels.Clips.offer(true)
			end
		end,
		testLevelNudge = function()
			showLevelNudge(LevelRegistry.ORDER[3])
		end,
	})
	Remotes.BoxOpened.OnClientEvent:Connect(function(reward: unknown)
		local r = BoxOpening.parse(reward)
		if r then
			Hud.closePanels(hud)
			-- The prize is already banked; the counter shows it once the box is off the screen.
			Hud.holdShards(hud)
			BoxOpening.play(r, function()
				Hud.release(hud, "shards")
				Hud.gain(hud, "shards", if r.kind == "shards" then r.amount else r.duplicate or 0)
			end)
		end
	end)
	Panels.SpectateUi.build(hud, { watch = watchPlayer, stop = openMenu })
	Panels.LookupUi.build(hud)
	Panels.FilmUi.build(hud, {
		isRiding = function(): boolean
			return not MenuUi.isOpen()
		end,
		canOpen = function(): string?
			return if RaceUi.isRacing() then "Not during a race" elseif watching then "Stop spectating first" else nil
		end,
		opened = pauseForFilm,
		closed = resumeFromFilm,
		toggleClean = function()
			Recording.toggle()
		end,
	})
	Remotes.Film.OnClientEvent:Connect(function(kind: unknown)
		if kind == "allowed" then
			Panels.FilmUi.setAllowed()
		end
	end)
	Music.start()
	Panels.SettingsUi.build(hud)
	Panels.ShareUi.build(hud)
	Graphics.bind(function()
		if levelView then
			LevelView.repaint(levelView)
		end
	end)
	Sfx.start()
	GlassFx.start()
	Fx.start()
	Skin.bind(function()
		if levelView then
			LevelView.repaint(levelView)
		end
	end)

	Remotes.RunStarted.OnClientEvent:Connect(onRunStarted)
	Remotes.Snapshot.OnClientEvent:Connect(onSnapshot)
	Remotes.RunResult.OnClientEvent:Connect(onRunResult)
	Remotes.Ghost.OnClientEvent:Connect(onGhost)
	Remotes.Profile.OnClientEvent:Connect(onProfile)
	Remotes.Notice.OnClientEvent:Connect(onNotice)
	Remotes.FriendScore.OnClientEvent:Connect(onFriendScore)
	Remotes.InfinitePage.OnClientEvent:Connect(onInfinitePage)
	Remotes.Spectate.OnClientEvent:Connect(onSpectate)
	Panels.RivalUi.build(hud, function(o: RunLink.Offer)
		leaveMenu(o.levelId, o)
	end)
	Remotes.RunLink.OnClientEvent:Connect(function(data: unknown)
		if typeof(data) == "string" then
			Panels.ShareUi.answer(data)
			return
		end
		local o = Panels.RivalUi.parse(data)
		if not o then
			return
		end
		Panels.RivalUi.set(o)
		local prof = profile
		if prof and not prof.tutorialDone then
			Hud.showNotice(hud, `{o.name}'s run waits for you after the tutorial`)
		end
	end)
	Remotes.RunLink:FireServer("ready")
	Remotes.RacePos.OnClientEvent:Connect(function(list: unknown)
		if typeof(list) == "table" then
			RaceView.set(list :: { Types.RiderPos })
		end
	end)
	RaceUi.build(hud, {
		onSelect = function(): string
			RaceView.clear()
			raceFinishTicks = nil
			MenuUi.close()
			local first = if MapVote.isMap(lastLevelId) then lastLevelId else MapVote.MAPS[1]
			loadLevel(lastLevelId, true) -- off whatever you were riding
			BikeView.setVisible(bike, false)
			return first
		end,
		onPreview = startFlyover,
		onCancelled = openMenu,
		onTested = function(id: string)
			loadLevel(id)
		end,
		onCountdown = function(raceLevel: string)
			loadLevel(raceLevel, true)
			-- Everyone waits at the start line, with their ride in view.
			startState = BikeSim.newState(level)
			CameraController.snap()
		end,
		onEnded = function()
			RaceView.clear()
			stayOnLevel = true
		end,
		onFinished = function(name: string, place: number)
			local me = Players.LocalPlayer
			if place == 1 and me and name == me.DisplayName then
				playWin(equippedWin())
			end
		end,
	})

	RunService:BindToRenderStep("PhaseFlipperRun", Enum.RenderPriority.Camera.Value + 1, onRender)

	local entries: { Hud.LevelEntry } = {}
	for _, id in LevelRegistry.ORDER do
		local def = (LevelRegistry.get(id) :: Track.CompiledLevel).def
		table.insert(entries, { id = id, name = def.name })
	end
	table.insert(entries, { id = Infinite.ID, name = "INFINITE" })
	Hud.buildLevelSelect(hud, entries, playFromMenu)
	MenuUi.build(hud, {
		play = function()
			local id = playTarget()
			playFromMenu(id)
		end,
		menu = openMenu,
		daily = playFromMenu,
		dailyStars = dailyStars,
	})

	local me = Players.LocalPlayer
	if me then
		local function showFriends()
			local n = me:GetAttribute(Friends.ATTRIBUTE)
			Hud.setFriends(hud, if typeof(n) == "number" then n else 0)
		end
		me:GetAttributeChangedSignal(Friends.ATTRIBUTE):Connect(showFriends)
		showFriends()
	end

	Recording.start(hud, {
		setVehicle = setVehicle,
		restore = function()
			local prof = profile
			if prof then
				Hud.setSkin(hud, prof.equippedSkin)
				showVehicle()
			end
		end,
	})

	Hud.followDevice(hud, MenuUi.followDevice)
	PadMenu.start(hud, {
		menu = openMenu,
		back = function()
			-- Not in the middle of a run: a slip of the thumb would end it.
			if watching or (endedAt and result and not RaceUi.isRacing()) then
				openMenu()
			end
		end,
	})

	openMenu()
end

return RunController
