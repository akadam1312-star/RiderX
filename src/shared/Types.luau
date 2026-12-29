--!strict
-- Shared type definitions. No runtime logic.

export type Vec2 = { x: number, y: number }

export type SpikeDef = {
	x: number, -- centre x
	y: number, -- base y
	w: number,
	h: number,
}

export type HintDef = {
	x: number, -- shown once the bike passes this x
	text: string,
	touchText: string?, -- mobile wording, if different
}

-- A tutorial board: a moving picture (shared/LessonArt) with a few words, standing behind
-- the track. It waits ahead, rides along above the bike while the bike is between x0 and
-- x1, then stays behind. Leave 56 studs between one board's x1 and the next one's x0.
export type LessonDef = {
	picture: string,
	x0: number,
	x1: number,
	title: string,
	text: string?, -- only what the picture can't say
	touchText: string?, -- mobile wording, if different
}

-- A stretch of track lit up with a word over it: phase here. On a phone there's no word:
-- a hand taps the PHASE button (shared/TapGuide). At x1 the ride stops until you do.
export type CueDef = { x0: number, x1: number, text: string }

-- A life-size drawing of the bike behind the track, showing how it should look there.
-- `hold` is whether to be holding at that point.
export type PoseDef = { x: number, y: number, angle: number, hold: boolean, text: string? }

-- Sinusoidal back-and-forth: offset = (dx, dy) * sin(2*pi*(t / period + phase)).
export type Motion = {
	dx: number,
	dy: number,
	period: number, -- seconds
	phase: number?, -- 0..1
}

-- A piece of ground that moves (lifts, shuttles). Points are where it sits at offset 0.
export type MoverDef = {
	points: { Vec2 },
	motion: Motion,
}

