--!strict
-- The people on the rides, sculpted for close-ups: a motorcyclist in race leathers with
-- pads, gloves and boots, a full-face helmet, and the driver you see through a car's window.
-- Shapes only; shared/RideMesh asks for them and says in which colours. Body space as in
-- shared/Vehicles: x forward, y up, z towards the camera.

local MeshKit = require("./MeshKit")

type Mesh = MeshKit.Mesh
type Rgb = MeshKit.Rgb
type Joint = MeshKit.Joint

export type Colors = {
	accent: Rgb, -- helmet, pads, gloves and boots
	rider: Rgb, -- sleeves and trousers
	suit: Rgb, -- body
	visor: Rgb,
	light: Rgb, -- stripes
	dark: Rgb, -- soles, straps, seams
}

local RideFigure = {}

local rad = math.rad
local TAU = 2 * math.pi

local function mix(a: Rgb, b: Rgb, t: number): Rgb
	return { a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, a[3] + (b[3] - a[3]) * t }
end

-- A helmet's shell, out from the middle: long at the back, a chin guard in front, cut off
-- at the neck.
local function shell(x: number, y: number, z: number): (number, number, number)
	local chin = MeshKit.smooth(0.05, 0.8, x) * MeshKit.smooth(0.05, -0.35, y)
	local back = MeshKit.smooth(-0.2, -1, x) * MeshKit.smooth(-0.7, 0.1, y)
	local jaw = MeshKit.smooth(-0.2, -0.9, y)
	return x * (1 + 0.05 * back - 0.12 * jaw * (1 - chin)) + 0.2 * chin,
		math.max(y, -0.8) * (if y > 0 then 1.02 else 1.05),
		z * (0.92 - 0.14 * chin - 0.1 * jaw)
end

-- A panel lying on the helmet: `yaw` round it from the front, `pitch` up from level (past 90
-- it goes over the top and down the back). Degrees; `lift` is how far it stands off.
local function patch(mesh: Mesh, at: { number }, r: number, yaw: { number }, pitch: { number }, lift: number, look: MeshKit.LookOf, step: number)
	local long = math.max(2, math.ceil((yaw[2] - yaw[1]) / step))
	local tall = math.max(2, math.ceil((pitch[2] - pitch[1]) / step))
	local rings: { { number } } = {}
	for i = 0, long do
		local ring: { number } = {}
		local a = rad(yaw[1] + (yaw[2] - yaw[1]) * i / long)
		local ends = i == 0 or i == long
		local function put(k: number, out: number)
			local p = rad(pitch[1] + (pitch[2] - pitch[1]) * k / tall)
			local x, y, z = shell(math.cos(p) * math.cos(a), math.sin(p), math.cos(p) * math.sin(a))
			table.insert(ring, at[1] + x * r * out)
			table.insert(ring, at[2] + y * r * out)
			table.insert(ring, at[3] + z * r * out)
		end
		for k = 0, tall do
			put(k, 1 + (if ends or k == 0 or k == tall then lift * 0.25 else lift))
		end
		for k = tall, 0, -1 do
			put(k, 0.94)
		end
		table.insert(rings, ring)
	end
	MeshKit.skin(mesh, rings, look)
end

