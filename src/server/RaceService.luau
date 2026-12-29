--!strict
-- Races and duels. Everyone in a race rides the same level at the same time; each
-- player's run is an ordinary server-checked run (RunManager), and this service only
-- groups them, counts down, shares positions so racers can see each other, and ranks
-- the finishers. A crash restarts you at the start of the level, and the race goes on;
-- your race time keeps running from GO through every crash until you finish.
--
-- Race: the first to join the queue opens a race, and everyone on the server gets a card
-- to join it. Once two players are in, it waits a few seconds for more, then starts. With
-- enough riders on the server one also opens by itself every Config.Race.autoEvery
-- seconds; winning one of those with 3 stars pays shards (see `raceBonus`). A race with only
-- one or two riders is filled up with ghosts: recorded runs of real players on that map
-- (server/GhostPool), so there's always someone to race. They ride from GO like everyone
-- else and take a place in the standings, but never change what a race pays.
-- Duel: challenge one player in the server; if they accept, the two of you race. Either way everyone first picks a map (shared/MapVote settles which one it is),
-- then comes the countdown.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local AchievementService = require("./AchievementService")
local BestTimes = require("./BestTimes")
local BikeSim = require(ReplicatedStorage.Shared.BikeSim)
local Config = require(ReplicatedStorage.Shared.Config)
local DuelService = require("./DuelService")
local FriendService = require("./FriendService")
local Friends = require(ReplicatedStorage.Shared.Friends)
local GhostPick = require(ReplicatedStorage.Shared.GhostPick)
local GhostPool = require("./GhostPool")
local GhostRun = require(ReplicatedStorage.Shared.GhostRun)
local LevelRegistry = require(ReplicatedStorage.Shared.LevelRegistry)
local MapVote = require(ReplicatedStorage.Shared.MapVote)
local Profiles = require("./Profiles")
local Remotes = require("./Remotes")
local Rivals = require(ReplicatedStorage.Shared.Rivals)
local RunManager = require("./RunManager")
local ShopService = require("./ShopService")
local Stars = require(ReplicatedStorage.Shared.Stars)
local Telemetry = require("./Telemetry")
local Types = require(ReplicatedStorage.Shared.Types)
local Vehicles = require(ReplicatedStorage.Shared.Vehicles)

local R = Config.Race

type RaceGhost = {
	name: string, -- as shown: "Bob's ghost"
	vehicle: string,
	ticks: number, -- when it finishes, from GO
	ride: GhostRun.Player,
}

type Race = {
	id: number,
	players: { Player },
	phase: "select" | "reveal" | "go", -- picking a map, showing which it is, countdown and race
	phaseEnds: number, -- os.clock() when select or reveal is over
	picks: { [Player]: string },
	picksChanged: boolean, -- since they were last sent
	levelId: string, -- "" until the map is settled
	startAt: number, -- os.clock() of GO (set when the countdown starts)
	started: boolean,
	duel: boolean,
	ghosts: { RaceGhost },
	pair: { Player }, -- a duel's two riders, also after one has left
	server: boolean, -- it opened by itself: winning can pay shards
	starters: number, -- riders at GO
	bonus: number, -- shards the winner got on top
	finishTicks: { [Player]: number },
	finishOrder: { Player },
	furthest: { [Player]: number },
	endsAt: number,
	lastPos: number,
}

type Invite = { from: Player, at: number }

local RaceService = {}

local queue: { Player } = {}
local startsAt: number? = nil -- os.clock() when the queue becomes a race
local solo = false -- ...and it's only waiting in case someone joins the one rider in it
local auto = false -- the open race is one that started by itself
local callAt: number? = nil -- when to call everyone to the open race; nil if none is open
local lastCall = -math.huge -- when the last race was opened to everyone
local told: { [Player]: boolean } = {} -- who knows about the open race
local nextAuto = os.clock() + R.autoEvery
local races: { [number]: Race } = {}
local raceOf: { [Player]: Race } = {}
local invites: { [Player]: Invite } = {} -- invited player -> invite
local nextRaceId = 1
local rng = Random.new()
local lastRequest: { [Player]: number } = {}

local function send(player: Player, kind: string, data: { [string]: any })
	Remotes.RaceState:FireClient(player, kind, data)
end

local function names(list: { Player }): { string }
	local out = {}
	for _, p in list do
		table.insert(out, p.DisplayName)
	end
	return out
