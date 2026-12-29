--!strict
-- The light a ride leaves behind it, as threads. Every ride leaves three plain ones while it
-- phases; a legendary has a weave of its own, and so do the mythics after a perfect landing:
--  * vortex: two ribbons wound round each other.    * regent: a chain of cut diamonds.
--  * aurora: a peacock's train, waving.               * moonliner: brush strokes of moonlight.
--  * shadow: sword strokes, crossing.                 * sakura: two silk ribbons and petals.
--  * sunlance: a pulsing beam between two rays.       * grimsleigh: torn wisps of mist.
--  * riptide: the levels of a song.                   * gingerdread: a striped candy cane.
--  * cinder: licking flames and embers.               * mythics: a braid of both their fires.
--  * apogee: a comet's tail, two orbits round it.
--  * absolutezero: a row of ice crystals, standing up off the road.
--  * dunebaron: dunes with sand blowing off them.
--  * thunderhead: a cartoon bolt, and rain.
--  * medusa: a jellyfish's arms and frill.
--  * colossus: a golden frieze of pyramids.
-- All of them stay between LOW and HIGH and last no longer than LONGEST, like the plain ones:
-- they are finer, not bigger. Pure maths so it can be tested headless. client/Wake hangs one
-- Trail on each thread, client/BikeView draws the specks that come off.

local Kit = require("./SpiritKit")
local Vehicles = require("./Vehicles")

export type Color = "main" | "tip" | "second" -- second = a mythic's other fire
export type Weave =
	"flat"
	| "wave" -- up and down
	| "twist" -- the same, but it thins as it goes round the back
	| "bolt" -- straight lines between corners at random heights
	| "zigzag" -- straight lines between even corners
	| "saw" -- a long way down, a short step back up, like a bolt on a sign
	| "drift" -- wanders, never quite repeating
	| "step" -- level, then quickly to another height, like a circuit
	| "flame" -- swells and falls off sharply, never the same height twice
	| "dune" -- the same but soft, and even
	| "shard" -- up in a straight slant and down a cliff, no two the same height
	| "rope" -- a stripe on a turning rope: only its front half is seen
	| "frill" -- hangs in soft scallops, like lace
	| "stairs" -- up in level steps and down again, like the side of a pyramid
	| "pulse" -- straight, with beads of light running along it

export type Strand = {
	y: number, -- height of its middle: from the back axle, or from the ride's middle with `top`
	top: boolean?,
	half: number, -- half its own width
	weave: Weave,
	swing: number, -- how far it goes up and down
	long: number, -- studs from one wave to the next
	at: number, -- where in the wave it starts, 0..1
	-- A ribbon: filled between the weave and the same weave this much further on (0..1), or
	-- between the weave and a fixed height.
	span: number?,
	floor: number?,
	gaps: number?, -- broken into dashes: how much of each wave is left out
	life: number, -- seconds
	clear: number, -- how see-through it starts
	white: number, -- how white-hot it starts
	ends: number, -- how wide it ends, of how wide it began
	color: Color, -- what it starts as; it fades to the tip colour (`main` if it starts as that)
	detail: boolean, -- left out with low graphics
}

export type Mote = "petal" | "ember" | "grain" | "star" | "sprinkle" | "spark" | "bubble" | "splinter" | "chip"

export type Style = { strands: { Strand }, mote: Mote? }

local RideTrail = {}

-- Studs from the ride's middle; the back axle is at about 0.
RideTrail.LOW = -0.45
RideTrail.HIGH = 1.4
RideTrail.LONGEST = 0.3

local PLAIN: Style = {
	strands = {
		{ y = 0, half = 0.16, weave = "flat", swing = 0, long = 1, at = 0, life = 0.3, clear = 0.1, white = 0.65, ends = 0, color = "main", detail = false },
		{ y = 1.35, top = true, half = 0.07, weave = "flat", swing = 0, long = 1, at = 0, life = 0.24, clear = 0.3, white = 0.4, ends = 0, color = "main", detail = false },
		{ y = 0.475, half = 0.875, weave = "flat", swing = 0, long = 1, at = 0, life = 0.2, clear = 0.78, white = 0, ends = 0.35, color = "main", detail = true },
	},
}

local function strand(weave: Weave, y: number, swing: number, long: number, at: number, half: number, color: Color, white: number, clear: number, detail: boolean?): Strand
	return { y = y, half = half, weave = weave, swing = swing, long = long, at = at, life = 0.3, clear = clear, white = white, ends = 0, color = color, detail = detail == true }
