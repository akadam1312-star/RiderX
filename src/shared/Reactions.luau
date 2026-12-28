--!strict
-- How the background answers what you do: a perfect landing, a long flip chain, phasing, a
-- crash, finishing and taking the lead. Every skin has its own answers.
-- Pure: this keeps the mood (what happened, how long ago) and says how pieces change.
-- client/LevelView tells it what happens and moves the parts.
--
-- There are two ways to answer:
--   * Pieces of shared/Scenery carry a role ("ring", "lava"...). ROLES says when a role
--     does something and how its pieces change. The rest of the time they cost nothing.
--   * SHOWS draw extra pieces for a moment (shooting stars, an eruption), from a small pool.
-- Everything stays behind the track, and lights fade away; nothing strobes.

local HudSkins = require("./HudSkins")
local WorldSkins = require("./WorldSkins")

type Rgb = HudSkins.Rgb

-- `k` is a number whose meaning depends on the role; cx, cy is what the piece turns about.
export type Role = { kind: string, k: number, cx: number, cy: number, hot: Rgb? }

-- The part of a Scenery.Piece this needs.
type Base = {
	shape: "block" | "disc" | "peak" | "slope" | "rise",
	x: number,
	y: number,
	z: number,
	w: number,
	h: number,
	rot: number,
	color: Rgb,
	opacity: number,
	role: Role?,
}

-- How a piece differs from where it stands. `heat` is how far its colour goes to `hot`.
export type Change = {
	dx: number,
	dy: number,
	dz: number,
	turn: number,
	opacity: number,
	sx: number,
	sy: number,
	heat: number,
	hot: Rgb,
}

export type ShowPiece = {
	disc: boolean,
	x: number,
	y: number,
	z: number,
	w: number,
	h: number,
	rot: number,
	color: Rgb,
	opacity: number,
}

export type Spot = { x: number, y: number, z: number }

export type Mood = {
	id: string,
	t: number,
	chain: number, -- 0..1: how long the flip chain is, gliding
	count: number, -- flips in it
	phase: number, -- 0..1, gliding
	clear: number, -- 0..1 once you've finished, gliding
	flow: number, -- runs faster the longer the chain
	-- Seconds since each; huge when it hasn't happened.
	perfect: number,
	power: number, -- flips in that landing, 1 to 4
	crash: number,
	phased: number,
	wasPhasing: boolean,
	spot: Spot?, -- the mountain it struck
	seed: number, -- another one every time
	orbit: number, -- how far the sleigh (or the dragon) is round the moon, in radians
	orbitFrom: number, -- where it was at the last perfect landing...
	orbitTo: number, -- ...where that flight ends, back in front of the moon...
	orbitPace: number, -- ...how fast it was already going, in radians a second...
	orbitTime: number, -- ...and how long the flight takes
	fly: number, -- 0 while it waits, 1 in flight, gliding
	wound: number, -- how far the clockwork has been driven on or back, in radians
	-- The camera and the ride, in the world.
	eyeX: number,
	eyeY: number,
	eyeZ: number,
	bikeX: number,
	bikeY: number,
	lookX: number, -- where eyes look, -1 to 1
	lookY: number,
	on: { [string]: boolean }, -- roles that do something now
	show: { ShowPiece },
	shown: number, -- how many of `show` are in use
}

export type Input = {
	chain: number,
	phasing: boolean,
	finished: boolean,
	eyeX: number,
	eyeY: number,
	eyeZ: number,
	bikeX: number,
	bikeY: number,
	bikeVy: number,
}

local Reactions = {}

local NEVER = 1000
local TAU = 2 * math.pi
Reactions.MAX_SHOW = 150 -- extra pieces at once

-- The sky is painted as if it stood at the front of the scenery, and grown by this much.
Reactions.SKY_SCALE = 1.46
local SKY = -120
local SHOW_SKY = -117

-- Where the things in the sky are, in the sky's own measure.
Reactions.ECLIPSE = { 40, 19 }
Reactions.PLANET = { 42, 20 }
Reactions.SLEIGH = { 40, 24 }
Reactions.SNAIL = { -30, 27 }
Reactions.SUN = { 40, 14 }
Reactions.EYE = { 42, 18 }
Reactions.SIGHT = { 42, 20 }
Reactions.MOON = { 36, 22 }
Reactions.DIAL = { 40, 18 }
Reactions.REAPER = { 38, 14 }
Reactions.SERAPH = { 38, 19 }
Reactions.WYRM = { 40, 20 }

Reactions.CLOCK = 36 -- seconds the clockwork world's biggest wheels take for a turn
Reactions.GRIP = { 11, -1 } -- the hand that holds the scythe, from the reaper's middle
Reactions.WYRM_PIECES = 16 -- of the dragon's body

-- How thick the dragon is at a piece of its body, in the sky's measure.
function Reactions.wyrmFat(k: number): number
	return 3.5 * (1 - (k / Reactions.WYRM_PIECES) ^ 2.4) + 0.5
end

local LONG_CHAIN = 2 -- a chain this long is still ordinary...
local FULL_CHAIN = 9 -- ...and this long is as wild as it gets

-- The sleigh waits in front of the moon.
local ORBIT_REST = -math.pi / 2

function Reactions.new(id: string): Mood
	return {
		id = id,
		t = 0,
		chain = 0,
		count = 0,
		phase = 0,
		clear = 0,
		flow = 0,
		perfect = NEVER,
		power = 1,
		crash = NEVER,
		phased = NEVER,
		wasPhasing = false,
		spot = nil,
		seed = 1,
		orbit = ORBIT_REST,
		orbitFrom = ORBIT_REST,
		orbitTo = ORBIT_REST,
		orbitPace = 0,
		orbitTime = 4.2,
		fly = 0,
		wound = 0,
		eyeX = 0,
		eyeY = 0,
		eyeZ = 80,
		bikeX = 0,
		bikeY = 0,
		lookX = -0.7,
		lookY = -0.3,
		on = {},
		show = {},
		shown = 0,
	}
end

---------------------------------------------------------------------------------------
-- Curves

local function smooth(a: number, b: number, v: number): number
	local u = math.clamp((v - a) / (b - a), 0, 1)
	return u * u * (3 - 2 * u)
end

-- 0 up to 1 in `rise` seconds, and back down over the last `fall` of `long`.
local function swell(since: number, rise: number, long: number, fall: number): number
	return smooth(0, rise, since) * (1 - smooth(long - fall, long, since))
end

-- A number from 0 to 1 that is always the same for the same seed.
local function chance(seed: number): number
	local v = math.sin(seed * 12.9898 + 4.137) * 43758.5453
	return v - math.floor(v)
end

local function glide(from: number, to: number, up: number, down: number, dt: number): number
	return if to > from then math.min(to, from + up * dt) else math.max(to, from - down * dt)
end

local function mix(a: Rgb, b: Rgb, k: number): Rgb
	return { a[1] + (b[1] - a[1]) * k, a[2] + (b[2] - a[2]) * k, a[3] + (b[3] - a[3]) * k }
end

---------------------------------------------------------------------------------------
-- What happened

-- Where the sleigh is `since` seconds into its flight, and how fast it goes: off gently (or
-- as fast as it was going already), and slowly back to its place.
local function flight(m: Mood, since: number): (number, number)
	local u = math.clamp(since / m.orbitTime, 0, 1)
	local way = m.orbitTo - m.orbitFrom
	local kick = m.orbitPace * m.orbitTime
	local at = m.orbitFrom + kick * u * (1 - u) ^ 2 + way * u * u * (3 - 2 * u)
	local pace = (kick * (1 - u) * (1 - 3 * u) + 6 * way * u * (1 - u)) / m.orbitTime
	return at, pace
end

-- A perfect landing with this many flips. `spot` is the mountain it strikes, if any.
function Reactions.land(m: Mood, flips: number, spot: Spot?)
	-- The sleigh sets off round the moon, twice for a big one. On its way already? Then it
	-- goes on from there and still flies a whole round.
	local _, pace = flight(m, m.perfect)
	m.orbitFrom, m.orbitPace = m.orbit, pace
	local rounds = math.ceil((m.orbit - ORBIT_REST) / TAU - 0.01) + (if flips >= 3 then 2 else 1)
	m.orbitTo = ORBIT_REST + rounds * TAU
	m.orbitTime = 1.6 + 2.6 * (m.orbitTo - m.orbitFrom) / TAU
	m.perfect = 0
	m.power = math.clamp(flips, 1, 4)
	m.spot = spot
	m.seed += 1
end

function Reactions.crashed(m: Mood)
	m.crash = 0
	m.seed += 1
end

-- How long each skin's answer to a perfect landing takes.
local function perfectTime(m: Mood): number
	local id = m.id
	if id == "cosmos" then
		return 1.7 + 0.35 * m.power
	elseif id == "christmas" or id == "dragon" then
		return m.orbitTime
	elseif id == "arcade" then
		return math.max(0.5 * m.power + 0.2, 1.4)
	elseif id == "thunder" then
		return 1.3
	elseif id == "goop" then
		return 1.2 + 0.25 * m.power
	elseif id == "laser" then
		return 1.7 + 0.2 * m.power
	end
	return 3
end
Reactions.perfectTime = perfectTime

local CRASH_TIME = 4

-- The default world answers everything.
local function stirred(m: Mood, landed: boolean, crashed: boolean): boolean
	return landed or crashed or m.chain > 0 or m.phase > 0
end

-- When each role does something.
local AWAKE: { [string]: (m: Mood, landed: boolean, crashed: boolean) -> boolean } = {
	ring = function(_, landed, crashed)
		return landed or crashed
	end,
	sleigh = function()
		return true
	end,
	bulb = function(m)
		return m.chain > 0
	end,
	hearth = function(m)
		return m.phase > 0
	end,
	eyes = function(m)
		return m.phase > 0
	end,
	cap = function(_, _, crashed)
		return crashed
	end,
	clump = function(_, _, crashed)
		return crashed
	end,
	snail = function(_, landed, crashed)
		return landed or crashed
	end,
	sun = function(m, _, crashed)
		return m.chain > 0 or crashed
	end,
	pixel = function(m)
		return m.phased < 0.6
	end,
	pupil = function()
		return true
	end,
	orb = function(_, landed, crashed)
		return landed or crashed
	end,
	peek = function(m)
		return m.chain > 0
	end,
	recoil = function(m)
		return m.phase > 0
	end,
	cloud = function(m)
		return m.chain > 0 or m.clear > 0
	end,
	lava = function(m)
		return m.chain > 0
	end,
	sight = function(m, landed)
		return landed or m.phase > 0
	end,
	beam = function(m)
		return m.chain > 0 or m.phase > 0
	end,
	pane = function(_, _, crashed)
		return crashed
	end,
	edge = stirred,
	glass = stirred,
	corona = stirred,
	gear = function(m)
		return m.wound ~= 0
	end,
	hand = function(m)
		return m.wound ~= 0
	end,
	dial = stirred,
	candle = stirred,
	reaper = function(m, landed, crashed)
		return landed or crashed or m.phase > 0
	end,
	glory = stirred,
	wing = stirred,
	lamp = stirred,
	wyrm = function()
		return true
	end,
	-- Only marks where a mountain's top is.
	vent = function()
		return false
	end,
}
Reactions.AWAKE = AWAKE

