--!strict
-- Short looping versions of the win animations, for the shop's hover previews.
-- Pure maths: for a time in the loop it says where the ride, the finish bar and the
-- effects are. The shop draws that in a small 3D window; the real animation (client/WinFx)
-- runs on the level and is not touched.
--
-- Preview space: the ground is at y = 0, the ride's pivot sits WHEEL above it, and
-- the window looks at x = 0. Every loop starts and ends on the same frame (ride parked
-- just left of centre, bar standing to its right) so it can repeat without a jump.

local CutStorm = require("./CutStorm")
local DragonRide = require("./DragonRide")
local HellPit = require("./HellPit")
local SnowGlobe = require("./SnowGlobe")

local WinPreview = {}

export type Kind = "monster" | "reassemble" | "squish" | "breakthrough" | "fireworks" | "liftoff" | "slam" | "blackhole" | "headon" | "cuts" | "dragon" | "snowglobe" | "naughty"

export type Pose = {
	x: number, -- ride pivot
	y: number,
	angle: number, -- ride roll, radians
	sx: number, -- ride scale along its length (and depth)
	sy: number, -- ride scale in height (squish flattens this)
	burst: number, -- 0 = in one piece, 1 = pieces thrown fully apart
	tint: number, -- 0 = own colours, 1 = glowing white
	barX: number, -- foot of the finish bar
	barTilt: number, -- radians, falls towards -x (onto the ride)
	barBreak: number, -- 0 = whole, 1 = its pieces thrown apart
	barFade: number, -- 0 = solid, 1 = gone
	flash: number, -- white flash over the window, 0..1
	fire: number, -- ground and wheel flames, 0..1
	won: number, -- the YOU WON caption, 0..1
	hide: number, -- 0 = ride shown, 1 = ride hidden (it fades back in at the start of a loop)
	ring: number, -- shockwave on the ground at the ride: 0 = none, grows and fades out by 1
	fw: number, -- fireworks show, 0 = none .. 1 = over (see WinPreview.shells)
	vortex: number, -- black hole size at HOLE_X/HOLE_Y, 0..1
	thrust: number, -- rocket flame out of the back of the ride, 0..1
	front: number, -- where it's seen from: 0 = the side, 1 = dead ahead of the ride
	jets: number, -- fire jets either side of the ride, 0..1
	zoom: number, -- how close the camera is on the ride, 0..1
	cuts: number, -- the storm of cuts through the bar (WinPreview.CUTS), 0 = none .. 1 = all of them
	dragon: number, -- how far along its path the dragon's head is (WinPreview.DRAGON), 0 = not there .. 1
	roar: number, -- the fire it breathes, 0..1
	eyes: number, -- before it comes, its eyes under the ground: 0 = not there, opening .. 1 = about to burst out
	z: number, -- how far the ride is towards you
	turn: number, -- which way it faces, radians about the upright: 0 = right
	chain: number, -- Krampus's chains round the ride, 0..1
	krampus: number, -- how far out of his pit he is (WinPreview.PIT), 0..1
	fall: number, -- how far down the pit the view has gone, 0..1
	den: number, -- how far he has come up behind the slab at the bottom, 0..1
	tree: number, -- the Christmas tree's growth (WinPreview.TREE), 0..1
	strung: number, -- how far up it the lights are hung, 0..1
	lit: number, -- they and the star are on, 0..1
	globe: number, -- the view closes down to the snow globe, 0..1
}

-- One firework: a rocket climbing to (x, y) and then bursting there.
export type Shell = {
	x: number,
	y: number, -- where the head is now (climbing) or where it burst
	burst: number, -- 0 = still climbing, then 0..1 through the burst (1 = faded)
	color: number, -- index into the view's palette
}

