--!strict
-- Creates the remotes the client talks to. Only the server creates them.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage.Shared.Net)

local folder = Instance.new("Folder")
folder.Name = Net.FOLDER

local function event(name: string): RemoteEvent
	local e = Instance.new("RemoteEvent")
	e.Name = name
	e.Parent = folder
	return e
end

local Remotes = {
	RequestStart = event(Net.Names.RequestStart),
	Inputs = event(Net.Names.Inputs),
	RunStarted = event(Net.Names.RunStarted),
	Snapshot = event(Net.Names.Snapshot),
	RunResult = event(Net.Names.RunResult),
	Ghost = event(Net.Names.Ghost),
	Profile = event(Net.Names.Profile),
	Shop = event(Net.Names.Shop),
	Debug = event(Net.Names.Debug),
	Market = event(Net.Names.Market),
	Notice = event(Net.Names.Notice),
	Race = event(Net.Names.Race),
	RaceState = event(Net.Names.RaceState),
	Duels = event(Net.Names.Duels),
	RacePos = event(Net.Names.RacePos),
	InfinitePage = event(Net.Names.InfinitePage),
	BoxOpened = event(Net.Names.BoxOpened),
	Achievement = event(Net.Names.Achievement),
	Leaderboard = event(Net.Names.Leaderboard),
	Challenge = event(Net.Names.Challenge),
	Streak = event(Net.Names.Streak),
	RunLink = event(Net.Names.RunLink),
	Spectate = event(Net.Names.Spectate),
	FriendScore = event(Net.Names.FriendScore),
	Film = event(Net.Names.Film),
	Clicks = event(Net.Names.Clicks),
	Lookup = event(Net.Names.Lookup),
}

folder.Parent = ReplicatedStorage

return Remotes
