--!strict
-- Krampus seen from the front, from the horns down to where the pit hides him: the giant of
-- the Naughty List win animation (client/WinNaughty). The same one as the Krampus ride's phase
-- effect (shared/KrampusSpirit), but facing you and with arms that reach for things. Pure:
-- give it a pose and a pen (shared/Paint) and it draws one frame.
-- His own size: the horns end about 25 units above his middle, his shoulders are 18 wide.

local Ink = require("./Ink")
local Paint = require("./Paint")

type Pen = Paint.Pen
type Tint = Paint.Tint

export type Pose = {
	x: number, -- his middle, a little under the beard
	y: number,
	k: number, -- studs to one of his units
	z: number, -- depth of his robe; the rest of him comes up to 1 stud nearer
	handZ: number, -- depth of his hands and sleeves, which may be in front of what he holds
	hands: { { x: number, y: number, a: number } }, -- left, right: the wrists, and which way the fingers point
	grip: number, -- 0 = claws spread, 1 = fists
	roar: number, -- 0..1
	eyes: number, -- how brightly they burn, 0..1 and over
	lean: number, -- his head tips this far, radians
	bow: number, -- head pushed forward and down at you, 0..1
	alpha: number,
}

local KrampusGiant = {}

-- For client/Brush. Dark on purpose: anything brighter blooms and turns him into Santa.
KrampusGiant.PAINTS = {
	rim = { 0.95, 0.27, 0.12 },
	cloth = { 0.36, 0.035, 0.065 },
	clothDark = { 0.15, 0.02, 0.055 },
	clothLight = { 0.6, 0.075, 0.085 },
	fur = { 0.62, 0.6, 0.575 },
	furDark = { 0.32, 0.29, 0.29 },
	skin = { 0.5, 0.385, 0.25 },
	skinDark = { 0.2, 0.135, 0.095 },
	hair = { 0.25, 0.29, 0.41 },
	hairDark = { 0.14, 0.165, 0.25 },
	hairLight = { 0.42, 0.47, 0.62 },
	horn = { 0.66, 0.35, 0.15 },
	hornDark = { 0.2, 0.1, 0.12 },
	iron = { 0.5, 0.45, 0.38 },
	coal = { 0.04, 0.025, 0.045 },
} :: { [Tint]: { number } }

-- Everything is drawn once for each side of him, so only the right half is written down.
local BODY = {
	0, 16.6, 1.5, 15.9, 2.9, 13.9, 3.9, 11.6, 5.9, 10.2, 8.0, 8.7, 9.1, 6.4, 8.4, 3.0, 7.3, -1, 7.6, -6, 8.6, -11, 9.6, -18, 10.6, -34,
}
local FOLDS: { { pts: { number }, tint: Tint, detail: boolean } } = {
	{ pts = { 0.9, 15.6, 0, 1.2, 13.8, 0.7, 1.0, 11.8, 0.6, 0.9, 10.4, 0 }, tint = "cloth", detail = false },
	{ pts = { 2.3, 14.0, 0, 3.0, 11.9, 0.7, 4.8, 9.9, 0.9, 5.3, 7.6, 0 }, tint = "cloth", detail = false },
	{ pts = { 6.4, 9.0, 0, 7.0, 7.2, 1.0, 6.5, 4.4, 1.1, 5.6, 0.6, 0 }, tint = "cloth", detail = false },
	{ pts = { 3.6, 5.6, 0, 4.4, 2.2, 1.0, 4.5, -2.2, 1.1, 5.6, -13, 0 }, tint = "cloth", detail = false },
	{ pts = { 1.6, -1.5, 0, 2.1, -5, 0.9, 2.8, -9, 1.0, 3.8, -22, 0 }, tint = "cloth", detail = false },
	{ pts = { 6.0, -4, 0, 6.5, -8, 0.8, 7.6, -13, 0.9, 9.0, -26, 0 }, tint = "cloth", detail = true },
	{ pts = { 1.4, 15.5, 0, 2.5, 13.5, 0.28, 3.5, 11.6, 0.28, 5.4, 10.2, 0 }, tint = "clothLight", detail = false },
	{ pts = { 6.3, 9.5, 0, 7.8, 8.2, 0.34, 8.4, 6.2, 0.3, 7.9, 3.6, 0 }, tint = "clothLight", detail = false },
	{ pts = { 4.6, 4.2, 0, 5.1, 1.4, 0.3, 5.1, -1.8, 0 }, tint = "clothLight", detail = true },
	{ pts = { 2.4, -3.4, 0, 2.9, -6.4, 0.3, 3.5, -10, 0 }, tint = "clothLight", detail = true },
}
local EDGE = { 0.1, 16.75, 1.6, 16.05, 3.05, 14.0, 4.05, 11.75, 6.0, 10.4, 8.15, 8.85, 9.25, 6.4 }

