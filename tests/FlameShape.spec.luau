--!strict
-- The look of the wheel fire: it streams the way the air blows it, moves smoothly, stays out
-- of the ground and goes out completely.

local FlameShape = require("../src/shared/FlameShape")
local WheelFire = require("../src/shared/WheelFire")

print("FlameShape")

local DT = 1 / 60

local fire = WheelFire.new(1)
local x = 0
for _ = 1, 60 do
	x += 70 * DT
	WheelFire.step(fire, 70, 0, -70, { x, 0 }, { 1 }, true, DT)
end
local licks = FlameShape.newLicks()

-- At speed every tongue ends behind and above where it starts, and starts on the tyre.
FlameShape.licks(licks, fire, 1, 0, 0, 1, 3, 1)
for k = 1, FlameShape.TONGUES do
	local l = licks[k]
	local from = math.sqrt(l.x[1] ^ 2 + l.y[1] ^ 2)
	assert(from > 0.8 and from < 0.95, `tongue {k} starts {from} from the axle`)
	assert(l.x[4] < l.x[1] + 0.05, `tongue {k} points forwards`)
	assert(l.y[4] > -1.05, `tongue {k} ends in the ground`)
end
print("  ok  flames stream back off the tyre")

-- The tyre itself burns: between them the tongues and the mantle cover all of
-- it, and the mantle stays on it and off the road.
local covered: { [number]: boolean } = {}
for i = 1, 240 do
	FlameShape.licks(licks, fire, 1, 0, 0, 1, i * DT, 1)
	for k = 1, FlameShape.TONGUES + FlameShape.MANTLE do
		local l = licks[k]
		for n = 0, 10 do
			local s = n / 10
			local u = 1 - s
			local px = u ^ 3 * l.x[1] + 3 * u * u * s * l.x[2] + 3 * u * s * s * l.x[3] + s ^ 3 * l.x[4]
			local py = u ^ 3 * l.y[1] + 3 * u * u * s * l.y[2] + 3 * u * s * s * l.y[3] + s ^ 3 * l.y[4]
			local far = math.sqrt(px * px + py * py)
			if k > FlameShape.TONGUES then
				assert(far > 0.8 and far < 1.5, `mantle {k} is {far} from the axle`)
				assert(py > -1.12, `mantle {k} is in the road at {py}`)
			end
			if l.alpha > 0.4 and far < 1.3 then
				covered[math.floor(math.deg(math.atan2(py, px)) / 30)] = true
			end
		end
	end
end
for sector = -6, 5 do
	assert(covered[sector], `the tyre never burns at {sector * 30} degrees`)
end
print("  ok  the whole tyre is on fire")

-- No tongue jumps between frames.
local worst = 0
local before: { number } = {}
for i = 1, 600 do
	FlameShape.licks(licks, fire, 1, 0, 0, 1, 3 + i * DT, 1)
	for k = 1, FlameShape.TONGUES do
		local l = licks[k]
		if i > 1 then
			worst = math.max(worst, math.abs(l.x[4] - before[k * 2 - 1]), math.abs(l.y[4] - before[k * 2]))
		end
		before[k * 2 - 1], before[k * 2] = l.x[4], l.y[4]
	end
end
assert(worst < 0.45, `a tip jumped {worst} studs in a frame`)
print("  ok  tips move smoothly")

-- Flames that tear off are gone when they start again.
for i = 0, 2000 do
	FlameShape.licks(licks, fire, 1, 0, 0, 1, i / 500, 1)
	for k = FlameShape.TONGUES + 1, FlameShape.TONGUES + FlameShape.LOOSE do
		assert(licks[k].alpha >= 0 and licks[k].alpha <= 1, "opacity")
	end
end

-- The trail burns out with the puffs, and nothing is left at no power.
for _ = 1, 40 do
	WheelFire.step(fire, 0, 0, 0, { x, 0 }, { 1 }, false, DT)
end
FlameShape.trail(licks, fire, 1, 1)
FlameShape.licks(licks, fire, 1, 0, 0, 1, 3, 0)
for k, l in licks do
	assert(l.alpha == 0, `lick {k} still burns`)
end
print("  ok  it goes out")

-- Cutting a curve short keeps it on the same path.
local whole = { 0, 1, 3, 4 }
local a, b, c, d = FlameShape.cut(whole, 0.5)
assert(a == 0 and math.abs(d - (0 + 3 * 1 + 3 * 3 + 4) / 8) < 1e-9 and b < c, "cut")
-- Layers: opacities are opacities, along the whole length.
for i, layer in FlameShape.LAYERS do
	for _, stops in { layer.alpha, FlameShape.looseAlpha(layer) } do
		assert(stops[1][1] == 0 and stops[#stops][1] == 1, `layer {i} has gaps`)
		assert(stops[#stops][2] == 0, `layer {i} ends in a hard edge`)
	end
	assert(layer.color[1][1] == 0 and layer.color[#layer.color][1] == 1, `layer {i} colours`)
end
print("  ok  layers fade out")

for i = 0, 300 do
	for k = 1, FlameShape.EMBERS do
		local e = FlameShape.ember(fire, 1, k, 0, 0, 1, i / 60)
		assert(e.alpha >= 0 and e.alpha <= 1 and e.len > 0 and e.heat >= 0 and e.heat <= 1, "ember")
	end
end
print("  ok  embers")
