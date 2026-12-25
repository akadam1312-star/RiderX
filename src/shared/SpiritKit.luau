--!strict
-- What every phase spirit is built from: its types, and the maths for laying slim strokes of
-- light along the path a ride has taken. shared/PhaseSpirit runs the spirits; bigger ones
-- have a file of their own.

export type Kind = "shark" | "dragon" | "krampus" | "reindeer"
-- line = the body's outline, bone = a brighter one (horns, claws and skull), fine = quieter details, fill = the body inside, accent = the ride's own bright colour,
-- halo = the glow round the body; mist and mote = the wisps and specks that come off it;
-- ember = red light, whatever the ride's colours.
-- The rest are what a spirit that is painted in full is made of (shared/KrampusSpirit).
export type Tint =
	"line" | "bone" | "fine" | "fill" | "accent" | "halo" | "mist" | "mote" | "ember"
	| "cloth" | "clothDark" | "clothLight" | "fur" | "furDark" | "skin" | "skinDark"
	| "hair" | "hairDark" | "hairLight" | "horn" | "hornDark" | "iron" | "wood" | "coal"

export type Stroke = {
	x: number,
	y: number,
	z: number,
	angle: number,
	len: number,
	width: number,
	alpha: number, -- 0 = not drawn
	tint: Tint,
	detail: boolean, -- left out with low graphics
	round: boolean?, -- a disc `width` across
	-- A right-angled triangle `len` long and `width` high, with the right angle at the bottom:
	-- at the front end (1) or the back end (-1).
	tri: number?,
}

export type State = {
	kind: Kind,
	strokes: { Stroke }, -- always the same number, in the same order
	shown: boolean, -- anything to draw this frame
	time: number,
	appear: number, -- 0..1: how far it has come out
	leave: number, -- 0..1: how far it has gone again
	side: number, -- 1 riding right, -1 riding left: which side of the path is up
	trailX: { number }, -- where the ride has been, newest first
	trailY: { number },
	headX: number, -- smoothed direction of travel
	headY: number,
	turn: number, -- how sharply it is bending, radians a stud, smoothed
	turnRaw: number, -- the same, smoothed once: twice is what keeps a kink in the road from jerking it
	lag: number, -- studs the smoothed direction is behind the real one
	solid: number, -- how solid the body is...
	density: number, -- ...and the aura: a black spirit needs more of both to show
	eyeX: number,
	eyeY: number,
	eyeAlpha: number,
	spineX: { number }, -- the path every SPINE_STEP studs, from SPINE_AHEAD in front
	spineY: { number },
	lean: number?, -- Krampus: which way he is riding, as an angle that takes time to turn...
	leanTime: number?, -- ...and when that was worked out
}

local Kit = {}

Kit.BACK_Z = -2.3 -- behind the track, which therefore always reads on top
-- The path a spirit lies along (see State.spineX)
Kit.SPINE_STEP = 1
Kit.SPINE_AHEAD = 30
Kit.SPINE_POINTS = 76

local MIN_ALPHA = 0.02

-- A stroke of a shape at rest: x forward, y up, in studs from the middle of the ride.
export type Line = { ax: number, ay: number, bx: number, by: number, w: number, a: number, tint: Tint, detail: boolean, jaw: boolean }

