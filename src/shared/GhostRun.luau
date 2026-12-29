--!strict
-- A whole run packed small enough to save and send: where the ride was 15 times a second,
-- and whether it was phasing or on fire. About 105 bytes a second. Used for the ghosts in
-- races (server/GhostPool) and for runs shared with a link (server/RunLinks). Your own
-- best-time ghost is the older shared/Ghost, which `fromGhost` turns into one of these.
--
-- Every sample is 7 characters: how far x, y and the angle moved since the last one (two
-- characters each) and one for phase and chain. Steps are taken from what was written so
-- far, so rounding never adds up.

local Config = require("./Config")
local Types = require("./Types")

export type Run = {
	every: number, -- ticks between samples; the first is at tick `every`
	x: number, -- where the first step starts, in 1/posScale studs
	y: number,
	data: string,
}

-- A run being recorded, and one unpacked to play.
export type Recorder = { run: Run?, parts: { string }, x: number, y: number, a: number }
export type Player = { every: number, count: number, x: { number }, y: { number }, a: { number }, mark: { number } }
export type Pose = { x: number, y: number, angle: number, phasing: boolean, chain: number }

local GhostRun = {}

GhostRun.EVERY = 4
GhostRun.MAX_SAMPLES = 15 * 60 * 15 -- a longer run is recorded up to here

local POS, ANGLE = Config.Ghost.posScale, Config.Ghost.angleScale
local SAMPLE = 7 -- characters
local TURN = math.floor(2 * math.pi * ANGLE + 0.5)
local MAX_CHAIN = 44
local JUMP = 40 -- studs between two samples: further than anyone rides

-- Printable characters that need no escaping in the data store.
local CHARS: { string } = {}
local VALUE: { [number]: number } = {}
for code = 35, 126 do
	if code ~= 92 then
		VALUE[code] = #CHARS
		table.insert(CHARS, string.char(code))
	end
end
local BASE = #CHARS
local HALF = (BASE * BASE) // 2

local function pack(step: number): string
	local v = step + HALF
	return CHARS[v // BASE + 1] .. CHARS[v % BASE + 1]
end

local function step(from: number, to: number): number
	return math.clamp(to - from, -HALF, HALF)
end

function GhostRun.recorder(): Recorder
	return { run = nil, parts = {}, x = 0, y = 0, a = 0 }
end

local function add(r: Recorder, every: number, px: number, py: number, angle: number, phasing: boolean, chain: number)
	local x, y, a = math.round(px * POS), math.round(py * POS), math.round(angle * ANGLE)
	if not r.run then
		r.run = { every = every, x = x, y = y, data = "" }
		r.x, r.y = x, y
	end
	if #r.parts >= GhostRun.MAX_SAMPLES then
		return
	end
	local dx, dy = step(r.x, x), step(r.y, y)
	local da = (a - r.a + TURN // 2) % TURN - TURN // 2 -- the short way round
	r.x += dx
	r.y += dy
	r.a += da
	local mark = math.clamp(math.floor(chain), 0, MAX_CHAIN) * 2 + (if phasing then 1 else 0)
	table.insert(r.parts, pack(dx) .. pack(dy) .. pack(da) .. CHARS[mark + 1])
end

-- Call after every tick.
function GhostRun.record(r: Recorder, s: Types.BikeState, chain: number)
	if s.tick % GhostRun.EVERY == 0 then
		add(r, GhostRun.EVERY, s.x, s.y, s.angle, s.phaseTime > 0, chain)
	end
end

-- The recording so far; nil if there is nothing in it.
function GhostRun.pack(r: Recorder): Run?
	local run = r.run
	return if run then { every = run.every, x = run.x, y = run.y, data = table.concat(r.parts) } else nil
end

-- From a best-time ghost, which knows nothing of phase or fire.
function GhostRun.fromGhost(ghost: Types.GhostData): Run?
	local r = GhostRun.recorder()
	local skip = math.max(1, GhostRun.EVERY // ghost.sampleEvery)
	local f = ghost.frames
	for i = skip, #f // 3, skip do
		local at = (i - 1) * 3
		add(r, ghost.sampleEvery * skip, f[at + 1] / POS, f[at + 2] / POS, f[at + 3] / ANGLE, false, 0)
	end
	return GhostRun.pack(r)
end

local function isWhole(v: unknown): boolean
	return typeof(v) == "number" and v % 1 == 0 and math.abs(v) < 1e9
end

-- Is this a run, as far as can be told without unpacking it? For stored and sent data.
function GhostRun.isValid(value: unknown): boolean
	if typeof(value) ~= "table" then
		return false
	end
	local v = value :: any
	return isWhole(v.every)
		and v.every >= 1
		and isWhole(v.x)
		and isWhole(v.y)
		and typeof(v.data) == "string"
		and #v.data > 0
		and #v.data % SAMPLE == 0
		and #v.data <= GhostRun.MAX_SAMPLES * SAMPLE
end

-- Unpack a run to play it; nil if it's damaged.
function GhostRun.unpack(run: Run): Player?
	local p: Player = { every = run.every, count = #run.data // SAMPLE, x = {}, y = {}, a = {}, mark = {} }
	local x, y, a = run.x, run.y, 0
	for i = 1, p.count do
		local at = (i - 1) * SAMPLE
		local c1, c2, c3, c4, c5, c6, c7 = string.byte(run.data, at + 1, at + SAMPLE)
		local x1, x2, y1, y2 = VALUE[c1], VALUE[c2], VALUE[c3], VALUE[c4]
		local a1, a2, mark = VALUE[c5], VALUE[c6], VALUE[c7]
		if not (x1 and x2 and y1 and y2 and a1 and a2 and mark) then
			return nil
		end
		x += x1 * BASE + x2 - HALF
		y += y1 * BASE + y2 - HALF
		a += a1 * BASE + a2 - HALF
		p.x[i], p.y[i], p.a[i], p.mark[i] = x, y, a, mark
	end
	return p
end

-- Where the ghost is at a (fractional) tick; nil once its run is over.
function GhostRun.at(p: Player, tick: number): Pose?
	local pos = math.max(1, tick / p.every)
	local i = math.floor(pos)
	if i >= p.count then
		return nil
	end
	local t = pos - i
	if math.abs(p.x[i + 1] - p.x[i]) + math.abs(p.y[i + 1] - p.y[i]) > JUMP * POS then
		t = 0 -- through a portal: be there, don't fly there
	end
	local function mix(list: { number }): number
		return list[i] + (list[i + 1] - list[i]) * t
	end
	local mark = p.mark[i]
	return {
		x = mix(p.x) / POS,
		y = mix(p.y) / POS,
		angle = mix(p.a) / ANGLE,
		phasing = mark % 2 == 1,
		chain = mark // 2,
	}
end

return GhostRun
