--!strict
-- Keeps the leaderboards (rules in shared/Leaderboard). Only this server's own replay of
-- a run ever gets here, so a client can't send in a score.
--
-- Each board is stored twice:
--  * an OrderedDataStore with every rider's best. It decides what someone's best is, and
--    gives the top of the list.
--  * how many riders have each value as their best, for the rank of everyone below that
--    list. Servers write only the changes they made. It's split over a few keys so that
--    many servers don't queue up for the same one, and a reader adds the parts up.
--
-- Nothing here holds up a run. Results are worked out from what's in memory, with this
-- server's own riders already in, and everything is read and written on a slow round:
-- however many people play, a server makes about 30 requests a minute.
--
-- A server that dies between the two writes leaves the counts one rider off. While
-- everyone still fits on the list, it is used instead of the counts, so a small board is
-- always exact.

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserService = game:GetService("UserService")

local DailyLevels = require(ReplicatedStorage.Shared.DailyLevels)
local Leaderboard = require(ReplicatedStorage.Shared.Leaderboard)
local ProfileData = require(ReplicatedStorage.Shared.ProfileData)
local Remotes = require("./Remotes")
local Weekly = require(ReplicatedStorage.Shared.Weekly)

type Counts = Leaderboard.Counts
type Entry = Leaderboard.Entry

type Board = {
	id: string,
	ordered: OrderedDataStore?,
	parts: { Counts }, -- the stored counts, as last read
	partsRead: { boolean },
	pending: Counts, -- changes to the counts not written yet
	list: { Entry }, -- the top, as last read
	listRead: boolean,
	-- By user id: the best we know of, and the best the counts already have in them.
	known: { [number]: number },
	counted: { [number]: number },
	loaded: { [number]: boolean },
	busy: boolean,
	refreshAt: number,
}

local LIST_STORE = "Leaderboard_v1"
local COUNT_STORE = "LeaderboardCounts_v1"
local PARTS = 8 -- never lower this: riders in the parts left out would vanish
local SAVE_SECONDS = 15
local REFRESH_SECONDS = 90
local REQUEST_GAP = 0.25 -- per player
local CLOSE_SECONDS = 25

local Leaderboards = {}

local countStore: DataStore? = nil
do
	local ok, result = pcall(function()
		return DataStoreService:GetDataStore(COUNT_STORE)
	end)
	if ok then
		countStore = result
	else
		warn(`[Leaderboards] DataStore unavailable, boards only have this server's riders: {result}`)
	end
end

local offline = countStore == nil -- Studio without API access: this server's riders only
local ownPart = Random.new():NextInteger(1, PARTS)
local boards: { [string]: Board } = {}
local finals: { [string]: Board } = {} -- boards that are over, read once (see Leaderboards.final)
local names: { [number]: string } = {}
local lastRequest: { [Player]: number } = {}

local function now(): number
	return workspace:GetServerTimeNow()
end

-- Yields. Runs a request once; the next round tries again.
local function try(label: string, fn: () -> ()): boolean
	if offline then
		return false
	end
	local ok, err = pcall(fn)
	if not ok then
		if RunService:IsStudio() and ProfileData.isAccessDenied(err) then
			offline = true
		end
		warn(`[Leaderboards] {label} failed: {err}`)
	end
	return ok
end

local function newBoard(id: string): Board
	local board: Board = {
		id = id,
		ordered = nil,
		parts = {},
		partsRead = {},
		pending = {},
		list = {},
		listRead = false,
		known = {},
		counted = {},
		loaded = {},
		busy = false,
		refreshAt = 0,
	}
	try("open", function()
		board.ordered = DataStoreService:GetOrderedDataStore(LIST_STORE, id)
	end)
	for i = 1, PARTS do
		board.parts[i] = {}
		board.partsRead[i] = false
	end
	return board
end

local function boardFor(id: string): Board
	local board = boards[id]
	if not board then
		board = newBoard(id)
		boards[id] = board
	end
	return board
end

local function isReady(board: Board): boolean
	return offline or (board.listRead and not table.find(board.partsRead, false))
end

-- The board as it is now: the counts, and the top with this server's riders put in.
local function current(board: Board): (Counts, { Entry })
	local list = Leaderboard.merge(board.list, board.known)
	if #board.list < Leaderboard.LISTED then
		return Leaderboard.fromEntries(list), list -- that's everyone
	end
	while #list > Leaderboard.LISTED do
		table.remove(list)
	end
	local counts: Counts = {}
	for _, part in board.parts do
		Leaderboard.addAll(counts, part)
	end
	Leaderboard.addAll(counts, board.pending)
	for id, value in board.known do
		if value ~= board.counted[id] then
			Leaderboard.move(counts, board.counted[id], value)
		end
	end
	return counts, list
end

-- Storing -------------------------------------------------------------------------------

