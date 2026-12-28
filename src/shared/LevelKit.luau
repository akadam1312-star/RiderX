--!strict
-- Small authoring kit for levels. A cursor walks along the ground, so a level reads
-- top to bottom like a ride: flat, hills, kicker, gap, landing, spikes...
-- Everything ends up as plain LevelDef data.

local Curve = require("./Curve")
local Types = require("./Types")

export type Kit = {
	x: number,
	y: number,
	piece: { Types.Vec2 },
	pieces: { { Types.Vec2 } },
	spikes: { Types.SpikeDef },
	givers: { Types.Vec2 },
	hints: { Types.HintDef },
	lessons: { Types.LessonDef },
	movers: { Types.MoverDef },
	boosts: { number },
	arrows: { Types.ArrowDef },
	shards: { Types.Vec2 },
	rotors: { Types.RotorDef },
	pits: { { x0: number, x1: number, y: number } },
	obstacles: { Types.ObstacleDef },
	loops: { Types.LoopDef },
	circles: { Types.CircleDef },
	curves: { Types.CurveDef },
	zones: { Types.ZoneDef },
	crumbles: { Types.CrumbleDef },
	gadgets: { Types.GadgetDef },
	cameraZones: { Types.CameraZone },
}

local CURVE_STEPS = 12
local TAU = 2 * math.pi

local LevelKit = {}

function LevelKit.new(x: number, y: number): Kit
	local piece = { { x = x, y = y } }
	return {
		x = x,
		y = y,
		piece = piece,
		pieces = { piece },
		spikes = {},
		givers = {},
		hints = {},
		lessons = {},
		movers = {},
		boosts = {},
		arrows = {},
		shards = {},
		rotors = {},
		pits = {},
		obstacles = {},
		loops = {},
		circles = {},
		curves = {},
		zones = {},
		crumbles = {},
		gadgets = {},
		cameraZones = {},
	}
end

local function push(k: Kit, x: number, y: number)
	table.insert(k.piece, { x = x, y = y })
	k.x, k.y = x, y
end

-- Straight ground, optionally rising or falling by dy.
function LevelKit.flat(k: Kit, len: number, dy: number?)
	push(k, k.x + len, k.y + (dy or 0))
end

-- Quadratic Bezier to (x + dx, y + dy) bending toward control (x + cx, y + cy).
function LevelKit.curve(k: Kit, cx: number, cy: number, dx: number, dy: number)
	local x0, y0 = k.x, k.y
	local px, py = x0 + cx, y0 + cy
	local x1, y1 = x0 + dx, y0 + dy
	for i = 1, CURVE_STEPS do
		local t = i / CURVE_STEPS
		local u = 1 - t
		push(k, u * u * x0 + 2 * u * t * px + t * t * x1, u * u * y0 + 2 * u * t * py + t * t * y1)
	end
end

-- Rolling swells that start and end flat. Keep height / wavelength^2 below ~0.0004
-- so the bike stays grounded at top speed.
function LevelKit.waves(k: Kit, len: number, count: number, height: number)
	local x0, y0 = k.x, k.y
	local steps = count * 12
	for i = 1, steps do
		local t = i / steps
		push(k, x0 + len * t, y0 + height * (1 - math.cos(t * count * TAU)) / 2)
	end
end

-- Launch ramp: flat entry curving up to `rise` over `len`.
function LevelKit.kicker(k: Kit, len: number, rise: number)
	LevelKit.curve(k, len * 0.6, 0, len, rise)
end

-- Smooth hill up (or down with negative rise) that ends flat.
function LevelKit.hill(k: Kit, len: number, rise: number)
	local x0, y0 = k.x, k.y
	local steps = 16
	for i = 1, steps do
		local t = i / steps
		push(k, x0 + len * t, y0 + rise * (1 - math.cos(t * math.pi)) / 2)
	end
end

-- End the current ground and start a new piece across a gap.
function LevelKit.gap(k: Kit, len: number, dy: number)
	local piece = { { x = k.x + len, y = k.y + dy } }
	k.piece = piece
	table.insert(k.pieces, piece)
	k.x, k.y = k.x + len, k.y + dy
end

-- Landing ramp: starts steep and curves out flat, dropping by `drop` (positive) over `len`.
function LevelKit.landing(k: Kit, len: number, drop: number)
	LevelKit.curve(k, len * 0.4, -drop, len, -drop)
end

-- The jumps below are for the first levels. They have solid road underneath, so a slow rider
-- rolls on instead of falling in, and the time in the air is chosen so that both simple
-- things work: hold all the way for whole flips, or let go and land straight. Falling
-- off something takes nearly as long at any speed, which a steep ramp doesn't.
-- tests/EarlyLevels.spec sends crowds of made-up players over them.

