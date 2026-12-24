--!strict
-- The cuts of light in the Thousand Cuts win animation: where each one goes, when, and how
-- what they went through slides apart afterwards. Drawn in strokes (shared/Ink).

local Ink = require("./Ink")

export type Cut = {
	at: number, -- seconds into the storm
	x: number, -- its middle
	y: number,
	angle: number,
	half: number, -- half its length
	bend: number, -- how far it bows out
}

local CutStorm = {}

CutStorm.COUNT = 15
local FLASH = 0.05 -- seconds for a cut to shoot across

-- The storm round (x, y), on something `size` studs high. The first cut goes straight
-- through; then they come faster and faster, from all sides.
function CutStorm.new(x: number, y: number, size: number): { Cut }
	local cuts: { Cut } = {}
	local at = 0
	for i = 1, CutStorm.COUNT do
		-- Steps of the golden angle: never two alike in a row, and no neat crosses.
		local angle = (i * 2.39996 + 0.35) % math.pi - math.pi / 2
		table.insert(cuts, {
			at = at,
			x = x + (Ink.hash(i, 1) - 0.5) * size * 1.5,
			y = y + (Ink.hash(i, 2) - 0.45) * size * 0.9,
			angle = angle,
			half = size * (1.3 + 0.8 * Ink.hash(i, 3)),
			bend = size * 0.35 * (Ink.hash(i, 4) - 0.5),
		})
		at += if i == 1 then 0.3 else math.max(0.045, 0.15 * 0.86 ^ i)
	end
	return cuts
end

function CutStorm.length(cuts: { Cut }): number
	return cuts[#cuts].at + FLASH
end

function CutStorm.ends(c: Cut): (number, number, number, number)
	local dx, dy = math.cos(c.angle) * c.half, math.sin(c.angle) * c.half
	return c.x - dx, c.y - dy, c.x + dx, c.y + dy
end

-- Draw the storm `t` seconds in. `flare` 0..1 lights every cut up again; `fade` 1 = gone.
-- `inked` draws it in black and white, as on a comic page: white cuts with a black edge,
-- and now and then a black one with a white edge.
function CutStorm.draw(line: Ink.Line, cuts: { Cut }, t: number, z: number, scale: number, flare: number, fade: number, detail: boolean, inked: boolean?)
	for i, c in cuts do
		local age = t - c.at
		if age < 0 or fade >= 1 then
			continue
		end
		local grow = math.clamp(age / FLASH, 0, 1)
		local fresh = math.exp(-7 * math.max(0, age - FLASH))
		local ax, ay, bx, by = CutStorm.ends(c)
		if i % 2 == 0 then
			ax, ay, bx, by = bx, by, ax, ay
		end
		bx, by = ax + (bx - ax) * grow, ay + (by - ay) * grow
		local wide = scale * (0.1 + 0.75 * fresh + 0.4 * flare) * (1 - fade)
		local solid = (0.55 + 0.45 * math.max(fresh, flare)) * (1 - fade)
		local bend = if i % 2 == 0 then -c.bend else c.bend
		if inked then
			local black = i % 4 == 3
			if detail then
				Ink.sliver(line, ax, ay, bx, by, z - 0.2, wide * 1.7 + 0.35 * (1 - fade), 1 - fade, if black then "hot" else "ink", 10, bend)
			end
			Ink.sliver(line, ax, ay, bx, by, z + 0.02 * i, wide * 1.15, 1 - fade, if black then "ink" else "hot", if detail then 10 else 7, bend)
			continue
		end
		if detail then
			Ink.sliver(line, ax, ay, bx, by, z - 0.2, wide * 3.2, 0.3 * math.max(fresh, flare) * (1 - fade), if i % 3 == 0 then "violet" else "edge", 10, bend)
		end
		Ink.sliver(line, ax, ay, bx, by, z + 0.02 * i, wide, solid, if detail or i % 3 == 0 then "hot" else "edge", if detail then 10 else 7, bend)
	end
end

-- How far what is at (x, y) slides once the cuts let go: each cut sends its two sides
-- opposite ways along itself. Everything between the same cuts moves as one piece.
function CutStorm.slide(cuts: { Cut }, x: number, y: number): (number, number)
	local sx, sy = 0, 0
	for i = 1, math.min(6, #cuts) do
		local c = cuts[i]
		local dx, dy = math.cos(c.angle), math.sin(c.angle)
		local side = if dx * (y - c.y) - dy * (x - c.x) > 0 then 1 else -1
		sx += side * dx / 6
		sy += side * dy / 6
	end
	return sx, sy
end

return CutStorm
