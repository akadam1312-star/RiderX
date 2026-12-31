--!strict
-- Keeps the log behind the owner's player lookup (shared/PlayerLog says what is in it):
-- one DataStore entry per player, "log_<user id>" in PlayerLog_v1, apart from the profile so
-- nothing here can ever touch anyone's progress. It is written every few minutes and when the
-- player leaves, and saves of progress go first: with little of Roblox's allowance left, a
-- log waits. PlayerSeen_v1 has when each player last joined, for the list of recent players.
--
-- Rides and purchases come from the server itself (through server/Telemetry). Clicks are
-- what the player's own game reports, so a cheater could make those up. Nothing in the
-- game may depend on them.

local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local PlayerLog = require(ReplicatedStorage.Shared.PlayerLog)
local ProfileData = require(ReplicatedStorage.Shared.ProfileData)
local Remotes = require("./Remotes")

local LOG_STORE = "PlayerLog_v1"
local SEEN_STORE = "PlayerSeen_v1"
local SAVE_SECONDS = 240
local CLOSE_SECONDS = 25
local TRIES = 4
local SPARE_REQUESTS = 15 -- left for saves of progress
local BATCH_GAP = 0.8 -- seconds between two messages of one player
local BATCH = 25 -- clicks in one
local BUTTON_LETTERS = 60
local DEVICES = { mouse = "Computer", touch = "Phone or tablet", pad = "Controller" }

type Live = {
	session: PlayerLog.Session,
	joined: number, -- os.clock()
	tries: { [string]: number }, -- level -> rides since it was last beaten
	lastBatch: number,
}

local PlayerLogs = {}

local live: { [Player]: Live } = {}
local pending = 0
local closing = false
local offline = false -- Studio without access to saves

local logStore: DataStore? = nil
local seenStore: OrderedDataStore? = nil
do
	local ok, err = pcall(function()
		logStore = DataStoreService:GetDataStore(LOG_STORE)
		seenStore = DataStoreService:GetOrderedDataStore(SEEN_STORE)
	end)
	if not ok then
		warn(`[PlayerLogs] DataStore unavailable, nothing is kept: {err}`)
	end
end

local function key(userId: number): string
	return `log_{userId}`
end

local function try(what: string, fn: () -> ()): boolean
	local ok, err = pcall(fn)
	if not ok then
		if RunService:IsStudio() and ProfileData.isAccessDenied(err) then
			offline = true
		else
			warn(`[PlayerLogs] {what}: {err}`)
		end
	end
	return ok
end

local function hasSpare(): boolean
	local ok, n = pcall(function(): number
		return DataStoreService:GetRequestBudgetForRequestType(Enum.DataStoreRequestType.UpdateAsync)
	end)
	return not ok or n > SPARE_REQUESTS
end

local function time(l: Live): number
	return os.clock() - l.joined
end

-- Yields.
local function save(userId: number, s: PlayerLog.Session, tries: number)
	local store = logStore
	if not store or offline then
		return
	end
	pending += 1
	for try_ = 1, tries do
		if try_ > 1 then
			task.wait(if closing then 1 else 5 * try_)
		end
		if (closing or hasSpare()) and try("save", function()
			store:UpdateAsync(key(userId), function(old: unknown): any
				local log = PlayerLog.read(old)
				PlayerLog.put(log, s)
				-- With whose data it is, which Roblox needs for requests to delete it.
				return (unpack :: any)({ log, { userId } })
			end)
		end) or offline then
			break
		end
	end
	pending -= 1
end

local function describe(name: string, percent: number?): string
	return if percent then `{name} at {percent}%` else name
end

