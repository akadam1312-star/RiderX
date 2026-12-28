--!strict
-- Smooth shapes for shared/RideMesh: rounded lofts, sweeps, lathes and balls, with their
-- lighting painted straight into the vertices.
--
-- Rides glow by themselves (Neon), so the engine never lights them. The paint's sheen, the
-- shadow under the sills and the shine on a visor are worked out here instead, once, for a
-- camera that looks at the ride from the side. Pure maths, so it can be tested headless.

export type Rgb = { number } -- 0..1
-- How a surface takes the light.
export type Finish = "paint" | "metal" | "matte" | "cloth" | "gloss" | "lamp"

export type Mesh = {
	pos: { number }, -- x, y, z, x, y, z, ...
	col: { number }, -- r, g, b, ...
	tri: { number }, -- vertex numbers from 1, anticlockwise from outside
}

-- Moves a point of a finished shape (a car's body is narrower at the roof and the nose).
export type Bend = (x: number, y: number, z: number) -> (number, number, number)

-- One slice across a loft: how far along it is, its lower and upper edge and half its depth.
export type Slice = { s: number, low: number, high: number, w: number }
-- Where a loft lies: its origin, its direction in the side view, and its middle in depth.
export type Frame = { x: number, y: number, a: number, z: number }
-- An opening in both sides of a loft, between two lines {x, y, x, y, ...}.
export type Opening = { top: { number }, bottom: { number } }

type Ring = { number } -- points x, y, z, ... all the way round
type Look = {
	c: Rgb,
	finish: Finish,
	bend: Bend?,
	-- Repaints parts of it, by place or by how far along it (`along`, 0..1) and round it
	-- (`round`, 0..1) they are.
	tint: ((x: number, y: number, z: number, along: number, round: number) -> (Rgb?, Finish?))?,
	soft: boolean?, -- tints run into each other instead of meeting in a clean edge
	even: boolean?, -- lit the same all the way round: for things that spin
	inside: boolean?, -- seen from within (a car's cabin)
	-- Runs the paint from one colour into another, by where it is on the ride.
	wash: ((x: number, y: number, z: number, c: Rgb) -> Rgb)?,
	shadow: ((x: number, y: number, z: number) -> number)?, -- 0..1, what is left of the light there
	bounce: Rgb?, -- light thrown up from below the ride, onto whatever faces down
}
export type LookOf = Look

local MeshKit = {}

local TAU = 2 * math.pi
local STEP = 0.17 -- longest edge along a bent loft, studs
local ROW = 0.1 -- and up its sides, where the creases are
local UNDER = 7 -- rows of a car's side under its windows
local CLOSE = 0.028 -- slices nearer than this are one

function MeshKit.new(): Mesh
	return { pos = {}, col = {}, tri = {} }
end

local function smooth(a: number, b: number, v: number): number
	local t = math.clamp((v - a) / (b - a), 0, 1)
	return t * t * (3 - 2 * t)
end
MeshKit.smooth = smooth

-- Height of the line {x, y, x, y, ...} at x.
local function lineAt(points: { number }, x: number): number
	if x <= points[1] then
		return points[2]
	end
	for i = 3, #points, 2 do
		if x <= points[i] then
			local x0, y0 = points[i - 2], points[i - 1]
			return y0 + (points[i + 1] - y0) * (x - x0) / math.max(1e-6, points[i] - x0)
		end
	end
	return points[#points]
end
MeshKit.lineAt = lineAt

-- The same line with its corners rounded off.
local ROUND_SHARE, ROUND_MOST, ROUND_PIECES = 0.42, 0.3, 4
function MeshKit.rounded(points: { number }): { number }
	local out = { points[1], points[2] }
	for i = 3, #points - 3, 2 do
		local x, y = points[i], points[i + 1]
		local ax, ay = points[i - 2] - x, points[i - 1] - y
		local bx, by = points[i + 2] - x, points[i + 3] - y
		local la, lb = math.sqrt(ax * ax + ay * ay), math.sqrt(bx * bx + by * by)
		local cut = math.min(ROUND_SHARE * math.min(la, lb), ROUND_MOST)
		if la < 1e-6 or lb < 1e-6 then
			continue
		end
		local px, py = x + ax / la * cut, y + ay / la * cut
		local qx, qy = x + bx / lb * cut, y + by / lb * cut
		for k = 0, ROUND_PIECES do
			local t = k / ROUND_PIECES
			local u = 1 - t
			table.insert(out, u * u * px + 2 * u * t * x + t * t * qx)
			table.insert(out, u * u * py + 2 * u * t * y + t * t * qy)
		end
	end
	table.insert(out, points[#points - 1])
	table.insert(out, points[#points])
	return out
end

-- Light --------------------------------------------------------------------------------

local TOP = 0.9 -- only lamps get brighter: the screen's bloom starts here, and paint shouldn't flare
local KEY = { 0.33, 0.78, 0.53 } -- the main light: above, a little ahead, from the camera's side

-- The colour of a surface facing (nx, ny, nz) at height y. Both sides of the ride are lit
-- alike, so it looks as good when it turns round in the shop.
local function shade(c: Rgb, finish: Finish, nx: number, ny: number, nz: number, y: number, even: boolean?): (number, number, number)
	nz = math.abs(nz)
	if finish == "lamp" then
		-- A lens: full in the middle, a shade deeper at its edge.
		local k = 0.72 + 0.28 * math.clamp(math.max(nz, math.abs(nx)) * 1.25 - 0.25, 0, 1)
		return c[1] * k, c[2] * k, c[3] * k
	end
	if even then
		-- Spinning things: no up or down, only faces and edges.
		local k = 0.5 + 0.5 * nz * nz
		local glint = if finish == "metal" then 0.16 * smooth(0.55, 0.8, nz) * (1 - smooth(0.85, 0.99, nz)) else 0
		return math.min(TOP, c[1] * k + glint), math.min(TOP, c[2] * k + glint), math.min(TOP, c[3] * k + glint)
	end
	local facing = nx * KEY[1] + ny * KEY[2] + nz * KEY[3]
	local lit = math.clamp((facing + 0.45) / 1.45, 0, 1)
	local sky = ny * 0.5 + 0.5
	local under = 1 - 0.38 * smooth(0.15, -0.6, y) -- the road keeps light from the sills
	-- What the surface mirrors: up = where the reflection of the view goes.
	local up = 2 * nz * ny
	local rim = (1 - nz) ^ 3
	local k, shine = 0, 0
	if finish == "paint" then
		-- Clear coat: the lower half of a panel mirrors the dark road, the upper half the glow
		-- over the horizon, with a crisp line between them, and a strip light runs along
		-- whatever leans back.
		local horizon = smooth(-0.1, 0.09, up)
		k = 0.3 + 0.62 * lit * lit + 0.13 * sky + 0.27 * horizon
		shine = 0.5 * smooth(0.5, 0.64, up) * (1 - smooth(0.8, 0.97, up))
			+ 0.13 * horizon * (1 - smooth(0.09, 0.42, up))
			+ 0.11 * rim * sky
	elseif finish == "metal" then
		k = 0.34 + 0.55 * lit + 0.32 * smooth(-0.15, 0.2, up)
		shine = 0.5 * smooth(0.45, 0.7, up) * (1 - smooth(0.85, 1, up)) + 0.1 * rim
	elseif finish == "gloss" then
		k = 0.5 + 0.6 * lit
		shine = 0.5 * smooth(0.48, 0.6, up) * (1 - smooth(0.8, 0.95, up)) + 0.14 * smooth(-0.05, 0.35, up) + 0.16 * rim
	elseif finish == "cloth" then
		k = 0.28 + 0.8 * lit + 0.12 * sky
		shine = 0.05 * rim * sky
	else
		k = 0.5 + 0.55 * lit
		shine = 0.05 * smooth(0.4, 0.9, up)
	end
	k *= under
	shine *= under
	return math.min(TOP, c[1] * k + shine), math.min(TOP, c[2] * k + shine), math.min(TOP, c[3] * k + shine)
end
MeshKit.shade = shade

local NONE: Rgb = { 0, 0, 0 }

-- Turns rings of points into a closed skin, one ring joined to the next. `skip` leaves out
-- faces (ring i to i + 1, point k to k + 1).
local function skin(mesh: Mesh, rings: { Ring }, look: Look, open: boolean?, skip: ((number, number) -> boolean)?)
	local first = #mesh.pos // 3
	local count = #rings[1] // 3
	local pos: { number } = {}
	local bend = look.bend
	-- Where a point was before bending: tints are given in the drawing's own measures.
	local flat: { number } = {}
	local function push(x: number, y: number, z: number)
		table.insert(flat, x)
		table.insert(flat, y)
		table.insert(flat, z)
		if bend then
			x, y, z = bend(x, y, z)
		end
		table.insert(pos, x)
		table.insert(pos, y)
		table.insert(pos, z)
	end
	for _, ring in rings do
		for k = 1, #ring, 3 do
			push(ring[k], ring[k + 1], ring[k + 2])
		end
	end
	local tris: { number } = {}
	local spots: { { number } } = {} -- the middle of each face (two triangles share one), for tints
	local function middle(a: number, b: number, i: number, k: number): { number }
		local p, q = a * 3 - 2, b * 3 - 2
		return { (flat[p] + flat[q]) / 2, (flat[p + 1] + flat[q + 1]) / 2, (flat[p + 2] + flat[q + 2]) / 2, (i - 0.5) / (#rings - 1), (k - 0.5) / count }
	end
	local spot: { number } = {}
	local function face(a: number, b: number, c: number)
		table.insert(spots, spot)
		table.insert(tris, a)
		table.insert(tris, b)
		table.insert(tris, c)
	end
	for i = 1, #rings - 1 do
		for k = 1, count do
			if skip and skip(i, k) then
				continue
			end
			local n = k % count + 1
			local a, b = (i - 1) * count + k, (i - 1) * count + n
			local c, d = a + count, b + count
			spot = middle(a, d, i, k)
			face(a, b, d)
			face(a, d, c)
		end
	end
	if not open then
		for _, e in { 1, #rings } do
			local x, y, z = 0, 0, 0
			local ring = rings[e]
			for k = 1, #ring, 3 do
				x += ring[k]
				y += ring[k + 1]
				z += ring[k + 2]
			end
			push(x / count, y / count, z / count)
			local mid = #pos // 3
			for k = 1, count do
				local a, b = (e - 1) * count + k, (e - 1) * count + k % count + 1
				spot = middle(a, b, if e == 1 then 1 else #rings - 1, k)
				if e == 1 then
					face(mid, b, a)
				else
					face(mid, a, b)
				end
			end
		end
	end

	-- Face normals, and which way the skin is wound (from the volume it encloses).
	local mx, my, mz = 0, 0, 0
	local total = #pos // 3
	for i = 1, #pos, 3 do
		mx += pos[i] / total
		my += pos[i + 1] / total
		mz += pos[i + 2] / total
	end
	local nrm = table.create(#pos, 0) :: { number }
	local volume = 0
	local faces: { number } = {}
	local faceSpots: { { number } } = {}
	for i = 1, #tris, 3 do
		local a, b, c = tris[i] * 3 - 2, tris[i + 1] * 3 - 2, tris[i + 2] * 3 - 2
		local ax, ay, az = pos[a], pos[a + 1], pos[a + 2]
		local ux, uy, uz = pos[b] - ax, pos[b + 1] - ay, pos[b + 2] - az
		local vx, vy, vz = pos[c] - ax, pos[c + 1] - ay, pos[c + 2] - az
		local x, y, z = uy * vz - uz * vy, uz * vx - ux * vz, ux * vy - uy * vx
		if x * x + y * y + z * z < 1e-14 then
			continue -- a sliver at a pointed end
		end
		volume += x * (ax - mx) + y * (ay - my) + z * (az - mz)
		for _, v in { a, b, c } do
			nrm[v] += x
			nrm[v + 1] += y
			nrm[v + 2] += z
		end
		table.insert(faceSpots, spots[(i + 2) // 3])
		table.insert(faces, tris[i])
		table.insert(faces, tris[i + 1])
		table.insert(faces, tris[i + 2])
	end
	local flip = (volume < 0) ~= (look.inside == true)
	local sign = if flip then -1 else 1
	for i = 1, #pos, 3 do
		local x, y, z = nrm[i] * sign, nrm[i + 1] * sign, nrm[i + 2] * sign
		local m = math.sqrt(x * x + y * y + z * z)
		if m < 1e-9 then
			x, y, z, m = 0, 0, 1, 1
		end
		nrm[i], nrm[i + 1], nrm[i + 2] = x / m, y / m, z / m
	end
	if bend then
		-- Bodywork: slopes along and across the skin instead of its triangles, whose uneven
		-- sizes would show as ripples in the reflections.
		for i = 2, #rings - 1 do
			for k = 1, count do
				local here = (i - 1) * count
				local a, b = (here - count + k) * 3 - 2, (here + count + k) * 3 - 2
				local c, d = (here + (k - 2) % count + 1) * 3 - 2, (here + k % count + 1) * 3 - 2
				local ux, uy, uz = pos[b] - pos[a], pos[b + 1] - pos[a + 1], pos[b + 2] - pos[a + 2]
				local vx, vy, vz = pos[d] - pos[c], pos[d + 1] - pos[c + 1], pos[d + 2] - pos[c + 2]
				local x, y, z = uy * vz - uz * vy, uz * vx - ux * vz, ux * vy - uy * vx
				local m = math.sqrt(x * x + y * y + z * z)
				local v = (here + k) * 3 - 2
				local with = (x * nrm[v] + y * nrm[v + 1] + z * nrm[v + 2]) / math.max(1e-9, m)
				if m > 1e-6 and math.abs(with) > 0.75 then
					m *= math.sign(with)
					nrm[v], nrm[v + 1], nrm[v + 2] = x / m, y / m, z / m
				end
			end
		end
	end
	local made = 0
	local function vertex(v: number, c: Rgb, finish: Finish): number
		local i = v * 3 - 2
		local wash = look.wash
		if wash then
			c = wash(pos[i], pos[i + 1], pos[i + 2], c)
		end
		local r, g, b = shade(c, finish, nrm[i], nrm[i + 1], nrm[i + 2], pos[i + 1], look.even)
		if finish ~= "lamp" then
			local dim = if look.shadow then look.shadow(pos[i], pos[i + 1], pos[i + 2]) else 1
			local glow = look.bounce or NONE
			local k = 0.34 * smooth(0.12, -0.75, nrm[i + 1])
			r = math.min(TOP, r * dim + glow[1] * k)
			g = math.min(TOP, g * dim + glow[2] * k)
			b = math.min(TOP, b * dim + glow[3] * k)
		end
		table.insert(mesh.pos, pos[i])
		table.insert(mesh.pos, pos[i + 1])
		table.insert(mesh.pos, pos[i + 2])
		table.insert(mesh.col, r)
		table.insert(mesh.col, g)
		table.insert(mesh.col, b)
		made += 1
		return first + made
	end
	-- Corners are shared by faces of the same colour. Where the paint changes, each colour
	-- gets corners of its own, so it changes along a clean edge.
	local tint = look.tint
	local plain: { [number]: number } = {}
	local painted: { [string]: { [number]: number } } = {}
	for i = 1, #faces, 3 do
		local a, b, c = faces[i], faces[i + 1], faces[i + 2]
		if flip then
			b, c = c, b
		end
		local paint, finish = look.c, look.finish
		local corners = plain
		if tint and not look.soft then
			local at = faceSpots[(i + 2) // 3]
			local other, otherFinish = tint(at[1], at[2], at[3], at[4], at[5])
			if other or otherFinish then
				paint, finish = other or paint, otherFinish or finish
				local key = `{paint[1]} {paint[2]} {paint[3]} {finish}`
				corners = painted[key]
				if not corners then
					corners = {}
					painted[key] = corners
				end
			end
		end
		for _, v in { a, b, c } do
			local at = corners[v]
			if not at then
				if tint and look.soft then
					local k = v * 3 - 2
					local other, otherFinish = tint(flat[k], flat[k + 1], flat[k + 2], 0, 0)
					at = vertex(v, other or paint, otherFinish or finish)
				else
					at = vertex(v, paint, finish)
				end
				corners[v] = at
			end
			table.insert(mesh.tri, at)
		end
	end
end
MeshKit.skin = skin

-- Lofts --------------------------------------------------------------------------------

local END_ROUND = 0.045 -- how far a blunt end bulges out

-- A solid with a side outline (the slices) and rounded long edges. `radius` rounds them;
-- as much as half the depth makes a tube.
function MeshKit.loft(mesh: Mesh, slices: { Slice }, frame: Frame, radius: number, look: Look, opening: Opening?)
	local ca, sa = math.cos(frame.a), math.sin(frame.a)
	local ARC = if radius > 0.2 then 6 elseif radius > 0.09 then 3 elseif radius > 0.03 then 2 else 1 -- pieces in a rounded edge
	-- Slices no further apart than STEP, so bent bodies stay smooth.
	local list: { Slice } = {}
	for i, sl in slices do
		local before = slices[i - 1]
		if before then
			local pieces = if look.bend then math.min(80, math.ceil((sl.s - before.s) / STEP)) else 1
			for k = 1, pieces - 1 do
				local t = k / pieces
				table.insert(list, {
					s = before.s + (sl.s - before.s) * t,
					low = before.low + (sl.low - before.low) * t,
					high = before.high + (sl.high - before.high) * t,
					w = before.w + (sl.w - before.w) * t,
				})
			end
		end
		table.insert(list, sl)
	end
	local tall, wide = 0, 0
	for _, sl in list do
		tall = math.max(tall, sl.high - sl.low)
		wide = math.max(wide, sl.w)
	end
	local rows = if look.bend then math.clamp(math.ceil(tall / ROW), 1, 16) else 1
	local cut = opening
	local crown = if look.bend and wide > 0.5 then 5 else 0 -- points across the top, so a bonnet can bulge
	local x0, x1 = math.huge, -math.huge
	if cut then
		rows = UNDER + 6 -- some under the opening, three across it, three over it
		x0, x1 = cut.bottom[1], cut.bottom[#cut.bottom - 1]
	end

	local rings: { Ring } = {}
	local function ring(sl: Slice, s: number, inset: number)
		local low, high = sl.low + inset, sl.high - inset
		if high < low then
			low = (low + high) / 2
			high = low
		end
		local w = math.max(0.001, sl.w - inset)
		local r = math.min(radius, (high - low) / 2, w)
		local out: Ring = {}
		local function put(y: number, z: number)
			table.insert(out, frame.x + s * ca - y * sa)
			table.insert(out, frame.y + s * sa + y * ca)
			table.insert(out, frame.z + z)
		end
		local function side(sign: number)
			local from, to = low + r, high - r
			local sill, head = 0, 0
			if cut then
				local at = math.clamp(s, x0, x1)
				sill = math.clamp(lineAt(cut.bottom, at), from, math.max(from, to))
				head = math.clamp(lineAt(cut.top, at), sill, math.max(sill, to))
			end
			local ys: { number } = {}
			for k = 0, rows do
				if not cut then
					table.insert(ys, from + (to - from) * k / rows)
				elseif k <= UNDER then
					table.insert(ys, from + (sill - from) * k / UNDER)
				elseif k <= UNDER + 3 then
					table.insert(ys, sill + (head - sill) * (k - UNDER) / 3)
				else
					table.insert(ys, head + (to - head) * (k - UNDER - 3) / 3)
				end
			end
			local pts: { { number } } = {}
			for k = 0, ARC - 1 do
				local a = k / ARC * math.pi / 2
				table.insert(pts, { from - r * math.cos(a), w - r + r * math.sin(a) })
			end
			for _, y in ys do
				table.insert(pts, { y, w })
			end
			for k = 1, ARC do
				local a = k / ARC * math.pi / 2
				table.insert(pts, { to + r * math.sin(a), w - r + r * math.cos(a) })
			end
			for k = 1, #pts do
				local p = pts[if sign > 0 then k else #pts + 1 - k]
				put(p[1], p[2] * sign)
			end
		end
		side(1)
		for k = 1, crown do
			put(high, (w - r) * (1 - 2 * k / (crown + 1)))
		end
		side(-1)
		table.insert(rings, out)
	end
	local a, b = list[1], list[#list]
	local before = 0
	if a.high - a.low > 0.03 then
		local r = math.min(END_ROUND, (a.high - a.low) / 2, a.w)
		ring(a, a.s - r * 0.8, r)
		ring(a, a.s - r * 0.5, r * 0.45)
		before = 2
	end
	for _, sl in list do
		ring(sl, sl.s, 0)
	end
	if b.high - b.low > 0.03 then
		local r = math.min(END_ROUND, (b.high - b.low) / 2, b.w)
		ring(b, b.s + r * 0.5, r * 0.45)
		ring(b, b.s + r * 0.8, r)
	end
	local half = 2 * ARC + rows + 1 -- points up one side
	local skip = nil
	if cut then
		skip = function(i: number, k: number): boolean
			local p, q = list[i - before], list[i - before + 1]
			if not p or not q or p.s < x0 - 1e-4 or q.s > x1 + 1e-4 then
				return false
			end
			-- The three rows of the opening, counted from below on the near side and from above on
			-- the far side.
			local first = ARC + UNDER + 1
			if k <= half then
				return k >= first and k <= first + 2
			end
			local up = 2 * half + crown - k
			return k > half + crown and up >= first and up <= first + 2
		end
	end
	skin(mesh, rings, look, false, skip)
end

-- Slices for a side profile between two lines, each {x, y, x, y, ...}.
function MeshKit.profile(top: { number }, bottom: { number }, w: number, extra: { number }?): { Slice }
	local xs: { number } = {}
	for _, l in { top, bottom } do
		for i = 1, #l, 2 do
			table.insert(xs, l[i])
		end
	end
	local from, to = math.min(top[1], bottom[1]), math.max(top[#top - 1], bottom[#bottom - 1])
	for _, x in extra or {} do
		if x > from and x < to then
			table.insert(xs, x)
		end
	end
	table.sort(xs)
	local keep: { [number]: boolean } = {}
	for _, x in extra or {} do
		keep[x] = true
	end
	local out: { Slice } = {}
	for _, x in xs do
		local last = out[#out]
		local sl = { s = x, low = lineAt(bottom, x), high = lineAt(top, x), w = w }
		if sl.high < sl.low then
			sl.high = sl.low
		end
		if last and x - last.s < CLOSE and not (keep[x] and x - last.s > 0.002) then
			if (keep[x] or x >= to) and not keep[last.s] and #out > 1 then
				out[#out] = sl
			end
			continue
		end
		table.insert(out, sl)
	end
	return out
end

-- A straight bar from (ax, ay) to (bx, by), `t` thick and `d` deep, with round ends unless
-- `flat`. Deep bars get a small bevel; ones as deep as they are thick come out as tubes.
function MeshKit.bar(mesh: Mesh, ax: number, ay: number, bx: number, by: number, t: number, z: number, d: number, flat: boolean?, look: Look)
	local len = math.sqrt((bx - ax) ^ 2 + (by - ay) ^ 2)
	local h, w = t / 2, d / 2
	local tube = d < t * 1.7 and t < d * 1.7
	local slices: { Slice } = {}
	local caps = if t > 0.12 then 3 else 2 -- pieces in a round end
	local function slice(s: number, share: number)
		table.insert(slices, { s = s, low = -h * share, high = h * share, w = if tube then w * share else w })
	end
	if flat then
		slice(0, 1)
		slice(math.max(len, 0.01), 1)
	else
		for k = 0, caps - 1 do
			local a = k / caps * math.pi / 2
			slice(-h * math.cos(a), math.max(0.04, math.sin(a)))
		end
		slice(0, 1)
		if len > 0.001 then
			slice(len, 1)
		end
		for k = caps - 1, 0, -1 do
			local a = k / caps * math.pi / 2
			slice(len + h * math.cos(a), math.max(0.04, math.sin(a)))
		end
	end
	local radius = if tube then math.min(h, w) else math.min(0.035, h * 0.6, w * 0.8)
	MeshKit.loft(mesh, slices, { x = ax, y = ay, a = math.atan2(by - ay, bx - ax), z = z }, radius, look)
end

function MeshKit.box(mesh: Mesh, x: number, y: number, w: number, h: number, rot: number, z: number, d: number, look: Look)
	local slices = {
		{ s = -w / 2 + 0.03, low = -h / 2, high = h / 2, w = d / 2 },
		{ s = w / 2 - 0.03, low = -h / 2, high = h / 2, w = d / 2 },
	}
	if w < 0.09 then
		slices[1].s, slices[2].s = -w / 4, w / 4
	end
	MeshKit.loft(mesh, slices, { x = x, y = y, a = rot, z = z }, math.min(0.045, w * 0.3, h * 0.3), look)
end

-- A round plate facing the camera.
function MeshKit.disc(mesh: Mesh, x: number, y: number, dia: number, z: number, d: number, look: Look)
	local r = dia / 2
	local slices: { Slice } = {}
	local pieces = math.clamp(math.ceil(r * 24), 6, 22)
	for k = 0, pieces do
		local a = k / pieces * math.pi
		local h = math.max(0.004, r * math.sin(a))
		table.insert(slices, { s = -r * math.cos(a), low = -h, high = h, w = d / 2 })
	end
	MeshKit.loft(mesh, slices, { x = x, y = y, a = 0, z = z }, math.min(0.03, r * 0.25), look)
end

-- A strip laid along a line, from `from` to `to` (shares of its length), standing `lift` off
-- it: windscreens, grilles, bonnet stripes.
function MeshKit.ribbon(mesh: Mesh, line: { number }, from: number, to: number, z: number, d: number, lift: number, look: Look, across: number?)
	local total = 0
	for i = 3, #line, 2 do
		total += math.sqrt((line[i] - line[i - 2]) ^ 2 + (line[i + 1] - line[i - 1]) ^ 2)
	end
	local function at(s: number): (number, number, number, number)
		local left = s
		for i = 3, #line, 2 do
			local dx, dy = line[i] - line[i - 2], line[i + 1] - line[i - 1]
			local len = math.sqrt(dx * dx + dy * dy)
			if (left <= len or i == #line - 1) and len > 1e-6 then
				local t = left / len
				return line[i - 2] + dx * t, line[i - 1] + dy * t, dx / len, dy / len
			end
			left -= len
		end
		return line[1], line[2], 1, 0
	end
	local a, b = from * total, to * total
	local pieces = math.max(2, math.ceil((b - a) / 0.08))
	local soft = math.min(0.025, d * 0.2, (b - a) * 0.25)
	local rings: { Ring } = {}
	for k = -1, pieces + 1 do
		local s = a + soft + (b - a - 2 * soft) * math.clamp(k / pieces, 0, 1)
		local edge = k < 0 or k > pieces
		if edge then
			s = if k < 0 then a else b
		end
		local x, y, tx, ty = at(s)
		local ring: Ring = {}
		local high = if edge then lift * 0.4 else lift
		local function put(u: number, off: number)
			table.insert(ring, x - ty * off)
			table.insert(ring, y + tx * off)
			table.insert(ring, z + u * d)
		end
		put(-0.5, -0.06)
		put(-0.5, high * 0.5)
		local cuts = across or if look.bend and d > 0.35 then 6 else 1
		for j = 0, cuts do
			put((j / cuts - 0.5) * (1 - 2 * soft / d), high)
		end
		put(0.5, high * 0.5)
		put(0.5, -0.06)
		table.insert(rings, ring)
	end
	skin(mesh, rings, look)
end

-- Round things ------------------------------------------------------------------------

-- A tube through `points` (x, y, z, up-and-down radius, sideways radius), round in between:
-- arms, legs, bodies.
export type Joint = { x: number, y: number, z: number, r: number, side: number }
function MeshKit.limb(mesh: Mesh, points: { Joint }, look: Look, pieces: number?)
	local rings: { Ring } = {}
	local round = pieces or 12
	-- A smooth curve through the joints.
	local path: { Joint } = {}
	local function get(i: number): Joint
		return points[math.clamp(i, 1, #points)]
	end
	for i = 1, #points - 1 do
		local a, b, c, d = get(i - 1), get(i), get(i + 1), get(i + 2)
		local cuts = 4
		for k = 0, if i == #points - 1 then cuts else cuts - 1 do
			local t = k / cuts
			local function mix(p: number, q: number, r: number, s: number): number
				return 0.5 * (2 * q + (r - p) * t + (2 * p - 5 * q + 4 * r - s) * t * t + (3 * q - p - 3 * r + s) * t * t * t)
			end
			table.insert(path, {
				x = mix(a.x, b.x, c.x, d.x),
				y = mix(a.y, b.y, c.y, d.y),
				z = mix(a.z, b.z, c.z, d.z),
				r = math.max(0.01, mix(a.r, b.r, c.r, d.r)),
				side = math.max(0.01, mix(a.side, b.side, c.side, d.side)),
			})
		end
	end
	for i, p in path do
		local a, b = path[math.max(1, i - 1)], path[math.min(#path, i + 1)]
		local dx, dy = b.x - a.x, b.y - a.y
		local m = math.max(1e-6, math.sqrt(dx * dx + dy * dy))
		dx, dy = dx / m, dy / m
		local function ring(back: number, share: number)
			local out: Ring = {}
			for k = 0, round - 1 do
				local u = k / round * TAU
				local across, deep = math.cos(u) * p.r * share, math.sin(u) * p.side * share
				table.insert(out, p.x + dx * back - dy * across)
				table.insert(out, p.y + dy * back + dx * across)
				table.insert(out, p.z + deep)
			end
			table.insert(rings, out)
		end
		if i == 1 then
			ring(-p.r * 0.75, 0.35)
			ring(-p.r * 0.45, 0.78)
		end
		ring(0, 1)
		if i == #path then
			ring(p.r * 0.45, 0.78)
			ring(p.r * 0.75, 0.35)
		end
	end
	skin(mesh, rings, look)
end

-- A ball, squashed to three radii and shaped further by `form` (given the direction out).
function MeshKit.ball(
	mesh: Mesh,
	x: number,
	y: number,
	z: number,
	rx: number,
	ry: number,
	rz: number,
	look: Look,
	detail: number?,
	form: ((x: number, y: number, z: number) -> (number, number, number))?
)
	local around = detail or 18
	local rows = around // 2
	local rings: { Ring } = {}
	for i = 0, rows do
		local a = math.clamp(i / rows, 0.004, 0.996) * math.pi
		local ring: Ring = {}
		for k = 0, around - 1 do
			local u = k / around * TAU
			-- Poles point across the ride, where they show least.
			local dx, dy, dz = math.sin(a) * math.cos(u), math.sin(a) * math.sin(u), math.cos(a)
			if form then
				dx, dy, dz = form(dx, dy, dz)
			end
			table.insert(ring, x + dx * rx)
			table.insert(ring, y + dy * ry)
			table.insert(ring, z + dz * rz)
		end
		table.insert(rings, ring)
	end
	skin(mesh, rings, look)
end

-- A ring round an axle: the outline {distance from the axle, z, ...} turned about it.
function MeshKit.lathe(mesh: Mesh, x: number, y: number, z: number, outline: { number }, pieces: number, look: Look)
	local rings: { Ring } = {}
	for i = 0, pieces do
		local a = i / pieces * TAU
		local ring: Ring = {}
		for k = 1, #outline, 2 do
			table.insert(ring, x + math.cos(a) * outline[k])
			table.insert(ring, y + math.sin(a) * outline[k])
			table.insert(ring, z + outline[k + 1])
		end
		table.insert(rings, ring)
	end
	skin(mesh, rings, look, true)
end

-- The outline of a plate facing away from the wheel's middle, on side `side` (1 or -1):
-- like a hoop, without the back nobody sees.
function MeshKit.face(r0: number, r1: number, z0: number, z1: number, soft: number, side: number): { number }
	return { r0, z0 * side, r1, z0 * side, r1, (z1 - soft) * side, r1 - soft, z1 * side, r0 + soft, z1 * side, r0, (z1 - soft) * side }
end

-- The outline of a ring from `r0` to `r1` out and z0 to z1 across, with soft corners.
function MeshKit.hoop(r0: number, r1: number, z0: number, z1: number, soft: number): { number }
	local s = math.min(soft, (r1 - r0) / 2.01, (z1 - z0) / 2.01)
	local out: { number } = {}
	for i, c in { { r1 - s, z1 - s }, { r0 + s, z1 - s }, { r0 + s, z0 + s }, { r1 - s, z0 + s } } do
		local cuts = if soft > 0.04 then 2 else 1
		for k = 0, cuts do
			local a = (i - 1 + k / cuts) * math.pi / 2
			table.insert(out, c[1] + s * math.cos(a))
			table.insert(out, c[2] + s * math.sin(a))
		end
	end
	return out
end

-- Part of a hoop, from angle a0 to a1 (radians), thinning out at both ends: wheel arches.
function MeshKit.arch(mesh: Mesh, x: number, y: number, outline: { number }, a0: number, a1: number, look: Look)
	local rings: { Ring } = {}
	local pieces = math.ceil((a1 - a0) / 0.17)
	for i = 0, pieces do
		local a = a0 + (a1 - a0) * i / pieces
		local ring: Ring = {}
		local thick = smooth(a0 - 0.1, a0 + 0.6, a) * smooth(a1 + 0.1, a1 - 0.6, a)
		local near: number, far: number = math.huge, 0
		for k = 1, #outline, 2 do
			near = math.min(near, outline[k])
			far = math.max(far, math.abs(outline[k + 1]))
		end
		for k = 1, #outline, 2 do
			local edge: number = outline[k]
			local d = near + (edge - near) * (0.25 + 0.75 * thick)
			local z = outline[k + 1]
			table.insert(ring, x + math.cos(a) * d)
			table.insert(ring, y + math.sin(a) * d)
			-- The outer edge draws in too, so the arch grows out of the body.
			table.insert(ring, z * (if math.abs(z) > far - 0.1 then 0.9 + 0.1 * thick else 1))
		end
		table.insert(rings, ring)
	end
	skin(mesh, rings, look)
end

return MeshKit
