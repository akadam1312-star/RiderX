--!strict
-- Races and duels. Everyone in a race rides the same level at the same time; each
-- player's run is an ordinary server-checked run (RunManager), and this service only
-- groups them, counts down, shares positions so racers can see each other, and ranks
-- the finishers. A crash restarts you at the start of the level, and the race goes on;
-- your race time keeps running from GO through every crash until you finish.
--
-- Race: join the queue; once two players are in, it waits a few seconds for more,
-- then starts. Duel: challenge one player in the server; if they accept, the two of you
-- race. Either way everyone first picks a map (shared/MapVote settles which one it is),
-- then comes the countdown.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local AchievementService = require("./AchievementService")
local BikeSim = require(ReplicatedStorage.Shared.BikeSim)
local Config = require(ReplicatedStorage.Shared.Config)
local DuelService = require("./DuelService")
local LevelRegistry = require(ReplicatedStorage.Shared.LevelRegistry)
local MapVote = require(ReplicatedStorage.Shared.MapVote)
local Profiles = require("./Profiles")
local Remotes = require("./Remotes")
local Rivals = require(ReplicatedStorage.Shared.Rivals)
local RunManager = require("./RunManager")
local ShopService = require("./ShopService")
local Types = require(ReplicatedStorage.Shared.Types)

local R = Config.Race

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
	pair: { Player }, -- a duel's two riders, also after one has left
	finishTicks: { [Player]: number },
	finishOrder: { Player },
	furthest: { [Player]: number },
	endsAt: number,
	lastPos: number,
}

type Invite = { from: Player, at: number }

local RaceService = {}

local queue: { Player } = {}
local queueSince: number? = nil -- when the queue reached two players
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
	local left = if queueSince then math.max(0, math.ceil(queueSince + R.queueWait - os.clock())) else nil
	for _, p in queue do
		send(p, "queue", { count = #queue, startsIn = left })
	end
end

local function removeFromQueue(player: Player)
	local i = table.find(queue, player)
	if i then
		table.remove(queue, i)
		if #queue < 2 then
			queueSince = nil
		end
		sendQueue()
	end
end

-- Everyone in: show the map select.
local function createRace(list: { Player }, duel: boolean)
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
		pair = if duel then table.clone(list) else {},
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
			riders = names(race.players),
			duel = race.duel,
			score = duelScore(race, p),
		})
	end
end

local function standings(race: Race): { Types.RaceStanding }
	local out: { Types.RaceStanding } = {}
	for _, p in race.finishOrder do
		table.insert(out, { place = 0, name = p.DisplayName, ticks = race.finishTicks[p], x = race.furthest[p] })
	end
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
		local bonus = if i == 1 then R.winXp elseif i == 2 then R.winXp // 2 else 0
		if bonus > 0 and p.Parent then
			Profiles.addXp(p, bonus)
			ShopService.sendProfile(p)
		end
	end
	for _, p in race.players do
		if raceOf[p] == race then
			raceOf[p] = nil
			if p.Parent then
				send(p, "result", { standings = table_, duel = race.duel, score = duelScore(race, p) })
			end
		end
	end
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
	elseif allFinished(race) or (race.started and #race.players == 1 and #race.finishOrder == 0) then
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
		local place = #race.finishOrder
		for _, p in race.players do
			send(p, "finished", { name = player.DisplayName, place = place })
		end
		if place == 1 then
			-- Only a real race counts as a win (a solo race can't happen: it needs two).
			if #race.players >= 2 and AchievementService.onRaceWin(player) then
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
	if (action == "join" or action == "duel") and not Profiles.hasFeature(player, "race") then
		return -- not on their menu yet (shared/Unlocks)
	end
	if action == "join" then
		if raceOf[player] or table.find(queue, player) then
			return
		end
		table.insert(queue, player)
		if #queue >= 2 and not queueSince then
			queueSince = os.clock()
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
			createRace({ invite.from, player }, true)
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
	for _, p in race.players do
		Remotes.RacePos:FireClient(p, list)
	end
end

local function step()
	local now = os.clock()
	-- Queue: start once two have waited long enough, or the race is full.
	if #queue >= 2 and queueSince and (now - queueSince >= R.queueWait or #queue >= R.maxRacers) then
		local list = {}
		for i = 1, math.min(#queue, R.maxRacers) do
			table.insert(list, queue[i])
		end
		createRace(list, false)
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
	local lastQueueSend = 0
	RunService.Heartbeat:Connect(function()
		step()
		if os.clock() - lastQueueSend >= 1 and #queue > 0 then
			lastQueueSend = os.clock()
			sendQueue()
		end
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		removeFromQueue(player)
		leaveRace(player)
		invites[player] = nil
		lastRequest[player] = nil
		for target, invite in invites do
			if invite.from == player then
				invites[target] = nil
			end
		end
	end)
end

return RaceService