-- A drop off a ledge: one flip.
LevelKit.LEDGE = 22
function LevelKit.ledge(k: Kit)
	LevelKit.landing(k, 26, LevelKit.LEDGE)
end

-- A sheer ledge with floor spikes at its foot. Anyone riding at a fair pace sails over them.
function LevelKit.spikeLedge(k: Kit, count: number)
	LevelKit.flat(k, 2, -LevelKit.LEDGE)
	LevelKit.spikes(k, 3, count)
end

-- A low ramp with a back you can roll down: one flip at full speed.
function LevelKit.hop(k: Kit)
	LevelKit.kicker(k, 45, 5.4)
	LevelKit.landing(k, 50, 5.4)
end

-- A ramp off a bigger drop: one flip, thrown a little further.
function LevelKit.leap(k: Kit)
	LevelKit.kicker(k, 45, 2)
	LevelKit.landing(k, 55, 20)
end

-- A ramp off a cliff: two flips.
function LevelKit.bigLeap(k: Kit)
	LevelKit.kicker(k, 45, 4)
	LevelKit.landing(k, 85, 52)
end

-- A drop off a cliff: a lip `lip` high, `gap` studs of nothing and the ground `fall` lower,
-- then a long landing slope down another `slope` over `len`. The low lip is what makes it
-- kind: a steep ramp throws slow and fast riders to very different places, a fall doesn't.
-- From 100 studs of fall the camera pulls back so the landing is on screen in time.
function LevelKit.cliff(k: Kit, lip: number, gap: number, fall: number, len: number, slope: number)
	local x0 = k.x
	LevelKit.kicker(k, 45, lip)
	LevelKit.gap(k, gap, -fall)
	LevelKit.landing(k, len, slope)
	if fall + slope >= 100 then
		local far = math.min(170, 70 + (fall + slope) * 0.35)
		table.insert(k.cameraZones, { x0 = x0, x1 = k.x - len * 0.4, distance = far, lower = far * 0.2 })
	end
end

-- A row of floor spikes starting `offset` ahead of the cursor, on the ground at that x.
-- Only use on flat ground (the row sits at the cursor's height).
function LevelKit.spikes(k: Kit, offset: number, count: number)
	for i = 0, count - 1 do
		table.insert(k.spikes, { x = k.x + offset + i * 6, y = k.y, w = 6, h = 4 })
	end
end

-- Phase block hovering just above the ground, `offset` ahead of the cursor.
function LevelKit.giver(k: Kit, offset: number, yOffset: number?)
	table.insert(k.givers, { x = k.x + offset, y = k.y + (yOffset or 1.5) })
end

function LevelKit.hint(k: Kit, offset: number, text: string, touchText: string?)
	table.insert(k.hints, { x = k.x + offset, text = text, touchText = touchText })
end

-- A board with a moving picture (shared/LessonArt) for something new, riding along from
-- `from` to `to` (both from the cursor). End it 35 studs before the thing itself, so the
-- board isn't behind it. It replaces a hint: don't use both at once.
function LevelKit.lesson(k: Kit, from: number, to: number, picture: string, title: string, text: string, touchText: string?)
	table.insert(k.lessons, { picture = picture, x0 = k.x + from, x1 = k.x + to, title = title, text = text, touchText = touchText })
end

-- Moving ground: a flat platform `len` long, `offset` ahead of the cursor at height dy,
-- sliding by (mx, my) and back every `period` seconds.
function LevelKit.platform(
	k: Kit,
	offset: number,
	dy: number,
	len: number,
	mx: number,
	my: number,
	period: number,
	phase: number?
)
	local x0, y0 = k.x + offset, k.y + dy
	table.insert(k.movers, {
		points = { { x = x0, y = y0 }, { x = x0 + len, y = y0 } },
		motion = { dx = mx, dy = my, period = period, phase = phase },
	})
end

-- Hazard at (offset ahead, dy above) the cursor.
function LevelKit.obstacle(k: Kit, offset: number, dy: number, o: {
	kind: "box" | "saw" | "bar",
	hx: number,
	hy: number?,
	spin: number?,
	angle: number?,
	motion: Types.Motion?,
})
	table.insert(k.obstacles, {
		kind = o.kind,
		x = k.x + offset,
		y = k.y + dy,
		hx = o.hx,
		hy = o.hy or o.hx,
		spin = o.spin,
		angle = o.angle,
		motion = o.motion,
	})
end

-- Timed spikes: a spiked block `count` spikes wide that pops up out of flat ground and
-- sinks back below it every `period` seconds. Fully hidden at the bottom of its travel,
-- so you can drive over it by timing your speed instead of phasing.
-- A shard `offset` ahead, `yOffset` above the cursor's ground height (default: on the
-- ground line, where you ride through it).
function LevelKit.shard(k: Kit, offset: number, yOffset: number?)
	table.insert(k.shards, { x = k.x + offset, y = k.y + (yOffset or 1.5) })
