--!strict
-- The choreography of a loot box opening: where the crate, its lid and walls, and the
-- prize are at every moment. Pure maths, so it can be tested headless; client/BoxOpening
-- draws it. Studs and radians; the crate stands on y = 0 around its own centre.
--
-- The show: the crate drops in and squashes, every tap makes it hop, cracks its glass a bit
-- further and pops the lid wider, the last tap winds it up (lift, spin, squeeze), then the
-- glass shatters, the walls blow open and the prize rises out as a shape of light that
-- cools into its real colours. For an epic or better, time nearly stops as the glass goes.
--
-- Tier 0 = shards, 1 = common, 2 = rare, 3 = epic, 4 = legendary, 5 = mythic.

local Shatter = require("./Shatter")

local BoxShow = {}

export type Crate = {
	y: number,
	wide: number, -- scale across
	tall: number, -- scale up
	yaw: number,
	gap: number, -- studs of light between the walls and the lid
	lidTilt: number,
}

export type Flying = {
	x: number, -- outward from the crate for walls, sideways for the lid
	y: number,
	turn: number, -- how far it has fallen open or tumbled
	fade: number, -- 0 solid .. 1 gone
}

-- A piece of glass: how far it is from its place in the pane (x along it, z away from the
-- box), how it has turned, and how much it has faded.
export type Glass = { x: number, y: number, z: number, rx: number, ry: number, rz: number, fade: number }

export type Prize = {
	scale: number,
	y: number,
	yaw: number,
	light: number, -- 1 = pure white light, 0 = its own colours
}

BoxShow.TAPS = { [0] = 2, 2, 3, 4, 5, 6 } :: { [number]: number }
BoxShow.CHARGE = { [0] = 0.45, 0.5, 0.65, 0.9, 1.3, 1.7 } :: { [number]: number } -- seconds of wind-up
BoxShow.SETTLE = { [0] = 1.2, 0.9, 1.0, 1.2, 1.5, 1.8 } :: { [number]: number } -- until you can close it

BoxShow.DROP = 0.4 -- seconds the crate falls
BoxShow.PIECES_GONE = 0.75 -- seconds after the burst until walls and lid have faded
BoxShow.GLASS_GONE = 1.1 -- and until the last of the glass has
BoxShow.REST_YAW = 0.36 -- the crate stands at an angle, so you see two sides
local DROP_HEIGHT = 11
local SQUEEZE_AT = 0.82 -- part of the wind-up where the crate stops growing and clenches
local TURNS = { [0] = 0, 1, 1, 2, 3, 4 } :: { [number]: number } -- whole turns, so it ends facing you
local TAU = 2 * math.pi

local function smooth(u: number): number
	u = math.clamp(u, 0, 1)
	return u * u * (3 - 2 * u)
end

-- 0 to 1 with a little overshoot.
function BoxShow.backOut(u: number): number
	if u <= 0 then
		return 0
	elseif u >= 1 then
		return 1
	end
	local v = u - 1
	return 1 + 2.7 * v * v * v + 1.7 * v * v
end

-- Squash that rings out: -amount at t = 0, then a few smaller bounces.
local function ring(t: number, amount: number): number
	return -amount * math.exp(-7 * t) * math.cos(21 * t)
end

local function squash(c: Crate, k: number)
	c.tall *= 1 + k
	c.wide *= 1 - k * 0.55
end

function BoxShow.tapsFor(tier: number): number
	return BoxShow.TAPS[tier] or 2
end

-- Which rarity's colour the light shows after `tap` taps. It climbs towards the prize
-- and only the last tap gives it away.
function BoxShow.hint(tier: number, tap: number): number
	local taps = BoxShow.tapsFor(tier)
	if tier <= 1 or tap >= taps then
		return tier
	end
	return math.clamp(math.floor(1 + math.max(0, tap - 1) * (tier - 1) / (taps - 1)), 1, tier - 1)
end

