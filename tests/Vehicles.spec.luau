--!strict
-- The ride list is plain data; check it is complete and well formed.

local Impact = require("../src/shared/Impact")
local Recolors = require("../src/shared/Recolors")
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

-- White and very bright rides glow less; everything else keeps its own colours.
do
	for _, id in { "aurora", "halo", "oddball", "trophy" } do
		local v = Vehicles.get(id) :: Vehicles.Vehicle
		local k = Vehicles.glowScale(v.body)
		assert(k < 0.9, `{id}: still glows at {k}`)
	end
	assert(Vehicles.glowScale({ 255, 255, 255 }) < 0.9, "white paint stays under the bloom threshold")
	for _, id in { "phaser", "hatchback", "vortex", "shadow", "limo" } do
		assert(Vehicles.glowScale((Vehicles.get(id) :: Vehicles.Vehicle).body) == 1, `{id}: should not be dimmed`)
	end
	-- A screen flash adds contrast: bright paint must hold its level, dark paint may flare.
	for _, flash in { 0.06, 0.1, Impact.MAX_FLASH } do
		local lift, contrast = Impact.grade(flash)
		for _, v in Vehicles.LIST do
			local rest = Vehicles.brightness(v.body) * Vehicles.glowScale(v.body)
			local shown = 0.5 + (rest * Impact.steady(rest, flash) - 0.5) * (1 + contrast) + lift
			assert(shown <= math.max(rest, Impact.STEADY_FROM) + 1e-6, `{v.id}: flares to {shown} from {rest}`)
		end
		assert(Impact.steady(0.3, flash) == 1, "dark paint is left alone")
	end
	assert(Impact.steady(0.8, 0) == 1, "no flash, no change")
	local last = 0
	for c = 0, 255, 5 do
		local out = c * Vehicles.glowScale({ c, c, c })
		assert(out >= last, "brighter paint must never come out darker")
		last = out
	end
end

-- Cars have a proper front, lights in pairs, and a driver whose head can wobble.
for _, v in Vehicles.LIST do
	if not v.wide then
		continue
	end
	local wide = v.wide :: number
	local back, front = math.huge, -math.huge
	local head, left, right, screen = false, 0, 0, false
	for _, sh in v.shapes do
		local z, d = sh.z or 0, sh.d or 0
		-- Balls say where they are in studs; the rest is widened with the ride.
		local room = if sh.studs then Vehicles.trackWidth(wide) / 2 else 0.7
		assert(math.abs(z) + d / 2 < room, `{v.id}: a {sh.c} {sh.kind} reaches past the wheels`)
		screen = screen or sh.c == "screen"
		if sh.x > 0 and z < 0 then
			left += 1
		elseif sh.x > 0 and z > 0 then
			right += 1
		end
		local reach = (sh.w or 0) / 2
		back = math.min(back, sh.x - reach, sh.x2 or sh.x)
		front = math.max(front, sh.x + reach, sh.x2 or sh.x)
		local across, off = Vehicles.across(sh, wide)
		assert(math.abs(off) + across / 2 < Vehicles.trackWidth(wide) / 2, `{v.id}: a {sh.c} {sh.kind} is wider than the tyres`)
		local room = sh.room
		if v.id == "trophy" and sh.neck then
			head = true -- an open kart: a rider, not a driver behind glass
		elseif sh.neck and room then
			head = true
			assert(room.back >= 0.06 and room.front >= 0.06, `{v.id}: the driver has no room to wobble`)
		end
	end
	assert(head, `{v.id}: no wobbly driver`)
	assert(screen or v.id == "trophy", `{v.id}: no windscreen`)
	-- Too narrow for its length and a car looks stretched. (The limo is meant to.)
	local share = Vehicles.trackWidth(wide) / (front - back)
	assert(share > (if v.id == "limo" then 0.27 else 0.3) and share < 0.6, `{v.id}: width is {share} of its length`)
	print(`  {v.id} width/length {string.format("%.2f", share)}`)
	-- (One of Rothoof's antlers has snapped off, and one eye is gone.)
	assert(left > 0 and (left == right or Vehicles.baseId(v.id) == "rothoof"), `{v.id}: front is lopsided ({left} left, {right} right)`)
end
print("  ok  car fronts and drivers")

-- Open rides (bikes, trikes, the chariot): narrow tyres, and a rider with a round helmet,
-- two arms and two legs instead of shapes pulled right across the ride.
local open = 0
for _, v in Vehicles.LIST do
	local helmet, near, far = false, 0, 0
	for _, sh in v.shapes do
		if sh.kind == "ball" and sh.neck then
			helmet = true
		end
		if sh.c == "rider" then
			assert((sh.d or 9) < 0.4, `{v.id}: a stretched limb`)
			if (sh.z or 0) > 0 then
				near += 1
			else
				far += 1
			end
		end
	end
	if v.wide and near == 0 then
		continue
	end
	open += 1
	local limbs = if v.id == "tandem" then 8 else 4 -- it seats two
	assert(helmet, `{v.id}: no round helmet`)
	assert(near == limbs and far == limbs, `{v.id}: needs an arm and a leg on each side`)
	for _, w in v.wheels do
		assert(v.wide or (w.w and w.w <= 0.6), `{v.id}: wheels as wide as barrels`)
	end
end
assert(open == 12, `{open} open rides`)
print("  ok  open rides and riders")

assert(counts.Common == 7 and counts.Rare == 4 and counts.Epic == 3 and counts.Legendary == 11 and counts.Mythic == 4 and counts.Secret == 9, "rarity counts")
print(`  ok  {#Vehicles.LIST} rides, all well formed`)

-- Recolors: one for every ride you can win or buy, told apart from it and from each other.
do
	local names: { [string]: boolean } = {}
	for _, v in Vehicles.LIST do
		names[v.name] = true
		local can = v.id ~= Vehicles.STARTER_ID and v.rarity ~= "Secret"
		assert((Vehicles.recolorOf(v.id) ~= nil) == can, `{v.id}: recolor`)
		assert(Vehicles.baseId(v.id) == v.id and not v.recolorOf and not v.rims, `{v.id} is no recolor`)
	end
	for id in Recolors.BY_RIDE do
		assert(Vehicles.get(id), `a recolor of an unknown ride {id}`)
	end
	local function apart(a: Vehicles.RGB, b: Vehicles.RGB): number
		return math.abs(a[1] - b[1]) + math.abs(a[2] - b[2]) + math.abs(a[3] - b[3])
	end
	for _, r in Vehicles.RECOLORS do
		local base = Vehicles.get(Vehicles.baseId(r.id)) :: Vehicles.Vehicle
		assert(Vehicles.get(r.id) == r and Vehicles.recolorOf(base.id) == r, `{r.id}: look-up`)
		assert(#r.id <= 32, `{r.id}: the server refuses longer ids`)
		assert(not names[r.name], `two rides called {r.name}`)
		names[r.name] = true
		assert(r.shapes == base.shapes and r.rarity == base.rarity and r.price == base.price and r.noBox == base.noBox, `{r.id}: only the paint differs`)
		local rims = r.rims :: Vehicles.RGB
		assert(apart(r.body, base.body) > 100, `{r.id}: the body hardly changed`)
		assert(apart(rims, { 170, 182, 182 }) > 60, `{r.id}: the wheels look ordinary`)
	end
	print(`  ok  {#Vehicles.RECOLORS} recolors`)
end
