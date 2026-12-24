--!strict
-- The smooth version of every ride, made from the same drawings as the blocky one.
--
-- shared/Vehicles draws a ride as lists of shapes. This reads the outlines those were cut
-- from and makes rounded, lit bodies out of them: cars narrow towards the roof and the nose
-- and have real windows with someone inside, tubes are round, wheels have tyres, rims and
-- brakes, and riders are people. client/RideModels turns the result into MeshParts; where
-- those can't be made, client/BikeView builds the blocky ride instead.
-- Pure maths, so it can be tested and previewed headless.

local MeshKit = require("./MeshKit")
local RideFigure = require("./RideFigure")
local Vehicles = require("./Vehicles")

type Mesh = MeshKit.Mesh
type Rgb = MeshKit.Rgb
type Shape = Vehicles.Shape
type Look = MeshKit.LookOf

export type Palette = { [Vehicles.ColorKey]: Rgb }

-- One piece of the finished ride, small enough for a single MeshPart. Points are measured
-- from (x, y, z), its middle.
export type Piece = {
	name: string,
	x: number,
	y: number,
	z: number,
	size: { number },
	mesh: Mesh,
	glass: boolean, -- see-through
	lit: boolean?, -- lights that stay on while a mythic's body fades into its spirit
	neck: { number }?, -- a head, and what it wobbles about
	room: Vehicles.Room?,
	wheel: number?, -- turns with this wheel; several pieces may share one mesh
	turned: boolean?, -- the far side of a car: the same wheel, turned round to face away
}

local RideMesh = {}

local TAU = 2 * math.pi
local SLICES = 8 -- pieces a body is cut into along its length: they fade and fly apart by themselves
local BODY_ROUND = 0.12 -- rounding of a car's edges, studs
local BIKE_ROUND = 0.2
local GLOW_LINE = 0.135 -- accent lines up to this thick are lights, thicker ones are metal
local ARM_OUT = 0.33
local PLATE_LIFT = 0.012

local FINISH: { [Vehicles.ColorKey]: MeshKit.Finish } = {
	body = "paint",
	shade = "paint",
	shine = "paint",
	top = "paint",
	front = "paint",
	accent = "metal",
	shadeAccent = "metal",
	dark = "matte",
	light = "lamp",
	tail = "lamp",
	glow = "lamp",
	glass = "gloss",
	screen = "gloss",
	visor = "gloss",
	rider = "cloth",
	suit = "cloth",
}

local function mix(a: Rgb, b: Rgb, t: number): Rgb
	return { a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, a[3] + (b[3] - a[3]) * t }
end

local BLACK: Rgb = { 0, 0, 0 }
local TYRE: Rgb = { 0.1, 0.1, 0.12 }
local STEEL: Rgb = { 0.5, 0.52, 0.56 }
local INSIDE: Rgb = { 0.1, 0.11, 0.14 }

-- The ride's paints ----------------------------------------------------------------------

local function rgb(c: { number }): Rgb
	return { c[1] / 255, c[2] / 255, c[3] / 255 }
end

local WHITE: Rgb = { 1, 1, 1 }
local LIGHT = rgb({ 225, 235, 235 })
local LIGHT_DIM = 0.95 -- headlights on bright rides
local FIXED: Palette = {
	dark = rgb({ 18, 18, 22 }),
	glass = rgb({ 40, 90, 110 }),
	rider = rgb({ 150, 160, 165 }), -- dim: the rider shouldn't outshine the track
	suit = rgb({ 95, 104, 112 }),
	visor = rgb({ 25, 50, 62 }),
	screen = rgb({ 30, 58, 72 }),
	tail = rgb({ 235, 45, 45 }),
}

