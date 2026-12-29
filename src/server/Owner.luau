--!strict
-- Who owns the game: whose account it is on, or the owner of its group. In Studio everyone
-- counts, to try things. So do the accounts in Config.CREW, everywhere.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)

local Owner = {}

local GROUP_OWNER = 255 -- the rank Roblox gives the owner of a group

function Owner.isCrew(player: Player): boolean
	return table.find(Config.CREW, string.lower(player.Name)) ~= nil
end

-- The first check of a group's game asks Roblox, so this can take a moment.
function Owner.is(player: Player): boolean
	if RunService:IsStudio() or Owner.isCrew(player) then
		return true
	elseif game.CreatorType == Enum.CreatorType.User then
		return player.UserId == game.CreatorId
	end
	local ok, rank = pcall(function(): any
		return (player :: any):GetRankInGroupAsync(game.CreatorId)
	end)
	return ok and rank == GROUP_OWNER
end

return Owner
