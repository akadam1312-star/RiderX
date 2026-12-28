--!strict
-- What a crash says to do better has to be true: made-up riders crash, and doing what the
-- tip says from the same take-off has to work out better.

local BikeSim = require("../src/shared/BikeSim")
local Config = require("../src/shared/Config")
local CrashTips = require("../src/shared/CrashTips")
local LevelRegistry = require("../src/shared/LevelRegistry")
local Track = require("../src/shared/Track")

print("CrashTips")

local rng = 77
local function between(lo: number, hi: number): number
	rng = (rng * 48271) % 2147483647
	return lo + (hi - lo) * rng / 2147483647
end

-- From take-off: hold for `ticks`, then nothing. True if it lands.
local function lands(level: Track.CompiledLevel, from: any, ticks: number): boolean
	local s = BikeSim.clone(from)
	local start = s.tick
	while s.status == "running" and not s.grounded and s.tick < start + 400 do
		BikeSim.step(s, if s.tick - start < ticks then BikeSim.INPUT_HOLD else 0, level)
	end
	return s.status == "running"
end

local given: { [string]: number } = {}
local right, wrong, none = 0, 0, 0
for n = 1, 12 do
	local level = LevelRegistry.get(string.format("level%02d", n)) :: Track.CompiledLevel
	for _ = 1, 60 do
		local s = BikeSim.newState(level)
		local late = between(-0.6, 1.6)
		local pace = between(45, 95)
		local every = between(1, 6)
		local takeoff, held = nil :: any, 0
		while s.status == "running" and s.tick < 60 * 60 do
			local t = s.tick * Config.DT
			local hold = if s.grounded
				then s.speed < pace
				else s.airRotation + s.angVel / Config.Physics.spinDamping < 2 * math.pi + late - 0.6
			if s.grounded then
				takeoff = nil
			end
			local was = BikeSim.clone(s)
			BikeSim.step(s, (if hold then 1 else 0) + (if t % every < Config.DT then 2 else 0), level)
			if was.grounded and not s.grounded then
				takeoff, held = BikeSim.clone(s), 0
			elseif takeoff and hold then
				held += 1
			end
		end
		if s.status ~= "crashed" then
			continue
		end
		local tip = CrashTips.get(level, s)
		if not tip then
			none += 1
			continue
		end
		given[tip.text] = (given[tip.text] or 0) + 1
		assert(#tip.text <= 48 and #(tip.touchText or "") <= 48)
		if s.crashReason == "Bad landing" and takeoff then
			-- Some amount less (or more) holding lands it, and it's the nearer way to go.
			local sooner, longer = math.huge, math.huge
			for d = 1, 90 do
				if sooner == math.huge and d <= held and lands(level, takeoff, held - d) then
					sooner = d
				end
				if longer == math.huge and lands(level, takeoff, held + d) then
					longer = d
				end
			end
			if sooner < math.huge or longer < math.huge then
				local says = string.find(tip.text, "sooner") ~= nil
				if says == (sooner <= longer) or (says and sooner < math.huge and s.angVel > 5) then
					right += 1
				else
					wrong += 1
				end
			end
		end
	end
end
for text, count in given do
	print(`  {count} x {text}`)
end
print(`  {none} without a tip; landing tips right {right}, wrong {wrong}`)
assert(right > 40 and wrong <= right * 0.08, "landing tips point the wrong way")
