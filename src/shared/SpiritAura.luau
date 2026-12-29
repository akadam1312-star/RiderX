--!strict
-- What drifts off a phase spirit (shared/PhaseSpirit), so it reads as a ghost and not a
-- drawing: wisps that peel off its body, motes and eye sparkles that are left behind in the
-- air, and light dragged out of its eyes.
-- Pure maths, like the spirit; client/BikeView draws the strokes of both the same way.

local PhaseSpirit = require("./PhaseSpirit")

type Stroke = PhaseSpirit.Stroke

type Mote = {
	age: number,
	life: number, -- 0 = not in the air
	x: number,
	y: number,
	vx: number,
	vy: number,
	size: number,
	seed: number,
}

type Wisp = { from: number, age: number, life: number, seed: number }

export type State = {
	strokes: { Stroke }, -- always the same number, in the same order
	shown: boolean,
	motes: { Mote }, -- body motes first, then the eye's sparkles
	wisps: { Wisp },
	eyeX: { number }, -- where the eye has been, newest first
	eyeY: { number },
	eyeA: { number },
	bodyDebt: number,
	eyeDebt: number,
	time: number,
	lastX: number,
	lastY: number,
	vx: number,
	vy: number,
	seed: number,
}

local SpiritAura = {}

local BODY_MOTES = 84
local EYE_MOTES = 40
local BODY_RATE = 88 -- a second
local LEAVE_RATE = 150 -- it breaks up into motes as it goes
local EYE_RATE = 44
local MOTE_LIFE = 0.95
-- Motes keep this share of the ride's speed: enough to stay on screen, little enough that
-- they're plainly being left behind.
local CARRY = 0.62
local RISE = 5 -- studs a second

local WISPS = 14
local WISP_STROKES = 7
local WISP_LIFE = 0.75
local WISP_LENGTH = 6.5

local TRAIL = 14 -- frames of light behind the eye
local TRAIL_WIDTH = 0.42
local EYE_GLOWS = { { 1.5, 0.34 }, { 2.6, 0.15 }, { 3.8, 0.06 } } -- size and strength

local Z = PhaseSpirit.BACK_Z

-- `solid`: the spirit is painted in full, so with low graphics its wisps can go.
function SpiritAura.new(solid: boolean?): State
	local strokes: { Stroke } = {}
	local function add(tint: PhaseSpirit.Tint, detail: boolean, round: boolean?)
		table.insert(strokes, { x = 0, y = 0, z = 0, angle = 0, len = 0.1, width = 0.1, alpha = 0, tint = tint, detail = detail, round = round == true })
	end
	local motes: { Mote } = {}
	for i = 1, BODY_MOTES + EYE_MOTES do
		add(if i > BODY_MOTES then "accent" elseif i % 5 == 0 then "accent" else "mote", i % 3 ~= 0)
		motes[i] = { age = 0, life = 0, x = 0, y = 0, vx = 0, vy = 0, size = 0, seed = 0 }
	end
	local wisps: { Wisp } = {}
	for i = 1, WISPS do
		for _ = 1, WISP_STROKES do
			add("mist", solid == true or i % 2 == 0)
		end
		wisps[i] = { from = 0, age = 0, life = 0, seed = 0 }
	end
	for _ = 1, TRAIL - 1 do
		add("accent", false)
	end
	for i = 1, #EYE_GLOWS do
		add("accent", i > 1, true)
	end
	return {
		strokes = strokes,
		shown = false,
		motes = motes,
		wisps = wisps,
		eyeX = {},
		eyeY = {},
		eyeA = {},
		bodyDebt = 0,
		eyeDebt = 0,
		time = 0,
		lastX = 0,
		lastY = 0,
		vx = 0,
		vy = 0,
		seed = 0,
	}
end

function SpiritAura.reset(a: State)
	for _, m in a.motes do
		m.life = 0
	end
	for _, w in a.wisps do
		w.life = 0
	end
	table.clear(a.eyeX)
	table.clear(a.eyeY)
	table.clear(a.eyeA)
	a.bodyDebt, a.eyeDebt = 0, 0
	a.shown = false
	for _, o in a.strokes do
		o.alpha = 0
	end
end

-- A different number between 0 and 1 every call.
local function roll(a: State): number
	a.seed += 1
	local v = math.sin(a.seed * 12.9898) * 43758.5453
	return v - math.floor(v)
end

-- What can come off a spirit: its outline, or anything on one that is painted in full.
local SHED: { [PhaseSpirit.Tint]: boolean } = { line = true, bone = true, accent = true, cloth = true, clothLight = true, fur = true, horn = true, sheen = true, fire = true, hide = true }