end

-- Phase-jump mark `offset` ahead: phase here and the boost carries you over the jump.
function LevelKit.boost(k: Kit, offset: number)
	table.insert(k.boosts, k.x + offset)
end

function LevelKit.popper(k: Kit, offset: number, count: number, period: number, phase: number?)
	local hx, hy = count * 3, 2.5
	table.insert(k.obstacles, {
		kind = "box" :: "box",
		x = k.x + offset + hx,
		y = k.y - 1,
		hx = hx,
		hy = hy,
		motion = { dx = 0, dy = 3.5, period = period, phase = phase },
	})
end

-- Timed spikes for the first levels: they only peep out, and are down most of the time.
function LevelKit.lowPopper(k: Kit, offset: number, count: number, period: number, phase: number?)
	local hx = count * 3
	table.insert(k.obstacles, {
		kind = "box" :: "box",
		x = k.x + offset + hx,
		y = k.y - 4.2,
		hx = hx,
		hy = 2.5,
		motion = { dx = 0, dy = 3.5, period = period, phase = phase },
	})
end

-- A spiked bar `length` long spinning about a pivot `height` above flat ground,
-- `offset` ahead. While it's near flat you can ride under it; when it swings down it
-- blocks the way. Keep length / 2 a little less than height so the bar's tips just
-- clear the track.
function LevelKit.spinBar(k: Kit, offset: number, height: number, length: number, spin: number, angle: number?)
	table.insert(k.obstacles, {
		kind = "bar" :: "bar",
		x = k.x + offset,
		y = k.y + height,
		hx = length / 2,
		hy = 0.7,
		spin = spin,
		angle = angle,
	})
end

-- A spin bar that also circles a point: it turns about its own middle (`spin`) while
-- that middle goes round a point `height` above flat ground, `offset` ahead, at distance
-- `radius` (`orbit` rad/s, starting `phase` radians round). Keep height - radius -
-- length / 2 above zero so the tips clear the track, and height - radius well above the
-- bike so there is a way under.
function LevelKit.orbitBar(k: Kit, offset: number, o: {
	height: number,
	radius: number,
	length: number,
	spin: number,
	orbit: number,
	angle: number?,
	phase: number?,
})
	table.insert(k.obstacles, {
		kind = "bar" :: "bar",
		x = k.x + offset,
		y = k.y + o.height,
		hx = o.length / 2,
		hy = 0.7,
		spin = o.spin,
		angle = o.angle,
		orbit = { r = o.radius, spin = o.orbit, phase = o.phase },
	})
end

-- Steep ramp that sends you up nearly vertically, over a crest, and down a long slope
-- on the far side: ride up, flip, land on the way down.
function LevelKit.peak(k: Kit, rise: number, drop: number, len: number?)
	LevelKit.curve(k, rise * 0.9, 0, rise * 1.5, rise)
	LevelKit.gap(k, 25, -6)
	LevelKit.landing(k, len or drop * 1.6, drop)
end

-- A loop-de-loop of radius r on flat ground: a short flat run-in, the loop, and flat
-- ground on past it. You need speed going in (about full speed for r = 14).
function LevelKit.loop(k: Kit, r: number)
	LevelKit.flat(k, r + 10)
	table.insert(k.loops, { x = k.x, y = k.y, r = r })
	LevelKit.flat(k, r + 20)
end

-- A bow loop: a big loop hanging over a spike pit. The run-in is a thin bridge over
-- the spikes into the bottom of the loop; you go round once and leave up a ramp on its
-- right. Nothing under it: hold the throttle the whole way round, or you fall off the
-- top onto the spikes.
LevelKit.BOW_EXIT = math.rad(30)
function LevelKit.bowLoop(k: Kit, r: number, depth: number?)
	local e1 = LevelKit.BOW_EXIT
	local cx = k.x + r + 10
	local y = k.y
	table.insert(k.pits, { x0 = cx - r - 4, x1 = cx + r + 8, y = y - (depth or 30) })
	LevelKit.flat(k, r + 10)
	table.insert(k.loops, { x = cx, y = y, r = r, exit = e1 })
	local xx, xy = cx + r * math.sin(e1), y + r - r * math.cos(e1)
	LevelKit.gap(k, xx - cx, xy - y)
	-- Up and out, easing back to flat.
	local d = 18
	LevelKit.curve(k, d * math.cos(e1), d * math.sin(e1), d * math.cos(e1) + d, d * math.sin(e1))
end

-- A steep ramp that bends up to `angle` (degrees, up to about 80) over `rise` studs and
-- ends in a lip: it throws you up high with the nose up, ready to land on the side of a
-- disc. Follow it with a gap.
function LevelKit.wall(k: Kit, rise: number, angle: number)
	local a = math.rad(angle)
	LevelKit.curve(k, rise * 0.8, 0, rise * 0.8 + rise / math.tan(a), rise)
