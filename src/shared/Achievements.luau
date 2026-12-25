--!strict
-- Achievements. Pure rules shared by server and client.
--
-- Every achievement is "get stat X up to N". The server keeps the stats (from its own
-- replay of each run, so nothing the client says counts) and unlocks an achievement
-- the moment its stat reaches the goal. The client uses the same list to draw the
-- panel and progress bars.
--
-- Some achievements give a secret ride (`reward`), which can't be bought or won from
-- a loot box. The hard ones pay `shards`, once per player (ProfileData.payAchievements).

local Achievements = {}

-- What the server tracks per player. Counters only ever go up.
export type Stat =
	"bestJump" -- most flips landed in one jump
	| "bestChain" -- longest flip chain
	| "flips" -- flips landed, all time
	| "perfects" -- perfect landings, all time
	| "phased" -- hazards phased through, all time
	| "phaseRun" -- most hazards phased through in one run
	| "cleared" -- different levels finished
	| "infinite" -- infinite mode high score
	| "raceWins" -- races won (first place)
	| "level" -- player level
	| "rides" -- rides owned
	| "friendRuns" -- runs ridden with a friend on the server (shared/Friends)
	| "eggs" -- menu secrets found (shared/EasterEggs)

export type Category = "Flips" | "Landings" | "Phase" | "Levels" | "Infinite" | "Races" | "Friends" | "Collection" | "Secrets"

export type Achievement = {
	id: string,
	name: string,
	desc: string,
	category: Category,
	stat: Stat,
	goal: number,
	reward: string?, -- secret ride id unlocked with it
	shards: number?, -- shards paid when it unlocks; only for the hard ones
}

export type Stats = { [string]: number }

-- Stats that are counted by the server as runs happen and stored in the profile. The
-- rest (cleared, infinite, level, rides, eggs) are worked out from other profile data.
Achievements.STORED_STATS = { "bestJump", "bestChain", "flips", "perfects", "phased", "phaseRun", "raceWins", "friendRuns" }

Achievements.CATEGORY_ORDER = { "Flips", "Landings", "Phase", "Levels", "Infinite", "Races", "Friends", "Collection", "Secrets" } :: { Category }