end

-- A white-hot thread in a soft sleeve of colour, off the back wheel.
local function core(half: number): (Strand, Strand)
	return strand("flat", 0, 0, 1, 0, half, "main", 0.85, 0.05), strand("flat", 0, 0, 1, 0, half * 2.6, "main", 0.1, 0.62, true)
end

-- A faint sheet between two heights that the threads are drawn on.
local function sheet(low: number, high: number, color: Color, clear: number): Strand
	local s = strand("flat", (low + high) / 2, 0, 1, 0, (high - low) / 2, color, 0, clear, true)
	s.life, s.ends = 0.22, 0.4
	return s
end

local function dashed(s: Strand, gaps: number): Strand
	s.gaps = gaps
	return s
end

local THIN = 0.012 -- how narrow a ribbon gets where it turns over

local function ribbon(weave: Weave, y: number, swing: number, long: number, at: number, span: number, color: Color, white: number, clear: number, detail: boolean?): Strand
	local s = strand(weave, y, swing, long, at, THIN, color, white, clear, detail)
	s.span = span
	return s
end

-- Filled from `floor` up to the weave.
local function filled(floor: number, weave: Weave, y: number, swing: number, long: number, at: number, color: Color, white: number, clear: number, detail: boolean?): Strand
	local s = strand(weave, y, swing, long, at, THIN, color, white, clear, detail)
	s.floor = floor
	return s
end

-- It fades out at its full height, instead of thinning.
local function unworn(s: Strand): Strand
	s.ends = 0.85
	return s
end

local function style(mote: Mote?, strands: { Strand }): Style
	return { strands = strands, mote = mote }
end

local function cored(half: number, mote: Mote?, strands: { Strand }): Style
	local a, b = core(half)
	table.insert(strands, 1, b)
	table.insert(strands, 1, a)
	return style(mote, strands)
end