-- White and very bright rides are turned down so they don't outglow everything else. The
-- tones all follow, so panels keep their contrast. Headlights stay the brightest part, but
-- just under where the bloom starts. The second result is how far the body was turned down.
function RideMesh.palette(spec: Vehicles.Vehicle): (Palette, number)
	local bodyGlow = Vehicles.glowScale(spec.body)
	local accentGlow = if bodyGlow < 1 then Vehicles.glowScale(spec.accent) else 1 -- trim on a dim ride is fine
	local paint, trim = rgb(spec.body), rgb(spec.accent)
	local function body(toward: Rgb, amount: number): Rgb
		return mix(BLACK, mix(paint, toward, amount), bodyGlow)
	end
	local function accent(toward: Rgb, amount: number): Rgb
		return mix(BLACK, mix(trim, toward, amount), accentGlow)
	end
	local colors = table.clone(FIXED)
	colors.body = body(WHITE, 0)
	colors.accent = accent(WHITE, 0)
	colors.light = if bodyGlow < 1 then mix(BLACK, LIGHT, LIGHT_DIM) else LIGHT
	colors.shade = body(BLACK, 0.45)
	colors.shine = body(WHITE, 0.35)
	colors.top = body(WHITE, 0.14)
	colors.front = body(BLACK, 0.2)
	colors.shadeAccent = accent(BLACK, 0.3)
	colors.glow = accent(BLACK, 0.35)
	return colors, bodyGlow
end

-- How a car's body narrows ---------------------------------------------------------------

local smooth = MeshKit.smooth

local function bendOf(form: Vehicles.Form): MeshKit.Bend
	if form.round then
		-- An egg.
		local middle, half = (form.nose + form.tail) / 2, (form.nose - form.tail) / 2 + 0.05
		return function(x, y, z)
			local u, v = (x - middle) / half, (y - 1.1) / 1.6
			return x, y, z * math.max(0.1, 1 - u * u) ^ 0.32 * math.max(0.12, 1 - v * v) ^ 0.4
		end
	end
	local boxy = form.belt == math.huge
	local plan = if boxy then 0.05 else 1
	local function share(x: number, y: number): number
		-- Sides: fullest at the shoulder, tucked in at the sills.
		local s = 1 - (if boxy then 0.03 else 0.08) * smooth(0.3, -0.55, y)
		-- Cabin.
		if not boxy and y > form.belt - 0.06 then
			local t = smooth(form.belt - 0.06, form.belt + 0.42, y)
			t *= smooth(form.cabinBack - 0.3, form.cabinBack + 0.5, x) * smooth(form.cabinFront + 0.3, form.cabinFront - 0.5, x)
			s *= 1 + (form.cabinWidth - 1) * t * 1.15
		end
		-- Nose and tail, past the wheels.
		local front, back = form.frontWheel + 0.35, form.backWheel - 0.35
		if x > front then
			local u = math.min(1, (x - front) / math.max(0.3, form.nose - front))
			s *= 1 - 0.24 * plan * u * u
		elseif x < back then
			local u = math.min(1, (back - x) / math.max(0.3, back - form.tail))
			s *= 1 - 0.14 * plan * u * u
		end
		return s
	end
	return function(x, y, z)
		return x, y, z * share(x, y)
	end
end

-- Wheels --------------------------------------------------------------------------------

type WheelLook = { rim: Rgb, hub: Rgb, solid: boolean, wire: boolean }

