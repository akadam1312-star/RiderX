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

return UiMotion
