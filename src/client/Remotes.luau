--!strict
-- Client-side handles to the remotes the server creates.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage.Shared.Net)

local folder = ReplicatedStorage:WaitForChild(Net.FOLDER)

local function get(name: string): RemoteEvent
	local r = folder:WaitForChild(name)
	if r:IsA("RemoteEvent") then
		return r :: RemoteEvent
	end
	error(`remote {name} is not a RemoteEvent`)
end

return {
	RequestStart = get(Net.Names.RequestStart),
	Inputs = get(Net.Names.Inputs),
	RunStarted = get(Net.Names.RunStarted),
	Snapshot = get(Net.Names.Snapshot),
	RunResult = get(Net.Names.RunResult),
	Ghost = get(Net.Names.Ghost),
	Profile = get(Net.Names.Profile),
	Shop = get(Net.Names.Shop),
	Debug = get(Net.Names.Debug),
	Market = get(Net.Names.Market),
	Notice = get(Net.Names.Notice),
	Race = get(Net.Names.Race),
	RaceState = get(Net.Names.RaceState),
	Duels = get(Net.Names.Duels),
	RacePos = get(Net.Names.RacePos),
	InfinitePage = get(Net.Names.InfinitePage),
	BoxOpened = get(Net.Names.BoxOpened),
	Achievement = get(Net.Names.Achievement),
	Leaderboard = get(Net.Names.Leaderboard),
	Challenge = get(Net.Names.Challenge),
	Streak = get(Net.Names.Streak),
	RunLink = get(Net.Names.RunLink),
	Spectate = get(Net.Names.Spectate),
	FriendScore = get(Net.Names.FriendScore),
	Film = get(Net.Names.Film),
	Clicks = get(Net.Names.Clicks),
	Lookup = get(Net.Names.Lookup),
}
