--!strict
-- The slow motion replay of a crash, for filming: the last two seconds again, slowest just
-- before the hit. It only decides which moment is on screen; RunController draws it.
-- Pure; no Roblox APIs.

local Config = require("./Config")
local Types = require("./Types")

export type Replay = {
	frames: { Types.BikeState }, -- one a tick, up to the last one before the crash
	at: number, -- where in them (1 = the first)
	wait: number, -- seconds until it starts
	hold: number, -- seconds left after it
}
export type Beat = "start" | "hit" | "done"

local FailReplay = {}

FailReplay.TICKS = 120
FailReplay.MIN_TICKS = 20 -- not worth it for less
FailReplay.WAIT = 0.8 -- the real crash plays out first
FailReplay.HOLD = 0.5
FailReplay.SLOW = 0.6 -- of normal speed
FailReplay.SLOWEST = 0.25 -- for the last ticks before the crash
FailReplay.LAST = 36 -- how many those are

-- From the states of the run by tick, and the tick it crashed in. nil if it was too short.
function FailReplay.new(history: { [number]: Types.BikeState }, crashTick: number): Replay?
	local frames: { Types.BikeState } = {}
	for tick = crashTick - FailReplay.TICKS, crashTick - 1 do
		local s = history[tick]
		local running = s ~= nil and s.status == "running"
		if running then
			table.insert(frames, s)
		else
			table.clear(frames)
		end
	end
	if #frames < FailReplay.MIN_TICKS then
		return nil
	end
	return { frames = frames, at = 1, wait = FailReplay.WAIT, hold = FailReplay.HOLD }
end

function FailReplay.isPlaying(r: Replay): boolean
	return r.wait <= 0 and r.at < #r.frames
end

-- Advance by `dt` seconds; says when something happens.
function FailReplay.step(r: Replay, dt: number): Beat?
	if r.wait > 0 then
		r.wait -= dt
		return if r.wait <= 0 then "start" else nil
	end
	local last = #r.frames
	if r.at < last then
		local speed = if last - r.at <= FailReplay.LAST then FailReplay.SLOWEST else FailReplay.SLOW
		r.at = math.min(last, r.at + math.min(dt, 0.1) * Config.TICK_RATE * speed)
		return if r.at >= last then "hit" else nil
	end
	r.hold -= dt
	return if r.hold <= 0 then "done" else nil
end

-- The moment on screen: between these two states, this far along.
function FailReplay.pose(r: Replay): (Types.BikeState, Types.BikeState, number)
	local i = math.clamp(math.floor(r.at), 1, #r.frames - 1)
	return r.frames[i], r.frames[i + 1], r.at - i
end

return FailReplay