WinPreview.PERIOD = 3.4 -- seconds per loop
WinPreview.WHEEL = 1.0 -- pivot height above the ground (matches Config.Bike.wheelRadius)
WinPreview.BAR_HEIGHT = 7
WinPreview.START_X = -1.5
WinPreview.BAR_X = 2.2
-- Frame shown while the card is not hovered: the ride parked at the bar.
WinPreview.POSTER_T = 0
-- Where the black hole opens.
WinPreview.HOLE_X = 3.2
WinPreview.HOLE_Y = 2.6
-- The cuts through the bar, and the dragon's path (from DRAGON_X).
WinPreview.CUTS = CutStorm.new(WinPreview.BAR_X, 3.2, 4.2)
WinPreview.DRAGON = DragonRide.path(0.143)
WinPreview.DRAGON_X = WinPreview.START_X - 2
-- Krampus's pit and the Christmas tree: where they are, and how big.
WinPreview.PIT = HellPit.new(0.2, 15)
WinPreview.PIT_X = 0.5
WinPreview.TREE = 0.16
WinPreview.TREE_X = 0.5

local W = WinPreview.WHEEL
local FADE_OUT = 0.3 -- last part of the loop: everything eases back to the start frame

local function clamp01(u: number): number
	return math.clamp(u, 0, 1)
end

local function smooth(u: number): number
	u = clamp01(u)
	return u * u * (3 - 2 * u)
end

local function easeOutBack(u: number): number
	u = clamp01(u)
	local c = 1.70158
	return 1 + (c + 1) * (u - 1) ^ 3 + c * (u - 1) ^ 2
end

local function pulse(t: number, at: number, length: number): number
	local d = t - at
	if d < 0 or d > length then
		return 0
	end
	return 1 - d / length
end

local function rest(): Pose
	return {
		x = WinPreview.START_X,
		y = W,
		angle = 0,
		sx = 1,
		sy = 1,
		burst = 0,
		tint = 0,
		barX = WinPreview.BAR_X,
		barTilt = 0,
		barBreak = 0,
		barFade = 0,
		flash = 0,
		fire = 0,
		won = 0,
		hide = 0,
		ring = 0,
		fw = 0,
		vortex = 0,
		thrust = 0,
		front = 0,
		jets = 0,
		zoom = 0,
		cuts = 0,
		dragon = 0,
		roar = 0,
		eyes = 0,
		z = 0,
		turn = 0,
		chain = 0,
		krampus = 0,
		fall = 0,
		den = 0,
		tree = 0,
		strung = 0,
		lit = 0,
		globe = 0,
	}
end

local function lerp(a: number, b: number, u: number): number
	return a + (b - a) * u
end

-- Blend every field of `p` back towards the start frame by `u` (0..1).
local function towardsRest(p: Pose, u: number): Pose
	if u <= 0 then
		return p
	end
	local r = rest()
	-- A ride that has left the window comes back by fading in at the start, not by sliding.
	local far = math.abs(p.x - r.x) > 6 or p.y - r.y > 7
	return {
		x = if far then r.x else lerp(p.x, r.x, u),
		y = if far then r.y else lerp(p.y, r.y, u),
		angle = if far then r.angle else lerp(p.angle, r.angle, u),
		sx = lerp(p.sx, r.sx, u),
		sy = lerp(p.sy, r.sy, u),
		burst = lerp(p.burst, r.burst, u),
		tint = lerp(p.tint, r.tint, u),
		barX = r.barX,
		barTilt = r.barTilt,
		barBreak = r.barBreak,
		-- The bar fades back in where it started instead of sliding there.
		barFade = lerp(math.max(p.barFade, 1 - u), r.barFade, u),
		flash = lerp(p.flash, r.flash, u),
		fire = lerp(p.fire, r.fire, u),
		won = lerp(p.won, r.won, u),
		hide = if far then 1 - u else lerp(p.hide, r.hide, u),
		-- A finished shockwave (1) is invisible, so it can drop straight back to none.
		ring = if p.ring >= 1 then 0 else lerp(p.ring, 0, u),
		fw = if p.fw >= 1 then 0 else lerp(p.fw, 0, u),
		vortex = lerp(p.vortex, 0, u),
		thrust = lerp(p.thrust, 0, u),
		front = lerp(p.front, 0, u),
		jets = lerp(p.jets, 0, u),
		zoom = lerp(p.zoom, 0, u),
		-- By now the cuts have gone, and the dragon goes with its rider.
		cuts = 0,
		dragon = 0,
		roar = 0,
		eyes = 0,
		z = lerp(p.z, r.z, u),
		turn = lerp(p.turn, r.turn, u),
		chain = lerp(p.chain, r.chain, u),
		krampus = lerp(p.krampus, r.krampus, u),
		fall = lerp(p.fall, r.fall, u),
		den = lerp(p.den, r.den, u),
		tree = lerp(p.tree, r.tree, u),
		strung = lerp(p.strung, r.strung, u),
		lit = lerp(p.lit, r.lit, u),
		globe = lerp(p.globe, r.globe, u),
	}
