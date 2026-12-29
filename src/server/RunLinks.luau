--!strict
-- Links to race your best run (shared/RunLink), which work whether you're online or not:
-- the run is saved, and the link says whose it is and on which course.
--
-- Making one: DARE A FRIEND after a run saves that course's best run and opens Roblox's own
-- share sheet (or copies the link, where there is no sheet). Opening one: the friend's game
-- starts with a card to race that run. Infinite keeps the best run of every player as it is
-- ridden, because its road is different each time.

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SocialService = game:GetService("SocialService")

local BestTimes = require("./BestTimes")
local GhostPool = require("./GhostPool")
local GhostRun = require(ReplicatedStorage.Shared.GhostRun)
local Infinite = require(ReplicatedStorage.Shared.Infinite)
local LevelPrint = require(ReplicatedStorage.Shared.LevelPrint)
local LevelRegistry = require(ReplicatedStorage.Shared.LevelRegistry)
local MapVote = require(ReplicatedStorage.Shared.MapVote)
local ProfileData = require(ReplicatedStorage.Shared.ProfileData)
local Profiles = require("./Profiles")
local Remotes = require("./Remotes")
local RunLink = require(ReplicatedStorage.Shared.RunLink)
local RunManager = require("./RunManager")
local Vehicles = require(ReplicatedStorage.Shared.Vehicles)

type Record = RunLink.Record

local STORE_NAME = "SharedRuns_v1"
local ATTEMPTS = 3
local SHARE_GAP = 3 -- seconds between links
local JOIN_DATA_WAIT = 10 -- seconds; what a link carries can arrive a little after the player
local CLOSE_SECONDS = 20

local RunLinks = {}

local store: DataStore? = nil
do
	local ok, result = pcall(function()
		return DataStoreService:GetDataStore(STORE_NAME)
	end)
	if ok then
		store = result
	else
		warn(`[RunLinks] DataStore unavailable, runs can't be shared: {result}`)
	end
end

local mine: { [Player]: { [string]: Record } } = {} -- best runs, as ridden or read here
local saved: { [Player]: { [string]: Record } } = {} -- what's known to be in the store
local rivals: { [Player]: Record } = {} -- the run a player's link points at
local ready: { [Player]: boolean } = {}
local sharing: { [Player]: boolean } = {}
local lastShare: { [Player]: number } = {}
local saving = 0

-- Yields. Runs a request a few times; false if it kept failing.
local function try(label: string, fn: () -> ()): boolean
	for attempt = 1, ATTEMPTS do
		if not store then
			return false
		end
		local ok, err = pcall(fn)
		if ok then
			return true
		end
		warn(`[RunLinks] {label} failed (attempt {attempt}): {err}`)
		if RunService:IsStudio() and ProfileData.isAccessDenied(err) then
			store = nil -- Studio without API access
		elseif attempt < ATTEMPTS then
			task.wait(2 ^ attempt)
		end
	end
	return false
end

local function put(list: { [Player]: { [string]: Record } }, player: Player, record: Record)
	if player.Parent then
		local own = list[player] or {}
		list[player] = own
		own[record.levelId] = record
	end
end

local function get(list: { [Player]: { [string]: Record } }, player: Player, levelId: string): Record?
	local own = list[player]
	return if own then own[levelId] else nil
end

local function vehicleOf(player: Player): string
	local p = Profiles.get(player)
	return if p then p.equipped else Vehicles.STARTER_ID
end

-- Yields. Save a run unless a better one is stored, and return the one that is stored then.
local function save(player: Player, record: Record): Record?
	local kept: Record? = nil
	saving += 1
	local ok = try("save", function()
		local active = store :: DataStore
		active:UpdateAsync(RunLink.key(record.id, record.levelId), function(old: unknown): any
			if RunLink.isRecord(old) and not RunLink.isBetter(record, old :: Record) then
				kept = old :: Record
				return nil
			end
			kept = record
			return record
		end)
	end)
	saving -= 1
	if not ok or not kept then
		return nil
	end
	put(saved, player, kept)
	return kept
end

-- A run ended. Races get every finished one as a ghost; your best is kept to share.
local function onRecorded(player: Player, r: RunManager.Recorded)
	local s = r.state
	local ticks = s.finishTick or s.tick
	local record: Record = {
		id = player.UserId,
		name = player.DisplayName,
		vehicle = vehicleOf(player),
		levelId = r.levelId,
		print = "",
		score = r.score,
		ticks = ticks,
		seed = r.seed,
		pages = if r.seed then table.clone(r.pages) else nil,
		at = os.time(),
		run = r.run,
	}
	if r.levelId == Infinite.ID then
		local best = get(mine, player, r.levelId)
		if r.score < RunLink.MIN_SCORE or (best and best.score >= r.score) then
			return
		end
		record.print = LevelPrint.of(r.level.def)
		put(mine, player, record)
		task.spawn(function()
			local kept = save(player, record)
			local now = get(mine, player, Infinite.ID)
			if kept and now and kept.score > now.score then
				put(mine, player, kept) -- from another day
			end
		end)
	elseif s.status == "finished" and MapVote.isMap(r.levelId) then
		GhostPool.add(r.levelId, {
			id = record.id,
			name = record.name,
			vehicle = record.vehicle,
			ticks = ticks,
			at = record.at,
			run = record.run,
		})
		if r.isBest then
			record.print = LevelPrint.of(r.level.def)
			put(mine, player, record)
		end
	end
end

