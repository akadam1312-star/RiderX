--!strict
-- Filming runs, for the owner of the game (and debug users): start just before a tricky
-- part, with the section of infinite you want, or a moment before your last crash, as
-- often as you like. Who may is decided here, and so is the state the run starts in.
-- RunManager keeps these runs out of everything: no XP, shards, bests, stars, challenges,
-- achievements, leaderboards or statistics.
--
-- The rest of the filming tools (attempt counter, slow motion, clean screen) are only on
-- the owner's own screen, in client/FilmUi.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BikeSim = require(ReplicatedStorage.Shared.BikeSim)
local FilmSpots = require(ReplicatedStorage.Shared.FilmSpots)
local Infinite = require(ReplicatedStorage.Shared.Infinite)
local LevelRegistry = require(ReplicatedStorage.Shared.LevelRegistry)
local Owner = require("./Owner")
local Remotes = require("./Remotes")
local RunManager = require("./RunManager")
local ShopService = require("./ShopService")
local Stars = require(ReplicatedStorage.Shared.Stars)
local Types = require(ReplicatedStorage.Shared.Types)
local Weekly = require(ReplicatedStorage.Shared.Weekly)

type Spot = RunManager.FilmStart & { levelId: string }
type Data = {
	spot: Spot?, -- where runs start now; nil = at the start, as normal runs
	crash: Spot?, -- a moment before the last crash
	runId: number, -- the run `calm` is from
	calm: { Types.BikeState },
	seen: number, -- tick of the last state looked at for it
}

local FilmService = {}

local allowed: { [Player]: Data } = {}
local SCORE_SHARE = 0.6 -- of the points for two stars, by the end of a level

local rng = Random.new()

-- Section `index` of infinite, on a road that stays the same until another is picked.
local function sectionSpot(index: number): Spot?
	if not Infinite.CHUNKS[index] then
		return nil
	end
	local seed = rng:NextInteger(1, 2147483646)
	local state = FilmSpots.beforeSection(FilmSpots.course(seed, index, {}))
	return if state then { levelId = Infinite.ID, seed = seed, section = index, pages = {}, state = state } else nil
end

local function partSpot(levelId: string, index: number): Spot?
	local level = LevelRegistry.get(levelId)
	local part = if level then FilmSpots.parts(level)[index] else nil
	local state = if level and part then FilmSpots.place(level, part.start, FilmSpots.SPEED) else nil
	if state and level and part then
		-- About the points someone has by there, or the 0 gives the cut away.
		local def = level.def
		local along = math.clamp((part.start - def.startX) / (def.finishX - def.startX), 0, 1)
		state.score = math.ceil(Stars.thresholds(levelId).two * SCORE_SHARE * along)
	end
	return if state then { levelId = levelId, pages = {}, state = state } else nil
end

local function onRequest(player: Player, action: unknown, levelId: unknown, index: unknown)
	local d = allowed[player]
	if not d then
		return
	end
	if action == "pause" then
		RunManager.pause(player)
	elseif action == "off" then
		d.spot = nil
	elseif action == "crash" then
		d.spot = d.crash
	elseif action == "part" and typeof(levelId) == "string" and #levelId <= 64 and typeof(index) == "number" then
		d.spot = if levelId == Infinite.ID then sectionSpot(index) else partSpot(levelId, index)
	end
end

function FilmService.start()
	RunManager.hooks.filmStart = function(player: Player, levelId: string): RunManager.FilmStart?
		local d = allowed[player]
		local spot = if d then d.spot else nil
		-- A section can be filmed in the weekly race too: nothing of a filming run counts.
		local fits = spot and (spot.levelId == levelId or (spot.section and Weekly.isEndless(spot.levelId) and Weekly.isEndless(levelId)))
		if d and spot and not fits then
			d.spot = nil -- riding something else now
			return nil
		end
		return spot
	end
	-- Remember where the run was, for "before my last crash".
	RunManager.hooks.filmTicks = function(player: Player, runId: number, run: RunManager.Watchable)
		local d = allowed[player]
		if not d then
			return
		end
		local s = run.state
		if d.runId ~= runId then
			d.runId = runId
			d.calm = {}
			d.seen = -math.huge
		end
		if s.status == "crashed" then
			local state = FilmSpots.beforeCrash(d.calm, s.tick)
			if state then
				d.crash = {
					levelId = run.levelId,
					seed = run.seed,
					section = run.section,
					pages = table.clone(run.pages),
					state = state,
				}
			end
		elseif s.tick - d.seen >= FilmSpots.EVERY and FilmSpots.isCalm(s) then
			d.seen = s.tick
			table.insert(d.calm, BikeSim.clone(s))
			if s.tick - d.calm[1].tick > FilmSpots.KEEP then
				table.remove(d.calm, 1)
			end
		end
	end

	Remotes.Film.OnServerEvent:Connect(onRequest)
	local function onPlayerAdded(player: Player)
		if (Owner.is(player) or ShopService.isDebugUser(player)) and player.Parent then
			allowed[player] = { spot = nil, crash = nil, runId = 0, calm = {}, seen = -math.huge }
			Remotes.Film:FireClient(player, "allowed")
		end
	end
	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, p in Players:GetPlayers() do
		task.spawn(onPlayerAdded, p)
	end
	Players.PlayerRemoving:Connect(function(player: Player)
		allowed[player] = nil
	end)
end

return FilmService