end

-- The bar tips over onto the ride and squishes it flat; YOU WON pops out of it.
local function squish(t: number): Pose
	local p = rest()
	local fall = clamp01((t - 0.35) / 0.45)
	-- It comes to rest lying across the flattened ride, not flat on the ground.
	local lying = math.pi / 2 - 0.16
	p.barTilt = lying * fall * fall
	local hit = 0.8
	if t >= hit then
		-- Squashed, with a wobble that settles.
		local d = t - hit
		local wobble = math.exp(-d * 6) * math.sin(d * 26)
		p.sy = 0.28 + 0.12 * wobble
		p.sx = 1.35 - 0.12 * wobble
		p.y = W * p.sy
		-- The bar bounces a little where it landed.
		p.barTilt = lying - 0.08 * math.exp(-d * 8) * math.abs(math.sin(d * 18))
	end
	p.flash = 0.6 * pulse(t, hit, 0.15)
	p.won = smooth((t - 1.15) / 0.3)
	return p
end

-- Ride back, then smash through the bar and keep going in flames.
local function breakthrough(t: number): Pose
	local p = rest()
	local hit = 0.85
	if t < 0.3 then
		-- Roll back for a run-up.
		p.x = WinPreview.START_X - 5.5 * smooth(t / 0.3)
	elseif t < hit then
		local u = (t - 0.3) / (hit - 0.3)
		p.x = lerp(WinPreview.START_X - 5.5, WinPreview.BAR_X - 1.6, u * u)
	else
		local d = t - hit
		p.x = WinPreview.BAR_X - 1.6 + 14 * d
		p.angle = 0.12 * math.exp(-d * 5) * math.sin(d * 20) -- kicks up on impact
		p.fire = math.min(1, d * 6)
		p.barBreak = clamp01(d / 0.6) ^ 0.5
		p.barFade = clamp01((d - 0.4) / 0.4)
	end
	p.flash = 0.7 * pulse(t, hit, 0.18)
	p.won = smooth((t - 1.1) / 0.3)
	return p
end

-- Blow apart, slam back together up high, then hang there swinging and glowing.
local function reassemble(t: number): Pose
	local p = rest()
	local blast, slam = 0.25, 1.05
	if t >= blast and t < slam then
		local u = (t - blast) / (slam - blast)
		-- Fly out fast, hang, then get pulled back in.
		p.burst = if u < 0.45 then math.sin(u / 0.45 * math.pi / 2) else 1 - smooth((u - 0.45) / 0.55) ^ 2
		p.y = W + 2.2 * smooth(u)
	elseif t >= slam then
		local d = t - slam
		p.y = W + 2.2
		p.angle = 0.45 * math.exp(-d * 0.9) * math.sin(d * 4.2)
		p.tint = 0.55 + 0.25 * math.sin(d * 9)
	end
	p.flash = math.max(pulse(t, blast, 0.15) * 0.6, pulse(t, slam, 0.2))
	p.won = smooth((t - 1.3) / 0.3)
	return p
end