-- Goals for "clear every level" are filled in by the caller (the level count lives in
-- LevelRegistry, which this module doesn't load so the client panel stays light).
Achievements.ALL_LEVELS = -1

-- What `shards` is measured against: a level pays up to 15 (its shards and 3 stars), win
-- animations cost 40 to 600 and a legendary starts at 250. An achievement most players
-- get just by playing for a while pays nothing.
local LIST: { Achievement } = {
	-- Flips in one jump
	{ id = "flip1", name = "First Flip", desc = "Land a flip", category = "Flips", stat = "bestJump", goal = 1 },
	{ id = "flip2", name = "Double Up", desc = "Land a double flip in one jump", category = "Flips", stat = "bestJump", goal = 2 },
	{ id = "flip3", name = "Hat Trick", desc = "Land a triple flip in one jump", category = "Flips", stat = "bestJump", goal = 3 },
	{ id = "flip4", name = "Quad Squad", desc = "Land a quad flip in one jump", category = "Flips", stat = "bestJump", goal = 4, reward = "gyro", shards = 25 },
	{ id = "flip5", name = "High Five", desc = "Land a quintuple flip in one jump", category = "Flips", stat = "bestJump", goal = 5, reward = "nova", shards = 60 },
	{ id = "chain10", name = "Chain Reaction", desc = "Build a 10 flip chain", category = "Flips", stat = "bestChain", goal = 10 },
	{ id = "chain25", name = "Unbroken", desc = "Build a 25 flip chain", category = "Flips", stat = "bestChain", goal = 25, shards = 40 },
	{ id = "flips100", name = "Flip Fan", desc = "Land 100 flips", category = "Flips", stat = "flips", goal = 100 },
	{ id = "flips1000", name = "Spin Cycle", desc = "Land 1,000 flips", category = "Flips", stat = "flips", goal = 1000, shards = 40 },
	-- Landings
	{ id = "perfect1", name = "Bullseye", desc = "Land a perfect landing", category = "Landings", stat = "perfects", goal = 1 },
	{ id = "perfect50", name = "Smooth Operator", desc = "Land 50 perfect landings", category = "Landings", stat = "perfects", goal = 50, reward = "halo", shards = 15 },
	{ id = "perfect250", name = "Featherweight", desc = "Land 250 perfect landings", category = "Landings", stat = "perfects", goal = 250, shards = 50 },
	-- Phase
	{ id = "phase1", name = "Ghosted", desc = "Phase through a hazard", category = "Phase", stat = "phased", goal = 1 },
	{ id = "phase100", name = "Spectral", desc = "Phase through 100 hazards", category = "Phase", stat = "phased", goal = 100, reward = "specter", shards = 15 },
	{ id = "phaseRun10", name = "Untouchable", desc = "Phase through 10 hazards in one run", category = "Phase", stat = "phaseRun", goal = 10, shards = 15 },
	-- Levels
	{ id = "clear1", name = "Off The Line", desc = "Finish a level", category = "Levels", stat = "cleared", goal = 1 },
	{ id = "clear5", name = "Halfway There", desc = "Finish 5 different levels", category = "Levels", stat = "cleared", goal = 5 },
	{ id = "clearAll", name = "Road Royalty", desc = "Finish every level", category = "Levels", stat = "cleared", goal = Achievements.ALL_LEVELS, reward = "monarch", shards = 100 },
	-- Infinite
	{ id = "inf25", name = "Warming Up", desc = "Score 25 in infinite", category = "Infinite", stat = "infinite", goal = 25 },
	{ id = "inf50", name = "In The Zone", desc = "Score 50 in infinite", category = "Infinite", stat = "infinite", goal = 50, shards = 20 },
	{ id = "inf100", name = "Endless", desc = "Score 100 in infinite", category = "Infinite", stat = "infinite", goal = 100, reward = "rift", shards = 60 },
	-- Races
	{ id = "race1", name = "First Place", desc = "Win a race", category = "Races", stat = "raceWins", goal = 1 },
	{ id = "race10", name = "Champion", desc = "Win 10 races", category = "Races", stat = "raceWins", goal = 10, reward = "trophy", shards = 40 },
	-- Friends. No shards: a second account would be an easy way to get them.
	{ id = "friend1", name = "Better Together", desc = "Ride with a friend on your server", category = "Friends", stat = "friendRuns", goal = 1 },
	{ id = "friend25", name = "Inseparable", desc = "Ride 25 runs with a friend on your server", category = "Friends", stat = "friendRuns", goal = 25, reward = "tandem" },
	-- Collection
	{ id = "level10", name = "Rising Star", desc = "Reach player level 10", category = "Collection", stat = "level", goal = 10 },
	{ id = "level25", name = "Veteran", desc = "Reach player level 25", category = "Collection", stat = "level", goal = 25, shards = 40 },
	{ id = "rides10", name = "Collector", desc = "Own 10 rides", category = "Collection", stat = "rides", goal = 10 },
	-- Secrets (menu Easter eggs, see shared/EasterEggs)
	{ id = "egg1", name = "Nosy", desc = "Find a secret on the main menu", category = "Secrets", stat = "eggs", goal = 1 },
	{ id = "egg5", name = "Egg Hunter", desc = "Find 5 secrets on the main menu", category = "Secrets", stat = "eggs", goal = 5, reward = "oddball" },
	{ id = "eggAll", name = "Nothing Hidden", desc = "Find every secret on the main menu", category = "Secrets", stat = "eggs", goal = 6 },
}

local byId: { [string]: Achievement } = {}
for _, a in LIST do
	assert(byId[a.id] == nil, `duplicate achievement id {a.id}`)
	byId[a.id] = a
end

Achievements.LIST = LIST

function Achievements.get(id: string): Achievement?
	return byId[id]
end

-- The goal, with "every level" filled in.
function Achievements.goalOf(a: Achievement, levelCount: number): number
	return if a.goal == Achievements.ALL_LEVELS then levelCount else a.goal
end

-- Achievements whose goal `stats` now meets and that aren't in `unlocked` yet, in list
-- order.
function Achievements.newlyMet(stats: Stats, unlocked: { string }, levelCount: number): { Achievement }
	local out: { Achievement } = {}
	for _, a in LIST do
		if not table.find(unlocked, a.id) and (stats[a.stat] or 0) >= Achievements.goalOf(a, levelCount) then
			table.insert(out, a)
		end
	end
	return out
end

-- Progress toward an achievement, 0..1.
function Achievements.progress(a: Achievement, stats: Stats, levelCount: number): number
	return math.clamp((stats[a.stat] or 0) / math.max(1, Achievements.goalOf(a, levelCount)), 0, 1)
end

-- The achievement that unlocks a secret ride, if any.
function Achievements.forReward(rideId: string): Achievement?
	for _, a in LIST do
		if a.reward == rideId then
			return a
		end
	end
	return nil
end

return Achievements
