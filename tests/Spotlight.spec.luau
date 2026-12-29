--!strict
-- What keeps a mythic easy to see while it phases.

local Outline = require("../src/shared/Outline")
local PhaseSpirit = require("../src/shared/PhaseSpirit")
local Spotlight = require("../src/shared/Spotlight")
local Vehicles = require("../src/shared/Vehicles")

print("Spotlight")

for _, v in Vehicles.LIST do
	local kind = v.spirit
	if not kind then
		continue
	end
	local edges: { Spotlight.Edge } = {}
	for _, sg in Outline.of(v, 0.8) do
		local dx, dy = sg.bx - sg.ax, sg.by - sg.ay
		table.insert(edges, { x = (sg.ax + sg.bx) / 2, y = (sg.ay + sg.by) / 2, angle = math.atan2(dy, dx), len = math.sqrt(dx * dx + dy * dy) })
	end
	local s = Spotlight.new(edges, 1.3)
	local count = #s.strokes
	assert(count > 20 and count < 220, `{v.id}: {count} strokes`)
	Spotlight.step(s, 5, 5, 1, 0)
	assert(not s.shown, `{v.id}: nothing to see before it phases`)
	for f = 1, 60 do
		local x, y = f * 1.7, 3 * math.sin(f / 9)
		Spotlight.step(s, x, y, f / 5, f / 60)
		assert(s.shown == (f / 60 > 0.02) and #s.strokes == count, `{v.id}: the number of strokes never changes`)
		for i, o in s.strokes do
			assert(o.alpha >= 0 and o.alpha <= 1 and o.len > 0 and o.width > 0, `{v.id}: stroke {i} can be drawn`)
			assert(math.abs(o.x - x) < Spotlight.REACH and math.abs(o.y - y) < Spotlight.REACH, `{v.id}: stroke {i} stays with the ride`)
		end
	end
	-- The shade lies over what the spirit has behind the ride.
	local spirit = PhaseSpirit.new(kind)
	for f = 1, 120 do
		local x, y = f * 1.7, 3 * math.sin(f / 20)
		PhaseSpirit.step(spirit, x, y, f < 90, 1 / 60)
		for i, o in spirit.strokes do
			local far = math.abs(o.x - x) > 3 or math.abs(o.y - y) > 2
			assert(far or o.alpha == 0 or o.z < Spotlight.SHADE_Z, `{v.id}: stroke {i} of the spirit is over the shade ({o.z}, {o.tint})`)
		end
	end
end
print("  ok  every mythic has a clear outline over a pool of shade")
