--!strict
-- What the wheel fire looks like: tongues of flame that lick back off the tyre, pieces that
-- tear loose and burn out, a trail of little flames behind the wheel and embers drifting off.
--
-- shared/WheelFire says which way the air blows; this turns that into smooth curves, and
-- client/FlameView draws each curve as a few soft bands of light over each other, from a
-- wide faint glow to a thin white core, over a black outline. Pure maths, so it can be tested
-- and previewed headless.
--
-- It burns white unless the ride has a fire of its own (shared/FireColors).

local WheelFire = require("./WheelFire")

-- A bent streak of fire: a curve from (x[1], y[1]) to (x[4], y[4]) pulled towards the two
-- points between.
export type Lick = {
	x: { number },
	y: { number },
	width: number, -- at its foot; it ends in a point
	alpha: number, -- 0..1, how brightly it burns
	front: boolean, -- burns in front of the ride rather than behind it
	bare: boolean, -- no outline: it lies on the tyre, and would only dirty the white
	second: boolean, -- burns in the fire's second colour (mythics)
}
export type Ember = { x: number, y: number, len: number, wide: number, angle: number, heat: number, alpha: number }
-- One band of light in a lick. Stops are {how far along, value}.
export type Layer = {
	width: number, -- share of the lick's
	len: number,
	color: { { number } }, -- {along, r, g, b}
	alpha: { { number } }, -- {along, opacity}
	emission: number, -- 1 = adds its light to what is behind it
	outline: boolean?, -- goes behind the light of every flame
	detail: boolean?, -- left out on low graphics
}

local FlameShape = {}

FlameShape.TONGUES = 10 -- per wheel, always burning
FlameShape.MANTLE = 10 -- per wheel, wrapped round the tyre and flowing to the back
FlameShape.LOOSE = 5 -- per wheel, torn off
FlameShape.EMBERS = 14
-- Mythics only, after all the others:
FlameShape.COMETS = 4 -- per wheel, racing round the tyre
FlameShape.TAILS = 2 -- per wheel, long ones that wind round each other

local BLACK, SMOKE, SILVER, PALE, WHITE = { 0.01, 0.02, 0.03 }, { 0.42, 0.47, 0.53 }, { 0.68, 0.73, 0.78 }, { 0.86, 0.9, 0.93 }, { 1, 1, 1 }
local function stop(at: number, c: { number }): { number }
	return { at, c[1], c[2], c[3] }
end

-- White fire disappears against pale things and has no colour to tell one flame from the next.
-- So all of it stands on black outlines, and each lick goes from a smoky edge to a white core.
-- The light layers only ever add (emission 1), so it doesn't matter which is drawn first.
FlameShape.LAYERS = {
	{ -- outline; none at the foot, where flames and tyre are one
		width = 1.5,
		len = 1,
		color = { stop(0, BLACK), stop(1, BLACK) },
		alpha = { { 0, 0 }, { 0.2, 0 }, { 0.42, 0.66 }, { 0.7, 0.62 }, { 1, 0 } },
		emission = 0,
		outline = true,
	},
	{ -- glow over its edge, so it melts into the dark
		width = 1.3,
		len = 1,
		color = { stop(0, SMOKE), stop(1, SMOKE) },
		alpha = { { 0, 0 }, { 0.15, 0.1 }, { 0.6, 0.12 }, { 1, 0 } },
		emission = 1,
		detail = true,
	},
	{ -- the flame itself
		width = 0.98,
		len = 0.98,
		color = { stop(0, SILVER), stop(0.5, SMOKE), stop(1, SMOKE) },
		alpha = { { 0, 0 }, { 0.08, 0.36 }, { 0.55, 0.32 }, { 1, 0 } },
		emission = 1,
	},
	{
		width = 0.7,
		len = 0.88,
		color = { stop(0, PALE), stop(0.5, SILVER), stop(1, SMOKE) },
		alpha = { { 0, 0 }, { 0.08, 0.4 }, { 0.55, 0.32 }, { 1, 0 } },
		emission = 1,
	},
	{
		width = 0.45,
		len = 0.72,
		color = { stop(0, WHITE), stop(0.6, PALE), stop(1, SILVER) },
		alpha = { { 0, 0 }, { 0.08, 0.45 }, { 0.55, 0.38 }, { 1, 0 } },
		emission = 1,
		detail = true,
	},
	{ -- white-hot core
		width = 0.28,
		len = 0.54,
		color = { stop(0, WHITE), stop(1, WHITE) },
		alpha = { { 0, 0 }, { 0.1, 0.62 }, { 0.6, 0.6 }, { 1, 0 } },
		emission = 1,
	},
} :: { Layer }

