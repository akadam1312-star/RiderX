--!strict
-- What the legendaries wear all the time: each its own, small, smooth and close to the car;
-- and the grand one, which may be big but not without limit.

local AuraShapes = require("../src/shared/AuraShapes")
local FireColors = require("../src/shared/FireColors")
local RideAura = require("../src/shared/RideAura")
local Vehicles = require("../src/shared/Vehicles")

print("RideAura")

for _, name in AuraShapes.NAMES do
	local shape = AuraShapes.get(name)
	local mesh = shape.mesh
	local points = #mesh.pos // 3
	assert(#mesh.col == #mesh.pos and #mesh.tri % 3 == 0 and points > 0, `{name}: a whole mesh`)
	assert(#mesh.tri // 3 <= 1500, `{name}: {#mesh.tri // 3} triangles`)
	for i = 1, #mesh.tri, 3 do
		local a, b, c = mesh.tri[i], mesh.tri[i + 1], mesh.tri[i + 2]
		assert(math.min(a, b, c) >= 1 and math.max(a, b, c) <= points and a ~= b and b ~= c and a ~= c, `{name}: triangle {i}`)
	end
	for i, v in mesh.pos do
		local axis = (i - 1) % 3 + 1
		assert(math.abs(v) <= shape.size[axis] / 2 + 1e-6, `{name}: round its middle`)
	end
	for _, v in mesh.col do
		assert(v > 0 and v <= 1, `{name}: a shade of white`)
	end
	assert(math.max(shape.size[1], shape.size[2]) <= 2.1, `{name}: its size is from the middle to the edge`)
end
print(`  ok  {#AuraShapes.NAMES} shapes`)

local users: { [string]: string } = {}
for _, v in Vehicles.LIST do
	local style = RideAura.styleOf(v.id)
	assert((style ~= nil) == (v.rarity == "Legendary"), `{v.id}: legendaries, and only legendaries, wear one`)
	if style then
		assert(not users[style], `{v.id} wears the same as {users[style]}`)
		assert(not RideAura.isGrand(style), `{v.id}: only a recolor may be that grand`)
		users[style] = v.id
	end
end
for id in RideAura.STYLES do
	assert(Vehicles.get(id), `no ride called {id}`)
	for _, c in RideAura.palette(id) do
		for i = 1, 3 do
			assert(c[i] >= 0 and c[i] <= 255, `{id}: colours`)
		end
	end
end
local grand = 0
for _, r in Vehicles.RECOLORS do
	local style = RideAura.styleOf(r.id)
	if RideAura.isGrand(style) then
		grand += 1
	else
		assert(style == RideAura.styleOf(Vehicles.baseId(r.id)), `{r.id}: a recolor wears what its ride wears`)
	end
	assert(not style or FireColors.BY_RIDE[r.id], `{r.id} has colours for it`)
end
assert(grand == 1 and RideAura.styleOf("sakura-maple") == "maple", "Maple Drift is the only grand one")
print("  ok  each legendary has its own, and Maple Drift the grand one")

local EDGES: { RideAura.Edge } = {}
for i = 1, 60 do
	local a = i / 60 * 2 * math.pi
	table.insert(EDGES, { x = 3 * math.cos(a), y = 0.3 + math.sin(a), angle = a + math.pi / 2, len = 0.3 })
end

local PATHS: { [string]: (number) -> (number, number, number, number) } = {
	still = function()
		return 0, 0, 0, 0
	end,
	flat = function(t)
		return 90 * t, 0, 0, if t > 1.5 and t < 3 then 1 else 0
	end,
	flip = function(t)
		return 90 * t, 40 * t - 15 * t * t, 7 * t, 0.6
	end,
	loop = function(t)
		return 14 * math.sin(6 * t), -14 * math.cos(6 * t), 6 * t, 0
	end,
	back = function(t)
		return 40 * math.sin(3 * t), 0, 0, 0
	end,
}
local DT = 1 / 60
for id, style in RideAura.STYLES do
	local big = RideAura.isGrand(style)
	local colors = RideAura.palette(id)
	for name, path in PATHS do
		local s = RideAura.new(style, 1.6, if big then EDGES else nil)
		local count = #s.strokes
		assert(count > 5 and count <= (if big then RideAura.GRAND else RideAura.SMALL), `{style}: {count} strokes`)
		local simple = 0
		for _, o in s.strokes do
			assert(o.alpha == 0, `{style}: unseen at first`)
			assert(colors[o.tint], `{style}: no colour for {o.tint}`)
			assert(not o.heat or colors.hot, `{style}: nothing to heat up to`)
			simple += if o.detail then 0 else 1
		end
		assert(simple >= 5 and simple <= (if big then RideAura.GRAND_LOW else 10), `{style}: {simple} strokes with low graphics`)
		local was: { { number } } = {}
		local most = 0
		for f = 1, 300 do
			local t = f * DT
			if name == "flat" and f == 200 then
				RideAura.flare(s, 3)
			end
			local x, y, angle, wild = path(t)
			RideAura.step(s, x, y, angle, wild, DT)
			assert(s.shown and #s.strokes == count, `{style} {name}: the number of strokes never changes`)
			local seen = 0
			for i, o in s.strokes do
				for _, v in { o.x, o.y, o.z, o.angle, o.len, o.width, o.alpha, o.heat or 0, o.turnX or 0, o.turnY or 0, o.roll or 0 } do
					assert(v == v and math.abs(v) < 1e5, `{style} {name}: broken number in stroke {i}`)
				end
				assert(o.alpha >= 0 and o.alpha <= 1 and o.len > 0 and o.width > 0, `{style} {name}: stroke {i}`)
				local dx, dy = o.x - x, o.y - y
				if o.alpha > 0 then
					seen += 1
					local far = math.sqrt(dx * dx + dy * dy)
					assert(far <= (if big then RideAura.GRAND_REACH else RideAura.REACH), `{style} {name}: stroke {i} is {far} studs out`)
					assert(big or o.len < 1.5, `{style}: stroke {i} is {o.len} studs big`)
				end
				-- Nothing that can be seen may jump, except what is on the car as it is turned.
				local old = was[i]
				if old and (name == "flat" or name == "still") and old[3] > 0.3 and o.alpha > 0.3 and f > 30 then
					local jump = math.sqrt((dx - old[1]) ^ 2 + (dy - old[2]) ^ 2)
					assert(jump < (if big then 1.3 else 0.9), `{style} {name}: stroke {i} jumps {jump} studs at {t}`)
				end
				was[i] = { dx, dy, o.alpha }
			end
			if f > 60 then
				most = math.max(most, seen)
			end
		end
		assert(most >= 4, `{style} {name}: something to see`)
		RideAura.reset(s)
		for _, o in s.strokes do
			assert(o.alpha == 0, `{style}: gone after a reset`)
		end
		-- And it starts again somewhere else without a streak across the world.
		RideAura.step(s, 5000, 50, 0, 0, DT)
		for _, o in s.strokes do
			assert(math.abs(o.x - 5000) < 40, `{style}: starts at the ride`)
		end
	end
end
print("  ok  they stay close to the car, move smoothly and go away")