-- The head, about the middle of the face, hung low in front of the hood.
local HEAD_Y, HEAD = 6.3, 1.85
local SHADOW = { 0, 1.95, 0.95, 1.6, 1.5, 0.6, 1.5, -0.8, 1.15, -2.0, 0, -2.3 }
local FACE = { 0, 1.3, 0.7, 1.12, 1.1, 0.55, 1.05, -0.1, 0.8, -0.7, 0.55, -1.35, 0, -1.6 }
local HOOD = { 0, 1.95, 0.75, 1.75, 1.35, 1.15, 1.68, 0.3, 1.75, -0.65, 1.62, -1.6, 1.3, -2.5 }
local HORN = { 0.62, 1.5, 0.5, 1.75, 2.2, 0.47, 2.75, 3.35, 0.42, 3.25, 4.75, 0.35, 3.05, 6.2, 0.26, 2.6, 7.5, 0.16, 2.7, 8.8, 0 }
-- Locks of the beard: where each starts, how far out and down it goes, how wide, its shade.
local LOCKS: { { x: number, y: number, dx: number, dy: number, w: number, tint: Tint, detail: boolean } } = {
	{ x = 0.85, y = -0.5, dx = 0.45, dy = -3.6, w = 0.42, tint = "hairDark", detail = false },
	{ x = 0.45, y = -0.9, dx = 0.35, dy = -5.0, w = 0.5, tint = "hairDark", detail = false },
	{ x = 0.68, y = -0.7, dx = 0.1, dy = -4.2, w = 0.4, tint = "hair", detail = false },
	{ x = 0.22, y = -1.2, dx = 0.12, dy = -5.2, w = 0.42, tint = "hair", detail = false },
	{ x = 0.5, y = -1.1, dx = -0.05, dy = -3.5, w = 0.15, tint = "hairLight", detail = false },
	{ x = 0.18, y = -1.7, dx = 0.18, dy = -3.6, w = 0.13, tint = "hairLight", detail = true },
	{ x = 0.95, y = -0.7, dx = 0.25, dy = -2.4, w = 0.12, tint = "hairLight", detail = true },
}
local UPPER, FORE = 7.4, 7.6 -- the two halves of an arm

-- The right half and its mirror image, as one outline to cut up (clockwise from the top).
local function whole(half: { number }): { number }
	local pts = table.clone(half)
	for i = #half // 2, 1, -1 do
		if half[i * 2 - 1] > 0.001 then
			table.insert(pts, -half[i * 2 - 1])
			table.insert(pts, half[i * 2])
		end
	end
	return pts
end

local BODY_ALL, SHADOW_ALL, FACE_ALL = whole(BODY), whole(SHADOW), whole(FACE)
local BODY_CUTS, SHADOW_CUTS, FACE_CUTS = Paint.triangles(BODY_ALL), Paint.triangles(SHADOW_ALL), Paint.triangles(FACE_ALL)

-- Where his eyes are, for the light they throw.
function KrampusGiant.face(p: Pose): (number, number)
	return p.x, p.y + (HEAD_Y + 0.4 - 1.6 * p.bow) * p.k
end

