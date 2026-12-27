--!strict
-- Lets the owner of the game, and nobody else, watch the other players on the server ride.
-- (In Studio everyone can, to try it.) The rider isn't told and nothing changes for them.
-- Who may watch is decided here; anyone else who asks gets no answer.
--
-- The watcher gets the rider's run as it is now, then the inputs the server rode it with
-- and its state, 10 times a second. shared/Playback replays them.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local Profiles = require("./Profiles")
local Remotes = require("./Remotes")
local RunManager = require("./RunManager")
local Types = require(ReplicatedStorage.Shared.Types)

type Link = {
	target: Player,
	inputs: { string }, -- ridden but not sent yet
	ticks: number, -- how many that is
}

local SpectateService = {}

local GROUP_OWNER = 255 -- the rank Roblox gives the owner of a group

local allowed: { [Player]: boolean } = {}
local links: { [Player]: Link } = {} -- by who is watching

-- The first check of a group's game asks Roblox, so this can take a moment.
local function isOwner(player: Player): boolean
	if RunService:IsStudio() then
		return true
	elseif game.CreatorType == Enum.CreatorType.User then
		return player.UserId == game.CreatorId
	end
	local ok, rank = pcall(function(): any
		return (player :: any):GetRankInGroupAsync(game.CreatorId)
	end)
	return ok and rank == GROUP_OWNER
end

local function sendRun(watcher: Player, link: Link)
	table.clear(link.inputs)
	link.ticks = 0
	local run = RunManager.watchable(link.target)
	if run then
		local prof = Profiles.get(link.target)
		Remotes.Spectate:FireClient(watcher, "run", {
			levelId = run.levelId,
			seed = run.seed,
			pages = run.pages,
			state = run.state,
			vehicle = if prof then prof.equipped else nil,
		})
	end
end

local function flush(watcher: Player, link: Link, state: Types.BikeState)
	if link.ticks > 0 then
		Remotes.Spectate:FireClient(watcher, "ticks", table.concat(link.inputs), state)
		table.clear(link.inputs)
		link.ticks = 0
	end
end

local function onRequest(player: Player, action: unknown, userId: unknown)
	if not allowed[player] then
		return
	end
	if action == "stop" then
		links[player] = nil
	elseif action == "watch" and typeof(userId) == "number" then
		local target = Players:GetPlayerByUserId(userId)
		if not target or target == player then
			links[player] = nil
			Remotes.Spectate:FireClient(player, "gone", userId)
			return
		end
		local link: Link = { target = target, inputs = {}, ticks = 0 }
		links[player] = link
		sendRun(player, link)
	end
end

function SpectateService.start()
	RunManager.hooks.onRunStart = function(player: Player)
		for watcher, link in links do
			if link.target == player then
				sendRun(watcher, link)
			end
		end
	end
	RunManager.hooks.onTicks = function(player: Player, inputs: string, state: Types.BikeState)
		for watcher, link in links do
			if link.target == player then
				table.insert(link.inputs, inputs)
				link.ticks += #inputs
				if link.ticks >= Config.Net.snapshotEvery or state.status ~= "running" then
					flush(watcher, link, state)
				end
			end
		end
	end
	RunManager.hooks.onPage = function(player: Player, score: number)
		for watcher, link in links do
			if link.target == player then
				Remotes.Spectate:FireClient(watcher, "page", score)
			end
		end
	end
	RunManager.hooks.onRunOver = function(player: Player, state: Types.BikeState, reason: string?)
		for watcher, link in links do
			if link.target == player then
				flush(watcher, link, state)
				Remotes.Spectate:FireClient(watcher, "over", reason)
			end
		end
	end

	Remotes.Spectate.OnServerEvent:Connect(onRequest)
	local function onPlayerAdded(player: Player)
		if isOwner(player) and player.Parent then
			allowed[player] = true
			Remotes.Spectate:FireClient(player, "allowed")
		end
	end
	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, p in Players:GetPlayers() do
		task.spawn(onPlayerAdded, p)
	end
	Players.PlayerRemoving:Connect(function(player: Player)
		allowed[player] = nil
		links[player] = nil
		for watcher, link in links do
			if link.target == player then
				links[watcher] = nil
				Remotes.Spectate:FireClient(watcher, "gone", player.UserId)
			end
		end
	end)
end

return SpectateService
