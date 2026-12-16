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

-- Runway into the first kicker.
local p1 = newPiece(-40, 0)
Builder.line(p1, 50, 0)
Builder.curve(p1, 78, 0, 95, 12)

-- Landing, first spike floor, then the long hill.
local p2 = newPiece(140, 20)
Builder.curve(p2, 168, 2, 210, 0)
Builder.line(p2, 360, 0)
Builder.curve(p2, 410, 0, 450, 28)

-- Big drop, second spike floor, small kicker.
local p3 = newPiece(560, 20)
Builder.curve(p3, 600, -20, 650, -20)
Builder.line(p3, 900, -20)
Builder.curve(p3, 930, -20, 945, -8)

-- Long landing and valley into the big launch.
local p4 = newPiece(1000, -10)
Builder.curve(p4, 1040, -50, 1110, -52)
Builder.line(p4, 1190, -52)
Builder.curve(p4, 1230, -52, 1250, -32)

-- Final landing, last spikes, finish.
local p5 = newPiece(1300, -24)
Builder.curve(p5, 1345, -72, 1400, -72)
Builder.line(p5, 1570, -72)

local spikes: { Types.SpikeDef } = {}
spikeRow(290, 3, 0, spikes)
spikeRow(690, 6, -20, spikes)
spikeRow(1470, 3, -72, spikes)

local level: Types.LevelDef = {
	id = "level1",
	name = "Tutorial",
	startX = 0,
	pieces = { p1, p2, p3, p4, p5 },
	spikes = spikes,
	givers = {
		{ x = 245, y = 1.5 },
		{ x = 662, y = -18.5 },
		{ x = 1440, y = -70.5 },
	},
	finishX = 1540,
	killY = -140,
	hints = {
		{ x = -100, text = "Hold LEFT CLICK to ride", touchText = "Hold the screen to ride" },
		{ x = 40, text = "In the air, keep holding to flip. Let go to stop spinning." },
		{ x = 120, text = "Land with both wheels lined up with the slope, or you crash" },
		{ x = 222, text = "Grab the teal block to fill your PHASE meter" },
		{ x = 255, text = "Press SPACE to phase through the spikes", touchText = "Tap PHASE to phase through the spikes" },
		{ x = 330, text = "Big ramp ahead: try a double flip" },
		{ x = 560, text = "Keep landing clean to build your flip chain. 3+ flips light up your wheels." },
		{ x = 640, text = "Grab the block, then phase again", touchText = "Grab the block, then tap PHASE again" },
		{ x = 760, text = "Phase gives a speed boost. The meter also fills as you ride." },
		{ x = 1000, text = "Last big launch. Watch the ground and line up your landing!" },
		{ x = 1420, text = "Phase through the last spikes to finish" },
	},
}

return level