FlameShape.EMBER_COLOR = { stop(0, WHITE), stop(0.4, PALE), stop(1, SMOKE) }

type RGB = { number }

local function blend(a: RGB, b: RGB, t: number): RGB
	return { a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, a[3] + (b[3] - a[3]) * t }
end

-- Colours for every layer, and for the embers, of a fire that is `main` at its heart and `tip`
-- at its edges (both 0..255). The core stays nearly white, so flames and white tyre are one.
function FlameShape.tinted(main: RGB, tip: RGB): ({ { { number } } }, { { number } })
	local m: RGB = { main[1] / 255, main[2] / 255, main[3] / 255 }
	local e: RGB = { tip[1] / 255, tip[2] / 255, tip[3] / 255 }
	local function dim(c: RGB, share: number): RGB
		return { c[1] * share, c[2] * share, c[3] * share }
	end
	-- Dark fire, like grey smoke, has a darker core, or it would look white.
	local hot = math.max(m[1], m[2], m[3])
	local heart = blend(m, WHITE, 0.55 * hot * hot)
	return {
		{ stop(0, BLACK), stop(1, BLACK) },
		{ stop(0, dim(e, 0.8)), stop(1, dim(e, 0.8)) },
		{ stop(0, m), stop(0.35, blend(m, e, 0.6)), stop(1, e) },
		{ stop(0, m), stop(0.5, blend(m, e, 0.3)), stop(1, e) },
		{ stop(0, m), stop(0.6, m), stop(1, blend(m, e, 0.5)) },
		{ stop(0, heart), stop(0.5, blend(m, WHITE, 0.3 * hot * hot)), stop(1, m) },
	}, { stop(0, heart), stop(0.3, m), stop(1, e) }
end

local ARC = math.rad(235) -- how far round the tyre the fire goes
local WAVE = 9 -- radians a second the flames sway at
local FOOT = 0.84 -- where flames start, as a share of the radius: inside the white of the tyre
local MANTLE_LIFE = 0.5 -- seconds a flame takes to flow round to the back
local LOOSE_LIFE = 0.45
local EMBER_LIFE = 0.7
local MYTHIC_SIZE = 1.25 -- how much longer a mythic's tongues are
local COMET_TURN = 9 -- radians a second they race round the tyre
local TAIL_WAVE = 11 -- radians a second the tails wind at

local function hash(a: number, b: number): number
	local v = math.sin(a * 12.9898 + b * 78.233) * 43758.5453
	return v - math.floor(v)
end

-- A layer's opacity for licks that hang free: they fade in along their length, where a tongue
-- starts bright against the tyre.
function FlameShape.looseAlpha(layer: Layer): { { number } }
	local out: { { number } } = {}
	for i = 0, 8 do
		local s = i / 8
		local a = FlameShape.at(layer.alpha, math.max(s, 0.12))
		local u = math.min(1, s / 0.5)
		out[i + 1] = { s, a * u * u * (3 - 2 * u) }
	end
	return out
end