-- Lethal hazard unless phasing. "box" is a (spiked) rectangle that can spin; "saw" is a
-- disc; "bar" is a long spiked bar spinning on a pivot above the track (time it and ride
-- under it while it's flat). Bars collide like boxes.
--
-- With `orbit`, x/y is a fixed point the hazard circles at distance r, on top of its own
-- spin. orbit.spin is rad/s (sign = direction), orbit.phase the starting angle round it.
export type Orbit = {
	r: number,
	spin: number,
	phase: number?,
}

export type ObstacleDef = {
	kind: "box" | "saw" | "bar",
	x: number,
	y: number,
	hx: number, -- half width (saw: radius)
	hy: number, -- half height (saw: ignored)
	spin: number?, -- rad/s
	angle: number?, -- starting angle
	motion: Motion?,
	orbit: Orbit?,
}

-- A rotating outline (square or triangle) you can ride on, like a floating platform
-- that turns. A spiked one is deadly to touch: phase through it.
export type RotorDef = {
	x: number,
	y: number,
	radius: number, -- centre to corner
	sides: number, -- 3 or 4
	spin: number, -- rad/s (sign = direction)
	angle: number?, -- starting angle
	motion: Motion?,
	spiked: boolean?,
}

-- A loop-de-loop standing on flat ground: you ride in at its bottom (x), round the
-- inside of the circle and out again where you came in. Too slow and you fall off the
-- top. `y` is the ground height at x.
--
-- A bow loop hangs over a spike pit instead: you go round once and leave up a ramp
-- `exit` radians past the bottom. There is no ground under it, so falling off is death.
export type LoopDef = {
	x: number,
	y: number,
	r: number,
	exit: number?,
}

-- A spinning disc you can ride round the outside of. Land on it (usually on its side,
-- off a steep ramp), hold to grip and drive round, let go to fly off along the rim.
-- spin is rad/s, positive anticlockwise; a clockwise disc carries you forward.
export type CircleDef = {
	x: number,
	y: number,
	r: number,
	spin: number,
	motion: Motion?,
}

-- Curved track that can go past vertical and upside down: half-pipe bowls, folds,
-- overhangs. It starts at (x, y) heading `heading` (radians, 0 = right) and follows
-- `parts` in order: each is `len` studs long and turns by `turn` radians on the way
-- (positive = left / upwards, 0 = straight). Ridden on the left side of that direction.
-- Where an end meets the end of a ground piece, the bike rides straight across.
export type CurvePart = { len: number, turn: number }
export type CurveDef = {
	x: number,
	y: number,
	heading: number,
	parts: { CurvePart },
}

-- An anti-gravity zone: a box of low (or reversed) gravity that only acts on a bike in
-- the air. gravity is a multiplier on normal gravity: 0.35 floats, a negative value
-- lifts you up, more than 1 slams you down. To stop flip farming, a zone pushes you forward (no hovering in place)
-- and only counts `flips` flips per run (Config.Zone.maxFlips if unset); spinning past
-- that inside the zone scores nothing until you leave it.
export type ZoneDef = {
	x0: number,
	x1: number,
	y0: number,
	y1: number,
	gravity: number,
	flips: number?,
}

-- A plank of track that crumbles a moment after a wheel touches it, falls away, and
-- grows back a few seconds later (Config.Crumble). Keep moving and it holds; stop on
-- it and you drop. Planks sit in gaps of the static ground, usually over a spike pit.
export type CrumbleDef = {
	x0: number,
	y0: number,
	x1: number,
	y1: number,
}

-- Gadgets (shared/Gadgets says where they are, BikeSim what they do).
--
-- A cannon: ride or fall into it and it holds you while its barrel swings between two
-- angles. Hold, then let go to fire.
export type CannonDef = {
	kind: "cannon",
	x: number, -- the barrel's pivot
	y: number,
	from: number, -- radians, 0 = right
	to: number,
	period: number, -- seconds there and back
	phase: number?, -- 0..1
	power: number, -- studs/s
}

-- A rope hanging from a point: hold as you fly in under it to grab on and swing, let go to
-- fly off.
export type RopeDef = { kind: "rope", x: number, y: number, reach: number }

-- A trampoline: come down on it and it throws you up again, always equally high and far.
export type BouncerDef = { kind: "bouncer", x0: number, x1: number, y: number, power: number, forward: number }

-- A strip of road that shoots you forward.
export type BoosterDef = { kind: "booster", x0: number, x1: number, y: number, speed: number }

-- Two rings: in through one, out of the other the way it points, just as fast.
export type PortalDef = {
	kind: "portal",
	x: number,
	y: number,
	r: number,
	toX: number,
	toY: number,
	angle: number, -- radians: which way you come out
	least: number, -- studs/s: never slower than this
}

-- A saw as big as a house that sets off after you once you pass x. It starts `behind`
-- studs back and gives up at x1.
export type ChaserDef = {
	kind: "chaser",
	x: number,
	y: number, -- the road at x
	x1: number,
	r: number,
	behind: number,
	speed: number,
}

export type GadgetDef = CannonDef | RopeDef | BouncerDef | BoosterDef | PortalDef | ChaserDef

export type LevelDef = {
	id: string,
	name: string,
	startX: number,
	pieces: { { Vec2 } }, -- polylines of ground; pieces must not overlap in x
	spikes: { SpikeDef },
	givers: { Vec2 }, -- phase blocks that refill the meter
	finishX: number,
	killY: number,
	-- Falling this far below the last ground touched ends the run (for courses with no
	-- fixed floor, like infinite mode).
	fallDepth: number?,
	hints: { HintDef }?, -- tips along the track
	-- Teaching aids, for the tutorial. Drawn by client/LessonView; they don't touch the ride.
	lessons: { LessonDef }?,
	cues: { CueDef }?,
	poses: { PoseDef }?,
	-- With these a crash doesn't end the run: you go on from the last of these x positions
	-- you got to (or the start). They have to be on plain ground, in order.
	checkpoints: { number }?,
	-- What to do better, by crash reason. Shown instead of the reason.
	crashTips: { [string]: { text: string, touchText: string? } }?,
	-- Phase-jump marks: x positions where phasing on the run-up is how you clear the
	-- jump ahead. Drawn as chevrons on the track.
	boosts: { number }?,
	-- Chevrons in the air showing which way to go. Only drawn; they don't touch the ride.
	arrows: { ArrowDef }?,
	-- Shards to pick up. Only banked when the level is finished, and each one only once
	-- per player (the server remembers which).
	shards: { Vec2 }?,
	movers: { MoverDef }?,
	obstacles: { ObstacleDef }?,
	rotors: { RotorDef }?,
	-- Spike pits: falling below y while between x0 and x1 ends the run.
	pits: { { x0: number, x1: number, y: number } }?,
	loops: { LoopDef }?,
	circles: { CircleDef }?,
	curves: { CurveDef }?,
	zones: { ZoneDef }?,
	-- Stretches where the camera pulls back to `distance` (default view is 80) and looks
	-- `lower` studs below the bike, to show off height. Eased in and out at the edges.
	cameraZones: { CameraZone }?,
	crumbles: { CrumbleDef }?,
	gadgets: { GadgetDef }?,
}

-- `angle` in radians: 0 points right.
export type ArrowDef = { x: number, y: number, angle: number }

export type CameraZone = { x0: number, x1: number, distance: number, lower: number? }

export type RunStatus = "running" | "crashed" | "finished"

export type BikeState = {
	tick: number,
	status: RunStatus,
	crashReason: string?,
	x: number,
	y: number,
	vx: number,
	vy: number,
	speed: number, -- signed speed along the ground while grounded
	angle: number, -- radians, 0 = level, positive = nose up
	angVel: number,
	grounded: boolean,
	airRotation: number, -- rotation accumulated since take-off
	airTicks: number,
	jumpFlips: number, -- flips completed in the current jump (not yet banked)
	chain: number, -- banked flips in the current chain
	chainTimer: number,
	score: number,
	totalFlips: number,
	meter: number, -- 0..1
	phaseTime: number, -- seconds of phase left, 0 when not phasing
	maxX: number,
	lastGroundY: number, -- body height the last time the bike was on the ground
	loop: number?, -- index of the loop being ridden round, if any
	loopAngle: number, -- how far round it (0 at the bottom, 2*pi all the way)
	circle: number?, -- index of the disc being ridden, if any
	circleAngle: number, -- where on it: angle from the disc's centre (pi/2 = on top)
	curve: number?, -- index of the curve being ridden, if any
	curveS: number, -- how far along it, in studs
	gadget: number?, -- index of the cannon or rope holding the bike, if any
	gadgetA: number, -- a rope: the angle from straight down. A cannon: ticks held so far
	ropeLen: number,
	-- Saws that have set off after you, as flat pairs: gadget index, tick it started.
	chases: { number },
	usedGivers: { number },
	shards: { number }, -- indices of shards picked up this run
	passedSpikes: { number },
	-- One entry per flip that counted inside a zone, holding that zone's index (a flat
	-- list so it survives being sent over the network).
	zoneFlips: { number },
	-- Crumbling planks touched and not grown back yet, as flat pairs: plank index, tick
	-- it was first touched. A flat array so it survives being sent in a snapshot.
	crumbled: { number },
	-- Levels with checkpoints: ticks left lying there after a crash (0 = riding), and how
	-- often in a row you crashed after checkpoint `fallAt` (0 = the start).
	down: number,
	falls: number,
	fallAt: number,
	finishTick: number?,
}