-- By ride id; a recolor weaves what its ride weaves, in its own colours.
RideTrail.STYLES = {
	vortex = cored(0.06, "spark", {
		strand("wave", 0.65, 0.66, 17, 0, 0.035, "main", 0.8, 0),
		strand("wave", 0.65, 0.66, 17, 0.5, 0.035, "tip", 0.7, 0),
		ribbon("wave", 0.65, 0.66, 17, 0, 0.17, "main", 0.15, 0.35),
		ribbon("wave", 0.65, 0.66, 17, 0.5, 0.17, "tip", 0.1, 0.35),
		sheet(0, 1.3, "main", 0.88),
	}),
	aurora = style("star", {
		strand("wave", 0.48, 0.18, 18, 0, 0.045, "main", 0.8, 0),
		strand("wave", 0.85, 0.18, 18, 0, 0.32, "main", 0.05, 0.62),
		strand("wave", 0.66, 0.18, 18, 0, 0.16, "main", 0.3, 0.6, true),
		strand("wave", 0.04, 0.18, 15, 0.45, 0.04, "tip", 0.6, 0.05),
		strand("wave", 0.38, 0.18, 15, 0.45, 0.32, "tip", 0, 0.66),
		sheet(-0.1, 1.35, "tip", 0.9),
	}),
	shadow = cored(0.06, "spark", {
		dashed(strand("wave", 0.65, 0.6, 26, 0, 0.045, "main", 0.9, 0), 0.12),
		dashed(strand("wave", 0.65, 0.6, 26, 0.5, 0.045, "main", 0.9, 0), 0.12),
		ribbon("wave", 0.65, 0.6, 26, 0, 0.09, "main", 0.05, 0.35),
		ribbon("wave", 0.65, 0.6, 26, 0.5, 0.09, "tip", 0.05, 0.35),
		sheet(-0.1, 1.3, "tip", 0.88),
	}),
	sunlance = style("star", {
		strand("flat", 0.5, 0, 1, 0, 0.055, "main", 0.95, 0),
		strand("pulse", 0.5, 0, 15, 0, 0.19, "main", 0.65, 0.25),
		strand("pulse", 0.5, 0, 15, 0, 0.42, "main", 0.05, 0.68, true),
		strand("flat", 1.08, 0, 1, 0, 0.035, "main", 0.6, 0.1),
		strand("flat", -0.08, 0, 1, 0, 0.035, "main", 0.6, 0.1),
		ribbon("wave", 0.5, 0.56, 20, 0, 0.5, "tip", 0, 0.68),
	}),
	riptide = style("spark", {
		filled(-0.1, "step", 0.6, 0.62, 12, 0, "tip", 0, 0.5),
		filled(-0.1, "step", 0.42, 0.45, 9, 5.3, "main", 0.05, 0.5),
		strand("step", 0.6, 0.62, 12, 0, 0.05, "main", 0.8, 0),
		strand("step", 0.42, 0.45, 9, 5.3, 0.035, "main", 0.6, 0.1, true),
		strand("flat", -0.06, 0, 1, 0, 0.05, "main", 0.7, 0.1),
		sheet(-0.1, 1.2, "tip", 0.9),
	}),
	cinder = cored(0.07, "ember", {
		filled(-0.12, "flame", 0.62, 0.74, 12, 0, "tip", 0, 0.5),
		filled(-0.1, "flame", 0.45, 0.55, 10, 3.3, "main", 0.05, 0.45),
		filled(-0.08, "flame", 0.26, 0.32, 9, 7.6, "main", 0.6, 0.35),
		dashed(strand("drift", 0.95, 0.3, 14, 0.3, 0.05, "main", 0.35, 0.1), 0.45),
	}),
	dunebaron = cored(0.05, "grain", {
		strand("dune", 0.42, 0.4, 16, 0, 0.035, "main", 0.75, 0),
		filled(-0.1, "dune", 0.42, 0.4, 16, 0, "main", 0.1, 0.45),
		filled(-0.1, "dune", 0.6, 0.5, 21, 0.4, "tip", 0, 0.6),
		dashed(strand("wave", 0.98, 0.08, 13, 0.3, 0.04, "main", 0.5, 0.05), 0.35),
		dashed(strand("wave", 1.22, 0.08, 17, 0.7, 0.03, "main", 0.4, 0.15), 0.45),
		dashed(strand("wave", 0.72, 0.1, 11, 0.1, 0.03, "tip", 0.4, 0.15, true), 0.4),
	}),
	regent = cored(0.05, nil, {
		strand("zigzag", 0.65, 0.64, 15, 0, 0.04, "main", 0.6, 0),
		strand("zigzag", 0.65, 0.64, 15, 0.5, 0.04, "main", 0.6, 0),
		ribbon("zigzag", 0.65, 0.6, 15, 0, 0.5, "main", 0, 0.68),
		ribbon("zigzag", 0.65, 0.28, 15, 0, 0.5, "tip", 0.35, 0.3),
		sheet(0.05, 1.25, "main", 0.9),
	}),
	moonliner = cored(0.04, "star", {
		ribbon("wave", 0.62, 0.6, 20, 0, 0.09, "main", 0.8, 0.05),
		ribbon("wave", 0.62, 0.66, 20, -0.05, 0.2, "main", 0, 0.62),
		ribbon("wave", 0.62, 0.42, 16, 0.4, 0.12, "tip", 0.3, 0.25),
		strand("wave", 0.62, 0.7, 20, 0.62, 0.025, "main", 0.6, 0.2),
		sheet(0, 1.25, "tip", 0.88),
	}),
	sakura = cored(0.05, "petal", {
		strand("wave", 0.65, 0.62, 18, 0, 0.03, "main", 0.85, 0),
		ribbon("wave", 0.65, 0.62, 18, 0, 0.15, "main", 0.25, 0.25),
		strand("wave", 0.65, 0.55, 18, 0.55, 0.025, "tip", 0.75, 0.05),
		ribbon("wave", 0.65, 0.55, 18, 0.55, 0.15, "tip", 0.1, 0.35),
		sheet(0, 1.25, "main", 0.89),
	}),
	apogee = style("star", {
		strand("flat", 0.5, 0, 1, 0, 0.07, "main", 0.95, 0),
		strand("flat", 0.76, 0, 1, 0, 0.2, "main", 0.25, 0.3),
		strand("flat", 0.24, 0, 1, 0, 0.2, "tip", 0.15, 0.3),
		strand("twist", 0.5, 0.82, 19, 0, 0.05, "main", 0.75, 0),
		strand("twist", 0.5, 0.82, 19, 0.5, 0.05, "tip", 0.65, 0),
		strand("flat", 0.5, 0, 1, 0, 0.72, "main", 0, 0.82, true),
	}),
	medusa = style("bubble", {
		filled(1.34, "frill", 0.98, 0.24, 15, 0, "main", 0.12, 0.35),
		strand("frill", 0.98, 0.24, 15, 0, 0.035, "main", 0.85, 0),
		ribbon("wave", 0.62, 0.42, 24, 0.2, 0.13, "main", 0.35, 0.2),
		ribbon("wave", 0.3, 0.42, 19, 0.65, 0.13, "tip", 0.15, 0.2),
		strand("wave", 0.5, 0.72, 29, 0.45, 0.03, "tip", 0.7, 0.05),
		strand("wave", 0.35, 0.6, 21, 0.05, 0.025, "main", 0.7, 0.1),
		sheet(-0.1, 1.3, "tip", 0.89),
	}),
	absolutezero = cored(0.05, "splinter", {
		filled(-0.12, "shard", 0.6, 0.72, 11, 0, "tip", 0, 0.42),
		filled(-0.1, "shard", 0.38, 0.46, 9.5, 3.3, "main", 0.15, 0.4),
		strand("shard", 0.6, 0.72, 11, 0, 0.035, "main", 0.9, 0),
		strand("shard", 0.38, 0.46, 9.5, 3.3, 0.022, "main", 0.8, 0.1, true),
		sheet(-0.1, 1.2, "main", 0.9),
	}),
	colossus = style("chip", {
		unworn(strand("stairs", 0.56, 0.52, 24, 0, 0.055, "main", 0.85, 0)),
		unworn(filled(0.04, "stairs", 0.56, 0.52, 24, 0, "main", 0.05, 0.45)),
		unworn(strand("flat", -0.06, 0, 1, 0, 0.055, "main", 0.8, 0)),
		unworn(strand("flat", 1.28, 0, 1, 0, 0.03, "main", 0.6, 0.1)),
	}),
	grimsleigh = style("ember", {
		strand("drift", 0.05, 0.08, 17, 0, 0.06, "main", 0.75, 0.05),
		ribbon("drift", 0.55, 0.5, 18, 0.2, 0.16, "main", 0.05, 0.5),
		ribbon("drift", 0.75, 0.55, 16, 0.6, 0.13, "main", 0.35, 0.35),
		ribbon("drift", 0.5, 0.55, 17, 1.4, 0.1, "tip", 0.1, 0.3),
		strand("drift", 0.75, 0.55, 16, 0.6, 0.025, "main", 0.8, 0.1),
		sheet(-0.1, 1.25, "main", 0.89),
	}),
	gingerdread = cored(0.05, "sprinkle", {
		ribbon("rope", 0.65, 0.42, 16, 0, 0.25, "main", 0.8, 0.05),
		ribbon("rope", 0.65, 0.42, 16, 0.25, 0.25, "tip", 0, 0.05),
		ribbon("rope", 0.65, 0.42, 16, 0.5, 0.25, "main", 0.8, 0.05),
		ribbon("rope", 0.65, 0.42, 16, 0.75, 0.25, "tip", 0, 0.05),
		strand("flat", 0.65, 0, 1, 0, 0.62, "tip", 0, 0.82, true),
	}),
	thunderhead = style("spark", {
		ribbon("saw", 0.55, 0.62, 11, 0, 0.13, "main", 0.12, 0),
		strand("saw", 0.62, 0.62, 11, 0, 0.04, "main", 1, 0),
		ribbon("saw", 0.42, 0.66, 11, 0.17, 0.15, "tip", 0, 0.2),
		dashed(strand("flat", 1.2, 0, 13, 0, 0.03, "tip", 0.55, 0.1), 0.5),
		dashed(strand("flat", 0.85, 0, 17, 0.4, 0.025, "main", 0.5, 0.2, true), 0.55),
		dashed(strand("flat", 0.0, 0, 15, 0.7, 0.03, "tip", 0.55, 0.1), 0.5),
	}),
} :: { [string]: Style }