-- One wheel round its own axle, `w` wide. A car's is only finished on the outside (+z): the
-- other one is the same, turned round.
local function wheel(mesh: Mesh, r: number, w: number, look: WheelLook)
	local half = w / 2
	local faces = if look.solid then { 1 } else { 1, -1 }
	local inner = if look.solid then 0.76 else 0.84
	local tyre: Look = {
		c = TYRE,
		finish = "matte",
		even = true,
		tint = function(x, y, _)
			-- Tread blocks: every other one a shade lighter.
			local n = math.floor((math.atan2(y, x) / TAU + 1) * 48 + 0.5)
			return if x * x + y * y > (r * 0.985) ^ 2 and n % 2 == 0 then { 0.24, 0.24, 0.27 } else nil, nil
		end,
	}
	MeshKit.lathe(mesh, 0, 0, 0, MeshKit.hoop(r * inner, r, -half + 0.015, half - 0.015, math.min(0.1 * r, half * 0.7)), 48, tyre)
	local lip = r * inner
	local metal: Look = { c = look.hub, finish = "metal", even = true }
	local deep: Look = { c = mix(look.hub, BLACK, 0.45), finish = "metal", even = true }
	-- The soft white band every ride rolls on, and the rim's bright lip inside it.
	for _, side in faces do
		MeshKit.lathe(mesh, 0, 0, 0, MeshKit.face(r * (if look.solid then 0.79 else 0.8), r * 0.965, half - 0.06, half + 0.012, 0.022, side), 44, { c = look.rim, finish = "lamp" })
	end
	if look.solid then
		MeshKit.lathe(mesh, 0, 0, 0, MeshKit.face(lip - 0.06 * r, lip + 0.03, -half * 0.3, half * 0.9, 0.03, 1), 40, metal)
		MeshKit.lathe(mesh, 0, 0, 0, MeshKit.face(0.01, lip - 0.03 * r, -half * 0.9, half * 0.25, 0.02, 1), 24, { c = INSIDE, finish = "matte", even = true })
	else
		MeshKit.lathe(mesh, 0, 0, 0, MeshKit.hoop(lip - 0.055 * r, lip + 0.03, -half * 0.92, half * 0.92, 0.02), 40, metal)
	end
	if not look.wire then
		local reach = if look.solid then half * 0.5 else math.min(half * 0.8, 0.13)
		local size = if look.solid then 0.6 else 0.46
		for _, side in faces do
			MeshKit.lathe(mesh, 0, 0, 0, MeshKit.face(r * size * 0.62, r * size, reach - 0.03, reach, 0.01, side), 32, {
				c = STEEL,
				finish = "metal",
				even = true,
				tint = function(x, y, _)
					local n = math.floor((math.atan2(y, x) / TAU + 1) * 32 + 0.5)
					return if n % 2 == 0 then { 0.34, 0.36, 0.4 } else nil, nil -- brake disc vents
				end,
			})
		end
	end
	local function spoke(a: number, from: number, to: number, t0: number, t1: number, w0: number, w1: number, how: Look)
		MeshKit.loft(mesh, {
			{ s = from, low = -t0 / 2, high = t0 / 2, w = w0 },
			{ s = (from + to) / 2, low = -t0 * 0.3 - t1 * 0.12, high = t0 * 0.3 + t1 * 0.12, w = (w0 + w1) * 0.47 },
			{ s = to, low = -t1 / 2, high = t1 / 2, w = w1 },
		}, { x = 0, y = 0, a = a, z = 0 }, 0.022, how)
	end
	if look.wire then
		for i = 0, 17 do
			-- Laced wires, leaning alternately forwards and back.
			local a = i / 18 * TAU
			local lean = if i % 2 == 0 then 0.32 else -0.32
			local r0 = 0.12 * r
			local x0, y0 = math.cos(a + lean * 2) * r0, math.sin(a + lean * 2) * r0
			MeshKit.bar(mesh, x0, y0, math.cos(a) * lip * 0.97, math.sin(a) * lip * 0.97, 0.024, if i % 4 < 2 then 0.03 else -0.03, 0.024, true, metal)
		end
	else
		-- Five split spokes, dished towards the hub.
		for i = 0, 4 do
			local a = i / 5 * TAU + math.pi / 2
			for _, side in { 1, -1 } do
				spoke(a + side * 0.15, 0.12 * r, lip * 0.98, 0.16 * r, 0.1 * r, half * 0.62, half * 0.86, metal)
			end
			spoke(a, 0.1 * r, 0.42 * r, 0.24 * r, 0.1 * r, half * 0.66, half * 0.55, deep)
		end
	end
	-- Hub, cap and bolts.
	local cap = if look.solid then half * 0.8 else half + 0.03
	MeshKit.lathe(mesh, 0, 0, 0, MeshKit.hoop(0.004, 0.17 * r, -cap, cap, 0.03), 20, metal)
	MeshKit.lathe(mesh, 0, 0, 0, MeshKit.hoop(0.004, 0.085 * r, -cap - 0.025, cap + 0.025, 0.02), 14, deep)
	if not look.wire then
		for i = 0, 4 do
			local a = (i + 0.5) / 5 * TAU + math.pi / 2
			MeshKit.disc(mesh, math.cos(a) * 0.125 * r, math.sin(a) * 0.125 * r, 0.036 * r, 0, 2 * cap + 0.03, deep)
		end
	end
