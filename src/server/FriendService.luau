--!strict
-- Knows which players on this server are Roblox friends. Asked of Roblox, never of the
-- client. The number of friends each player has here is also put on their Player as an
-- attribute, for their screen to show.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Friends = require(ReplicatedStorage.Shared.Friends)
local Remotes = require("./Remotes")

local TRIES = 3
local RETRY_WAIT = 5 -- seconds, longer after each failed try
local RECHECK_EVERY = 300 -- players can become friends while they play
local RECHECK_GAP = 0.5 -- between two questions of a recheck, to stay clear of Roblox's limits

local FriendService = {}

local friendsOf: { [Player]: { [Player]: boolean } } = {}
local pretend: { [Player]: number } = {} -- debug menu: friends who aren't really there

-- How many of the player's friends are on this server.
function FriendService.count(player: Player): number
	local n = pretend[player] or 0
	for _ in friendsOf[player] or {} do
		n += 1
	end
	return n
end

local function show(player: Player)
	player:SetAttribute(Friends.ATTRIBUTE, FriendService.count(player))
end

local function link(a: Player, b: Player)
	local ofA, ofB = friendsOf[a], friendsOf[b]
	if not ofA or not ofB or ofA[b] then
		return -- one of them left while Roblox was answering, or it's known already
	end
	ofA[b], ofB[a] = true, true
	for _, pair in { { a, b }, { b, a } } do
		local me, friend = pair[1], pair[2]
		show(me)
		Remotes.Notice:FireClient(me, `Riding with {friend.DisplayName}: {Friends.bonusText(FriendService.count(me))}`)
	end
end

-- Yields.
local function check(a: Player, b: Player)
	for try = 1, TRIES do
		if not friendsOf[a] or not friendsOf[b] then
			return
		end
		local ok, are = pcall(function(): boolean
			return a:IsFriendsWithAsync(b.UserId)
		end)
		if ok then
			if are then
				link(a, b)
			end
			return
		end
		if try < TRIES then
			task.wait(RETRY_WAIT * try)
		end
	end
end

local function onAdded(player: Player)
	if friendsOf[player] then
		return
	end
	friendsOf[player] = {}
	show(player)
	for other in friendsOf do
		if other ~= player then
			task.spawn(check, player, other)
		end
	end
end

local function onRemoving(player: Player)
	for friend in friendsOf[player] or {} do
		local theirs = friendsOf[friend]
		if theirs then
			theirs[player] = nil
			show(friend)
		end
	end
	-- Their last run is still being counted (RunManager), so forget them after that.
	task.defer(function()
		friendsOf[player] = nil
		pretend[player] = nil
	end)
end

local function recheck()
	local list = Players:GetPlayers()
	for i, a in list do
		for j = i + 1, #list do
			local b = list[j]
			local known = friendsOf[a]
			if known and friendsOf[b] and not known[b] then
				check(a, b)
				task.wait(RECHECK_GAP)
			end
		end
	end
end

-- Debug menu: one more pretend friend, back to none after two. Returns how many.
function FriendService.debugPretend(player: Player): number
	pretend[player] = ((pretend[player] or 0) + 1) % 3
	show(player)
	return pretend[player]
end

function FriendService.start()
	Players.PlayerAdded:Connect(onAdded)
	for _, p in Players:GetPlayers() do
		onAdded(p)
	end
	Players.PlayerRemoving:Connect(onRemoving)
	task.spawn(function()
		while true do
			task.wait(RECHECK_EVERY)
			recheck()
		end
	end)
end

return FriendService
