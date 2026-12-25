--!strict
-- Filled shapes for drawings made of parts: smooth outlines, cutting them into triangles, and
-- laying down bands and chains. Everything goes through a `Pen`, which client/Brush makes
-- (glowing parts); tests hand in one that only looks at the numbers.

local Ink = require("./Ink")

export type Tint = Ink.Tint
export type Tri = (ax: number, ay: number, bx: number, by: number, cx: number, cy: number, z: number, alpha: number, tint: Tint) -> ()
export type Dot = (x: number, y: number, z: number, across: number, alpha: number, tint: Tint) -> ()
export type Pen = { line: Ink.Line, tri: Tri, dot: Dot }
export type Move = (number, number) -> (number, number) -- from the drawing to the world

local Paint = {}

-- Points of the smooth closed curve through `pts`, `per` for each one given.
function Paint.rounded(pts: { number }, per: number): { number }
	local out: { number } = {}
	local n = #pts // 2
	for i = 1, n do
		local function at(k: number): (number, number)
			local j = (i + k - 1) % n + 1
			return pts[j * 2 - 1], pts[j * 2]
		end
		local x0, y0 = at(-1)
		local x1, y1 = at(0)
		local x2, y2 = at(1)
		local x3, y3 = at(2)
		for step = 0, per - 1 do
			local t = step / per
			local function mix(a: number, b: number, c: number, d: number): number
				return 0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t * t * t)
			end
			table.insert(out, mix(x0, x1, x2, x3))
			table.insert(out, mix(y0, y1, y2, y3))
		end
	end
	return out
end

