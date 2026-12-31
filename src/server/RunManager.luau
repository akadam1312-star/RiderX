--!strict
-- Server-authoritative runs. The client sends only its per-tick inputs; the server
-- replays them through the same BikeSim, so score, flips, crashes and finish times
-- are decided here. Inputs can't arrive faster than real time (plus a little
-- slack), and a run that falls too far behind real time is ended.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local AchievementService = require("./AchievementService")
local BestTimes = require("./BestTimes")
local BikeSim = require(ReplicatedStorage.Shared.BikeSim)
local ChallengeService = require("./ChallengeService")
local Config = require(ReplicatedStorage.Shared.Config)
local DailyLevels = require(ReplicatedStorage.Shared.DailyLevels)
local FriendScores = require("./FriendScores")
local FilmSpots = require(ReplicatedStorage.Shared.FilmSpots)
local FriendService = require("./FriendService")
local Friends = require(ReplicatedStorage.Shared.Friends)
local Ghost = require(ReplicatedStorage.Shared.Ghost)
local GhostRun = require(ReplicatedStorage.Shared.GhostRun)
local Infinite = require(ReplicatedStorage.Shared.Infinite)
local InputCodec = require(ReplicatedStorage.Shared.InputCodec)
local Leaderboard = require(ReplicatedStorage.Shared.Leaderboard)
local Leaderboards = require("./Leaderboards")
local LevelRegistry = require(ReplicatedStorage.Shared.LevelRegistry)
local ProfileData = require(ReplicatedStorage.Shared.ProfileData)
local Profiles = require("./Profiles")
local Progression = require(ReplicatedStorage.Shared.Progression)
local PlayerStats = require(ReplicatedStorage.Shared.PlayerStats)
local Remotes = require("./Remotes")
local RunClock = require(ReplicatedStorage.Shared.RunClock)
local ShopService = require("./ShopService")
local Stars = require(ReplicatedStorage.Shared.Stars)
local StreakService = require("./StreakService")
local Telemetry = require("./Telemetry")
local Track = require(ReplicatedStorage.Shared.Track)
local Types = require(ReplicatedStorage.Shared.Types)
local Weekly = require(ReplicatedStorage.Shared.Weekly)

-- A road infinite mode has built before: its seed, and the score each page was added at.
export type Course = { seed: number, pages: { number } }

-- A run that is over, with its recording.
export type Recorded = {
	levelId: string,
	level: Track.CompiledLevel,
	state: Types.BikeState,
	score: number, -- infinite: all of the points
	isBest: boolean, -- levels: a new best time
	seed: number?,
	pages: { number },
	run: GhostRun.Run,
}

type Run = {
	id: number,
	levelId: string,
	level: Track.CompiledLevel,
	state: Types.BikeState,
	queue: { number },
	queueHead: number,
	received: number, -- ticks of input received so far
	startClock: number,
	forgiven: number, -- seconds of lag forgiven so far (see shared/RunClock)
	ghost: Types.GhostData?, -- nil in infinite mode (no ghost there)
	daily: ("open" | "debug")?, -- a daily level: one of today's, or another tried from the debug menu
	seed: number?, -- infinite mode and weekly races: what the course is built from...
	pages: { number }, -- ...and the score each page after the first two was added at
	course: Course?, -- infinite mode: ridden again on the road of a run someone shared
	recorder: GhostRun.Recorder,
	gen: Infinite.Generator?, -- the same: builds more course as the bike gets near the end
	isRace: boolean, -- left out of the level statistics
	moved: boolean, -- got going, so it counts for the statistics
	film: boolean, -- a filming run (server/FilmService): counts for nothing at all
	section: number?, -- filming infinite: the section its road opens with
	firstTick: number, -- the tick it started at; 0 unless filming
	waiting: boolean, -- filming: the clock starts with the first input
}

-- Where a filming run starts.
export type FilmStart = { state: Types.BikeState, seed: number?, section: number?, pages: { number } }

-- What it takes to follow the player's run from here on, if they have one going.
export type Watchable = {
	levelId: string,
	seed: number?,
	section: number?,
	pages: { number },
	state: Types.BikeState,
}

type PlayerData = {
	nextRunId: number,
	run: Run?,
	lastStart: number,
	ghostSent: { [string]: number }, -- levelId -> best ticks last sent to the client
	loaded: { [string]: boolean },
	loading: { [string]: boolean },
}

