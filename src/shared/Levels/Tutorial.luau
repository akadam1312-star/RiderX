--!strict
-- Level 1 is the tutorial: boards along the track teach riding, flipping,
-- landing and phase with moving pictures (shared/LessonArt). Original layout: curved kickers, a big drop, a long launch, and
-- three spike floors that need phase. Units are studs; x runs to the
-- right, y is up. Curves are quadratic Beziers flattened into short segments.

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

-- Rolling runway into the first kicker (time to read the first tips).
local p1 = newPiece(-40, 0)
Builder.line(p1, 0, 0)
Builder.waves(p1, 2 * SWELL_LENGTH, 2, SWELL_HEIGHT)
Builder.line(p1, 300, 0)
Builder.curve(p1, 328, 0, 345, 12)

-- Landing, rolling stretch, first spike floor, then the long hill.
local p2 = newPiece(390, 20)
Builder.curve(p2, 418, 2, 460, 0)
Builder.waves(p2, 460 + 2 * SWELL_LENGTH, 2, SWELL_HEIGHT)
Builder.line(p2, 890, 0)
Builder.curve(p2, 940, 0, 980, 28)

-- Big drop, rolling stretch, second spike floor, small kicker.
local p3 = newPiece(1090, 20)
Builder.curve(p3, 1130, -20, 1180, -20)
Builder.waves(p3, 1180 + 2 * SWELL_LENGTH, 2, SWELL_HEIGHT)
Builder.line(p3, 1710, -20)
Builder.curve(p3, 1740, -20, 1755, -8)

-- Long landing and valley into the big launch.
local p4 = newPiece(1810, -10)
Builder.curve(p4, 1850, -50, 1920, -52)
Builder.line(p4, 2000, -52)
Builder.curve(p4, 2040, -52, 2060, -32)

-- Final landing, last spikes, finish.
local p5 = newPiece(2110, -24)
Builder.curve(p5, 2155, -72, 2210, -72)
Builder.line(p5, 2380, -72)

local spikes: { Types.SpikeDef } = {}
spikeRow(820, 3, 0, spikes)
spikeRow(1540, 6, -20, spikes)
spikeRow(2310, 3, -72, spikes)

local pieces: { Piece } = { p1, p2, p3, p4, p5 }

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
for _, x in { 100, 600, 1300, 1700, 2200 } do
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
		{ x = 690, y = groundY(690) + 1.5 },
		{ x = 1440, y = groundY(1440) + 1.5 },
		{ x = 2235, y = -70.5 },
	},
	finishX = 2350,
	killY = -140,
	-- One thing at a time, shown before it's needed and for as long as it matters. Keep the
	-- words few: the bike covers 90 studs a second.
	lessons = {
		{
			picture = "go",
			x0 = -100,
			x1 = 119,
			title = "HOLD TO RIDE",
			text = "Hold left click. Let go to slow down.",
			touchText = "Hold the screen. Let go to slow down.",
		},
		{
			picture = "flip",
			x0 = 175,
			x1 = 439,
			title = "HOLD IN THE AIR TO FLIP",
			text = "Let go before you land.",
		},
		{
			picture = "land",
			x0 = 495,
			x1 = 584,
			title = "LAND ON BOTH WHEELS",
			text = "Any other way and you crash.",
		},
		{
			picture = "phase",
			x0 = 640,
			x1 = 844,
			title = "SPIKES! PRESS SPACE",
			touchTitle = "SPIKES! TAP PHASE",
			text = "Phase takes you right through them.",
		},
		{
			picture = "fast",
			x0 = 900,
			x1 = 1184,
			title = "PHASE MAKES YOU FAST",
			text = "Fast means a bigger jump. Try 2 flips!",
		},
		{
			picture = "block",
			x0 = 1240,
			x1 = 1384,
			title = "FILL THE PHASE BAR",
			text = "Riding fills it. [Giver] blocks fill it at once.",
		},
		{
			picture = "phase",
			x0 = 1440,
			x1 = 1584,
			title = "SPIKES! PRESS SPACE",
			touchTitle = "SPIKES! TAP PHASE",
			text = "It only works when the bar is full.",
		},
		{
			picture = "points",
			x0 = 1640,
			x1 = 2004,
			title = "FLIPS SCORE POINTS",
			text = "Land flat and they count double.",
		},
		{
			picture = "finish",
			x0 = 2060,
			x1 = 2400,
			title = "LAST SPIKES! PRESS SPACE",
			touchTitle = "LAST SPIKES! TAP PHASE",
			text = "The finish is right behind them.",
		},
	},
	-- Phasing anywhere on these gets you through the spikes after them (tests/Tutorial.spec).
	cues = {
		{ x0 = 700, x1 = 795, text = "PRESS SPACE", touchText = "TAP PHASE" },
		{ x0 = 1450, x1 = 1520, text = "PRESS SPACE", touchText = "TAP PHASE" },
		{ x0 = 2240, x1 = 2290, text = "PRESS SPACE", touchText = "TAP PHASE" },
	},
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
		["Bad landing"] = { text = "Let go of the click in the air, so you come down on both wheels", touchText = "Take your finger off in the air, so you come down on both wheels" },
		Spiked = { text = "Press SPACE on the glowing track before the spikes", touchText = "Tap PHASE on the glowing track before the spikes" },
		["Hit the edge"] = { text = "Too slow! Hold all the way up the ramp" },
		Fell = { text = "Too slow! Hold all the way up the ramp" },
	},
}

return level
