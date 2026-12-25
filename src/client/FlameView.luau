--!strict
-- Draws the wheel fire. shared/FlameShape shapes it; here every lick is a few curved beams
-- of light on top of each other, and every ember a small glowing streak.
-- Legendary and mythic rides burn in their own colours (shared/FireColors).
-- Beams can't be seen in ViewportFrames, so rides in shop windows have no fire.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local FireColors = require(ReplicatedStorage.Shared.FireColors)
local FlameShape = require(ReplicatedStorage.Shared.FlameShape)
local Graphics = require("./Graphics")
local WheelFire = require(ReplicatedStorage.Shared.WheelFire)

type Band = { beam: Beam, tip: Attachment, layer: number, on: boolean, level: number }
type Streak = { foot: Attachment, bands: { Band } }
-- A fire's colours, ready to use: one sequence per layer, for each of its (up to) two fires.
type Paint = { main: { ColorSequence }, second: { ColorSequence }, embers: { { number } }, embers2: { { number } }, mythic: boolean }
type Wheel = { licks: { FlameShape.Lick }, streaks: { Streak }, embers: { BasePart } }

export type FlameView = {
	holder: Part, -- invisible; the beams hang on it
	wheels: { Wheel },
	depth: { number }, -- how far in front of the middle each wheel's outer face is
	back: number, -- how far behind the track's middle the ride is drawn
	inside: boolean, -- bikes: most of the fire burns in the wheel's own plane, behind the rider
	power: number, -- 0..1, how far it has flared up
	burning: boolean, -- anything to see
	paint: Paint,
}

local FlameView = {}

local LEVELS = 16 -- steps of brightness; sequences are made once for each
local FLARE = 9 -- per second, lighting up
local DIE = 7 -- and going out
local SEGMENTS = 14
local SEGMENTS_LOW = 7
local LIFT = 0.12 -- studs the light of the flames is drawn in front of their outlines
local FIRST_LOOSE = FlameShape.TONGUES + FlameShape.MANTLE + 1
local FIRST_TRAIL = FIRST_LOOSE + FlameShape.LOOSE

local tongueFades: { { NumberSequence } } = {}
local looseFades: { { NumberSequence } } = {}
for i, layer in FlameShape.LAYERS do
	local function fades(stops: { { number } }): { NumberSequence }
		local out: { NumberSequence } = {}
		for level = 1, LEVELS do
			local list: { NumberSequenceKeypoint } = {}
			for _, s in stops do
				table.insert(list, NumberSequenceKeypoint.new(s[1], 1 - s[2] * level / LEVELS))
			end
			out[level] = NumberSequence.new(list)
		end
		return out
	end
	tongueFades[i] = fades(layer.alpha)
	looseFades[i] = fades(FlameShape.looseAlpha(layer))
end

local function sequence(stops: { { number } }): ColorSequence
	local keys: { ColorSequenceKeypoint } = {}
	for _, s in stops do
		table.insert(keys, ColorSequenceKeypoint.new(s[1], Color3.new(s[2], s[3], s[4])))
	end
	return ColorSequence.new(keys)
end

local white: Paint
do
	local layers: { ColorSequence } = {}
	for i, layer in FlameShape.LAYERS do
		layers[i] = sequence(layer.color)
	end
	white = { main = layers, second = layers, embers = FlameShape.EMBER_COLOR, embers2 = FlameShape.EMBER_COLOR, mythic = false }
end
local paints: { [FireColors.Fire]: Paint } = {}

local function paintFor(rideId: string?): Paint
	local fire = if rideId then FireColors.get(rideId) else nil
	if not fire then
		return white
	end
	local known = paints[fire]
	if known then
		return known
	end
	local function tint(main: { number }, tip: { number }): ({ ColorSequence }, { { number } })
		local layers, embers = FlameShape.tinted(main, tip)
		local out: { ColorSequence } = {}
		for i, stops in layers do
			out[i] = sequence(stops)
		end
		return out, embers
	end
	local main, embers = tint(fire.main, fire.tip)
	local paint: Paint = { main = main, second = main, embers = embers, embers2 = embers, mythic = false }
	if fire.second then
		paint.second, paint.embers2 = tint(fire.second, fire.second)
		paint.mythic = true
	end
	paints[fire] = paint
	return paint
end

