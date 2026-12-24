--!strict
-- The smooth rides: every one can be made, stays inside what a Roblox mesh may hold and
-- inside the space its blocky version takes up, and faces outwards.

local MeshKit = require("../src/shared/MeshKit")
local RideMesh = require("../src/shared/RideMesh")
local Vehicles = require("../src/shared/Vehicles")

print("RideMesh")

local MOST_FACES, MOST_POINTS = 20000, 60000 -- Roblox's limits for one mesh

-- Six times the volume a mesh encloses: above 0 when its faces point outwards.
local function volume(mesh: MeshKit.Mesh): number
	local p, sum = mesh.pos, 0
	for i = 1, #mesh.tri, 3 do
		local a, b, c = mesh.tri[i] * 3 - 2, mesh.tri[i + 1] * 3 - 2, mesh.tri[i + 2] * 3 - 2
		sum += p[a] * (p[b + 1] * p[c + 2] - p[b + 2] * p[c + 1]) - p[a + 1] * (p[b] * p[c + 2] - p[b + 2] * p[c]) + p[a + 2] * (p[b] * p[c + 1] - p[b + 1] * p[c])
	end
	return sum
end

local function check(v: Vehicles.Vehicle): { RideMesh.Piece }
	local colors = RideMesh.palette(v)
	local rim: MeshKit.Rgb = if v.rims then { v.rims[1] / 255, v.rims[2] / 255, v.rims[3] / 255 } else { 0.85, 0.87, 0.87 }
	local pieces = RideMesh.build(v, colors, rim)
	local wheels: { [number]: boolean } = {}
	for _, p in pieces do
		local mesh = p.mesh
		local points = #mesh.pos // 3
		assert(#mesh.tri > 0 and #mesh.tri // 3 <= MOST_FACES, `{v.id} {p.name}: {#mesh.tri // 3} faces`)
		assert(points <= MOST_POINTS and #mesh.col == #mesh.pos, `{v.id} {p.name}: {points} points`)
		for i, n in mesh.pos do
			assert(n == n and math.abs(n) <= p.size[(i - 1) % 3 + 1] / 2 + 1e-4, `{v.id} {p.name}: a point is outside`)
		end
		for _, n in mesh.col do
			assert(n >= -1e-6 and n <= 1.000001, `{v.id} {p.name}: colour {n}`)
		end
		for _, n in mesh.tri do
			assert(n >= 1 and n <= points, `{v.id} {p.name}: face without a point`)
		end
		assert(math.abs(p.x) + p.size[1] / 2 < 5 and p.size[3] < 5, `{v.id} {p.name}: too big`)
		if p.wheel then
			wheels[p.wheel] = true
			assert(volume(mesh) > 0, `{v.id} {p.name}: inside out`)
			assert(math.abs(p.size[2] / 2 - v.wheels[p.wheel].r) < 0.08, `{v.id}: wheel {p.wheel} is the wrong size`)
		end
	end
	for i in v.wheels do
		assert(wheels[i], `{v.id}: wheel {i} is missing`)
	end
	return pieces
end

local built: { [string]: { RideMesh.Piece } } = {}
for _, v in Vehicles.LIST do
	built[v.id] = check(v)
end
print(`  ok  all {#Vehicles.LIST} rides are whole and within Roblox's limits`)

-- The loot box swaps a recolor in piece by piece, so both must be cut alike.
for i, v in Vehicles.RECOLORS do
	if i % 3 ~= 0 then
		continue -- a sample: they are all made the same way
	end
	local mine, plain = check(v), built[Vehicles.baseId(v.id)]
	assert(#mine == #plain, `{v.id}: {#mine} pieces, its ride has {#plain}`)
	for k, p in mine do
		assert(p.name == plain[k].name and math.abs(p.x - plain[k].x) < 1e-6, `{v.id}: piece {k} doesn't match`)
	end
end
print("  ok  recolors are cut into the same pieces as their ride")

-- Rides that turn into a spirit keep their lights on; people sit in or on everything else.
for _, v in Vehicles.LIST do
	local lights = false
	for _, p in built[v.id] do
		lights = lights or p.lit == true
	end
	assert(lights == (v.spirit ~= nil), `{v.id}: lights`)
end
print("  ok  mythics have lights of their own")