-- The bar sweeps back past you, you flash white and grow into a huge glowing truck.
local function monster(t: number): Pose
	local p = rest()
	local sweep = clamp01(t / 0.45)
	p.barX = WinPreview.BAR_X - 12 * sweep * sweep
	p.barFade = sweep
	p.tint = smooth(t / 0.45)
	local grow = 0.5
	if t >= grow then
		local g = clamp01((t - grow) / 0.7)
		local s = 1 + 1.1 * easeOutBack(g)
		p.sx, p.sy = s, s
		p.y = W * s
		p.x = WinPreview.START_X + 0.8 * math.max(0, t - 1.3)
		p.tint = 0.35 + 0.3 * math.max(0, math.sin((t - grow) * 7))
		p.fire = clamp01((t - 0.9) / 0.3)
	end
	p.flash = pulse(t, grow, 0.2)
	p.won = smooth((t - 1.1) / 0.3)
	return p
end

-- A wheelie: the nose comes up by `angle` while the back wheel stays on the ground.
local REAR = 1.5 -- roughly how far behind the pivot the back wheel sits
local function wheelie(p: Pose, angle: number)
	p.angle = angle
	p.y = W + REAR * math.sin(angle)
end

-- Pop a wheelie and hold it while fireworks go off overhead.
local FW_START, FW_LENGTH = 0.3, 2.6
local function fireworks(t: number): Pose
	local p = rest()
	wheelie(p, 0.45 * smooth(t / 0.35) + 0.05 * math.sin(math.max(0, t - 0.35) * 5))
	p.fw = clamp01((t - FW_START) / FW_LENGTH)
	-- A soft flash as each shell bursts.
	local f = 0
	for _, s in WinPreview.shells(p.fw) do
		if s.burst > 0 then
			f = math.max(f, 0.45 * (1 - s.burst / 0.12))
		end
	end
	p.flash = clamp01(f)
	p.won = smooth((t - 0.8) / 0.3)
	return p
end

-- Three shells, launched one after another; where each is `fw` (0..1) into the show.
local SHELLS = {
	{ start = 0.0, x = -3.6, y = 5.2, color = 1 },
	{ start = 0.18, x = 3.8, y = 5.6, color = 2 },
	{ start = 0.36, x = 0.2, y = 6.0, color = 3 },
}
local CLIMB = 0.12 -- share of the show a rocket spends climbing
local BURST = 0.45 -- and bursting
function WinPreview.shells(fw: number): { Shell }
	local out: { Shell } = {}
	if fw <= 0 or fw >= 1 then
		return out
	end
	for _, s in SHELLS do
		local u = fw - s.start
		if u >= 0 and u < CLIMB + BURST then
			if u < CLIMB then
				local c = u / CLIMB
				table.insert(out, { x = s.x - 0.6 * (1 - c), y = s.y * (1 - (1 - c) ^ 2), burst = 0, color = s.color })
			else
				table.insert(out, { x = s.x, y = s.y, burst = math.max(1e-3, (u - CLIMB) / BURST), color = s.color })
			end
		end
	end
	return out
end

-- Tip up onto the back wheel, fire the engines, then blast off out of the top.
local function liftoff(t: number): Pose
	local p = rest()
	local launch = 0.75
	local tip = 1.15 * smooth(t / 0.5)
	wheelie(p, tip)
	p.thrust = smooth((t - 0.3) / 0.35)
	if t > 0.3 and t < launch then
		p.x += 0.06 * math.sin(t * 90) -- rumbling on the pad
	end
	if t >= launch then
		local d = t - launch
		local up = 22 * d * d
		p.y += up
		p.x += up * math.cos(tip) / math.sin(tip)
		p.ring = if d < 0.5 then d / 0.5 else 0
	end
	p.flash = 0.55 * pulse(t, launch, 0.15)
	p.won = smooth((t - 1.2) / 0.3)
	return p
end