-- A ride that got going is over. `percent`: how far along (levels). `points`: infinite and
-- the weekly race. `gaveUp`: how they left it, or nil if it ended by itself.
function PlayerLogs.rideEnded(player: Player, name: string, finished: boolean, percent: number?, points: number?, why: string, gaveUp: boolean)
	local l = live[player]
	if not l then
		return
	end
	local text
	if points then
		text = `{name}: {points} {if points == 1 then "point" else "points"}, {why}`
	else
		local tries = (l.tries[name] or 0) + 1
		l.tries[name] = if finished then nil else tries
		if finished then
			text = `Beat {name}{if tries > 1 then ` on try {tries}` else ""}`
		else
			text = `{if gaveUp then "Left" else "Crashed in"} {describe(name, percent)}: {why}`
		end
	end
	PlayerLog.ride(l.session, time(l), name, finished, text)
end

function PlayerLogs.bought(player: Player, item: string, price: number, robux: boolean)
	local l = live[player]
	if l then
		PlayerLog.buy(l.session, time(l), item, price, robux)
	end
end

-- The player is leaving: write the end of their visit.
function PlayerLogs.left(player: Player)
	local l = live[player]
	if l then
		live[player] = nil
		l.session.secs = math.floor(time(l))
		task.spawn(save, player.UserId, l.session, TRIES)
	end
end

-- Yields. A player's log, with the visit they are on now if they're here. nil: it couldn't
-- be read.
function PlayerLogs.read(userId: number): PlayerLog.Log?
	local store = logStore
	local log = PlayerLog.new()
	if store and not offline then
		local ok = try("read", function()
			log = PlayerLog.read((store:GetAsync(key(userId))))
		end)
		if not ok and not offline then
			return nil
		end
	end
	local player = Players:GetPlayerByUserId(userId)
	local l = if player then live[player] else nil
	if l then
		l.session.secs = math.floor(time(l))
		PlayerLog.put(log, l.session)
	end
	return log
end

-- Yields. Who joined last on any server, newest first: user ids and when.
function PlayerLogs.recent(limit: number): { { id: number, at: number } }
	local out: { { id: number, at: number } } = {}
	local store = seenStore
	if store and not offline then
		try("recent players", function()
			for _, e in store:GetSortedAsync(false, limit):GetCurrentPage() :: { any } do
				local id = tonumber(e.key)
				if id then
					table.insert(out, { id = id, at = e.value })
				end
			end
		end)
	end
	return out
end

local function onClicks(player: Player, device: unknown, list: unknown)
	local l = live[player]
	if not l or typeof(list) ~= "table" then
		return
	end
	local now = os.clock()
	if now - l.lastBatch < BATCH_GAP then
		return
	end
	l.lastBatch = now
	if typeof(device) == "string" and DEVICES[device] then
		l.session.device = DEVICES[device]
	end
	for i = 1, BATCH do
		local button = PlayerLog.clean((list :: any)[i], BUTTON_LETTERS)
		if not button then
			break
		end
		PlayerLog.click(l.session, time(l), button)
	end
end

function PlayerLogs.start()
	local function onPlayerAdded(player: Player)
		if live[player] then
			return
		end
		live[player] = {
			session = PlayerLog.session(HttpService:GenerateGUID(false), os.time(), Config.BUILD),
			joined = os.clock(),
			tries = {},
			lastBatch = -math.huge,
		}
		local store = seenStore
		if store and not offline then
			try("last seen", function()
				store:SetAsync(tostring(player.UserId), os.time(), { player.UserId })
			end)
		end
	end
	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, p in Players:GetPlayers() do
		task.spawn(onPlayerAdded, p)
	end
	Remotes.Clicks.OnServerEvent:Connect(onClicks)

	-- In case the server dies: the visit so far, one player after the other.
	task.spawn(function()
		while true do
			task.wait(SAVE_SECONDS)
			for player, l in table.clone(live) do
				if live[player] == l then
					l.session.secs = math.floor(time(l))
					save(player.UserId, l.session, 1)
				end
			end
		end
	end)
	game:BindToClose(function()
		closing = true
		for player in table.clone(live) do
			PlayerLogs.left(player)
		end
		local deadline = os.clock() + CLOSE_SECONDS
		while pending > 0 and os.clock() < deadline do
			task.wait(0.1)
		end
	end)
end

return PlayerLogs
