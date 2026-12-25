--!strict
-- Roblox's own friend picker, opened from the main menu (come and ride) or the race panel
-- (come and duel me). What the invite says is read by server/DuelService when they join.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SocialService = game:GetService("SocialService")

local Hud = require("./Hud")
local Rivals = require(ReplicatedStorage.Shared.Rivals)

local Invite = {}

local asking = false -- waiting for Roblox to say whether you can invite

-- Yields.
function Invite.friends(hud: Hud.Hud, toDuel: boolean)
	local me = Players.LocalPlayer
	if asking or not me then
		return
	end
	asking = true
	local ok, can = pcall(function(): boolean
		return SocialService:CanSendGameInviteAsync(me)
	end)
	asking = false
	if not ok or not can then
		Hud.showNotice(hud, "You can't send invites right now")
		return
	end
	local options = Instance.new("ExperienceInviteOptions")
	options.PromptMessage = if toDuel then "Invite friends to a duel" else "Invite friends to ride with you"
	options.LaunchData = Rivals.inviteData(me.UserId, toDuel)
	pcall(function()
		SocialService:PromptGameInvite(me, options)
	end)
end

return Invite