local MYTHIC = cored(0.08, "ember", {
	strand("wave", 0.65, 0.66, 18, 0, 0.035, "main", 0.8, 0),
	strand("wave", 0.65, 0.66, 18, 0.5, 0.035, "second", 0.8, 0),
	ribbon("wave", 0.65, 0.66, 18, 0, 0.2, "main", 0.2, 0.25),
	ribbon("wave", 0.65, 0.66, 18, 0.5, 0.2, "second", 0.2, 0.25),
	sheet(-0.1, 1.35, "main", 0.82),
})

function RideTrail.styleOf(rideId: string): Style
	local spec = Vehicles.get(rideId)
	if spec and spec.rarity == "Mythic" then
		return MYTHIC
	end
	return RideTrail.STYLES[Vehicles.baseId(rideId)] or PLAIN
end

local TAU = 2 * math.pi
local MOST_TURN = 1 / 5 -- of a wave between two frames: any more and it would look jagged

local function hash(i: number, k: number): number
	local v = math.sin(i * 91.17 + k * 47.31) * 24634.6345
	return v - math.floor(v)
end

-- Where a thread is after `beat` waves: height -1..1, and how wide it is, 0..1.
local function weave(s: Strand, beat: number, seed: number): (number, number)
	local wide = 1
	local gaps = s.gaps
	if gaps then
		-- Pointed at both ends of each dash.
		wide = math.clamp(4 * math.min(beat % 1, 1 - gaps - beat % 1) / (1 - gaps), 0, 1)
	end
	local a = TAU * beat
	if s.weave == "pulse" then
		return 0, 0.35 + 0.65 * (0.5 + 0.5 * math.cos(a)) ^ 2
	elseif s.weave == "step" then
		local n, f = math.floor(beat * 2), beat * 2 % 1
		local u, v = 2 * hash(n, 3) - 1, 2 * hash(n + 1, 3) - 1
		return u + (v - u) * math.clamp((f - 0.62) / 0.38, 0, 1), wide
	elseif s.weave == "flame" then
		local n, f = math.floor(beat), beat % 1
		-- It licks back: up in a long curve, down in a short one.
		local lick = if f < 0.7 then (f / 0.7) ^ 1.6 else (1 - f) / 0.3
		return -1 + (1.2 + 0.8 * hash(n, 5)) * lick, wide
	elseif s.weave == "shard" then
		local n, f = math.floor(beat), beat % 1
		return -1 + (0.9 + 1.1 * hash(n, 5)) * (if f < 0.74 then f / 0.74 else (1 - f) / 0.26), wide
	elseif s.weave == "dune" then
		local f = beat % 1
		return -math.cos(math.pi * (if f < 0.68 then f / 0.68 else 1 + (f - 0.68) / 0.32)), wide
	elseif s.weave == "frill" then
		return 1 - 2 * math.abs(math.sin(a / 2)) ^ 0.8, wide
	elseif s.weave == "stairs" then
		-- Three heights: the ground, a step and the top, which is widest. Any finer and it
		-- would be gone between two frames.
		local f = math.abs(beat % 1 - 0.5) * 2 -- 0 in the middle of the pyramid, 1 between two
		local up = 0
		for _, edge in { 0.36, 0.7 } do
			up += math.clamp((edge - f) / 0.03 + 0.5, 0, 1) / 2
		end
		return 2 * up - 1, wide
	elseif s.weave == "wave" then
		return math.sin(a), wide
	elseif s.weave == "twist" then
		return math.sin(a), wide * (0.62 + 0.38 * math.cos(a))
	elseif s.weave == "zigzag" then
		return 1 - 4 * math.abs(beat % 1 - 0.5), wide
	elseif s.weave == "saw" then
		local f = beat % 1
		return if f < 0.72 then 1 - 2 * f / 0.72 else (f - 0.72) / 0.14 - 1, wide
	elseif s.weave == "bolt" then
		local n, f = math.floor(beat * 2), beat * 2 % 1
		local function corner(i: number): number
			-- Above and below by turns, never the same way twice.
			return (if i % 2 == 0 then 1 else -1) * (0.3 + 0.7 * hash(i, 0))
		end
		local u, v = corner(n), corner(n + 1)
		return u + (v - u) * f, wide
	elseif s.weave == "drift" then
		return 0.6 * math.sin(a + seed) + 0.4 * math.sin(1.7 * a + 2.3 * seed), wide * (0.7 + 0.3 * math.sin(1.3 * a + seed))
	end
	return 0, wide