-- Value(s) of a list of stops at `t`.
function FlameShape.at(stops: { { number } }, t: number): (number, number, number)
	local last = stops[#stops]
	for i = 2, #stops do
		local b = stops[i]
		if t <= b[1] then
			local a = stops[i - 1]
			local u = math.clamp((t - a[1]) / math.max(1e-6, b[1] - a[1]), 0, 1)
			local function mix(k: number): number
				return if a[k] then a[k] + (b[k] - a[k]) * u else 0
			end
			return mix(2), mix(3), mix(4)
		end
	end
	return last[2], last[3] or 0, last[4] or 0
end

-- The first `share` of a curve, as a curve.
function FlameShape.cut(p: { number }, share: number): (number, number, number, number)
	local s = share
	local a, b, c = p[1] + (p[2] - p[1]) * s, p[2] + (p[3] - p[2]) * s, p[3] + (p[4] - p[3]) * s
	local d, e = a + (b - a) * s, b + (c - b) * s
	return p[1], a, d, d + (e - d) * s
end

local function set(l: Lick, x: { number }, y: { number }, width: number, alpha: number)
	for k = 1, 4 do
		l.x[k], l.y[k] = x[k], y[k]
	end
	l.width, l.alpha = width, alpha
end

-- A flame `len` long from (x, y): leaves along (dx, dy), ends along (tx, ty), and sways as if
-- a wave ran up it.
local function bend(l: Lick, x: number, y: number, dx: number, dy: number, tx: number, ty: number, len: number, wave: number, width: number, alpha: number)
	local nx, ny = -ty, tx
	local a, b, c = math.sin(wave) * 0.05, math.sin(wave - 1.5) * 0.15, math.sin(wave - 2.9) * 0.2
	local kx, ky = x + dx * len * 0.34, y + dy * len * 0.34
	local mx, my = kx + (dx * 0.3 + tx * 0.7) * len * 0.33, ky + (dy * 0.3 + ty * 0.7) * len * 0.33
	set(l, {
		x,
		kx + nx * a * len,
		mx + nx * b * len,
		mx + tx * len * 0.36 + nx * c * len,
	}, {
		y,
		ky + ny * a * len,
		my + ny * b * len,
		my + ty * len * 0.36 + ny * c * len,
	}, width, alpha)
end

local function unit(x: number, y: number): (number, number)
	local m = math.sqrt(x * x + y * y)
	if m < 1e-6 then
		return 0, 1
	end
	return x / m, y / m
end

-- All the licks of one wheel: tongues first, then the mantle, then loose ones, then the trail.
FlameShape.LICKS = FlameShape.TONGUES + FlameShape.MANTLE + FlameShape.LOOSE + WheelFire.PUFFS_PER_WHEEL

-- `mythic` adds the comets and tails, and gives some of the tongues the second colour.
function FlameShape.newLicks(count: number?, mythic: boolean?): { Lick }
	local out: { Lick } = {}
	local plain = count or FlameShape.LICKS
	for k = 1, plain + (if mythic then FlameShape.COMETS + FlameShape.TAILS else 0) do
		local extra = k > plain
		table.insert(out, {
			x = { 0, 0, 0, 0 },
			y = { 0, 0, 0, 0 },
			width = 0,
			alpha = 0,
			front = k % 3 ~= 0 or k > FlameShape.TONGUES,
			bare = extra and k <= plain + FlameShape.COMETS,
			second = mythic == true and (extra or k % 3 == 2 and k <= FlameShape.TONGUES or k % 2 == 0 and k > FlameShape.TONGUES + FlameShape.MANTLE),
		})
	end
	if mythic then
		-- One tail is in the main colour. They burn behind the ride, or they would hide it.
		out[#out].second = false
		for k = #out - FlameShape.TAILS + 1, #out do
			out[k].front = false
		end
	end
	return out
end

-- Shape the fire of wheel number `wheel`, radius `r`, centred on (cx, cy), `t` seconds on.
-- `power` (0..1) is how far it has flared up. Licks made for a mythic burn longer, and their
-- comets and tails are shaped too.
function FlameShape.licks(out: { Lick }, fire: WheelFire.State, wheel: number, cx: number, cy: number, r: number, t: number, power: number)
	local bx, by = WheelFire.direction(fire)
	local tx, ty = WheelFire.tipDirection(fire)
	local back = math.atan2(by, bx) + fire.swirl
	local count = FlameShape.TONGUES
	local mythic = #out > FlameShape.LICKS
	local size = if mythic then MYTHIC_SIZE else 1
	for k = 1, count do
		local u = (k - 0.5) / count
		local side = (u - 0.5) * 2 -- -1..1 round the arc
		local seed = k * 2.39 + wheel * 5.1
		local a = back + (u - 0.5) * ARC + math.noise(t * 1.7, seed) * 0.35
		local rx, ry = math.cos(a), math.sin(a)
		local dx, dy = unit(rx * (0.55 + 0.35 * math.abs(side)) + bx * 0.75, ry * (0.55 + 0.35 * math.abs(side)) + by * 0.75)
		local ex, ey = unit(tx * 0.9 + bx * 0.2 + dx * 0.15, ty * 0.9 + by * 0.2 + dy * 0.15 + 0.16)
		-- Longest in the middle of the slipstream; each breathes at its own pace.
		local middle = 1 - side * side
		local breath = 0.72 + 0.4 * math.noise(t * 4.2, seed * 1.7) + 0.16 * math.sin(t * (6 + hash(k, wheel) * 4) + seed)
		local len = r * (0.75 + 1.75 * middle * (0.7 + 0.5 * hash(k, wheel + 9))) * fire.stretch * breath * (0.35 + 0.65 * power) * size
		local width = r * (0.34 + 0.3 * middle) * (0.85 + 0.3 * hash(wheel, k))
		bend(out[k], cx + rx * r * FOOT, cy + ry * r * FOOT, dx, dy, ex, ey, len, t * WAVE + seed * 1.3, width, power * (0.75 + 0.25 * middle))
	end
	-- The mantle: the tyre itself burns. Flames start at the front of the wheel, hug it over the
	-- top and underneath, and lift off where the tongues begin.
	for k = 1, FlameShape.MANTLE do
		local side = if k % 2 == 0 then 1 else -1
		local phase = t / MANTLE_LIFE + k / FlameShape.MANTLE + wheel * 0.17
		local cycle = math.floor(phase)
		local age = phase - cycle
		local h = hash(cycle, k * 5 + wheel)
		out[count + k].bare = true
		local span = math.rad(62 + 26 * h) -- how much of the tyre it covers
		local from = back + side * (math.rad(200 - 120 * age) + 0.3 * h)
		local to = from - side * span
		local reach = 4 / 3 * math.tan(span / 4) * r
		local fx, fy, gx, gy = math.cos(from), math.sin(from), math.cos(to), math.sin(to)
		-- Thin and close to the tyre underneath, so the road stays clear.
		local under = math.max(0, -gy, -fy)
		local lift = 1.06 + (0.2 * h + 0.16 * age) * (1 - under) - 0.08 * under
		set(out[count + k], {
			cx + fx * r * FOOT,
			cx + fx * r * (0.98 - 0.06 * under) + side * fy * reach,
			cx + gx * r * lift - side * gy * reach,
			cx + gx * r * lift,
		}, {
			cy + fy * r * FOOT,
			cy + fy * r * (0.98 - 0.06 * under) - side * fx * reach,
			cy + gy * r * lift + side * gx * reach,
			cy + gy * r * lift,
		}, r * (0.36 + 0.16 * h) * (1 - 0.4 * under), power * 0.8 * math.sin(math.pi * age) ^ 0.6)
	end
	-- Flames that tear off, race back and burn out.
	for k = 1, FlameShape.LOOSE do
		local phase = t / LOOSE_LIFE + k / FlameShape.LOOSE + wheel * 0.31
		local cycle = math.floor(phase)
		local age = phase - cycle
		local h1, h2 = hash(cycle, k + wheel * 7), hash(cycle + 3, k * 3 + wheel)
		local a = back + (h1 - 0.5) * ARC * 0.7
		local far = r * (1.1 + (1.2 + 2.2 * age) * age * fire.stretch)
		local ex, ey = unit(tx + bx * 0.3, ty + by * 0.3 + 0.25)
		local x = cx + math.cos(a) * r * 0.9 + ex * (far - r) + -ey * math.sin(age * 5 + h2 * 6) * r * 0.12
		local y = cy + math.sin(a) * r * 0.9 + ey * (far - r) + ex * math.sin(age * 5 + h2 * 6) * r * 0.12
		local swell = math.sin(math.pi * math.min(1, age * 1.15 + 0.05))
		local len = r * (0.7 + 0.8 * h2) * fire.stretch * (0.4 + 0.6 * swell)
		bend(out[count + FlameShape.MANTLE + k], x, y, ex, ey, ex, ey, len, t * WAVE + h1 * 6, r * 0.34 * (0.4 + 0.6 * swell), power * math.max(0, swell) * 0.9)
	end
	if not mythic then
		return
	end
	-- Comets: the head leads the way the wheel rolls and the rest follows round the tyre. They
	-- pull in underneath, where the road is.
	for k = 1, FlameShape.COMETS do
		local head = -t * COMET_TURN + (k / FlameShape.COMETS) * 2 * math.pi + wheel * 0.8
		local span = math.rad(74 + 14 * math.sin(t * 5 + k * 2.1))
		local fx, fy, gx, gy = math.cos(head), math.sin(head), math.cos(head + span), math.sin(head + span)
		local out1 = r * (1.2 - 0.24 * math.max(0, -fy))
		local out2 = r * (1.36 - 0.38 * math.max(0, -gy))
		local reach = 4 / 3 * math.tan(span / 4)
		set(out[FlameShape.LICKS + k], {
			cx + fx * out1,
			cx + (fx - fy * reach) * out1,
			cx + (gx + gy * reach) * out2,
			cx + gx * out2,
		}, {
			cy + fy * out1,
			cy + (fy + fx * reach) * out1,
			cy + (gy - gx * reach) * out2,
			cy + gy * out2,
		}, r * 0.3 * (1 - 0.35 * math.max(0, -fy)), power * 0.95)
	end
	-- Tails: two long flames swinging opposite ways, so they cross over and over.
	local ex, ey = unit(tx + bx, ty + by + 0.12)
	for k = 1, FlameShape.TAILS do
		local side = if k % 2 == 0 then 1 else -1
		local len = r * 5.2 * fire.stretch * (0.3 + 0.7 * power)
		local wave = t * TAIL_WAVE + wheel * 1.9
		local function at(along: number, swing: number): (number, number)
			local w = side * swing * r
			return cx + ex * along * len - ey * w, cy + ey * along * len + ex * w
		end
		local x1, y1 = at(0, 0)
		x1 += ex * r * 0.8 - ey * side * r * 0.35
		y1 += ey * r * 0.8 + ex * side * r * 0.35
		local x2, y2 = at(0.42, 1.1 * math.sin(wave))
		local x3, y3 = at(0.74, 1.5 * math.sin(wave - 2.2))
		local x4, y4 = at(1, 0.65 * math.sin(wave - 3.6))
		set(out[FlameShape.LICKS + FlameShape.COMETS + k], { x1, x2, x3, x4 }, { y1, y2, y3, y4 }, r * 0.46, power * 0.85)
	end
end

-- A fire by itself, burning along +y from (0, 0): a jet, an engine or a patch on the ground.
-- `len` is how long it is, `width` how wide at its foot.
function FlameShape.plume(out: { Lick }, len: number, width: number, t: number, power: number)
	local count = #out
	for k, l in out do
		local side = if count > 1 then ((k - 1) / (count - 1) - 0.5) * 2 else 0
		local seed = k * 3.7
		local breath = 0.8 + 0.35 * math.noise(t * 5, seed) + 0.12 * math.sin(t * 13 + seed)
		local tall = len * (1 - 0.5 * side * side) * breath * (0.4 + 0.6 * power)
		local dx, dy = unit(side * 0.35, 1)
		local tx, ty = unit(-side * 0.12 + 0.12 * math.sin(t * 3 + seed), 1)
		bend(l, side * width * 0.4, 0, dx, dy, tx, ty, tall, t * WAVE + seed, width * (0.75 - 0.25 * math.abs(side)), power)
	end
end

-- The trail: a little flame at each of the puffs a wheel leaves behind it. Kept faint so the
-- track behind and below stays readable. It outlives the fire by a moment.
function FlameShape.trail(out: { Lick }, fire: WheelFire.State, wheel: number, t: number)
	local bx, by = WheelFire.direction(fire)
	local tx, ty = WheelFire.tipDirection(fire)
	local ex, ey = unit(tx + bx * 0.5, ty + by * 0.5 + 0.1)
	for k, p in fire.puffs[wheel] do
		local l = out[FlameShape.TONGUES + FlameShape.MANTLE + FlameShape.LOOSE + k]
		local fade = WheelFire.puffFade(p)
		if fade >= 1 then
			l.alpha = 0
			continue
		end
		local len = p.size * (1.9 + 1.2 * hash(k, wheel)) * fire.stretch
		bend(l, p.x - ex * len * 0.3, p.y - ey * len * 0.3, ex, ey, ex, ey, len, t * WAVE + k * 1.9, p.size * 0.62 * (1 - 0.5 * fade), 0.5 * math.min(1, fade * 5) * (1 - fade))
	end
end

-- Ember number `k` of a wheel.
function FlameShape.ember(fire: WheelFire.State, wheel: number, k: number, cx: number, cy: number, r: number, t: number): Ember
	local bx, by = WheelFire.direction(fire)
	local tx, ty = WheelFire.tipDirection(fire)
	local phase = t / EMBER_LIFE + k / FlameShape.EMBERS + wheel * 0.37
	local cycle = math.floor(phase)
	local age = phase - cycle
	local h1, h2, h3 = hash(cycle, k + wheel * 7), hash(cycle + 5, k * 3 + wheel), hash(cycle + 11, k * 5 + wheel)
	local a = math.atan2(by, bx) + fire.swirl + (h1 - 0.5) * math.rad(170)
	local fast = r * (3 + 4 * h2) * fire.stretch
	local function place(s: number): (number, number)
		local go = fast * (1 - (1 - s) * (1 - s) * 0.6 - 0.4 * (1 - s))
		local sway = math.sin(s * 6 + h3 * 6.3) * r * 0.3 * s
		return cx + math.cos(a) * r + tx * go - ty * sway, cy + math.sin(a) * r + ty * go + tx * sway + r * 1.6 * s * s
	end
	local x, y = place(age)
	local px, py = place(math.max(0, age - 0.02))
	local wide = r * (0.03 + 0.035 * h3) * (1 - 0.6 * age)
	return {
		x = x,
		y = y,
		len = math.max(wide, math.sqrt((x - px) ^ 2 + (y - py) ^ 2)),
		wide = wide,
		angle = math.atan2(y - py, x - px),
		heat = age,
		alpha = math.min(1, age * 12) * (1 - age ^ 3) * (0.75 + 0.25 * math.sin(t * 31 + k * 2)),
	}
end

return FlameShape
