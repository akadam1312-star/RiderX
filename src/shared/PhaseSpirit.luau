--!strict
-- What a mythic ride turns into while it phases: a spirit drawn in slim strokes of light.
--  * shark (Dreadwake): surfaces from under the road around the car, swims with it, then
--    surges ahead, snaps its jaws and dives.
--  * dragon (Jade Wyrm): runs out from the car and coils round it, then unwinds and flies on.
--  * krampus (Krampus): looms up out of a snowstorm behind the car, a horned skull on a body
--    of smoke, holds his claws over it and drags his chains, then lunges and slashes the air.
-- A spirit lies along the path the ride has taken, not on the ride itself, so it bends over
-- hills and round loops and doesn't spin when the ride flips.
-- shared/SpiritAura adds what drifts off it.
-- Pure maths so it can be tested headless; client/BikeView draws the strokes.

export type Kind = "shark" | "dragon" | "krampus"
-- line = the body's outline, bone = a brighter one (horns, claws and skull), fine = quieter details, fill = the body inside, accent = the ride's own bright colour,
-- halo = the glow round the body; mist and mote = the wisps and specks that come off it
export type Tint = "line" | "bone" | "fine" | "fill" | "accent" | "halo" | "mist" | "mote"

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
}

local PhaseSpirit = {}

PhaseSpirit.APPEAR = 0.32 -- seconds
PhaseSpirit.LEAVE = 0.42
PhaseSpirit.BACK_Z = -2.3 -- behind the track, which therefore always reads on top

local TRAIL = 60 -- positions remembered
local TELEPORT = 20 -- a jump this long in one frame is a new run, not riding
local SPINE_STEP = 1
local SPINE_AHEAD = 30
local SPINE_POINTS = 76
local HEAD_FOLLOW = 9 -- per second: how fast the spirit turns to a new direction
local TURN_FOLLOW = 13
local MAX_TURN = 1 / 15
local TURN_FADE = 16 -- studs ahead over which the bend straightens out again
local MIN_ALPHA = 0.02

---------------------------------------------------------------------------------------
-- Shapes

-- A stroke of a shape at rest: x forward, y up, in studs from the middle of the ride.
type Line = { ax: number, ay: number, bx: number, by: number, w: number, a: number, tint: Tint, detail: boolean, jaw: boolean }

-- A smooth curve through `pts` (x, y, x, y, ...) as `per` strokes between each pair. The
-- width swells in the middle and narrows to a point at both ends, like a brush stroke.
local function curve(list: { Line }, pts: { number }, per: number, w: number, a: number, tint: Tint, detail: boolean?, jaw: boolean?)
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

local JAW_X, JAW_Y = 5.9, 0.7 -- the hinge
local JAW_OPEN = 0.3 -- radians

-- Drawn at a handy size, then grown from the ground up: this much bigger than the car.
local SHARK_SIZE = 1.45
local GROUND = -0.7

-- The body, the back fin and the tail as upright strips: { x, bottom, top, width }.
local SHARK_FILL = {
	{ 8.6, 1.75, 2.15, 1 }, { 7.6, 1.55, 2.65, 1 }, { 6.6, 1.3, 3.0, 1 }, { 5.6, 0.3, 3.28, 1 }, { 4.6, -0.12, 3.47, 1 }, { 3.6, -0.3, 3.6, 1 },
	{ 2.6, -0.48, 3.68, 1 }, { 1.6, -0.58, 3.72, 1 }, { 0.6, -0.6, 3.72, 1 }, { -0.4, -0.57, 3.65, 1 }, { -1.4, -0.52, 3.55, 1 }, { -2.4, -0.42, 3.38, 1 },
	{ -3.4, -0.25, 3.18, 1 }, { -4.4, -0.03, 2.95, 1 }, { -5.4, 0.2, 2.68, 1 }, { -6.4, 0.47, 2.4, 1 }, { -7.4, 0.77, 2.12, 1 }, { -8.4, 1.05, 1.9, 1 },
	{ 1.35, 3.72, 4.35, 0.5 }, { 0.85, 3.72, 4.85, 0.5 }, { 0.35, 3.71, 5.35, 0.5 }, { -0.15, 3.68, 5.75, 0.5 }, { -0.65, 3.62, 6.1, 0.5 }, { -1.1, 3.58, 6.3, 0.5 },
	{ -9.15, 1.0, 2.1, 0.5 }, { -9.65, 0.7, 2.5, 0.5 }, { -10.15, 0.35, 3.1, 0.5 }, { -10.6, 1.4, 3.7, 0.5 }, { -11.1, 3.05, 4.35, 0.5 }, { -11.55, 4.3, 4.9, 0.5 },
}

local SHARK: { Line } = {}
do
	local s = SHARK
	-- Back: snout to dorsal fin, the fin, and on to the tail.
	curve(s, { 9.4, 1.95, 8.4, 2.4, 6.6, 3.0, 4.4, 3.5, 2.2, 3.7 }, 3, 0.17, 0.95, "line")
	curve(s, { 2.2, 3.7, 1.2, 4.6, 0.1, 5.7, -1.3, 6.5 }, 3, 0.17, 0.95, "line")
	curve(s, { -1.3, 6.5, -1.1, 5.4, -1.2, 4.4, -1.9, 3.45 }, 2, 0.13, 0.85, "line")
	curve(s, { -1.9, 3.45, -4.2, 3.0, -6.3, 2.4, -8.6, 1.85 }, 3, 0.15, 0.85, "line")
	-- Tail: a tall upper lobe and a short lower one.
	curve(s, { -8.6, 1.85, -9.8, 2.7, -10.8, 4.0, -11.9, 5.3 }, 3, 0.16, 0.9, "line")
	curve(s, { -11.9, 5.3, -11.3, 3.6, -10.7, 2.3, -10.6, 1.4 }, 3, 0.12, 0.75, "line")
	curve(s, { -10.6, 1.4, -10.8, 0.4, -11.2, -0.6 }, 2, 0.1, 0.7, "line")
	curve(s, { -11.2, -0.6, -10.0, 0.4, -8.6, 1.15 }, 2, 0.12, 0.75, "line")
	-- Belly up to the throat.
	curve(s, { -8.6, 1.15, -5.6, 0.2, -2.2, -0.45, 1.4, -0.6, 4.4, -0.15 }, 3, 0.12, 0.7, "line")
	-- Mouth, slung under the snout: the upper lip stays, the lower jaw swings.
	curve(s, { 9.4, 1.95, 8.9, 1.62, 8.1, 1.58, 7.0, 1.3, 5.9, 0.7 }, 2, 0.14, 0.95, "line")
	curve(s, { 5.9, 0.7, 6.8, 0.95, 7.7, 1.2 }, 2, 0.12, 0.95, "line", false, true)
	curve(s, { 7.7, 1.2, 7.1, 0.55, 5.9, 0.12, 4.4, -0.15 }, 2, 0.12, 0.8, "line", false, true)
	-- Teeth, top and bottom, leaning back.
	for i = 0, 3 do
		local x = 8.0 - 0.48 * i
		curve(s, { x, 1.52 - 0.13 * i, x - 0.12, 1.2 - 0.13 * i }, 2, 0.14, 0.9, "line")
	end
	for i = 0, 2 do
		local x = 7.45 - 0.5 * i
		curve(s, { x, 1.12 - 0.13 * i, x - 0.08, 1.4 - 0.13 * i }, 2, 0.12, 0.85, "line", false, true)
	end
	-- Eye and gills in the ride's own colour. The eye is a slit under a heavy brow.
	curve(s, { 6.7, 2.42, 7.1, 2.3, 7.55, 2.02 }, 2, 0.2, 1, "accent")
	curve(s, { 6.4, 2.66, 7.1, 2.52, 7.8, 2.12 }, 2, 0.08, 0.7, "line")
	for i = 0, 4 do
		local x, half = 4.7 - 0.5 * i, 0.95 - 0.07 * i
		curve(s, { x, 1.45 + half, x - 0.28, 1.45, x - 0.05, 1.45 - half }, 2, 0.12, 0.95 - 0.1 * i, "accent")
	end
	-- Side fin, small fins, and the line where the dark back meets the pale belly.
	curve(s, { 2.6, 0.5, 1.2, -0.5, -0.6, -1.5 }, 3, 0.13, 0.8, "line")
	curve(s, { -0.6, -1.5, 0.0, -0.5, 0.5, 0.45 }, 2, 0.1, 0.65, "line")
	curve(s, { -5.6, 2.6, -6.3, 3.05, -6.7, 3.15, -6.6, 2.4 }, 1, 0.1, 0.7, "line", true)
	curve(s, { 1.6, 1.5, -1.6, 1.6, -5.0, 1.55, -8.4, 1.5 }, 4, 0.08, 0.5, "fine", true)
	curve(s, { 1.4, 2.6, -1.4, 2.65, -4.2, 2.3 }, 3, 0.07, 0.4, "fine", true)
	curve(s, { 0.7, 4.0, -0.2, 4.9, -0.95, 5.6 }, 2, 0.07, 0.45, "fine", true)