local NetCfg = Config.Net

local RunManager = {}

local players: { [Player]: PlayerData } = {}

-- Set by the race service: which level a player's race is on (nil levelId while the
-- race hasn't started), and a callback when any run ends.
-- And by the spectate service, which follows every run as it is ridden.
type Hooks = {
	raceFor: ((Player) -> (string?, number?))?,
	-- (player, levelId, final state, os.clock() when the run started)
	onRunEnd: ((Player, string, Types.BikeState, number) -> ())?,
	onRunStart: ((Player) -> ())?,
	onTicks: ((Player, string, Types.BikeState) -> ())?, -- the inputs just ridden, and the state after them
	onPage: ((Player, number) -> ())?, -- infinite got a page, built at this score
	onRecorded: ((Player, Recorded) -> ())?, -- a run that counts is over
	courseFor: ((Player) -> Course?)?, -- infinite: the road of the run this player is racing
	onRunOver: ((Player, Types.BikeState, string?) -> ())?, -- however it ended; why, if the server cut it off
	-- For the film service: where this player's runs start, if not at the start, and every
	-- run as it is ridden.
	filmStart: ((Player, string) -> FilmStart?)?,
	filmTicks: ((Player, number, Watchable) -> ())?,
}
RunManager.hooks = {} :: Hooks
local rng = Random.new()

local function dataFor(player: Player): PlayerData
	local d = players[player]
	if not d then
		local fresh: PlayerData = { nextRunId = 1, run = nil, lastStart = -math.huge, ghostSent = {}, loaded = {}, loading = {} }
		players[player] = fresh
		return fresh
	end
	return d
end

local function sendGhostIfChanged(player: Player, d: PlayerData, levelId: string)
	if not d.loaded[levelId] then
		return -- sent once loading finishes
	end
	local best = BestTimes.get(player, levelId)
	local ticks = if best then best.ticks else 0
	if d.ghostSent[levelId] == ticks then
		return
	end
	d.ghostSent[levelId] = ticks
	Remotes.Ghost:FireClient(player, levelId, if best then best.ghost else nil, if best then best.ticks else nil)
end

-- XP for a run, however it ended, with the bonus for friends on the server. Tells the
-- player about a level up and sends the updated profile. Returns all of the XP, and how
-- much of it was the bonus.
local function grantXp(player: Player, run: Run): (number, number)
	local s = run.state
	local isInfinite = Weekly.isEndless(run.levelId)
	local base = Progression.runXp(s.totalFlips, s.status == "finished", s.maxX - run.level.def.startX, isInfinite)
	if base <= 0 then
		return 0, 0
	end
	local friends = FriendService.count(player)
	local extra = Friends.extraXp(base, friends)
	local xp = base + extra
	if Friends.countsAsTogether(base, friends) then
		Profiles.bumpStat(player, "friendRuns", 1, "add")
	end
	local before, after = Profiles.addXp(player, xp)
	if after > before then
		local box = Progression.boxesEarned(after) > Progression.boxesEarned(before)
		Remotes.Notice:FireClient(player, if box then `LEVEL {after}!  Loot box ready in the shop` else `LEVEL {after}!`)
	end
	ShopService.sendProfile(player)
	return xp, extra
end

local function infiniteScore(run: Run): number
	return Infinite.score(run.state, if run.gen then run.gen.layout else nil)
end

-- Challenge and achievement bookkeeping for a run that is over, however it ended. Always
-- sends the profile: the challenge panel shows the new counts.
local function runBookkeeping(player: Player, run: Run)
	local score = if Weekly.isEndless(run.levelId) then infiniteScore(run) else nil
	ChallengeService.onRunEnd(player, run.state, run.level.def.startX, score)
	AchievementService.onRunEnd(player, run.levelId, run.state.status == "finished")
	if run.moved then
		StreakService.onRide(player)
	end
	ShopService.sendProfile(player)
end