export type SimEvent =
	{ kind: "Flip", count: number }
	| { kind: "Land", flips: number, points: number, perfect: boolean }
	| { kind: "Crash", reason: string }
	| { kind: "Back" } -- standing at a checkpoint again after a crash
	| { kind: "PhaseStart" }
	| { kind: "Gadget", index: number, what: "enter" | "fire" | "bounce" | "boost" | "portal" | "chase" }
	| { kind: "PhaseEnd" }
	| { kind: "PhaseRefill", index: number }
	| { kind: "ShardPickup", index: number }
	| { kind: "SpikePass", index: number }
	| { kind: "ZoneFull", index: number } -- a zone's flip allowance is used up
	| { kind: "ChainEnd", chain: number }
	| { kind: "Finish", ticks: number }

export type GhostData = {
	sampleEvery: number,
	frames: { number }, -- flat x, y, angle triples, quantised to integers
}

-- Where an infinite run's points came from, and the high score it was up against.
export type InfiniteBreakdown = {
	flips: number,
	flipPoints: number,
	sections: number, -- sections got past
	sectionPoints: number,
	meters: number,
	distancePoints: number,
	previousBest: number, -- before this run; 0 = none yet
}

-- Where you are on a leaderboard, and how a run compares (see shared/Leaderboard, which
-- also says what the values mean).
export type Standing = {
	board: string,
	rank: number, -- of your best
	rankBefore: number?, -- set when this run moved your best up
	total: number, -- riders on the board, you included
	beaten: number, -- other riders whose best is lower than this run
	improved: boolean, -- this run is your best on the board
	best: number, -- values: yours, first place and the rider half way down
	top: number,
	middle: number,
}

export type RunResult = {
	kind: "crash" | "finish" | "invalid",
	reason: string?,
	score: number,
	flips: number,
	ticks: number?,
	bestTicks: number?,
	isBest: boolean,
	shardsGained: number?, -- new shards banked by this finish
	bestScore: number?, -- infinite mode high score after this run
	xpGained: number?,
	friendXp: number?, -- how much of xpGained was the bonus for riding with friends
	-- Levels, on a finish: the star rating for this run, the level's best rating after
	-- it, shards the stars paid (included in shardsGained), the time bonus and the
	-- rating (score + time bonus) the stars came from.
	stars: number?,
	bestStars: number?,
	starShards: number?,
	timeBonus: number?,
	rating: number?,
	infinite: InfiniteBreakdown?, -- infinite mode and weekly races only
	offerShards: number?, -- infinite: shards paid by the "try infinite" goal (included in shardsGained)
	weeklyShards: number?, -- weekly race: shards paid by its goals (included in shardsGained)
	tryLevel: string?, -- infinite: the level to point a new player at after a short run (shared/LevelNudge)
	film: boolean?, -- a filming run that started halfway (server/FilmService): nothing was counted
	standing: Standing?, -- infinite, today's daily levels and the weekly race, once the leaderboard has loaded
}

-- Another racer, as sent to each client in a race.
export type RiderPos = {
	id: number, -- user id
	name: string,
	vehicle: string,
	x: number,
	y: number,
	angle: number,
	phasing: boolean,
	chain: number, -- flips in the current chain, for the wheel fire
	ghost: boolean?, -- a recorded run; its id is negative
}

export type RaceStanding = {
	place: number,
	name: string,
	ticks: number?, -- finish time; nil if they didn't finish
	x: number, -- furthest point reached
}

return {}