-- Cut an outline (clockwise) into triangles: three point numbers each, best shaped first.
function Paint.triangles(pts: { number }): { { number } }
	local left: { number } = {}
	for i = 1, #pts // 2 do
		left[i] = i
	end
	local function area(a: number, b: number, c: number): number
		local ax, ay = pts[a * 2 - 1], pts[a * 2]
		return (pts[b * 2 - 1] - ax) * (pts[c * 2] - ay) - (pts[b * 2] - ay) * (pts[c * 2 - 1] - ax)
	end
	local out: { { number } } = {}
	while #left > 3 do
		local best, score = 1, -math.huge
		for i = 1, #left do
			local a, b, c = left[(i - 2) % #left + 1], left[i], left[i % #left + 1]
			local size = -area(a, b, c)
			if size <= 1e-6 then
				continue -- a dent, not a corner
			end
			local free = true
			for _, p in left do
				if p ~= a and p ~= b and p ~= c and area(a, b, p) <= 0 and area(b, c, p) <= 0 and area(c, a, p) <= 0 then
					free = false
					break
				end
			end
			if free then
				local function gap(p: number, q: number): number
					return (pts[p * 2 - 1] - pts[q * 2 - 1]) ^ 2 + (pts[p * 2] - pts[q * 2]) ^ 2
				end
				local shape = size / math.max(gap(a, b), gap(b, c), gap(c, a)) -- slivers last
				if shape > score then
					best, score = i, shape
				end
			end
		end
		table.insert(out, { left[(best - 2) % #left + 1], left[best], left[best % #left + 1] })
		table.remove(left, best)
	end
	table.insert(out, left)
	return out
end

-- A triangle as the two right-angled ones either side of its height, standing on its longest
-- side. For each: its middle and its length along that side; the first has its right angle at
-- the front end, the second at the back end. Then the angle they lie at and how tall they are.
function Paint.halves(ax: number, ay: number, bx: number, by: number, cx: number, cy: number): (number, number, number, number, number, number, number, number)
	-- Lay it on its longest side, from a to b...
	local ab, bc, ca = (bx - ax) ^ 2 + (by - ay) ^ 2, (cx - bx) ^ 2 + (cy - by) ^ 2, (ax - cx) ^ 2 + (ay - cy) ^ 2
	if bc >= ab and bc >= ca then
		ax, ay, bx, by, cx, cy = bx, by, cx, cy, ax, ay
	elseif ca >= ab then
		ax, ay, bx, by, cx, cy = cx, cy, ax, ay, bx, by
	end
	local long = math.max(math.sqrt((bx - ax) ^ 2 + (by - ay) ^ 2), 1e-3)
	local ux, uy = (bx - ax) / long, (by - ay) / long
	local tall = ux * (cy - ay) - uy * (cx - ax)
	if tall < 0 then -- ...with the third corner on top
		ax, ay, bx, by = bx, by, ax, ay
		ux, uy, tall = -ux, -uy, -tall
	end
	local foot = math.clamp(ux * (cx - ax) + uy * (cy - ay), 0, long)
	local one, two = foot / 2, (foot + long) / 2
	return ax + ux * one - uy * tall / 2, ay + uy * one + ux * tall / 2, foot, ax + ux * two - uy * tall / 2, ay + uy * two + ux * tall / 2, long - foot, math.atan2(uy, ux), tall
end

-- Fill the outline `pts`, already cut by Paint.triangles.
function Paint.fill(pen: Pen, pts: { number }, cuts: { { number } }, move: Move, z: number, alpha: number, tint: Tint)
	local wx: { number }, wy: { number } = {}, {}
	for i = 1, #pts // 2 do
		wx[i], wy[i] = move(pts[i * 2 - 1], pts[i * 2])
	end
	for _, c in cuts do
		local a, b, d = c[1], c[2], c[3]
		pen.tri(wx[a], wy[a], wx[b], wy[b], wx[d], wy[d], z, alpha, tint)
	end
end

-- A band along `pts` (x, y, half width, ...), pointed wherever the width is 0.
function Paint.ribbon(pen: Pen, pts: { number }, move: Move, z: number, alpha: number, tint: Tint)
	local count = #pts // 3
	local lx, ly, rx, ry = 0, 0, 0, 0
	for i = 1, count do
		local p, q = math.max(i - 1, 1), math.min(i + 1, count)
		local tx, ty = pts[q * 3 - 2] - pts[p * 3 - 2], pts[q * 3 - 1] - pts[p * 3 - 1]
		local size = math.max(math.sqrt(tx * tx + ty * ty), 1e-3)
		local x, y, h = pts[i * 3 - 2], pts[i * 3 - 1], pts[i * 3]
		local nx, ny = -ty / size * h, tx / size * h
		local ax, ay = move(x + nx, y + ny)
		local bx, by = move(x - nx, y - ny)
		if i > 1 then
			if pts[i * 3 - 3] > 0 then
				pen.tri(lx, ly, rx, ry, ax, ay, z, alpha, tint)
			end
			if h > 0 then
				pen.tri(rx, ry, ax, ay, bx, by, z, alpha, tint)
			end
		end
		lx, ly, rx, ry = ax, ay, bx, by
	end
end

-- A chain from a to b, hanging `sag` studs in the middle: links seen face on (open, or solid
-- without `detail`) and edge on by turns, each `link` studs long.
function Paint.chain(pen: Pen, ax: number, ay: number, bx: number, by: number, sag: number, link: number, z: number, alpha: number, detail: boolean)
	local count = math.clamp(math.round(math.sqrt((bx - ax) ^ 2 + (by - ay) ^ 2 + sag * sag) / link), 1, 40)
	local px, py = ax, ay
	for i = 1, count do
		local u = i / count
		local qx, qy = ax + (bx - ax) * u, ay + (by - ay) * u - 4 * sag * u * (1 - u)
		local dx, dy = qx - px, qy - py
		if i % 2 == 0 then
			pen.line(px - dx * 0.2, py - dy * 0.2, qx + dx * 0.2, qy + dy * 0.2, z + 0.03, link * 0.22, alpha, "iron")
		elseif detail then
			local size = math.max(math.sqrt(dx * dx + dy * dy), 1e-3)
			local nx, ny = -dy / size * link * 0.26, dx / size * link * 0.26
			for side = -1, 1, 2 do
				pen.line(px + nx * side, py + ny * side, qx + nx * side, qy + ny * side, z, link * 0.2, alpha, "iron")
			end
			for _, e in { 0.04, 0.96 } do
				local ex, ey = px + dx * e, py + dy * e
				pen.line(ex - nx * 1.3, ey - ny * 1.3, ex + nx * 1.3, ey + ny * 1.3, z, link * 0.2, alpha, "iron")
			end
		else
			pen.line(px, py, qx, qy, z, link * 0.6, alpha, "iron")
		end
		px, py = qx, qy
	end
end

return Paint
