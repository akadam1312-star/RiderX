--!strict
-- The owner's player lookup: find anyone who played by name, or pick them from the last ones
-- to join, and see their time, clicks, rides and purchases (shared/PlayerReport). Only the
-- game's owner and Config.CREW get answers (and everyone in Studio, to try it); that is
-- decided here. It only reads: nothing in here changes what is saved about anyone.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserService = game:GetService("UserService")

local Owner = require("./Owner")
local PlayerLogs = require("./PlayerLogs")
local PlayerReport = require(ReplicatedStorage.Shared.PlayerReport)
local Profiles = require("./Profiles")
local Purchases = require("./Purchases")
local Remotes = require("./Remotes")

export type Listed = { id: number, name: string, display: string, here: boolean, at: number? }

local LookupService = {}

local RECENT = 50
local REQUEST_GAP = 0.3
local MAX_NAME = 20 -- letters in a Roblox username, or digits in an id

local allowed: { [Player]: boolean } = {}
local busy: { [Player]: boolean } = {}
local names: { [number]: { name: string, display: string } } = {}

-- Yields. Look up the names of these players, as far as we don't have them.
local function learnNames(ids: { number })
	local missing: { number } = {}
	for _, id in ids do
		if not names[id] then
			table.insert(missing, id)
		end
	end
	if #missing == 0 then
		return
	end
	local ok, err = pcall(function()
		for _, info in UserService:GetUserInfosByUserIdsAsync(missing) :: { any } do
			names[info.Id] = { name = info.Username, display = info.DisplayName }
		end
	end)
	if not ok then
		warn(`[Lookup] names: {err}`)
	end
end

local function sendList(player: Player)
	local list: { Listed } = {}
	local has: { [number]: boolean } = {}
	for _, p in Players:GetPlayers() do
		has[p.UserId] = true
		table.insert(list, { id = p.UserId, name = p.Name, display = p.DisplayName, here = true })
	end
	local recent = PlayerLogs.recent(RECENT)
	local ids: { number } = {}
	for _, r in recent do
		table.insert(ids, r.id)
	end
	learnNames(ids)
	for _, r in recent do
		if not has[r.id] then
			local n = names[r.id]
			local name = if n then n.name else `User {r.id}`
			table.insert(list, { id = r.id, name = name, display = if n then n.display else name, here = false, at = r.at })
		end
	end
	Remotes.Lookup:FireClient(player, "list", list)
end

local function sendReport(player: Player, id: number)
	learnNames({ id })
	local log = PlayerLogs.read(id)
	local ok, saved = Profiles.peek(id)
	if not ok or not log then
		Remotes.Lookup:FireClient(player, "none", "Roblox didn't answer. Try again in a moment")
		return
	end
	local n = names[id]
	local name = if n then n.name else `User {id}`
	if not saved.profile and #log.sessions == 0 then
		Remotes.Lookup:FireClient(player, "none", `{name} has never played`)
		return
	end
	local packs = Purchases.peek(id)
	Remotes.Lookup:FireClient(
		player,
		"player",
		PlayerReport.make({
			id = id,
			name = name,
			display = if n then n.display else name,
			here = Players:GetPlayerByUserId(id) ~= nil,
			log = log,
			profile = saved.profile,
			created = saved.created,
			updated = saved.updated,
			packs = packs or {},
			purchasesRead = packs ~= nil,
		})
	)
end

-- A username, with or without the @, or a user id.
local function find(player: Player, text: string)
	local name = string.match(text, "^%s*@?([%w_]+)%s*$")
	if not name or #name > MAX_NAME then
		Remotes.Lookup:FireClient(player, "none", "Type their Roblox username (the one after the @)")
		return
	end
	local id: number? = nil
	local ok, err = pcall(function()
		id = Players:GetUserIdFromNameAsync(name)
	end)
	if not ok or not id then
		id = tonumber(name)
		if not id then
			warn(`[Lookup] {name}: {err}`)
			Remotes.Lookup:FireClient(player, "none", `No Roblox player is called {name}`)
			return
		end
	end
	sendReport(player, id :: number)
end

local function answer(player: Player, action: unknown, value: unknown)
	if action == "list" then
		sendList(player)
	elseif action == "find" and typeof(value) == "string" and #value <= 60 then
		find(player, value)
	elseif action == "user" and typeof(value) == "number" and value == value and value % 1 == 0 then
		sendReport(player, value)
	end
end

function LookupService.start()
	Remotes.Lookup.OnServerEvent:Connect(function(player: Player, action: unknown, value: unknown)
		if not allowed[player] or busy[player] then
			return
		end
		busy[player] = true
		local ok, err = pcall(answer, player, action, value)
		if not ok then
			warn(`[Lookup] {err}`)
			Remotes.Lookup:FireClient(player, "none", "That didn't work. Try again")
		end
		task.wait(REQUEST_GAP)
		busy[player] = nil
	end)
	local function onPlayerAdded(player: Player)
		if Owner.is(player) and player.Parent then
			allowed[player] = true
			Remotes.Lookup:FireClient(player, "allowed")
		end
	end
	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, p in Players:GetPlayers() do
		task.spawn(onPlayerAdded, p)
	end
	Players.PlayerRemoving:Connect(function(player: Player)
		allowed[player] = nil
		busy[player] = nil
	end)
end

return LookupService