-- Bank the shards an infinite or weekly race run picked up. Every such run counts, however it ends:
-- there's no finish line, and the server rode it itself up to here. Not on a shared road,
-- where the same shards would be there every time.
local function bankInfinite(player: Player, run: Run): number
	return if Weekly.isEndless(run.levelId) and not run.course then Profiles.bankInfiniteShards(player, #run.state.shards) else 0
end

-- Your last score and your average only count runs that got going.
local function noteScore(player: Player, run: Run, score: number)
	if run.moved then
		Profiles.noteInfinite(player, score)
	end
end

-- Statistics for a run that is over (see Telemetry.rideEnded).
local function report(player: Player, run: Run, gaveUp: string?)
	if run.moved then
		local gen = run.gen
		local ride: Telemetry.Ride = {
			levelId = run.levelId,
			level = run.level,
			state = run.state,
			layout = if gen then gen.layout else nil,
			score = if gen then infiniteScore(run) else 0,
		}
		Telemetry.logRide(player, ride, gaveUp, run.isRace)
		if not run.isRace then
			Telemetry.rideEnded(player, ride, gaveUp)
		end
	end
end

-- Hand on the recording of a run that counts. On a shared road it's no use: you know what's
-- coming there. A weekly race has its own board instead.
local function recorded(player: Player, run: Run, isBest: boolean)
	local onRecorded = RunManager.hooks.onRecorded
	local ride = GhostRun.pack(run.recorder)
	if onRecorded and ride and not run.course and not Weekly.parse(run.levelId) then
		onRecorded(player, {
			levelId = run.levelId,
			level = run.level,
			state = run.state,
			score = if run.gen then infiniteScore(run) else run.state.score,
			isBest = isBest,
			seed = run.seed,
			pages = run.pages,
			run = ride,
		})
	end
end

local function runOver(player: Player, run: Run, reason: string?)
	local onOver = RunManager.hooks.onRunOver
	if onOver then
		onOver(player, run.state, reason)
	end
end

-- End the player's run without a result screen (left for another level, a race or the
-- game). What they did up to here counts as if they had crashed. `how` says what they left
-- for, for the statistics.
local function abandon(player: Player, d: PlayerData, how: string)
	local run = d.run
	d.run = nil
	if not run or run.film then
		return
	end
	runOver(player, run, nil)
	report(player, run, how)
	grantXp(player, run)
	recorded(player, run, false)
	if run.levelId == Infinite.ID and not run.course then
		local score = infiniteScore(run)
		noteScore(player, run, score)
		local isBest = Profiles.submitInfinite(player, score)
		local kept = bankInfinite(player, run)
		local won = Profiles.payInfiniteOffer(player, score)
		Telemetry.earned(player, "Infinite")
		if won > 0 then
			Remotes.Notice:FireClient(player, `+{won} shards for {score} points in infinite!`)
		elseif isBest then
			Remotes.Notice:FireClient(player, `New best in your last run: {score}!`)
		elseif kept > 0 then
			Remotes.Notice:FireClient(player, `+{kept} shards from your last run`)
		end
	elseif Weekly.parse(run.levelId) then
		local score = infiniteScore(run)
		Leaderboards.submit(player, run.levelId, score)
		local isBest, _, paid = Profiles.submitWeekly(player, run.levelId, score)
		local kept = bankInfinite(player, run) + paid
		Telemetry.earned(player, Weekly.NAME)
		if isBest then
			local extra = if kept > 0 then `, +{kept} shards` else ""
			Remotes.Notice:FireClient(player, `Your best of the week: {score}{extra}`)
		elseif kept > 0 then
			Remotes.Notice:FireClient(player, `+{kept} shards from your last run`)
		end
	end
	runBookkeeping(player, run)
end

