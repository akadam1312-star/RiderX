--!strict
-- Player statistics for the Creator Dashboard (Analytics): how far people get, where runs
-- end, what is bought and where shards come from. README "Player statistics" says where to
-- find each chart; names and groups are in shared/PlayerStats.
--
-- Everything is reported by the server from its own replay and saves. Roblox doesn't take
-- these events from Studio. The game's owner and debug users aren't counted, so testing
-- doesn't distort the numbers.
--
-- Roblox allows about 20 events a minute per player (plus 120), and a quick crasher ends
-- that many runs, so a run sends ONE event, when it ends.

local AnalyticsService = game:GetService("AnalyticsService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local Infinite = require(ReplicatedStorage.Shared.Infinite)
local PlayerLogs = require("./PlayerLogs")
local PlayerStats = require(ReplicatedStorage.Shared.PlayerStats)
local ProfileData = require(ReplicatedStorage.Shared.ProfileData)
local Owner = require("./Owner")
local Profiles = require("./Profiles")
local Track = require(ReplicatedStorage.Shared.Track)
local Types = require(ReplicatedStorage.Shared.Types)
local Weekly = require(ReplicatedStorage.Shared.Weekly)

local CURRENCY = "Shards"
local LEVELS = "levels" -- key of the onboarding funnel in Session.steps
local OTHER_SOURCE = "Achievements and challenges"

type Session = {
	joined: number, -- os.clock()
	steps: { [string]: number }, -- funnel -> furthest step sent
	tries: { [string]: number }, -- levelId -> runs since it was last beaten
	balance: number?, -- shards when last looked at; nil = look first
	lastLevel: string,
	lastEnd: string,
}

export type Ride = {
	levelId: string,
	level: Track.CompiledLevel,
	state: Types.BikeState,
	layout: { Infinite.Placed }?, -- infinite and weekly races only
	score: number, -- the same
}

local Telemetry = {}

local sessions: { [Player]: Session } = {}

local function counts(player: Player): boolean
	local isOwner = game.CreatorType == Enum.CreatorType.User and game.CreatorId == player.UserId
	return not RunService:IsStudio() and not isOwner and not Owner.isCrew(player) and table.find(Config.DEBUG_USER_IDS, player.UserId) == nil
end

-- Statistics must never break a run or a purchase.
local function send(what: string, fn: () -> ())
	local ok, err = pcall(fn)
	if not ok then
		warn(`[Telemetry] {what}: {err}`)
	end
end

local function fields(a: string?, b: string?, c: string?): { [string]: any }
	local keys = Enum.AnalyticsCustomFieldKeys
	local out: { [string]: any } = {} -- the values must be strings
	if a then
		out[keys.CustomField01.Name] = a
	end
	if b then
		out[keys.CustomField02.Name] = b
	end
	if c then
		out[keys.CustomField03.Name] = c
	end
	return out
end

local function event(player: Player, name: string, value: number, a: string?, b: string?, c: string?)
	send(name, function()
		AnalyticsService:LogCustomEvent(player, name, value, fields(a, b, c))
	end)
end

-- Tell a funnel about `step`, if it is further than before.
local function reach(player: Player, s: Session, funnel: string, step: number)
	if step <= (s.steps[funnel] or 0) then
		return
	end
	s.steps[funnel] = step
	-- The build goes with it: a funnel can be split by the version people started on.
	local build = fields(Config.BUILD)
	send(funnel, function()
		if funnel == LEVELS then
			AnalyticsService:LogOnboardingFunnelStepEvent(player, step, PlayerStats.levelStepName(step), build)
			return
		end
		local name = if funnel == PlayerStats.INFINITE_FUNNEL
			then PlayerStats.infiniteStepName(step)
			else PlayerStats.buyingStepName(step)
		-- One session per player for good: each step counts once.
		AnalyticsService:LogFunnelStepEvent(player, funnel, tostring(player.UserId), step, name, build)
	end)
end

local function levelsBeaten(p: ProfileData.Profile): number
	return ProfileData.progress(p).levels
end

local function thingsBought(p: ProfileData.Profile): number
	local n = 0
	for _ in p.paid do
		n += 1
	end
	return n
end

local function progressOf(player: Player): string
	local p = Profiles.get(player)
	return if p then PlayerStats.beatenGroup(levelsBeaten(p)) else "Profile not loaded"
end

-- Count the shards that came in since the last look as coming from `source`.
function Telemetry.earned(player: Player, source: string, kind: string?)
	local s = sessions[player]
	local p = Profiles.get(player)
	if not s or not p then
		return
	end
	local balance = Profiles.balance(p, player.UserId)
	local gained = balance - (s.balance or balance)
	s.balance = balance
	if gained > 0 then
		send("shards earned", function()
			AnalyticsService:LogEconomyEvent(
				player,
				Enum.AnalyticsEconomyFlowType.Source,
				CURRENCY,
				gained,
				balance,
				kind or Enum.AnalyticsEconomyTransactionType.Gameplay.Name,
				source
			)
		end)
	end
end

-- The profile changed: see if it got the player further. Shards that nobody claimed with
-- `earned` by now came from achievements or challenges.
function Telemetry.update(player: Player)
	local s = sessions[player]
	local p = Profiles.get(player)
	if not s or not p then
		return
	end
	Telemetry.earned(player, OTHER_SOURCE)
	reach(player, s, LEVELS, PlayerStats.levelStep(p.cleared))
	local infinite = PlayerStats.infiniteStep(Profiles.hasFeature(player, "infinite"), false, p.bestInfinite)
	reach(player, s, PlayerStats.INFINITE_FUNNEL, infinite)
	reach(player, s, PlayerStats.BUYING_FUNNEL, PlayerStats.buyingStep(Profiles.hasFeature(player, "shop"), thingsBought(p)))
end

-- Shards from earlier sessions just loaded: they weren't earned now.
function Telemetry.forgetBalance(player: Player)
	local s = sessions[player]
	if s then
		s.balance = nil
	end
end

-- Something was bought for shards. `kind` groups it ("Ride, Epic").
function Telemetry.bought(player: Player, item: string, kind: string, price: number)
	PlayerLogs.bought(player, item, price, false)
	local s = sessions[player]
	local p = Profiles.get(player)
	if not s or not p then
		return
	end
	local balance = Profiles.balance(p, player.UserId)
	s.balance = balance
	event(player, "Bought with shards", price, item, kind, progressOf(player))
	if price > 0 then
		send("shards spent", function()
			AnalyticsService:LogEconomyEvent(
				player,
				Enum.AnalyticsEconomyFlowType.Sink,
				CURRENCY,
				price,
				balance,
				Enum.AnalyticsEconomyTransactionType.Shop.Name,
				item
			)
		end)
	end
end

-- A shard pack was bought. `robux` is its list price.
function Telemetry.boughtPack(player: Player, name: string, robux: number)
	PlayerLogs.bought(player, `Shard pack: {name}`, robux, true)
	if sessions[player] then
		Telemetry.earned(player, `Shard pack: {name}`, Enum.AnalyticsEconomyTransactionType.IAP.Name)
		event(player, "Bought with Robux", robux, `Shard pack: {name}`, nil, progressOf(player))
	end
end

-- The ride got going (not just loaded).
function Telemetry.rode(player: Player, levelId: string)
	local s = sessions[player]
	local p = Profiles.get(player)
	if not s or not p then
		return
	end
	if levelId == Infinite.ID then
		reach(player, s, PlayerStats.INFINITE_FUNNEL, PlayerStats.infiniteStep(true, true, p.bestInfinite))
		return
	end
	local step = PlayerStats.rideStep(p.cleared, levelId)
	if step then
		reach(player, s, LEVELS, step)
	end
end

-- For the owner's player lookup, which has the owner, debug users and races in it as well.
function Telemetry.logRide(player: Player, ride: Ride, gaveUp: string?, isRace: boolean)
	local id, state = ride.levelId, ride.state
	local finished = gaveUp == nil and state.status == "finished"
	local why = gaveUp or state.crashReason or "Unknown"
	local endless = id == Infinite.ID or Weekly.parse(id) ~= nil
	if endless then
		why = `ended in {PlayerStats.section(ride.layout or {}, state.x)}: {why}`
	end
	PlayerLogs.rideEnded(
		player,
		`{if isRace then "Race on " else ""}{PlayerStats.levelName(id)}`,
		finished,
		if endless then nil else PlayerStats.percent(ride.level, state),
		if endless then ride.score else nil,
		why,
		gaveUp ~= nil
	)
end

-- A ride that got going is over. `gaveUp`: how the player left it, or nil if it ended by
-- itself (crash or finish).
function Telemetry.rideEnded(player: Player, ride: Ride, gaveUp: string?)
	local s = sessions[player]
	if not s then
		return
	end
	local id, state = ride.levelId, ride.state
	local name = PlayerStats.levelName(id)
	local finished = gaveUp == nil and state.status == "finished"
	local why = gaveUp or state.crashReason or "Unknown"
	s.lastLevel = name
	s.lastEnd = if finished then "After beating it" elseif gaveUp then "In the middle of it" else "After crashing"
	if id == Infinite.ID then
		local section = PlayerStats.section(ride.layout or {}, state.x)
		event(player, "Infinite run", ride.score, PlayerStats.scoreGroup(ride.score), section, why)
		return
	end
	if Weekly.parse(id) then
		event(player, "Weekly race run", ride.score, PlayerStats.scoreGroup(ride.score), PlayerStats.section(ride.layout or {}, state.x), why)
		return
	end
	local tries = (s.tries[id] or 0) + 1
	s.tries[id] = tries
	if finished then
		s.tries[id] = nil
		event(player, "Level beaten", tries, name)
	else
		local percent = PlayerStats.percent(ride.level, state)
		event(player, if gaveUp then "Level given up" else "Level failed", percent, name, PlayerStats.spot(id, percent), why)
	end
end

-- The player is leaving. Call while their profile is still there.
function Telemetry.left(player: Player)
	PlayerLogs.left(player)
	local s = sessions[player]
	if not s then
		return
	end
	sessions[player] = nil
	local minutes = math.floor((os.clock() - s.joined) / 6) / 10
	event(player, "Left the game", minutes, s.lastLevel, s.lastEnd, progressOf(player))
	local p = Profiles.get(player)
	if p then
		local beaten = levelsBeaten(p)
		event(player, "Total levels beaten", beaten, string.format("%02d levels", beaten))
		event(player, "Total things bought", thingsBought(p), PlayerStats.beatenGroup(beaten))
	end
end

function Telemetry.start()
	local function onPlayerAdded(player: Player)
		if sessions[player] or not counts(player) then
			return
		end
		local s: Session = {
			joined = os.clock(),
			steps = {},
			tries = {},
			balance = nil,
			lastLevel = "Never rode",
			lastEnd = "Never rode",
		}
		sessions[player] = s
		reach(player, s, LEVELS, PlayerStats.JOINED)
		Telemetry.update(player) -- in case the profile was quicker
	end
	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, p in Players:GetPlayers() do
		onPlayerAdded(p)
	end
end

return Telemetry
