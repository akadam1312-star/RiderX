--!strict
-- What the main menu offers a new player, and when the rest opens up. A new player starts
-- with PLAY (the tutorial) and nothing else; each step below adds a little more.
--
-- To change the order or the pace, edit STEPS: that is the only place it is decided. A
-- step opens when you've finished `levels` levels after the tutorial (0 = the tutorial
-- itself) or reached `playerLevel`, whichever comes first, so someone who only rides
-- infinite gets everything too. Opening a step opens every step before it.
--
-- What a player has opened is saved (ProfileData `unlocked`) and never closes again, so
-- changing STEPS can't take anything away.

export type Feature = "levels" | "infinite" | "shop" | "inventory" | "challenges" | "achievements" | "leaderboard" | "daily" | "race"

export type Step = {
	features: { string }, -- each a Feature
	levels: number,
	playerLevel: number,
	pitch: string, -- shown when it opens
}

export type Progress = {
	tutorialDone: boolean,
	levels: number, -- levels finished, not counting the tutorial
	playerLevel: number,
}

local Unlocks = {}

Unlocks.STEPS = {
	{ features = { "levels", "infinite" }, levels = 0, playerLevel = 2, pitch = "Pick a level, or press PLAY to ride until you crash" },
	{ features = { "shop", "inventory" }, levels = 1, playerLevel = 3, pitch = "Spend your shards on a new ride" },
	-- These two share a card on the menu, so they open together.
	{ features = { "achievements", "challenges" }, levels = 2, playerLevel = 4, pitch = "Secret rides to earn, and daily tasks that pay shards" },
	{ features = { "leaderboard" }, levels = 3, playerLevel = 5, pitch = "See how you rank against everyone" },
	{ features = { "daily" }, levels = 4, playerLevel = 6, pitch = "Two special courses, new every day" },
	{ features = { "race" }, levels = 5, playerLevel = 7, pitch = "Race or duel other riders on this server" },
} :: { Step }

Unlocks.NAMES = {
	levels = "LEVELS",
	infinite = "INFINITE",
	shop = "SHOP",
	inventory = "INVENTORY",
	challenges = "CHALLENGES",
	achievements = "ACHIEVEMENTS",
	leaderboard = "LEADERBOARD",
	daily = "DAILY LEVELS",
	race = "RACE",
} :: { [string]: string }

-- Every feature in the first `count` steps (all of them if left out).
function Unlocks.upTo(count: number?): { string }
	local out: { string } = {}
	for i, step in Unlocks.STEPS do
		if i <= (count or #Unlocks.STEPS) then
			for _, f in step.features do
				table.insert(out, f)
			end
		end
	end
	return out
end

function Unlocks.isMet(step: Step, p: Progress): boolean
	if p.playerLevel >= step.playerLevel then
		return true
	end
	return if step.levels == 0 then p.tutorialDone else p.levels >= step.levels
end

-- Features that `p` has earned and `unlocked` doesn't list yet.
function Unlocks.newlyMet(p: Progress, unlocked: { string }): { string }
	local reached = 0
	for i, step in Unlocks.STEPS do
		if Unlocks.isMet(step, p) then
			reached = i
		end
	end
	local out: { string } = {}
	for _, f in Unlocks.upTo(reached) do
		if not table.find(unlocked, f) then
			table.insert(out, f)
		end
	end
	return out
end

-- The first step with something still closed, or nil when everything is open.
function Unlocks.nextStep(unlocked: { string }): Step?
	for _, step in Unlocks.STEPS do
		for _, f in step.features do
			if not table.find(unlocked, f) then
				return step
			end
		end
	end
	return nil
end

-- "SHOP + INVENTORY"
function Unlocks.title(features: { string }): string
	local names: { string } = {}
	for _, f in features do
		table.insert(names, Unlocks.NAMES[f] or string.upper(f))
	end
	return table.concat(names, " + ")
end

-- What to do to open `step`.
function Unlocks.goal(step: Step, p: Progress): string
	if step.levels == 0 then
		return "Finish the tutorial"
	end
	local left = math.max(step.levels - p.levels, 1)
	return `Finish {left} more level{if left == 1 then "" else "s"}, or reach player level {step.playerLevel}`
end

return Unlocks