end

-- A spinning disc you can ride, centred `offset` ahead and `dy` above the cursor.
-- Negative spin turns clockwise, which carries a rider forward over the top.
function LevelKit.circle(k: Kit, offset: number, dy: number, r: number, spin: number, motion: Types.Motion?)
	table.insert(k.circles, { x = k.x + offset, y = k.y + dy, r = r, spin = spin, motion = motion })
end

type DiscOpts = { step: number?, drop: number?, r: number?, spin: number?, bob: number?, sway: number?, period: number? }

-- A run of spinning discs over a spike pit. A steep wall throws you up onto the side of
-- the first disc; hold to stick and drive over it, let go on the far side to jump to the
-- next one, and so on, then drop onto the landing. `bob` / `sway` make the discs move
-- up and down / side to side (out of step with each other).
function LevelKit.discRun(k: Kit, count: number, opts: DiscOpts?)
	local o: DiscOpts = opts or {}
	local step, drop = o.step or 36, o.drop or 8
	local r, spin = o.r or 8, o.spin or -1.5
	LevelKit.wall(k, 10, 70)
	for i = 0, count - 1 do
		local motion: Types.Motion? = nil
		if o.bob or o.sway then
			local m: Types.Motion = { dx = o.sway or 0, dy = o.bob or 0, period = o.period or 3, phase = i * 0.5 }
			motion = m
		end
		LevelKit.circle(k, 27 + i * step, 20 - i * drop, r, spin, motion)
	end
	local last = 27 + (count - 1) * step
	LevelKit.pit(k, last + 25, 40, -10 - math.max(0, (count - 3) * drop))
	LevelKit.landing(k, 60, 20)
end

-- Spinning discs below the edge of a cliff, each a step lower than the last: ride straight
-- off onto the first one, over the top and off the far side to the next. Unlike a discRun
-- there is no wall to climb, so it works at any speed. `top` is the height of the first
-- disc's top above the edge: keep it near 0, or fast bikes sail right over the discs.
-- { step = 33, drop = 18, top = 0 } is a steep staircase, the most forgiving one.
type DiscStepOpts = { step: number?, drop: number?, top: number?, r: number?, spin: number?, bob: number?, sway: number?, period: number? }
function LevelKit.discSteps(k: Kit, count: number, opts: DiscStepOpts?)
	local o: DiscStepOpts = opts or {}
	local step, drop, top = o.step or 36, o.drop or 8, o.top or -1.5
	local r, spin = o.r or 9, o.spin or -1.5
	for i = 0, count - 1 do
		local motion: Types.Motion? = nil
		if o.bob or o.sway then
			local m: Types.Motion = { dx = o.sway or 0, dy = o.bob or 0, period = o.period or 3, phase = i * 0.5 }
			motion = m
		end
		LevelKit.circle(k, r + 6 + i * step, top - r - i * drop, r, spin, motion)
	end
	LevelKit.pit(k, 2 * r + 28 + (count - 1) * step, 60 + count * drop, -24 - count * drop)
	LevelKit.landing(k, 70, 30)
end

-- One bit of a curve: a bend of radius `r` turning `degrees` (positive = up and back
-- over yourself, negative = nose down), or a straight line `line` long.
export type Bend = { r: number?, degrees: number?, line: number? }

local function curveDef(x: number, y: number, headingDegrees: number, bends: { Bend }): Types.CurveDef
	local parts: { Types.CurvePart } = {}
	for _, b in bends do
		if b.line then
			table.insert(parts, { len = b.line, turn = 0 })
		else
			local turn = math.rad(b.degrees :: number)
			table.insert(parts, { len = math.abs(turn) * (b.r :: number), turn = turn })
		end
	end
	return { x = x, y = y, heading = math.rad(headingDegrees), parts = parts }
end

-- Curved track carrying on from flat ground at the cursor. The ground (and the cursor)
-- goes on from its far end, so end level to ride straight off it, or steep to launch.
function LevelKit.bends(k: Kit, bends: { Bend })
	local def = curveDef(k.x, k.y, 0, bends)
	table.insert(k.curves, def)
	local c = Curve.compile(def)
	local x, y = Curve.at(c, c.length)
	LevelKit.gap(k, x - k.x, y - k.y)
end

-- Curved track hanging in the air, starting (dx, dy) from the cursor and heading
-- `heading` degrees. The cursor doesn't move.
function LevelKit.floating(k: Kit, dx: number, dy: number, heading: number, bends: { Bend })
	table.insert(k.curves, curveDef(k.x + dx, k.y + dy, heading, bends))
end

