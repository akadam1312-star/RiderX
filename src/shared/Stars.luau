--!strict
-- Star ratings for levels. A finished run is rated on its score plus a time bonus:
-- one point for every second under the level's par time. Finishing is 1 star; reaching
-- `two` or `three` rating points gives 2 or 3. The server works this out from its own
-- replay of the run, and the profile keeps each level's best star count.
--
-- Stars pay shards, but only the improvement: SHARDS holds the total a level pays at
-- each star count, and the shard balance counts the best star count's total once
-- (so replaying for the same stars pays nothing, and 1 -> 3 stars pays the difference).
--
-- Thresholds were set from the test bot's runs (tests/Stars.spec checks it still gets
-- 3 stars everywhere): par = the bot's time + 10 s, three = 80% of the bot's rating,
-- two = 55% of three but at least 11, so a clean finish with no flips is 1 star.

local Config = require("./Config")

export type Thresholds = { par: number, two: number, three: number }
export type Rating = { stars: number, rating: number, timeBonus: number }

local Stars = {}

Stars.MAX = 3
Stars.TIME_POINTS = 1 -- rating points per second under par
-- Total shards a level pays for a best of 1, 2 or 3 stars.
Stars.SHARDS = { 2, 5, 10 }

-- Used for a level with no entry below (a new level before it's been calibrated).
Stars.DEFAULT = { par = 60, two = 12, three = 20 }

Stars.LEVELS = {
	tutorial = { par = 36, two = 11, three = 18 }, -- bot: 13 pts in 25.3s
	level01 = { par = 28, two = 11, three = 16 }, -- bot: 10 pts in 17.7s
	level02 = { par = 30, two = 11, three = 13 }, -- bot: 7 pts in 19.2s
	level03 = { par = 30, two = 11, three = 15 }, -- bot: 9 pts in 19.6s
	level04 = { par = 33, two = 11, three = 16 }, -- bot: 11 pts in 22.1s
	level05 = { par = 34, two = 11, three = 14 }, -- bot: 8 pts in 23.1s
	level06 = { par = 35, two = 11, three = 17 }, -- bot: 12 pts in 24.1s
	level07 = { par = 27, two = 11, three = 12 }, -- bot: 4 pts in 16.2s
	level08 = { par = 37, two = 11, three = 13 }, -- bot: 7 pts in 26.5s
	level09 = { par = 41, two = 11, three = 16 }, -- bot: 11 pts in 30.2s
	level10 = { par = 43, two = 11, three = 19 }, -- bot: 14 pts in 32.3s
	level11 = { par = 41, two = 13, three = 22 }, -- bot: 18 pts in 30.2s
	level12 = { par = 36, two = 11, three = 20 }, -- bot: 16 pts in 25.7s
	level13 = { par = 44, two = 12, three = 21 }, -- bot: 17 pts in 33.8s
	level14 = { par = 38, two = 11, three = 14 }, -- bot: 8 pts in 27.8s
	level15 = { par = 33, two = 11, three = 12 }, -- bot: 3 pts in 22.8s
	level16 = { par = 36, two = 11, three = 15 }, -- bot: 9 pts in 25.9s
	level17 = { par = 33, two = 11, three = 15 }, -- bot: 9 pts in 22.1s
	level18 = { par = 34, two = 13, three = 23 }, -- bot: 19 pts in 23.4s
	level19 = { par = 40, two = 11, three = 19 }, -- bot: 14 pts in 29.1s
	level20 = { par = 37, two = 14, three = 24 }, -- bot: 21 pts in 26.2s
	level21 = { par = 37, two = 11, three = 16 }, -- bot: 11 pts in 26.5s
	level22 = { par = 41, two = 13, three = 22 }, -- bot: 18 pts in 31.0s
	level23 = { par = 44, two = 14, three = 25 }, -- bot: 22 pts in 33.0s
	level24 = { par = 32, two = 13, three = 22 }, -- bot: 18 pts in 21.5s
	level25 = { par = 39, two = 12, three = 21 }, -- bot: 17 pts in 28.6s
	level26 = { par = 39, two = 11, three = 15 }, -- bot: 9 pts in 28.4s
	level27 = { par = 37, two = 11, three = 16 }, -- bot: 10 pts in 26.9s
	level28 = { par = 59, two = 13, three = 23 }, -- bot: 19 pts in 48.8s
	level29 = { par = 45, two = 11, three = 20 }, -- bot: 15 pts in 34.0s
	level30 = { par = 58, two = 13, three = 22 }, -- bot: 18 pts in 47.5s
	-- Daily level examples (Levels/Daily). Riding them pays nothing.
	["daily-example-1"] = { par = 21, two = 11, three = 14 }, -- best line: 8 pts in 11.3s
	["daily-example-2"] = { par = 24, two = 11, three = 15 }, -- bot: 9 pts in 14.0s
	["daily-example-3"] = { par = 30, two = 11, three = 13 }, -- bot: 2 pts in 17.5s
	["daily-example-4"] = { par = 21, two = 11, three = 13 }, -- bot: 6 pts in 10.9s
} :: { [string]: Thresholds }

function Stars.thresholds(levelId: string): Thresholds
	return Stars.LEVELS[levelId] or Stars.DEFAULT
end

-- Rating points for finishing `ticks` sim ticks after the start (whole seconds only).
function Stars.timeBonus(levelId: string, ticks: number): number
	local seconds = ticks * Config.DT
	return math.max(0, math.floor((Stars.thresholds(levelId).par - seconds) * Stars.TIME_POINTS))
end

-- Stars for a finished run with this score and time.
function Stars.rate(levelId: string, score: number, ticks: number): Rating
	local th = Stars.thresholds(levelId)
	local bonus = Stars.timeBonus(levelId, ticks)
	local rating = math.max(0, math.floor(score)) + bonus
	local stars = if rating >= th.three then 3 elseif rating >= th.two then 2 else 1
	return { stars = stars, rating = rating, timeBonus = bonus }
end

-- Total shards paid for a best of `stars` on a level (0 for none).
function Stars.shardsFor(stars: number): number
	local n = math.clamp(math.floor(stars), 0, Stars.MAX)
	return if n == 0 then 0 else Stars.SHARDS[n]
end

-- "★★☆" for 2 stars.
function Stars.text(stars: number): string
	local n = math.clamp(math.floor(stars), 0, Stars.MAX)
	return string.rep("★", n) .. string.rep("☆", Stars.MAX - n)
end

return Stars
