--!strict
-- Daily and weekly challenges, counted and paid on the server. Like achievements, the
-- numbers come from the server's own replay of each run. A finished challenge is paid on
-- the spot, so nothing is lost if you forget to look before the reset.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Challenges = require(ReplicatedStorage.Shared.Challenges)
local Config = require(ReplicatedStorage.Shared.Config)
local Profiles = require("./Profiles")
local Remotes = require("./Remotes")
local Types = require(ReplicatedStorage.Shared.Types)

local ChallengeService = {}

-- Count something for the player. Returns true if a challenge was completed (the shard
-- balance changed). Nothing counts until the player has challenges on their menu.
local function count(player: Player, stat: Challenges.Stat, amount: number): boolean
	if not Profiles.hasFeature(player, "challenges") then
		return false
	end
	local done = Profiles.bumpChallenge(player, stat, amount)
	for _, d in done do
		Remotes.Challenge:FireClient(player, d.kind, d.challenge.desc, d.challenge.reward)
	end
	return #done > 0
end

-- Sim events from one tick of a server-checked run. Returns true if a challenge was
-- completed.
function ChallengeService.onEvents(player: Player, s: Types.BikeState, events: { Types.SimEvent }): boolean
	local paid = false
	local function add(stat: Challenges.Stat, amount: number)
		paid = count(player, stat, amount) or paid
	end
	for _, e in events do
		if e.kind == "Land" and e.flips > 0 then
			add("flips", e.flips)
			add("chain", s.chain)
			if e.flips >= 2 then
				add("doubles", 1)
			end
			if e.flips >= 3 then
				add("triples", 1)
			end
			if e.perfect then
				add("perfects", 1)
			end
		elseif e.kind == "SpikePass" then
			add("phased", 1)
		end
	end
	return paid
end

-- A run is over, however it ended (crash, finish or left early). `infiniteScore` is set
-- for infinite runs. The caller saves and sends the profile.
function ChallengeService.onRunEnd(player: Player, s: Types.BikeState, startX: number, infiniteScore: number?)
	count(player, "meters", (s.maxX - startX) / Config.Score.studsPerMeter)
	if infiniteScore then
		count(player, "infinite", infiniteScore)
	elseif s.status == "finished" then
		count(player, "finishes", 1)
	end
end

return ChallengeService