-- `invalidReason`: the server cut the run off. `counts`: what was ridden before that still
-- gives XP and challenge progress (too much lag); without it, it doesn't (bad input).
local function endRun(player: Player, d: PlayerData, run: Run, invalidReason: string?, counts: boolean?)
	d.run = nil
	local s = run.state
	if run.film then
		local over: Types.RunResult = {
			kind = if invalidReason then "invalid" elseif s.status == "finished" then "finish" else "crash",
			reason = invalidReason or s.crashReason,
			score = s.score,
			flips = s.totalFlips,
			isBest = false,
			film = true,
		}
		if over.kind == "finish" and not Weekly.isEndless(run.levelId) then
			-- For the end screen only.
			local ticks = s.finishTick or s.tick
			local rate = Stars.rate(run.levelId, s.score, ticks)
			over.ticks, over.stars, over.timeBonus = ticks, rate.stars, rate.timeBonus
		end
		Remotes.Snapshot:FireClient(player, run.id, s)
		Remotes.RunResult:FireClient(player, run.id, over)
		return
	end
	runOver(player, run, invalidReason)
	local earned = invalidReason == nil or counts == true
	if earned then
		report(player, run, invalidReason)
	end
	local xpGained, friendXp = 0, 0
	if earned then
		xpGained, friendXp = grantXp(player, run)
	end
	local result: Types.RunResult
	if Weekly.isEndless(run.levelId) then
		-- No timer in infinite: the score is flip points plus distance, and a run that
		-- ended early on bad input still counts up to where it got.
		local layout = if run.gen then run.gen.layout else nil
		local score = infiniteScore(run)
		local isWeekly = Weekly.parse(run.levelId) ~= nil
		-- On a shared road you can learn what's coming, so it doesn't count for the high score.
		local ranked = run.course == nil
		local standing = if ranked then Leaderboards.finish(player, run.levelId, score) else nil
		local before = Profiles.get(player)
		local isBest, previousBest, offerShards, weeklyShards = false, if before then before.bestInfinite else 0, 0, 0
		if isWeekly then
			isBest, previousBest, weeklyShards = Profiles.submitWeekly(player, run.levelId, score)
		elseif ranked then
			noteScore(player, run, score)
			isBest = Profiles.submitInfinite(player, score)
			offerShards = Profiles.payInfiniteOffer(player, score)
		end
		if earned then
			recorded(player, run, isBest)
		end
		local gained = bankInfinite(player, run) + offerShards + weeklyShards
		Telemetry.earned(player, if isWeekly then Weekly.NAME else "Infinite")
		local p = Profiles.get(player)
		result = {
			kind = if invalidReason then "invalid" elseif s.status == "finished" then "finish" else "crash",
			reason = invalidReason or s.crashReason,
			score = score,
			flips = s.totalFlips,
			isBest = isBest,
			bestScore = math.max(previousBest, score),
			shardsGained = gained,
			xpGained = xpGained,
			friendXp = friendXp,
			infinite = Infinite.breakdown(s, layout, previousBest),
			offerShards = offerShards,
			weeklyShards = weeklyShards,
			tryLevel = if p and earned and not isWeekly then ProfileData.nudgeLevel(p, score) else nil,
			standing = standing,
		}
		Remotes.Snapshot:FireClient(player, run.id, s)
		Remotes.RunResult:FireClient(player, run.id, result)
		if isBest or gained > 0 then -- the one sent with the XP was before these
			ShopService.sendProfile(player)
		end
		if earned then
			runBookkeeping(player, run)
		end
		return
	end
	local best = BestTimes.get(player, run.levelId)
	if invalidReason then
		result = {
			kind = "invalid",
			reason = invalidReason,
			score = s.score,
			flips = s.totalFlips,
			bestTicks = if best then best.ticks else nil,
			isBest = false,
			xpGained = xpGained,
			friendXp = friendXp,
		}
	elseif s.status == "finished" then
		local ticks = s.finishTick or s.tick
		local isBest = BestTimes.submit(player, run.levelId, ticks, s.score, run.ghost :: Types.GhostData)
		recorded(player, run, isBest)
		local newBest = BestTimes.get(player, run.levelId)
		-- Shards only count once the level is finished, and only ones not banked before.
		local gained = Profiles.bankShards(player, run.levelId, s.shards)
		-- Stars from this run's score and time; a better rating pays the shard difference.
		local rate = Stars.rate(run.levelId, s.score, ticks)
		local starsAfter, starShards = 0, 0
		local standing: Types.Standing? = nil
		if run.daily == nil then
			local starsBefore, starsNow = Profiles.submitStars(player, run.levelId, rate.stars)
			starsAfter = starsNow
			starShards = Stars.shardsFor(starsNow) - Stars.shardsFor(starsBefore)
		elseif run.daily == "open" then
			local _, bestStars, paid = Profiles.submitDaily(player, run.levelId, rate.stars)
			starsAfter, starShards = bestStars, paid
			standing = Leaderboards.finish(player, run.levelId, Leaderboard.dailyValue(rate.rating, ticks))
		else
			starsAfter = rate.stars -- a debug try: rated, but not saved or paid
		end
		gained += starShards
		Telemetry.earned(player, if run.daily then "Daily levels" else "Levels")
		result = {
			kind = "finish",
			score = s.score,
			flips = s.totalFlips,
			ticks = ticks,
			bestTicks = if newBest then newBest.ticks else ticks,
			isBest = isBest,
			shardsGained = gained,
			xpGained = xpGained,
			friendXp = friendXp,
			stars = rate.stars,
			bestStars = starsAfter,
			starShards = starShards,
			timeBonus = rate.timeBonus,
			rating = rate.rating,
			standing = standing,
		}
		if gained > 0 or run.daily == "open" then -- the one sent with the XP was before these
			ShopService.sendProfile(player)
		end
	else
		result = {
			kind = "crash",
			reason = s.crashReason,
			score = s.score,
			flips = s.totalFlips,
			bestTicks = if best then best.ticks else nil,
			isBest = false,
			xpGained = xpGained,
			friendXp = friendXp,
		}
	end
	Remotes.Snapshot:FireClient(player, run.id, s)
	Remotes.RunResult:FireClient(player, run.id, result)
	sendGhostIfChanged(player, d, run.levelId)
	if earned then
		runBookkeeping(player, run)
	end
	local onEnd = RunManager.hooks.onRunEnd
	if onEnd and not invalidReason then
		onEnd(player, run.levelId, s, run.startClock)
	end