end

-- Once round the silhouette from the nose over the back, for the glow outside it: each point
-- and which way is out there. The glow is bands laid edge to edge: wide strokes along the
-- outline would overlap and show as blocks.
-- `closed` = the line comes back to where it began; if not, it is a run along part of the edge.
type Rim = { { number } }
local function rimOf(around: { number }, closed: boolean): Rim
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

-- The sharp tips are two points each, or the bands would gape there.
local SHARK_RIM = rimOf({
	9.35, 1.75, 9.2, 2.1, 8.4, 2.4, 6.6, 3.0, 4.4, 3.5, 2.2, 3.7, 1.2, 4.6, 0.1, 5.7, -1.0, 6.45, -1.4, 6.25,
	-1.1, 5.4, -1.2, 4.4, -1.9, 3.45, -4.2, 3.0, -6.3, 2.4, -8.6, 1.85, -9.8, 2.7, -10.8, 4.0, -11.7, 5.3, -12.0, 5.1,
	-11.3, 3.6, -10.7, 2.3, -10.6, 1.4, -10.8, 0.4, -11.3, -0.4, -11.0, -0.6, -10.0, 0.4, -8.6, 1.15,
	-5.6, 0.2, -2.2, -0.45, 1.4, -0.6, 4.4, -0.15, 5.9, 0.1, 7.1, 0.5, 7.8, 1.15, 8.9, 1.55,
}, true)

local HEAD_SIZE = 1.45
local DRAGON_HEAD: { Line } = {}
do
	local s = DRAGON_HEAD
	curve(s, { -0.7, 0.55, 0.0, 0.95, 0.75, 0.85, 1.35, 0.5, 2.0, 0.6, 2.5, 0.4, 2.45, 0.1 }, 2, 0.15, 1, "line") -- brow to nose
	curve(s, { 2.45, 0.1, 1.6, 0.08, 0.6, -0.1 }, 2, 0.12, 0.95, "line")
	curve(s, { 0.6, -0.1, 1.5, -0.32, 2.1, -0.3 }, 2, 0.12, 0.95, "line", false, true)
	curve(s, { 2.1, -0.3, 1.5, -0.68, 0.5, -0.75, -0.7, -0.5 }, 2, 0.12, 0.9, "line", false, true)
	curve(s, { 0.6, 0.5, 0.95, 0.42, 1.2, 0.22 }, 1, 0.24, 1, "accent") -- eye
	curve(s, { 0.0, 0.95, -0.9, 1.55, -2.0, 1.75, -3.0, 2.2 }, 3, 0.17, 1, "accent") -- horn
	curve(s, { -1.2, 1.62, -1.7, 2.2, -2.2, 2.5 }, 2, 0.12, 0.9, "accent")
	curve(s, { -0.4, 0.5, -1.4, 0.75, -2.5, 0.65 }, 2, 0.12, 0.85, "accent", true) -- mane
	curve(s, { -0.5, 0.05, -1.5, 0.1, -2.6, -0.15 }, 2, 0.12, 0.75, "accent", true)
	curve(s, { -0.4, -0.45, -1.3, -0.7, -2.2, -1.1 }, 2, 0.11, 0.75, "accent", true)
end

local HEAD_FILL = { { -0.45, -0.58, 0.68 }, { 0.05, -0.6, 0.9 }, { 0.55, -0.1, 0.88 }, { 1.05, 0, 0.62 }, { 1.55, 0.08, 0.5 }, { 2.05, 0.1, 0.55 } }

-- The dragon's body: how it winds, from the neck (u = 0) to the tail (u = 1).
local BODY = 44 -- strokes along each edge
local BODY_LENGTH = 36
local BODY_FRONT = 7.5 -- the neck is this far ahead of the ride
local BODY_LIFT = 2.5 -- the middle of the coils, above the ride's own middle
local COIL = 2.3 -- height of the coils either side of that
local COIL_LENGTH = 15 -- studs from one coil to the next
local COIL_SPEED = 7.5 -- radians a second
local BODY_HALF = 0.85
local FRONT_Z = 2.2 -- coils pass in front of the ride here
local FINS = 26 -- spikes down its back
local WHISKER = 9 -- strokes in each of the two

-- Krampus. Three sets of lines, drawn at a handy size: `head` hangs on the end of the neck,
-- `horns` go with it, and `body` is smoke that bends along the path behind him.
local KRAMPUS_SIZE = 1.12
local NECK_X, NECK_Y = 3.4, 7.0 -- where the head joins on
local SKULL = 1.25 -- the head's size next to the body
type Part = "body" | "head"
local KRAMPUS: { [Part]: { Line } } = { body = {}, head = {} }
-- Fills as upright strips: { x, bottom, top, width }.
local KRAMPUS_BODY: { { number } } = {}
local KRAMPUS_HEAD_FILL: { { number } } = {}
-- Edges the glow hugs.
local KRAMPUS_BACK = { -17, 2.9, -14, 3.5, -11, 4.6, -8, 6.0, -5, 7.5, -2.5, 8.7, -0.4, 9.3, 1.6, 9.0, 3.2, 8.0 }
local KRAMPUS_FRONT = { -17, 2.5, -14, 2.3, -11, 2.0, -8, 1.9, -5, 2.0, -2.5, 2.4, -0.4, 2.8, 1.6, 3.6, 3.2, 5.6 }
local KRAMPUS_CROWN = { -0.9, -0.3, -0.6, 0.7, 0.3, 1.5, 1.3, 1.55, 2.2, 1.05, 3.4, 0.6, 4.6, 0.25, 5.15, -0.15, 4.95, -0.55 }

