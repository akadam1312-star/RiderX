--!strict
-- What keeps a mythic easy to see in front of the giant it turns into while phasing
-- (shared/PhaseSpirit): a soft pool of shade right behind the ride, over the giant but under
-- the ride, and a slim bright line round the ride itself.
-- Pure maths so it can be tested headless; client/BikeView draws the strokes.

local Kit = require("./SpiritKit")

-- One line of the ride's outline, from its middle: where, which way and how long.
export type Edge = { x: number, y: number, angle: number, len: number }

export type State = {
	strokes: { Kit.Stroke }, -- always the same number, in the same order
	edges: { Edge },
	shown: boolean,
}

local Spotlight = {}

Spotlight.SHADE_Z = -1.6 -- in front of every spirit, behind the track
local LINE = 0.08
local GLOW = 0.34
local GLOW_FROM = 0.35 -- studs: shorter lines have no glow of their own
-- The pool: discs in three rows along the ride. { x, how big, how dark }
local POOL = {
	{ -2.3, 5.6, 0.2 }, { 0, 6.6, 0.2 }, { 2.3, 5.6, 0.2 },
	{ -2.0, 4.3, 0.24 }, { 0, 5.2, 0.24 }, { 2.0, 4.3, 0.24 },
	{ -1.7, 3.1, 0.3 }, { 0, 3.8, 0.3 }, { 1.7, 3.1, 0.3 },
}
Spotlight.REACH = 6 -- studs from the ride's middle: nothing is drawn further out than this

-- `z` = the depth of the line, just in front of the ride.
function Spotlight.new(edges: { Edge }, z: number): State
	local s: State = { strokes = {}, edges = edges, shown = false }
	local function add(tint: Kit.Tint, at: number, detail: boolean): Kit.Stroke
		local o: Kit.Stroke = { x = 0, y = 0, z = at, angle = 0, len = 0.1, width = 0.1, alpha = 0, tint = tint, detail = detail }
		table.insert(s.strokes, o)
		return o
	end
	for i in POOL do
		add("shade", Spotlight.SHADE_Z + 0.004 * i, false).round = true
	end
	for _, e in edges do
		add("rim", z, false).len = e.len + LINE
	end
	for _, e in edges do
		if e.len >= GLOW_FROM then
			add("rim", z - 0.03, true).len = e.len + GLOW * 0.5
		end
	end
	return s
end

-- The ride is at (x, y), turned by `angle`; `level` (0..1) = how far its spirit has come out.
function Spotlight.step(s: State, x: number, y: number, angle: number, level: number)
	s.shown = level > 0.02
	if not s.shown then
		for _, o in s.strokes do
			o.alpha = 0
		end
		return
	end
	local c, sn = math.cos(angle), math.sin(angle)
	local n = 0
	local function put(ex: number, ey: number, turn: number, width: number, alpha: number)
		n += 1
		local o = s.strokes[n]
		o.x, o.y = x + ex * c - ey * sn, y + ex * sn + ey * c
		o.angle, o.width, o.alpha = angle + turn, width, alpha * math.min(level, 1)
	end
	for _, p in POOL do
		put(p[1], 0.35, 0, p[2], p[3])
	end
	for _, e in s.edges do
		put(e.x, e.y, e.angle, LINE, 0.95)
	end
	for _, e in s.edges do
		if e.len >= GLOW_FROM then
			put(e.x, e.y, e.angle, GLOW, 0.16)
		end
	end
end

return Spotlight