function KrampusGiant.draw(pen: Pen, p: Pose, t: number, detail: boolean)
	local k, z, alpha = p.k, p.z, p.alpha
	if alpha <= 0.01 then
		return
	end
	local line = pen.line
	local breath = 0.16 * math.sin(t * 2.3)

	-- Cloth sways more the lower it is; his shoulders heave.
	local function at(x: number, y: number): (number, number)
		local low = math.clamp((4 - y) / 14, 0, 1)
		local high = math.clamp((y - 2) / 6, 0, 1)
		return p.x + (x + 0.5 * low * math.sin(t * 2.1 + y * 0.3)) * k, p.y + (y + breath * high + 0.5 * p.roar * high) * k
	end
	local size = HEAD * (1 + 0.14 * p.bow)
	local tc, ts = math.cos(p.lean) * size, math.sin(p.lean) * size
	local headY = HEAD_Y - 1.6 * p.bow + 0.8 * breath
	local shudder = 0.07 * p.roar * math.sin(t * 67)
	local function head(x: number, y: number): (number, number)
		return p.x + (x * tc - y * ts + shudder) * k, p.y + (headY + x * ts + y * tc) * k
	end
	local function ribbon(pts: { number }, move: Paint.Move, depth: number, tint: Tint, a: number?)
		Paint.ribbon(pen, pts, move, depth, alpha * (a or 1), tint)
	end
	-- The same band on the left or the right.
	local function sided(pts: { number }, side: number): { number }
		local out = table.create(#pts, 0)
		for i = 1, #pts, 3 do
			out[i], out[i + 1], out[i + 2] = pts[i] * side, pts[i + 1], pts[i + 2]
		end
		return out
	end

	-- Light from the pit behind him, so he stands out.
	for i, glow in { { 20, 0.1 }, { 27, 0.075 }, { 35, 0.055 }, { 45, 0.035 } } do
		if i % 2 == 1 or detail then
			pen.dot(p.x, p.y + 8 * k, z - 0.1 - 0.05 * i, glow[1] * k * (1 + 0.03 * math.sin(t * 4 - i)), glow[2] * alpha, "eye")
		end
	end

	-- Robe
	Paint.fill(pen, BODY_ALL, BODY_CUTS, at, z, alpha, "clothDark")
	for side = -1, 1, 2 do
		for _, f in FOLDS do
			if detail or not f.detail then
				ribbon(sided(f.pts, side), at, if f.tint == "cloth" then z + 0.05 else z + 0.1, f.tint)
			end
		end
		for i = 3, #EDGE, 2 do
			local ax, ay = at(EDGE[i - 2] * side, EDGE[i - 1])
			local bx, by = at(EDGE[i] * side, EDGE[i + 1])
			line(ax, ay, bx, by, z + 0.12, 0.2 * k, alpha * 0.9, "rim")
		end
	end
	-- Chains across his chest
	for side = -1, 1, 2 do
		local ax, ay = at(7.2 * side, 5.6)
		local bx, by = at(1.6 * side, -1.2)
		Paint.chain(pen, ax, ay, bx, by, (1.6 + 0.3 * math.sin(t * 2 + side)) * k, 1.25 * k, z + 0.2, alpha, detail)
	end

	-- Horns
	for side = -1, 1, 2 do
		ribbon(sided(HORN, side), head, z + 0.3, "hornDark")
		local light: { number } = {}
		for i = 1, #HORN // 3 - 1 do
			local h = HORN[i * 3]
			table.insert(light, side * (HORN[i * 3 - 2] - 0.4 * h))
			table.insert(light, HORN[i * 3 - 1] + 0.06)
			table.insert(light, if i == 1 or i == #HORN // 3 - 1 then 0 else 0.4 * h)
		end
		ribbon(light, head, z + 0.35, "horn")
		if detail then
			for i = 2, #HORN // 3 - 2 do -- rings
				local x, y, h = side * HORN[i * 3 - 2], HORN[i * 3 - 1], HORN[i * 3]
				local tx, ty = side * (HORN[i * 3 + 1] - HORN[i * 3 - 5]), HORN[i * 3 + 2] - HORN[i * 3 - 4]
				local long = math.max(math.sqrt(tx * tx + ty * ty), 1e-3)
				local ax, ay = head(x - ty / long * h, y + tx / long * h)
				local bx, by = head(x + ty / long * h, y - tx / long * h)
				line(ax, ay, bx, by, z + 0.4, 0.14 * k, alpha, "hornDark")
			end
		end
	end

	-- The hood's fur: tufts end to end, each a little askew, over their own shadow.
	Paint.fill(pen, SHADOW_ALL, SHADOW_CUTS, head, z + 0.42, alpha, "coal")
	for side = -1, 1, 2 do
		for i = 3, #HOOD, 2 do
			local x0, y0, x1, y1 = HOOD[i - 2] * side, HOOD[i - 1], HOOD[i] * side, HOOD[i + 1]
			local ex, ey = (x1 - x0) * 0.16, (y1 - y0) * 0.16
			local skew = (if i % 4 == 1 then 0.13 else -0.13) * side
			local ax, ay = head(x0 - ex - (y1 - y0) * skew, y0 - ey + (x1 - x0) * skew)
			local bx, by = head(x1 + ex, y1 + ey)
			line(ax, ay, bx, by, z + 0.5, 0.95 * k, alpha, "fur")
			local cx, cy = head((x0 - ex) * 0.86, (y0 - ey) * 0.9)
			local dx, dy = head((x1 + ex) * 0.86, (y1 + ey) * 0.9)
			line(cx, cy, dx, dy, z + 0.46, 0.8 * k, alpha, "furDark")
			-- A point hanging off it
			local fx, fy = head(x0 + (x1 - x0) * 0.2 + 0.12 * side, y0 + (y1 - y0) * 0.2)
			local gx, gy = head(x0 + (x1 - x0) * 0.8 + 0.12 * side, y0 + (y1 - y0) * 0.8)
			local hx, hy = head(x1 + 0.52 * side, y1 + (if i < 6 then 0.35 else -0.25))
			pen.tri(fx, fy, gx, gy, hx, hy, z + 0.48, alpha, "fur")
		end
	end

	-- Face
	Paint.fill(pen, FACE_ALL, FACE_CUTS, head, z + 0.52, alpha, "skin")
	local flare = p.eyes * (1 + 0.12 * math.sin(t * 13) + 0.3 * p.roar)
	ribbon({ -1.08, 0.75, 0.08, 0, 0.62, 0.62, 1.08, 0.75, 0.08 }, head, z + 0.55, "skinDark")
	for side = -1, 1, 2 do
		local function mark(pts: { number }, depth: number, tint: Tint)
			ribbon(sided(pts, side), head, z + depth, tint)
		end
		mark({ 0.1, 0.12, 0, 0.55, 0.3, 0.26, 1.02, 0.52, 0 }, 0.58, "coal") -- the socket
		mark({ 0.95, -0.1, 0, 0.68, -0.5, 0.17, 0.58, -1.1, 0 }, 0.58, "skinDark") -- a hollow cheek
		mark({ 1.15, 1.12, 0, 0.62, 0.74, 0.19, 0.06, 0.32, 0.12 }, 0.62, "skin") -- a scowl like an axe
		if detail then
			mark({ 0.95, 1.12, 0, 0.6, 0.86, 0.05, 0.12, 0.5, 0 }, 0.65, "skinDark")
			mark({ 0.06, 0.05, 0, 0.27, -0.4, 0.1, 0.12, -0.55, 0 }, 0.66, "skinDark") -- the wings of his nose
		end
		-- The eyes burn.
		if flare > 0.01 then
			local ax, ay = head(side * 0.24, 0.2)
			local bx, by = head(side * 0.84, 0.5)
			line(ax, ay, bx, by, z + 0.68, 0.42 * k * math.min(flare, 1.4), alpha * math.min(1, flare), "ember")
			line(ax + (bx - ax) * 0.25, ay + (by - ay) * 0.25, ax + (bx - ax) * 0.75, ay + (by - ay) * 0.75, z + 0.72, 0.2 * k * math.min(flare, 1.4), alpha * math.min(1, flare), "hot")
			local gx, gy = (ax + bx) / 2, (ay + by) / 2
			pen.dot(gx, gy, z + 0.74, 2.3 * k * flare, 0.16 * alpha, "ember")
			pen.dot(gx, gy, z + 0.76, 4.4 * k * flare, 0.05 * alpha, "eye")
			-- Light streaks off them when they flare.
			if flare > 1 then
				local far = (flare - 1) * 9 * k
				Ink.sliver(line, gx - side * 0.4 * k, gy - 0.1 * k, gx + side * far, gy + 0.35 * far, z + 0.78, 0.3 * k, 0.75 * alpha, "ember", 4)
			end
		end
	end
	ribbon({ 0, 0.55, 0.12, 0, 0.0, 0.18, 0, -0.42, 0.3, 0, -0.66, 0 }, head, z + 0.64, "skin") -- a hooked nose

	-- Beard: down, swaying, the tips whipping when he roars
	for i, l in LOCKS do
		if l.detail and not detail then
			continue
		end
		for side = -1, 1, 2 do
			local pts: { number } = {}
			for j = 0, 3 do
				local u = j / 3
				local sway = 0.14 * u * u * math.sin(t * 2.6 - u * 2 + i + side) + 0.3 * p.roar * u * u * math.sin(t * 17 + i * 2 + side)
				local spread = 1 + 0.5 * p.roar * u
				table.insert(pts, (l.x + l.dx * u) * side * spread + sway)
				table.insert(pts, l.y - 0.3 * p.roar * (1 - u) + l.dy * u)
				table.insert(pts, if j == 3 then 0 else l.w * 1.35 * (1.1 - 0.55 * u * u) * (if j == 0 then 0.7 else 1))
			end
			ribbon(pts, head, z + (if l.tint == "hairDark" then 0.7 elseif l.tint == "hair" then 0.75 else 0.8), l.tint)
		end
	end
	-- He roars.
	local gape = 0.28 + 1.05 * p.roar + 0.03 * math.sin(t * 5)
	local wide = 0.42 + 0.16 * p.roar
	ribbon({ 0, -0.72, 0.7 * wide, 0, -0.95, wide, 0, -0.85 - gape * 0.7, wide * 0.85, 0, -1.05 - gape, 0 }, head, z + 0.84, "coal")
	if p.roar > 0.05 then
		ribbon({ 0, -1.0, 0, 0, -0.9 - 0.65 * gape, 0.62 * wide, 0, -0.98 - gape, 0 }, head, z + 0.87, "ember", p.roar)
		ribbon({ 0, -1.1, 0, 0, -0.95 - 0.65 * gape, 0.32 * wide, 0, -0.92 - gape, 0 }, head, z + 0.9, "hot", p.roar)
	end
	for side = -1, 1, 2 do
		ribbon({ side * 0.3, -0.72, 0.15, side * 0.25, -1.2, 0 }, head, z + 0.93, "fur")
		ribbon({ side * 0.29, -0.86 - gape * 0.85, 0.14, side * 0.32, -0.45 - gape * 0.85, 0 }, head, z + 0.93, "fur")
		if detail then
			ribbon({ side * 0.1, -0.72, 0.09, side * 0.09, -0.95, 0 }, head, z + 0.93, "fur")
		end
		-- The moustache parts over it.
		ribbon({ 0, -0.52, 0.11, side * 0.42, -0.62 - 0.05 * p.roar, 0.27, side * 0.78, -1.3, 0.24, side * (0.95 + 0.25 * p.roar), -2.2, 0 }, head, z + 0.96, if side > 0 then "hairLight" else "hair")
	end

	-- Arms: from the shoulders, elbows out, to wherever the hands are.
	for i, hand in p.hands do
		local side = if i == 1 then -1 else 1
		local hz = p.handZ
		local sx, sy = at(7.4 * side, 7.2)
		local dx, dy = hand.x - sx, hand.y - sy
		local far = math.max(math.sqrt(dx * dx + dy * dy), 1e-3)
		local upper, fore = UPPER * k, FORE * k
		local stretch = math.max(1, far / (upper + fore) * 1.01) -- never comes off its shoulder
		upper *= stretch
		fore *= stretch
		local along = math.clamp((upper * upper - fore * fore + far * far) / (2 * far), -upper, upper)
		local out = math.sqrt(math.max(0, upper * upper - along * along))
		local ux, uy = dx / far, dy / far
		local ex, ey = sx + ux * along + side * uy * out * -1, sy + uy * along + side * ux * out
		if (ex - sx) * side < (dx * 0.5) * side then -- elbows point away from him
			ex, ey = sx + ux * along + side * uy * out, sy + uy * along - side * ux * out
		end
		local function free(x: number, y: number): (number, number)
			return x, y
		end
		local fx, fy = hand.x - ex, hand.y - ey
		local long = math.max(math.sqrt(fx * fx + fy * fy), 1e-3)
		fx, fy = fx / long, fy / long
		local cx, cy = hand.x - fx * 1.3 * k, hand.y - fy * 1.3 * k -- the cuff
		ribbon({ sx - 0.8 * side * k, sy + 0.4 * k, 0.9 * k, sx + (ex - sx) * 0.3, sy + (ey - sy) * 0.3, 1.8 * k, ex, ey, 1.75 * k, cx, cy, 2.2 * k }, free, hz - 0.3, "clothDark")
		ribbon({ sx, sy + 0.5 * k, 0.5 * k, ex, ey + 0.4 * k, 1.0 * k, cx - fy * 0.5 * k * -side, cy + fx * 0.5 * k * -side, 1.2 * k }, free, hz - 0.25, "cloth")
		ribbon({ sx, sy + 1.3 * k, 0, ex, ey + 1.0 * k, 0.3 * k, cx - fy * 1.4 * k * -side, cy + fx * 1.4 * k * -side, 0.2 * k }, free, hz - 0.2, "clothLight")

		-- The hand: palm, a thumb and four long fingers that end in claws
		local c, s = math.cos(hand.a), math.sin(hand.a)
		local function onHand(x: number, y: number): (number, number) -- x along the fingers, y towards the thumb
			local v = -y * side
			return hand.x + (x * c - v * s) * k, hand.y + (x * s + v * c) * k
		end
		local wx, wy = cx - fx * 0.2 * k, cy - fy * 0.2 * k
		line(wx, wy, hand.x, hand.y, hz - 0.15, 1.5 * k, alpha, "skin")
		ribbon({ -0.5, 0, 0.75 * k, 0.7, 0, 1.25 * k, 1.9, 0, 1.15 * k, 2.2, 0, 0.7 * k }, onHand, hz, "skin")
		local curl = p.grip
		for f = 1, 5 do
			local thumb = f == 5
			local y0 = if thumb then 0.95 else 1.35 - 0.75 * (f - 1) - 0.25
			local x0 = if thumb then 0.4 else 1.8 - 0.12 * math.abs(f - 2.5)
			local spread = if thumb then 0.95 else (2.5 - f) * -0.16 * (1 - curl)
			local reach = if thumb then 1.1 else 1.55 - 0.12 * math.abs(f - 2.3)
			local a1 = if thumb then spread - 0.6 * curl else -spread
			local x1, y1 = x0 + reach * math.cos(a1) * (1 - 0.55 * curl), y0 + reach * math.sin(a1)
			local a2 = a1 * 0.6
			local x2, y2 = x1 + reach * 0.9 * math.cos(a2) * (1 - 1.75 * curl), y1 + reach * 0.9 * math.sin(a2)
			local ax, ay = onHand(x0, y0)
			local bx, by = onHand(x1, y1)
			local tx, ty = onHand(x2, y2)
			line(ax, ay, tx, ty, hz + 0.02 + 0.01 * f, 0.95 * k, alpha, "skinDark") -- a shadow between them
			line(ax, ay, bx, by, hz + 0.1, 0.66 * k, alpha, "skin")
			line(bx, by, tx, ty, hz + 0.12, 0.56 * k, alpha, "skin")
			local nx, ny = (tx - bx) * 0.75, (ty - by) * 0.75
			local px, py = -(ty - by), tx - bx
			local pm = math.max(math.sqrt(px * px + py * py), 1e-3)
			px, py = px / pm * 0.26 * k, py / pm * 0.26 * k
			pen.tri(tx + px, ty + py, tx - px, ty - py, tx + nx, ty + ny, hz + 0.18, alpha, "fur")
			if detail and not thumb then
				line(bx - (bx - ax) * 0.12, by - (by - ay) * 0.12, bx + (tx - bx) * 0.1, by + (ty - by) * 0.1, hz + 0.16, 0.5 * k, alpha * 0.8, "skinDark")
			end
		end
		-- The fur of his cuff
		local px, py = -fy, fx
		for j = 0, 3 do
			local u = (j - 1.5) * 1.12
			local bend = 0.3 * (1 - (j - 1.5) ^ 2 / 2.25)
			local gx, gy = cx + (px * u + fx * bend) * k, cy + (py * u + fy * bend) * k
			local skew = if j % 2 == 0 then 0.18 else -0.14
			line(gx - (px + fx * skew) * 0.75 * k, gy - (py + fy * skew) * 0.75 * k, gx + (px + fx * skew) * 0.75 * k, gy + (py + fy * skew) * 0.75 * k, hz + 0.22, 1.15 * k, alpha, "fur")
			line(gx + fx * 0.5 * k - px * 0.6 * k, gy + fy * 0.5 * k - py * 0.6 * k, gx + fx * 0.5 * k + px * 0.6 * k, gy + fy * 0.5 * k + py * 0.6 * k, hz + 0.2, 1.0 * k, alpha, "furDark")
		end
	end
end

return KrampusGiant
