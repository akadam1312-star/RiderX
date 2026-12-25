--!strict
-- Finds a way through a long hard course. Bot.solve keeps the first easing-off that gets
-- any further, which can leave it arriving at the next timed piece at a hopeless moment.
-- This one throws away its last stretch of choices and tries others instead, like a
-- player who gets back to the same spot a little sooner or later.

local Bot = require("./Bot")
local Track = require("../../src/shared/Track")

local Explorer = {}

function Explorer.solve(level: Track.CompiledLevel, tries: number): Bot.Result
	local seed = 4321
	local function between(a: number, b: number): number
		seed = (seed * 48271) % 2147483647
		return a + (b - a) * seed / 2147483647
	end
	local reads = Bot.reads
	Bot.reads = true
	local best = Bot.run(level, 0, true, {})
	local since = 0
	for _ = 1, tries do
		if best.state.status == "finished" then
			break
		end
		-- The longer it's stuck, the further back it starts changing things; past a few
		-- sections back it starts over near where it's stuck.
		local failX = best.state.x
		local back = 250 + since * 25 % 900
		local coasts: { Bot.Coast } = {}
		for _, c in best.coasts do
			if c.x1 < failX - back then
				table.insert(coasts, c)
			end
		end
		-- Now and then a long easing-off: some pieces want a much lower speed.
		local longest = if since % 3 == 2 then 250 else 90
		for _ = 1, 1 + math.floor(between(0, 2.99)) do
			local x0 = failX - between(10, back)
			table.insert(coasts, { x0 = x0, x1 = x0 + between(5, longest) })
		end
		local r = Bot.run(level, 0, true, coasts)
		since += 1
		if r.state.status == "finished" or r.state.x > failX + 20 then
			best = r
			since = 0
		end
	end
	Bot.reads = reads
	return best
end

return Explorer
