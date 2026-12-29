--!strict
-- Who owns the game: whose account it is on, or the owner of its group. In Studio everyone
-- counts, to try things.

local RunService = game:GetService("RunService")

local Owner = {}

local GROUP_OWNER = 255 -- the rank Roblox gives the owner of a group

-- The first check of a group's game asks Roblox, so this can take a moment.
function Owner.is(player: Player): boolean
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

return Owner