-- A smooth curve through `pts` (x, y, x, y, ...) as `per` strokes between each pair. The
-- width swells in the middle and narrows to a point at both ends, like a brush stroke.
function Kit.curve(list: { Line }, pts: { number }, per: number, w: number, a: number, tint: Tint, detail: boolean?, jaw: boolean?)
	local n = #pts // 2
	local function at(i: number): (number, number)
		local k = math.clamp(i, 1, n)
		return pts[k * 2 - 1], pts[k * 2]
	end
	local total = (n - 1) * per
	local px, py = at(1)
	for step = 1, total do
		local i = (step - 1) // per + 1
		local t = (step - (i - 1) * per) / per
		local x0, y0 = at(i - 1)
		local x1, y1 = at(i)
		local x2, y2 = at(i + 1)
		local x3, y3 = at(i + 2)
		local function mix(p0: number, p1: number, p2: number, p3: number): number
			return 0.5 * (2 * p1 + (p2 - p0) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t * t + (3 * p1 - p0 - 3 * p2 + p3) * t * t * t)
		end
		local x, y = mix(x0, x1, x2, x3), mix(y0, y1, y2, y3)
		local swell = 0.35 + 0.65 * math.sin(math.pi * (step - 0.5) / total)
		table.insert(list, { ax = px, ay = py, bx = x, by = y, w = w * swell, a = a, tint = tint, detail = detail == true, jaw = jaw == true })
		px, py = x, y
	end
end

-- Once round the silhouette from the nose over the back, for the glow outside it: each point
-- and which way is out there. The glow is bands laid edge to edge: wide strokes along the
-- outline would overlap and show as blocks.
-- `closed` = the line comes back to where it began; if not, it is a run along part of the edge.
export type Rim = { { number } }
function Kit.rimOf(around: { number }, closed: boolean): Rim
	local rim: Rim = {}
	local n = #around // 2
	local function side(i: number): (number, number)
		if not closed then
			i = math.clamp(i, 1, n - 1)
		end
		local a, b = (i - 1) % n + 1, i % n + 1
		local dx, dy = around[b * 2 - 1] - around[a * 2 - 1], around[b * 2] - around[a * 2]
		local m = math.sqrt(dx * dx + dy * dy)
		return dy / m, -dx / m
	end
	for i = 1, n do
		local ax, ay = side(i - 1)
		local bx, by = side(i)
		local ox, oy = ax + bx, ay + by
		local m = math.max(math.sqrt(ox * ox + oy * oy), 0.01)
		-- Further out at a corner, so the bands stay as wide going round it, within reason.
		local far = math.min(2 / m, 1.6)
		rim[i] = { around[i * 2 - 1], around[i * 2], ox / m * far, oy / m * far }
	end
	return rim
end

function Kit.smooth(t: number): number
	local k = math.clamp(t, 0, 1)
	return k * k * (3 - 2 * k)
end

-- The point `along` studs ahead of the ride on its path and `up` studs off it.
function Kit.place(s: State, along: number, up: number): (number, number)
	local f = math.clamp((Kit.SPINE_AHEAD - along) / Kit.SPINE_STEP + 1, 1.001, Kit.SPINE_POINTS - 1.001)
	local i = math.floor(f)
	local t = f - i
	local sx, sy = s.spineX, s.spineY
	-- Blend the directions of the steps either side, so the shape turns smoothly.
	local a, b = math.max(i - 1, 1), math.min(i + 2, Kit.SPINE_POINTS)
	local dx = (sx[a] - sx[i + 1]) * (1 - t) + (sx[i] - sx[b]) * t
	local dy = (sy[a] - sy[i + 1]) * (1 - t) + (sy[i] - sy[b]) * t
	local m = math.max(math.sqrt(dx * dx + dy * dy), 1e-4)
	local lift = up * s.side
	return sx[i] + (sx[i + 1] - sx[i]) * t - dy / m * lift, sy[i] + (sy[i + 1] - sy[i]) * t + dx / m * lift
end

function Kit.draw(o: Stroke, ax: number, ay: number, bx: number, by: number, z: number, width: number, alpha: number, square: boolean?)
	if alpha < MIN_ALPHA then
		o.alpha = 0
		return
	end
	local dx, dy = bx - ax, by - ay
	o.x, o.y, o.z = (ax + bx) / 2, (ay + by) / 2, z
	o.angle = math.atan2(dy, dx)
	o.len = math.sqrt(dx * dx + dy * dy) + (if square then 0 else width * 0.6) -- closes the corners of a line
	o.width = width
	o.alpha = math.min(alpha, 1)
end

return Kit