-- A full-face helmet of radius `r`; `small` leaves out what only shows on a big one.
function RideFigure.helmet(mesh: Mesh, x: number, y: number, z: number, r: number, c: Colors, small: boolean?)
	local at = { x, y, z }
	local step = if small then 20 else 12
	local function panel(whole: Mesh, middle: { number }, size: number, yaw: { number }, pitch: { number }, lift: number, look: MeshKit.LookOf)
		patch(whole, middle, size, yaw, pitch, lift, look, step)
	end
	local deep = mix(c.accent, c.dark, 0.55)
	MeshKit.ball(mesh, x, y, z, r, r, r, { c = c.accent, finish = "paint" }, if small then 20 else 32, shell)
	if not small then
		panel(mesh, at, r, { -84, 84 }, { -17, 31 }, 0.02, { c = c.dark, finish = "matte" }) -- visor seal
	end
	panel(mesh, at, r, { -78, 78 }, { -11, 26 }, if small then 0.075 else 0.055, { c = c.visor, finish = "gloss" })
	panel(mesh, at, r, { -9, 9 }, { 38, 196 }, 0.022, { c = c.light, finish = "paint" }) -- racing stripe
	for _, side in { 1, -1 } do
		local a, b = 14 * side, 21 * side
		panel(mesh, at, r, { math.min(a, b), math.max(a, b) }, { 38, 190 }, 0.018, { c = deep, finish = "paint" })
		-- A flash along the side and the pivot the visor turns on.
		local p, q = 98 * side, 158 * side
		panel(mesh, at, r, { math.min(p, q), math.max(p, q) }, { -20, -6 }, 0.022, { c = c.light, finish = "paint" })
		MeshKit.disc(mesh, x + r * 0.06, y + r * 0.1, r * 0.3, z + side * r * 0.9, r * 0.12, { c = deep, finish = "metal" })
		if small then
			continue
		end
		local v = 26 * side
		panel(mesh, at, r, { math.min(v, v - 16 * side), math.max(v, v - 16 * side) }, { -38, -31 }, 0.03, { c = c.dark, finish = "matte" }) -- chin vents
		local u = 20 * side
		panel(mesh, at, r, { math.min(u, u + 14 * side), math.max(u, u + 14 * side) }, { 42, 50 }, 0.035, { c = c.dark, finish = "matte" }) -- brow vents
	end
	panel(mesh, at, r, { 150, 210 }, { 24, 38 }, 0.1, { c = deep, finish = "paint" }) -- lip at the back
	MeshKit.limb(mesh, {
		{ x = x - r * 0.12, y = y - r * 1.15, z = z, r = r * 0.42, side = r * 0.42 },
		{ x = x - r * 0.06, y = y - r * 0.6, z = z, r = r * 0.5, side = r * 0.5 },
	}, { c = c.dark, finish = "cloth" }, 14) -- neck
end

-- A gloved fist round a grip at (x, y).
local function fist(mesh: Mesh, x: number, y: number, z: number, side: number, c: Colors)
	MeshKit.ball(mesh, x - 0.03, y + 0.01, z, 0.095, 0.085, 0.11, { c = c.accent, finish = "cloth" }, 14)
	for i = 0, 3 do
		local fz = z + (i - 1.5) * 0.052
		MeshKit.limb(mesh, {
			{ x = x + 0.0, y = y + 0.075, z = fz, r = 0.03, side = 0.028 },
			{ x = x + 0.082, y = y + 0.03, z = fz, r = 0.032, side = 0.029 },
			{ x = x + 0.06, y = y - 0.055, z = fz, r = 0.026, side = 0.026 },
		}, { c = mix(c.accent, c.dark, 0.12 + 0.1 * (i % 2)), finish = "cloth" }, 6)
	end
	MeshKit.ball(mesh, x + 0.01, y + 0.088, z, 0.05, 0.022, 0.085, { c = c.dark, finish = "matte" }, 10) -- knuckle guard
	MeshKit.limb(mesh, {
		{ x = x - 0.02, y = y - 0.06, z = z - side * 0.1, r = 0.03, side = 0.03 },
		{ x = x + 0.05, y = y - 0.07, z = z - side * 0.07, r = 0.027, side = 0.027 },
	}, { c = c.accent, finish = "cloth" }, 6) -- thumb
end