-- A half-pipe bowl: over the edge, down one wall, up the other and off a lip `up`
-- degrees steep. Follow it with a gap or a landing.
function LevelKit.bowl(k: Kit, r: number, down: number, up: number)
	LevelKit.bends(k, { { r = r * 1.6, degrees = -down }, { r = r, degrees = down + up } })
end

-- An overhang: the track leans back past vertical, then bends over the top onto a ledge
-- high above. Hold all the way: letting go drops you off the lean.
function LevelKit.overhang(k: Kit, r: number, lean: number)
	LevelKit.bends(k, { { r = r, degrees = lean }, { r = r * 1.4, degrees = -lean } })
end

-- An undercut: the ledge folds down and back under itself, then swings out forwards at
-- the bottom. Hold to follow it under, or let go at the edge and take the big drop.
function LevelKit.undercut(k: Kit, r: number, lean: number)
	LevelKit.bends(k, { { r = r * 1.4, degrees = -lean }, { r = r, degrees = lean } })
end

-- A row of floating dishes over a pit, to hop between: wide shallow bowls, each a bit
-- lower than the last, that throw you up at the next. Sized so a steady run at any speed
-- can get across.
function LevelKit.dishes(k: Kit, count: number)
	local r, side, gap, drop = 42, 30, 6, 9
	local step = 2 * r * math.sin(math.rad(side)) + gap
	LevelKit.kicker(k, 34, 3)
	for i = 0, count - 1 do
		LevelKit.floating(k, gap + i * step, -8 - i * drop, -side, { { r = r, degrees = 2 * side } })
	end
	LevelKit.pit(k, gap + count * step - 6, 50 + count * drop, -14 - count * drop)
	LevelKit.landing(k, 60, 25)
end

-- The set pieces below are puzzles about one question: hold or let go? Holding hugs the
-- track, letting go at a crest throws you off it. A saw always marks the wrong answer, so
-- a rider can work out the way through by looking.

-- Pull the camera back from the cursor to `len` ahead, so the whole shape is on screen in
-- time to work it out.
local function view(k: Kit, len: number, distance: number, lower: number?)
	table.insert(k.cameraZones, { x0 = k.x - 50, x1 = k.x + len, distance = distance, lower = lower })
end

local function sawAt(k: Kit, dx: number, dy: number, r: number)
	LevelKit.obstacle(k, dx, dy, { kind = "saw", hx = r, spin = 5 })
end

-- Humps under a row of saws: hold to hug every hump, because letting go on a crest
-- throws you up into the teeth.
function LevelKit.humps(k: Kit, count: number)
	local bends: { Bend } = { { r = 24, degrees = 38 } }
	for i = 1, count do
		table.insert(bends, { r = 15, degrees = -76 })
		table.insert(bends, if i < count then { r = 13, degrees = 76 } else { r = 24, degrees = 38 })
	end
	local lean = math.rad(38)
	local crest = (24 + 15) * math.sin(lean)
	local top = (24 + 15) * (1 - math.cos(lean))
	local step = 2 * (15 + 13) * math.sin(lean)
	for i = 0, count - 1 do
		sawAt(k, crest + 9 + i * step, top + 8, 5)
	end
	LevelKit.bends(k, bends)
end

-- A split: the road noses over a crest and dives, with a second road hanging out ahead.
-- Hold to hug the nose down to the low road, let go to fly across to the high one. `shut`
-- puts a saw on one of the two, so only the other is open.
function LevelKit.split(k: Kit, shut: ("low" | "high")?)
	view(k, 100, 120, 26)
	local crestX, crestY = 40 * math.sin(math.rad(22)), 40 * (1 - math.cos(math.rad(22)))
	LevelKit.floating(k, crestX + 34, crestY - 10, -14, { { line = 80 }, { r = 110, degrees = 14 } })
	if shut == "low" then
		sawAt(k, crestX + 40, crestY - 43, 6)
	elseif shut == "high" then
		sawAt(k, crestX + 42, crestY + 1, 8)
	end
	LevelKit.bends(k, {
		{ r = 40, degrees = 22 },
		{ r = 14, degrees = -97 },
		{ line = 16 },
		{ r = 22, degrees = 75 },
		{ line = 90 },
	})
end

-- A switchback: a wall that folds right back over your head into a ceiling, then folds
-- again onto a deck above. Hold and trust it. `count` stacks more than one.
function LevelKit.switchback(k: Kit, count: number?)
	view(k, 40, 125)
	local bends: { Bend } = {}
	for _ = 1, count or 1 do
		table.insert(bends, { r = 16, degrees = 165 })
		table.insert(bends, { line = 26 })
		table.insert(bends, { r = 12, degrees = -165 })
		table.insert(bends, { line = 70 })
	end
	LevelKit.bends(k, bends)