end

-- Its lower and upper edge there, in studs from where it hangs.
local function edges(s: Strand, beat: number): (number, number)
	local mid, wide = weave(s, beat, 7 * s.at)
	local one = s.y + s.swing * mid
	local two = one
	local span = s.span
	if s.floor then
		two = s.floor
	elseif span and s.weave == "rope" then
		-- The stripe's two ends, as far as they are on the front.
		local turn = beat % 1
		one = s.y + s.swing * math.sin(TAU * math.clamp(turn - 0.25 - span, -0.25, 0.25))
		two = s.y + s.swing * math.sin(TAU * math.clamp(turn - 0.25, -0.25, 0.25))
	elseif span then
		two = s.y + s.swing * (weave(s, beat + span, 7 * s.at))
	end
	local half = math.max(s.half * wide, 0.004)
	return math.min(one, two) - half, math.max(one, two) + half
end

---------------------------------------------------------------------------------------

export type State = {
	style: Style,
	beats: { number }, -- how many waves each thread has made
	lows: { number }, -- each thread's lower and upper edge now, in studs from where it hangs
	highs: { number },
	strokes: { Kit.Stroke }, -- the specks, two strokes each
	shown: boolean, -- any speck to draw
	born: { number },
	mx: { number },
	my: { number },
	vx: { number },
	vy: { number },
	next: number,
	count: number, -- specks let go so far
	owed: number, -- studs ridden since the last one
	time: number,
	z: number,
	lastX: number?,
	lastY: number,
}