-- Crouch, leap, three backflips, and slam down with a shockwave.
local function slam(t: number): Pose
	local p = rest()
	local jump, land = 0.2, 1.25
	if t < jump then
		local c = math.sin(math.pi * t / jump)
		p.sy = 1 - 0.25 * c
		p.sx = 1 + 0.12 * c
		p.y = W * p.sy
	elseif t < land then
		local u = (t - jump) / (land - jump)
		p.y = W + 4.6 * 4 * u * (1 - u) + 0.6 * math.sin(math.pi * u)
		p.angle = 3 * 2 * math.pi * smooth(u)
	else
		local d = t - land
		local wobble = math.exp(-d * 7) * math.cos(d * 24)
		p.sy = 1 - 0.4 * wobble
		p.sx = 1 + 0.25 * wobble
		p.y = W * p.sy
		p.angle = 0 -- three full turns: the same as upright
		p.ring = if d < 0.6 then d / 0.6 else 0
	end
	p.flash = 0.75 * pulse(t, land, 0.16)
	p.won = smooth((t - 1.35) / 0.3)
	return p
end

-- A black hole opens past the bar, swallows it and you, then spits you back out.
local function blackhole(t: number): Pose
	local p = rest()
	local hx, hy = WinPreview.HOLE_X, WinPreview.HOLE_Y
	local swallowed, spit = 1.2, 1.65
	-- The hole: opens, holds, then snaps shut as it spits you out.
	if t < spit - 0.15 then
		p.vortex = smooth(t / 0.5)
	else
		p.vortex = 1 - smooth((t - (spit - 0.15)) / 0.15)
	end
	-- The bar is pulled in first, spinning.
	local b = smooth((t - 0.15) / 0.55)
	p.barTilt = 2.6 * b * b
	p.barFade = smooth((t - 0.3) / 0.4)
	if t >= 0.4 and t < swallowed then
		local u = (t - 0.4) / (swallowed - 0.4)
		local e = u ^ 2.2
		local s = 1 - 0.85 * e
		p.x = lerp(WinPreview.START_X, hx, e)
		p.sx, p.sy = s, s
		p.y = math.max(W * s, lerp(W, hy, e))
		p.angle = -9 * e
		p.tint = 0.6 * e
		p.hide = smooth((t - (swallowed - 0.1)) / 0.1)
	elseif t >= swallowed and t < spit then
		p.x, p.y = hx, hy
		p.sx, p.sy = 0.15, 0.15
		p.hide = 1
	elseif t >= spit then
		local d = t - spit
		local u = clamp01(d / 0.6)
		local s = 0.3 + 0.7 * easeOutBack(u)
		p.sx, p.sy = s, s
		p.x = lerp(hx, WinPreview.START_X, u)
		p.y = math.max(W * s, lerp(hy, W, u) + 2.4 * 4 * u * (1 - u))
		p.angle = 2 * math.pi * (1 - u) ^ 2
		p.tint = 0.6 * (1 - u)
		if d > 0.6 then
			-- Lands with a little squash.
			local l = d - 0.6
			local wobble = math.exp(-l * 8) * math.cos(l * 22)
			p.sy = 1 - 0.2 * wobble
			p.sx = 1 + 0.12 * wobble
			p.y = W * p.sy
		end
	end
	p.flash = pulse(t, spit, 0.2)
	p.won = smooth((t - 2.3) / 0.3)
	return p
end

-- Seen from the front: the view swings round, then you charge at it and stop on your nose.
local function headon(t: number): Pose
	local p = rest()
	local go, stop = 0.9, 1.4
	p.front = smooth(t / 0.8)
	p.barFade = smooth((t - 0.3) / 0.3) -- it would stand right behind the ride
	-- Back up a little for the run while the view comes round.
	local from, to = WinPreview.START_X - 5, WinPreview.START_X + 5
	p.x = lerp(WinPreview.START_X, from, smooth(t / 0.8))
	if t >= go and t < stop then
		local u = (t - go) / (stop - go)
		p.x = lerp(from, to, u ^ 1.8)
		wheelie(p, 0.3 * math.sin(math.pi * u))
	elseif t >= stop then
		local d = t - stop
		p.x = to
		local dive = 0.4 * clamp01(d / 0.1) * math.exp(-4.5 * d)
		wheelie(p, dive)
		p.angle = -dive -- up on the front wheel
		p.jets = math.max(math.exp(-1.5 * d), 0.7 * math.max(0, math.sin(d * 5)) ^ 2)
	end
	p.flash = 0.75 * pulse(t, stop, 0.16)
	p.won = smooth((t - 1.55) / 0.3)
	return p
