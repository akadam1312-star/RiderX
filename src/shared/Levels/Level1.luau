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

-- Rolling runway into the first kicker (time to read the first tips).
local p1 = newPiece(-40, 0)
Builder.line(p1, 0, 0)
Builder.waves(p1, 160, 2, 2)
Builder.line(p1, 180, 0)
Builder.curve(p1, 208, 0, 225, 12)

-- Landing, rolling stretch, first spike floor, then the long hill.
local p2 = newPiece(270, 20)
Builder.curve(p2, 298, 2, 340, 0)
Builder.waves(p2, 500, 2, 2)
Builder.line(p2, 650, 0)
Builder.curve(p2, 700, 0, 740, 28)

-- Big drop, rolling stretch, second spike floor, small kicker.
local p3 = newPiece(850, 20)
Builder.curve(p3, 890, -20, 940, -20)
Builder.waves(p3, 1100, 2, 2)
Builder.line(p3, 1350, -20)
Builder.curve(p3, 1380, -20, 1395, -8)

-- Long landing and valley into the big launch.
local p4 = newPiece(1450, -10)
Builder.curve(p4, 1490, -50, 1560, -52)
Builder.line(p4, 1640, -52)
Builder.curve(p4, 1680, -52, 1700, -32)

-- Final landing, last spikes, finish.
local p5 = newPiece(1750, -24)
Builder.curve(p5, 1795, -72, 1850, -72)
Builder.line(p5, 2020, -72)

local spikes: { Types.SpikeDef } = {}
spikeRow(580, 3, 0, spikes)
spikeRow(1180, 6, -20, spikes)
spikeRow(1920, 3, -72, spikes)

local level: Types.LevelDef = {
	id = "level1",
	name = "Tutorial",
	startX = 0,
	pieces = { p1, p2, p3, p4, p5 },
	spikes = spikes,
	givers = {
		{ x = 535, y = 1.5 },
		{ x = 1150, y = -18.5 },
		{ x = 1890, y = -70.5 },
	},
	finishX = 1990,
	killY = -140,
	hints = {
		{ x = -100, text = "Hold LEFT CLICK to ride", touchText = "Hold the screen to ride" },
		{ x = 80, text = "In the air, keep holding to flip. Let go to stop spinning." },
		{ x = 230, text = "Land with both wheels lined up with the slope, or you crash" },
		{ x = 380, text = "Grab the teal block to fill your PHASE meter" },
		{ x = 540, text = "Press SPACE to phase through the spikes", touchText = "Tap PHASE to phase through the spikes" },
		{ x = 620, text = "Big ramp ahead: try a double flip" },
		{ x = 900, text = "Keep landing clean to build your flip chain. 3+ flips light up your wheels." },
		{ x = 1060, text = "Grab the block, then phase again", touchText = "Grab the block, then tap PHASE again" },
		{ x = 1230, text = "Phase gives a speed boost. The meter also fills as you ride." },
		{ x = 1450, text = "Last big launch. Watch the ground and line up your landing!" },
		{ x = 1850, text = "Phase through the last spikes to finish" },
	},
}

return level