-- Yields. The player's best run on this course; nil if there is none.
local function bestRun(player: Player, levelId: string): Record?
	local own = get(mine, player, levelId)
	if own then
		return own
	end
	if levelId == Infinite.ID then
		local found: Record? = nil
		try("load", function()
			local active = store :: DataStore
			local value = active:GetAsync(RunLink.key(player.UserId, levelId))
			if RunLink.isRecord(value) then
				found = value :: Record
			end
		end)
		return found
	end
	-- A best from before today only has the older kind of ghost.
	local best, level = BestTimes.get(player, levelId), LevelRegistry.get(levelId)
	local run = if best then GhostRun.fromGhost(best.ghost) else nil
	if not best or not level or not run then
		return nil
	end
	return {
		id = player.UserId,
		name = player.DisplayName,
		vehicle = vehicleOf(player),
		levelId = levelId,
		print = LevelPrint.of(level.def),
		score = best.score,
		ticks = best.ticks,
		at = os.time(),
		run = run,
	}
end

-- Yields. Returns what to say on the button.
local function share(player: Player, levelId: string): string
	local record = bestRun(player, levelId)
	if not record then
		return "NO RUN YET"
	end
	if get(saved, player, levelId) ~= record then
		local kept = save(player, record)
		if not kept then
			return "TRY AGAIN"
		end
		record = kept
	end
	local r = record :: Record
	local level = LevelRegistry.get(levelId)
	local name = if levelId == Infinite.ID then "infinite" elseif level then level.def.name else levelId
	local goal = RunLink.goal(levelId, r.score, r.ticks)
	local function prompt(seconds: number?): any
		return SocialService:PromptLinkSharingAsync(player, {
			ExpirationSeconds = seconds,
			PreviewTitle = `Race my ghost: {goal}`,
			PreviewDescription = `Can you beat my best run on {name}?`,
			LaunchData = RunLink.data(player.UserId, levelId),
		})
	end
	local ok, result = pcall(prompt, RunLink.SECONDS)
	if not ok then
		ok, result = pcall(prompt, nil) -- in case Roblox doesn't allow links that last this long
	end
	if not ok then
		warn(`[RunLinks] no link: {result}`)
		return if RunService:IsStudio() then "NOT IN STUDIO" else "TRY AGAIN"
	elseif result.Name ~= "Success" then
		return "CAN'T SHARE"
	end
	return "LINK READY"
end

-- The road the run was ridden on, if it is still the same today.
local function isCurrent(r: Record): boolean
	if r.levelId == Infinite.ID then
		local ok, print = pcall(function(): string
			return LevelPrint.of((Infinite.rebuild(r.seed :: number, r.pages :: { number })).def)
		end)
		return ok and print == r.print
	end
	local level = LevelRegistry.get(r.levelId)
	return level ~= nil and LevelPrint.of(level.def) == r.print
end

-- Yields. If the player came in through a link, give them the run it points at.
local function answerLink(player: Player)
	local deadline = os.clock() + JOIN_DATA_WAIT
	local id, levelId: string? = nil, nil
	while player.Parent do
		id, levelId = RunLink.parse(player:GetJoinData().LaunchData)
		if id or os.clock() >= deadline then
			break
		end
		task.wait(1)
	end
	if not id or not levelId then
		return
	end
	local key = RunLink.key(id :: number, levelId :: string)
	local record: Record? = nil
	try("open", function()
		local active = store :: DataStore
		local value = active:GetAsync(key)
		if RunLink.isRecord(value) and (value :: Record).levelId == levelId then
			record = value :: Record
		end
	end)
	if not player.Parent then
		return
	end
	local r = record
	if not r then
		Remotes.Notice:FireClient(player, "That run isn't there any more")
		return
	elseif not isCurrent(r) then
		Remotes.Notice:FireClient(player, `{r.name}'s run was on an older version of this road`)
		return
	end
	rivals[player] = r
	local offer: RunLink.Offer = {
		name = r.name,
		vehicle = if Vehicles.get(r.vehicle) then r.vehicle else Vehicles.STARTER_ID,
		levelId = r.levelId,
		score = r.score,
		ticks = r.ticks,
		seed = r.seed,
		run = r.run,
	}
	Remotes.RunLink:FireClient(player, offer)
end

function RunLinks.start()
	RunManager.hooks.onRecorded = onRecorded
	RunManager.hooks.courseFor = function(player: Player): RunManager.Course?
		local r = rivals[player]
		return if r and r.seed and r.pages then { seed = r.seed, pages = r.pages } else nil
	end
	Remotes.RunLink.OnServerEvent:Connect(function(player: Player, action: unknown, levelId: unknown)
		if action == "ready" then
			if not ready[player] then
				ready[player] = true
				answerLink(player)
			end
		elseif action == "share" and (levelId == Infinite.ID or MapVote.isMap(levelId)) then
			if sharing[player] or os.clock() - (lastShare[player] or -math.huge) < SHARE_GAP then
				return
			end
			sharing[player] = true
			local text = share(player, levelId :: string)
			sharing[player] = nil
			if player.Parent then
				lastShare[player] = os.clock()
				Remotes.RunLink:FireClient(player, text)
			end
		end
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		mine[player] = nil
		saved[player] = nil
		rivals[player] = nil
		ready[player] = nil
		sharing[player] = nil
		lastShare[player] = nil
	end)
	game:BindToClose(function()
		local limit = os.clock() + CLOSE_SECONDS
		while saving > 0 and os.clock() < limit do
			task.wait(0.1)
		end
	end)
end

return RunLinks