local MOTES = 12
local MOTE_EVERY = 3.2 -- studs
local MOTE_LIFE = 0.34 -- seconds
RideTrail.MOTE_LIFE = MOTE_LIFE
local TELEPORT = 20

-- `z` = the depth its specks are drawn at.
function RideTrail.new(of: Style, z: number): State
	local s: State = {
		style = of,
		beats = {},
		lows = {},
		highs = {},
		strokes = {},
		shown = false,
		born = {},
		mx = {},
		my = {},
		vx = {},
		vy = {},
		next = 1,
		count = 0,
		owed = 0,
		time = 0,
		z = z,
		lastX = nil,
		lastY = 0,
	}
	for i, t in of.strands do
		s.beats[i], s.lows[i], s.highs[i] = t.at, t.y - t.half, t.y + t.half
	end
	if of.mote then
		for i = 1, MOTES do
			s.born[i], s.mx[i], s.my[i], s.vx[i], s.vy[i] = -1, 0, 0, 0, 0
			for part = 1, 2 do
				local kind = of.mote
				local tint: Kit.Tint = if i % 3 == 0 then "bone" elseif i % 3 == 1 then "accent" else "fine"
				if kind == "star" or kind == "spark" then
					tint = if part == 1 or i % 2 == 0 then "bone" else "accent"
				end
				local o: Kit.Stroke = { x = 0, y = 0, z = z, angle = 0, len = 0.1, width = 0.1, alpha = 0, tint = tint, detail = i % 2 == 0 }
				if kind == "bubble" then
					o.round = true
					o.tint = if part == 2 then "bone" else "fine"
				end
				if kind == "petal" or kind == "splinter" then
					o.tri = if part == 1 then 1 else -1
				end
				table.insert(s.strokes, o)
			end
		end
	end
	return s
end

function RideTrail.reset(s: State)
	s.shown = false
	s.lastX = nil
	s.owed = 0
	for i in s.born do
		s.born[i] = -1
	end
	for _, o in s.strokes do
		o.alpha = 0
	end
end