-- The clockwork runs on faster in a long chain and after a perfect landing, back while you
-- phase, and stops dead when you crash. When it's over it turns on to the next whole turn, so
-- every wheel stands where it would have stood.
local function drive(m: Mood, dt: number)
	local speed = 1.6 * m.chain - 5 * m.phase
	if m.perfect < 1.6 then
		speed += (3 + m.power) * swell(m.perfect, 0.15, 1.6, 0.9)
	end
	if m.crash < 1.8 then
		speed = -TAU / Reactions.CLOCK
	end
	if math.abs(speed) > 0.02 then
		m.wound += speed * dt
		return
	end
	local left = math.round(m.wound / TAU) * TAU - m.wound
	local step = math.clamp(2 * math.abs(left), 0.6, 2.5) * dt
	m.wound = if math.abs(left) <= step then 0 else m.wound + math.sign(left) * step
end

function Reactions.step(m: Mood, dt: number, i: Input)
	dt = math.clamp(dt, 0, 0.1)
	m.t += dt
	m.count = i.chain
	m.chain = glide(m.chain, math.clamp((i.chain - LONG_CHAIN) / (FULL_CHAIN - LONG_CHAIN), 0, 1), 1.2, 0.6, dt)
	m.phase = glide(m.phase, if i.phasing then 1 else 0, 5, 2.5, dt)
	m.clear = glide(m.clear, if i.finished then 1 else 0, 0.6, 2, dt)
	m.flow = (m.flow + dt * (0.5 + 1.7 * m.chain)) % 1000
	m.perfect = math.min(m.perfect + dt, NEVER)
	m.orbit = flight(m, m.perfect)
	m.fly = glide(m.fly, if m.perfect < m.orbitTime - 0.6 then 1 else 0, 1.6, 1.3, dt)
	m.crash = math.min(m.crash + dt, NEVER)
	drive(m, dt)
	m.phased = math.min(m.phased + dt, NEVER)
	if i.phasing and not m.wasPhasing then
		m.phased = 0
	end
	m.wasPhasing = i.phasing
	m.eyeX, m.eyeY, m.eyeZ = i.eyeX, i.eyeY, math.max(i.eyeZ, 10)
	m.bikeX, m.bikeY = i.bikeX, i.bikeY
	-- The ride hardly moves on the screen, so where it's heading counts too.
	local ease = 1 - math.exp(-7 * dt)
	local toX = math.clamp((i.bikeX - i.eyeX) / 40 - 0.35, -1, 1)
	local toY = math.clamp((i.bikeY - i.eyeY) / 22 + i.bikeVy / 55, -1, 1)
	m.lookX += (toX - m.lookX) * ease
	m.lookY += (toY - m.lookY) * ease

	local landed, crashed = m.perfect < perfectTime(m), m.crash < CRASH_TIME
	for kind, awake in AWAKE do
		m.on[kind] = awake(m, landed, crashed)
	end
end

-- Where on the layer at depth `z` the ride appears to be.
local function aim(m: Mood, z: number): (number, number)
	local k = (m.eyeZ - z) / m.eyeZ
	return m.eyeX + (m.bikeX - m.eyeX) * k, m.eyeY + (m.bikeY - m.eyeY) * k
end

---------------------------------------------------------------------------------------
-- How pieces change

-- Turns the piece by `a` about the middle of its group, which is itself moved by dx, dy and
-- scaled by `size`.
local function group(p: Base, r: Role, c: Change, a: number, dx: number, dy: number, size: number)
	local ox, oy = p.x - r.cx, p.y - r.cy
	local cos, sin = math.cos(a) * size, math.sin(a) * size
	c.dx += r.cx + dx + ox * cos - oy * sin - p.x
	c.dy += r.cy + dy + ox * sin + oy * cos - p.y
	c.turn += a
	c.sx *= size
	c.sy *= size
end

local WHITE: Rgb = { 255, 255, 255 }
local SUN_COLORS: { Rgb } = { { 255, 90, 170 }, { 90, 225, 255 }, { 255, 215, 80 }, { 120, 240, 130 }, { 190, 130, 255 } }

-- 0 when the ring is whole, 1 when its pieces are furthest apart.
local function broken(since: number): number
	return (1 - (1 - math.clamp(since / 0.4, 0, 1)) ^ 3) * (1 - smooth(1.2, 2.8, since))
end

-- How far the goop's eye is squeezed shut from laughing.
local function laughing(m: Mood): number
	return swell(m.crash, 0.12, 2.8, 0.3)
end

-- After a crash the light of the default world goes out, and comes back bit by bit: `k` from
-- 0 to 1 says how late this bit is.
local function dark(m: Mood, k: number): number
	return smooth(0, 0.2, m.crash) * (1 - smooth(0, 0.25, m.crash - 1.2 - 1.8 * k))
end

local ROLES: { [string]: (p: Base, r: Role, m: Mood, c: Change) -> () } = {}

-- k = the angle on the ring.
function ROLES.ring(p, r, m, c)
	if m.perfect < perfectTime(m) then
		local lit = swell(m.perfect, 0.15, perfectTime(m), 0.8)
		-- One wave of light runs round it, or more after a bigger landing.
		local waves = math.min(m.power, 3)
		local wave = math.max(0, math.cos((r.k - m.perfect * (4 + 1.6 * m.power)) * waves)) ^ 3
		c.heat = lit * (0.25 + 0.75 * wave)
		c.sy *= 1 + lit * (0.25 + 1.3 * wave)
	end
	local out = broken(m.crash)
	if out > 0 then
		local a = math.atan2(p.y - r.cy, p.x - r.cx) + (chance(r.k * 7) - 0.5) * 1.2
		local far = (6 + 14 * chance(r.k * 3 + 1)) * out
		c.dx += math.cos(a) * far
		c.dy += math.sin(a) * far - 2 * out
		c.turn += (chance(r.k * 5 + 2) - 0.5) * 7 * out
	end
end

-- Where the sleigh is at `a` round the moon, in the sky's measure: in front at -pi/2, behind
-- at pi/2. Also how much nearer than the moon it is (-1 to 1).
local ORBIT_X, ORBIT_Y = 33, 6.5
local MOON_EDGE = 12.5
local function sleighAt(a: number): (number, number, number)
	local x, y = math.cos(a) * ORBIT_X, math.sin(a) * ORBIT_Y
	return Reactions.SLEIGH[1] + x, Reactions.SLEIGH[2] + y + 0.16 * x, -math.sin(a)
end

-- Something this far from the moon's middle is behind it, seen from here.
local function depthAt(near: number): number
	return if near < 0 then -4 else 2
end

function ROLES.sleigh(p, r, m, c)
	local s = Reactions.SKY_SCALE
	local a = m.orbit
	local x, y, near = sleighAt(a)
	-- Waiting, it hovers a little higher, and the reindeer only paw the air.
	local rest = 1 - smooth(0, 1, m.fly)
	y += rest * (3 + 0.8 * math.sin(m.t * 0.9))
	x += rest * 1.5 * math.sin(m.t * 0.5)
	local life = 1 - 0.65 * rest
	-- It turns as it goes round: all of its side in front, its nose or tail at the ends, and
	-- its other side behind the moon.
	local face = math.clamp(near * 1.7, -1, 1)
	local size = 0.9 + 0.22 * near
	local deer = math.floor(r.k)
	-- The reindeer gallop one after the other, and their legs swing.
	local beat = m.t * 8 - deer * 1.1
	local lift = if deer > 0 then 0.55 * life * math.sin(beat) * s else 0.25 * math.sin(m.t * 3) * s
	local swing = r.k - deer
	local rot = p.rot
	if swing > 0 then
		rot += 0.55 * life * math.sin(beat + (if swing < 0.4 then 0 else 2.4))
	end
	-- Climbing or diving along its way round.
	local tilt = 0.17 * face * (1 - 0.5 * rest) + 0.05 * math.sin(m.t * 1.3)
	local ox, oy = (p.x - r.cx) * face * size, (p.y - r.cy + lift) * size
	local cos, sin = math.cos(tilt), math.sin(tilt)
	c.dx = x * s + ox * cos - oy * sin - p.x
	c.dy = y * s + ox * sin + oy * cos - p.y
	c.dz = depthAt(near)
	-- A stroke seen from the side of the turn is shorter and steeper.
	local rx, ry = math.cos(rot) * face, math.sin(rot)
	c.sx = math.max(0.1, math.sqrt(rx * rx + ry * ry)) * size
	c.sy = size
	c.turn = math.atan2(ry, rx) + tilt - p.rot
	-- Dark against the moon, lit away from it.
	local away = math.sqrt((c.dx + p.x - r.cx) ^ 2 + (c.dy + p.y - r.cy) ^ 2) / s
	c.heat = if near < 0 then 1 else smooth(10.5, 14.5, away)
	-- The moon lets a little light through, so what's behind it has to go.
	if near < 0 then
		c.opacity *= smooth(MOON_EDGE - 0.6, MOON_EDGE + 0.4, away)
	end
end

-- k = where it is on the string.
function ROLES.bulb(_, r, m, c)
	local wave = (0.5 + 0.5 * math.cos((r.k / 3 - m.flow) * TAU)) ^ 2
	local k = math.min(1, m.chain * 4)
	c.opacity += (0.2 + 0.8 * wave - c.opacity) * k
	c.sx *= 1 + 0.7 * wave * k
	c.sy = c.sx
end

function ROLES.hearth(_, _, m, c)
	c.opacity *= 1 - 0.95 * m.phase
end

-- k = 0 to 1, the later ones open last. They blink now and then.
function ROLES.eyes(_, r, m, c)
	local shut = (m.t * 0.4 + r.k * 7) % 1 < 0.05
	c.opacity = if shut then 0 else 0.85 * smooth(r.k * 0.7, r.k * 0.7 + 0.3, m.phase)
end

-- The snow is gone from the branches and slowly settles again. k = a little later.
function ROLES.cap(_, r, m, c)
	c.heat = smooth(0, 0.12, m.crash - 0.35 * r.k) * (1 - smooth(2.2, CRASH_TIME - 0.1, m.crash))
end

function ROLES.clump(_, r, m, c)
	local since = m.crash - 0.35 * r.k
	if since <= 0 or since > 1.3 then
		c.opacity = 0
		return
	end
	c.dy -= 5 * since + 22 * since * since
	c.dx += (r.k - 0.5) * 5 * since
	c.opacity = 0.9 * (1 - smooth(0.6, 1.3, since))