end

local function loadBest(player: Player, levelId: string)
	BestTimes.load(player, levelId)
	local d = players[player]
	if d and player.Parent then
		d.loaded[levelId] = true
		sendGhostIfChanged(player, d, levelId)
	end
end

-- Each level's best and ghost are loaded the first time the player starts it.
local function ensureLoaded(player: Player, d: PlayerData, levelId: string)
	if d.loaded[levelId] or d.loading[levelId] then
		return
	end
	d.loading[levelId] = true
	task.spawn(loadBest, player, levelId)
end

-- Start a run for `player` on `levelId` (infinite gets a fresh seed, a weekly race its own). `raceId` tags
-- runs that are part of a race, so the client knows to show it as one. `course`: infinite on
-- a road built before, page by page, and as hard as your own score calls for after that.
local function startRun(player: Player, d: PlayerData, levelId: string, raceId: number?, course: Course?)
	local old = d.run
	abandon(player, d, if old and old.levelId == levelId then "Restarted" else "Switched level")
	local week = Weekly.parse(levelId)
	local isInfinite = Weekly.isEndless(levelId)
	local now = os.clock()
	d.lastStart = now
	-- Infinite mode: a fresh random course every run (in a weekly race the same one all
	-- week). The client builds the same one from the seed.
	local filmStart = RunManager.hooks.filmStart
	local film = if filmStart and not raceId then filmStart(player, levelId) else nil
	local seed = if film then film.seed elseif week then Weekly.seed(week) elseif not isInfinite then nil elseif course then course.seed else rng:NextInteger(1, 2147483646)
	local level, gen
	if film and seed then
		level, gen = FilmSpots.course(seed, film.section, film.pages)
	elseif seed then
		level, gen = Infinite.newCourse(seed)
	else
		level = LevelRegistry.get(levelId) :: Track.CompiledLevel
	end

	local daily: ("open" | "debug")? = nil
	if DailyLevels.parse(levelId) then
		daily = if DailyLevels.isOpen(levelId, workspace:GetServerTimeNow()) then "open" else "debug"
	end

	-- Know your place on its leaderboard by the time the run ends.
	if film then
		-- It won't be on any.
	elseif isInfinite then
		Leaderboards.prepare(player, levelId) -- the board of either goes by its id
		if levelId == Infinite.ID then
			FriendScores.send(player)
		end
	elseif daily == "open" then
		Leaderboards.prepare(player, levelId)
	end

	local runId = d.nextRunId
	d.nextRunId += 1
	d.run = {
		id = runId,
		levelId = levelId,
		level = level,
		state = if film then BikeSim.clone(film.state) else BikeSim.newState(level),
		queue = {},
		queueHead = 1,
		received = 0,
		startClock = now,
		forgiven = 0,
		ghost = if isInfinite or film then nil else Ghost.newRecording(),
		seed = seed,
		pages = if film then table.clone(film.pages) else {},
		course = if film then nil else course,
		recorder = GhostRun.recorder(),
		gen = gen,
		daily = daily,
		isRace = raceId ~= nil,
		moved = false,
		film = film ~= nil,
		section = if film then film.section else nil,
		firstTick = if film then film.state.tick else 0,
		waiting = film ~= nil,
	}
	if not isInfinite then
		ensureLoaded(player, d, levelId)
		sendGhostIfChanged(player, d, levelId)
	end
	Remotes.RunStarted:FireClient(player, runId, levelId, seed, raceId, film)
	local onStart = RunManager.hooks.onRunStart
	if onStart and not film then
		onStart(player)
	end
