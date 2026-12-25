--!strict
-- Around the duel itself (which RaceService runs): the record between each pair of
-- players, and friends invited from outside the server.
--
-- A friend who joins from an invite (client/Invite sends it) but lands in another server is
-- moved to the sender's. If the invite was to a duel, they also count as challenging
-- whoever sent it, so the sender gets the usual ACCEPT box as soon as both are free.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TeleportService = game:GetService("TeleportService")

local Profiles = require("./Profiles")
local Remotes = require("./Remotes")
local Rivals = require(ReplicatedStorage.Shared.Rivals)

local JOIN_DATA_WAIT = 10 -- seconds; what an invite carries can arrive a little after the player
local OFFER_FOR = 180 -- seconds a joined friend's challenge waits for both to be free
local OFFER_EVERY = 2

type Offer = (from: Player, target: Player) -> boolean

local DuelService = {}

local ready: { [Player]: boolean } = {}

local function sendRecords(player: Player)
	local p = Profiles.get(player)
	if p and player.Parent then
		Remotes.Duels:FireClient(player, Rivals.rows(p.rivals))
	end
end

-- `player`'s record against `other`, or nil if they never duelled.
function DuelService.recordOf(player: Player, other: Player): Rivals.Record?
	local p = Profiles.get(player)
	return if p then Rivals.get(p.rivals, other.UserId) else nil
end

-- A duel ended; no winner if neither of them finished.
function DuelService.record(a: Player, b: Player, winner: Player?)
	local function add(player: Player, other: Player)
		local result: Rivals.Result = if winner == nil then "none" elseif winner == player then "won" else "lost"
		Profiles.addDuel(player, other, result)
		sendRecords(player)
	end
	add(a, b)
	add(b, a)
end

-- Who invited this player, whether it's to a duel, and whether they've already been moved
-- here for it.
local function inviter(player: Player): (number?, boolean, boolean)
	local deadline = os.clock() + JOIN_DATA_WAIT
	while player.Parent do
		local data = player:GetJoinData()
		local moved = data.TeleportData
		if typeof(moved) == "table" then
			local t = moved :: any
			if typeof(t.duelWith) == "number" then
				return t.duelWith, true, true
			elseif typeof(t.rideWith) == "number" then
				return t.rideWith, false, true
			end
		end
		local id, toDuel = Rivals.invitedBy(data.LaunchData)
		if id or os.clock() >= deadline then
			return id, toDuel, false
		end
		task.wait(1)
	end
	return nil, false, false
end

-- Move the player to the server their friend is in. Only for real friends, so an invite
-- link can't be used to follow a stranger around.
local function moveTo(player: Player, friendId: number, toDuel: boolean)
	local ok, err = pcall(function()
		if not player:IsFriendsWithAsync(friendId) then
			return
		end
		local _, _, placeId, jobId = TeleportService:GetPlayerPlaceInstanceAsync(friendId)
		if placeId ~= game.PlaceId or typeof(jobId) ~= "string" or jobId == "" or jobId == game.JobId then
			return
		end
		local options = Instance.new("TeleportOptions")
		options.ServerInstanceId = jobId
		options:SetTeleportData(if toDuel then { duelWith = friendId } else { rideWith = friendId })
		TeleportService:TeleportAsync(placeId, { player }, options)
	end)
	if not ok then
		warn(`[DuelService] couldn't move {player.Name} to their friend's server: {err}`)
	end
end

local function answerInvite(player: Player, offer: Offer)
	local id, toDuel, moved = inviter(player)
	if not id or id == player.UserId then
		return
	end
	if not Players:GetPlayerByUserId(id) then
		if not moved then
			moveTo(player, id, toDuel)
		end
		return
	end
	if not toDuel then
		return -- here to ride: FriendService tells both of them
	end
	local deadline = os.clock() + OFFER_FOR
	while player.Parent and os.clock() < deadline do
		local from = Players:GetPlayerByUserId(id)
		if not from or offer(player, from) then
			return
		end
		task.wait(OFFER_EVERY)
	end
end

-- `offer` shows the second player a challenge from the first, if both are free.
function DuelService.start(offer: Offer)
	-- The client says when it can show things, once.
	Remotes.Duels.OnServerEvent:Connect(function(player: Player)
		if ready[player] then
			return
		end
		ready[player] = true
		while player.Parent and not Profiles.get(player) do
			task.wait(0.5)
		end
		sendRecords(player)
		answerInvite(player, offer)
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		ready[player] = nil
	end)
end

return DuelService