end

local function sendQueue()
	local left = if startsAt then math.max(0, math.ceil(startsAt - os.clock())) else nil
	for _, p in queue do
		send(p, "queue", { count = #queue, startsIn = left })
	end
end

-- Nothing to join any more: take the card off everyone's screen.
local function closeCall()
	local list = told
	told = {}
	callAt = nil
	auto = false
	solo = false
	startsAt = nil
	for p in list do
		if p.Parent then
			send(p, "callEnd", {})
		end
	end
end

-- Races are for anyone past the tutorial, also before RACE is on their menu: they get the
-- card like everyone else.
local function canRace(player: Player): boolean
	return Profiles.hasFeature(player, "levels")
end

-- One rider in the queue: how long to wait for others before they race ghosts.
local function waitAlone(player: Player)
	local wait = R.ghostWaitAlone
	for _, p in Players:GetPlayers() do
		if p ~= player and not raceOf[p] and canRace(p) then
			wait = R.ghostWait
			break
		end
	end
	solo = true
	startsAt = os.clock() + wait
end

local function removeFromQueue(player: Player)
	local i = table.find(queue, player)
	if i then
		table.remove(queue, i)
		if not auto then
			if #queue == 0 then
				closeCall()
			elseif #queue < 2 then
				waitAlone(queue[1])
			end
		end
		sendQueue()
	end
end

-- Tell everyone who doesn't know yet and is free to join. Runs every second while a race
-- is open, so riders who just got here or came out of another race hear of it too.
local function callEveryone()
	local now = os.clock()
	if not callAt or now < callAt or (startsAt and startsAt - now < 3) then
		return
	end
	local left = if startsAt then startsAt - now else nil
	for _, p in Players:GetPlayers() do
		if not told[p] and not raceOf[p] and not table.find(queue, p) and canRace(p) then
			told[p] = true
			lastCall = now
			send(p, "call", {
				from = if auto or not queue[1] then nil else queue[1].DisplayName,
				seconds = math.min(R.callTime, left or R.callTime),
				startsIn = left,
			})
		end
	end
end

-- Every so often a race opens by itself, if there are riders for it.
local function stepAuto(now: number)
	local riders, free = 0, 0
	for _, p in Players:GetPlayers() do
		if canRace(p) then
			riders += 1
			if not raceOf[p] then
				free += 1
			end
		end
	end
	if riders < R.autoRiders then
		nextAuto = math.max(nextAuto, now + R.autoGrace)
	elseif now >= nextAuto and free >= 2 and not startsAt then
		nextAuto = now + R.autoEvery
		auto = true
		startsAt = now + R.autoWait
		callAt = now
		told = {} -- also those who passed on the race somebody was waiting in
		sendQueue()
		callEveryone()
	end
end

-- Everyone in: show the map select.
local function createRace(list: { Player }, duel: boolean, server: boolean)
	local race: Race = {
		id = nextRaceId,
		players = list,
		phase = "select",
		phaseEnds = os.clock() + R.selectTime,
		picks = {},
		picksChanged = false,
		levelId = "",
		startAt = math.huge,
		started = false,
		duel = duel,
		ghosts = {},
		pair = if duel then table.clone(list) else {},
		server = server,
		starters = 0,
		bonus = 0,
		finishTicks = {},
		finishOrder = {},
		furthest = {},
		endsAt = math.huge,
		lastPos = 0,
	}
	nextRaceId += 1
	races[race.id] = race
	local riders = {}
	for _, p in list do
		table.insert(riders, { id = p.UserId, name = p.DisplayName })
	end
	for _, p in list do
		raceOf[p] = race
		removeFromQueue(p)
		invites[p] = nil
		RunManager.cancel(p)
		race.furthest[p] = -math.huge
		send(p, "select", { seconds = R.selectTime, riders = riders, duel = duel })
	end
end

local function sendPicks(race: Race)
	race.picksChanged = false
	local list = {}
	for p, levelId in race.picks do
		table.insert(list, { id = p.UserId, levelId = levelId })
	end
	for _, p in race.players do
		send(p, "picks", { picks = list })
	end
end

-- Too few riders in this race, so ghosts join it?
local function wantsGhosts(race: Race): boolean
	return not race.duel and #race.players <= R.ghostRiders
end

-- Yields. Read what `addGhosts` needs while the map is being shown.
local function fetchGhosts(race: Race)
	for _, p in race.players do
		task.spawn(BestTimes.load, p, race.levelId)
	end
	GhostPool.fetch(race.levelId)
end

local function newGhost(name: string, vehicle: string, ticks: number, run: GhostRun.Run?): RaceGhost?
	local ride = if run then GhostRun.unpack(run) else nil
	return if ride
		then { name = name, vehicle = if Vehicles.get(vehicle) then vehicle else Vehicles.STARTER_ID, ticks = ticks, ride = ride }
		else nil
end

-- Fill the race up with ghosts about as fast as its riders. With none on this map yet, a
-- rider on their own gets their own best run.
local function addGhosts(race: Race)
	if #race.ghosts > 0 or not wantsGhosts(race) then
		return
	end
	local skip: { [number]: boolean } = {}
	local total, known = 0, 0
	for _, p in race.players do
		skip[p.UserId] = true
		local best = BestTimes.get(p, race.levelId)
		if best then
			total += best.ticks
			known += 1
		end
	end
	local pace = if known > 0 then total / known else nil
	for _, e: GhostPick.Entry in GhostPool.choose(race.levelId, pace, R.ghostFill - #race.players, skip) do
		local ghost = newGhost(`{e.name}'s ghost`, e.vehicle, e.ticks, e.run)
		if ghost then
			table.insert(race.ghosts, ghost)
		end
	end
	local alone = if #race.players == 1 then race.players[1] else nil
	local best = if alone then BestTimes.get(alone, race.levelId) else nil
	if #race.ghosts == 0 and alone and best then
		local prof = Profiles.get(alone)
		local vehicle = if prof then prof.equipped else Vehicles.STARTER_ID
		local ghost = newGhost("Your best run", vehicle, best.ticks, GhostRun.fromGhost(best.ghost))
		if ghost then
			table.insert(race.ghosts, ghost)
		end
	end
end

-- Time's up: settle on a map and show it.
local function settleMap(race: Race)
	sendPicks(race)
	local picks = {}
	for _, p in race.players do
		if race.picks[p] then
			table.insert(picks, race.picks[p])
		end
	end
	local levelId, why = MapVote.decide(picks, #race.players, function(n: number): number
		return rng:NextInteger(1, n)
	end)
	race.levelId = levelId
	race.phase = "reveal"
	race.phaseEnds = os.clock() + R.revealTime
	if wantsGhosts(race) then
		task.spawn(fetchGhosts, race)
	end
	for _, p in race.players do
		send(p, "chosen", { levelId = levelId, why = why, seconds = R.revealTime })
	end
end

-- In a duel, the score between you and the other rider so far (nil if there is none yet).
local function duelScore(race: Race, player: Player): string?
	local a, b = race.pair[1], race.pair[2]
	if not a or not b then
		return nil
	end
	local r = DuelService.recordOf(player, if player == a then b else a)
	return if r then Rivals.score(r) else nil
end

local function startCountdown(race: Race)
	race.phase = "go"
	addGhosts(race)
	local riders = names(race.players)
	for _, g in race.ghosts do
		table.insert(riders, g.name)
	end
	race.startAt = os.clock() + R.countdown
	race.endsAt = race.startAt + R.maxTime
	local level = LevelRegistry.get(race.levelId)
	local levelName = if level then level.def.name else race.levelId
	for _, p in race.players do
		send(p, "countdown", {
			raceId = race.id,
			levelId = race.levelId,
			levelName = levelName,
			seconds = R.countdown,
			riders = riders,
			duel = race.duel,
			score = duelScore(race, p),
		})
	end
end

local function standings(race: Race): { Types.RaceStanding }
	local out: { Types.RaceStanding } = {}
	local ghosts = table.clone(race.ghosts)
	table.sort(ghosts, function(a: RaceGhost, b: RaceGhost): boolean
		return a.ticks < b.ticks
	end)
	-- Ghosts always finish, so their times are known from the start.
	local nextGhost = 1
	local function ghostsBefore(ticks: number)
		while nextGhost <= #ghosts and ghosts[nextGhost].ticks < ticks do
			local g = ghosts[nextGhost]
			table.insert(out, { place = 0, name = g.name, ticks = g.ticks, x = 0 })
			nextGhost += 1
		end
	end
	for _, p in race.finishOrder do
		ghostsBefore(race.finishTicks[p])
		table.insert(out, { place = 0, name = p.DisplayName, ticks = race.finishTicks[p], x = race.furthest[p] })
	end
	ghostsBefore(math.huge)
	local rest: { Player } = {}
	for _, p in race.players do
		if race.finishTicks[p] == nil then
			table.insert(rest, p)
		end
	end
	table.sort(rest, function(a: Player, b: Player): boolean
		return (race.furthest[a] or -math.huge) > (race.furthest[b] or -math.huge)
	end)
	for _, p in rest do
		table.insert(out, { place = 0, name = p.DisplayName, ticks = nil, x = race.furthest[p] or 0 })
	end
	for i, st in out do
		st.place = i
	end
	return out
end

-- Put a duel that got as far as GO in both riders' records. Whoever leaves loses; if
-- neither finished in time, nobody won.
local function recordDuel(race: Race)
	local a, b = race.pair[1], race.pair[2]
	if a and b and race.started then
		DuelService.record(a, b, race.finishOrder[1] or (if #race.players == 1 then race.players[1] else nil))
	end
end

local function endRace(race: Race)
	races[race.id] = nil
	recordDuel(race)
	local table_ = standings(race)
	for i, p in race.finishOrder do
		-- Riding against ghosts only has no win XP, or it could be farmed.
		local bonus = if race.starters < 2 then 0 elseif i == 1 then R.winXp elseif i == 2 then R.winXp // 2 else 0
		if bonus > 0 and p.Parent then
			Profiles.addXp(p, bonus + Friends.extraXp(bonus, FriendService.count(p)))
			ShopService.sendProfile(p)
		end
	end
	for _, p in race.players do
		if raceOf[p] == race then
			raceOf[p] = nil
			if p.Parent then
				send(p, "result", {
					standings = table_,
					duel = race.duel,
					score = duelScore(race, p),
					bonus = race.bonus,
				})
			end
		end
	end
end

-- The bonus for the winner of a server race who also got 3 stars (the ones their finish
-- shows). Pays it, and returns what to tell them.
local function raceBonus(race: Race, winner: Player, s: Types.BikeState): string?
	if not race.server then
		return nil
	end
	if race.starters < R.rewardRiders then
		return `You won! Races with {R.rewardRiders} or more riders pay shards`
	end
	if Stars.rate(race.levelId, s.score, s.finishTick or s.tick).stars < Stars.MAX then
		return `You won! With {Stars.text(Stars.MAX)} it pays {R.rewardShards} shards`
	end
	race.bonus = Profiles.payRace(winner)
	Telemetry.earned(winner, "Server races")
	return `You won with {Stars.text(Stars.MAX)}  +{race.bonus} shards!`
end

-- Has everyone still in the race crossed the line? (Riders who left don't count, whether
-- they had finished or not.)
local function allFinished(race: Race): boolean
	for _, p in race.players do
		if race.finishTicks[p] == nil then
			return false
		end
	end
	return true
end

local function leaveRace(player: Player)
	local race = raceOf[player]
	if not race then
		return
	end
	raceOf[player] = nil
	race.picks[player] = nil
	race.picksChanged = true
	local i = table.find(race.players, player)
	if i then
		table.remove(race.players, i)
	end
	RunManager.cancel(player)
	if #race.players == 0 then
		races[race.id] = nil
		recordDuel(race)
	elseif not race.started and #race.players == 1 then
		-- Nobody left to race against, so it's off.
		local last = race.players[1]
		races[race.id] = nil
		raceOf[last] = nil
		send(last, "left", { notice = `{player.DisplayName} left, so the race is off` })
	elseif
		allFinished(race)
		or (race.started and #race.players == 1 and #race.finishOrder == 0 and #race.ghosts == 0)
	then
		-- Nobody left to wait for, or everyone else left: the last rider wins by default.
		endRace(race)
	end
end

local function onRunEnd(player: Player, levelId: string, s: Types.BikeState, runStart: number)
	local race = raceOf[player]
	if not race or not race.started or levelId ~= race.levelId then
		return
	end
	race.furthest[player] = math.max(race.furthest[player] or -math.huge, s.maxX)
	if s.status == "finished" and race.finishTicks[player] == nil then
		-- Race time runs from GO, not from your latest restart: the time already gone
		-- when this run started (crashes and restarts included) plus this run's ticks.
		local before = math.max(0, math.floor((runStart - race.startAt) * Config.TICK_RATE + 0.5))
		race.finishTicks[player] = before + (s.finishTick or s.tick)
		table.insert(race.finishOrder, player)
		local first = #race.finishOrder == 1 -- of the riders who are really here
		local place = #race.finishOrder
		for _, g in race.ghosts do
			if g.ticks < race.finishTicks[player] then
				place += 1
			end
		end
		local note = if place == 1 and race.starters >= 2 then raceBonus(race, player, s) else nil
		for _, p in race.players do
			send(p, "finished", { name = player.DisplayName, place = place, note = if p == player then note else nil })
		end
		if first then
			-- Only a real race counts as a win (a solo race can't happen: it needs two).
			local unlocked = #race.players >= 2 and AchievementService.onRaceWin(player)
			if unlocked or race.bonus > 0 then
				ShopService.sendProfile(player)
			end
			race.endsAt = math.min(race.endsAt, os.clock() + R.afterFirst)
		end
		if allFinished(race) then
			endRace(race)
		end
	end
end

-- Which level a player's race is on (nil until GO), and the race id.
local function raceFor(player: Player): (string?, number?)
	local race = raceOf[player]
	if not race then
		return nil, nil
	end
	if not race.started or race.finishTicks[player] ~= nil then
		return nil, race.id -- in a race, but nothing to (re)start right now
	end
	return race.levelId, race.id
end

local function throttled(player: Player): boolean
	local now = os.clock()
	if now - (lastRequest[player] or -math.huge) < 0.3 then
		return true
	end
	lastRequest[player] = now
	return false
end

local function playerById(id: unknown): Player?
	if typeof(id) ~= "number" then
		return nil
	end
	return Players:GetPlayerByUserId(id)
end

-- A racer picked a map, or changed their mind.
local function onPick(player: Player, levelId: unknown)
	local race = raceOf[player]
	if race and race.phase == "select" and MapVote.isMap(levelId) and race.picks[player] ~= levelId then
		race.picks[player] = levelId :: string
		race.picksChanged = true
		if #race.players == 1 then
			race.phaseEnds = math.min(race.phaseEnds, os.clock() + R.pickedAlone) -- nobody to wait for
		end
	end
end

-- Show `target` a challenge from `from`, if both are free. `joined`: they came to this
-- server for it.
local function offerDuel(from: Player, target: Player, joined: boolean): boolean
	if raceOf[target] or raceOf[from] then
		return false
	end
	invites[target] = { from = from, at = os.clock() }
	local r = DuelService.recordOf(target, from)
	send(target, "invite", {
		fromId = from.UserId,
		fromName = from.DisplayName,
		seconds = R.inviteTime,
		joined = joined,
		score = if r then Rivals.score(r) else nil,
	})
	Remotes.Notice:FireClient(from, `Duel sent to {target.DisplayName}`)
	return true
end

local function onRace(player: Player, action: unknown, arg: unknown)
	if action == "pick" then
		-- Not throttled, so a last-second change always counts. It costs nothing: `step`
		-- passes picks on, at its own pace.
		onPick(player, arg)
		return
	end
	if throttled(player) then
		return
	end
	if action == "duel" and not Profiles.hasFeature(player, "race") then
		return -- not on their menu yet (shared/Unlocks)
	end
	if action == "join" then
		-- Anyone past the tutorial can answer a call; opening a race takes the menu's RACE.
		local allowed = if callAt then canRace(player) else Profiles.hasFeature(player, "race")
		if not allowed then
			send(player, "callEnd", {})
			return
		end
		if raceOf[player] or table.find(queue, player) then
			return
		end
		table.insert(queue, player)
		told[player] = true
		local now = os.clock()
		if not callAt then
			callAt = math.max(now, lastCall + R.callCooldown)
			callEveryone()
		end
		if not auto then
			if #queue == 1 then
				waitAlone(player)
			elseif solo or not startsAt then
				solo = false
				startsAt = now + R.queueWait
			end
		end
		sendQueue()
	elseif action == "leave" then
		removeFromQueue(player)
		leaveRace(player)
		send(player, "left", {})
	elseif action == "duel" then
		local target = playerById(arg)
		if not target or target == player then
			return
		end
		if not Profiles.hasFeature(target, "race") then
			Remotes.Notice:FireClient(player, `{target.DisplayName} hasn't unlocked racing yet`)
			return
		end
		if not offerDuel(player, target, false) then
			Remotes.Notice:FireClient(player, `{target.DisplayName} is busy racing`)
		end
	elseif action == "accept" or action == "decline" then
		local invite = invites[player]
		local from = playerById(arg)
		if not invite or invite.from ~= from or os.clock() - invite.at > R.inviteTime then
			return
		end
		invites[player] = nil
		if action == "decline" then
			Remotes.Notice:FireClient(invite.from, `{player.DisplayName} said no to the duel`)
		elseif invite.from.Parent and not raceOf[invite.from] and not raceOf[player] then
			createRace({ invite.from, player }, true, false)
		end
	end
end

local function sendPositions(race: Race)
	local list: { Types.RiderPos } = {}
	for _, p in race.players do
		local s = RunManager.stateOf(p)
		if s then
			race.furthest[p] = math.max(race.furthest[p] or -math.huge, s.maxX)
			local prof = Profiles.get(p)
			table.insert(list, {
				id = p.UserId,
				name = p.DisplayName,
				vehicle = if prof then prof.equipped else "phaser",
				x = s.x,
				y = s.y,
				angle = s.angle,
				phasing = s.phaseTime > 0,
				chain = BikeSim.displayChain(s),
			})
		end
	end
	local tick = (os.clock() - race.startAt) * Config.TICK_RATE
	for i, g in race.ghosts do
		local pose = GhostRun.at(g.ride, tick)
		if pose then
			table.insert(list, {
				id = -i,
				name = g.name,
				vehicle = g.vehicle,
				x = pose.x,
				y = pose.y,
				angle = pose.angle,
				phasing = pose.phasing,
				chain = pose.chain,
				ghost = true,
			})
		end
	end
	for _, p in race.players do
		Remotes.RacePos:FireClient(p, list)
	end
end

local function step()
	local now = os.clock()
	-- Queue: start once its time is up, or the race is full. One rider races ghosts.
	local due = startsAt ~= nil and now >= startsAt
	if #queue >= 1 and (due or #queue >= R.maxRacers) then
		local list = {}
		for i = 1, math.min(#queue, R.maxRacers) do
			table.insert(list, queue[i])
		end
		local server = auto
		auto = false
		createRace(list, false, server)
	elseif due then
		closeCall() -- one that opened by itself, and nobody wanted in
	end
	for _, race in races do
		if race.phase == "select" then
			if now >= race.phaseEnds then
				settleMap(race)
			elseif race.picksChanged and now - race.lastPos >= R.posEvery then
				race.lastPos = now
				sendPicks(race)
			end
			continue
		elseif race.phase == "reveal" then
			if now >= race.phaseEnds then
				startCountdown(race)
			end
			continue
		end
		if not race.started and now >= race.startAt then
			race.started = true
			race.starters = #race.players
			addGhosts(race) -- if they weren't there yet at the countdown
			if race.starters == 1 and #race.ghosts == 0 then
				Remotes.Notice:FireClient(race.players[1], "No ghosts on this map yet. Finish it and yours is the first")
			end
			for _, p in race.players do
				RunManager.startRaceRun(p, race.levelId, race.id)
			end
		end
		if race.started and now - race.lastPos >= R.posEvery then
			race.lastPos = now
			sendPositions(race)
		end
		if now >= race.endsAt then
			endRace(race)
		end
	end
	for target, invite in invites do
		if now - invite.at > R.inviteTime then
			invites[target] = nil
		end
	end
end

function RaceService.start()
	RunManager.hooks.raceFor = raceFor
	RunManager.hooks.onRunEnd = onRunEnd
	Remotes.Race.OnServerEvent:Connect(onRace)
	DuelService.start(function(from: Player, target: Player): boolean
		return offerDuel(from, target, true)
	end)
	local lastSecond = 0
	RunService.Heartbeat:Connect(function()
		step()
		if os.clock() - lastSecond >= 1 then
			lastSecond = os.clock()
			stepAuto(lastSecond)
			callEveryone()
			sendQueue()
		end
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		removeFromQueue(player)
		leaveRace(player)
		invites[player] = nil
		told[player] = nil
		lastRequest[player] = nil
		for target, invite in invites do
			if invite.from == player then
				invites[target] = nil
			end
		end
	end)
end

return RaceService
