--!strict
-- The drawings behind the biggest win animations (shared/Accretion, CutStorm, DragonRide,
-- and for Christmas KrampusGiant, HellPit and SnowGlobe): every stroke is sane, nothing jumps between frames, and there are never so
-- many strokes that a phone would choke.

local Accretion = require("../src/shared/Accretion")
local CutStorm = require("../src/shared/CutStorm")
local DragonRide = require("../src/shared/DragonRide")
local HellPit = require("../src/shared/HellPit")
local Ink = require("../src/shared/Ink")
local KrampusGiant = require("../src/shared/KrampusGiant")
local Paint = require("../src/shared/Paint")
local SnowGlobe = require("../src/shared/SnowGlobe")

print("WinShows")

local count = 0
local function check(ax: number, ay: number, bx: number, by: number, z: number, width: number, alpha: number, _tint: Ink.Tint)
	count += 1
	for _, v in { ax, ay, bx, by, z, width, alpha } do
		assert(v == v and math.abs(v) < 1000, "every stroke is finite and near")
	end
	assert(width >= 0 and alpha >= 0 and alpha <= 1.001, `sane width and alpha ({width}, {alpha})`)
end
local function counted(draw: () -> ()): number
	count = 0
	draw()
	return count
end

-- The black hole, opening, turning and shut.
for i = 0, 20 do
	local u = i / 20
	local full = counted(function()
		Accretion.draw(check, 20, 10, 0, 5 * u, i * 3.7, u, true)
	end)
	local low = counted(function()
		Accretion.draw(check, 20, 10, 0, 5 * u, i * 3.7, u, false)
	end)
	assert(full <= 520 and low <= full / 2, `black hole strokes: {full}, low graphics {low}`)
end
-- What falls in starts where it was and ends in the middle.
for i = 1, 12 do
	local a = i / 12 * 2 * math.pi
	local dx, dy = math.cos(a) * 15, math.sin(a) * 15
	local x0, y0 = Accretion.fall(dx, dy, 0, 0.8)
	local x1, y1 = Accretion.fall(dx, dy, 1, 0.8)
	assert(math.abs(x0 - dx) < 1e-6 and math.abs(y0 - dy) < 1e-6, "falls from where it is")
	assert(math.abs(x1) < 1e-6 and math.abs(y1) < 1e-6, "falls into the hole")
end

