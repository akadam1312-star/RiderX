--!strict
-- Points new players who crash early in infinite mode at their next level. Infinite throws
-- everything at you at once; the levels teach it one thing at a time, and most people who
-- wander off into infinite never find their way back. The card is client/LevelNudgeUi. The
-- server decides who gets it (ProfileData.nudgeLevel) and counts how often it was shown.

local LevelNudge = {}

LevelNudge.BELOW = 5 -- points: a run under this gets the card
LevelNudge.TIMES = 2 -- how often a player sees it, ever
LevelNudge.LEVELS = 2 -- levels beaten (not counting the tutorial) from which you know the way

export type Facts = {
	levels: number, -- levels finished, not counting the tutorial
	shown: number, -- times the card was shown
}

function LevelNudge.isDue(f: Facts, score: number): boolean
	return score < LevelNudge.BELOW and f.levels < LevelNudge.LEVELS and f.shown < LevelNudge.TIMES
end

-- "Level 2: Momentum" -> "LEVEL 2". Anything without a number keeps its whole name.
function LevelNudge.shortName(name: string): string
	return string.upper(string.match(name, "^Level %d+") or name)
end

return LevelNudge