-- A boot with its ankle at (x, y), toes pointing `turn` radians up from level.
local function boot(mesh: Mesh, x: number, y: number, z: number, fromX: number, fromY: number, c: Colors)
	local dx, dy = fromX - x, fromY - y
	local m = math.max(1e-3, math.sqrt(dx * dx + dy * dy))
	dx, dy = dx / m, dy / m
	MeshKit.limb(mesh, {
		{ x = x + dx * 0.34, y = y + dy * 0.34, z = z, r = 0.125, side = 0.12 },
		{ x = x + dx * 0.16, y = y + dy * 0.16, z = z, r = 0.1, side = 0.1 },
		{ x = x, y = y + 0.03, z = z, r = 0.1, side = 0.095 },
	}, { c = c.accent, finish = "cloth" }, 14)
	MeshKit.bar(mesh, x + dx * 0.3 - dy * 0.12, y + dy * 0.3 + dx * 0.12, x + dx * 0.08 - dy * 0.12, y + dy * 0.08 + dx * 0.12, 0.035, z, 0.1, false, { c = c.light, finish = "paint" }) -- shin plate
	-- Foot: heel to toe, over a dark sole.
	local top = { x - 0.13, y + 0.05, x - 0.05, y + 0.1, x + 0.06, y + 0.09, x + 0.17, y + 0.03, x + 0.27, y - 0.015, x + 0.32, y - 0.06 }
	MeshKit.loft(
		mesh,
		MeshKit.profile(MeshKit.rounded(top), { x - 0.13, y - 0.07, x + 0.32, y - 0.075 }, 0.1),
		{ x = 0, y = 0, a = 0, z = z },
		0.075,
		{ c = c.accent, finish = "cloth" }
	)
	MeshKit.loft(
		mesh,
		MeshKit.profile({ x - 0.14, y - 0.06, x + 0.33, y - 0.065 }, { x - 0.14, y - 0.12, x - 0.03, y - 0.12, x - 0.02, y - 0.1, x + 0.05, y - 0.1, x + 0.06, y - 0.115, x + 0.28, y - 0.11, x + 0.33, y - 0.08 }, 0.105),
		{ x = 0, y = 0, a = 0, z = z },
		0.02,
		{ c = c.dark, finish = "matte" }
	)
	MeshKit.bar(mesh, x - 0.07, y + 0.0, x + 0.06, y - 0.02, 0.03, z, 0.21, false, { c = c.dark, finish = "matte" }) -- strap
end

