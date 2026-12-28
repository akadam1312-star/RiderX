--!strict
-- Pays the daily streak (shared/Streak) for the first ride of the day, on any level or in
-- infinite, however it ends. It starts once the tutorial is done, like the rest of the menu.

local Profiles = require("./Profiles")
local Remotes = require("./Remotes")
local StreakReminder = require("./StreakReminder")
local Telemetry = require("./Telemetry")

local StreakService = {}

-- A run is over and the bike got going in it. The caller sends the profile.
function StreakService.onRide(player: Player)
	if not Profiles.hasFeature(player, "levels") then
		return
	end
	Telemetry.update(player) -- what challenges just paid isn't the streak's
	local paid = Profiles.rideStreak(player)
	local p = Profiles.get(player)
	if paid == 0 or not p then
		return
	end
	Telemetry.earned(player, "Daily streak")
	Remotes.Streak:FireClient(player, p.streak.count, paid)
	StreakReminder.schedule(player)
end

return StreakService