end

-- k = 1 for the shell, 0 for what can hide in it.
function ROLES.snail(p, r, m, c)
	local flips = m.power
	local u = m.perfect / 0.5
	if u < flips then
		-- Eight poses to a flip, like a sprite.
		group(p, r, c, math.floor(u * 8) / 8 * TAU, 0, math.floor(9 * math.sin(u % 1 * math.pi) + 0.5), 1)
	end
	local hide = swell(m.crash, 0.3, 3, 0.4)
	if hide > 0 then
		if r.k == 0 then
			c.dx += (r.cx - p.x) * 0.7 * hide
			c.dy += (r.cy - p.y) * 0.7 * hide
			c.opacity *= 1 - smooth(0.4, 0.95, hide)
		else
			c.dy -= math.floor(2 * hide + 0.5)
			c.dx += math.floor(1.4 * math.sin(m.crash * 16) * math.max(0, 1 - m.crash) + 0.5)
		end
	end
end

-- k = the stripe, 0 at the top.
function ROLES.sun(_, r, m, c)
	local k = math.min(1, m.chain * 4)
	c.dy += math.floor(k * (3 + 5 * m.chain) * math.abs(math.sin(m.t * 4.2)) + 0.5)
	c.heat = 0.8 * k
	c.hot = SUN_COLORS[(math.floor(r.k / 2) + m.count) % #SUN_COLORS + 1]
	if m.crash < 3 and m.crash * 1.35 % 1 < 0.5 then
		c.opacity *= 0.12
	end
end

-- Rows of the picture slip sideways for a moment.
function ROLES.pixel(p, _, m, c)
	local step = math.floor(m.phased * 11)
	local row = math.floor(p.y / 9)
	if chance(row * 13 + step * 3) > 0.4 then
		local slip = (chance(row * 5 + step * 17) - 0.5) * 22 * (1 - m.phased / 0.6)
		c.dx += math.floor(slip / 1.5 + 0.5) * 1.5
	end
end

function ROLES.pupil(p, r, m, c)
	local wide = swell(m.perfect, 0.1, perfectTime(m), 0.35)
	local reach = 4.6 * Reactions.SKY_SCALE
	local sx, sy = 1 - 0.62 * wide, 1 + 0.32 * wide
	c.dx += m.lookX * reach + (p.x - r.cx) * (sx - 1)
	c.dy += m.lookY * reach * 0.8 + (p.y - r.cy) * (sy - 1)
	c.sx *= sx
	c.sy *= sy
	c.opacity *= 1 - laughing(m)
end

function ROLES.orb(p, r, m, c)
	local wide = swell(m.perfect, 0.1, perfectTime(m), 0.35)
	group(p, r, c, 0, 0, 0, 1 + (0.14 + 0.04 * m.power) * wide)
	c.heat = 0.25 * wide
	c.opacity = math.min(1, c.opacity * (1 + 0.3 * wide)) * (1 - 0.95 * laughing(m))
end

-- k = how long a chain it takes to open; cx is 1 for the dark middle, which looks at you.
function ROLES.peek(p, r, m, c)
	c.opacity = 0.8 * smooth(r.k, r.k + 0.12, m.chain)
	if (m.t * 0.3 + r.k * 9) % 1 < 0.04 then
		c.opacity = 0
	end
	if r.cx == 1 then
		local ax, ay = aim(m, p.z)
		local dx, dy = ax - p.x, ay - p.y
		local far = math.max(1, math.sqrt(dx * dx + dy * dy))
		c.dx += dx / far * r.cy
		c.dy += dy / far * r.cy
	end
end

-- k = 1 up, -1 down.
function ROLES.recoil(_, r, m, c)
	c.dy += r.k * 13 * m.phase
end

function ROLES.cloud(p, _, m, c)
	c.heat = 0.8 * m.chain
	c.sx *= 1 + 0.14 * m.chain
	c.sy = c.sx
	c.dx += (if p.x < m.eyeX + 30 then -1 else 1) * 60 * m.clear
	c.opacity *= 1 - smooth(0.2, 0.9, m.clear)
end

-- k = how far down the mountain it has come. The light runs down.
function ROLES.lava(p, r, m, c)
	local wave = 0.5 + 0.5 * math.cos((r.k / 5 - m.flow) * TAU)
	local k = math.min(1, m.chain * 2.5)
	c.heat = k * (0.3 + 0.7 * wave)
	-- The round joints swell with the rest, a little, so it stays one stream.
	local swollen = 1 + (0.15 + 0.3 * wave) * k
	c.sy *= swollen
	if p.shape == "disc" then
		c.sx *= swollen
	end
	c.opacity = math.min(1, c.opacity * (1 + 2.5 * wave * k))
end

-- Where the sight is, how big and how far turned: at home, on you, or looking for you.
local function sight(m: Mood): (number, number, number, number, number)
	local lost = m.phase
	local x = lost * (-34 + 34 * math.sin(m.t * 2.1))
	local y = lost * (2 + 11 * math.sin(m.t * 3.1))
	local size, turn, lock = 1 - 0.15 * lost, 0, 0
	local long = perfectTime(m)
	if m.perfect < long and lost < 0.5 then
		lock = swell(m.perfect, 0.25, long, 0.4)
		local ax, ay = aim(m, SKY)
		x += ((ax - m.eyeX) / Reactions.SKY_SCALE - Reactions.SIGHT[1] - x) * lock
		y += ((ay - m.eyeY) / Reactions.SKY_SCALE - Reactions.SIGHT[2] - y) * lock
		-- Wide open on its way, then snaps shut.
		size = 1 + 0.9 * swell(m.perfect, 0.15, 0.42, 0.14) - 0.22 * lock
		turn = -math.pi / 2 * smooth(0.1, 0.42, m.perfect)
	end
	return x, y, size, turn, lock
end

function ROLES.sight(p, r, m, c)
	local x, y, size, turn, lock = sight(m)
	local s = Reactions.SKY_SCALE
	group(p, r, c, turn, x * s, y * s, size)
	c.heat = 0.5 * lock
	c.opacity = math.min(1, c.opacity * (1 + 0.4 * lock))
	if lock > 0.05 then
		-- In front of the towers, and smaller by as much as it is nearer.
		local near = (m.eyeZ + 60) / (m.eyeZ - p.z)
		c.dx = (p.x + c.dx) * near - p.x
		c.dy = (p.y + c.dy) * near - p.y
		c.dz = -60 - SKY
		c.sx *= near
		c.sy *= near
	end
end

-- k = how long a chain it takes to turn this one; it stands on cx, cy.
function ROLES.beam(p, r, m, c)
	local a = c.turn + 0.8 * m.phase * math.sin(m.t * 3.4 + r.k * 20)
	local ax, ay = aim(m, p.z)
	local to = math.clamp(math.atan2(r.cx - ax, ay - r.cy), -1.9, 1.9)
	a += (to - a) * smooth(r.k, r.k + 0.18, m.chain) * (1 - m.phase)
	c.dx = r.cx - math.sin(a) * p.h / 2 - p.x
	c.dy = r.cy + math.cos(a) * p.h / 2 - p.y
	c.turn = a
end

-- k = the row, counted from the top. They come back from the bottom up.
function ROLES.pane(_, r, m, c)
	c.opacity *= 1 - smooth(0, 0.15, m.crash) * (1 - smooth(0, 0.12, m.crash - 1 - 0.35 * (4 - r.k)))
end

-- How bright the crystal at `x` is: a perfect landing sends light through them, outward from
-- the ride, and in a long chain it keeps running.
local function shine(m: Mood, x: number, z: number): number
	local lit = 0
	if m.perfect < perfectTime(m) then
		local from = aim(m, z)
		local delay = math.min(math.abs(x - from) / 75, 1.7)
		lit = swell(m.perfect - delay, 0.1, 1.2, 1) * math.min(1, 0.7 + 0.1 * m.power)
	end
	local run = (0.5 + 0.5 * math.cos(x * 0.05 - m.flow * 0.5 * TAU)) ^ 3
	return math.min(1, math.max(lit, run * math.min(1, m.chain * 2), 0.5 * m.phase)) * (1 - dark(m, chance(math.floor(x))))
end

function ROLES.edge(p, _, m, c)
	local lit = shine(m, p.x, p.z)
	c.opacity = math.max(c.opacity * (1 - dark(m, chance(math.floor(p.x)))), 0.9 * lit * math.min(1, 0.4 + 5 * c.opacity))
	c.sy *= 1 + 0.9 * lit
end

function ROLES.glass(p, _, m, c)
	c.heat = 0.8 * shine(m, p.x, p.z)
end

-- k = the angle on the rim.
function ROLES.corona(_, r, m, c)
	local lit = 0
	if m.perfect < perfectTime(m) then
		lit = swell(m.perfect, 0.12, 1.4 + 0.25 * m.power, 1)
	end
	-- Restless in a long chain.
	local wild = m.chain * (0.5 + 0.5 * math.sin(r.k * 5 - m.t * 6) * math.sin(r.k * 3 + m.t * 4))
	c.opacity = math.max(c.opacity, lit, wild) * (1 - dark(m, r.k / TAU % 1))
	c.heat = 0.6 * lit
	c.sy *= 1 + 0.9 * lit + 0.7 * wild
end

-- What a light that has gone out looks like.
local NIGHT: Rgb = { 26, 20, 34 }
local CANDLELIGHT: Rgb = { 255, 222, 140 }

-- The clockwork world --------------------------------------------------------------------

-- k = how many times as fast as the biggest wheel. It has turned with the works already.
function ROLES.gear(p, r, m, c)
	local a = c.turn + r.k * m.wound
	local ox, oy = p.x - r.cx, p.y - r.cy
	local cos, sin = math.cos(a), math.sin(a)
	c.dx, c.dy, c.turn = ox * cos - oy * sin - ox, ox * sin + oy * cos - oy, a
end

-- k = 1 for the short hand, 12 for the long one (which goes round four times as fast:
-- twelve times is a blur).
function ROLES.hand(p, r, m, c)
	group(p, r, c, -m.wound * (if r.k > 1 then 4 else 1), 0, 0, 1)
end

-- The light in a clock face. k = 0 for the glow about it, 1 for the face.
function ROLES.dial(_, r, m, c)
	local lit = 0
	if m.perfect < 0.45 * m.power then
		-- It strikes, once for every flip.
		lit = (1 - m.perfect / 0.45 % 1) ^ 2 * smooth(0, 0.06, m.perfect)
	end
	lit = math.max(lit, m.chain * (0.6 + 0.4 * math.sin(m.t * 5)), 0.5 * m.phase)
	c.heat = 0.32 * lit
	local out = dark(m, 0.3)
	if r.k == 0 then
		c.opacity *= (1 + 1.6 * lit) * (1 - out)
	elseif out > 0 then
		c.hot, c.heat = NIGHT, 0.7 * out
	end
end

-- The graveyard --------------------------------------------------------------------------

-- k = 0 to 1, how late it lights again after a crash.
function ROLES.candle(_, r, m, c)
	local lit = 0
	if m.perfect < perfectTime(m) then
		lit = swell(m.perfect - 0.3, 0.15, 1.6, 1)
	end
	lit = math.max(lit, m.phase, m.chain * (0.5 + 0.5 * math.sin(m.t * 6 + r.k * 20)))
	c.opacity = math.min(1, c.opacity * (1 + 0.5 * lit)) * (1 - dark(m, r.k))
	c.heat = 0.35 * lit
	c.sy *= 1 + 0.12 * lit
end

-- How far the scythe is turned: back a little, through, and slowly up again.
local function slash(m: Mood): number
	if m.perfect >= perfectTime(m) then
		return 0
	end
	local since = m.perfect
	return 0.38 * smooth(0, 0.28, since) - 1.75 * smooth(0.28, 0.46, since) + 1.37 * smooth(1, 2, since)
end

-- k = 0 the body, 1 the scythe, 2 the eyes, 3 the light round them.
function ROLES.reaper(p, r, m, c)
	local s = Reactions.SKY_SCALE
	if r.k == 1 then
		-- About the hand that holds it.
		local a = slash(m)
		local ox, oy = p.x - r.cx - Reactions.GRIP[1] * s, p.y - r.cy - Reactions.GRIP[2] * s
		local cos, sin = math.cos(a), math.sin(a)
		c.dx += ox * cos - oy * sin - ox
		c.dy += ox * sin + oy * cos - oy
		c.turn += a
	end
	-- After a crash he comes closer, and laughs.
	local laugh = swell(m.crash, 0.35, 3.2, 0.6)
	if laugh > 0 then
		local size = 1 + 0.34 * laugh
		c.dx += (p.x + c.dx - r.cx) * (size - 1)
		c.dy += (p.y + c.dy - r.cy) * (size - 1) + laugh * (1.1 * math.abs(math.sin(m.crash * 10)) - 7)
		c.sx *= size
		c.sy *= size
	end
	if r.k >= 2 then
		-- His eyes flare up, and look about for you while you phase.
		local flare = math.max(laugh, m.phase, swell(m.perfect, 0.1, 1.4, 0.8))
		local size = 1 + (if r.k == 3 then 1.1 else 0.7) * flare
		c.sx *= size
		c.sy *= size
		c.dx += 0.7 * m.phase * math.sin(m.t * 3)
	end
end

-- Above the clouds -----------------------------------------------------------------------

-- k = 0 to 1, where on a ring or an arch it is.
function ROLES.glory(_, r, m, c)
	local lit = 0
	if m.perfect < perfectTime(m) then
		lit = swell(m.perfect, 0.12, 1.8 + 0.25 * m.power, 1.3)
	end
	local run = (0.5 + 0.5 * math.cos((r.k - m.flow * 0.6) * TAU)) ^ 3 * math.min(1, 3 * m.chain)
	lit = math.max(lit, run, 0.6 * m.phase)
	c.heat = 0.6 * lit
	c.sx *= 1 + 0.12 * lit
	c.sy *= 1 + 0.6 * lit
	c.opacity = math.min(1, c.opacity * (1 + 0.6 * lit)) * (1 - 0.8 * dark(m, r.k))
end

-- k = how far this feather swings out when the wings open, and which way.
function ROLES.wing(p, r, m, c)
	local open = 0
	if m.perfect < perfectTime(m) then
		open = swell(m.perfect, 0.3, 2.2 + 0.2 * m.power, 1.2)
	end
	open = math.max(open, m.phase * (0.45 + 0.35 * math.sin(m.t * 9)), 0.4 * m.chain * (0.6 + 0.4 * math.sin(m.t * 3)))
	-- They fold round the light when you crash.
	local fold = swell(m.crash, 0.3, 3, 1.2)
	group(p, r, c, r.k * (0.34 * open - 0.3 * fold), 0, 0, 1 + 0.3 * open - 0.12 * fold)
	c.heat = 0.12 * open
	if fold > 0 then
		c.hot, c.heat = NIGHT, 0.6 * fold
	end
end

-- The lantern festival -------------------------------------------------------------------

-- k = 0 to 1, how late it lights again after a crash.
function ROLES.lamp(_, r, m, c)
	local lit = 0
	if m.perfect < perfectTime(m) then
		lit = swell(m.perfect - 0.5 * r.k, 0.2, 1.8, 1)
	end
	lit = math.max(lit, m.chain * (0.5 + 0.5 * math.sin((m.flow + r.k) * TAU)), 0.7 * m.phase)
	c.hot, c.heat = CANDLELIGHT, 0.5 * lit
	c.sx *= 1 + 0.25 * lit
	c.sy *= 1 + 0.25 * lit
	c.opacity = math.min(1, c.opacity * (1 + 0.8 * lit)) * (1 - dark(m, r.k))
end

-- The dragon's way round the moon, in the sky's measure: in front at -pi/2, close while it
-- rests and wide when it flies. Also how much nearer than the moon it is (-1 to 1).
local function wyrmAt(m: Mood, a: number): (number, number, number)
	local out = smooth(0, 1, m.fly)
	local wave = (0.9 + 1.4 * out) * math.sin(a * 3 - m.t * 1.1 - 3 * m.orbit * out)
	local x = math.cos(a) * (20 + 12 * out + wave * 0.6)
	local y = math.sin(a) * (8 + 3.5 * out) + wave
	return Reactions.WYRM[1] + x, Reactions.WYRM[2] + y + 0.3 * x, -math.sin(a)
end

local WYRM_STEP = 0.36 -- radians from one piece of its body to the next

-- k = which piece of the body, 1 behind the head and 0 the head itself. On the body, cy = 0
-- for the body, 1 for the fins and 2 for the belly.
function ROLES.wyrm(p, r, m, c)
	local s = Reactions.SKY_SCALE
	-- It stretches out in flight.
	local step = WYRM_STEP * (1 - 0.34 * smooth(0, 1, m.fly))
	local a = m.orbit + 0.5 + 0.22 * math.sin(m.t * 0.5) - step * math.max(0, r.k - 1)
	local hx, hy, near = wyrmAt(m, a)
	local bx, by = wyrmAt(m, a - step)
	local dx, dy = hx - bx, hy - by
	local len = math.max(0.01, math.sqrt(dx * dx + dy * dy))
	dx, dy = dx / len, dy / len
	-- Its back stays up: behind the moon it flies the other way.
	local face = math.clamp(dx * 2.2, -1, 1)
	local size = 0.92 + 0.16 * near
	local rot = math.atan2(dy, dx)
	local x, y
	if r.k == 0 then
		size *= 1.55
		local ox, oy = (p.x - r.cx) * size, (p.y - r.cy) * size * face
		x, y = hx * s + ox * dx - oy * dy, hy * s + ox * dy + oy * dx
		c.turn = rot + (if face < 0 then -2 * p.rot else 0)
		c.sx, c.sy = size, size
	else
		local layer = math.round(r.cy / s)
		local fat = Reactions.wyrmFat(r.k)
		local up = (if layer == 1 then 0.5 * fat + 0.8 elseif layer == 2 then -0.3 * fat else 0) * face * size
		x, y = ((hx + bx) / 2 - dy * up) * s, ((hy + by) / 2 + dx * up) * s
		c.turn = rot + (if layer == 1 and face < 0 then math.pi else 0) - p.rot
		if layer == 1 then
			c.sx, c.sy = size, size * math.max(0.1, math.abs(face))
		else
			c.sx, c.sy = (len + 0.4 + 0.3 * fat) * s / p.w, size
		end
	end
	c.dx, c.dy, c.dz = x - p.x, y - p.y, depthAt(near)
	if near < 0 then
		-- The moon lets a little light through, so what's behind it has to go.
		local away = math.sqrt((x / s - Reactions.WYRM[1]) ^ 2 + (y / s - Reactions.WYRM[2]) ^ 2)
		c.opacity *= smooth(MOON_EDGE - 0.6, MOON_EDGE + 0.6, away)
	end
end

Reactions.ROLES = ROLES

-- What a piece's role changes; `c` comes in as its usual motion left it.
function Reactions.pose(p: Base, m: Mood, c: Change)
	local r = p.role
	if r and m.on[r.kind] then
		c.hot = r.hot or WHITE
		ROLES[r.kind](p, r, m, c)
		c.opacity = math.clamp(c.opacity, 0, 1)
		c.heat = math.clamp(c.heat, 0, 1)
	end
end

---------------------------------------------------------------------------------------
-- Shows: extra pieces, drawn anew every frame

local function put(m: Mood, disc: boolean, x: number, y: number, z: number, w: number, h: number, rot: number, color: Rgb, opacity: number)
	if opacity < 0.01 or w <= 0 or h <= 0 or m.shown >= Reactions.MAX_SHOW then
		return
	end
	m.shown += 1
	local q = m.show[m.shown]
	if q == nil then
		q = {} :: any
		m.show[m.shown] = q
	end
	q.disc, q.x, q.y, q.z, q.w, q.h, q.rot, q.color, q.opacity = disc, x, y, z + 0.02 * m.shown, w, h, rot, color, math.min(opacity, 1)
end

local function line(m: Mood, ax: number, ay: number, bx: number, by: number, z: number, width: number, color: Rgb, opacity: number)
	local dx, dy = bx - ax, by - ay
	put(m, false, (ax + bx) / 2, (ay + by) / 2, z, math.sqrt(dx * dx + dy * dy) + width * 0.5, width, math.atan2(dy, dx), color, opacity)
end

-- The same in the sky's measure, about the middle of the view.
local function skyPut(m: Mood, disc: boolean, x: number, y: number, w: number, h: number, rot: number, color: Rgb, opacity: number)
	local s = Reactions.SKY_SCALE
	put(m, disc, m.eyeX + x * s, m.eyeY + y * s, SHOW_SKY, w * s, h * s, rot, color, opacity)
end

local function skyLine(m: Mood, ax: number, ay: number, bx: number, by: number, width: number, color: Rgb, opacity: number)
	local s = Reactions.SKY_SCALE
	line(m, m.eyeX + ax * s, m.eyeY + ay * s, m.eyeX + bx * s, m.eyeY + by * s, SHOW_SKY, width * s, color, opacity)
end

-- Lightning from a to b in `n` strokes, thinner toward its end.
local function bolt(m: Mood, ax: number, ay: number, bx: number, by: number, z: number, n: number, width: number, color: Rgb, opacity: number, seed: number)
	local dx, dy = bx - ax, by - ay
	local far = math.sqrt(dx * dx + dy * dy)
	local px, py = ax, ay
	for k = 1, n do
		local off = if k == n then 0 else (0.25 + 0.75 * chance(seed + k * 3.7)) * far / n * 0.42 * (if k % 2 == 0 then 1 else -1)
		local x, y = ax + dx * k / n - dy / far * off, ay + dy * k / n + dx / far * off
		line(m, px, py, x, y, z, width * (1 - 0.45 * k / n), color, opacity)
		px, py = x, y
	end
end

local function glowAt(m: Mood, x: number, y: number, z: number, size: number, color: Rgb, opacity: number)
	for k = 7, 1, -1 do
		local s = size * (k / 7) ^ 1.5
		put(m, true, x, y, z, s, s, 0, color, opacity)
	end
end

type Pal = WorldSkins.Palette
local SHOWS: { [string]: (m: Mood, p: Pal, landed: boolean) -> () } = {}

-- The default world.
SHOWS[HudSkins.CLASSIC] = function(m: Mood, p: Pal, landed: boolean)
	local cx, cy = Reactions.ECLIPSE[1], Reactions.ECLIPSE[2]
	local pale = mix(p.light, WHITE, 0.4)
	if landed then
		-- The light breaks through at one spot on the rim, like at the end of a real eclipse,
		-- and rings of light run out over the sky.
		local since = m.perfect
		local see = swell(since, 0.12, 1.5 + 0.25 * m.power, 1.2)
		local gx, gy = cx + 13.2 * math.cos(0.75), cy + 13.2 * math.sin(0.75)
		local size = 0.7 + 0.2 * m.power
		for k = 6, 1, -1 do
			local s = (1.6 + 25 * (k / 6) ^ 1.6) * size
			skyPut(m, true, gx, gy, s, s, 0, if k < 3 then WHITE else pale, (if k < 3 then 0.5 else 0.07) * see)
		end
		for k = 1, 3 do
			-- Streaks across it that end in a point.
			local long = (22 + 30 * k) * size * (0.6 + 0.4 * smooth(0, 0.4, since))
			skyPut(m, false, gx, gy, long, 1.1 / k, 0, pale, 0.4 * see)
			skyPut(m, false, gx, gy, long * 0.3, 0.8 / k, 1.1, pale, 0.35 * see)
		end
		for ring = 1, if m.power >= 3 then 2 else 1 do
			local out = (since - 0.3 * (ring - 1)) / 1.6
			if out > 0 and out < 1 then
				local far = 14 + 80 * (1 - (1 - out) ^ 2)
				local width = 1.1 * (1 - 0.6 * out)
				for i = 0, 27 do
					-- A stroke is a little longer than asked; without that they'd meet in dots.
					local a, b = i / 28 * TAU, (i + 1) / 28 * TAU - 0.5 * width / far
					skyLine(m, cx + math.cos(a) * far, cy + math.sin(a) * far, cx + math.cos(b) * far, cy + math.sin(b) * far, width, pale, 0.45 * (1 - out) ^ 1.3)
				end
			end
		end
		-- Splinters of light thrown up between the crystals.
		for i = 1, 4 + 2 * m.power do
			local seed = m.seed * 13 + i * 3
			local age = since - 0.5 * chance(seed)
			if age > 0 then
				local x = m.eyeX - 62 + 124 * chance(seed + 1)
				local y = m.eyeY - 26 + 12 * chance(seed + 2) + 26 * (1 - math.exp(-1.6 * age))
				local s = 0.7 + 0.9 * chance(seed + 3)
				put(m, false, x, y, -62, s, s, math.pi / 4 + age * (chance(seed + 4) - 0.5) * 3, pale, 0.8 * swell(age, 0.15, 2.2, 1.4))
			end
		end
	end
	-- Arcs of light circle the eclipse, one more for every step of the chain.
	if m.chain > 0 then
		for ring = 1, 3 do
			local on = smooth(0.33 * (ring - 1), 0.33 * ring, m.chain)
			local far = 13.5 + 3.4 * ring
			local from = m.t * (1.5 - 0.35 * ring) * (if ring == 2 then -1 else 1) + ring * 2
			local n = 9
			for k = 0, n - 1 do
				-- Bright and thick in front, thinning out behind.
				local a, b = from + k * 0.21, from + (k + 1) * 0.21
				local tail = (if ring == 2 then n - k else k + 1) / n
				skyLine(m, cx + math.cos(a) * far, cy + math.sin(a) * far, cx + math.cos(b) * far, cy + math.sin(b) * far, 0.25 + 0.75 * tail, pale, 0.85 * on * tail ^ 1.5)
			end
		end
	end
	-- Phasing draws light out of the ground, up into the eclipse.
	if m.phase > 0 then
		for i = 1, 15 do
			local u = (m.t * (0.45 + 0.25 * chance(i)) + chance(i + 30)) % 1
			local fromX = -100 + 200 * chance(i * 3)
			local function at(v: number): (number, number)
				local w = v * v
				return fromX + (cx - fromX) * w, -34 + (cy + 34) * (0.35 * v + 0.65 * w)
			end
			local ax, ay = at(u)
			local bx, by = at(math.min(1, u + 0.07))
			-- Into the dark disc, not over it.
			local far = math.sqrt((bx - cx) ^ 2 + (by - cy) ^ 2)
			local see = m.phase * math.sin(u * math.pi) ^ 0.5 * smooth(13.5, 17, far)
			skyLine(m, ax, ay, bx, by, 1.1, p.light, 0.25 * see)
			skyLine(m, (ax + bx) / 2, (ay + by) / 2, bx, by, 0.5, pale, 0.9 * see)
		end
	end
end

function SHOWS.cosmos(m, p)
	-- Shooting stars, more of them the longer the chain.
	if m.chain > 0 then
		for i = 1, math.ceil(m.chain * 9) do
			local every = 1.5 + 1.1 * chance(i)
			local at = m.t / every + chance(i + 40)
			local round, u = math.floor(at), at % 1 * every / 0.9
			if u < 1 then
				local seed = i * 31 + round
				local x, y = -60 + 170 * chance(seed), 34 + 26 * chance(seed + 9)
				local hx, hy = x - 85 * u, y - 36 * u
				local see = math.sin(u * math.pi) * math.min(1, m.chain * 5)
				skyLine(m, hx, hy, hx + 17, hy + 7.2, 0.35, p.detail, 0.3 * see)
				skyLine(m, hx, hy, hx + 6.5, hy + 2.75, 0.6, WHITE, 0.85 * see)
			end
		end
	end
	-- Light speed.
	if m.phase > 0 then
		for i = 1, 34 do
			local a = (i + chance(i)) / 34 * TAU
			local r = 9 + 115 * ((chance(i + 70) + m.t * 1.1) % 1) ^ 2
			local long = (2 + r * 0.4) * m.phase
			local cos, sin = math.cos(a), math.sin(a)
			skyLine(m, cos * r, 8 + sin * r, cos * (r + long), 8 + sin * (r + long), 0.22 + r * 0.004, mix(p.detail, WHITE, chance(i + 5)), 0.6 * m.phase * math.min(1, r / 30))
		end
	end
end

local GIFTS: { Rgb } = { { 225, 70, 62 }, { 80, 190, 115 }, { 100, 160, 240 }, { 240, 185, 80 } }

function SHOWS.christmas(m, p, landed)
	-- Northern lights: a curtain of strips, each fading upwards.
	if m.chain > 0 then
		local see = smooth(0, 0.6, m.chain)
		local function hem(x: number): number
			return 28 + 4 * math.sin(x * 0.047 + m.t * 0.6) + 2.4 * math.sin(x * 0.021 - m.t * 0.4)
		end
		local function tint(x: number): Rgb
			return mix({ 60, 235, 150 }, { 140, 100, 240 }, 0.5 + 0.5 * math.sin(x * 0.036 + m.t * 0.25))
		end
		-- Brighter and taller where the curtain folds.
		local function fold(x: number): number
			return 0.5 + 0.5 * math.sin(x * 0.085 + m.t * 0.9 + 1.5 * math.sin(x * 0.043 - m.t * 0.3))
		end
		-- A glowing band along the hem, then rays standing up out of it.
		for i = 0, 25 do
			local x = -105 + (i + 0.5) * 8.1
			local a, b = hem(x - 4.05), hem(x + 4.05)
			local rot = math.atan2(b - a, 8.1)
			local w = 8.2 / math.cos(rot)
			local f = fold(x)
			skyPut(m, false, x, (a + b) / 2 + 3.4, w, 6.5, rot, tint(x), (0.07 + 0.08 * f) * see)
			skyPut(m, false, x, (a + b) / 2, w, 0.6, rot, mix(tint(x), WHITE, 0.35), (0.08 + 0.22 * f) * see)
		end
		for i = 0, 43 do
			local x = -105 + 4.85 * i + 2.5 * math.sin(i * 2.4 + m.t * 0.35)
			local f = fold(x)
			local h = (9 + 12 * chance(i)) * (0.6 + 0.5 * f)
			skyPut(m, false, x, hem(x) + h / 2, 1.5 + 4 * chance(i + 50), h, -0.05, tint(x), (0.05 + 0.13 * f) * see)
		end
	end
	-- Stardust in the sleigh's wake.
	for i = 1, if m.fly > 0 then 16 else 0 do
		local at = m.orbit - 0.2 - 0.055 * i
		local x, y, near = sleighAt(at)
		-- Each speck stays where it was left, so it drifts back along the way.
		local speck = math.floor(at / 0.055)
		local u = at / 0.055 - speck
		x, y, near = sleighAt(at - u * 0.055)
		local s = Reactions.SKY_SCALE
		local fade = 1 - (i + u) / 17
		local size = (0.35 + 0.75 * chance(speck)) * s * (0.5 + 0.5 * fade)
		local px = m.eyeX + (x + 1.6 * (chance(speck + 3) - 0.5)) * s
		local py = m.eyeY + (y + 2.6 * (chance(speck + 7) - 0.5) - 1.2 * (1 - fade)) * s
		if near < 0 then
			fade *= smooth(MOON_EDGE, MOON_EDGE + 1, math.sqrt((x - Reactions.SLEIGH[1]) ^ 2 + (y - Reactions.SLEIGH[2]) ^ 2))
		end
		put(m, true, px, py, if near < 0 then -124.5 else SHOW_SKY, size, size, 0, if speck % 3 == 0 then WHITE else { 255, 205, 110 }, m.fly * fade * (0.6 + 0.4 * math.sin(m.t * 9 + speck * 2)))
	end
	-- Presents out of the sleigh.
	if landed then
		local n = 2 + 2 * m.power
		for i = 1, n do
			local out = m.orbitTime * 0.52 * i / n
			local since = m.perfect - out
			if since > 0 and since < 2.1 then
				local fromX, fromY, near = sleighAt((flight(m, out)))
				local x = fromX - 6 * near + (chance(m.seed * 9 + i) - 0.5) * 12 * since
				local y = fromY - 3 * since - 9 * since * since
				local see = 1 - smooth(1.4, 2.1, since)
				if near < 0 and math.abs(fromX - Reactions.SLEIGH[1]) < MOON_EDGE + 4 then
					see = 0 -- dropped behind the moon
				end
				local turn = since * (1.5 + 2 * chance(i)) * (if i % 2 == 0 then 1 else -1)
				skyPut(m, false, x, y, 2.8, 2.5, turn, GIFTS[i % 4 + 1], see)
				skyPut(m, false, x, y, 0.6, 2.5, turn, p.light, see)
				skyPut(m, false, x, y, 2.8, 0.6, turn, p.light, see)
			end
		end
	end
end

-- Pixel signs as blocks: x, y, w, h from the lower left, in pixels.
local SIGNS: { [string]: { { number } } } = {
	["+"] = { { 0, 2, 3, 1 }, { 1, 1, 1, 3 } },
	["1"] = { { 1, 0, 1, 5 }, { 0, 3, 1, 1 }, { 0, 0, 3, 1 } },
	["2"] = { { 0, 4, 3, 1 }, { 2, 2, 1, 2 }, { 0, 2, 3, 1 }, { 0, 0, 1, 2 }, { 0, 0, 3, 1 } },
	["3"] = { { 0, 4, 3, 1 }, { 2, 0, 1, 5 }, { 0, 2, 3, 1 }, { 0, 0, 3, 1 } },
	["4"] = { { 0, 2, 1, 3 }, { 0, 2, 3, 1 }, { 2, 0, 1, 5 } },
}

function SHOWS.arcade(m, p, landed)
	if landed and m.perfect < 1.4 then
		local up = math.floor(m.perfect * 9)
		local see = 1 - smooth(1, 1.4, m.perfect)
		local x, y = Reactions.SNAIL[1] + 9, Reactions.SNAIL[2] + 2 + up
		local px = 1.5
		for i, sign in { "+", tostring(m.power) } do
			for _, b in SIGNS[sign] do
				skyPut(m, false, x + ((i - 1) * 4 + b[1] + b[3] / 2) * px, y + (b[2] + b[4] / 2) * px, b[3] * px, b[4] * px, 0, p.light, see)
			end
		end
	end
	if m.phased < 0.6 then
		local step = math.floor(m.phased * 11)
		for i = 1, 8 do
			local seed = i * 7 + step * 19 + m.seed
			local w = 20 + 70 * chance(seed)
			skyPut(m, false, -90 + 180 * chance(seed + 1), -18 + 68 * chance(seed + 2), w, 0.8 + 2.4 * chance(seed + 3), 0, if i % 2 == 0 then p.detail else p.track, 0.3 * (1 - m.phased / 0.6))
		end
	end
end

function SHOWS.goop(m, p)
	-- The eye shut tight in an arch, shaking with laughter.
	local shut = laughing(m)
	if shut > 0 then
		local shake = 1.6 * math.abs(math.sin(m.crash * 9))
		local x, y = Reactions.EYE[1], Reactions.EYE[2] - 6 + shake
		local ax, ay = 0, 0
		for k = 0, 10 do
			local a = math.rad(20 + 14 * k)
			local bx, by = x + math.cos(a) * 13, y + math.sin(a) * 11
			if k > 0 then
				skyLine(m, ax, ay, bx, by, 0.9 + 1.7 * math.sin((k - 0.5) / 10 * math.pi), p.light, 0.8 * shut)
			end
			ax, ay = bx, by
		end
	end
end

function SHOWS.thunder(m, p, landed)
	-- The moon comes out.
	if m.clear > 0 then
		local see = smooth(0.35, 1, m.clear)
		local x, y = Reactions.MOON[1], Reactions.MOON[2]
		for k = 6, 1, -1 do
			local s = 17 + 26 * (k / 6) ^ 1.5
			skyPut(m, true, x, y, s, s, 0, p.light, 0.035 * see)
		end
		skyPut(m, true, x, y, 17, 17, 0, p.light, 0.8 * see)
		for _, c in { { -3, 3, 4 }, { 3.5, -1, 5 }, { -2, -4, 2.6 } } do
			skyPut(m, true, x + c[1], y + c[2], c[3], c[3], 0, p.skyMid, 0.22 * see)
		end
	end
	-- More lightning the longer the chain, never less than 0.9 seconds apart.
	-- Not while phasing, which has lightning of its own.
	if m.chain > 0 then
		local round, since = math.floor(m.t / 0.9), m.t % 0.9
		if m.phase == 0 and chance(round * 3 + 1) < 0.25 + 0.75 * m.chain then
			local x = -85 + 170 * chance(round * 7)
			bolt(m, m.eyeX + x, m.eyeY + 72, m.eyeX + x + 30 * (chance(round) - 0.5), m.eyeY + 8, -88, 7, 1.1, p.light, 0.75 * math.exp(-5 * since), round * 11)
		end
	end
	-- From cloud to cloud, overhead.
	if m.phase > 0 then
		local round, since = math.floor(m.t / 0.5), m.t % 0.5
		for i = 1, 2 do
			local x = -70 + 75 * (i - 1) + 30 * chance(round * 5 + i)
			bolt(m, m.eyeX + x, m.eyeY + 36 + 12 * chance(round + i * 3), m.eyeX + x + 55, m.eyeY + 36 + 12 * chance(round * 2 + i), -40, 6, 0.75, p.light, 0.8 * m.phase * math.exp(-4 * since), round * 13 + i)
		end
	end
	-- The big one, into a mountain.
	local spot = m.spot
	if landed and spot then
		local size = (m.eyeZ - spot.z) / (m.eyeZ + 42)
		local see = math.exp(-3.2 * m.perfect) * (1 - smooth(0.9, 1.3, m.perfect))
		local z = spot.z + 1.5
		glowAt(m, spot.x, spot.y, z, (24 + 14 * m.power) * size, p.light, 0.05 * see)
		for i = 1, if m.power >= 3 then 2 else 1 do
			local seed = m.seed * 17 + i * 5
			local fromX = spot.x + (24 * (chance(seed) - 0.5) + 22 * (i - 1)) * size
			bolt(m, fromX, spot.y + 78 * size, spot.x, spot.y, z, 11, (1.6 + 1 * m.power) * size, p.light, 0.22 * see, seed)
			bolt(m, fromX, spot.y + 78 * size, spot.x, spot.y, z, 11, (0.7 + 0.3 * m.power) * size, WHITE, see, seed)
		end
		for i = 1, m.power do
			local seed = m.seed * 23 + i * 9
			local y = spot.y + (14 + 20 * chance(seed)) * size
			local side = if i % 2 == 0 then 1 else -1
			bolt(m, spot.x + 2 * side, y, spot.x + side * (14 + 14 * chance(seed + 1)) * size, y - 20 * size, z, 4, 0.5 * size, p.light, 0.8 * see, seed)
		end
		-- Bits of rock knocked off.
		for i = 1, 5 + 2 * m.power do
			local vx, vy = (chance(m.seed + i * 3) - 0.5) * 50, 14 + 22 * chance(m.seed + i * 5)
			local s = 0.7 + 0.8 * chance(i)
			put(m, true, spot.x + vx * m.perfect * size, spot.y + (vy * m.perfect - 28 * m.perfect ^ 2) * size, z, s * size, s * size, 0, p.light, 0.9 * (1 - smooth(0.5, 1.2, m.perfect)))
		end
	end
end

function SHOWS.molten(m, p, landed)
	local spot = m.spot
	if not (landed and spot) then
		return
	end
	local size = (m.eyeZ - spot.z) / (m.eyeZ + 42)
	local z = spot.z + 1.5
	local since = m.perfect
	local fire = swell(since, 0.12, 2, 1.2)
	glowAt(m, spot.x, spot.y, z, (22 + 10 * m.power) * size, p.detail, 0.055 * fire)
	-- A fountain, thick at the foot.
	for i = -3, 3 do
		local h = (8 + 4 * m.power) * (1 - 0.2 * math.abs(i)) * (0.85 + 0.15 * math.sin(since * 19 + i * 2)) * fire * size
		local bx = spot.x + i * h * 0.1
		local width = (1.9 - 0.35 * math.abs(i)) * size
		-- Two strokes, so it ends in a point.
		line(m, spot.x + i * 0.35 * size, spot.y - 1.5 * size, (spot.x + bx) / 2, spot.y + h * 0.55, z, width, if math.abs(i) < 2 then p.light else p.detail, 0.9 * fire)
		line(m, (spot.x + bx) / 2, spot.y + h * 0.55, bx, spot.y + h, z, width * 0.5, p.detail, 0.8 * fire)
	end
	-- Glowing rocks, each with a tail, cooling on their way down.
	for i = 1, 6 + 4 * m.power do
		local seed = m.seed * 41 + i * 3
		local age = since - 0.55 * chance(seed)
		if age > 0 and age < 2.4 then
			local vx = (chance(seed + 1) - 0.5) * (26 + 9 * m.power)
			local vy = 20 + 5 * m.power + 12 * chance(seed + 2)
			local function at(a: number): (number, number)
				return spot.x + vx * a * size, spot.y + (vy * a - 15 * a * a) * size
			end
			local x, y = at(age)
			local bx, by = at(math.max(0, age - 0.13))
			local cool = smooth(0.3, 2.2, age)
			local color = mix(p.light, { 170, 40, 12 }, cool)
			local s = (1 + 1.1 * chance(seed + 3)) * size
			line(m, bx, by, x, y, z, s * 0.55, color, 0.4 * (1 - cool))
			put(m, true, x, y, z, s, s, 0, color, 1 - smooth(1.7, 2.4, age))
		end
	end
end

-- Letters as strokes on a grid of 2 by 4.
local LETTERS: { [string]: { { number } } } = {
	L = { { 0, 4, 0, 0 }, { 0, 0, 2, 0 } },
	O = { { 0, 0, 0, 4 }, { 0, 4, 2, 4 }, { 2, 4, 2, 0 }, { 2, 0, 0, 0 } },
	C = { { 2, 4, 0, 4 }, { 0, 4, 0, 0 }, { 0, 0, 2, 0 } },
	K = { { 0, 0, 0, 4 }, { 0, 2, 2, 4 }, { 0, 2, 2, 0 } },
	E = { { 2, 4, 0, 4 }, { 0, 4, 0, 0 }, { 0, 0, 2, 0 }, { 0, 2, 1.6, 2 } },
	D = { { 0, 0, 0, 4 }, { 0, 4, 1.3, 4 }, { 1.3, 4, 2, 3 }, { 2, 3, 2, 1 }, { 2, 1, 1.3, 0 }, { 1.3, 0, 0, 0 } },
	N = { { 0, 0, 0, 4 }, { 0, 4, 2, 0 }, { 2, 0, 2, 4 } },
}

function SHOWS.laser(m, p, landed)
	if not landed or m.phase > 0.5 then
		return
	end
	local since, long = m.perfect - 0.42, perfectTime(m) - 0.42
	if since < 0 or since > long then
		return
	end
	-- "LOCKED ON" over the sight, on and off twice a second.
	local see = (if since * 2 % 1 < 0.62 then 0.9 else 0.25) * (1 - smooth(long - 0.3, long, since))
	local x, y = sight(m)
	local s = Reactions.SKY_SCALE
	local near = (m.eyeZ + 58) / (m.eyeZ - SKY)
	local px = 1.05
	local text = "LOCKED ON"
	local left = Reactions.SIGHT[1] + x - (#text * 3 - 1) / 2 * px
	local foot = Reactions.SIGHT[2] + y + 18.5
	for i = 1, #text do
		for _, q in LETTERS[string.sub(text, i, i)] or {} do
			local function at(cx: number, cy: number): (number, number)
				return m.eyeX + (left + ((i - 1) * 3 + cx) * px) * s * near, m.eyeY + (foot + cy * px) * s * near
			end
			local ax, ay = at(q[1], q[2])
			local bx, by = at(q[3], q[4])
			line(m, ax, ay, bx, by, -58, 0.7 * s * near, p.detail, see)
		end
	end
end

function SHOWS.nature(m, p, landed)
	-- Fireflies rise out of the bushes.
	if landed then
		local since = m.perfect
		for i = 1, 9 + 4 * m.power do
			local seed = m.seed * 13 + i * 3
			local x = m.eyeX - 62 + 124 * chance(seed) + 3 * math.sin(since * 2 + i)
			local y = m.eyeY - 16 + 14 * chance(seed + 1) + since * (7 + 9 * chance(seed + 2)) + 1.5 * math.sin(since * 3 + i * 2)
			local see = swell(since - 0.3 * chance(seed + 4), 0.4, 2.7, 1) * (0.65 + 0.35 * math.sin(since * 5 + i))
			put(m, true, x, y, -41, 3.2, 3.2, 0, p.light, 0.12 * see)
			put(m, true, x, y, -41, 1, 1, 0, p.light, 0.95 * see)
		end
	end
end

function SHOWS.water(m, p, landed)
	if not landed then
		return
	end
	local since = m.perfect
	-- A shoal darts past, faster than you.
	local color = mix(p.skyLow, p.light, 0.6)
	for i = 1, 4 + 2 * m.power do
		local seed = i * 7
		local x = m.eyeX - 105 + 88 * since - 7 * i + 5 * chance(seed)
		local y = m.eyeY + 17 + 14 * (chance(seed + 1) - 0.5) + 2.5 * math.sin(since * 3 + i * 0.6)
		local s = 1.6 + chance(seed + 2)
		local see = 0.75 * swell(since, 0.15, 3, 0.5)
		local flap = 0.35 * math.sin(since * 16 + i)
		put(m, true, x + s * 0.35, y, -60, s * 1.25, s * 1.25, 0, color, see)
		put(m, true, x - s * 0.45, y, -60, s * 0.8, s * 0.8, 0, color, see)
		line(m, x - s * 0.8, y, x - s * 1.7, y + s * (0.6 + flap), -60, s * 0.35, color, see)
		line(m, x - s * 0.8, y, x - s * 1.7, y - s * (0.6 - flap), -60, s * 0.35, color, see)
	end
	for i = 1, 8 + 4 * m.power do
		local seed = m.seed * 11 + i * 3
		local age = since - 0.6 * chance(seed)
		if age > 0 then
			local x = m.eyeX - 55 + 110 * chance(seed + 1) + 1.5 * math.sin(age * 4 + i)
			local y = m.eyeY - 18 + age * (14 + 12 * chance(seed + 2))
			local s = 0.8 + 1.8 * chance(seed + 3)
			local see = swell(age, 0.3, 2.4, 0.7)
			put(m, true, x, y, -41, s, s, 0, p.light, 0.28 * see)
			put(m, true, x + s * 0.2, y + s * 0.2, -41, s * 0.3, s * 0.3, 0, p.light, 0.8 * see)
		end
	end
end

-- An arc of light about x, y in the sky, bright in front and thinning out behind.
local function comet(m: Mood, x: number, y: number, far: number, from: number, n: number, step: number, width: number, color: Rgb, opacity: number)
	for k = 0, n - 1 do
		local a, b = from + k * step, from + (k + 1) * step
		local tail = (k + 1) / n
		skyLine(m, x + math.cos(a) * far, y + math.sin(a) * far, x + math.cos(b) * far, y + math.sin(b) * far, width * (0.3 + 0.7 * tail), color, opacity * tail ^ 1.5)
	end
end

function SHOWS.clockwork(m, p, landed)
	local cx, cy = Reactions.DIAL[1], Reactions.DIAL[2]
	local pale = mix(p.detail, WHITE, 0.55)
	if landed then
		-- A crash after it puts an end to it.
		local hush = if m.crash <= m.perfect then 1 - smooth(0, 0.25, m.crash) else 1
		-- It strikes, and rings of sound run out over the sky.
		for i = 1, math.min(m.power, 2) do
			local out = (m.perfect - 0.45 * (i - 1)) / 1.5
			if out > 0 and out < 1 then
				local far, width = 21 + 74 * (1 - (1 - out) ^ 2), 1 - 0.6 * out
				for k = 0, 27 do
					local a, b = k / 28 * TAU, (k + 1) / 28 * TAU - 0.5 * width / far
					skyLine(m, cx + math.cos(a) * far, cy + math.sin(a) * far, cx + math.cos(b) * far, cy + math.sin(b) * far, width, pale, 0.5 * hush * (1 - out) ^ 1.3)
				end
			end
		end
		-- Gold dust thrown up out of the works.
		for i = 1, 6 + 3 * m.power do
			local seed = m.seed * 13 + i * 3
			local age = m.perfect - 0.5 * chance(seed)
			if age > 0 then
				local x = m.eyeX - 62 + 124 * chance(seed + 1)
				local y = m.eyeY - 30 + 40 * chance(seed + 2) * (1 - math.exp(-2 * age)) - 3 * age * age
				local see = swell(age, 0.12, 2.3, 1.5) * (0.75 + 0.25 * math.sin(age * 9 + i)) * hush
				local size = 1.6 + 1.6 * chance(seed + 3)
				put(m, false, x, y, -58, size, 0.3, 0, pale, 0.9 * see)
				put(m, false, x, y, -58, size, 0.3, math.pi / 2, pale, 0.9 * see)
			end
		end
	end
	-- Light runs round the dial with the works.
	if m.chain > 0 then
		for i = 1, 3 do
			local way = if i == 2 then 1 else -1
			comet(m, cx, cy, 20.8 + 3 * (i - 1), way * m.t * (2.2 - 0.4 * i) + i * 2.1, 10, way * 0.17, 1, pale, 0.85 * smooth(0.3 * (i - 1), 0.3 * i, m.chain))
		end
	end
	-- Time runs back: everything is drawn into the dial.
	if m.phase > 0 then
		for i = 1, 26 do
			local u = (m.t * (0.5 + 0.3 * chance(i)) + chance(i + 30)) % 1
			local a = chance(i * 3) * TAU + 2.4 * u
			local far = 22 + 92 * (1 - u) ^ 1.5
			local b = a + 0.05 + 2.2 / far
			skyLine(m, cx + math.cos(a) * far, cy + math.sin(a) * far, cx + math.cos(b) * (far - 1.5), cy + math.sin(b) * (far - 1.5), 0.3 + 0.012 * far, pale, 0.6 * m.phase * math.sin(u * math.pi))
		end
	end
	-- A spring jumps out, and a few cogs go with it.
	if m.crash < 2.2 then
		local since = m.crash
		local see = 1 - smooth(1.7, 2.2, since)
		local out = 16 * smooth(0, 0.12, since) * (1 + 0.5 * math.exp(-2.2 * since) * math.sin(since * 17))
		local lean = 0.75 + 0.2 * math.sin(since * 9) * math.exp(-1.5 * since)
		local ax, ay = cx - 12, cy + 12
		for k = 1, 16 do
			local side = if k == 16 then 0 elseif k % 2 == 0 then 2.6 else -2.6
			local u = k / 16 * out
			local bx = cx - 12 - math.sin(lean) * u + math.cos(lean) * side
			local by = cy + 12 + math.cos(lean) * u + math.sin(lean) * side
			skyLine(m, ax, ay, bx, by, 0.6, if k % 2 == 0 then p.light else pale, 0.95 * see)
			ax, ay = bx, by
		end
		for i = 1, 4 do
			local vx, vy = -26 + 15 * i - 10 * chance(m.seed + i), 24 + 14 * chance(m.seed * 3 + i)
			local x, y = cx - 6 + vx * since, cy + 6 + vy * since - 34 * since * since
			local turn, size = since * (5 + 3 * i), 3 + 1.6 * chance(i)
			for k = 0, 3 do
				skyPut(m, false, x, y, size * 1.3, size * 0.28, turn + k * math.pi / 4, p.light, see)
			end
			skyPut(m, true, x, y, size, size, 0, mix(p.light, p.detail, 0.35), see)
			skyPut(m, true, x, y, size * 0.45, size * 0.45, 0, p.skyTop, see)
		end
	end
end

-- A ghost at x, y that flies toward `way`: a head, and a tail that waves behind it.
local function ghost(m: Mood, x: number, y: number, z: number, size: number, way: number, color: Rgb, opacity: number, seed: number)
	local hollow: Rgb = { 4, 16, 14 }
	for k = 4, 1, -1 do
		local s = size * (1 - 0.18 * k)
		local wave = 0.13 * k * math.sin(m.t * 6 + seed - k * 0.9)
		put(m, true, x - way * size * 0.42 * k, y + size * (wave - 0.12 * k), z, s, s, 0, color, opacity * (0.62 - 0.13 * k))
	end
	put(m, true, x, y, z, size, size, 0, color, opacity)
	local front = x + way * size * 0.12
	for s = -1, 1, 2 do
		put(m, true, front + s * size * 0.19, y + size * 0.08, z, size * 0.22, size * 0.22, 0, hollow, opacity)
	end
	put(m, true, front, y - size * 0.24, z, size * 0.26, size * 0.26, 0, hollow, opacity)
end

function SHOWS.reaper(m, p, landed)
	local pale = mix(p.detail, WHITE, 0.6)
	if landed then
		-- The cut: a crescent of light across the sky for each flip, up to three.
		for i = 1, math.min(m.power, 3) do
			local since = m.perfect - 0.3 - 0.16 * (i - 1)
			if since > 0 and since < 1.3 then
				local x, y = -6 + 13 * i, -4 - 9 * i
				local tilt, n = 0.5 * i - 1, 11
				local shown = smooth(0, 0.14, since)
				local see = 1 - smooth(0.3, 1.3, since)
				local ax, ay = 0, 0
				for k = 0, n do
					local a = math.pi * (0.98 - 0.8 * k / n * shown) + tilt
					local bx, by = x + math.cos(a) * 62, y + math.sin(a) * 50
					if k > 0 then
						local fat = math.sin((k - 0.5) / n * math.pi) ^ 1.3
						skyLine(m, ax, ay, bx, by, 0.4 + 4.4 * fat, p.detail, 0.22 * see)
						skyLine(m, ax, ay, bx, by, 0.2 + 1.5 * fat, pale, 0.9 * see)
					end
					ax, ay = bx, by
				end
			end
		end
	end
	-- They climb out of their graves, more of them the longer the chain.
	if m.chain > 0 then
		for i = 1, math.ceil(m.chain * 5) do
			local at = m.t / (3.2 + chance(i)) + chance(i + 20)
			local u, round = at % 1, math.floor(at)
			local seed = i * 17 + round * 5
			local x = m.eyeX - 60 + 122 * chance(seed) + 5 * math.sin(m.t * 1.4 + i)
			local see = 0.62 * math.min(1, m.chain * 5) * math.sin(u * math.pi)
			ghost(m, x, m.eyeY - 30 + 62 * u, -48, 4 + 2.4 * chance(seed + 2), if math.cos(m.t * 1.4 + i) > 0 then 1 else -1, pale, see, i)
		end
	end
	-- While you phase the souls go with you.
	if m.phase > 0 then
		for i = 1, 4 do
			local u = (m.t * (0.5 + 0.2 * chance(i)) + chance(i + 9)) % 1
			local y = m.eyeY - 14 + 44 * chance(i * 7) + 4 * math.sin(u * 9 + i)
			ghost(m, m.eyeX - 85 + 170 * u, y, -50, 4.5 + 2 * chance(i + 3), 1, p.detail, 0.6 * m.phase * math.sin(u * math.pi), i)
		end
		for i = 1, 10 do
			local u = (m.t * (0.9 + 0.5 * chance(i + 50)) + chance(i + 60)) % 1
			local x, y = m.eyeX - 95 + 190 * u, m.eyeY - 22 + 58 * chance(i * 5)
			put(m, false, x, y, -49, 12 + 10 * chance(i), 0.35, 0, p.detail, 0.4 * m.phase * math.sin(u * math.pi))
		end
	end
end

-- A feather lying at `a`: its vane, narrower toward the tip, and the quill through it.
local function feather(m: Mood, x: number, y: number, z: number, size: number, a: number, color: Rgb, quill: Rgb, opacity: number)
	local cos, sin = math.cos(a), math.sin(a)
	put(m, false, x, y, z, size, size * 0.26, a, color, opacity)
	put(m, false, x + cos * size * 0.45, y + sin * size * 0.45, z, size * 0.5, size * 0.15, a, color, opacity)
	put(m, false, x - cos * size * 0.2, y - sin * size * 0.2, z, size * 1.5, size * 0.06, a, quill, opacity)
end

function SHOWS.seraph(m, p, landed)
	local cx, cy = Reactions.SERAPH[1], Reactions.SERAPH[2]
	local pale = mix(p.detail, WHITE, 0.6)
	if landed then
		-- Rays burst out of it...
		local see = swell(m.perfect, 0.15, 1.7 + 0.2 * m.power, 1.3)
		for i = 1, 13 do
			local a = (i + 0.4 * chance(i)) / 13 * TAU + 0.12 * m.perfect
			local far = 24 + (30 + 12 * m.power) * smooth(0, 0.6, m.perfect) * (0.6 + 0.4 * chance(i + 5))
			local cos, sin = math.cos(a), math.sin(a)
			skyLine(m, cx + cos * 23, cy + sin * 23, cx + cos * far, cy + sin * far, 0.9, pale, 0.24 * see)
			skyLine(m, cx + cos * 23, cy + sin * 23, cx + cos * (12 + far * 0.55), cy + sin * (12 + far * 0.55), 0.45, WHITE, 0.6 * see)
		end
		-- ...and feathers rain down.
		for i = 1, 4 + 2 * m.power do
			local seed = m.seed * 19 + i * 3
			local age = m.perfect - 0.8 * chance(seed)
			if age > 0 then
				local swing = age * 2.6 + i
				local x = m.eyeX - 60 + 120 * chance(seed + 1) + 5 * math.sin(swing)
				local y = m.eyeY + 40 - 14 * chance(seed + 2) - 17 * age
				feather(m, x, y, -44, 2.6 + 1.6 * chance(seed + 3), 0.7 * math.sin(swing + 1.2), pale, p.detail, 0.85 * swell(age, 0.3, 2.2, 0.9))
			end
		end
	end
	-- Rings of light open about it, one inside the other.
	if m.chain > 0 then
		for i = 1, 3 do
			local way = if i == 2 then -1 else 1
			comet(m, cx, cy, 21 + 5 * i, m.t * (1.7 - 0.35 * i) * way + 2 * i, 15, way * 0.2, 0.9, pale, 0.9 * smooth(0.33 * (i - 1), 0.33 * i, m.chain))
		end
	end
	-- Pillars of light stand up out of the clouds.
	if m.phase > 0 then
		for i = 1, 14 do
			local u = (m.t * (0.7 + 0.4 * chance(i)) + chance(i + 30)) % 1
			local x = m.eyeX - 70 + 140 * chance(i * 3)
			local y, long = m.eyeY - 44 + 84 * u, 14 + 18 * chance(i + 7)
			local see = m.phase * math.sin(u * math.pi)
			put(m, false, x, y, -46, 1.5, long, 0, p.detail, 0.13 * see)
			put(m, false, x, y, -46, 0.35, long * 0.8, 0, pale, 0.7 * see)
		end
	end
	-- It loses a few feathers in a crash.
	if m.crash < 3 then
		local s = Reactions.SKY_SCALE
		for i = 1, 4 do
			local age = m.crash - 0.16 * i
			if age > 0 then
				local x = cx - 18 + 8 * i + 3 * math.sin(age * 3 + i)
				local y = cy + 4 - 5 * chance(i) - 13 * age
				feather(m, m.eyeX + x * s, m.eyeY + y * s, SHOW_SKY, 3.4 * s, 0.8 * math.sin(age * 3 + i + 1), p.light, p.far, 0.9 * swell(age, 0.15, 1.8, 0.8))
			end
		end
	end
end

local FIREWORKS: { Rgb } = { { 255, 196, 88 }, { 255, 96, 84 }, { 96, 236, 178 }, { 255, 150, 196 } }

-- Sparks fly out fast, then hang and fall while they go dark.
local function firework(m: Mood, x: number, y: number, since: number, size: number, rays: number, color: Rgb, seed: number)
	if since <= 0 or since > 1.9 then
		return
	end
	local out = size * (1 - math.exp(-3.4 * since))
	local before = size * (1 - math.exp(-3.4 * math.max(0, since - 0.22)))
	local see = 1 - smooth(0.9, 1.9, since)
	local fall = 4.5 * since * since
	local turn = chance(seed) * TAU
	for i = 1, rays do
		local a = turn + i / rays * TAU
		local far = if i % 2 == 0 then 1 else 0.68
		local cos, sin = math.cos(a) * far, math.sin(a) * far
		local tx, ty = x + cos * out, y + sin * out - fall
		skyLine(m, x + cos * before, y + sin * before - fall * 0.7, tx, ty, 0.5, color, 0.75 * see)
		skyPut(m, true, tx, ty, 1.1, 1.1, 0, mix(color, WHITE, 0.6), see)
	end
	local flash = 1 - since / 0.35
	if flash > 0 then
		skyPut(m, true, x, y, size * 0.5, size * 0.5, 0, color, 0.3 * flash)
		skyPut(m, true, x, y, size * 0.2, size * 0.2, 0, WHITE, 0.7 * flash)
	end
end

function SHOWS.dragon(m, p, landed)
	if landed then
		-- Fireworks, one for each flip.
		for i = 1, m.power do
			local seed = m.seed * 7 + i * 3
			local x, y = -44 + 27 * (i - 1) + 10 * chance(seed), 24 + 14 * chance(seed + 1)
			local since = m.perfect - 0.32 * (i - 1)
			if since > 0 and since < 0.4 then
				-- The rocket on its way up.
				local at = y - 46 * (1 - since / 0.4) ^ 1.6
				skyLine(m, x, at - 7, x, at, 0.5, p.detail, 0.8)
			end
			firework(m, x, y, since - 0.4, 13 + 2 * m.power, 12, FIREWORKS[(m.seed + i) % #FIREWORKS + 1], seed)
		end
	elseif m.chain > 0 then
		-- Small ones far off for as long as the chain goes on.
		for i = 1, 3 do
			local at = m.t / 2.1 + i / 3
			local round = math.floor(at)
			local seed = round * 11 + i * 29
			if chance(seed + 4) < 0.3 + 0.7 * m.chain then
				firework(m, -62 + 78 * chance(seed), 18 + 20 * chance(seed + 1), at % 1 * 2.1, 6 + 4 * chance(seed + 2), 10, FIREWORKS[(round + i) % #FIREWORKS + 1], seed)
			end
		end
	end
	-- A storm of petals.
	if m.phase > 0 then
		for i = 1, 28 do
			local u = (m.t * (0.7 + 0.5 * chance(i)) + chance(i + 30)) % 1
			local x = m.eyeX + 80 - 160 * u
			local y = m.eyeY - 26 + 62 * chance(i * 3) + 5 * math.sin(u * 8 + i) - 8 * u
			local size = 1 + 1.1 * chance(i + 7)
			local tint: Rgb = if i % 4 == 0 then { 255, 214, 222 } else { 255, 140, 172 }
			put(m, i % 2 == 0, x, y, if i % 3 == 0 then -39 else -56, size, size * 0.55, m.t * (3 + 3 * chance(i)) + i, tint, 0.85 * m.phase * math.sin(u * math.pi))
		end
		for i = 1, 8 do
			local u = (m.t * (1 + 0.5 * chance(i + 80)) + chance(i + 90)) % 1
			put(m, false, m.eyeX + 90 - 180 * u, m.eyeY - 20 + 52 * chance(i * 7), -57, 16 + 10 * chance(i), 0.3, 0.05, { 255, 170, 190 }, 0.35 * m.phase * math.sin(u * math.pi))
		end
	end
end

-- Fills m.show; m.shown says how many there are.
function Reactions.draw(m: Mood)
	m.shown = 0
	local show = SHOWS[m.id]
	if show then
		show(m, WorldSkins.get(m.id).palette, m.perfect < perfectTime(m))
	end
end

return Reactions