end

-- A paperclip: the road ends in mid-air, folds under itself, runs back along its own
-- underside and folds again onto the road far below. Hold all the way round, or let go
-- at the edge and take the whole drop in one.
function LevelKit.paperclip(k: Kit)
	view(k, 60, 130, 25)
	LevelKit.bends(k, {
		{ r = 12, degrees = -165 },
		{ line = 26 },
		{ r = 16, degrees = 165 },
		{ line = 70 },
	})
end

-- A well: the road tips over the lip of a deep shaft, facing a wall with saws on it. Hold
-- to stick to the near side all the way down and swing out under the wall; let go at the
-- lip and you fly straight into it.
function LevelKit.well(k: Kit, depth: number?)
	local d = depth or 45
	local wall = 44
	view(k, 60, 130, 28)
	LevelKit.floating(k, wall, 34, -90, { { line = 34 + d } })
	sawAt(k, wall - 5, 2, 6)
	sawAt(k, wall - 5, -24, 6)
	LevelKit.bends(k, { { r = 11, degrees = -90 }, { line = d }, { r = 24, degrees = 90 }, { line = 30 } })
end

-- A pillar: straight up one side and over a narrow top. The far side is a dead end with a
-- saw on it, so let go as you come over the top and jump clear.
function LevelKit.pillar(k: Kit, height: number?)
	local h = height or 22
	view(k, 110, 125)
	LevelKit.floating(k, 0, 0, 0, { { r = 18, degrees = 90 }, { line = h }, { r = 14, degrees = -150 }, { line = 9 } })
	sawAt(k, 50, h + 16, 5)
	LevelKit.pit(k, 62, 40, 6)
	LevelKit.landing(k, 90, 26)
end

-- A wall with saws sliding across it: the road bends straight up, and each saw crosses it
-- from side to side. Letting go on the wall doesn't drop you off, but gravity drags you
-- down it and the throttle barely wins the speed back, so wait as little as you can.
-- `saws`: how far up the wall each one is, seconds for a full swing, and starting phase.
function LevelKit.sawWall(k: Kit, height: number, saws: { { up: number, period: number, phase: number? } })
	view(k, 60, 130)
	local r, steep = 24, 88 -- just short of vertical, so the wheels stay on without throttle
	local a = math.rad(steep)
	local footX, footY = r * math.sin(a), r * (1 - math.cos(a))
	for _, s in saws do
		LevelKit.obstacle(k, footX + s.up * math.cos(a), footY + s.up * math.sin(a), {
			kind = "saw",
			hx = 4.5,
			spin = 6,
			motion = { dx = 17, dy = 0, period = s.period, phase = s.phase },
		})
	end
	LevelKit.bends(k, { { r = r, degrees = steep }, { line = height }, { r = 14, degrees = -steep }, { line = 30 } })
end

-- A narrow gap in mid-air: two spiked blocks, one above the other, with `opening` studs
-- between them, centred `dy` above the cursor.
function LevelKit.slot(k: Kit, offset: number, dy: number, opening: number)
	local tall = 11
	for side = -1, 1, 2 do
		LevelKit.obstacle(k, offset, dy + side * (opening / 2 + tall), { kind = "box", hx = 3, hy = tall })
	end
end

type RotorOpts = { angle: number?, motion: Types.Motion?, spiked: boolean? }

-- A spike pit `len` wide: no ground, and a spike floor `depth` below that ends the run.
-- The ground carries on `exitDy` higher (or lower, negative) on the far side.
function LevelKit.pit(k: Kit, len: number, depth: number, exitDy: number?)
	table.insert(k.pits, { x0 = k.x, x1 = k.x + len, y = k.y - depth })
	LevelKit.gap(k, len, exitDy or 0)
end

-- A rotating square (sides 4) or triangle (sides 3) you can ride, centred `offset`
-- ahead and `dy` above the cursor. Spiked ones kill on touch unless you phase.
function LevelKit.rotor(
	k: Kit,
	offset: number,
	dy: number,
	radius: number,
	sides: number,
	spin: number,
	opts: RotorOpts?
)
	local o: RotorOpts = opts or {}
	table.insert(k.rotors, {
		x = k.x + offset,
		y = k.y + dy,
		radius = radius,
		sides = sides,
		spin = spin,
		angle = o.angle,
		motion = o.motion,
		spiked = o.spiked,
	})
end

type JumpOpts = {
	radius: number?,
	spin: number?,
	gap: number?, -- open air between one and the next, whatever way they're turned
	drop: number?, -- how much lower each one is
	speed: number?,
	spiked: { number }?,
	turn: number?, -- turns the whole run by this many radians, to suit when riders get there
}

local SPIKED_LIFT = 6 -- how much higher spiked ones sit in a run of jumps

