--!strict
-- How far a run may fall behind real time before the server ends it. The limit stops
-- slow-motion play, but a phone that stutters loses a little time with every stutter, and
-- on a long run that adds up. So part of the lag is forgiven as the run goes on.
-- Pure rules, used by server/RunManager.

local Config = require("./Config")

local RunClock = {}

-- Seconds of lag forgiven so far, after `ticks` more ticks were ridden with the run `lag`
-- seconds behind real time. Only lag that is there is forgiven, so a smooth run doesn't
-- save up time to spend on slow motion later, and a run that sends nothing gets nothing.
function RunClock.forgive(forgiven: number, lag: number, ticks: number): number
	local more = ticks * Config.DT * Config.Net.lagForgiven
	return math.max(forgiven, math.min(forgiven + more, lag))
end

-- Has the run fallen too far behind?
function RunClock.isTooFarBehind(forgiven: number, lag: number): boolean
	return lag - forgiven > Config.Net.maxLagSeconds
end

return RunClock
