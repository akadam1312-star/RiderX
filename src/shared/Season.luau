--!strict
-- Times of the year when something special is on. Worked out from the time alone (UTC), so
-- every server and player agrees, and it comes back every year by itself.

local Season = {}

type Dates = { from: { number }, to: { number }, untilText: string } -- { month, day }, both included

-- To move or stretch a season, change its dates here.
Season.DATES = {
	christmas = { from = { 12, 1 }, to = { 1, 6 }, untilText = "JANUARY 6" },
} :: { [string]: Dates }

-- Is it on at this time (use workspace:GetServerTimeNow())?
function Season.isOn(id: string, time: number): boolean
	local dates = Season.DATES[id]
	if not dates then
		return false
	end
	local now = os.date("!*t", math.floor(time)) :: { month: number, day: number }
	local day = now.month * 100 + now.day
	local from, to = dates.from[1] * 100 + dates.from[2], dates.to[1] * 100 + dates.to[2]
	if from <= to then
		return day >= from and day <= to
	end
	return day >= from or day <= to -- it runs over New Year
end

return Season