-- Turning shapes spaced well apart over a spike pit, each lower than the last, so you hop
-- from one to the next and never touch two at once. They all turn the same way (top
-- moving forward) and each is a step behind the one before, timed for a rider going
-- `speed`: catch the first one right and the rest line up too, at any steady pace. Ride
-- in on flat ground so the speed and timing are yours to pick. Ones listed in `spiked`
-- are deadly: phase through them.
local function spacedJumps(k: Kit, count: number, sides: number, o: JumpOpts)
	local rad = o.radius or 7
	local gap = o.gap or 10
	local spin = o.spin or -1.1
	local drop = o.drop or 12
	local speed = o.speed or 60
	local turn = o.turn or 0
	local spiked = o.spiked or {}
	-- Centre sits so a flat face, when it's on top, is just under the run-in height.
	local inner = rad * math.cos(math.pi / sides)
	local step = 2 * rad + gap
	for i = 1, count do
		local x = gap / 2 + rad + (i - 1) * step
		local dy = -inner - 0.5 - drop * (i - 1)
		local isSpiked = table.find(spiked, i) ~= nil
		-- Spiked ones are a little bigger and sit higher, so they stick up into the line of
		-- a hop over them.
		LevelKit.rotor(k, x, if isSpiked then dy + SPIKED_LIFT else dy, if isSpiked then rad + 2 else rad, sides, spin, {
			angle = turn - spin * x / speed,
			spiked = isSpiked,
		})
	end
	LevelKit.pit(k, count * step, drop * count + 25, -drop * count)
end

function LevelKit.triangleJumps(k: Kit, count: number, opts: JumpOpts?)
	spacedJumps(k, count, 3, opts or {})
end

function LevelKit.cubeJumps(k: Kit, count: number, opts: JumpOpts?)
	local o: JumpOpts = opts or {}
	spacedJumps(k, count, 4, {
		radius = o.radius or 6,
		gap = o.gap or 14,
		spin = o.spin or -0.6,
		drop = o.drop or 14,
		speed = o.speed or 75,
		spiked = o.spiked,
		turn = o.turn,
	})
end

-- An anti-gravity zone from `offset` to `offset + len` ahead of the cursor, from `bottom`
-- to `top` above it. gravity multiplies normal gravity (0.35 floats, negative lifts).
-- Only acts in the air; put it over a gap or a jump, not along the ground.
function LevelKit.zone(k: Kit, offset: number, len: number, bottom: number, top: number, gravity: number, flips: number?)
	table.insert(k.zones, {
		x0 = k.x + offset,
		x1 = k.x + offset + len,
		y0 = k.y + bottom,
		y1 = k.y + top,
		gravity = gravity,
		flips = flips,
	})
end

-- Float jump: a kicker into a long gap with a low-gravity zone over it, so you sail
-- through in slow motion, then a long landing. `gravity` 0.35 by default.
function LevelKit.floatJump(k: Kit, gap: number?, gravity: number?)
	local g = gap or 150
	LevelKit.kicker(k, 45, 12)
	LevelKit.zone(k, 6, g - 30, -30, 70, gravity or 0.35)
	LevelKit.pit(k, g, 40, -20)
	LevelKit.landing(k, 70, 30)
end

-- Updraft: a drop into a gap where a lifting zone pushes you back up and over a spike
-- row onto a higher ledge. No throttle in the air, so it's all about the lift.
function LevelKit.updraft(k: Kit, gap: number?, rise: number?)
	local g = gap or 110
	local r = rise or 16
	LevelKit.kicker(k, 30, 4)
	LevelKit.zone(k, 10, g - 35, -40, r + 6, -0.45)
	LevelKit.pit(k, g, 40, r)
	LevelKit.flat(k, 60)
end

type CrumbleOpts = { plank: number?, depth: number? }

-- Crumbling track: `len` of planks over a spike pit, rising or falling by `dy`
-- (straight), with the ground carrying on at that height. Each plank falls a moment
-- after you touch it and grows back a few seconds later, so keep moving.
function LevelKit.crumbleBridge(k: Kit, len: number, dy: number?, opts: CrumbleOpts?)
	local o: CrumbleOpts = opts or {}
	local rise = dy or 0
	local count = math.max(1, math.floor(len / (o.plank or 8) + 0.5))
	for i = 0, count - 1 do
		local a, b = i / count, (i + 1) / count
		table.insert(k.crumbles, {
			x0 = k.x + len * a,
			y0 = k.y + rise * a,
			x1 = k.x + len * b,
			y1 = k.y + rise * b,
		})
	end
	LevelKit.pit(k, len, (o.depth or 40) + math.max(0, -rise), rise)
end