end

-- Roll back, vanish, a storm of cuts, park past the bar, a close look at you... and then
-- it blows up.
local function cuts(t: number): Pose
	local p = rest()
	local go, back, blow = 0.45, 1.3, 2.25
	if t < go then
		p.x = WinPreview.START_X - 3.5 * smooth(t / 0.35)
	elseif t < back then
		p.x = 5.2
		p.hide = 1
	else
		p.x = 5.2 + 0.8 * (1 - math.exp(-6 * (t - back)))
	end
	p.cuts = clamp01((t - go) / (back - go))
	p.zoom = smooth((t - back) / 0.25) * (1 - smooth((t - blow + 0.3) / 0.25))
	if t >= blow then
		local d = t - blow
		p.barBreak = clamp01(d / 0.6) ^ 0.5
		p.barFade = clamp01((d - 0.3) / 0.4)
	end
	p.flash = 0.8 * pulse(t, blow, 0.2)
	p.won = smooth((t - 2.4) / 0.3)
	return p
end

-- Two eyes open under the ground, then a dragon comes up out of it, scoops you up, goes round a loop and roars.
local function dragon(t: number): Pose
	local p = rest()
	local path = WinPreview.DRAGON
	local rise, reared = 0.75, 2.55
	if t < rise then
		p.eyes = clamp01(t / rise)
		-- It knocks from below.
		local d = t - 0.5
		p.y += if d > 0 then math.max(0, 5 * d - 24 * d * d) else 0
		return p
	end
	p.dragon = clamp01((t - rise) / (reared - rise))
	local head = WinPreview.dragonHead(p.dragon)
	local neck = DragonRide.NECK * path.k
	local along = head - neck - path.pick
	-- The ride shrinks as it gets on, or it would hide the dragon.
	local hop = clamp01((along + 2 * neck) / (2 * neck))
	local small = 1 - 0.65 * smooth(hop)
	local seat = DragonRide.halfAt(path, neck) + W * small
	p.sx, p.sy = small, small
	if along < 0 then
		local sx, sy = DragonRide.body(path, path.pick, 0, seat, 0, 0)
		p.x = lerp(WinPreview.START_X, WinPreview.DRAGON_X + sx, hop)
		p.y = lerp(W * small, sy, smooth(hop)) + 1.2 * 4 * hop * (1 - hop)
	else
		local x, y = DragonRide.body(path, head, neck, seat, 0, 0)
		p.x, p.y = WinPreview.DRAGON_X + x, math.max(y, W * small)
		p.angle = DragonRide.angle(path, head, neck)
	end
	-- It goes through the bar.
	local hit = clamp01((head - path.pick - (WinPreview.BAR_X - WinPreview.DRAGON_X)) / 6)
	p.barBreak = hit ^ 0.5
	p.barFade = clamp01(hit * 1.6 - 0.6)
	p.roar = smooth((t - reared + 0.1) / 0.2)
	p.flash = 0.7 * pulse(t, reared, 0.2)
	p.won = smooth((t - reared - 0.1) / 0.3)
	return p
end

-- How far along its path the dragon's head is, `u` (0..1) of the way through its flight.
function WinPreview.dragonHead(u: number): number
	return DragonRide.flight(WinPreview.DRAGON, u)
end

