--!strict
-- How much lag a run is forgiven before the server ends it.

local Config = require("../src/shared/Config")
local RunClock = require("../src/shared/RunClock")

print("RunClock")

local function ok(name: string, cond: boolean)
	if not cond then
		error(`FAILED: {name}`, 0)
	end
	print(`  ok  {name}`)
end

-- Ride `seconds` of real time at `speed` (1 = real time), losing `stall` seconds every
-- `every` seconds. Returns when the run was ended, or nil.
local function ride(seconds: number, speed: number, stall: number, every: number): number?
	local now, ticks, forgiven, owed = 0, 0, 0, 0
	local nextStall = every
	while now < seconds do
		now += Config.DT
		if now >= nextStall then
			now += stall
			nextStall = now + every
		end
		owed += speed
		local step = math.floor(owed)
		owed -= step
		ticks += step
		local lag = now - ticks * Config.DT
		forgiven = RunClock.forgive(forgiven, lag, step)
		if RunClock.isTooFarBehind(forgiven, lag) then
			return now
		end
	end
	return nil
end

ok("a smooth run goes on", ride(1200, 1, 0, 60) == nil)
ok("half a second lost every 10 seconds is fine for 20 minutes", ride(1200, 1, 0.5, 10) == nil)
ok("one long freeze ends the run", ride(60, 1, 6, 30) ~= nil)
ok("a freeze after a long smooth run still ends it", ride(700, 1, 6, 600) ~= nil)
local slow = ride(60, 0.75, 0, 999)
ok("slow motion is ended", slow ~= nil and slow < 45)
ok("sending nothing is ended in time", (ride(60, 0, 0, 999) or 60) < Config.Net.maxLagSeconds + 0.1)
