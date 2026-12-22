--!strict
-- The maths behind GUI motion: numbers that count up, bars that chase their value, and
-- staggered starts. Pure, so it can be tested headless; client/Motion does the drawing.

local UiMotion = {}

-- Whole number shown `t` seconds into a count from `from` to `to`. Fast at first, then
-- settles; exact from `duration` on.
function UiMotion.countAt(from: number, to: number, t: number, duration: number): number
	if duration <= 0 or t >= duration then
		return to
	end
	local left = 1 - math.max(0, t) / duration
	return math.round(to + (from - to) * left * left * left)
end

-- Longer counts take a little longer, within limits.
function UiMotion.countSeconds(from: number, to: number): number
	return math.clamp(0.25 + math.abs(to - from) * 0.02, 0.3, 1.1)
end

-- Move `current` towards `target`, the same at any frame rate, without overshooting.
function UiMotion.approach(current: number, target: number, rate: number, dt: number): number
	local nextValue = current + (target - current) * (1 - math.exp(-rate * math.max(0, dt)))
	return if math.abs(target - nextValue) < 0.001 then target else nextValue
end

-- Start delay of the i-th item (from 1) in a cascade. Later items share the last delay,
-- so a long list never keeps you waiting.
function UiMotion.stagger(i: number, step: number, most: number): number
	return math.min(math.max(0, i - 1) * step, most)
end

-- Neon tube flicker: brightness 0..1, `t` seconds after it starts. Two quick dips, then steady.
function UiMotion.flicker(t: number): number
	if (t >= 0 and t < 0.05) or (t >= 0.11 and t < 0.19) then
		return 0.25
	end
	return 1
end

-- The "?" on a hidden ride: it sways and bobs, and every few seconds gives an excited
-- shake with a little hop. Returns degrees turned, height (1 = the top of a hop) and
-- brightness 0..1. Smooth from start to end, so it can start at any `t` >= 0.
local SHAKE_EVERY = 3.6
local SHAKE_SECONDS = 0.8

function UiMotion.mystery(t: number): (number, number, number)
	local p = math.min(1, (t % SHAKE_EVERY) / SHAKE_SECONDS)
	local fade = (1 - p) * (1 - p)
	local turn = 7 * math.sin(t * 1.7) + 20 * fade * math.sin(p * math.pi * 6)
	local height = 0.3 * math.sin(t * 2.6) + 0.7 * math.sin(p * math.pi)
	local glow = 0.4 + 0.25 * math.sin(t * 2.2) + 0.35 * math.sin(p * math.pi)
	return turn, height, glow
end

-- Follows music by ear: feed it the loudness every frame. `level` is how loud it is
-- compared with the loudest lately (0..1), and `glow` jumps to 1 on a beat and dies away.
export type Beat = { peak: number, slow: number, level: number, glow: number }

local QUIET = 5 -- below this it counts as silence
local BEAT_JUMP = 0.12 -- how far above its recent average the level must leap

function UiMotion.newBeat(): Beat
	return { peak = 0, slow = 0, level = 0, glow = 0 }
end

function UiMotion.hear(b: Beat, loudness: number, dt: number)
	b.peak = math.max(loudness, b.peak * math.exp(-0.15 * dt))
	b.level = if b.peak > QUIET then loudness / b.peak else 0
	b.glow *= math.exp(-5 * dt)
	if b.level > b.slow + BEAT_JUMP and b.glow < 0.4 then
		b.glow = 1
	end
	b.slow += (b.level - b.slow) * (1 - math.exp(-6 * dt))
end

-- One full backflip of a letter, `p` from 0 to 1: degrees turned and height of the hop (0..1).
function UiMotion.letterFlip(p: number): (number, number)
	p = math.clamp(p, 0, 1)
	local eased = 1 - (1 - p) ^ 3
	return if p >= 1 then 0 else -360 * eased, math.sin(math.pi * p)
end

return UiMotion
