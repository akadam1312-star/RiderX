--!strict
-- Ghost recording and playback. A ghost is the bike pose sampled every few ticks.

local Config = require("./Config")
local Types = require("./Types")

local G = Config.Ghost
local Ghost = {}

function Ghost.newRecording(): Types.GhostData
	return { sampleEvery = G.sampleEvery, frames = {} }
end

function Ghost.record(data: Types.GhostData, state: Types.BikeState)
	if state.tick % data.sampleEvery ~= 0 then
		return
	end
	local f = data.frames
	table.insert(f, math.round(state.x * G.posScale))
	table.insert(f, math.round(state.y * G.posScale))
	table.insert(f, math.round(state.angle * G.angleScale))
end

-- Basic shape check for data coming from storage or the network.
function Ghost.isValid(data: any): boolean
	if typeof(data) ~= "table" then
		return false
	end
	if typeof(data.sampleEvery) ~= "number" or data.sampleEvery < 1 then
		return false
	end
	local frames = data.frames
	if typeof(frames) ~= "table" or #frames % 3 ~= 0 then
		return false
	end
	for _, v in frames do
		if typeof(v) ~= "number" then
			return false
		end
	end
	return true
end

-- Pose at a (fractional) tick, or nil once the ghost has finished.
function Ghost.poseAt(data: Types.GhostData, tick: number): (number?, number, number)
	local f = data.frames
	local count = #f // 3
	if count == 0 then
		return nil, 0, 0
	end
	local pos = tick / data.sampleEvery -- frame 1 is tick sampleEvery
	local i = math.floor(pos)
	if i < 1 then
		i = 1
	end
	if i >= count then
		return nil, 0, 0
	end
	local t = math.clamp(pos - i, 0, 1)
	local a, b = (i - 1) * 3, i * 3
	local x = f[a + 1] + (f[b + 1] - f[a + 1]) * t
	local y = f[a + 2] + (f[b + 2] - f[a + 2]) * t
	local a0 = f[a + 3] / G.angleScale
	local a1 = f[b + 3] / G.angleScale
	local ang = a0 + ((a1 - a0 + math.pi) % (2 * math.pi) - math.pi) * t
	return x / G.posScale, y / G.posScale, ang
end

return Ghost
