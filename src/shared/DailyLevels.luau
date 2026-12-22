--!strict
-- What each daily level is worth. Daily LEVELS are short special courses; the daily and
-- weekly challenges (do 20 flips and so on) are something else.
--
-- The harder a level, the more shards. How hard is measured, not guessed: a crowd of
-- made-up riders tries each one (tests/helpers/Riders), and tests/DailyDifficulty checks
-- that the pay follows the share that finishes. Nothing pays these out yet: that comes
-- with the daily system.

local DailyLevels = {}

export type Pay = { id: string, shards: { number } }

DailyLevels.MAX_SHARDS = 35 -- the most one daily level pays, for 3 stars

-- Easiest first. Total shards for a best of 1, 2 or 3 stars.
DailyLevels.PAY = {
	{ id = "daily-heavy-light", shards = { 4, 10, 20 } },
	{ id = "daily-domino", shards = { 6, 15, 30 } },
	{ id = "daily-tower", shards = { 7, 18, 35 } },
} :: { Pay }

return DailyLevels
