--!strict
-- The outline of a ride as a few clean strokes: the outer edge of everything that is
-- outlined (body and accent shapes plus the wheels), not every shape's own edges.
-- Worked out once per ride: the shapes are filled into a fine grid, the edge is traced
-- with marching squares, and each traced loop is simplified to a handful of lines.

local Vehicles = require("./Vehicles")

local Outline = {}

export type Segment = { ax: number, ay: number, bx: number, by: number }

local CELL = 0.06 -- grid step, studs
local SIMPLIFY = 0.05 -- how far a simplified line may stray from the traced edge
local MIN_LOOP = 1.2 -- loops shorter than this (specks) are dropped

type Pt = { x: number, y: number }

local function segDist(px: number, py: number, ax: number, ay: number, bx: number, by: number): number
	local dx, dy = bx - ax, by - ay
	local len2 = dx * dx + dy * dy
	local t = if len2 > 0 then math.clamp(((px - ax) * dx + (py - ay) * dy) / len2, 0, 1) else 0
	local cx, cy = ax + dx * t - px, ay + dy * t - py
	return math.sqrt(cx * cx + cy * cy)
end

-- Is the point inside this shape?
local function inside(shape: Vehicles.Shape, px: number, py: number): boolean
	if shape.kind == "bar" then
		local t = shape.t or 0.2
		return segDist(px, py, shape.x, shape.y, shape.x2 or shape.x, shape.y2 or shape.y) <= t / 2
	elseif shape.kind == "box" then
		local rot = shape.rot or 0
		local dx, dy = px - shape.x, py - shape.y
		local c, s = math.cos(-rot), math.sin(-rot)
		local lx, ly = dx * c - dy * s, dx * s + dy * c
		return math.abs(lx) <= (shape.w or 1) / 2 and math.abs(ly) <= (shape.h or 1) / 2
	elseif shape.kind == "tri" then
		local w, h = math.abs(shape.w or 1), math.abs(shape.h or 1)
		local x0, y0 = shape.x - w / 2, shape.y - h / 2
		local u, v = (px - x0) / w, (py - y0) / h
		if u < 0 or u > 1 or v < 0 or v > 1 then
			return false
		end
		local corner = shape.corner or "bl"
		-- Distance (in box units) from the right-angle corner, measured along both legs.
		local cu = if corner == "bl" or corner == "tl" then u else 1 - u
		local cv = if corner == "bl" or corner == "br" then v else 1 - v
		return cu + cv <= 1
	else
		local r = (shape.w or 1) / 2
		local dx, dy = px - shape.x, py - shape.y
		return dx * dx + dy * dy <= r * r
	end
end

-- Ramer-Douglas-Peucker on an open polyline.
local function simplify(points: { Pt }, first: number, last: number, out: { Pt })
	local a, b = points[first], points[last]
	local worst, at = 0, -1
	for i = first + 1, last - 1 do
		local p = points[i]
		local d = segDist(p.x, p.y, a.x, a.y, b.x, b.y)
		if d > worst then
			worst, at = d, i
		end
	end
	if worst > SIMPLIFY and at > 0 then
		simplify(points, first, at, out)
		simplify(points, at, last, out)
	else
		table.insert(out, b)
	end
end