end

local function onRequestStart(player: Player, levelId: unknown, again: unknown)
	if typeof(levelId) ~= "string" or #levelId > 64 then
		return
	end
	local d = dataFor(player)
	if levelId == "" then
		abandon(player, d, "Went to the menu")
		return
	end
	if os.clock() - d.lastStart < NetCfg.startCooldown then
		return
	end
	-- In a race you can only (re)start the race's level, and only once it has begun.
	local hooks = RunManager.hooks
	local raceLevel, raceId = nil, nil
	if hooks.raceFor then
		raceLevel, raceId = hooks.raceFor(player)
	end
	if raceId then
		if raceLevel then
			startRun(player, d, raceLevel, raceId)
		end
		return
	end
	if DailyLevels.parse(levelId) then
		-- Only today's (checked before the course is built). Debug users can try any.
		if not DailyLevels.isOpen(levelId, workspace:GetServerTimeNow()) and not ShopService.isDebugUser(player) then
			return
		end
	elseif Weekly.parse(levelId) then
		if not Weekly.isOpen(levelId, workspace:GetServerTimeNow()) then
			return
		end
	elseif levelId ~= Infinite.ID and not LevelRegistry.get(levelId) then
		return
	end
	-- `again`: infinite on the road of the run they are racing.
	local courseFor = hooks.courseFor
	local course = if again == true and levelId == Infinite.ID and courseFor then courseFor(player) else nil
	startRun(player, d, levelId, nil, course)
end

-- Start a race run (called by the race service when the countdown ends).
function RunManager.startRaceRun(player: Player, levelId: string, raceId: number)
	local d = players[player]
	if d and player.Parent then
		startRun(player, d, levelId, raceId)
	end
end

-- The player's current run state, if they have a run going.
function RunManager.stateOf(player: Player): Types.BikeState?
	local d = players[player]
	local run = d and d.run
	return if run then run.state else nil
end

local function watchableOf(run: Run): Watchable
	return { levelId = run.levelId, seed = run.seed, section = run.section, pages = run.pages, state = run.state }
end

-- nil for a filming run, which can't be watched.
function RunManager.watchable(player: Player): Watchable?
	local d = players[player]
	local run = d and d.run
	return if run and not run.film then watchableOf(run) else nil
end

-- Stop the player's run without a result, to change how the next one is filmed. Never in a
-- race.
function RunManager.pause(player: Player)
	local d = players[player]
	local run = d and d.run
	if d and run and not run.isRace then
		abandon(player, d, "Paused to film")
	end
end

-- Stop the player's run without a result (leaving a race).
function RunManager.cancel(player: Player)
	local d = players[player]
	if d then
		abandon(player, d, "Left the race")
	end
end

local function onInputs(player: Player, runId: unknown, firstTick: unknown, inputs: unknown)
	if typeof(runId) ~= "number" or typeof(firstTick) ~= "number" or typeof(inputs) ~= "string" then
		return
	end
	local d = players[player]
	local run = d and d.run
	if not run or run.id ~= runId then
		return -- stale run; ignore
	end
	if firstTick ~= run.received + 1 then
		endRun(player, d, run, "Input out of order")
		return
	end
	if not InputCodec.isValid(inputs, NetCfg.maxInputsPerMessage) then
		endRun(player, d, run, "Bad input")
		return
	end
	for i = 1, #inputs do
		table.insert(run.queue, InputCodec.at(inputs, i))
	end
	run.received += #inputs
	if run.waiting then
		run.waiting = false
		run.startClock = os.clock()
	end
	if #run.queue - run.queueHead + 1 > NetCfg.maxQueuedTicks then
		endRun(player, d, run, "Too much input")
	end
end