-- The crouched motorcyclist. `body` takes everything but the helmet, which goes into `head`
-- so it can wobble by itself.
function RideFigure.rider(body: Mesh, head: Mesh, hip: { number }, hand: { number }, foot: { number }, legOut: number, armOut: number, c: Colors)
	local hx, hy = hip[1], hip[2]
	local sx, sy = hx + 0.5, hy + 0.72
	local function spine(t: number, off: number): (number, number)
		-- Along the back, `off` studs towards it: a crouch rounds it.
		local bow = off + 0.07 * math.sin(math.pi * t)
		return hx + (sx - hx) * t - 0.82 * bow, hy + (sy - hy) * t + 0.57 * bow
	end
	local function joint(t: number, off: number, r: number, side: number): Joint
		local x, y = spine(t, off)
		return { x = x, y = y, z = 0, r = r, side = side }
	end
	local cloth: MeshKit.Finish = "cloth"
	local leather = mix(c.suit, c.dark, 0.62) -- the suit: near black, so the colours stand out
	local panel = mix(c.rider, c.light, 0.2)
	-- Body: dark leathers with a pale yoke over the shoulders and an accent band under it.
	MeshKit.limb(body, {
		joint(-0.06, 0, 0.17, 0.2),
		joint(0.14, 0, 0.18, 0.21),
		joint(0.45, 0, 0.185, 0.215),
		joint(0.75, 0.01, 0.22, 0.27),
		joint(0.98, 0.0, 0.18, 0.25),
		joint(1.12, -0.03, 0.1, 0.12),
	}, {
		c = leather,
		finish = cloth,
		tint = function(_, _, _, t, u)
			local flank = math.abs(math.sin(u * TAU)) > 0.6
			if t > 0.5 and t < 0.6 then
				return c.accent, "paint"
			elseif t >= 0.6 and t < 0.86 then
				return panel, nil
			elseif t > 0.24 and t < 0.44 and flank then
				return mix(leather, c.accent, 0.4), nil
			end
			return nil, nil
		end,
	}, 24)
	-- The hump racers wear, and a spine guard below it.
	local bx, by = spine(0.84, 0.13)
	local lean = 0.96
	MeshKit.ball(body, bx, by, 0, 0.17, 0.17, 0.13, { c = leather, finish = "paint" }, 18, function(x, y, z)
		-- Longer along the back.
		local along, across = x * math.cos(lean) + y * math.sin(lean), y * math.cos(lean) - x * math.sin(lean)
		along *= 1.45
		return along * math.cos(lean) - across * math.sin(lean), along * math.sin(lean) + across * math.cos(lean), z
	end)
	for i = 0, 2 do
		local gx, gy = spine(0.26 + i * 0.12, 0.165)
		MeshKit.ball(body, gx, gy, 0, 0.05, 0.05, 0.07, { c = c.dark, finish = "matte" }, 8)
	end
	-- Belt.
	local wx, wy = spine(0.12, 0)
	MeshKit.limb(body, {
		{ x = wx - 0.02, y = wy - 0.03, z = 0, r = 0.196, side = 0.226 },
		{ x = wx + 0.015, y = wy + 0.02, z = 0, r = 0.196, side = 0.226 },
	}, { c = c.dark, finish = "matte" }, 14)

	local fx, fy = foot[1], foot[2]
	local kx, ky = (hx + fx) / 2 + 0.45, (hy + fy) / 2 + 0.2
	local ex, ey = (sx + hand[1]) / 2 - 0.02, math.min(sy, hand[2]) - 0.1
	for _, side in { 1, -1 } do
		local lz = legOut * side
		-- Thigh, then shin: two pieces, so the knee stays a knee.
		MeshKit.limb(body, {
			{ x = hx - 0.02, y = hy - 0.0, z = side * math.min(0.13, legOut * 0.6), r = 0.175, side = 0.15 },
			{ x = hx + (kx - hx) * 0.4, y = hy + (ky - hy) * 0.4 + 0.015, z = lz * 0.86, r = 0.168, side = 0.145 },
			{ x = kx - 0.03, y = ky, z = lz + side * 0.02, r = 0.122, side = 0.115 },
		}, {
			c = leather,
			finish = cloth,
			tint = function(_, _, _, t, u)
				-- A pale panel along the outside, edged with the accent over the knee.
				local out = math.sin(u * TAU) * side
				if t > 0.6 and t < 0.72 then
					return c.accent, nil
				end
				return if out > 0.3 and t > 0.12 and t < 0.6 then panel else nil, nil
			end,
		}, 18)
		MeshKit.limb(body, {
			{ x = kx - 0.02, y = ky + 0.01, z = lz + side * 0.02, r = 0.12, side = 0.112 },
			{ x = kx + (fx - kx) * 0.4 - 0.035, y = ky + (fy - ky) * 0.4, z = lz + side * 0.01, r = 0.115, side = 0.105 },
			{ x = fx + 0.02, y = fy + 0.14, z = lz, r = 0.08, side = 0.08 },
		}, {
			c = leather,
			finish = cloth,
			tint = function(_, _, _, t, u)
				return if math.sin(u * TAU) * side > 0.3 and t < 0.7 then panel else nil, nil
			end,
		}, 14)
		-- Knee: a cup and a slider.
		MeshKit.ball(body, kx + 0.045, ky + 0.02, lz + side * 0.03, 0.095, 0.11, 0.092, { c = c.accent, finish = "paint" }, 14)
		MeshKit.ball(body, kx + 0.02, ky - 0.01, lz + side * 0.11, 0.06, 0.075, 0.035, { c = c.dark, finish = "matte" }, 10)
		boot(body, fx, fy, lz, kx, ky, c)

		local az = armOut * side
		local function sleeve(_: number, _: number, _: number, t: number, u: number): (Rgb?, MeshKit.Finish?)
			return if math.sin(u * TAU) * side > 0.1 and t > 0.1 and t < 0.92 then panel else nil, nil -- pale outside, dark inside
		end
		local uz = 0.23 * side
		MeshKit.limb(body, {
			{ x = sx - 0.01, y = sy + 0.01, z = uz, r = 0.125, side = 0.115 },
			{ x = sx + (ex - sx) * 0.45, y = sy + (ey - sy) * 0.45, z = uz + (az - uz) * 0.6 + side * 0.03, r = 0.108, side = 0.1 },
			{ x = ex, y = ey, z = az + side * 0.05, r = 0.085, side = 0.082 },
		}, {
			c = leather,
			finish = cloth,
			tint = sleeve,
		}, 14)
		MeshKit.limb(body, {
			{ x = ex, y = ey, z = az + side * 0.05, r = 0.084, side = 0.082 },
			{ x = ex + (hand[1] - ex) * 0.4, y = ey + (hand[2] - ey) * 0.4, z = az + side * 0.035, r = 0.084, side = 0.08 },
			{ x = hand[1] - 0.09, y = hand[2] - 0.025 * math.sign(hand[2] - ey), z = az, r = 0.06, side = 0.06 },
		}, {
			c = leather,
			finish = cloth,
			tint = sleeve,
		}, 14)
		-- Shoulder cup, elbow pad, glove cuff.
		MeshKit.ball(body, sx - 0.03, sy + 0.035, uz + side * 0.045, 0.115, 0.1, 0.088, { c = c.accent, finish = "paint" }, 14)
		MeshKit.ball(body, ex - 0.015, ey - 0.03, az + side * 0.06, 0.075, 0.065, 0.072, { c = c.accent, finish = "paint" }, 12)
		local cx, cy = hand[1] - ex, hand[2] - ey
		local cm = math.max(0.01, math.sqrt(cx * cx + cy * cy))
		cx, cy = cx / cm, cy / cm
		MeshKit.limb(body, {
			{ x = hand[1] - cx * 0.21, y = hand[2] - cy * 0.21, z = az, r = 0.088, side = 0.088 },
			{ x = hand[1] - cx * 0.1, y = hand[2] - cy * 0.1, z = az, r = 0.07, side = 0.072 },
		}, { c = c.accent, finish = cloth }, 14)
		fist(body, hand[1], hand[2], az, side, c)
		-- Grip end and brake lever.
		MeshKit.bar(body, hand[1], hand[2], hand[1], hand[2], 0.085, az + side * 0.15, 0.1, false, { c = c.dark, finish = "matte" })
		MeshKit.bar(body, hand[1] + 0.05, hand[2] + 0.02, hand[1] + 0.13, hand[2] - 0.02, 0.025, az + side * 0.03, 0.2, false, { c = panel, finish = "metal" })
	end
	MeshKit.bar(body, hand[1], hand[2], hand[1], hand[2], 0.07, 0, 2 * armOut, false, { c = c.dark, finish = "metal" }) -- handlebar
	RideFigure.helmet(head, sx + 0.2, sy + 0.4, 0, 0.33, c)
