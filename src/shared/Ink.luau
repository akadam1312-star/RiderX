--!strict
-- Drawing with strokes of light: the shapes of the biggest win animations are worked out
-- as short lines and handed to a `Line` function one by one, every frame. client/Brush
-- turns them into glowing parts, in the level and in the shop's preview windows; tests
-- just look at the numbers.

-- What a stroke is painted with. hot = white-hot, warm = gold, edge = the world's outline
-- colour, violet = the anti-gravity purple, deep = the dark inside of a body, belly = its paler
-- underside, ember = orange fire, eye = a red glow, ink = flat black.
export type Tint = "hot" | "warm" | "edge" | "violet" | "deep" | "belly" | "ember" | "eye" | "ink"
	-- Krampus (shared/KrampusGiant) and the pit he comes out of (HellPit), whose heat1..heat8
	-- run from black to blazing
	| "cloth" | "clothDark" | "clothLight" | "rim" | "fur" | "furDark" | "skin" | "skinDark" | "hair" | "hairDark" | "hairLight"
	| "horn" | "hornDark" | "iron" | "coal" | "rock" | "rockDark"
	| "heat1" | "heat2" | "heat3" | "heat4" | "heat5" | "heat6" | "heat7" | "heat8"
	-- The snow globe (shared/SnowGlobe): sky1 is the top of its sky, sky8 the horizon
	| "sky1" | "sky2" | "sky3" | "sky4" | "sky5" | "sky6" | "sky7" | "sky8"
	| "snow" | "snowShade" | "snowDark" | "hill" | "pine" | "pineDark" | "pineLight" | "wood" | "woodDark" | "woodLight"
	| "red" | "green" | "blue" | "gold" | "goldDark" | "room" | "glass" | "aurora"

export type Line = (ax: number, ay: number, bx: number, by: number, z: number, width: number, alpha: number, tint: Tint) -> ()

local Ink = {}

local TAU = 2 * math.pi

-- A repeatable random number, 0..1.
function Ink.hash(i: number, k: number): number
	local v = math.sin(i * 91.17 + k * 47.31) * 24634.6345
	return v - math.floor(v)
end

function Ink.smooth(u: number): number
	local k = math.clamp(u, 0, 1)
	return k * k * (3 - 2 * k)
end

-- An ellipse, or the part of one from angle `from` to `to`, leaning by `tilt`.
function Ink.ring(line: Line, x: number, y: number, z: number, rx: number, ry: number, tilt: number, width: number, alpha: number, tint: Tint, count: number, from: number?, to: number?)
	if alpha <= 0.01 then
		return
	end
	local a0, a1 = from or 0, to or TAU
	local c, s = math.cos(tilt), math.sin(tilt)
	local px, py = 0, 0
	for i = 0, count do
		local a = a0 + (a1 - a0) * i / count
		local ex, ey = math.cos(a) * rx, math.sin(a) * ry
		local qx, qy = x + ex * c - ey * s, y + ex * s + ey * c
		if i > 0 then
			line(px, py, qx, qy, z, width, alpha, tint)
		end
		px, py = qx, qy
	end
end

-- A line that narrows to a point at both ends, bowed sideways by `bend` studs.
function Ink.sliver(line: Line, ax: number, ay: number, bx: number, by: number, z: number, width: number, alpha: number, tint: Tint, count: number, bend: number?)
	if alpha <= 0.01 or width <= 0.005 then
		return
	end
	local dx, dy = bx - ax, by - ay
	local long = math.max(math.sqrt(dx * dx + dy * dy), 1e-3)
	local bow = (bend or 0) * 4 / long
	local px, py = ax, ay
	for i = 1, count do
		local u = i / count
		local out = bow * u * (1 - u)
		local qx, qy = ax + dx * u - dy * out, ay + dy * u + dx * out
		line(px, py, qx, qy, z, width * math.sin(math.pi * (i - 0.5) / count) ^ 0.8, alpha, tint)
		px, py = qx, qy
	end
end

-- Light bursting out of a point: long rays of every length, thrown out from `from` to
-- `reach` studs. `u` runs 0..1.
function Ink.rays(line: Line, x: number, y: number, z: number, reach: number, u: number, count: number, width: number, tints: { Tint })
	if u <= 0 or u >= 1 then
		return
	end
	local out = 1 - (1 - u) ^ 3
	for i = 1, count do
		local a = (i + 0.8 * Ink.hash(i, 51)) / count * TAU
		local long = reach * (0.35 + 0.65 * Ink.hash(i, 52) ^ 2)
		local far = long * out
		local near = long * out * math.min(1, 0.1 + 1.1 * u)
		if far - near > 0.1 then
			local c, s = math.cos(a), math.sin(a)
			Ink.sliver(line, x + c * near, y + s * near, x + c * far, y + s * far, z, width * (0.5 + Ink.hash(i, 53)) * (1 - 0.7 * u), 1 - u ^ 2, tints[(i - 1) % #tints + 1], 5)
		end
	end
end

-- A bolt of lightning from a to b. Give it another `seed` to make it jump.
function Ink.bolt(line: Line, ax: number, ay: number, bx: number, by: number, z: number, width: number, alpha: number, tint: Tint, count: number, jag: number, seed: number)
	local dx, dy = bx - ax, by - ay
	local px, py = ax, ay
	for i = 1, count do
		local u = i / count
		local off = if i == count then 0 else (Ink.hash(i, seed) - 0.5) * 2 * jag
		local qx, qy = ax + dx * u - dy * off, ay + dy * u + dx * off
		line(px, py, qx, qy, z, width * (1 - 0.6 * u), alpha, tint)
		px, py = qx, qy
	end
end

return Ink