end

-- Putting it together -------------------------------------------------------------------

-- Moves a mesh to its own middle.
local function piece(name: string, mesh: Mesh): Piece?
	if #mesh.tri == 0 then
		return nil
	end
	local low, high = { math.huge, math.huge, math.huge }, { -math.huge, -math.huge, -math.huge }
	local pos = mesh.pos
	for i = 1, #pos do
		local axis = (i - 1) % 3 + 1
		low[axis] = math.min(low[axis], pos[i])
		high[axis] = math.max(high[axis], pos[i])
	end
	local mid = { (low[1] + high[1]) / 2, (low[2] + high[2]) / 2, (low[3] + high[3]) / 2 }
	for i = 1, #pos do
		pos[i] -= mid[(i - 1) % 3 + 1]
	end
	return {
		name = name,
		x = mid[1],
		y = mid[2],
		z = mid[3],
		size = { high[1] - low[1], high[2] - low[2], high[3] - low[3] },
		mesh = mesh,
		glass = false,
	}
end

-- Cuts a mesh into slices along the ride, whole triangles each. The cuts are at the same
-- places whatever the colours, so a recolor's slices match its ride's.
local function slices(mesh: Mesh): { Mesh }
	local low, high = math.huge, -math.huge
	for i = 1, #mesh.pos, 3 do
		low = math.min(low, mesh.pos[i])
		high = math.max(high, mesh.pos[i])
	end
	local span = math.max(0.01, high - low)
	local out: { Mesh } = {}
	local moved: { { [number]: number } } = {}
	for i = 1, SLICES do
		out[i], moved[i] = MeshKit.new(), {}
	end
	local pos, col = mesh.pos, mesh.col
	for i = 1, #mesh.tri, 3 do
		local x = 0
		for k = 0, 2 do
			x += pos[mesh.tri[i + k] * 3 - 2] / 3
		end
		local n = math.clamp(math.floor((x - low) / span * SLICES) + 1, 1, SLICES)
		local to, map = out[n], moved[n]
		for k = 0, 2 do
			local v = mesh.tri[i + k]
			local at = map[v]
			if not at then
				for j = v * 3 - 2, v * 3 do
					table.insert(to.pos, pos[j])
					table.insert(to.col, col[j])
				end
				at = #to.pos // 3
				map[v] = at
			end
			table.insert(to.tri, at)
		end
	end
	return out
end