-- How far the cracks have spread over the glass, 0..1. Each tap runs them further in a
-- flash; the wind-up finishes them.
function BoxShow.cracks(tier: number, tap: number, tapped: number, charge: number): number
	local taps = BoxShow.tapsFor(tier)
	local function after(n: number): number
		return 0.8 * math.clamp(n / taps, 0, 1) ^ 1.3
	end
	local spread = 1 - math.exp(-22 * math.max(0, tapped))
	local shown = after(tap - 1) + (after(tap) - after(tap - 1)) * spread
	return shown + (1 - shown) * math.clamp(charge, 0, 1)
end

-- The slow motion after the burst: how fast the show runs, `real` seconds after it (1 =
-- normal speed). Rarer prizes hang longer.
BoxShow.HANG = { [0] = 0, 0, 0, 0.22, 0.32, 0.42 } :: { [number]: number }
local HANG_FROM = 0.05 -- the glass is just clear of the frame
local HANG_SPEED = 0.1
function BoxShow.speed(tier: number, real: number): number
	local hang = BoxShow.HANG[tier] or 0
	if hang <= 0 or real < HANG_FROM then
		return 1
	end
	return HANG_SPEED + (1 - HANG_SPEED) * smooth((real - HANG_FROM - hang) / 0.18)
end

-- The crate before it bursts. `t` = seconds since it appeared, `tap` = taps so far,
-- `tapped` = seconds since the last one, `charge` = 0..1 through the final wind-up.
function BoxShow.crate(tier: number, t: number, tap: number, tapped: number, charge: number): Crate
	local c: Crate = { y = 0, wide = 1, tall = 1, yaw = BoxShow.REST_YAW, gap = 0, lidTilt = 0 }
	if t < BoxShow.DROP then
		local u = math.max(0, t) / BoxShow.DROP
		c.y = DROP_HEIGHT * (1 - u * u)
		c.yaw -= 1.8 * (1 - u)
		squash(c, 0.16 * u) -- stretched by the fall
		return c
	end
	local landed = t - BoxShow.DROP
	squash(c, ring(landed, 0.3))
	c.yaw += 0.16 * math.sin(landed * 0.9)
	local k = math.clamp(tap / BoxShow.tapsFor(tier), 0, 1)

	if tap > 0 then
		squash(c, ring(tapped, 0.14 + 0.1 * k))
		local hop = math.clamp((tapped - 0.05) / 0.3, 0, 1)
		c.y = (0.5 + 0.9 * k) * 4 * hop * (1 - hop)
		-- The lid jumps up and settles a bit further open each time, tipping either way.
		local side = if tap % 2 == 1 then 1 else -1
		c.gap = 0.42 * k + 0.55 * math.exp(-6 * tapped) * math.abs(math.sin(11 * tapped))
		c.lidTilt = side * (0.05 * k + 0.16 * math.exp(-5 * tapped) * math.sin(11 * tapped))
	elseif charge <= 0 then
		-- Nobody has touched it yet: a small impatient hop every couple of seconds.
		local h = (landed % 2.2 - 1.6) / 0.3
		if h > 0 and h < 1 then
			c.y = 0.35 * 4 * h * (1 - h)
			c.gap = 0.12 * math.sin(h * math.pi)
			c.lidTilt = 0.05 * math.sin(h * TAU)
		end
	end

	if charge > 0 then
		local u = math.clamp(charge, 0, 1)
		c.y += 1.3 * smooth(u)
		c.yaw += TAU * (TURNS[tier] or 0) * u ^ 2.4
		local clench = smooth((u - SQUEEZE_AT) / (1 - SQUEEZE_AT))
		local size = 1 + 0.08 * smooth(u / SQUEEZE_AT) - 0.36 * clench
		c.wide *= size
		c.tall *= size
		c.gap *= 1 - clench
		c.lidTilt *= 1 - clench
	end
	return c
end

local function fadeAt(t: number): number
	return smooth((t - 0.25) / (BoxShow.PIECES_GONE - 0.25))
end

-- A wall, `t` seconds after the burst. It falls open about its bottom edge while it is
-- thrown outward; rarer prizes throw harder.
function BoxShow.wall(tier: number, t: number): Flying
	t = math.max(0, t)
	local power = tier / 4
	local out = 1 - math.exp(-3.2 * t)
	return {
		x = (2.2 + 5.5 * power) * out,
		y = (3 + 7 * power) * t - 11 * t * t,
		turn = 1.75 * (1 - math.exp(-9 * t)) + 5 * power * t,
		fade = fadeAt(t),
	}
