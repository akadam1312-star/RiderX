--!strict
-- Level 1 is the tutorial: tips along the track teach riding, flipping, landing
-- and phase. Original layout: curved kickers, a big drop, a long launch, and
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
spikeRow(2280, 3, -72, spikes)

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
		{ x = 775, y = 1.5 },
		{ x = 1510, y = -18.5 },
		{ x = 2250, y = -70.5 },
	},
	finishX = 2350,
	killY = -140,
	hints = {
		{ x = -100, text = "Hold LEFT CLICK to ride", touchText = "Hold the screen to ride" },
		{ x = 50, text = "Hold to speed up, let go to slow down. Feel the hills!" },
		{ x = 200, text = "In the air, keep holding to flip. Let go to stop spinning." },
		{ x = 350, text = "Land with both wheels lined up with the slope, or you crash" },
		{ x = 620, text = "Grab the [giver] block to fill your PHASE meter" },
		{
			x = 780,
			text = "Press SPACE to phase: you pass through spikes AND get a burst of speed",
			touchText = "Tap PHASE: you pass through spikes AND get a burst of speed",
		},
		{ x = 860, text = "Feel that speed? Carry it up the big ramp and try a double flip" },
		{ x = 1140, text = "Keep landing clean to build your flip chain" },
		{
			x = 1420,
			text = "Grab the block and phase again. You need the speed for what comes next",
			touchText = "Grab the block and tap PHASE again. You need the speed for what comes next",
		},
		{ x = 1590, text = "Phasing = speed. Phase before big jumps. The meter also fills as you ride." },
		{ x = 1810, text = "Last big launch. Watch the ground and line up your landing!" },
		{ x = 2210, text = "Phase through the last spikes to finish" },
	},
}

return level
