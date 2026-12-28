--!strict
-- Finds the Roblox friend whose infinite best a player should go after (shared/ScoreLines)
-- and tells their client. Friends don't have to be on this server, or online.
--
-- Most scores are already in memory with the leaderboard. Only once that has more riders
-- than its list holds are the other friends looked up, one at a time in the background.

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Leaderboards = require("./Leaderboards")
local Profiles = require("./Profiles")
local Remotes = require("./Remotes")
local ScoreLines = require(ReplicatedStorage.Shared.ScoreLines)

type Entry = {
	names: { [number]: string }, -- their friends, by user id
	toCheck: { number }, -- friends not looked up yet
	sent: string?, -- the last one sent, to not repeat it
}

local MAX_FRIENDS = 200
local TRIES = 3
local RETRY_WAIT = 5
local LOOKUP_EVERY = 2 -- seconds, for the whole server
local SPARE_REQUESTS = 30 -- leave this many for saving and the leaderboards

local FriendScores = {}

local entries: { [Player]: Entry } = {}
local found: { [number]: number } = {} -- user id -> best, 0 if they have none

-- Tell the player who to go after, if that changed.
function FriendScores.send(player: Player)
	local entry = entries[player]
	local p = Profiles.get(player)
	if not entry or not p then
		return
	end
	local bests = Leaderboards.infiniteBests()
	local list: { ScoreLines.Friend } = {}
	for id, name in entry.names do
		local score = math.max(bests[id] or 0, found[id] or 0)
		if score > 0 then
			table.insert(list, { name = name, score = score })
		end
	end
	local pick = ScoreLines.pickFriend(p.bestInfinite, list)
	local key = if pick then `{pick.score} {pick.name}` else nil
	if pick and key ~= entry.sent then
		entry.sent = key
		Remotes.FriendScore:FireClient(player, pick.name, pick.score)
	end
end

-- Yields. The player's friends, by user id.
local function friendsOf(player: Player): { [number]: string }
	local names: { [number]: string } = {}
	local n = 0
	local pages = Players:GetFriendsAsync(player.UserId)
	while true do
		for _, friend in pages:GetCurrentPage() :: { any } do
			names[friend.Id] = if friend.DisplayName and friend.DisplayName ~= "" then friend.DisplayName else friend.Username
			n += 1
		end
		if pages.IsFinished or n >= MAX_FRIENDS then
			return names
		end
		pages:AdvanceToNextPageAsync()
	end
end

local function onAdded(player: Player)
	if player.UserId <= 0 or entries[player] then
		return -- a Studio test player has no friends
	end
	local entry: Entry = { names = {}, toCheck = {}, sent = nil }
	entries[player] = entry
	for try = 1, TRIES do
		local ok, result = pcall(friendsOf, player)
		if entries[player] ~= entry then
			return -- they left
		elseif ok then
			entry.names = result
			for id in result do
				table.insert(entry.toCheck, id)
			end
			break
		elseif try == TRIES then
			warn(`[FriendScores] couldn't get {player.Name}'s friends: {result}`)
		else
			task.wait(RETRY_WAIT * try)
		end
	end
	FriendScores.send(player)
end

-- Yields. Look up one friend for this player.
local function lookUpOne(player: Player, entry: Entry)
	local bests, everyone = Leaderboards.infiniteBests()
	if everyone then
		return -- nobody is missing from the list
	end
	while true do
		local id = table.remove(entry.toCheck)
		if not id then
			return
		elseif not bests[id] and not found[id] then
			local ok, best = Leaderboards.lookUpInfinite(id)
			if ok then
				found[id] = best or 0
				FriendScores.send(player)
			end
			return
		end
	end
end

function FriendScores.start()
	Players.PlayerAdded:Connect(onAdded)
	for _, p in Players:GetPlayers() do
		task.spawn(onAdded, p)
	end
	Players.PlayerRemoving:Connect(function(player: Player)
		entries[player] = nil
	end)
	task.spawn(function()
		while true do
			for player, entry in table.clone(entries) do
				if #entry.toCheck > 0 and DataStoreService:GetRequestBudgetForRequestType(Enum.DataStoreRequestType.GetAsync) > SPARE_REQUESTS then
					lookUpOne(player, entry)
					task.wait(LOOKUP_EVERY)
				end
			end
			task.wait(LOOKUP_EVERY)
		end
	end)
end

return FriendScores