-- Up the Christmas tree, over the star, and it's all in a snow globe.
local function snowglobe(t: number): Pose
	local p = rest()
	local k, tx = WinPreview.TREE, WinPreview.TREE_X
	local up, top, down = 0.75, 1.75, 2.35
	local small = 1 - 0.62 * smooth(t / 0.6)
	p.sx, p.sy = small, small
	p.y = W * small
	p.barFade = smooth(t / 0.3)
	p.tree = clamp01(t / 0.7)
	p.strung = clamp01((t - up) / (top - up))
	local sx, sy = SnowGlobe.climb(0)
	local foot = tx + sx * k
	local x1, y1 = SnowGlobe.climb(1)
	if t < up then
		p.x = lerp(WinPreview.START_X, foot, smooth(t / up))
		p.y += sy * k * smooth(t / up)
		p.turn = -math.pi / 2 * smooth((t - 0.45) / 0.3)
	elseif t < top then
		local x, y, z, turn = SnowGlobe.climb(p.strung)
		p.x, p.y, p.z, p.turn = tx + x * k, y * k + W * small, z * k * 0.6, turn
	else
		-- Facing right again (whole turns don't show)
		local u = clamp01((t - top) / (down - top))
		p.turn = (1 - smooth(u * 2)) * math.pi / 2
		p.x = lerp(tx + x1 * k, tx - 13.4 * k, u)
		p.y = lerp(y1 * k, 0, u * u) + 2.2 * 4 * u * (1 - u) + W * small
		p.angle = if u < 1 then 2 * math.pi * smooth(u) else 0
	end
	p.lit = clamp01((t - 2.0) / 0.2)
	p.flash = 0.6 * pulse(t, 2.0, 0.3)
	p.globe = smooth((t - 2.4) / 0.4)
	p.won = smooth((t - 2.75) / 0.25)
	return p
end

-- Chained up, held in front of Krampus's face, and dragged down to the lava.
local function naughty(t: number): Pose
	local p = rest()
	local px = WinPreview.PIT_X
	local open, yank, land, roar = 0.65, 1.45, 1.95, 2.4
	p.chain = clamp01((t - 0.2) / 0.3)
	p.barFade = smooth((t - open) / 0.2)
	p.krampus = smooth((t - open) / 0.45) * (1 - smooth((t - yank) / 0.35))
	p.fall = clamp01((t - yank) / (land - yank)) ^ 1.5
	p.den = smooth((t - land - 0.05) / 0.3)
	local small = 1 - 0.5 * smooth((t - open) / 0.4)
	p.sx, p.sy = small, small
	p.x = lerp(WinPreview.START_X, px, smooth((t - 0.45) / 0.3))
	p.y = W * small + 0.35 * smooth((t - open) / 0.4) * (1 - smooth((t - land + 0.1) / 0.1))
	local jerk = math.max(0, t - 0.3)
	p.angle = 0.25 * math.exp(-3 * jerk) * math.sin(16 * jerk) + (if t > yank and t < land then 0.5 * math.sin((t - yank) / (land - yank) * math.pi) else 0)
	p.roar = math.max(smooth((t - 1.05) / 0.08) * (1 - smooth((t - 1.3) / 0.08)), smooth((t - roar) / 0.1))
	p.flash = 0.6 * pulse(t, roar, 0.2)
	p.won = smooth((t - 2.5) / 0.3)
	return p
end

local POSES: { [string]: (number) -> Pose } = {
	squish = squish,
	breakthrough = breakthrough,
	reassemble = reassemble,
	monster = monster,
	fireworks = fireworks,
	liftoff = liftoff,
	slam = slam,
	blackhole = blackhole,
	headon = headon,
	cuts = cuts,
	dragon = dragon,
	snowglobe = snowglobe,
	naughty = naughty,
}

function WinPreview.isKind(kind: string): boolean
	return POSES[kind] ~= nil
end

-- Where everything is `t` seconds into the preview (loops every PERIOD).
function WinPreview.pose(kind: string, t: number): Pose
	local f = POSES[kind]
	if not f then
		return rest()
	end
	t = t % WinPreview.PERIOD
	local back = WinPreview.PERIOD - FADE_OUT
	if t <= back then
		return f(t)
	end
	return towardsRest(f(back), smooth((t - back) / FADE_OUT))
end

return WinPreview