-- The storm of cuts: in order, faster and faster, and drawn within budget.
local cuts = CutStorm.new(6, 8, 15)
assert(#cuts == CutStorm.COUNT)
for i = 3, #cuts do
	assert(cuts[i].at > cuts[i - 1].at, "cuts come one after another")
	assert(cuts[i].at - cuts[i - 1].at <= cuts[i - 1].at - cuts[i - 2].at + 1e-9, "and faster and faster")
end
for i = 0, 40 do
	local full = counted(function()
		CutStorm.draw(check, cuts, i / 40 * (CutStorm.length(cuts) + 1), 3, 1, i / 40, 0, true)
	end)
	assert(full <= 320, `cut strokes: {full}`)
	local inked = counted(function()
		CutStorm.draw(check, cuts, i / 40 * (CutStorm.length(cuts) + 1), 3, 1, i / 40, 0, true, true)
	end)
	assert(inked <= 320, `cut strokes in black and white: {inked}`)
end
assert(counted(function()
	CutStorm.draw(check, cuts, 5, 3, 1, 0, 1, true)
end) == 0, "faded cuts are gone")
local lx, ly = CutStorm.slide(cuts, 6, 40)
local rx, ry = CutStorm.slide(cuts, 6, -40)
assert(math.abs(lx - rx) + math.abs(ly - ry) > 0.3, "the two sides of the cuts slide apart")

-- The dragon, at every size it is used at.
for _, k in { 1, 0.52, 0.143 } do
	local path = DragonRide.path(k)
	assert(path.surface > 0 and path.pick > path.surface and path.finish > path.pick, "up, then under you, then on")
	local px, py = DragonRide.body(path, path.pick, 0, 0, 0, 0)
	assert(math.abs(px) < k and py > 0 and py < 5 * k, "it passes low, right where you are")
	assert(math.abs(DragonRide.angle(path, path.pick, 0)) < 0.35, "heading the way you ride")
	-- Your seat: a smooth ride that never goes under the road, once round, ending upright.
	local neck = DragonRide.NECK * k
	local seat = DragonRide.halfAt(path, neck) + 1.4 * k
	local lastX, lastY, lastA = DragonRide.body(path, path.pick + neck, neck, seat, 0, 0), nil :: number?, DragonRide.angle(path, path.pick + neck, neck)
	local turned, highest = 0, 0
	local steps = 400
	for i = 0, steps do
		local head = path.pick + neck + (path.finish - path.pick - neck) * i / steps
		local x, y = DragonRide.body(path, head, neck, seat, 0, 0)
		local a = DragonRide.angle(path, head, neck)
		assert(y > 0, "above the road")
		if lastY then
			assert(math.abs(x - lastX) < 1.5 * k and math.abs(y - lastY) < 1.5 * k, `your seat jumps at {head}`)
		end
		local da = (a - lastA + math.pi) % (2 * math.pi) - math.pi
		assert(math.abs(da) < 0.2, `your seat snaps round at {head}`)
		turned += da
		highest = math.max(highest, y)
		lastX, lastY, lastA = x, y, a
	end
	assert(turned > 2 * math.pi - 0.3 and turned < 2 * math.pi + 1.2, `once round the loop ({turned})`)
	assert(math.abs(lastA) < 1, `the right way up at the end ({lastA})`)
	assert(highest > 20 * k, "up into the sky")
	-- It is heavy: slowest where it is highest, fast down by the road, and it brakes to a stop.
	local function speed(u: number): number
		return (DragonRide.flight(path, u + 0.005) - DragonRide.flight(path, u - 0.005)) / k
	end
	assert(math.abs(DragonRide.flight(path, 0) - path.surface) < 1e-6 and math.abs(DragonRide.flight(path, 1) - path.finish) < 1e-6)
	local last = 0
	local slowest = math.huge
	for i = 1, 99 do
		local head = DragonRide.flight(path, i / 100)
		assert(head > last, "always onward")
		assert(math.abs(DragonRide.when(path, head) - i / 100) < 1e-3, "when() undoes flight()")
		last = head
		if head < path.pick then
			slowest = math.min(slowest, speed(i / 100))
		end
	end
	assert(speed(DragonRide.when(path, path.pick)) > 1.8 * slowest, "it falls faster than it climbs")
	assert(speed(0.99) < 0.5 * speed(0.8), "it brakes at the end")
	-- Pulling up shoves it about, but only a little, and it settles.
	for i = 0, 300 do
		local x0, y0 = DragonRide.body(path, path.finish, neck, 0, 0, 0, i / 100)
		local x1, y1 = DragonRide.body(path, path.finish, neck, 0, 0, 0, (i + 1) / 100)
		assert(math.abs(x1 - x0) + math.abs(y1 - y0) < 0.7 * k, "no jump as it pulls up")
		if i == 300 then
			local x, y = DragonRide.body(path, path.finish, neck, 0, 0, 0)
			assert(math.abs(x1 - x) + math.abs(y1 - y) < 0.1 * k, "it settles")
		end
	end
	for i = 0, 20 do
		local full = counted(function()
			DragonRide.eyes(check, 40, -9, 3, 3 * k, 1.3 * i / 20, -1, i / 20, i, true)
		end)
		local few = counted(function()
			DragonRide.eyes(check, 40, -9, 3, 3 * k, 1.3 * i / 20, -1, i / 20, i, false)
		end)
		assert(full <= 420 and few <= 205, `eye strokes: {full}, low graphics {few}`)
	end
	for i = 0, 30 do
		local full = counted(function()
			DragonRide.draw(check, path, path.finish * i / 30, i * 0.2, { sway = i / 30, roar = i / 30, charge = i / 30, spark = 1 }, true)
			DragonRide.blast(check, 0, 20, 5, 0.4, 74 * k, 13 * k, i * 0.2, i / 30, true)
		end)
		local low = counted(function()
			DragonRide.draw(check, path, path.finish * i / 30, i * 0.2, { sway = i / 30, roar = i / 30, charge = i / 30, spark = 1 }, false)
			DragonRide.blast(check, 0, 20, 5, 0.4, 74 * k, 13 * k, i * 0.2, i / 30, false)
		end)
		assert(full <= 1050 and low <= 520, `dragon strokes: {full}, low graphics {low}`)
	end
end
-- The Christmas ones, drawn with a pen: a filled triangle is up to two parts.
local parts: { [Ink.Tint]: boolean } = {}
local function sane(tint: Ink.Tint, ...: number)
	parts[tint] = true
	for _, v in { ... } do
		assert(v == v and math.abs(v) < 1000, `{tint} is finite and near`)
	end
end
local pen: Paint.Pen = {
	line = function(ax, ay, bx, by, z, width, alpha, tint)
		check(ax, ay, bx, by, z, width, alpha, tint)
		sane(tint, ax)
	end,
	tri = function(ax, ay, bx, by, cx, cy, z, alpha, tint)
		count += 2
		sane(tint, ax, ay, bx, by, cx, cy, z, alpha)
	end,
	dot = function(x, y, z, across, alpha, tint)
		count += 1
		sane(tint, x, y, z, across, alpha)
	end,
}
local function both(name: string, most: number, mostLow: number, draw: (boolean) -> ())
	local full = counted(function()
		draw(true)
	end)
	local low = counted(function()
		draw(false)
	end)
	assert(full <= most and low <= mostLow, `{name} strokes: {full}, low graphics {low}`)
end

local pit = HellPit.new(1, 60)
both("krampus", 860, 720, function(detail)
	KrampusGiant.draw(pen, {
		x = 0,
		y = 6,
		k = 1,
		z = -4,
		handZ = 2,
		hands = { { x = -11, y = 10, a = 1.4 }, { x = 11, y = 10, a = 1.7 } },
		grip = 1,
		roar = 1,
		eyes = 1.4,
		lean = 0.1,
		bow = 0.5,
		alpha = 1,
	}, 3.3, detail)
end)
both("pit", 680, 380, function(detail)
	HellPit.still(pen, pit, detail)
	HellPit.mouth(pen, pit, 1, 1)
	HellPit.slab(pen, pit, 0, 0, 2, detail)
	HellPit.alive(pen, pit, 2, 1, detail)
end)
-- Most of the snow globe is drawn once and the sky 20 times a second; the rest is drawn every frame.
both("snow globe, still", 1200, 960, function(detail)
	SnowGlobe.still(pen, 1, 125, detail)
	SnowGlobe.ground(pen, 1, 125, 1)
	SnowGlobe.globe(pen, 1, 1, 1, SnowGlobe.ROOM_Z, detail)
end)
both("snow globe, sky", 480, 130, function(detail)
	SnowGlobe.sky(pen, 1, 125, 2, 1, detail)
end)
both("snow globe, moving", 800, 500, function(detail)
	SnowGlobe.tree(pen, 1, 1, 1, 1, 2, detail)
	SnowGlobe.presents(pen, 1, 1, 2, detail)
	SnowGlobe.snowman(pen, 1, 1, 2)
	SnowGlobe.snow(pen, 1, 125, 2, 1, 1, 1, detail)
	SnowGlobe.room(pen, 1, 1, 2, detail)
end)
-- Up the tree without a jump, and round it as often as it says.
for i = 1, 200 do
	local x0, y0, z0 = SnowGlobe.climb((i - 1) / 200)
	local x1, y1, z1 = SnowGlobe.climb(i / 200)
	assert(y1 >= y0 and math.abs(x1 - x0) + math.abs(z1 - z0) < 2, "the climb is smooth")
end

print("  ok")
