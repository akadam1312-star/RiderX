--!strict
-- Short looping versions of the win animations, for the shop's hover previews.
-- Pure maths: for a time in the loop it says where the ride, the finish bar and the
-- effects are. The shop draws that in a small 3D window; the real animation (client/WinFx)
-- runs on the level and is not touched.
--
-- Preview space: the ground is at y = 0, the ride's pivot sits WHEEL above it, and
-- the window looks at x = 0. Every loop starts and ends on the same frame (ride parked
-- just left of centre, bar standing to its right) so it can repeat without a jump.

local WinPreview = {}

export type Kind = "monster" | "reassemble" | "squish" | "breakthrough"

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
}

WinPreview.PERIOD = 3.4 -- seconds per loop
WinPreview.WHEEL = 1.0 -- pivot height above the ground (matches Config.Bike.wheelRadius)
WinPreview.BAR_HEIGHT = 7
WinPreview.START_X = -1.5
WinPreview.BAR_X = 2.2
-- Frame shown while the card is not hovered: the ride parked at the bar.
WinPreview.POSTER_T = 0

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
	local far = math.abs(p.x - r.x) > 6
	return {
		x = if far then r.x else lerp(p.x, r.x, u),
		y = lerp(p.y, r.y, u),
		angle = lerp(p.angle, r.angle, u),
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

local POSES: { [string]: (number) -> Pose } = {
	squish = squish,
	breakthrough = breakthrough,
	reassemble = reassemble,
	monster = monster,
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
