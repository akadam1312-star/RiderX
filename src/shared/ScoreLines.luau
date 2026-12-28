--!strict
-- The faint lines across the infinite track for the scores to beat: your last run, your
-- best, your average and a friend's best. Pure; client/ScoreLineView draws them.
--
-- Points come from flips as well as from getting further, and the course is a new one every
-- run, so a score has no fixed place on the track. A line stands where the score is beaten
-- if you only ride on from here without another flip. Every flip brings it closer, and
-- passing it always means that the score is beaten.

local Config = require("./Config")
local Infinite = require("./Infinite")

export type Kind = "best" | "friend" | "last" | "average"
export type Goal = { kind: Kind, label: string, score: number }
export type Friend = { name: string, score: number }

local ScoreLines = {}

ScoreLines.RECENT = 20 -- runs the average is taken over
local AVERAGE_FROM = 3 -- fewer runs than this don't make an average

-- Add a run's score to the recent ones (oldest first), dropping the oldest.
function ScoreLines.record(recent: { number }, score: number)
	table.insert(recent, score)
	while #recent > ScoreLines.RECENT do
		table.remove(recent, 1)
	end
end

function ScoreLines.average(recent: { number }): number?
	if #recent < AVERAGE_FROM then
		return nil
	end
	local sum = 0
	for _, score in recent do
		sum += score
	end
	return math.floor(sum / #recent + 0.5)
end

-- The friend to go after: the first one above `best`, or your closest rival below it.
function ScoreLines.pickFriend(best: number, friends: { Friend }): Friend?
	local above: Friend? = nil
	local below: Friend? = nil
	for _, f in friends do
		if f.score > best then
			if not above or f.score < above.score then
				above = f
			end
		elseif f.score > 0 and (not below or f.score > below.score) then
			below = f
		end
	end
	return above or below
end

-- The lines for a run. One of your own scores that equals another gets no second line.
function ScoreLines.goals(best: number, recent: { number }, friend: Friend?): { Goal }
	local out: { Goal } = {}
	local taken: { [number]: boolean } = {}
	local function own(kind: Kind, label: string, score: number?)
		if score and score > 0 and not taken[score] then
			taken[score] = true
			table.insert(out, { kind = kind, label = label, score = score })
		end
	end
	own("best", "BEST", best)
	own("last", "LAST", recent[#recent])
	own("average", "AVERAGE", ScoreLines.average(recent))
	if friend and friend.score > 0 then
		table.insert(out, { kind = "friend" :: Kind, label = friend.name, score = friend.score })
	end
	return out
end

-- Where `score` is beaten with `flipPoints` and no more flips: the furthest x that takes.
-- Nil if that is past the course built so far.
function ScoreLines.place(layout: { Infinite.Placed }, flipPoints: number, score: number): number?
	local need = score + 1 - flipPoints
	if need <= 0 then
		return 0
	end
	local step = Config.Score.distanceMeters * Config.Score.studsPerMeter
	local from, cleared = 0, 0
	for i = 1, #layout - 1 do
		-- Up to the next section, only distance adds points.
		local x = math.max(from, (need - cleared) * step)
		if x < layout[i + 1].x then
			return x
		end
		from = layout[i + 1].x
		cleared += layout[i].points
	end
	return if (need - cleared) * step <= from then from else nil
end

return ScoreLines
