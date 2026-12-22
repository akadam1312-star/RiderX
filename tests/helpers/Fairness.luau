--!strict
-- Fair phasing: hazards close together (less than 100 studs apart) form one group that
-- a single phase has to cover. Keep every group short, so a phase started a bit early
-- or at lower speed still clears it, and nothing deadly sits right where it runs out.

local Types = require("../../src/shared/Types")

local Fairness = {}

Fairness.MAX_GROUP = 90
Fairness.MIN_SPACING = 100

function Fairness.check(id: string, def: Types.LevelDef)
	local spans: { { number } } = {}
	for _, sp in def.spikes do
		table.insert(spans, { sp.x - sp.w / 2, sp.x + sp.w / 2 })
	end
	for _, o in def.obstacles or {} do
		local reach = math.max(o.hx, o.hy) * (if o.spin then 1.42 else 1)
			+ (if o.motion then math.abs(o.motion.dx) else 0)
			+ (if o.orbit then o.orbit.r else 0)
		table.insert(spans, { o.x - reach, o.x + reach })
	end
	for _, r in def.rotors or {} do
		if r.spiked then
			local reach = r.radius + (if r.motion then math.abs(r.motion.dx) else 0)
			table.insert(spans, { r.x - reach, r.x + reach })
		end
	end
	table.sort(spans, function(a, b)
		return a[1] < b[1]
	end)
	local start, finish = nil :: number?, -math.huge
	local function close()
		if start and finish - start > Fairness.MAX_GROUP then
			error(`{id}: hazards from x={math.floor(start)} to {math.floor(finish)} are too long for one phase`, 0)
		end
	end
	for _, s in spans do
		if start == nil or s[1] - finish >= Fairness.MIN_SPACING then
			close()
			start = s[1]
		end
		finish = math.max(finish, s[2])
	end
	close()
end

return Fairness