end

-- A driver from the chest up, the head at (x, y) with radius `r`: seat, harness and a wheel.
-- `most`: how far out the door lets an arm reach.
function RideFigure.driver(body: Mesh, head: Mesh, x: number, y: number, z: number, r: number, c: Colors, most: number)
	RideFigure.helmet(head, x, y, z, r, c, true)
	local chest = y - r * 2.3
	MeshKit.limb(body, {
		{ x = x - r * 0.35, y = chest - r, z = z, r = r * 0.95, side = r * 1.2 },
		{ x = x - r * 0.25, y = chest + r * 0.3, z = z, r = r * 0.9, side = r * 1.35 },
		{ x = x - r * 0.12, y = chest + r * 1.1, z = z, r = r * 0.45, side = r * 0.6 },
	}, {
		c = c.suit,
		finish = "cloth",
		tint = function(_, _, pz)
			local off = math.abs(math.abs(pz - z) - r * 0.6)
			return if off < r * 0.2 then c.accent else nil, nil -- harness
		end,
	}, 14)
	-- Seat with a headrest.
	MeshKit.limb(body, {
		{ x = x - r * 1.5, y = chest - r * 1.2, z = z, r = r * 0.4, side = r * 1.35 },
		{ x = x - r * 1.65, y = y - r * 0.6, z = z, r = r * 0.34, side = r * 1.15 },
		{ x = x - r * 1.7, y = y + r * 0.35, z = z, r = r * 0.28, side = r * 0.75 },
	}, { c = mix(c.dark, c.accent, 0.12), finish = "matte" }, 14)
	-- Arms to the steering wheel.
	local wx, wy = x + r * 2.3, chest + r * 0.35
	for _, side in { 1, -1 } do
		local function out(by: number, thick: number): number
			return math.clamp(z + side * r * by, thick - most, most - thick)
		end
		MeshKit.limb(body, {
			{ x = x - r * 0.2, y = chest + r * 0.5, z = out(1.15, r * 0.38), r = r * 0.38, side = r * 0.38 },
			{ x = x + r * 0.9, y = chest - r * 0.35, z = out(1.2, r * 0.32), r = r * 0.32, side = r * 0.32 },
			{ x = wx - r * 0.25, y = wy, z = z + side * r * 0.75, r = r * 0.24, side = r * 0.24 },
		}, { c = c.suit, finish = "cloth" }, 12)
		MeshKit.ball(body, wx, wy + r * 0.05, z + side * r * 0.75, r * 0.3, r * 0.34, r * 0.28, { c = c.accent, finish = "cloth" }, 10)
	end
	MeshKit.bar(body, wx - r * 0.12, wy + r * 0.62, wx + r * 0.1, wy - r * 0.6, r * 0.16, z, r * 1.7, false, { c = c.dark, finish = "metal" })
end

return RideFigure