function Outline.of(vehicle: Vehicles.Vehicle, wheelRadius: number): { Segment }
	local shapes: { Vehicles.Shape } = {}
	for _, shape in vehicle.shapes do
		local outlined = if shape.outline ~= nil then shape.outline else (shape.c == "body" or shape.c == "accent")
		if outlined then
			table.insert(shapes, shape)
		end
	end
	for _, w in vehicle.wheels do
		table.insert(shapes, { kind = "disc", x = w.x, y = w.r - wheelRadius, w = 2 * w.r, c = "body" } :: Vehicles.Shape)
	end

	-- Bounds.
	local minX, minY, maxX, maxY = math.huge, math.huge, -math.huge, -math.huge
	local function grow(x: number, y: number, pad: number)
		minX, minY = math.min(minX, x - pad), math.min(minY, y - pad)
		maxX, maxY = math.max(maxX, x + pad), math.max(maxY, y + pad)
	end
	for _, s in shapes do
		if s.kind == "bar" then
			grow(s.x, s.y, s.t or 0.2)
			grow(s.x2 or s.x, s.y2 or s.y, s.t or 0.2)
		else
			local ext = if s.kind == "disc" then (s.w or 1) / 2 else math.max(math.abs(s.w or 1), math.abs(s.h or 1))
			grow(s.x, s.y, ext)
		end
	end
	minX -= CELL * 2
	minY -= CELL * 2
	local nx = math.ceil((maxX + CELL * 2 - minX) / CELL)
	local ny = math.ceil((maxY + CELL * 2 - minY) / CELL)

	-- Fill the grid (sample points at the grid vertices).
	local filled: { boolean } = table.create((nx + 1) * (ny + 1), false)
	local function idx(i: number, j: number): number
		return j * (nx + 1) + i + 1
	end
	for j = 0, ny do
		local py = minY + j * CELL
		for i = 0, nx do
			local px = minX + i * CELL
			for _, s in shapes do
				if inside(s, px, py) then
					filled[idx(i, j)] = true
					break
				end
			end
		end
	end
	local function at(i: number, j: number): boolean
		if i < 0 or j < 0 or i > nx or j > ny then
			return false
		end
		return filled[idx(i, j)]
	end

	-- Marching squares. Crossing points sit at edge midpoints, keyed by edge:
	-- horizontal edge (i, j)->(i+1, j) is 2 * id, vertical (i, j)->(i, j+1) is 2 * id + 1.
	local links: { [number]: { number } } = {}
	local pos: { [number]: Pt } = {}
	local function hEdge(i: number, j: number): number
		local k = 2 * idx(i, j)
		pos[k] = pos[k] or { x = minX + (i + 0.5) * CELL, y = minY + j * CELL }
		return k
	end
	local function vEdge(i: number, j: number): number
		local k = 2 * idx(i, j) + 1
		pos[k] = pos[k] or { x = minX + i * CELL, y = minY + (j + 0.5) * CELL }
		return k
	end
	local function link(a: number, b: number)
		local la = links[a] or {}
		links[a] = la
		table.insert(la, b)
		local lb = links[b] or {}
		links[b] = lb
		table.insert(lb, a)
	end
	for j = 0, ny - 1 do
		for i = 0, nx - 1 do
			local bl, br, tr, tl = at(i, j), at(i + 1, j), at(i + 1, j + 1), at(i, j + 1)
			local code = (if bl then 1 else 0) + (if br then 2 else 0) + (if tr then 4 else 0) + (if tl then 8 else 0)
			if code ~= 0 and code ~= 15 then
				local bottom, right, top, left = hEdge(i, j), vEdge(i + 1, j), hEdge(i, j + 1), vEdge(i, j)
				-- Each case links the edges where the fill changes.
				if code == 1 or code == 14 then
					link(left, bottom)
				elseif code == 2 or code == 13 then
					link(bottom, right)
				elseif code == 3 or code == 12 then
					link(left, right)
				elseif code == 4 or code == 11 then
					link(right, top)
				elseif code == 6 or code == 9 then
					link(bottom, top)
				elseif code == 7 or code == 8 then
					link(left, top)
				elseif code == 5 then
					link(left, top)
					link(bottom, right)
				elseif code == 10 then
					link(left, bottom)
					link(right, top)
				end
			end
		end
	end

	-- Walk each loop, simplify it, and turn it into segments.
	local segments: { Segment } = {}
	local visited: { [number]: boolean } = {}
	local keys: { number } = {}
	for k in links do
		table.insert(keys, k)
	end
	table.sort(keys) -- same outline every time
	for _, start in keys do
		if not visited[start] then
			local loop: { Pt } = {}
			local prev: number? = nil
			local cur: number? = start
			while cur and not visited[cur] do
				visited[cur] = true
				table.insert(loop, pos[cur])
				local nextKey: number? = nil
				for _, n in links[cur] do
					if n ~= prev and not visited[n] then
						nextKey = n
						break
					end
				end
				prev, cur = cur, nextKey
			end
			local length = 0
			for i = 2, #loop do
				length += math.sqrt((loop[i].x - loop[i - 1].x) ^ 2 + (loop[i].y - loop[i - 1].y) ^ 2)
			end
			if length >= MIN_LOOP and #loop >= 3 then
				table.insert(loop, loop[1]) -- close it
				local out: { Pt } = { loop[1] }
				simplify(loop, 1, #loop, out)
				for i = 2, #out do
					local a, b = out[i - 1], out[i]
					table.insert(segments, { ax = a.x, ay = a.y, bx = b.x, by = b.y })
				end
			end
		end
	end
	return segments
end

return Outline