-- Yields. Write the bests that changed here, and note what that changes in the counts.
local function saveBests(board: Board)
	local ordered = board.ordered
	if not ordered then
		return
	end
	for id, value in table.clone(board.known) do
		if value == board.counted[id] then
			continue
		end
		local old: number? = nil
		local ok = try("save", function()
			ordered:UpdateAsync(tostring(id), function(stored: unknown): any
				old = if typeof(stored) == "number" then stored else nil
				return if old and old >= value then nil else value
			end)
		end)
		if not ok then
			return
		end
		local before = old
		if before and before >= value then
			-- Another server had it already, or something better.
			board.counted[id] = before
			board.known[id] = math.max(board.known[id] or 0, before)
		else
			Leaderboard.move(board.pending, before, value)
			board.counted[id] = value
		end
	end
end

local function partKey(board: Board, part: number): string
	return `{board.id}/{part}`
end

-- Yields. Add this server's changes to its part of the stored counts.
local function writeCounts(board: Board)
	local store = countStore
	if not store or next(board.pending) == nil then
		return
	end
	local after: Counts = {}
	local ok = try("count", function()
		store:UpdateAsync(partKey(board, ownPart), function(stored: unknown): any
			after = Leaderboard.unpack(stored)
			Leaderboard.addAll(after, board.pending)
			return Leaderboard.pack(after)
		end)
	end)
	if ok then
		board.parts[ownPart] = after
		board.partsRead[ownPart] = true
		board.pending = {}
	end
end

-- Yields. Look up the names on the list that we don't have.
local function loadNames(board: Board)
	local missing: { number } = {}
	for i, e in board.list do
		if i <= Leaderboard.SHOWN and not names[e.id] then
			table.insert(missing, e.id)
		end
	end
	if #missing > 0 then
		try("names", function()
			for _, info in UserService:GetUserInfosByUserIdsAsync(missing) :: { any } do
				names[info.Id] = info.DisplayName
			end
		end)
	end
end

-- Yields. Read what the other servers wrote.
local function refresh(board: Board)
	local store, ordered = countStore, board.ordered
	if not store or not ordered then
		return
	end
	local listed = try("list", function()
		local list: { Entry } = {}
		for _, e in ordered:GetSortedAsync(false, Leaderboard.LISTED):GetCurrentPage() :: { any } do
			local id = tonumber(e.key)
			if id and typeof(e.value) == "number" then
				table.insert(list, { id = id, value = e.value })
			end
		end
		board.list = list
		board.listRead = true
	end)
	if not listed then
		return
	end
	for part = 1, PARTS do
		local ok = try("read", function()
			board.parts[part] = Leaderboard.unpack((store:GetAsync(partKey(board, part))))
			board.partsRead[part] = true
		end)
		if not ok then
			return
		end
	end
	board.refreshAt = os.clock() + REFRESH_SECONDS
	-- Riders who left and are safely stored come from the store from now on.
	for id, value in table.clone(board.known) do
		if value == board.counted[id] and not Players:GetPlayerByUserId(id) then
			board.known[id] = nil
			board.counted[id] = nil
			board.loaded[id] = nil
		end
	end
	loadNames(board)
end