local function newBand(holder: Part, foot: Attachment, index: number, colors: { ColorSequence }): Band
	local layer = FlameShape.LAYERS[index]
	local tip = Instance.new("Attachment")
	tip.Parent = holder
	local beam = Instance.new("Beam")
	beam.Attachment0 = foot
	beam.Attachment1 = tip
	beam.Color = colors[index]
	beam.LightEmission = layer.emission
	beam.LightInfluence = 0
	beam.FaceCamera = true
	beam.Segments = SEGMENTS
	beam.Width1 = 0
	beam.ZOffset = if layer.outline then 0 else LIFT
	beam.Enabled = false
	beam.Parent = holder
	return { beam = beam, tip = tip, layer = index, on = false, level = 0 }
end

local function newHolder(parent: Instance): Part
	local holder = Instance.new("Part")
	holder.Name = "Fire"
	holder.Anchored = true
	holder.CanCollide = false
	holder.CanQuery = false
	holder.CanTouch = false
	holder.CastShadow = false
	holder.Transparency = 1
	holder.Size = Vector3.new(0.05, 0.05, 0.05)
	holder.Parent = parent
	return holder
end

local function newStreak(holder: Part, small: boolean, colors: { ColorSequence }): Streak
	local foot = Instance.new("Attachment")
	foot.Parent = holder
	local streak: Streak = { foot = foot, bands = {} }
	for i, layer in FlameShape.LAYERS do
		if not (small and layer.detail) then
			table.insert(streak.bands, newBand(holder, foot, i, colors))
		end
	end
	return streak
end

-- Fire for wheels whose outer faces are `depth` studs in front of the ride's middle, in the
-- colours of the ride `rideId`.
function FlameView.new(parent: Instance, depth: { number }, inside: boolean, rideId: string?): FlameView
	local paint = paintFor(rideId)
	local holder = newHolder(parent)
	local view: FlameView = { holder = holder, wheels = {}, depth = depth, back = 0, inside = inside, power = 0, burning = false, paint = paint }
	for _ in depth do
		local wheel: Wheel = { licks = FlameShape.newLicks(nil, paint.mythic), streaks = {}, embers = {} }
		for n, l in wheel.licks do
			-- The trail is small and gone in a blink.
			table.insert(wheel.streaks, newStreak(holder, n >= FIRST_TRAIL and n <= FlameShape.LICKS, if l.second then paint.second else paint.main))
		end
		for _ = 1, FlameShape.EMBERS do
			local p = Instance.new("Part")
			p.Name = "Ember"
			p.Anchored = true
			p.CanCollide = false
			p.CanQuery = false
			p.CanTouch = false
			p.CastShadow = false
			p.Material = Enum.Material.Neon
			p.Transparency = 1
			p.Parent = holder
			table.insert(wheel.embers, p)
		end
		table.insert(view.wheels, wheel)
	end
	return view
end

local function off(band: Band)
	if band.on then
		band.on = false
		band.beam.Enabled = false
	end
end

-- A flat frame at (x, y) whose right side points along (dx, dy).
local function aim(x: number, y: number, z: number, dx: number, dy: number): CFrame
	return CFrame.new(x, y, z) * CFrame.Angles(0, 0, math.atan2(dy, dx))
end

local function drawLick(streak: Streak, l: FlameShape.Lick, loose: boolean, ox: number, oy: number, z: number, low: boolean)
	local level = math.floor(l.alpha * LEVELS + 0.5)
	if level < 1 or l.width < 0.01 then
		for _, band in streak.bands do
			off(band)
		end
		return
	end
	local px, py = l.x, l.y
	streak.foot.CFrame = aim(px[1] - ox, py[1] - oy, z, px[2] - px[1], py[2] - py[1])
	for _, band in streak.bands do
		local layer = FlameShape.LAYERS[band.layer]
		if low and layer.detail or l.bare and layer.outline then
			off(band)
			continue
		end
		local x1, x2, x3, x4 = FlameShape.cut(px, layer.len)
		local y1, y2, y3, y4 = FlameShape.cut(py, layer.len)
		local beam = band.beam
		band.tip.CFrame = aim(x4 - ox, y4 - oy, z, x4 - x3, y4 - y3)
		beam.CurveSize0 = math.sqrt((x2 - x1) ^ 2 + (y2 - y1) ^ 2)
		beam.CurveSize1 = math.sqrt((x4 - x3) ^ 2 + (y4 - y3) ^ 2)
		beam.Width0 = l.width * layer.width
		if band.level ~= level then
			band.level = level
			beam.Transparency = (if loose then looseFades else tongueFades)[band.layer][level]
		end
		if not band.on then
			band.on = true
			beam.Segments = if low then SEGMENTS_LOW else SEGMENTS
			beam.Enabled = true
		end
	end