-- Crumbling track with a shape of its own: `shape(t)` is the height above the start as t
-- goes from 0 to 1 along `len`. The ground carries on at shape(1).
function LevelKit.crumbleTrack(k: Kit, len: number, depth: number, shape: (number) -> number)
	local count = math.max(1, math.floor(len / 6 + 0.5))
	for i = 0, count - 1 do
		local a, b = i / count, (i + 1) / count
		table.insert(k.crumbles, {
			x0 = k.x + len * a,
			y0 = k.y + shape(a),
			x1 = k.x + len * b,
			y1 = k.y + shape(b),
		})
	end
	LevelKit.pit(k, len, depth, shape(1))
end

-- Gadgets (shared/Gadgets). These place one thing; GadgetPieces has whole obstacles.

-- A cannon with its pivot at (offset, dy) from the cursor, swinging between two angles in
-- degrees (0 = straight ahead, 90 = up).
function LevelKit.cannon(k: Kit, offset: number, dy: number, from: number, to: number, period: number, power: number, phase: number?)
	table.insert(k.gadgets, {
		kind = "cannon" :: "cannon",
		x = k.x + offset,
		y = k.y + dy,
		from = math.rad(from),
		to = math.rad(to),
		period = period,
		phase = phase,
		power = power,
	})
end

function LevelKit.rope(k: Kit, offset: number, dy: number, reach: number)
	table.insert(k.gadgets, { kind = "rope" :: "rope", x = k.x + offset, y = k.y + dy, reach = reach })
end

function LevelKit.bouncer(k: Kit, offset: number, dy: number, len: number, power: number, forward: number)
	local x0 = k.x + offset
	table.insert(k.gadgets, { kind = "bouncer" :: "bouncer", x0 = x0, x1 = x0 + len, y = k.y + dy, power = power, forward = forward })
end

-- A boost strip on `len` studs of new flat road.
function LevelKit.booster(k: Kit, len: number, speed: number)
	table.insert(k.gadgets, { kind = "booster" :: "booster", x0 = k.x, x1 = k.x + len, y = k.y, speed = speed })
	LevelKit.flat(k, len)
end

-- In at (offset, dy), out at (toOffset, toDy) heading `angle` degrees.
function LevelKit.portal(k: Kit, offset: number, dy: number, r: number, toOffset: number, toDy: number, angle: number, least: number)
	table.insert(k.gadgets, {
		kind = "portal" :: "portal",
		x = k.x + offset,
		y = k.y + dy,
		r = r,
		toX = k.x + toOffset,
		toY = k.y + toDy,
		angle = math.rad(angle),
		least = least,
	})
end

-- A giant saw that comes after you from here on, for `len` studs of road still to build.
function LevelKit.chaser(k: Kit, len: number, r: number, behind: number, speed: number)
	table.insert(k.gadgets, {
		kind = "chaser" :: "chaser",
		x = k.x,
		y = k.y,
		x1 = k.x + len,
		r = r,
		behind = behind,
		speed = speed,
	})
end

function LevelKit.build(k: Kit, id: string, name: string, finishOffset: number): Types.LevelDef
	local def: Types.LevelDef = {
		id = id,
		name = name,
		startX = 0,
		pieces = k.pieces,
		spikes = k.spikes,
		givers = k.givers,
		finishX = k.x + finishOffset,
		killY = -math.huge,
		hints = if #k.hints > 0 then k.hints else nil,
		lessons = if #k.lessons > 0 then k.lessons else nil,
		movers = if #k.movers > 0 then k.movers else nil,
		obstacles = if #k.obstacles > 0 then k.obstacles else nil,
		arrows = if #k.arrows > 0 then k.arrows else nil,
		boosts = if #k.boosts > 0 then k.boosts else nil,
		shards = if #k.shards > 0 then k.shards else nil,
		rotors = if #k.rotors > 0 then k.rotors else nil,
		pits = if #k.pits > 0 then k.pits else nil,
		loops = if #k.loops > 0 then k.loops else nil,
		circles = if #k.circles > 0 then k.circles else nil,
		curves = if #k.curves > 0 then k.curves else nil,
		zones = if #k.zones > 0 then k.zones else nil,
		gadgets = if #k.gadgets > 0 then k.gadgets else nil,
		crumbles = if #k.crumbles > 0 then k.crumbles else nil,
		cameraZones = if #k.cameraZones > 0 then k.cameraZones else nil,
	}
	-- Fall-out line well below the lowest ground.
	local lowest = math.huge
	for _, piece in k.pieces do
		for _, p in piece do
			lowest = math.min(lowest, p.y)
		end
	end
	for _, m in k.movers do
		for _, p in m.points do
			lowest = math.min(lowest, p.y - math.abs(m.motion.dy))
		end
	end
	for _, c in k.curves do
		lowest = math.min(lowest, Curve.compile(c).minY)
	end
	def.killY = lowest - 60
	return def
end

return LevelKit