-- Height of the line {x, y, x, y, ...} at x.
local function heightAt(points: { number }, x: number): number
	for i = 3, #points, 2 do
		if x <= points[i] then
			local x0, y0 = points[i - 2], points[i - 1]
			return y0 + (points[i + 1] - y0) * (x - x0) / (points[i] - x0)
		end
	end
	return points[#points]
end

do
	local b, h = KRAMPUS.body, KRAMPUS.head
	-- A hunched back, shaggy with tufts that lie down along it, and the chest.
	curve(b, KRAMPUS_BACK, 2, 0.19, 0.85, "line")
	curve(b, KRAMPUS_FRONT, 1, 0.15, 0.65, "line")
	for i = 0, 6 do
		local x = 1.0 - 1.9 * i
		local y = heightAt(KRAMPUS_BACK, x)
		local long = 2.3 - 0.16 * i
		curve(b, { x, y, x - 0.6 * long, y + 0.45 * long, x - 1.5 * long, y + 0.3 * long }, 1, 0.24, 0.9 - 0.07 * i, "line")
	end
	-- Ribs of light through the smoke, and folds in it.
	for i = 0, 3 do
		local x = 0.3 - 1.7 * i
		curve(b, { x, 7.6 - 0.55 * i, x + 0.8, 5.8 - 0.5 * i, x + 0.1, 3.9 - 0.3 * i }, 1, 0.24, 0.85 - 0.15 * i, "accent")
	end
	curve(b, { -5, 5.4, -9, 4.3, -13, 3.3, -18, 3.4 }, 1, 0.12, 0.5, "fine", true)
	curve(b, { -4, 3.8, -8, 3.1, -13, 2.7, -19, 2.2 }, 1, 0.12, 0.45, "fine", true)
	for x = -16.4, 3, 1.25 do
		table.insert(KRAMPUS_BODY, { x, heightAt(KRAMPUS_FRONT, x), heightAt(KRAMPUS_BACK, x), 1.25 })
	end

	-- A goat's skull: the crown down to the nose, the cheek, a lip drawn back in a snarl.
	curve(h, KRAMPUS_CROWN, 1, 0.24, 1, "bone")
	curve(h, { 4.95, -0.5, 4.2, -0.5, 3.0, -0.35, 1.9, -0.7, 1.0, -1.6 }, 1, 0.18, 0.95, "bone")
	curve(h, { -0.9, -0.3, -0.7, -1.1, 0.0, -1.7, 1.0, -1.6 }, 1, 0.17, 0.85, "bone")
	curve(h, { 0.7, -1.5, 2.0, -1.3, 3.2, -1.0, 4.3, -0.75 }, 1, 0.17, 0.95, "bone", false, true)
	curve(h, { 4.3, -0.75, 3.9, -1.55, 2.4, -1.95, 0.9, -2.15, -0.3, -1.6 }, 1, 0.18, 0.9, "bone", false, true)
	-- Fangs in front, then smaller ones set wide apart.
	for i, tooth in { { 4.6, -0.5, 1.3 }, { 3.6, -0.42, 0.85 }, { 2.75, -0.45, 0.5 }, { 2.1, -0.65, 0.35 } } do
		curve(h, { tooth[1], tooth[2], tooth[1] - 0.3, tooth[2] - tooth[3] }, 1, 0.33 - 0.03 * i, 1, "bone")
	end
	for i, tooth in { { 4.05, -0.8, 1.0 }, { 3.1, -1.05, 0.5 }, { 2.4, -1.2, 0.35 } } do
		curve(h, { tooth[1], tooth[2], tooth[1] - 0.2, tooth[2] + tooth[3] }, 1, 0.3 - 0.03 * i, 1, "bone", false, true)
	end
	-- One burning eye under a brow like an axe, and the hole where a nose was.
	curve(h, { 1.0, 0.78, 1.6, 0.62, 2.3, 0.12 }, 1, 0.5, 1, "accent")
	curve(h, { 1.15, 0.46, 1.65, 0.34, 2.05, 0.1 }, 1, 0.36, 1, "accent")
	curve(h, { 0.4, 1.22, 1.5, 1.05, 2.75, 0.22 }, 1, 0.26, 1, "bone")
	curve(h, { 4.65, 0.0, 4.1, 0.05, 3.7, -0.12, 4.4, -0.24 }, 1, 0.15, 0.75, "fine", true)
	curve(h, { -0.5, 0.75, -1.7, 1.0, -2.9, 0.45, -1.5, 0.3, -0.8, 0.1 }, 1, 0.16, 0.85, "line") -- ear
	-- Horns: each is two edges that close to a point; the near one is solid, with rings.
	local function horn(dx: number, dy: number, grow: number, a: number, near: boolean)
		local along = { 0.35, 1.3, 0.35, 3.0, -0.8, 4.6, -2.8, 5.45, -5.0, 5.2, -6.5, 4.0, -6.7, 2.5, -5.6, 1.7, -4.6, 2.2 }
		local n = #along // 2
		local top: { number }, under: { number } = {}, {}
		local xs, ys: { number } = {}, {}
		for i = 1, n do
			xs[i], ys[i] = along[i * 2 - 1] * grow + dx, along[i * 2] * grow + dy
		end
		local function half(i: number): number
			return 0.75 * grow * (1 - (i - 1) / (n - 1)) ^ 0.75
		end
		for i = 1, n do
			local p, q = math.max(i - 1, 1), math.min(i + 1, n)
			local tx, ty = xs[q] - xs[p], ys[q] - ys[p]
			local m = math.sqrt(tx * tx + ty * ty)
			table.insert(top, xs[i] + ty / m * half(i))
			table.insert(top, ys[i] - tx / m * half(i))
			table.insert(under, xs[i] - ty / m * half(i))
			table.insert(under, ys[i] + tx / m * half(i))
		end
		local per = if near then 2 else 1
		curve(h, top, per, 0.2, a, if near then "bone" else "line", not near)
		curve(h, under, per, 0.18, a * 0.9, if near then "bone" else "line", not near)
		if near then
			for i = 1, n - 1 do
				-- Widths here are the drawing's; strokes are drawn 1.6 times as wide.
				table.insert(h, { ax = xs[i], ay = ys[i], bx = xs[i + 1], by = ys[i + 1], w = (half(i) + half(i + 1)) * SKULL / 1.6, a = 0, tint = "fill" :: Tint, detail = true, jaw = false })
			end
			for i = 2, n - 2 do
				table.insert(h, { ax = top[i * 2 - 1], ay = top[i * 2], bx = under[i * 2 - 1], by = under[i * 2], w = 0.13, a = 0.7, tint = "bone" :: Tint, detail = true, jaw = false })
			end
		end
	end
	horn(1.1, 0.1, 0.88, 0.6, false)
	horn(0, 0, 1, 1, true)
	for x = -0.5, 4.8, 0.75 do
		table.insert(KRAMPUS_HEAD_FILL, { x, if x < 0.9 then -1.4 else -0.5, heightAt(KRAMPUS_CROWN, x), 0.75 })
	end
end
local KRAMPUS_LINES: { Line } = {}
for _, part in { KRAMPUS.body, KRAMPUS.head } do
	for _, l in part do
		table.insert(KRAMPUS_LINES, l)
	end
end
local KRAMPUS_BACK_RIM = rimOf({ 3.2, 8.0, 1.6, 9.0, -0.4, 9.3, -2.5, 8.7, -5, 7.5, -8, 6.0, -11, 4.6, -14, 3.5, -17, 2.9 }, false)
local KRAMPUS_FRONT_RIM = rimOf(KRAMPUS_FRONT, false)
local KRAMPUS_BANDS = #KRAMPUS_BACK_RIM + #KRAMPUS_FRONT_RIM - 2

local ARM_LONG, FOREARM_LONG = 4.6, 5.0
local KRAMPUS_HALO = { 0.17, 0.08 } -- how strong each band of his glow is, from the body out
local EDGE = 2 -- strokes along each edge of each half of an arm
local FINGERS = 4
local FINGER = 3 -- strokes in each: the last is its claw
-- Both edges of both halves, the fingers, then the claws in accent and two fills.
local ARM_STROKES = 4 * EDGE + FINGERS * FINGER + 2
local CHAIN_LINKS = 9
local SLASH_STROKES = 7
-- Claw marks he leaves in the air: where each starts and how long it is.
local SLASHES = { { 7.0, 11.5, 0.95 }, { 9.2, 11.8, 1.12 }, { 11.2, 11.0, 0.95 } }
local SNOW = 18
local SNOW_WIDE, SNOW_HIGH = 44, 19 -- the size of the storm

---------------------------------------------------------------------------------------

-- The glow round the body: layers reaching this far past it (studs), and how strong each is.
local HALO = { { 0.6, 0.17 }, { 1.3, 0.1 }, { 2.2, 0.05 } }

-- What colours a ride's spirit is, from its paint: a black ride's is black smoke with a pale
-- edge, a white one's is white all through, and the rest glow in their own colour.
-- Colours and shares are 0..1; `solid` and `density` go to PhaseSpirit.new.
type Rgb = { number }
export type Palette = { colors: { [Tint]: Rgb }, solid: number, density: number }
function PhaseSpirit.palette(body: Rgb, accent: Rgb): Palette
	local function mix(a: Rgb, b: Rgb, t: number): Rgb
		return { a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, a[3] + (b[3] - a[3]) * t }
	end
	local white, black = { 1, 1, 1 }, { 0, 0, 0 }
	local top = math.max(body[1], body[2], body[3])
	local low = math.min(body[1], body[2], body[3])
	if top < 0.25 then
		local smoke = mix(body, black, 0.65)
		return {
			solid = 2.4,
			density = 1.7,
			colors = {
				line = mix(mix(body, white, 0.42), accent, 0.1),
				bone = mix(body, white, 0.72),
				fine = mix(body, white, 0.22),
				fill = mix(body, black, 0.8),
				accent = accent,
				halo = smoke,
				mist = mix(mix(body, white, 0.12), accent, 0.14),
				mote = mix(mix(body, white, 0.3), accent, 0.2),
			},
		}
	elseif low > 0.6 then
		return {
			solid = 0.75,
			density = 0.85,
			colors = {
				line = mix(body, white, 0.8),
				bone = mix(body, white, 0.9),
				fine = mix(body, white, 0.6),
				fill = mix(body, white, 0.8),
				accent = accent,
				halo = mix(body, white, 0.7),
				mist = mix(body, white, 0.85),
				mote = white,
			},
		}
	end
	return {
		solid = 1,
		density = 1,
		colors = {
			line = mix(mix(body, white, 0.55), accent, 0.08),
			bone = mix(body, white, 0.8),
			fine = mix(body, white, 0.39),
			fill = mix(body, white, 0.17),
			accent = accent,
			halo = mix(body, white, 0.1),
			mist = mix(body, white, 0.3),
			mote = mix(body, white, 0.6),
		},
	}
end

function PhaseSpirit.new(kind: Kind, solid: number?, density: number?): State
	local strokes: { Stroke } = {}
	local function add(tint: Tint, detail: boolean)
		table.insert(strokes, { x = 0, y = 0, z = 0, angle = 0, len = 0.1, width = 0.1, alpha = 0, tint = tint, detail = detail })
	end
	if kind == "shark" then
		for _, l in SHARK do
			add(l.tint, l.detail)
		end
		for _ in SHARK_FILL do
			add("fill", true)
		end
		for _ = 1, #HALO * #SHARK_RIM do
			add("halo", true)
		end
	elseif kind == "krampus" then
		for _, l in KRAMPUS_LINES do
			add(l.tint, l.detail)
		end
		for _ in KRAMPUS_BODY do
			add("fill", true)
		end
		for _ in KRAMPUS_HEAD_FILL do
			add("fill", true)
		end
		for arm = 1, 2 do
			for i = 1, ARM_STROKES do
				add(if i > ARM_STROKES - 2 then "fill" elseif i > ARM_STROKES - 6 then "accent" elseif i > 4 * EDGE then "bone" else "line", arm == 2 or i > ARM_STROKES - 2)
			end
			for i = 1, CHAIN_LINKS do
				add("line", arm == 2 or i % 2 == 0)
			end
		end
		for _ = 1, #SLASHES * SLASH_STROKES do
			add("accent", false)
		end
		for i = 1, SNOW do
			add("mote", i % 3 > 0)
		end
		for _ = 1, #KRAMPUS_HALO * KRAMPUS_BANDS do
			add("halo", true)
		end
	else
		for _ = 1, BODY do
			add("line", false)
			add("line", false)
		end
		for _ = 1, BODY do
			add("fill", true)
		end
		for _ = 1, FINS do
			add("accent", false)
		end
		for _ = 1, 2 * WHISKER do
			add("accent", false)
		end
		for _, l in DRAGON_HEAD do
			add(l.tint, l.detail)
		end
		for _ in HEAD_FILL do
			add("fill", true)
		end
		for _ = 1, #HALO * BODY // 2 do
			add("halo", true)
		end
	end
	return {
		kind = kind,
		strokes = strokes,
		shown = false,
		time = 0,
		appear = 0,
		leave = 1,
		side = 1,
		trailX = {},
		trailY = {},
		headX = 1,
		headY = 0,
		turn = 0,
		turnRaw = 0,
		lag = 0,
		solid = solid or 1,
		density = density or 1,
		eyeX = 0,
		eyeY = 0,
		eyeAlpha = 0,
		spineX = {},
		spineY = {},
	}
end

function PhaseSpirit.reset(s: State)
	s.shown = false
	s.appear = 0
	s.leave = 1
	s.eyeAlpha = 0
	s.turn = 0
	s.turnRaw = 0
	s.lag = 0
	table.clear(s.trailX)
	table.clear(s.trailY)
end

local function smooth(t: number): number
	local k = math.clamp(t, 0, 1)
	return k * k * (3 - 2 * k)
end

-- Remember where the ride is and which way it's going.
local function track(s: State, x: number, y: number, dt: number)
	if dt <= 0 then
		return
	end
	local tx, ty = s.trailX, s.trailY
	local lx, ly = tx[1], ty[1]
	if lx then
		local dx, dy = x - lx, y - ly
		local far = math.sqrt(dx * dx + dy * dy)
		if far > TELEPORT then
			PhaseSpirit.reset(s)
			s.headX, s.headY = 1, 0
		elseif far < 0.02 then
			return -- standing still
		else
			local k = 1 - math.exp(-HEAD_FOLLOW * dt)
			dx, dy = dx / far, dy / far
			local off = math.atan2(s.headX * dy - s.headY * dx, s.headX * dx + s.headY * dy)
			-- Unseen, it can turn right round at once.
			local by = if not s.shown and math.abs(off) > math.pi / 2 then off else off * k
			local c, sn = math.cos(by), math.sin(by)
			s.headX, s.headY = s.headX * c - s.headY * sn, s.headX * sn + s.headY * c
			local bent = off * k / math.max(far, 0.3)
			local ease = 1 - math.exp(-TURN_FOLLOW * dt)
			s.turnRaw += (math.clamp(bent, -MAX_TURN, MAX_TURN) - s.turnRaw) * ease
			s.turn += (s.turnRaw - s.turn) * ease
			s.lag += (far / dt / HEAD_FOLLOW - s.lag) * k
		end
	end
	table.insert(tx, 1, x)
	table.insert(ty, 1, y)
	tx[TRAIL + 1] = nil
	ty[TRAIL + 1] = nil
end

-- Lay the path out in even steps and take the corners off it.
local function layOut(s: State)
	local sx, sy, tx, ty = s.spineX, s.spineY, s.trailX, s.trailY
	local x, y = tx[1], ty[1]
	local bx, by = -s.headX, -s.headY -- where the path goes on once the trail runs out
	local leg, into = 1, 0
	-- In front, carry on along the bend the ride is in, so in a loop it stays inside.
	local here = SPINE_AHEAD // SPINE_STEP + 1
	local dir = math.atan2(s.headY, s.headX) + s.turn * math.min(s.lag, 12)
	sx[here], sy[here] = x, y
	for i = here - 1, 1, -1 do
		local d = (here - i) * SPINE_STEP
		dir += s.turn * SPINE_STEP * math.exp(-d / TURN_FADE)
		sx[i], sy[i] = sx[i + 1] + math.cos(dir) * SPINE_STEP, sy[i + 1] + math.sin(dir) * SPINE_STEP
	end
	for i = here + 1, SPINE_POINTS do
		local left: number = SPINE_STEP
		local px, py = sx[i - 1], sy[i - 1]
		while true do
			local nx, ny = tx[leg + 1], ty[leg + 1]
			if not nx then
				px, py = px + bx * left, py + by * left
				break
			end
			local ex, ey = nx - tx[leg], ny - ty[leg]
			local size = math.sqrt(ex * ex + ey * ey)
			bx, by = ex / size, ey / size
			if into + left <= size then
				into += left
				px, py = tx[leg] + bx * into, ty[leg] + by * into
				break
			end
			left -= size - into
			px, py = nx, ny
			leg, into = leg + 1, 0
		end
		sx[i], sy[i] = px, py
	end
	for _ = 1, 4 do
		local ax, ay = sx[1], sy[1]
		for i = 2, SPINE_POINTS - 1 do
			local cx, cy = sx[i], sy[i]
			sx[i], sy[i] = (ax + 2 * cx + sx[i + 1]) / 4, (ay + 2 * cy + sy[i + 1]) / 4
			ax, ay = cx, cy
		end
	end
end

-- The point `along` studs ahead of the ride on its path and `up` studs off it.
local function place(s: State, along: number, up: number): (number, number)
	local f = math.clamp((SPINE_AHEAD - along) / SPINE_STEP + 1, 1.001, SPINE_POINTS - 1.001)
	local i = math.floor(f)
	local t = f - i
	local sx, sy = s.spineX, s.spineY
	-- Blend the directions of the steps either side, so the shape turns smoothly.
	local a, b = math.max(i - 1, 1), math.min(i + 2, SPINE_POINTS)
	local dx = (sx[a] - sx[i + 1]) * (1 - t) + (sx[i] - sx[b]) * t
	local dy = (sy[a] - sy[i + 1]) * (1 - t) + (sy[i] - sy[b]) * t
	local m = math.max(math.sqrt(dx * dx + dy * dy), 1e-4)
	local lift = up * s.side
	return sx[i] + (sx[i + 1] - sx[i]) * t - dy / m * lift, sy[i] + (sy[i + 1] - sy[i]) * t + dx / m * lift
end

local function draw(o: Stroke, ax: number, ay: number, bx: number, by: number, z: number, width: number, alpha: number, square: boolean?)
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

local SHARK_LINE = 1.7 -- stroke width, as a multiple of the drawing's
local SHARK_BAND = 0.42 -- width of each band of its glow
local FILL = 0.34
local FLAT: Line = { ax = 0, ay = 0, bx = 0, by = 0, w = 0, a = 0, tint = "fill", detail = true, jaw = false }

local function drawShark(s: State)
	local rise = 1 - smooth(s.appear) -- up out of the road...
	local dive = s.leave * s.leave -- ...and back down into it
	local fade = smooth(s.appear * 1.6) * (1 - smooth((s.leave - 0.25) / 0.75))
	local surge = 12 * smooth(s.leave) - 6 * rise
	local sink = -6.5 * rise - 7 * dive
	-- It opens its jaws as it surfaces and snaps them shut as it leaves.
	local open = JAW_OPEN * (0.25 + 0.75 * smooth((s.appear - 0.3) / 0.7)) * (1 - smooth(s.leave / 0.3))
	local jc, js = math.cos(-open), math.sin(-open)
	local function bend(l: Line, x: number, y: number): (number, number)
		if l.jaw then
			local rx, ry = x - JAW_X, y - JAW_Y
			-- The throat end of the jaw line hangs on to the belly.
			local k = math.clamp((x - 4.4) / 1.6, 0, 1)
			x, y = x + (JAW_X + rx * jc - ry * js - x) * k, y + (JAW_Y + rx * js + ry * jc - y) * k
		end
		-- Swimming: the sweep of the tail is mostly towards and away from you, so it shows as
		-- the tail getting shorter and longer, with a slow wave through the body.
		local back = math.clamp((3 - x) / 15, 0, 1)
		local beat = s.time * 9
		local wave = math.sin(beat + x * 0.35)
		x += back * back * 1.5 * (0.5 + 0.5 * math.sin(beat - 1))
		y += 0.45 * back * wave
		return place(s, x * SHARK_SIZE + surge, (y - GROUND) * SHARK_SIZE + GROUND + sink)
	end
	-- It takes shape from the nose back.
	local function reach(x: number): number
		return smooth((s.appear * 1.5 - (9.2 - x) / 21) / 0.35)
	end
	for i, l in SHARK do
		local ax, ay = bend(l, l.ax, l.ay)
		local bx, by = bend(l, l.bx, l.by)
		draw(s.strokes[i], ax, ay, bx, by, PhaseSpirit.BACK_Z, l.w * SHARK_LINE, l.a * fade * reach(l.ax))
	end
	for i, f in SHARK_FILL do
		-- Strips stand edge to edge: neighbours that overlapped would show as bars.
		local ax, ay = bend(FLAT, f[1], f[2])
		local bx, by = bend(FLAT, f[1], f[3])
		local lx, ly = bend(FLAT, f[1] - f[4] / 2, (f[2] + f[3]) / 2)
		local rx, ry = bend(FLAT, f[1] + f[4] / 2, (f[2] + f[3]) / 2)
		local wide = math.sqrt((rx - lx) ^ 2 + (ry - ly) ^ 2)
		draw(s.strokes[#SHARK + i], ax, ay, bx, by, PhaseSpirit.BACK_Z - 0.1, wide, math.min(FILL * s.solid, 0.82) * fade * reach(f[1]) * (0.7 + 0.3 * (f[1] + 8.4) / 17), true)
	end
	local rim = #SHARK_RIM
	for h, halo in HALO do
		local function around(i: number): (number, number)
			local p = SHARK_RIM[(i - 1) % rim + 1]
			-- It breathes, in a slow wave from nose to tail.
			local out = SHARK_BAND * (h - 0.5) * (0.85 + 0.2 * math.sin(s.time * 5 + p[1] * 0.6))
			return bend(FLAT, p[1] + p[3] * out, p[2] + p[4] * out)
		end
		local ax, ay = around(1)
		for i = 1, rim do
			local bx, by = around(i + 1)
			draw(
				s.strokes[#SHARK + #SHARK_FILL + (h - 1) * rim + i],
				ax, ay, bx, by,
				PhaseSpirit.BACK_Z - 0.1,
				SHARK_BAND * SHARK_SIZE,
				1.7 * halo[2] * s.density * fade * reach(SHARK_RIM[i][1]),
				true
			)
			ax, ay = bx, by
		end
	end
	s.eyeX, s.eyeY = bend(FLAT, 7.15, 2.27)
	s.eyeAlpha = fade * reach(7.15)
end

-- Slides from behind the ride to in front of it: a jump would tear the body apart on screen.
local function depthOf(near: number): number
	local k = (math.clamp(near * 1.2, -1, 1) + 1) / 2
	return PhaseSpirit.BACK_Z + (FRONT_Z - PhaseSpirit.BACK_Z) * k
end

local function drawDragon(s: State)
	local out = smooth(s.appear)
	local gone = smooth(s.leave)
	local fade = smooth(s.appear * 2.5) * (1 - smooth((s.leave - 0.3) / 0.7))
	local ahead = BODY_FRONT * (0.1 + 0.9 * out) + 13 * s.leave * s.leave
	local lift = BODY_LIFT + 3.5 * gone
	local length = BODY_LENGTH
	local turn = 2 * math.pi / COIL_LENGTH
	-- Along the body: place, height and depth. The neck is held steadier than the coils.
	local function body(d: number): (number, number, number)
		local swing = 0.35 + 0.65 * smooth(d / 8)
		local a = turn * d - s.time * COIL_SPEED
		return ahead - d, lift + 0.9 * (1 - smooth(d / 8)) + COIL * swing * (1 - 0.7 * gone) * math.sin(a), math.cos(a)
	end
	local function edge(d: number, off: number): (number, number, number)
		local x, y, depth = body(d)
		local x1, y1 = body(d - 0.2)
		local x2, y2 = body(d + 0.2)
		local tx, ty = x1 - x2, y1 - y2
		local m = math.sqrt(tx * tx + ty * ty)
		local px, py = place(s, x - ty / m * off, y + tx / m * off)
		return px, py, depth
	end
	local function half(u: number): number
		-- Slim neck, full chest, then a long taper.
		return BODY_HALF * (0.75 + 0.25 * smooth(u / 0.15)) * (1 - 0.92 * smooth((u - 0.25) / 0.75))
	end
	-- It takes shape from the neck back, and the tail goes first when it leaves.
	local function seen(u: number): number
		return fade * smooth((s.appear * 1.35 - u) / 0.35) * (1 - 0.45 * u) * (1 - smooth((u - 1 + 1.3 * gone) / 0.3))
	end
	local n = 0
	local strokes = s.strokes
	for side = 1, -1, -2 do
		local ax, ay, az = edge(0, half(0) * side)
		for i = 1, BODY do
			local u = i / BODY
			local bx, by, bz = edge(u * length, half(u) * side)
			local near = (az + bz) / 2
			n += 1
			draw(
				strokes[n],
				ax, ay, bx, by,
				depthOf(near),
				0.24 * (1 - 0.45 * u),
				seen(u) * (0.72 + 0.28 * near)
			)
			ax, ay, az = bx, by, bz
		end
	end
	for i = 1, BODY do
		local u0, u1 = (i - 1) / BODY, i / BODY
		local ax, ay, az = edge(u0 * length, 0)
		local bx, by, bz = edge(u1 * length, 0)
		local near = (az + bz) / 2
		n += 1
		draw(
			strokes[n],
			ax, ay, bx, by,
			depthOf(near) - 0.1,
			2 * half((u0 + u1) / 2),
			-- Fainter in front of the ride, so you can still see it.
			seen(u1) * math.min(FILL * s.solid, 0.6) * (1.05 - 0.25 * near),
			true
		)
	end
	for i = 1, FINS do
		local u = (i - 0.5) / FINS * 0.92 + 0.02
		local h = half(u)
		local ax, ay, z = edge(u * length, h)
		local bx, by = edge(u * length + 0.8, h + 0.75 * (1 - 0.6 * u))
		n += 1
		draw(strokes[n], ax, ay, bx, by, depthOf(z), 0.2 * (1 - 0.4 * u), seen(u) * (0.75 + 0.25 * z))
	end
	-- The head points the way the neck does, levelled out a little.
	local hx, hy = body(0)
	local h1x, h1y = body(0.6)
	local tilt = math.atan2(hy - h1y, hx - h1x) * 0.6
	local c, sn = math.cos(tilt), math.sin(tilt)
	local function onHead(x: number, y: number): (number, number)
		x, y = x * HEAD_SIZE, y * HEAD_SIZE
		return place(s, hx + x * c - y * sn, hy + x * sn + y * c)
	end
	-- Whiskers stream back from the nose.
	for w = 0, 1 do
		local ax, ay = onHead(2.35, 0.3)
		for i = 1, WHISKER do
			local u = i / WHISKER
			local y = 0.3 + (if w == 0 then 1.5 else -1.3) * math.sin(u * 1.9) + 0.45 * u * math.sin(s.time * 8 - u * 5 + w * 2)
			local bx, by = onHead(2.35 - 6.2 * u + 1.1 * math.sin(u * math.pi), y)
			n += 1
			draw(strokes[n], ax, ay, bx, by, FRONT_Z, 0.17 * (1 - 0.7 * u), fade * (0.95 - 0.7 * u))
			ax, ay = bx, by
		end
	end
	local open = 0.28 * out * (1 - gone)
	local jc, js = math.cos(-open), math.sin(-open)
	local function jaw(x: number, y: number): (number, number)
		local k = math.clamp((x + 0.7) / 1.3, 0, 1)
		return x + (x * jc - y * js - x) * k, y + (x * js + y * jc - y) * k
	end
	for _, l in DRAGON_HEAD do
		local ax, ay, bx, by = l.ax, l.ay, l.bx, l.by
		if l.jaw then
			ax, ay = jaw(ax, ay)
			bx, by = jaw(bx, by)
		end
		ax, ay = onHead(ax, ay)
		bx, by = onHead(bx, by)
		n += 1
		draw(strokes[n], ax, ay, bx, by, FRONT_Z, l.w * 1.6, l.a * fade)
	end
	for _, f in HEAD_FILL do
		local ax, ay = onHead(f[1], f[2])
		local bx, by = onHead(f[1], f[3])
		n += 1
		draw(strokes[n], ax, ay, bx, by, FRONT_Z - 0.1, 0.5 * HEAD_SIZE, math.min(FILL * s.solid, 0.6) * 0.9 * fade, true)
	end
	for h, halo in HALO do
		for i = 1, BODY // 2 do
			local u0, u1 = (i - 1) * 2 / BODY, i * 2 / BODY
			local ax, ay = edge(u0 * length, 0)
			local bx, by = edge(u1 * length, 0)
			local reachOut = halo[1] * (0.8 + 0.3 * math.sin(s.time * 5 - u0 * 14 + h)) * (1 - 0.5 * u0)
			n += 1
			draw(strokes[n], ax, ay, bx, by, PhaseSpirit.BACK_Z - 0.2 - 0.05 * h, 2 * (half((u0 + u1) / 2) + reachOut), halo[2] * s.density * seen(u1), true)
		end
	end
	s.eyeX, s.eyeY = onHead(0.95, 0.4)
	s.eyeAlpha = fade
end

local function drawKrampus(s: State)
	local strokes = s.strokes
	local out = smooth(s.appear)
	local fade = smooth(s.appear * 1.8) * (1 - smooth((s.leave - 0.35) / 0.65))
	-- He rears up from low behind the car; at the end he goes for whatever is in front of it.
	local surge = -5 * (1 - out) + 9 * smooth(s.leave)
	local sink = -7 * (1 - out) - 3.5 * s.leave * s.leave + 0.35 * math.sin(s.time * 3.2)
	local sway = 0.05 * math.sin(s.time * 3.2 - 0.8)

	-- His front half is stiff, or his face would warp over every bump; the smoke behind bends
	-- along the path. This is the frame the stiff half stands in.
	local ox, oy = place(s, 1 + surge, 0)
	local fx, fy = place(s, 7 + surge, 0)
	local kx, ky = place(s, -7 + surge, 0)
	local dx, dy = fx - kx, fy - ky
	local m = math.max(math.sqrt(dx * dx + dy * dy), 1e-4)
	dx, dy = dx / m, dy / m
	local function at(x: number, y: number, stiff: boolean?): (number, number)
		x, y = x * KRAMPUS_SIZE, (y - GROUND) * KRAMPUS_SIZE + GROUND + sink
		local rx, ry = ox + dx * (x - 1) - dy * y * s.side, oy + dy * (x - 1) + dx * y * s.side
		local soft = if stiff then 0 else smooth((1 - x) / 6)
		if soft <= 0 then
			return rx, ry
		end
		local bx, by = place(s, x + surge, y)
		return rx + (bx - rx) * soft, ry + (by - ry) * soft
	end
	-- Smoke ripples more the further back it is, and streams out longer on the way out.
	local function smoke(x: number, y: number): (number, number)
		local back = math.clamp((1 - x) / 18, 0, 1)
		local wave = math.sin(s.time * 8 + x * 0.5)
		return at(x - 3 * back * s.leave, y + 0.9 * back * wave + 0.25 * back * math.sin(s.time * 13 + x * 1.3 + y))
	end
	local tilt = -0.2 + sway - 0.12 * (1 - out) * 2 - 0.15 * s.leave
	local tc, ts = math.cos(tilt), math.sin(tilt)
	local function skull(x: number, y: number): (number, number)
		x, y = x * SKULL, y * SKULL
		return at(NECK_X + x * tc - y * ts, NECK_Y + x * ts + y * tc, true)
	end
	-- He breathes through his teeth, and roars as he strikes.
	local open = 0.24 + 0.07 * math.sin(s.time * 5) + 0.3 * smooth(s.leave * 3)
	local jc, js = math.cos(-open), math.sin(-open)
	local function jaw(x: number, y: number): (number, number)
		local k = math.clamp((x + 0.3) / 1.2, 0, 1)
		local rx, ry = x - 0.2, y + 1.1
		return x + (0.2 + rx * jc - ry * js - x) * k, y + (-1.1 + rx * js + ry * jc - y) * k
	end
	-- The skull comes first, then the smoke gathers behind it. The far end is always thin.
	local function reach(x: number): number
		return smooth((s.appear * 1.5 - (4 - x) / 21) / 0.35) * (1 - 0.85 * smooth((-6 - x) / 11))
	end

	local solid = math.min(FILL * s.solid, 0.82)
	local n = 0
	for _, l in KRAMPUS.body do
		local ax, ay = smoke(l.ax, l.ay)
		local bx, by = smoke(l.bx, l.by)
		n += 1
		local glow = if l.tint == "accent" then 0.75 + 0.25 * math.sin(s.time * 6 + l.ax) else 1
		draw(strokes[n], ax, ay, bx, by, PhaseSpirit.BACK_Z, l.w * 1.6, l.a * fade * reach(l.ax) * glow)
	end
	for _, l in KRAMPUS.head do
		local ax, ay, bx, by = l.ax, l.ay, l.bx, l.by
		if l.jaw then
			ax, ay = jaw(ax, ay)
			bx, by = jaw(bx, by)
		end
		ax, ay = skull(ax, ay)
		bx, by = skull(bx, by)
		n += 1
		if l.tint == "fill" then
			draw(strokes[n], ax, ay, bx, by, PhaseSpirit.BACK_Z, l.w * 1.6 * KRAMPUS_SIZE, solid * fade, true)
		else
			draw(strokes[n], ax, ay, bx, by, PhaseSpirit.BACK_Z + 0.1, l.w * 1.6, l.a * fade)
		end
	end
	local function strip(f: { number }, move: (number, number) -> (number, number), z: number, alpha: number)
		local ax, ay = move(f[1], f[2])
		local bx, by = move(f[1], f[3])
		local lx, ly = move(f[1] - f[4] / 2, (f[2] + f[3]) / 2)
		local rx, ry = move(f[1] + f[4] / 2, (f[2] + f[3]) / 2)
		n += 1
		draw(strokes[n], ax, ay, bx, by, z, math.sqrt((rx - lx) ^ 2 + (ry - ly) ^ 2), alpha, true)
	end
	for _, f in KRAMPUS_BODY do
		strip(f, smoke, PhaseSpirit.BACK_Z - 0.1, solid * fade * reach(f[1]))
	end
	for _, f in KRAMPUS_HEAD_FILL do
		strip(f, skull, PhaseSpirit.BACK_Z + 0.05, solid * fade)
	end

	-- Arms. They come down over the car as he rises, open and close while he rides, then go up
	-- once more and rake through the air in front.
	local rear, rake = smooth(s.leave / 0.4), smooth((s.leave - 0.25) / 0.75)
	for arm = 1, 2 do
		local near = arm == 1
		local beat = s.time * 3.2 + (if near then 0 else 1.9)
		local z = PhaseSpirit.BACK_Z + (if near then 0.2 else -0.2)
		local see = fade * (if near then 1 else 0.6) * smooth((s.appear - 0.1) / 0.5)
		local up = 0.9 * (1 - out) + 0.4 * rear - 0.95 * rake
		local a1 = (if near then -0.62 else 0.2) + 0.1 * math.sin(beat) + up
		local a2 = a1 + (if near then 0.42 else 0.35) + 0.14 * math.sin(beat + 0.7) + 0.35 * up
		local sx, sy = if near then 1.2 else 2.4, if near then 6.2 else 6.8
		local ex, ey = sx + ARM_LONG * math.cos(a1), sy + ARM_LONG * math.sin(a1)
		local wx, wy = ex + FOREARM_LONG * math.cos(a2), ey + FOREARM_LONG * math.sin(a2)
		-- Thick at the shoulder, knotted at the elbow, thin at the wrist.
		local function limb(x0: number, y0: number, x1: number, y1: number, h0: number, h1: number)
			local lx, ly = x1 - x0, y1 - y0
			local size = math.sqrt(lx * lx + ly * ly)
			local px, py = -ly / size, lx / size
			for side = 1, -1, -2 do
				local ax, ay = at(x0 + px * h0 * side, y0 + py * h0 * side)
				for i = 1, EDGE do
					local u = i / EDGE
					local h = (h0 + (h1 - h0) * u + 0.2 * math.sin(math.pi * u)) * side
					local bx, by = at(x0 + lx * u + px * h, y0 + ly * u + py * h)
					n += 1
					draw(strokes[n], ax, ay, bx, by, z, 0.27, 0.92 * see)
					ax, ay = bx, by
				end
			end
		end
		limb(sx, sy, ex, ey, 1.15, 0.65)
		limb(ex, ey, wx, wy, 0.72, 0.42)
		local claws = n + FINGERS * (FINGER - 1)
		for f = 1, FINGERS do
			-- Spread like a rake, each one hooked down at the end.
			local a = a2 + 0.55 - 0.36 * (f - 1) + 0.08 * math.sin(beat * 1.7 + f)
			local curl = 0.5 + 0.14 * math.sin(beat + 0.4 * f) - 0.25 * rear
			local long = if f == FINGERS then 0.95 else 1.3
			local px, py = wx, wy
			for j = 1, FINGER do
				local qx, qy = px + long * math.cos(a), py + long * math.sin(a)
				local ax, ay = at(px, py)
				local bx, by = at(qx, qy)
				if j < FINGER then
					n += 1
					draw(strokes[n], ax, ay, bx, by, z, 0.36 - 0.04 * j, 0.95 * see)
				else
					claws += 1
					draw(strokes[claws], ax, ay, bx, by, z, 0.26, see)
				end
				px, py = qx, qy
				a -= curl
			end
		end
		n = claws
		for half = 1, 2 do
			local ax, ay = at(if half == 1 then sx else ex, if half == 1 then sy else ey)
			local bx, by = at(if half == 1 then ex else wx, if half == 1 then ey else wy)
			n += 1
			draw(strokes[n], ax, ay, bx, by, z - 0.05, (if half == 1 then 1.9 else 1.2) * KRAMPUS_SIZE, solid * see, true)
		end
		-- A broken chain flies back from the wrist: links face on, then edge on.
		local ax, ay = at(wx, wy)
		local far = 0
		for i = 1, CHAIN_LINKS do
			local u = i / CHAIN_LINKS
			far += 1.45
			local bx, by = at(
				wx - far * (0.8 + 0.2 * u),
				wy - 1.5 * math.sin(u * 2.6) + (0.25 + 1.5 * u) * math.sin(s.time * 9 - u * 6 + arm * 2.2)
			)
			n += 1
			draw(strokes[n], ax, ay, bx, by, z + 0.05, if i % 2 == 0 then 0.2 else 0.52, see * (0.9 - 0.55 * u), i % 2 == 1)
			ax, ay = bx, by
		end
	end

	-- The claw marks: they open from the top down, hang there and burn out.
	for _, mark in SLASHES do
		local ax, ay = 0, 0
		for i = 0, SLASH_STROKES do
			local u = i / SLASH_STROKES
			-- Bowed forwards, like the arm that made them.
			local x = mark[1] + 2.4 * math.sin(u * 2.4) - 3.4 * u
			local bx, by = at(x, mark[2] - 10.5 * mark[3] * u)
			if i > 0 then
				local lit = smooth((s.leave - 0.3 - 0.3 * u) / 0.2) * (1 - smooth((s.leave - 0.72) / 0.28))
				n += 1
				draw(strokes[n], ax, ay, bx, by, PhaseSpirit.BACK_Z + 0.4, 0.08 + 0.62 * math.sin(math.pi * (i - 0.5) / SLASH_STROKES), lit)
			end
			ax, ay = bx, by
		end
	end

	-- Snow driving past, level with the way he rides. It wraps round, faded out at the ends.
	for i = 1, SNOW do
		local r1, r2, r3 = (i * 0.61803) % 1, (i * 0.7549) % 1, (i * 0.5698) % 1
		local x = (0.5 - (r1 + s.time * (0.75 + 0.7 * r3)) % 1) * SNOW_WIDE
		local y = (r2 - s.time * (0.12 + 0.12 * r1)) % 1 * SNOW_HIGH - 1
		local edge = smooth((SNOW_WIDE / 2 - math.abs(x)) / 6) * smooth(math.min(y + 1, SNOW_HIGH - 1 - y) / 2.5)
		-- Straight out from the ride: laid along the path, the far end would swing about.
		local cx, cy = s.trailX[1] + x * s.side, s.trailY[1] + y + 0.5 * math.sin(s.time * 4 + i)
		local long = 0.5 + 1.3 * r3
		n += 1
		draw(strokes[n], cx - dx * long, cy - dy * long + 0.12 * long, cx + dx * long, cy + dy * long - 0.12 * long, PhaseSpirit.BACK_Z - 0.4 + 0.7 * r2, 0.08 + 0.1 * r3, fade * edge * (0.35 + 0.45 * r3))
	end

	for h in KRAMPUS_HALO do
		local function band(rim: Rim)
			local function around(i: number): (number, number)
				local p = rim[i]
				local far = 2 * SHARK_BAND * (h - 0.5) * (0.9 + 0.25 * math.sin(s.time * 5 + p[1] * 0.6))
				return smoke(p[1] + p[3] * far, p[2] + p[4] * far)
			end
			local ax, ay = around(1)
			for i = 2, #rim do
				local bx, by = around(i)
				n += 1
				draw(strokes[n], ax, ay, bx, by, PhaseSpirit.BACK_Z - 0.1, 2 * SHARK_BAND * KRAMPUS_SIZE, 1.7 * KRAMPUS_HALO[h] * s.density * fade * reach(rim[i][1]), true)
				ax, ay = bx, by
			end
		end
		band(KRAMPUS_BACK_RIM)
		band(KRAMPUS_FRONT_RIM)
	end
	s.eyeX, s.eyeY = skull(1.7, 0.5)
	s.eyeAlpha = smooth(s.appear * 2.6) * (1 - smooth((s.leave - 0.35) / 0.65)) -- the eye is the first thing you see
end

-- Call every frame, phasing or not: the spirit needs to know the way the ride came.
function PhaseSpirit.step(s: State, x: number, y: number, phasing: boolean, dt: number)
	track(s, x, y, dt)
	s.time += dt
	if phasing then
		if s.leave > 0 then
			-- A new phase (or one that starts while the last spirit is still leaving).
			s.leave = 0
			s.appear = 0
			s.side = if s.headX >= 0 then 1 else -1
		end
		s.appear = math.min(1, s.appear + dt / PhaseSpirit.APPEAR)
	elseif s.appear > 0 then
		s.leave = math.min(1, s.leave + dt / PhaseSpirit.LEAVE)
		if s.leave >= 1 then
			s.appear = 0
		end
	end
	s.shown = s.appear > 0
	if not s.shown then
		return
	end
	layOut(s)
	if s.kind == "shark" then
		drawShark(s)
	elseif s.kind == "krampus" then
		drawKrampus(s)
	else
		drawDragon(s)
	end
end

return PhaseSpirit