-- One speck's two strokes, `u` of the way through its life.
local function draw(s: State, i: number, u: number)
	local a, b = s.strokes[2 * i - 1], s.strokes[2 * i]
	local x, y = s.mx[i], s.my[i]
	local kind = s.style.mote :: Mote
	local size = (0.95 + 0.6 * hash(i, 5)) * (1 - 0.55 * u)
	local glow = math.min(1, 6 * u + 0.4) * (1 - u) ^ 0.7
	local spin = TAU * hash(i, 6) + (if i % 2 == 0 then 9 else -9) * (s.time - s.born[i])
	a.x, a.y, a.alpha = x, y, glow
	b.x, b.y, b.alpha = x, y, 0
	if kind == "petal" then
		-- Two halves of a leaf shape, turning over as it falls.
		local flat = 0.35 + 0.65 * math.abs(math.cos(1.3 * spin))
		local len, wide = 0.3 * size, 0.17 * size * flat
		local c, sn = math.cos(spin), math.sin(spin)
		a.len, a.width, a.angle = len, wide, spin
		b.len, b.width, b.angle = len, wide, spin
		a.x, a.y = x - c * len / 2, y - sn * len / 2
		b.x, b.y, b.alpha = x + c * len / 2, y + sn * len / 2, glow
	elseif kind == "splinter" then
		-- A sliver of ice: a long point one way and a short one the other.
		local wide = 0.16 * size
		local c, sn = math.cos(spin), math.sin(spin)
		a.len, a.width, a.angle = 0.16 * size, wide, spin
		b.len, b.width, b.angle = 0.37 * size, wide, spin
		a.x, a.y = x - c * a.len / 2, y - sn * a.len / 2
		b.x, b.y, b.alpha = x + c * b.len / 2, y + sn * b.len / 2, glow
	elseif kind == "star" then
		local long = 0.36 * size * (0.8 + 0.2 * math.sin(30 * s.time + i))
		a.len, a.width, a.angle = long, 0.045, 0
		b.len, b.width, b.angle, b.alpha = long, 0.045, math.pi / 2, glow
	elseif kind == "sprinkle" then
		a.len, a.width, a.angle = 0.24 * size, 0.09, spin
	elseif kind == "spark" then
		a.len, a.width, a.angle = 0.36 * size, 0.045, math.atan2(s.vy[i], s.vx[i])
	elseif kind == "bubble" then
		-- It grows and has a glint in it.
		local wide = 0.16 * size * (1 + 1.6 * u)
		a.len, a.width, a.alpha = wide, wide, 0.5 * glow
		b.len, b.width, b.alpha = 0.4 * wide, 0.4 * wide, glow
		b.x, b.y = x - 0.2 * wide, y + 0.2 * wide
		b.z = s.z + 0.03
	elseif kind == "chip" then
		a.len, a.width, a.angle = 0.2 * size, 0.16 * size, 0.5 * spin
	elseif kind == "ember" then
		a.len, a.width, a.angle = 0.14 * size, 0.14 * size, spin
	else
		a.len, a.width, a.angle = 0.1 * size, 0.08 * size, spin
	end
end

-- The ride's back axle is at (x, y) and the ride is turned by `angle`.
function RideTrail.step(s: State, x: number, y: number, angle: number, lit: boolean, dt: number)
	s.time += dt
	local lastX = s.lastX
	local dx, dy = if lastX then x - lastX else 0, if lastX then y - s.lastY else 0
	s.lastX, s.lastY = x, y
	local far = math.sqrt(dx * dx + dy * dy)
	if far > TELEPORT then
		far, dx, dy = 0, 0, 0
	end
	if lit then
		for i, t in s.style.strands do
			if t.weave ~= "flat" or t.gaps then
				-- Forwards along the thread; it keeps moving a little when the ride stands still.
				s.beats[i] += math.min((far + 4 * dt) / t.long, if t.weave == "drift" then MOST_TURN / 1.7 else MOST_TURN)
				s.lows[i], s.highs[i] = edges(t, s.beats[i])
			end
		end
	end
	if not s.style.mote then
		return
	end
	if lit and far > 0 then
		s.owed += far
		if s.owed >= MOTE_EVERY then
			s.owed = math.min(s.owed - MOTE_EVERY, MOTE_EVERY)
			local i = s.next
			s.next = i % MOTES + 1
			s.count += 1
			local up = 0.05 + 1.15 * hash(s.count, 1)
			local along = -0.6 * hash(s.count, 2)
			local c, sn = math.cos(angle), math.sin(angle)
			s.born[i] = s.time
			s.mx[i], s.my[i] = x + along * c - up * sn, y + along * sn + up * c
			-- Carried along for a moment, so they don't hang still in the air.
			local carry = 0.22 / math.max(dt, 1 / 240)
			s.vx[i] = dx * carry + 2 * (hash(s.count, 3) - 0.5)
			s.vy[i] = dy * carry + 2.4 * (hash(s.count, 4) - 0.5)
		end
	end
	s.shown = false
	for i, born in s.born do
		local u = if born < 0 then 1 else (s.time - born) / MOTE_LIFE
		if u >= 1 then
			s.born[i] = -1
			s.strokes[2 * i - 1].alpha, s.strokes[2 * i].alpha = 0, 0
			continue
		end
		s.mx[i] += s.vx[i] * dt
		s.my[i] += s.vy[i] * dt
		draw(s, i, u)
		s.shown = true
	end
end

return RideTrail
