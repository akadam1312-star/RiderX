--!strict
-- The ride list is plain data; check it is complete and well formed.

local Vehicles = require("../src/shared/Vehicles")

print("Vehicles")
local counts: { [string]: number } = {}
for _, v in Vehicles.LIST do
	counts[v.rarity] = (counts[v.rarity] or 0) + 1
	assert(#v.wheels >= (if v.rarity == "Secret" then 1 else 2), `{v.id}: needs wheels`)
	assert(#v.shapes >= 1, `{v.id}: has no body`)
	for _, w in v.wheels do
		assert(w.r > 0.3 and w.r < 2.5, `{v.id}: odd wheel size {w.r}`)
	end
	for _, s in v.shapes do
		if s.layer then
			assert(s.layer >= 1 and s.layer <= 14, `{v.id}: layer {s.layer} would poke through the wheels`)
		end
		if s.kind == "box" or s.kind == "tri" then
			assert((s.w or 0) > 0 and (s.h or 0) > 0, `{v.id}: inside-out {s.kind}`)
		end
		if s.kind == "bar" then
			assert(s.x2 and s.y2 and s.t, `{v.id}: bar needs an end and a thickness`)
		elseif s.kind == "box" then
			assert(s.w and s.h, `{v.id}: box needs a size`)
		else
			assert(s.w, `{v.id}: disc needs a diameter`)
		end
	end
	assert(#v.body == 3 and #v.accent == 3, `{v.id}: colours are RGB triples`)
	if v.id == Vehicles.STARTER_ID or v.rarity == "Secret" then
		assert(v.price == 0, `{v.id}: the starter and secret rides are never bought`)
	else
		assert(v.price > 0, `{v.id}: needs a price`)
	end
end

-- Cars have a proper front, lights in pairs, and a driver whose head can wobble.
for _, v in Vehicles.LIST do
	if not v.wide then
		continue
	end
	local head, left, right, screen = false, 0, 0, false
	for _, sh in v.shapes do
		local z, d = sh.z or 0, sh.d or 0
		assert(math.abs(z) + d / 2 < 0.7, `{v.id}: a {sh.c} {sh.kind} reaches past the wheels`)
		screen = screen or sh.c == "screen"
		if sh.x > 0 and z < 0 then
			left += 1
		elseif sh.x > 0 and z > 0 then
			right += 1
		end
		local room = sh.room
		if sh.neck and room then
			head = true
			assert(room.back >= 0.06 and room.front >= 0.06, `{v.id}: the driver has no room to wobble`)
		end
	end
	assert(head, `{v.id}: no wobbly driver`)
	assert(screen, `{v.id}: no windscreen`)
	assert(left > 0 and left == right, `{v.id}: front is lopsided ({left} left, {right} right)`)
end
print("  ok  car fronts and drivers")

assert(counts.Common == 7 and counts.Rare == 4 and counts.Epic == 3 and counts.Legendary == 3 and counts.Secret == 8, "rarity counts")
print(`  ok  {#Vehicles.LIST} rides, all well formed`)
