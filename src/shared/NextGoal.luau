--!strict
-- The one thing to chase next, shown at the end of a level: something almost within reach,
-- how far along it is and what is left to do. Pure; client/GoalUi draws it.
--
-- New players see what opens next on the menu until everything has. After that it's
-- whichever is closest to done: the next loot box, one of today's challenges or a ride they
-- are saving for.

local Challenges = require("./Challenges")
local Market = require("./Market")
local Progression = require("./Progression")
local Unlocks = require("./Unlocks")
local Vehicles = require("./Vehicles")

export type Goal = {
	kind: string, -- what sort of goal, in small letters above the name
	name: string,
	left: string, -- what it takes
	progress: number, -- 0..1
}

export type Facts = {
	unlocked: { string }, -- menu features
	tutorialDone: boolean,
	levelsDone: number, -- not counting the tutorial
	xp: number,
	shards: number,
	owned: { string }, -- rides
	challenges: Challenges.Progress,
}

local NextGoal = {}

local function toUnlock(f: Facts): Goal?
	local step = Unlocks.nextStep(f.unlocked)
	if not step then
		return nil
	end
	local left = math.max(step.levels - f.levelsDone, 1)
	return {
		kind = "OPENS NEXT",
		name = Unlocks.title(step.features),
		left = if step.levels == 0 then "Finish the tutorial" else `{left} more level{if left == 1 then "" else "s"}`,
		progress = if step.levels == 0 then 0 else math.clamp((step.levels - left) / step.levels, 0, 1),
	}
end

local function toBox(f: Facts): Goal
	local level, into = Progression.levelOf(f.xp)
	local from = Progression.boxesEarned(level) * Progression.BOX_EVERY
	local target = from + Progression.BOX_EVERY
	local have, need = into, 0
	for l = math.max(from, 1), target - 1 do
		local xp = Progression.xpToNext(l)
		need += xp
		if l < level then
			have += xp
		end
	end
	return {
		kind = "NEXT LOOT BOX",
		name = `PLAYER LEVEL {target}`,
		left = `{Challenges.number(need - have)} XP to go`,
		progress = math.clamp(have / need, 0, 1),
	}
end

-- The unfinished daily challenge that is furthest along.
local function toChallenge(f: Facts, now: number): Goal?
	local period = Challenges.period("daily", now)
	local track = f.challenges.daily
	local best: Goal? = nil
	for _, c in Challenges.current("daily", period) do
		if track.period == period and not Challenges.isDone(track, c) then
			local have = Challenges.have(track, c)
			if not best or have / c.goal > best.progress then
				best = {
					kind = `DAILY CHALLENGE  +{c.reward} SHARDS`,
					name = string.upper(c.desc),
					left = `{Challenges.number(have)} of {Challenges.number(c.goal)}`,
					progress = have / c.goal,
				}
			end
		end
	end
	return best
end

-- The cheapest ride in the shop that costs more than they have.
local function toRide(f: Facts): Goal?
	local pick: Vehicles.Vehicle? = nil
	for _, v in Vehicles.LIST do
		if Market.isAlwaysSold(v) and v.price > f.shards and not table.find(f.owned, v.id) then
			if not pick or v.price < pick.price then
				pick = v
			end
		end
	end
	if not pick then
		return nil
	end
	return {
		kind = "NEW RIDE",
		name = string.upper(pick.name),
		left = `{f.shards} of {pick.price} shards`,
		progress = math.clamp(f.shards / pick.price, 0, 1),
	}
end

-- `now` is the server's time.
function NextGoal.pick(f: Facts, now: number): Goal
	local unlock = toUnlock(f)
	if unlock then
		return unlock
	end
	local best = toBox(f)
	for _, g in { toChallenge(f, now) or best, toRide(f) or best } do
		if g.progress > best.progress then
			best = g
		end
	end
	return best
end

return NextGoal