-- A lit stroke of the spirit to come off, or 0.
local function pick(a: State, s: PhaseSpirit.State): number
	for _ = 1, 6 do
		local i = 1 + math.floor(roll(a) * #s.strokes)
		local o = s.strokes[i]
		if o and o.alpha > 0.3 and SHED[o.tint] then
			return i
		end
	end
	return 0
end

local function launch(a: State, first: number, last: number, x: number, y: number, size: number, life: number, push: number)
	for i = first, last do
		local m = a.motes[i]
		if m.life <= 0 then
			local dir = roll(a) * 2 * math.pi
			local speed = push * (0.3 + 0.7 * roll(a))
			local carry = CARRY + 0.22 * (roll(a) - 0.5)
			m.age = 0
			m.life = life * (0.6 + 0.4 * roll(a))
			m.x, m.y = x, y
			m.vx = a.vx * carry + math.cos(dir) * speed
			m.vy = a.vy * carry + math.sin(dir) * speed + RISE * (0.4 + 0.6 * roll(a))
			m.size = size * (0.55 + 0.45 * roll(a))
			m.seed = roll(a) * 6.28
			return
		end
	end
end

local function put(o: Stroke, ax: number, ay: number, bx: number, by: number, z: number, width: number, alpha: number)
	local dx, dy = bx - ax, by - ay
	o.x, o.y, o.z = (ax + bx) / 2, (ay + by) / 2, z
	o.angle = math.atan2(dy, dx)
	o.len = math.sqrt(dx * dx + dy * dy) + 0.02 -- no overlap: see-through strokes would show it as beads
	o.width = width
	o.alpha = if alpha < 0.02 then 0 else math.min(alpha, 1)
end

-- Call once a frame after PhaseSpirit.step, with the ride's position.
function SpiritAura.step(a: State, s: PhaseSpirit.State, x: number, y: number, dt: number)
	if dt <= 0 then
		return
	end
	local jumpX, jumpY = x - a.lastX, y - a.lastY
	a.lastX, a.lastY = x, y
	if jumpX * jumpX + jumpY * jumpY > 400 then
		SpiritAura.reset(a) -- a new run
		a.vx, a.vy = 0, 0
		return
	end
	local k = 1 - math.exp(-12 * dt)
	a.vx += (jumpX / dt - a.vx) * k
	a.vy += (jumpY / dt - a.vy) * k
	a.time += dt
	if not s.shown and not a.shown then
		return
	end

	if s.shown then
		-- Fades in with the body, and pours out as it breaks up.
		a.bodyDebt += dt * (if s.leave > 0 then LEAVE_RATE * (1 - s.leave) else BODY_RATE * s.appear)
		while a.bodyDebt >= 1 do
			a.bodyDebt -= 1
			local i = pick(a, s)
			if i > 0 then
				local o = s.strokes[i]
				launch(a, 1, BODY_MOTES, o.x, o.y, 0.62, MOTE_LIFE, 4)
			end
		end
		if s.eyeAlpha > 0.3 then
			a.eyeDebt += dt * EYE_RATE
			while a.eyeDebt >= 1 do
				a.eyeDebt -= 1
				launch(a, BODY_MOTES + 1, BODY_MOTES + EYE_MOTES, s.eyeX, s.eyeY, 0.58, MOTE_LIFE, 3)
			end
		end
	end
	table.insert(a.eyeX, 1, s.eyeX)
	table.insert(a.eyeY, 1, s.eyeY)
	table.insert(a.eyeA, 1, if s.shown then s.eyeAlpha else 0)
	a.eyeX[TRAIL + 1], a.eyeY[TRAIL + 1], a.eyeA[TRAIL + 1] = nil, nil, nil

	local strokes = a.strokes
	local any = false
	local n = 0
	-- Motes: sharp little diamonds, stretched a touch along the way they drift past the
	-- ride, that twinkle and shrink to nothing.
	for _, m in a.motes do
		n += 1
		local o = strokes[n]
		if m.life <= 0 then
			o.alpha = 0
			continue
		end
		m.age += dt
		if m.age >= m.life then
			m.life = 0
			o.alpha = 0
			continue
		end
		any = true
		local t = m.age / m.life
		local slow = math.exp(-0.7 * dt)
		m.vx *= slow
		m.vy = m.vy * slow + RISE * 0.7 * dt
		m.x += m.vx * dt
		m.y += (m.vy + 2.2 * math.sin(a.time * 6 + m.seed)) * dt
		local size = m.size * math.min(1, t * 8) * (1 - t * t)
		local twinkle = 0.72 + 0.28 * math.sin(a.time * 17 + m.seed * 5)
		o.x, o.y, o.z = m.x, m.y, Z + 0.15
		o.angle = math.pi / 4 + 0.5 * math.sin(m.seed + a.time * 2)
		o.len, o.width = math.max(size, 0.03), math.max(size * 0.8, 0.03)
		o.alpha = (1 - t) ^ 0.7 * twinkle
	end

	-- Wisps: root on the body, stream back and curl up off it, stretch and thin away.
	local bx, by = -s.headX, -s.headY
	local ux, uy = -s.headY * s.side, s.headX * s.side
	for i, w in a.wisps do
		if w.life > 0 then
			w.age += dt
			if w.age >= w.life then
				w.life = 0
			end
		end
		if w.life <= 0 and s.shown and s.leave == 0 and s.appear > 0.3 and roll(a) < dt * 9 then
			-- Mostly off the back, where they have the sky behind them.
			w.from = pick(a, s)
			for _ = 1, 2 do
				local other = pick(a, s)
				if other > 0 and w.from > 0 then
					local o, best = s.strokes[other], s.strokes[w.from]
					if (o.x - best.x) * ux + (o.y - best.y) * uy > 0 then
						w.from = other
					end
				end
			end
			if w.from > 0 then
				w.age, w.life, w.seed = 0, WISP_LIFE * (0.65 + 0.35 * roll(a)), roll(a) * 6.28
			end
		end
		local root = if w.life > 0 then s.strokes[w.from] else nil
		if not root or not s.shown then
			for j = 1, WISP_STROKES do
				strokes[n + j].alpha = 0
			end
			n += WISP_STROKES
			continue
		end
		local t = w.age / w.life
		local body = math.sin(math.pi * t) * s.density * (1 - s.leave)
		local long = WISP_LENGTH * (0.35 + 0.65 * t)
		local off = 2.6 * t * t -- how far it has come away
		local px, py = 0, 0
		for j = 0, WISP_STROKES do
			local u = j / WISP_STROKES
			local back = off + long * u
			local up = 0.5 * off + 2.4 * t * u + (0.25 + 0.75 * u) * 0.8 * math.sin(4.2 * u - a.time * 7 + w.seed)
			local cx, cy = root.x + bx * back + ux * up, root.y + by * back + uy * up
			if j > 0 then
				n += 1
				local mid = (j - 0.5) / WISP_STROKES
				local fat = math.sin(math.pi * (0.12 + 0.88 * mid)) ^ 0.8
				put(strokes[n], px, py, cx, cy, Z - 0.3 - 0.01 * i, 0.75 * fat * (1 - 0.4 * t) + 0.05, 0.5 * body * (1 - 0.55 * mid))
			end
			px, py = cx, cy
		end
	end

	-- Light dragged out of the eye, thinning to nothing.
	-- It lifts and wavers as it cools, like smoke off an ember, instead of a straight beam.
	local function dragged(i: number): (number, number)
		local u = (i - 1) / (TRAIL - 1)
		local up = 4.2 * u ^ 1.4 + 0.7 * u * math.sin(a.time * 13 - u * 7)
		return a.eyeX[i] + ux * up, a.eyeY[i] + uy * up
	end
	for i = 1, TRAIL - 1 do
		n += 1
		local lit = math.min(a.eyeA[i] or 0, a.eyeA[i + 1] or 0)
		if lit > 0.02 then
			local u = (i - 0.5) / (TRAIL - 1)
			any = true
			local x0, y0 = dragged(i)
			local x1, y1 = dragged(i + 1)
			put(strokes[n], x0, y0, x1, y1, Z + 0.1, TRAIL_WIDTH * (1 - u) ^ 1.2 + 0.03, 0.75 * lit * (1 - u) ^ 1.3)
		else
			strokes[n].alpha = 0
		end
	end
	local pulse = 0.85 + 0.15 * math.sin(a.time * 11)
	for _, glow in EYE_GLOWS do
		n += 1
		local o = strokes[n]
		o.x, o.y, o.z = s.eyeX, s.eyeY, Z + 0.05
		o.angle = 0
		o.len, o.width = glow[1] * pulse, glow[1] * pulse
		o.alpha = if s.shown and s.eyeAlpha > 0.02 then glow[2] * s.eyeAlpha else 0
	end
	a.shown = any or s.shown
	if not a.shown then
		for _, o in strokes do
			o.alpha = 0
		end
	end
end

return SpiritAura
