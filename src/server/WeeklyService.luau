--!strict
-- Settles weekly races that are over: looks up where each player ended up and pays the
-- prize for that place, once. Players who weren't here when the week ended get theirs the
-- next time they join. (Riding one is RunManager's; the rules are in shared/Weekly.)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Leaderboards = require("./Leaderboards")
local ProfileData = require(ReplicatedStorage.Shared.ProfileData)
local Profiles = require("./Profiles")
local Remotes = require("./Remotes")
local ShopService = require("./ShopService")
local Telemetry = require("./Telemetry")
local Weekly = require(ReplicatedStorage.Shared.Weekly)

local CHECK_SECONDS = 20

local WeeklyService = {}

-- Yields.
local function settle(player: Player)
	-- A blank stand-in for a profile that didn't load doesn't know what was paid.
	if not Profiles.isLoaded(player) then
		return
	end
	local p = Profiles.get(player)
	if not p then
		return
	end
	for _, id in ProfileData.unsettledWeeks(p, workspace:GetServerTimeNow()) do
		local standing = Leaderboards.final(id, p.weekly[id].best)
		if not standing then
			return -- can't be read now; try again later
		end
		local prize = Weekly.prizeFor(standing.rank, standing.total)
		local shards = if prize then prize.shards else 0
		if Profiles.settleWeek(player, id, shards) and shards > 0 then
			Telemetry.earned(player, "Weekly race prize")
			Remotes.Notice:FireClient(player, `Last weekly race: {Weekly.ordinal(standing.rank)} place, +{shards} shards!`)
			ShopService.sendProfile(player)
		end
	end
end

function WeeklyService.start()
	task.spawn(function()
		while true do
			task.wait(CHECK_SECONDS)
			for _, player in Players:GetPlayers() do
				settle(player)
			end
		end
	end)
end

return WeeklyService
