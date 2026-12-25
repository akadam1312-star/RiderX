--!strict
-- Which rides burn in colours of their own.

local FireColors = require("../src/shared/FireColors")
local FlameShape = require("../src/shared/FlameShape")
local Vehicles = require("../src/shared/Vehicles")
local WheelFire = require("../src/shared/WheelFire")

print("FireColors")

local seen: { [string]: string } = {}
local count = 0
for _, list in { Vehicles.LIST, Vehicles.RECOLORS } do
	for _, v in list do
		local own = FireColors.BY_RIDE[v.id]
		local rare = v.rarity == "Legendary" or v.rarity == "Mythic"
		assert((own ~= nil) == rare, `{v.id} ({v.rarity}) has the wrong fire`)
		assert(FireColors.get(v.id) == own, v.id)
		if own then
			count += 1
			assert((own.second ~= nil) == (v.rarity == "Mythic"), `{v.id}: only mythics have a second fire`)
			local key = `{table.concat(own.main, ",")}/{table.concat(own.tip, ",")}`
			assert(not seen[key], `{v.id} burns just like {seen[key]}`)
			seen[key] = v.id
			for _, c in { own.main, own.tip, own.second or own.main } do
				assert(#c == 3 and math.min(c[1], c[2], c[3]) >= 0 and math.max(c[1], c[2], c[3]) <= 255, `{v.id} colour`)
			end
			local layers, embers = FlameShape.tinted(own.main, own.tip)
			assert(#layers == #FlameShape.LAYERS, "a colour for every layer")
			table.insert(layers, embers)
			for _, stops in layers do
				assert(stops[1][1] == 0 and stops[#stops][1] == 1, `{v.id} has gaps in its colours`)
			end
		end
	end
end
local known = 0
for id in FireColors.BY_RIDE do
	assert(Vehicles.get(id), `no ride called {id}`)
	known += 1
end
assert(known == count, "colours nobody uses")
assert(FireColors.get("nobody") == nil, "unknown rides burn white")
print(`  ok  {count} legendaries and mythics, each with its own fire`)

-- A mythic's comets stay round the tyre and off the road, and its tails stream back, for any
-- way it moves; all of it goes out.
local plain = FlameShape.newLicks()
local licks = FlameShape.newLicks(nil, true)
assert(#plain == FlameShape.LICKS and #licks == #plain + FlameShape.COMETS + FlameShape.TAILS, "extras")
for _, vel in { { 70, 0 }, { 60, -45 }, { 60, 45 }, { 115, 0 } } do
	local fire = WheelFire.new(1)
	for i = 1, 240 do
		WheelFire.step(fire, vel[1], vel[2], -vel[1], { 0, 0 }, { 1 }, true, 1 / 60)
		FlameShape.licks(licks, fire, 1, 0, 0, 1, i / 60, 1)
		if i < 60 then
			continue
		end
		for k = FlameShape.LICKS + 1, FlameShape.LICKS + FlameShape.COMETS do
			local l = licks[k]
			for n = 0, 10 do
				local s = n / 10
				local u = 1 - s
				local px = u ^ 3 * l.x[1] + 3 * u * u * s * l.x[2] + 3 * u * s * s * l.x[3] + s ^ 3 * l.x[4]
				local py = u ^ 3 * l.y[1] + 3 * u * u * s * l.y[2] + 3 * u * s * s * l.y[3] + s ^ 3 * l.y[4]
				local far = math.sqrt(px * px + py * py)
				assert(far > 0.8 and far < 1.5 and py > -1.12, `comet at {px}, {py}`)
			end
		end
		for k = #licks - FlameShape.TAILS + 1, #licks do
			assert(licks[k].x[4] < -2, `tail ends at {licks[k].x[4]}`)
		end
	end
	FlameShape.licks(licks, fire, 1, 0, 0, 1, 9, 0)
	for k = FlameShape.LICKS + 1, #licks do
		assert(licks[k].alpha == 0, "still burning")
	end
end
print("  ok  comets and tails")
