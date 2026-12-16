--!strict
-- Flip outlines: every ride's silhouette traces to a modest number of clean strokes.

local Outline = require("../src/shared/Outline")
local Vehicles = require("../src/shared/Vehicles")

print("Outline")

for _, v in Vehicles.LIST do
	local segs = Outline.of(v, 1)
	assert(#segs >= 8 and #segs <= 160, `{v.id}: {#segs} strokes`)
	for _, s in segs do
		for _, n in { s.ax, s.ay, s.bx, s.by } do
			assert(n == n and math.abs(n) < 20, `{v.id}: bad point`)
		end
	end
	local again = Outline.of(v, 1)
	assert(#again == #segs, `{v.id}: outline not deterministic`)
end
print(`  ok  {#Vehicles.LIST} rides trace to clean outlines`)
