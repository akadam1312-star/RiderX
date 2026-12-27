--!strict
-- Level 1 is the tutorial: boards along the track teach riding, flipping and phase with
-- moving pictures (shared/LessonArt). Short, and nobody can lose it: a crash only sets you
-- back to a checkpoint, and at the spikes the ride waits until you phase. Units are studs;
-- x runs to the right, y is up. Curves are quadratic Beziers flattened into short segments.

local Types = require("../Types")

type Piece = { Types.Vec2 }

local CURVE_STEPS = 12

local Builder = {}

local function newPiece(x: number, y: number): Piece
	return { { x = x, y = y } }
end

local function last(piece: Piece): Types.Vec2
	return piece[#piece]
end

-- Straight line to (x, y).
function Builder.line(piece: Piece, x: number, y: number)
	table.insert(piece, { x = x, y = y })
end

-- Gentle rolling bumps from the current point to x (stays at the same base height).
-- Kept low enough that the bike stays on the ground at riding speed.
function Builder.waves(piece: Piece, x: number, count: number, amplitude: number)
	local p0 = last(piece)
	local steps = count * 12
	for i = 1, steps do
		local t = i / steps
		table.insert(piece, {
			x = p0.x + (x - p0.x) * t,
			-- (1 - cos) bumps start and end flat, so there's no lip where they meet a line.
			y = p0.y + amplitude * (1 - math.cos(t * count * 2 * math.pi)) / 2,
		})
	end
end

-- Smooth curve to (x, y), bending toward the control point (cx, cy).
function Builder.curve(piece: Piece, cx: number, cy: number, x: number, y: number)
	local p0 = last(piece)
	for i = 1, CURVE_STEPS do
		local t = i / CURVE_STEPS
		local u = 1 - t
		table.insert(piece, {
			x = u * u * p0.x + 2 * u * t * cx + t * t * x,
			y = u * u * p0.y + 2 * u * t * cy + t * t * y,
		})
	end
end

local function spikeRow(firstX: number, count: number, baseY: number, into: { Types.SpikeDef })
	for i = 0, count - 1 do
		table.insert(into, { x = firstX + i * 6, y = baseY, w = 6, h = 4 })
	end
end

-- Swell size: tall enough to see and feel, long enough that the bike stays on the
-- ground at top speed (curvature * speed^2 must stay below gravity).
local SWELL_HEIGHT = 8
local SWELL_LENGTH = 140

-- The slope behind the start keeps a bike that rolls backwards on the track. Then a rolling
-- runway into the first kicker (time to read the first tips). There are no gaps anywhere:
-- someone too slow to jump rolls down the back of the kicker.
local road = newPiece(-90, 24)
Builder.curve(road, -60, 0, -30, 0)
Builder.line(road, 0, 0)
Builder.waves(road, 2 * SWELL_LENGTH, 2, SWELL_HEIGHT)
Builder.line(road, 300, 0)
Builder.curve(road, 328, 0, 345, 12)
Builder.line(road, 400, 0)

-- Flat to the spikes, so there's nothing to do but phase. A low swell after them, that you
-- stay down on at phase speed.
Builder.line(road, 750, 0)
Builder.waves(road, 750 + SWELL_LENGTH, 1, SWELL_HEIGHT / 2)

-- The big jump, with a long way to come down on, and the finish.
Builder.line(road, 930, 0)
Builder.curve(road, 980, 0, 1020, 26)
Builder.line(road, 1110, 0)
Builder.line(road, 1480, 0)

local spikes: { Types.SpikeDef } = {}
spikeRow(705, 3, 0, spikes)

local pieces: { Piece } = { road }

-- Ground height at x from the polylines (for placing shards on the riding line).
local function groundY(x: number): number
	for _, piece in pieces do
		for i = 1, #piece - 1 do
			local a, b = piece[i], piece[i + 1]
			if x >= a.x and x <= b.x then
				return a.y + (b.y - a.y) * (x - a.x) / (b.x - a.x)
			end
		end
	end
	error(`no ground at {x}`)
end

local shards: { Types.Vec2 } = {}
for _, x in { 100, 540, 790, 910, 1290 } do
	table.insert(shards, { x = x, y = groundY(x) + 1.5 })
end

local level: Types.LevelDef = {
	id = "tutorial",
	name = "Tutorial",
	startX = 0,
	pieces = pieces,
	spikes = spikes,
	shards = shards,
	givers = {
		{ x = 580, y = groundY(580) + 1.5 },
		{ x = 860, y = groundY(860) + 1.5 },
	},
	finishX = 1340,
	killY = -140,
	-- One thing at a time, shown before it's needed and for as long as it matters. The picture
	-- does the talking: just a title, no sentences (adam's wish).
	lessons = {
		{ picture = "go", x0 = -100, x1 = 119, title = "HOLD TO RIDE" },
		{ picture = "flip", x0 = 175, x1 = 439, title = "HOLD IN THE AIR TO FLIP" },
		{ picture = "phase", x0 = 495, x1 = 729, title = "PHASE THROUGH SPIKES" },
		{ picture = "fast", x0 = 785, x1 = 905, title = "PHASE MAKES YOU FAST" },
		{ picture = "points", x0 = 961, x1 = 1220, title = "FLIPS SCORE POINTS" },
	},
	cues = { { x0 = 600, x1 = 690, text = "PRESS SPACE" } },
	checkpoints = { 490, 760 },
	-- The first jump, flat out with one flip, as tests/Tutorial.spec rides it.
	poses = {
		{ x = 347.5, y = 14.3, angle = 0.66, hold = true, text = "HOLD" },
		{ x = 360.1, y = 20.1, angle = 1.97, hold = true },
		{ x = 372.8, y = 23.6, angle = 3.64, hold = true },
		{ x = 385.5, y = 24.9, angle = 5.3, hold = true },
		{ x = 401.3, y = 23.4, angle = 6.28, hold = false, text = "LET GO" },
		{ x = 423.4, y = 15.6, angle = 6.28, hold = false },
	},
	crashTips = {
		["Bad landing"] = { text = "Let go before you land" },
		Spiked = { text = "Press SPACE on the glowing track", touchText = "Tap PHASE on the glowing track" },
	},
}

return level