end

function BoxShow.lid(tier: number, t: number): Flying
	t = math.max(0, t)
	local power = tier / 4
	return {
		x = (1.5 + 3 * power) * t,
		y = (13 + 9 * power) * t - 9 * t * t,
		turn = (5 + 5 * power) * t,
		fade = fadeAt(t),
	}
end

-- One piece of a pane (from shared/Shatter), `t` seconds after the burst: flung outward and
-- a bit up, the splinters round the crack fastest, then falling.
function BoxShow.glass(tier: number, s: Shatter.Shard, t: number): Glass
	t = math.max(0, t)
	local power = tier / 4
	local x, y, z, rx, ry, rz = Shatter.pose(s, t)
	local spread = 3 + 2.5 * power
	local out = (5 + 5 * power) * (1 - math.exp(-2.6 * t)) * (0.55 + 0.45 * (1 - s.size))
	return {
		x = x * spread,
		-- Shatter's y points down.
		y = -y * spread + (3 + 3 * power) * t - 5 * t * t,
		z = z * spread + out,
		rx = rx * 0.8,
		ry = ry * 0.8,
		rz = rz * 0.8,
		fade = smooth((t - 0.35) / (BoxShow.GLASS_GONE - 0.35 - 0.2 * (1 - s.size))),
	}
end

-- A ride, `t` seconds after the burst: rises, spins to face you side on, then sways.
function BoxShow.ride(tier: number, t: number): Prize
	t = math.max(0, t)
	local spin = 1 - math.clamp(t / 1.25, 0, 1)
	return {
		scale = BoxShow.backOut((t - 0.04) / 0.5),
		y = -1.2 * (1 - smooth(t / 0.6)) + 0.12 * math.sin(t * 2.2),
		yaw = -TAU * (if tier >= 3 then 2 else 1) * spin * spin * spin
			+ 0.4 * math.sin(math.max(0, t - 1.25) * 1.1),
		light = 1 - smooth((t - 0.3) / 0.5),
	}
end

-- A recolor comes out in the ride's ordinary paint. Once that has sunk in, its own colours
-- sweep over it from nose to tail behind a white-hot edge.
BoxShow.RECOLOR_AT = 1.75
BoxShow.RECOLOR_SECONDS = 0.75
BoxShow.RECOLOR_SETTLE = 3.3 -- until you can close it, in place of SETTLE

-- A part `along` the ride (0 = nose, 1 = tail), `t` seconds after the burst: how much of the
-- new paint it has, and how white-hot it is, both 0..1.
function BoxShow.repaint(along: number, t: number): (number, number)
	local edge = (t - BoxShow.RECOLOR_AT) / BoxShow.RECOLOR_SECONDS * 1.5 - 0.15
	local past = edge - along
	return smooth(past / 0.1 + 0.5), 0.9 * math.exp(-(past / 0.13) ^ 2)
end

-- Shard i of n, `t` seconds after the burst: thrown up out of the box, then circling.
-- Returns x, y, z, scale.
function BoxShow.shard(i: number, n: number, t: number): (number, number, number, number)
	t = math.max(0, t)
	local turn = i / math.max(1, n) * TAU + 0.9 * t
	local out = smooth((t - 0.03 * (i - 1)) / 0.75)
	local r = 3.6 * out
	local fountain = 4.5 * math.sin(math.pi * out) * (0.6 + 0.4 * (i * 0.618 % 1))
	return math.cos(turn) * r,
		0.4 + fountain + 0.18 * math.sin(2 * t + i * 1.7),
		math.sin(turn) * r * 0.7,
		BoxShow.backOut((t - 0.03 * (i - 1)) / 0.3)
end

-- The "+N SHARDS" number counts up as the shards arrive.
BoxShow.COUNT_FROM = 0.25
BoxShow.COUNT_SECONDS = 0.6

return BoxShow
