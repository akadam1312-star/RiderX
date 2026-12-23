--!strict
-- Achievements, decided on the server. Run stats come from the server's own replay
-- of each run (the same sim events the client sees), so a client can't claim a flip
-- it didn't do. When an achievement unlocks, the player is told right away so the
-- popup lands with the trick that earned it.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Achievements = require(ReplicatedStorage.Shared.Achievements)
local Profiles = require("./Profiles")
local Remotes = require("./Remotes")
local Types = require(ReplicatedStorage.Shared.Types)

local AchievementService = {}

local function announce(player: Player, list: { Achievements.Achievement })
	for _, a in list do
		Remotes.Achievement:FireClient(player, a.id)
	end
end

-- Unlock whatever is now met. Returns true if the profile changed.
function AchievementService.check(player: Player): boolean
	local late = Profiles.payOldAchievements(player)
	if late > 0 then
		Remotes.Notice:FireClient(player, `+{late} shards for achievements you already had!`)
	end
	local met = Profiles.unlockMet(player)
	announce(player, met)
	return #met > 0 or late > 0
end

-- Sim events from one tick of a server-checked run. Returns true if anything unlocked.
function AchievementService.onEvents(player: Player, s: Types.BikeState, events: { Types.SimEvent }): boolean
	local changed = false
	for _, e in events do
		if e.kind == "Land" and e.flips > 0 then
			Profiles.bumpStat(player, "bestJump", e.flips, "max")
			Profiles.bumpStat(player, "bestChain", s.chain, "max")
			Profiles.bumpStat(player, "flips", e.flips, "add")
			if e.perfect then
				Profiles.bumpStat(player, "perfects", 1, "add")
			end
			changed = true
		elseif e.kind == "SpikePass" then
			Profiles.bumpStat(player, "phased", 1, "add")
			Profiles.bumpStat(player, "phaseRun", #s.passedSpikes, "max")
			changed = true
		end
	end
	return changed and AchievementService.check(player)
end

-- A run ended normally (not cut off for bad input). Records a finished level and saves
-- the counters. Returns true if the client's profile is out of date: something unlocked,
-- or a level was finished for the first time.
function AchievementService.onRunEnd(player: Player, levelId: string, finished: boolean): boolean
	local firstClear = finished and Profiles.markCleared(player, levelId)
	Profiles.save(player)
	return AchievementService.check(player) or firstClear
end

function AchievementService.onRaceWin(player: Player): boolean
	Profiles.bumpStat(player, "raceWins", 1, "add")
	Profiles.save(player)
	return AchievementService.check(player)
end

return AchievementService