-- Yields. One round for a board: save, then swap changes with the other servers if it's
-- time (or `closing`, when there's nothing left to read for).
local function round(board: Board, closing: boolean)
	if board.busy then
		return
	end
	board.busy = true
	saveBests(board)
	if closing then
		writeCounts(board)
	elseif os.clock() >= board.refreshAt then
		writeCounts(board)
		if next(board.pending) == nil then
			refresh(board)
		end
	end
	board.busy = false
end

local function isSaved(board: Board): boolean
	for id, value in board.known do
		if value ~= board.counted[id] then
			return false
		end
	end
	return next(board.pending) == nil and not board.busy
end

-- For the rest of the server ---------------------------------------------------------------

-- Yields. Look up a player's best on a board, so their rank is right the moment a run ends.
-- `best` is one they're known to have, in case the board doesn't.
function Leaderboards.load(player: Player, id: string, best: number?)
	local userId = player.UserId
	if userId <= 0 then
		return -- a Studio test player
	end
	local board = boardFor(id)
	local ordered = board.ordered
	if not board.loaded[userId] and ordered then
		local stored: unknown = nil
		local ok = try("load", function()
			stored = ordered:GetAsync(tostring(userId))
		end)
		if ok then
			board.loaded[userId] = true
			-- Unless a save got there first.
			if typeof(stored) == "number" and board.counted[userId] == nil then
				board.counted[userId] = stored
				board.known[userId] = math.max(board.known[userId] or 0, stored)
			end
		end
	end
	if best then
		Leaderboards.submit(player, id, best)
	end
end

-- The same, in the background.
function Leaderboards.prepare(player: Player, id: string, best: number?)
	task.spawn(Leaderboards.load, player, id, best)
end

-- Put a best on a board (kept only if it's better). `value`: see shared/Leaderboard.
function Leaderboards.submit(player: Player, id: string, value: number)
	local userId = player.UserId
	if userId <= 0 or value <= 0 then
		return
	end
	local board = boardFor(id)
	if value > (board.known[userId] or 0) then
		board.known[userId] = value
	end
	names[userId] = player.DisplayName
end

-- Infinite bests by user id, as far as they're in memory, and whether that's everyone.
function Leaderboards.infiniteBests(): ({ [number]: number }, boolean)
	local board = boardFor(Leaderboard.INFINITE)
	local bests = table.clone(board.known)
	for _, e in board.list do
		bests[e.id] = math.max(bests[e.id] or 0, e.value)
	end
	return bests, offline or (board.listRead and #board.list < Leaderboard.LISTED)
end

-- Yields. Anyone's infinite best from the store: whether that worked, and the best if any.
function Leaderboards.lookUpInfinite(userId: number): (boolean, number?)
	local ordered = boardFor(Leaderboard.INFINITE).ordered
	local best: number? = nil
	local ok = ordered ~= nil and try("look up", function()
		local stored: unknown = (ordered :: OrderedDataStore):GetAsync(tostring(userId))
		best = if typeof(stored) == "number" then stored else nil
	end)
	return ok, best
end

local function standingOf(player: Player, board: Board, before: number?, run: number?): Leaderboard.Standing?
	local best = board.known[player.UserId]
	if not best or not isReady(board) then
		return nil
	end
	local counts, list = current(board)
	return Leaderboard.standing(board.id, counts, list, best, before, run or best)
end

-- A run is over: put it on the board and see how it did. Nil when the board or the
-- player's best hasn't loaded (better to say nothing than something wrong).
function Leaderboards.finish(player: Player, id: string, value: number): Leaderboard.Standing?
	local board = boardFor(id)
	local before = board.known[player.UserId]
	local sure = offline or board.loaded[player.UserId]
	Leaderboards.submit(player, id, value)
	return if sure then standingOf(player, board, before, value) else nil
end

-- Yields. Where a rider's `best` ended up on a board that is over (and has been long enough
-- for every server to have written its riders down). Nil if it can't be read right now.
function Leaderboards.final(id: string, best: number): Leaderboard.Standing?
	local board = finals[id]
	if not board then
		board = newBoard(id)
		finals[id] = board
	end
	while board.busy do
		task.wait(0.2) -- someone else's is being looked up
	end
	if offline then
		return nil
	end
	if not isReady(board) then
		board.busy = true
		refresh(board)
		board.busy = false
		if not isReady(board) then
			finals[id] = nil -- open it again next time
			return nil
		end
	end
	local counts, list = current(board)
	return Leaderboard.standing(id, counts, list, best, nil, best)
end

local function view(player: Player, board: Board): Leaderboard.View
	local ready = isReady(board)
	local rows: { Leaderboard.Row } = {}
	local total = 0
	if ready then
		local counts, list = current(board)
		for _, n in counts do
			total += math.max(0, n)
		end
		total = math.max(total, #list)
		local ranks = Leaderboard.ranks(list)
		for i = 1, math.min(#list, Leaderboard.SHOWN) do
			local e = list[i]
			rows[i] = { id = e.id, value = e.value, rank = ranks[i], name = names[e.id] or "Rider" }
		end
	end
	local best = board.known[player.UserId]
	return { board = board.id, ready = ready, total = total, rows = rows, you = standingOf(player, board, nil, best) }
end

local function onRequest(player: Player, id: unknown)
	if typeof(id) ~= "string" or #id > 40 or not Leaderboard.isOpen(id, now()) then
		return
	end
	local at = os.clock()
	if at - (lastRequest[player] or -math.huge) < REQUEST_GAP then
		return
	end
	lastRequest[player] = at
	Leaderboards.load(player, id)
	if player.Parent then
		Remotes.Leaderboard:FireClient(player, view(player, boardFor(id)))
	end
end

function Leaderboards.start()
	Remotes.Leaderboard.OnServerEvent:Connect(onRequest)
	Players.PlayerRemoving:Connect(function(player: Player)
		lastRequest[player] = nil
		for _, board in boards do
			board.loaded[player.UserId] = nil -- they may play on another server before coming back
		end
	end)
	task.spawn(function()
		while true do
			-- Today's boards are there before anyone asks.
			boardFor(Leaderboard.INFINITE)
			for _, d in DailyLevels.on(DailyLevels.dayOf(now())) do
				boardFor(d.id)
			end
			boardFor(Weekly.current(now()))
			for id, board in table.clone(boards) do
				if not Leaderboard.isOpen(id, now()) and isSaved(board) then
					boards[id] = nil
				else
					round(board, false)
				end
			end
			-- Not all servers at the same moment.
			task.wait(SAVE_SECONDS * (0.8 + 0.4 * math.random()))
		end
	end)
	game:BindToClose(function()
		-- Runs that end because everyone is leaving still come in after this starts.
		local from = os.clock()
		while not offline and os.clock() - from < CLOSE_SECONDS do
			local saved = true
			for _, board in boards do
				if not isSaved(board) then
					saved = false
					task.spawn(round, board, true)
				end
			end
			if saved and os.clock() - from > 1 then
				return
			end
			task.wait(0.5)
		end
	end)
end

return Leaderboards