end

-- Put the whole fire out at once.
function FlameView.clear(view: FlameView)
	view.power = 0
	if not view.burning then
		return
	end
	view.burning = false
	for _, wheel in view.wheels do
		for _, streak in wheel.streaks do
			for _, band in streak.bands do
				off(band)
			end
		end
		for _, p in wheel.embers do
			p.Transparency = 1
		end
	end
end

-- Draw a frame. `centres` are the wheels' middles as {x1, y1, x2, y2, ...}, `radii` their
-- radii and `scale` how much bigger than life the ride is drawn.
function FlameView.update(view: FlameView, fire: WheelFire.State, centres: { number }, radii: { number }, scale: number, lit: boolean, dt: number)
	view.power += ((if lit then 1 else 0) - view.power) * (1 - math.exp(-(if lit then FLARE else DIE) * dt))
	if not lit and view.power < 0.03 then
		view.power = 0
		local trailing = false
		for _, ring in fire.puffs do
			for _, p in ring do
				trailing = trailing or WheelFire.puffFade(p) < 1
			end
		end
		if not trailing then
			FlameView.clear(view)
			return
		end
	end
	view.burning = true
	local low = Graphics.isLow()
	local t = os.clock()
	local ox, oy = centres[1], centres[2]
	view.holder.CFrame = CFrame.new(ox, oy, -view.back)
	local sparks: { BasePart } = {}
	local places: { CFrame } = {}
	for w, wheel in view.wheels do
		local cx, cy, r = centres[w * 2 - 1], centres[w * 2], radii[w]
		local face = view.depth[w] * scale
		FlameShape.licks(wheel.licks, fire, w, cx, cy, r, t, view.power)
		FlameShape.trail(wheel.licks, fire, w, t)
		for i, l in wheel.licks do
			-- Most of it burns on the outside of the wheel, so the tyre is in flames, and the rest
			-- behind it. A car's other wheels are too far away to tell.
			local z = if l.front then face + 0.03 elseif view.inside then -face - 0.03 - LIFT else -face - 0.12
			drawLick(wheel.streaks[i], l, i >= FIRST_LOOSE and i <= FlameShape.LICKS, ox, oy, z, low)
		end
		for k, p in wheel.embers do
			local e = FlameShape.ember(fire, w, k, cx, cy, r, t)
			local alpha = if low and k % 2 == 0 then 0 else e.alpha * view.power
			if alpha > 0.02 then
				p.Size = Vector3.new(math.max(0.05, e.len), math.max(0.05, e.wide), 0.05)
				local red, green, blue = FlameShape.at(if k % 4 < 2 then view.paint.embers else view.paint.embers2, e.heat)
				p.Color = Color3.new(red, green, blue)
				p.Transparency = 1 - alpha
				table.insert(sparks, p)
				table.insert(places, CFrame.new(e.x, e.y, (if k % 2 == 0 then face + 0.2 else -face - 0.2) - view.back) * CFrame.Angles(0, 0, e.angle))
			elseif p.Transparency < 1 then
				p.Transparency = 1
			end
		end
	end
	workspace:BulkMoveTo(sparks, places, Enum.BulkMoveMode.FireCFrameChanged)
end

-- A fire by itself, for win animations: a jet, an engine or a patch on the ground.
export type Plume = { holder: Part, licks: { FlameShape.Lick }, streaks: { Streak } }

-- White, unless it is the fire of the ride `rideId`.
function FlameView.plume(parent: Instance, tongues: number, small: boolean, rideId: string?): Plume
	local paint = paintFor(rideId)
	local plume: Plume = { holder = newHolder(parent), licks = FlameShape.newLicks(tongues), streaks = {} }
	for n = 1, tongues do
		table.insert(plume.streaks, newStreak(plume.holder, small, if n % 2 == 0 then paint.second else paint.main))
	end
	return plume
end

-- Draw it with its foot at `at`, burning along that frame's up axis. `power` (0..1) is how
-- strongly; at 0 it is out.
function FlameView.drawPlume(plume: Plume, at: CFrame, len: number, width: number, t: number, power: number)
	plume.holder.CFrame = at
	FlameShape.plume(plume.licks, len, width, t, power)
	local low = Graphics.isLow()
	for i, l in plume.licks do
		drawLick(plume.streaks[i], l, false, 0, 0, 0, low)
	end
end

return FlameView