-- Sim events from one tick, reused every tick (achievements and challenges read them).
local tickEvents: { Types.SimEvent } = {}

local function advance(player: Player, d: PlayerData, run: Run, now: number)
	if run.waiting then
		return
	end
	local s = run.state
	local before = s.tick
	local firstInput = run.queueHead
	local elapsed = now - run.startClock
	local allowed = run.firstTick + math.floor(elapsed * Config.TICK_RATE) + NetCfg.tickSlack
	local q = run.queue
	while s.status == "running" and s.tick < allowed and run.queueHead <= #q do
		local input = q[run.queueHead]
		run.queueHead += 1
		BikeSim.step(s, input, run.level, tickEvents)
		if #tickEvents > 0 then
			if not run.film then
				local paid = ChallengeService.onEvents(player, s, tickEvents)
				local unlocked = AchievementService.onEvents(player, s, tickEvents)
				if paid or unlocked then
					ShopService.sendProfile(player)
				end
			end
			-- In the tutorial a crash doesn't end the run, but it's still a failed try.
			if s.down > 0 and not run.isRace and not run.film then
				report(player, run, nil)
			end
			table.clear(tickEvents)
		end
		local ghost = run.ghost
		if ghost then
			Ghost.record(ghost, s)
		end
		GhostRun.record(run.recorder, s, BikeSim.displayChain(s))
		-- Infinite: near the end of the built course, add the next page, as hard as the
		-- score so far calls for (in a weekly race, as hard as it is for everyone). The
		-- client is told the score so it builds the same page.
		local gen = run.gen
		if gen and Infinite.needsPage(gen, s.x) then
			local course = run.course
			local score = if Weekly.parse(run.levelId)
				then Weekly.pageScore(gen)
				else (if course then course.pages[#run.pages + 1] else nil) or infiniteScore(run)
			Infinite.extend(run.level, gen, score)
			table.insert(run.pages, score)
			Remotes.InfinitePage:FireClient(player, run.id, #gen.pages, score)
			local onPage = RunManager.hooks.onPage
			if onPage and not run.film then
				onPage(player, score)
			end
		end
		if s.tick % NetCfg.snapshotEvery == 0 then
			Remotes.Snapshot:FireClient(player, run.id, s)
		end
	end
	local onTicks = RunManager.hooks.onTicks
	if onTicks and run.queueHead > firstInput and not run.film then
		onTicks(player, table.concat(q, "", firstInput, run.queueHead - 1), s) -- one digit each
	end
	local filmTicks = RunManager.hooks.filmTicks
	if filmTicks and s.tick > before and not run.isRace then
		filmTicks(player, run.id, watchableOf(run))
	end
	-- Drop consumed inputs now and then so the queue doesn't grow for the whole run.
	if run.queueHead > 512 then
		run.queue = table.move(q, run.queueHead, #q, 1, {})
		run.queueHead = 1
	end

	if not run.moved and s.maxX > run.level.def.startX + PlayerStats.MOVED then
		run.moved = true
		if not run.isRace and not run.film then
			Telemetry.rode(player, run.levelId)
		end
	end

	local lag = elapsed - (s.tick - run.firstTick) / Config.TICK_RATE
	run.forgiven = RunClock.forgive(run.forgiven, lag, s.tick - before)
	if s.status ~= "running" then
		endRun(player, d, run, nil)
	elseif RunClock.isTooFarBehind(run.forgiven, lag) then
		endRun(player, d, run, "Connection too slow", true)
	end
end

function RunManager.start()
	Remotes.RequestStart.OnServerEvent:Connect(onRequestStart)
	Remotes.Inputs.OnServerEvent:Connect(onInputs)

	local function onPlayerAdded(player: Player)
		ensureLoaded(player, dataFor(player), LevelRegistry.DEFAULT_ID)
	end
	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, p in Players:GetPlayers() do
		onPlayerAdded(p)
	end
	Players.PlayerRemoving:Connect(function(player: Player)
		local d = players[player]
		if d then
			abandon(player, d, "Left the game") -- saves; the profile is still there
		end
		Telemetry.left(player)
		players[player] = nil
		BestTimes.forget(player)
	end)

	RunService.Heartbeat:Connect(function()
		local now = os.clock()
		for player, d in players do
			local run = d.run
			if run then
				advance(player, d, run, now)
			end
		end
	end)
end

return RunManager
