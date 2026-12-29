--!strict
-- What to press while a rider shows the way (shared/Guide), drawn like the notes of a
-- rhythm game: a light over the rider that goes in while it holds, and what comes next
-- running into it from the right. Slanted bars mean hold, small dots let go, a diamond the
-- phase. Pure maths with shared/BarArt's pens; client/GuideView shows it with frames.
--
-- Everything is drawn round (0, 0), the middle of the light. `u` is the scale: 1 on a
-- screen 720 pixels tall.

local BarArt = require("./BarArt")
local Guide = require("./Guide")

type Rgb = { number }
type Canvas = BarArt.Canvas

export type Look = {
	color: Rgb, -- holding
	bright: Rgb,
	phase: Rgb,
}

export type State = {
	press: Guide.Press?,
	down: number, -- 0 = up, 1 = pressed in
	since: number, -- seconds since it changed
	t: number,
}

local GuideArt = {}

GuideArt.LIGHT = 17 -- radius of the light
GuideArt.AHEAD = 330 -- how far right it reaches
GuideArt.MAX_SHAPES = 60

local PITCH = 4 -- ticks from one bar to the next
local STEP = 4.6 -- pixels a tick
local FADE_FROM = 150 -- where what's coming starts to fade in
local LEAN = 20 -- degrees, like the bars in client/Look
local RIPPLE = 0.9 -- seconds
local BURST = 0.4
local DIM: Rgb = { 150, 168, 180 }
local BLACK: Rgb = { 0, 3, 6 }

local exp, clamp = math.exp, math.clamp
local put, dot, ring, shade = BarArt.pen.put, BarArt.pen.dot, BarArt.pen.ring, BarArt.pen.shade

function GuideArt.new(): State
	return { press = nil, down = 0, since = 0, t = 0 }
end

function GuideArt.step(s: State, press: Guide.Press, dt: number)
	s.t += dt
	s.since += dt
	if press ~= s.press then
		s.press = press
		s.since = 0
	end
	-- In quickly, out a little slower. The phase is a tap.
	local goal = if press == "hold" or (press == "phase" and s.since < 0.16) then 1 else 0
	s.down += (goal - s.down) * (1 - exp(-(if goal == 1 then 28 else 16) * dt))
end

-- How strong something `x` to the right is drawn: fading in far away, going into the light
-- at the end.
local function strength(x: number): number
	local far = 1 - clamp((x - FADE_FROM) / (GuideArt.AHEAD - FADE_FROM), 0, 1)
	local near = clamp((x - GuideArt.LIGHT - 1) / 12, 0, 1)
	return far * near
end

local function coming(c: Canvas, presses: { Guide.Press }, tick: number, u: number, look: Look)
	local first = math.ceil(tick / PITCH)
	for k = first, first + math.floor(GuideArt.AHEAD / (PITCH * STEP)) do
		local at = k * PITCH
		local press = presses[at + 1]
		local x = (at - tick) * STEP
		local a = strength(x)
		if press == "hold" then
			put(c, x * u, 0, 9 * u, 17 * u * (0.5 + 0.5 * a), look.color, a, 2.5 * u, LEAN)
		elseif press == "letgo" then
			dot(c, x * u, 0, 4 * u, DIM, a * 0.75)
		elseif press == "phase" then
			if presses[at + 1 - PITCH] ~= "phase" then
				put(c, x * u, 0, 27 * u, 27 * u, look.phase, a * 0.25, 6 * u, 45)
				put(c, x * u, 0, 17 * u, 17 * u, look.phase, a, 3 * u, 45)
			else
				put(c, x * u, 0, 9 * u, 4 * u, look.phase, a * 0.7, 2 * u)
			end
		end
	end
end

-- `tick` may lie between two; `calm` leaves out what only moves for show.
function GuideArt.paint(c: Canvas, s: State, presses: { Guide.Press }, tick: number, u: number, look: Look, calm: boolean)
	c.count = 0
	-- Shade behind it all, so it reads in the bright worlds too.
	local reach, tall = GuideArt.AHEAD * u, 48 * u
	shade(put(c, -80 * u, 0, 160 * u, tall, BLACK, 1), BLACK, 0, BLACK, 0.36)
	shade(put(c, reach / 2, 0, reach, tall, BLACK, 1), BLACK, 0.36, BLACK, 0)
	coming(c, presses, tick, u, look)

	local phasing = s.press == "phase"
	local color = if phasing then look.phase else look.color
	local r = GuideArt.LIGHT * u
	if not calm then
		if s.press == "hold" then
			for i = 0, 1 do
				local p = (s.t / RIPPLE + i * 0.5) % 1
				ring(c, 0, 0, 2 * r * (1 + 0.75 * p), 2 * r * (1 + 0.75 * p), color, (1 - p) ^ 2 * 0.6 * s.down, 1.5 * u, 2 * r)
			end
		elseif phasing and s.since < BURST then
			local p = s.since / BURST
			local out = 2 * r * (1 + 1.5 * (1 - (1 - p) ^ 3))
			ring(c, 0, 0, out, out, color, (1 - p) * 0.9, 4 * u * (1 - p), out)
		end
	end
	-- The light: a thin ring when it's let go, filled and glowing while it's held.
	local lit = math.max(s.down, if phasing then 0.7 else 0)
	for i = 1, 4 do
		dot(c, 0, 0, 2 * r * (1.95 - 0.22 * i), color, 0.13 * lit)
	end
	dot(c, 0, 0, 2 * r, BLACK, 0.55)
	ring(c, 0, 0, 2 * r - 2 * u, 2 * r - 2 * u, if lit > 0.5 then color else DIM, 0.45 + 0.55 * lit, 1.5 * u, r)
	local core = 2 * r * (0.3 + 0.44 * lit)
	dot(c, 0, 0, core, if lit > 0.3 then color else DIM, 0.4 + 0.6 * lit)
	dot(c, 0, -core * 0.1, core * 0.62, look.bright, 0.75 * lit)
end

return GuideArt