-- Is the window line pair inside this body's outline all the way along?
local function holds(loft: { top: { number }, bottom: { number } }, cabin: Vehicles.Loft): boolean
	local x0, x1 = cabin.bottom[1], cabin.bottom[#cabin.bottom - 1]
	if loft.top[1] > x0 or loft.top[#loft.top - 1] < x1 then
		return false
	end
	for i = 0, 12 do
		local x = x0 + (x1 - x0) * i / 12
		if MeshKit.lineAt(loft.top, x) < MeshKit.lineAt(cabin.top, x) - 0.02 or MeshKit.lineAt(loft.bottom, x) > MeshKit.lineAt(cabin.bottom, x) + 0.02 then
			return false
		end
	end
	return true
end

-- Something lying on the bodywork: glass with a reflection in it, a headlight with its lamps
-- behind the lens, a grille with bars, or just a stripe.
local LAMP_SIZE = 0.16 -- from this size a light is worth a housing
local GRILLE_SIZE = 0.3
local function plate(mesh: Mesh, line: { number }, from: number, to: number, z: number, d: number, lift: number, key: Vehicles.ColorKey, colors: Palette, look: Look)
	local total = 0
	for i = 3, #line, 2 do
		total += math.sqrt((line[i] - line[i - 2]) ^ 2 + (line[i + 1] - line[i - 1]) ^ 2)
	end
	local len = (to - from) * total
	local small = math.min(len, d)
	-- A piece of the plate: shares of its length and its width.
	local function part(a: number, b: number, u: number, v: number, high: number, how: Look)
		MeshKit.ribbon(mesh, line, from + (to - from) * a, from + (to - from) * b, z + (u + v) / 2 * d, (v - u) * d, high, how)
	end
	if key == "screen" or key == "glass" then
		local bright = mix(look.c, WHITE, 0.32)
		local y0: number, y1: number = math.huge, -math.huge
		for i = 2, #line, 2 do
			y0 = math.min(y0, line[i])
			y1 = math.max(y1, line[i])
		end
		MeshKit.ribbon(mesh, line, from, to, z, d, lift, {
			c = mix(look.c, BLACK, 0.25),
			finish = "gloss",
			bend = look.bend,
			soft = true,
			tint = function(_, y, pz)
				-- The sky in the top of the glass and a slanting glint.
				local up = (y - y0) / math.max(0.01, y1 - y0)
				local u = (pz - z) / d + up * 0.35
				if (u > -0.12 and u < 0.1) or (u > 0.2 and u < 0.27) then
					return bright, nil
				end
				return mix(mix(look.c, BLACK, 0.35), bright, 0.45 * up * up), nil
			end,
		}, 14)
	elseif key == "accent" and z ~= 0 and lift > 0.05 and small > LAMP_SIZE * 0.6 and d < 0.8 then
		-- Glowing eyes: a dark socket round the light.
		MeshKit.ribbon(mesh, line, from, to, z, d, lift, { c = mix(colors.dark, WHITE, 0.05), finish = "gloss", bend = look.bend })
		part(0.14, 0.84, -0.42, 0.42, lift + 0.02, { c = look.c, finish = "lamp", bend = look.bend })
	elseif key == "light" and small > LAMP_SIZE and look.finish == "lamp" then
		-- Housing, a running light along the top edge and two lamps.
		MeshKit.ribbon(mesh, line, from, to, z, d, lift, { c = mix(colors.dark, WHITE, 0.08), finish = "gloss", bend = look.bend })
		part(0.06, 0.24, -0.46, 0.46, lift + 0.012, look)
		part(0.34, 0.9, -0.42, -0.04, lift + 0.03, look)
		part(0.34, 0.9, 0.04, 0.42, lift + 0.03, look)
	elseif key == "dark" and small > GRILLE_SIZE * 0.5 and d > GRILLE_SIZE and lift > 0.04 then
		MeshKit.ribbon(mesh, line, from, to, z, d, lift, look)
		local bars = math.clamp(math.floor(len / 0.075), 2, 7)
		local steel: Look = { c = { 0.2, 0.2, 0.23 }, finish = "metal", bend = look.bend }
		for i = 1, bars do
			local at = i / (bars + 1)
			part(at - 0.09 / bars, at + 0.09 / bars, -0.47, 0.47, lift + 0.012, steel)
		end
	else
		MeshKit.ribbon(mesh, line, from, to, z, d, lift, look)
	end
end

-- Lines `by` studs further apart.
local function wider(line: { number }, by: number): { number }
	local out = table.clone(line)
	for i = 2, #out, 2 do
		out[i] += by
	end
	return out
end

-- Makes the ride. `colors` are its paints and `rim` the band on its wheels. `rest` is called
-- between parts of the work, so the caller can spread it over several frames.
function RideMesh.build(spec: Vehicles.Vehicle, colors: Palette, rim: Rgb, rest: (() -> ())?): { Piece }
	local body, glass = MeshKit.new(), MeshKit.new()
	local lights = if spec.spirit then MeshKit.new() else body
	local heads: { { mesh: Mesh, neck: { number }, room: Vehicles.Room? } } = {}
	local wide = spec.wide or 1
	local function pause()
		if rest then
			rest()
		end
	end
	local function headFor(neck: { number }, room: Vehicles.Room?): Mesh
		for _, h in heads do
			if h.neck[1] == neck[1] and h.neck[2] == neck[2] then
				return h.mesh
			end
		end
		local mesh = MeshKit.new()
		table.insert(heads, { mesh = mesh, neck = neck, room = room })
		return mesh
	end
	local dress: RideFigure.Colors = {
		accent = colors.accent,
		rider = colors.rider,
		suit = colors.suit,
		visor = colors.visor,
		light = mix(colors.light, BLACK, 0.12),
		dark = colors.dark,
	}

	-- What the ride is made of: whole outlines once each, instead of the pieces they were cut
	-- into, and its window.
	local cabin: Vehicles.Loft? = nil
	local cabinDepth = 0
	for _, sh in spec.shapes do
		local loft = sh.loft
		if sh.role == "window" and loft then
			cabin = loft
			local form = sh.form
			cabinDepth = Vehicles.across(sh, wide) / (sh.narrow or 1)
			if form and form.belt == math.huge then
				cabinDepth = Vehicles.across(sh, wide)
			end
		end
	end
	local window = cabin
	local opened = false -- some body has a hole for the window
	local bends: { [Vehicles.Form]: MeshKit.Bend } = {}
	local seen: { [any]: { [string]: boolean } } = {}
	local function first(key: any, z: number, layer: number): boolean
		local marks = seen[key]
		if not marks then
			marks = {}
			seen[key] = marks
		end
		local mark = string.format("%.3f %.3f", z, layer)
		if marks[mark] then
			return false
		end
		marks[mark] = true
		return true
	end
	local drivers: { Shape } = {}
	local form: Vehicles.Form? = nil

	for i, sh in spec.shapes do
		pause()
		form = form or sh.form
		if sh.role == "driver" then
			table.insert(drivers, sh)
			continue
		elseif sh.role == "figure" then
			local pose = sh.pose
			if pose and first(pose, 0, 0) then
				local shX, shY = pose.hip[1] + 0.5, pose.hip[2] + 0.72
				local neck = { shX + 0.05, shY + 0.1 }
				RideFigure.rider(body, headFor(neck, nil), pose.hip, pose.hand, pose.foot, pose.leg, ARM_OUT, dress)
			end
			continue
		elseif sh.role == "window" or sh.role == "glass" then
			continue
		end
		if sh.c == "top" or sh.c == "front" then
			continue -- painted-on light and shade: this version has its own
		end
		if sh.c == "shine" and sh.kind == "bar" and (sh.t or 0) < 0.08 and not sh.plate then
			continue
		end

		local plain = table.clone(sh)
		plain.narrow = nil
		local depth, z = Vehicles.across(plain, wide)
		local bend: MeshKit.Bend? = nil
		if sh.form and not sh.studs then
			bend = bends[sh.form] or bendOf(sh.form)
			bends[sh.form] = bend :: MeshKit.Bend
		end
		local c = colors[sh.c]
		local finish = FINISH[sh.c]
		local thin = math.min(sh.t or sh.h or 1, sh.kind == "box" and (sh.w or 1) or 1)
		if sh.c == "accent" and (sh.layer or 1) >= 3 and sh.kind == "bar" and thin <= GLOW_LINE then
			finish = "lamp"
		end
		local look: Look = { c = c, finish = finish, bend = bend }
		local mesh = if sh.neck then headFor(sh.neck, sh.room) elseif sh.c == "glass" then glass elseif sh.c == "accent" or sh.c == "light" or sh.c == "tail" then lights else body
		local loft, strip = sh.loft, sh.plate
		if loft then
			if not first(loft, z, sh.layer or 1) then
				continue
			end
			local top, bottom = MeshKit.rounded(loft.top), MeshKit.rounded(loft.bottom)
			local opening: MeshKit.Opening? = nil
			local extra: { number }? = nil
			if window and not sh.z and holds(loft, window) and (sh.layer or 1) < 3 then
				local head = MeshKit.rounded(window.top)
				opening = { top = head, bottom = window.bottom }
				opened = true
				local ends: { number } = {}
				for k = 1, #head, 2 do
					table.insert(ends, head[k])
				end
				for k = 1, #window.bottom, 2 do
					table.insert(ends, window.bottom[k])
				end
				extra = ends
			end
			local round = if sh.studs then math.min(BIKE_ROUND, depth * 0.46) else BODY_ROUND
			if (sh.layer or 1) >= 3 then
				round = 0.02 -- a panel lying on the body
			end
			MeshKit.loft(mesh, MeshKit.profile(top, bottom, depth / 2, extra), { x = 0, y = 0, a = 0, z = z }, round, look, opening)
		elseif strip then
			if first(strip, z, sh.layer or 1) then
				plate(mesh, MeshKit.rounded(strip.on), strip.from, strip.to, z, depth, strip.lift + PLATE_LIFT, sh.c, colors, look)
			end
		elseif sh.kind == "bar" then
			MeshKit.bar(mesh, sh.x, sh.y, sh.x2 or sh.x, sh.y2 or sh.y, sh.t or 0.2, z, depth, sh.flat, look)
		elseif sh.kind == "box" then
			MeshKit.box(mesh, sh.x, sh.y, sh.w or 1, sh.h or 1, sh.rot or 0, z, depth, look)
		elseif sh.kind == "tri" then
			local w, h = (sh.w or 1) / 2, (sh.h or 1) / 2
			local corner = sh.corner or "bl"
			local back, front = { low = -h, high = h }, { low = -h, high = h }
			local tip = if corner == "bl" or corner == "tl" then front else back
			if corner == "bl" or corner == "br" then
				tip.high = -h + 0.01
			else
				tip.low = h - 0.01
			end
			MeshKit.loft(mesh, {
				{ s = -w, low = back.low, high = back.high, w = depth / 2 },
				{ s = w, low = front.low, high = front.high, w = depth / 2 },
			}, { x = sh.x, y = sh.y, a = 0, z = z }, 0.02, look)
		elseif sh.kind == "ball" then
			local r = (sh.w or 1) / 2
			MeshKit.ball(mesh, sh.x, sh.y, z, r, r, r, look, 24)
		else
			MeshKit.disc(mesh, sh.x, sh.y, sh.w or 1, z, depth, look)
		end
	end
	pause()

	-- Wheels, each turning by itself, and the arches over a car's.
	local solid = spec.solidWheels == true
	local pieces: { Piece } = {}
	local track = Vehicles.trackWidth(wide)
	local arches = false
	for _, sh in spec.shapes do
		arches = arches or sh.role == "arch"
	end
	local made: { [string]: Piece } = {}
	for i, w in spec.wheels do
		local width = w.w or if spec.wide then track else 0.5
		local places = { 0 }
		if solid and wide > 1 then
			width = track * RideMesh.TYRE_SHARE
			places = { (track - width) / 2, (width - track) / 2 }
		elseif w.z then
			places = { w.z, -w.z }
		end
		local hubKey: Vehicles.ColorKey = spec.hub or ("body" :: Vehicles.ColorKey)
		local key = `{w.r} {width}`
		local one = made[key]
		if not one then
			local mesh = MeshKit.new()
			local oneSided = solid and wide > 1
			wheel(mesh, w.r, width, { rim = rim, hub = colors[hubKey], solid = oneSided, wire = not solid and width < 0.3 })
			one = piece("Wheel", mesh) :: Piece
			made[key] = one
			pause()
		end
		for _, z in places do
			local copy = table.clone(one)
			local turned = z < 0
			copy.name = `Wheel{i}`
			-- Its middle is the axle: tyres are round, so only the depth can be off.
			copy.x, copy.y, copy.z = w.x, w.r - 1, z + (if turned then -one.z else one.z)
			copy.wheel, copy.turned = i, turned
			table.insert(pieces, copy)
		end
		if arches then
			local inner = 0.45 * wide * 0.8
			for _, side in { 1, -1 } do
				local a, b = inner * side, (track / 2 + 0.015) * side
				MeshKit.arch(
					body,
					w.x,
					w.r - 1,
					MeshKit.hoop(w.r + 0.05, w.r + 0.15, math.min(a, b), math.max(a, b), 0.04),
					math.rad(-6),
					math.rad(186),
					{ c = colors.body, finish = "paint" }
				)
			end
		end
	end

	-- The cabin: dark inside, glass in the opening, and a crew of two.
	if window and form then
		local bend = bends[form] or bendOf(form)
		local top, bottom = MeshKit.rounded(window.top), window.bottom
		local flank = cabinDepth / 2
		local pane = MeshKit.profile(top, bottom, 0.01)
		for _, side in { 1, -1 } do
			if opened then
				local deep = (flank - 0.14) / 2
				MeshKit.loft(
					body,
					MeshKit.profile(wider(top, 0.03), wider(bottom, -0.03), deep),
					{ x = 0, y = 0, a = 0, z = side * (0.08 + deep) },
					0.02,
					{ c = INSIDE, finish = "matte", bend = bend, inside = true }
				)
			end
			local mid = (window.bottom[1] + window.bottom[#window.bottom - 1]) / 2
			MeshKit.loft(if opened then glass else body, pane, { x = 0, y = 0, a = 0, z = side * (if opened then flank - 0.05 else flank + 0.01) }, 0.005, {
				c = if opened then colors.glass else colors.screen,
				finish = "gloss",
				bend = bend,
				soft = true,
				tint = function(x, y, _)
					-- Two slanting reflections.
					local u = x - mid - (y - window.bottom[2]) * 0.7
					return if (u > 0.12 and u < 0.36) or (u > 0.46 and u < 0.54) then mix(colors.glass, { 1, 1, 1 }, 0.4) else nil, nil
				end,
			})
		end
		local helmet = drivers[2]
		if helmet then
			local r = (helmet.w or 0.5) / 2
			local out = select(3, bend(helmet.x, helmet.y, flank))
			local z = if opened then math.max(r + 0.1, out - r * 1.12 - 0.12) else out - r * 0.35
			local neck = helmet.neck or { helmet.x, helmet.y - r }
			for _, side in { 1, -1 } do
				local head = headFor(neck, helmet.room)
				if opened then
					RideFigure.driver(body, head, helmet.x, helmet.y, z * side, r, dress)
				else
					RideFigure.helmet(head, helmet.x, helmet.y, z * side, r, dress, true)
				end
			end
		end
	end
	pause()

	for i, m in slices(body) do
		local part = piece(`Body{i}`, m)
		if part then
			table.insert(pieces, part)
		end
	end
	pause()
	local pane = piece("Glass", glass)
	if pane then
		pane.glass = true
		table.insert(pieces, pane)
	end
	if lights ~= body then
		local part = piece("Lights", lights)
		if part then
			part.lit = true
			table.insert(pieces, part)
		end
	end
	for i, h in heads do
		local part = piece(`Head{i}`, h.mesh)
		if part then
			part.neck, part.room = h.neck, h.room
			table.insert(pieces, part)
		end
	end
	return pieces
end

RideMesh.TYRE_SHARE = 0.28 -- width of a car's tyre, as a share of the whole car's
RideMesh.SLICES = SLICES

return RideMesh
