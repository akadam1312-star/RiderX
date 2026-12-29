--!strict
-- Draws a level on the client from its data: glowing track, neon spikes, phase blocks, a
-- finish gate, and the scenery and sky behind it. Colours come from client/World and the
-- background from shared/Scenery, so both follow the GUI skin that's on; after a change of
-- skin call LevelView.repaint.
-- The simulation never reads these parts; they are visuals only.

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Theme = require("./Theme")
local BikeSim = require(ReplicatedStorage.Shared.BikeSim)
local Curve = require(ReplicatedStorage.Shared.Curve)
local Config = require(ReplicatedStorage.Shared.Config)
local Fx = require("./Fx")
local GadgetView = require("./GadgetView")
local Graphics = require("./Graphics")
local LessonView = require("./LessonView")
local LevelArt = require(ReplicatedStorage.Shared.LevelArt)
local Look = require("./Look")
local Reactions = require(ReplicatedStorage.Shared.Reactions)
local Scenery = require(ReplicatedStorage.Shared.Scenery)
local Skin = require("./Skin")
local Track = require(ReplicatedStorage.Shared.Track)
local Types = require(ReplicatedStorage.Shared.Types)
local World = require("./World")

-- A tile is a strip of the level built while the camera is near it, so long courses
-- (infinite mode) never have more than a screen or two of parts at once.
type Tile = {
	folder: Folder,
	forget: { () -> () },
	todo: { Builder }, -- what goes in it; `done` of them are built
	done: number,
}
type Builder = (Tile) -> ()

export type LevelView = {
	folder: Folder,
	backdrop: BasePart,
	mists: { BasePart }, -- one for each of Scenery.MISTS
	sky: Model, -- the big thing in the sky, pivoted on the middle of the view
	skyMoving: { MovingPiece },
	scenery: { [number]: { MovingPiece } }, -- moving background pieces, by tile
	mood: Reactions.Mood, -- how the background takes what you do
	moodAt: number, -- when it was last brought up to date
	blocks: { Part }, -- spare parts for the background's extra effects
	discs: { Part },
	blocksUsed: number,
	discsUsed: number,
	level: Track.CompiledLevel,
	builders: { [number]: { Builder } }, -- tile index -> what to build there
	tiles: { [number]: Tile }, -- tiles currently built
	firstTile: number?, -- range of tiles currently built
	lastTile: number?,
	endTile: number, -- last tile with anything in it
	-- Built pieces that move or animate, by index in the level's lists. Entries are
	-- missing while their tile isn't built.
	givers: { [number]: Pickup },
	movers: { [number]: Model },
	obstacles: { [number]: Model },
	shards: { [number]: Pickup },
	rotors: { [number]: Model },
	circles: { [number]: Model },
	crumbles: { [number]: CrumbleView },
	gadgets: { [number]: GadgetView.View },
	boards: { LessonView.Board }, -- the tutorial's; they move with the view, so no tile has them
	banked: { number }, -- shard indices this player already banked (drawn faded)
}

-- A background piece that moves: its parts, and where they rest.
-- `size` is what the parts measure; `odd` is set while a reaction has them looking different.
type MovingPiece = {
	piece: Scenery.Piece,
	parts: { BasePart },
	rest: { CFrame },
	size: { Vector3 },
	odd: boolean,
}

-- A phase block or a shard: its parts, where they sit about its middle, and how see-through
-- each normally is. The first few are the facets of the stone.
type Pickup = {
	parts: { BasePart },
	rest: { CFrame },
	base: { number },
	ring: number, -- the parts after this many turn round it
	lit: Color3, -- a facet in the light
	unlit: Color3, -- and in the shade
	faint: number, -- 0 = there, 1 = gone
}

-- One of the chunks a plank breaks into: its parts, about its own middle.
type Chunk = { model: Model, mid: Vector3, spin: number, drift: number, late: number }

-- A crumbling plank as built: its chunks, and all their parts with how see-through each
-- one normally is.
type CrumbleView = {
	def: Types.CrumbleDef,
	chunks: { Chunk },
	parts: { BasePart },
	base: { number },
	crests: { BasePart },
	fade: number, -- extra transparency currently applied, 0..1
	heat: number, -- how white-hot its top is, 0..1
	still: boolean, -- sitting in place, untouched
	broken: boolean, -- it has gone since it was last touched
	grit: number, -- run time of its last bit of grit
}

local LevelView = {}

-- The road is a bright crest on a band of its colour on a dark bed, all below the line the
-- wheels ride on.
local TRACK_THICKNESS = 0.85 -- crest and band together
local CREST = 0.24
local BED = 1.1 -- how far the bed shows below the band
local RIM_THICKNESS = 0.5 -- edges of spinning squares, triangles and discs
local BEND = 0.05 -- radians; sharper corners than this get a round joint
local TRACK_DEPTH = 3
local HALF_PI = math.pi / 2

local function basePart(props: { name: string, size: Vector3, cframe: CFrame, color: Color3, parent: Instance }): Part
	local p = Instance.new("Part")
	p.Name = props.name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = Enum.Material.Neon
	p.Color = props.color
	p.Size = props.size
	p.CFrame = props.cframe
	p.Parent = props.parent
	return p
end

type TrackColors = { crest: Color3, line: Color3 }
local function staticColors(): TrackColors
	local c = World.colors
	return { crest = c.crest, line = c.track }
end
local function moverColors(): TrackColors
	local c = World.colors
	return { crest = c.moverCrest, line = c.mover }
end
local function crumbleColors(): TrackColors
	local c = World.colors
	return { crest = c.crumbleCrest, line = c.crumble }
end

-- `before` is the piece this one carries on from, if any: a corner between them is rounded
-- off so it reads as one line. For a circle ridden on the inside, `turning` is how far each
-- piece turns from the last instead: they overlap enough to close the outside of the bend.
local function buildSegment(
	seg: Track.Segment,
	i: number,
	parent: Instance,
	colors: TrackColors,
	before: Track.Segment?,
	turning: number?
)
	local dx, dy = seg.x1 - seg.x0, seg.y1 - seg.y0
	local len = math.sqrt(dx * dx + dy * dy)
	local rot = CFrame.new((seg.x0 + seg.x1) / 2, (seg.y0 + seg.y1) / 2, 0) * CFrame.Angles(0, 0, seg.slope)
	local band = TRACK_THICKNESS - CREST
	-- A hair over, so no gap shows where the track bends.
	local lap = len + 0.08 + (turning or 0) * TRACK_THICKNESS
	basePart({
		name = `Crest{i}`,
		-- A hair deeper than the band, so it wins where two pieces overlap in a dip.
		size = Vector3.new(len + (turning or 0) * CREST, CREST, TRACK_DEPTH + 0.1),
		cframe = rot * CFrame.new(0, -CREST / 2, 0),
		color = colors.crest,
		parent = parent,
	})
	basePart({
		name = `Track{i}`,
		size = Vector3.new(lap, band, TRACK_DEPTH),
		cframe = rot * CFrame.new(0, -CREST - band / 2, 0),
		color = colors.line,
		parent = parent,
	})
	-- Solid, so the track never has scenery right against it.
	local bedZ = -TRACK_DEPTH / 2 - 0.2
	local bed = basePart({
		name = `Bed{i}`,
		size = Vector3.new(lap + (turning or 0) * BED, TRACK_THICKNESS + BED, 0.2),
		cframe = rot * CFrame.new(0, -(TRACK_THICKNESS + BED) / 2, bedZ),
		color = World.colors.bed,
		parent = parent,
	})
	bed.Material = Enum.Material.SmoothPlastic
	if not before or math.abs(before.x1 - seg.x0) + math.abs(before.y1 - seg.y0) > 0.01 then
		return
	end
	local turn = math.abs((seg.slope - before.slope + math.pi) % (2 * math.pi) - math.pi)
	if turn < BEND then
		return
	end
	local mean = CFrame.new(seg.x0, seg.y0, 0) * CFrame.Angles(0, 0, before.slope)
	local function joint(size: number, below: number, z: number, thick: number, color: Color3): Part
		-- Cylinders run along X; turning 90 degrees about Y points them into the screen.
		local j = basePart({
			name = "Joint",
			size = Vector3.new(thick, size, size),
			cframe = mean * CFrame.new(0, -below - size / 2, z) * CFrame.Angles(0, HALF_PI, 0),
			color = color,
			parent = parent,
		})
		j.Shape = Enum.PartType.Cylinder
		return j
	end
	joint(band, CREST, 0, TRACK_DEPTH, colors.line)
	joint(TRACK_THICKNESS + BED, 0, bedZ, 0.2, World.colors.bed).Material = Enum.Material.SmoothPlastic
end

-- A loop-de-loop: a full circle of track standing on the ground at (x, y).
local LOOP_STEPS = 48
local function buildLoop(l: Types.LoopDef, parent: Instance)
	local cx, cy = l.x, l.y + l.r
	for i = 1, LOOP_STEPS do
		local a0 = (i - 1) / LOOP_STEPS * 2 * math.pi
		local a1 = i / LOOP_STEPS * 2 * math.pi
		-- Drawn as the inside surface the wheels ride on, so the line faces the centre.
		local x0, y0 = cx + l.r * math.sin(a0), cy - l.r * math.cos(a0)
		local x1, y1 = cx + l.r * math.sin(a1), cy - l.r * math.cos(a1)
		local seg: Track.Segment = { x0 = x0, y0 = y0, x1 = x1, y1 = y1, slope = math.atan2(y1 - y0, x1 - x0) }
		buildSegment(seg, i, parent, staticColors(), nil, 2 * math.pi / LOOP_STEPS)
	end
end

-- Curved track, as short straight pieces. The line sits behind the surface the wheels
-- ride on, whichever way up that is.
local CURVE_STEP = 2.2
local function buildCurve(c: Curve.CompiledCurve, parent: Instance)
	local pts = Curve.sample(c, CURVE_STEP)
	local before: Track.Segment? = nil
	for i = 1, #pts - 1 do
		local a, b = pts[i], pts[i + 1]
		local seg: Track.Segment =
			{ x0 = a.x, y0 = a.y, x1 = b.x, y1 = b.y, slope = math.atan2(b.y - a.y, b.x - a.x) }
		buildSegment(seg, i, parent, staticColors(), before)
		before = seg
	end
end

local function buildTrack(segments: { Track.Segment }, parent: Instance, colors: TrackColors)
	for i, seg in segments do
		buildSegment(seg, i, parent, colors, segments[i - 1])
	end
end

-- The shades of a thing's colour that shared/LevelArt asks for.
type Shades = { [LevelArt.Tone]: Color3 }
local WHITE, BLACK = Color3.new(1, 1, 1), Color3.new(0, 0, 0)
local function shades(color: Color3, crest: Color3?): Shades
	return {
		white = Theme.finish,
		crest = crest or color,
		pale = color:Lerp(WHITE, 0.7),
		lit = color:Lerp(WHITE, 0.38),
		sheen = color:Lerp(WHITE, 0.2),
		main = color,
		deep = color:Lerp(BLACK, 0.42),
		shade = color:Lerp(BLACK, 0.7),
		dark = color:Lerp(BLACK, 0.9),
	}
end

-- A piece of shared/LevelArt as a part, in the frame `at`.
local function buildArt(p: LevelArt.Piece, at: CFrame, colors: Shades, name: string, parent: Instance): (BasePart, CFrame)
	local rest = CFrame.new(p.x, p.y, p.z) * CFrame.Angles(0, 0, p.rot)
	local part: BasePart
	if p.shape == "tri" then
		-- A WedgePart's right angle is at its back bottom. A quarter turn about Y lays that
		-- corner on the left or the right; a half turn about Z then moves it to the top.
		local wedge = Instance.new("WedgePart")
		wedge.Name = name
		wedge.Anchored = true
		wedge.CanCollide = false
		wedge.CanQuery = false
		wedge.CanTouch = false
		wedge.CastShadow = false
		wedge.Material = Enum.Material.Neon
		wedge.Color = colors[p.tone]
		wedge.Size = Vector3.new(p.d, p.h, p.w)
		if not p.bottom then
			rest *= CFrame.Angles(0, 0, math.pi)
		end
		rest *= CFrame.Angles(0, if p.left == p.bottom then -HALF_PI else HALF_PI, 0)
		wedge.CFrame = at * rest
		wedge.Parent = parent
		part = wedge
	elseif p.shape == "disc" then
		rest *= CFrame.Angles(0, HALF_PI, 0) -- cylinder axis X -> Z
		local round = basePart({ name = name, size = Vector3.new(p.d, p.w, p.w), cframe = at * rest, color = colors[p.tone], parent = parent })
		round.Shape = Enum.PartType.Cylinder
		part = round
	else
		part = basePart({ name = name, size = Vector3.new(p.w, p.h, p.d), cframe = at * rest, color = colors[p.tone], parent = parent })
	end
	part.Transparency = 1 - p.alpha
	return part, rest
end

local function buildArts(pieces: { LevelArt.Piece }, at: CFrame, colors: Shades, name: string, parent: Instance): { BasePart }
	local low = Graphics.isLow()
	local parts: { BasePart } = {}
	for _, p in pieces do
		if not (low and p.detail) then
			table.insert(parts, (buildArt(p, at, colors, name, parent)))
		end
	end
	return parts
end

-- The finish gate, its line at `at`. The win animations throw a copy of it around.
function LevelView.gate(at: CFrame, name: string, parent: Instance): { BasePart }
	return buildArts(LevelArt.gate(), at, shades(World.colors.outline), name, parent)
end

local function buildSpike(sp: Types.SpikeDef, index: number, parent: Instance)
	buildArts(LevelArt.spike(sp.w, sp.h), CFrame.new(sp.x, sp.y, 0), shades(World.colors.spike), `Spike{index}`, parent)
end

local function buildPickup(art: { LevelArt.Piece }, ring: { LevelArt.Piece }, at: Types.Vec2, color: Color3, name: string, parent: Instance): Pickup
	local colors = shades(color)
	local v: Pickup = { parts = {}, rest = {}, base = {}, ring = math.huge, lit = colors.pale, unlit = colors.deep, faint = 0 }
	local low = Graphics.isLow()
	local function add(pieces: { LevelArt.Piece })
		for _, p in pieces do
			if low and p.detail then
				continue
			end
			local part, rest = buildArt(p, CFrame.new(at.x, at.y, 0), colors, name, parent)
			table.insert(v.parts, part)
			table.insert(v.rest, rest)
			table.insert(v.base, part.Transparency)
		end
	end
	add(art)
	v.ring = #v.parts
	add(ring)
	return v
end

-- Put a pickup at `at`, its ring turned by `turn` and its facets catching the light at time
-- `t`. `faint` is how far it has faded: 1 = taken.
local function posePickup(v: Pickup, at: CFrame, turn: number, t: number, faint: number)
	if faint ~= v.faint then
		v.faint = faint
		for i, part in v.parts do
			part.Transparency = 1 - (1 - v.base[i]) * (1 - faint)
		end
	end
	if faint >= 1 then
		return
	end
	local ring = at * CFrame.Angles(0, 0, turn)
	for i, part in v.parts do
		part.CFrame = (if i > v.ring then ring else at) * v.rest[i]
		if i <= LevelArt.FACETS then
			part.Color = v.unlit:Lerp(v.lit, LevelArt.facet(i, t))
		end
	end
end

local function buildFinish(level: Track.CompiledLevel, parent: Instance)
	local x = level.def.finishX
	local groundY = Track.heightAt(level, x) or 0
	LevelView.gate(CFrame.new(x, groundY, 0), "Finish", parent)
	local sign = basePart({
		name = "FinishSign",
		size = Vector3.new(0.1, 0.1, 0.1),
		cframe = CFrame.new(x + LevelArt.GATE_WIDTH / 2, groundY + LevelArt.GATE_HEIGHT + 2.2, 0),
		color = Theme.finish,
		parent = parent,
	})
	sign.Transparency = 1
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromScale(14, 3.4) -- in studs, so it stays with the gate at any zoom
	gui.LightInfluence = 0
	gui.Parent = sign
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Text = "FINISH"
	label.TextColor3 = Theme.finish
	label.FontFace = Look.TITLE
	label.TextScaled = true
	label.Parent = gui
end

-- A big upright sheet behind everything with a top-to-bottom gradient on it.
local function sheet(name: string, parent: Instance): BasePart
	local p = basePart({
		name = name,
		size = Vector3.new(1400, 620, 1),
		cframe = CFrame.new(0, 0, Scenery.BACKDROP),
		color = Theme.background,
		parent = parent,
	})
	p.Material = Enum.Material.SmoothPlastic
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Back -- faces +Z, toward the camera
	gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	gui.CanvasSize = Vector2.new(512, 256)
	gui.LightInfluence = 0
	gui.Brightness = 1.5
	gui.Parent = p
	local frame = Instance.new("Frame")
	frame.Size = UDim2.fromScale(1, 1)
	frame.BackgroundColor3 = Color3.new(1, 1, 1)
	frame.BorderSizePixel = 0
	frame.Parent = gui
	local gradient = Instance.new("UIGradient")
	gradient.Rotation = 90 -- top to bottom
	gradient.Parent = frame
	return p
end

-- The mist in front of each layer of scenery. Only the lower part of its sheet has anything
-- on it, so nothing is spent on blending the clear part above.
local function buildMists(parent: Instance): { BasePart }
	local mists: { BasePart } = {}
	if Graphics.isLow() then
		return mists -- no scenery to sink into it
	end
	for i, m in Scenery.MISTS do
		local p = sheet("Mist", parent)
		p.Transparency = 1
		p.CFrame = CFrame.new(0, 0, m.z)
		local frame = p:FindFirstChildWhichIsA("Frame", true)
		if frame then
			(frame :: Frame).Position = UDim2.fromScale(0, m.top);
			(frame :: Frame).Size = UDim2.fromScale(1, 1 - m.top)
		end
		local gradient = p:FindFirstChildWhichIsA("UIGradient", true)
		if gradient then
			-- Eases in, so there is no line where it starts.
			local full = (m.full - m.top) / (1 - m.top);
			(gradient :: UIGradient).Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1),
				NumberSequenceKeypoint.new(full * 0.3, 1 - m.opacity * 0.2),
				NumberSequenceKeypoint.new(full * 0.7, 1 - m.opacity * 0.8),
				NumberSequenceKeypoint.new(full, 1 - m.opacity),
				NumberSequenceKeypoint.new(1, 1 - m.opacity),
			})
		end
		mists[i] = p
	end
	return mists
end

local function paintBackdrop(backdrop: BasePart, mists: { BasePart })
	local c = World.colors
	backdrop.Color = c.skyTop
	local gradient = backdrop:FindFirstChildWhichIsA("UIGradient", true)
	if gradient then
		local stops = Scenery.SKY_STOPS;
		(gradient :: UIGradient).Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, c.skyTop),
			ColorSequenceKeypoint.new(stops[1], c.skyTop),
			ColorSequenceKeypoint.new(stops[2], c.skyMid),
			-- Eases into the glow, or a band shows when the camera pulls back.
			ColorSequenceKeypoint.new((stops[2] + stops[3]) / 2, c.skyMid:Lerp(c.skyLow, 0.35)),
			ColorSequenceKeypoint.new(stops[3], c.skyLow),
			ColorSequenceKeypoint.new(1, c.skyLow),
		})
	end
	for _, p in mists do
		local mist = p:FindFirstChildWhichIsA("UIGradient", true)
		if mist then
			(mist :: UIGradient).Color = ColorSequence.new(c.haze)
		end
	end
end

-- Ground height near x (over a gap, the closest ground within reach), so the
-- scenery sits behind the track.
local function groundNear(level: Track.CompiledLevel, x: number): number
	for d = 0, 200, 20 do
		local y = Track.heightAt(level, x - d) or Track.heightAt(level, x + d)
		if y then
			return y
		end
	end
	return 0
end

local FACE_CAMERA = CFrame.Angles(0, HALF_PI, 0) -- cylinder axis X -> Z

-- One piece of the background. Returns it if it moves.
local function buildPiece(p: Scenery.Piece, parent: Instance): MovingPiece?
	local at = CFrame.new(p.x, p.y, p.z) * CFrame.Angles(0, 0, p.rot)
	local parts: { BasePart } = {}
	local rest: { CFrame } = {}
	local function piece(size: Vector3, offset: CFrame, wedge: boolean): BasePart
		local part: BasePart
		if wedge then
			part = Instance.new("WedgePart")
			part.Anchored = true
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
			part.CastShadow = false
			part.Name = "Scenery"
			part.Color = World.rgb(p.color)
			part.Size = size
			part.CFrame = at * offset
		else
			part = basePart({
				name = "Scenery",
				size = size,
				cframe = at * offset,
				color = World.rgb(p.color),
				parent = parent,
			})
		end
		part.Material = if p.neon then Enum.Material.Neon else Enum.Material.SmoothPlastic
		part.Transparency = 1 - p.opacity
		part.Parent = parent
		table.insert(parts, part)
		table.insert(rest, offset)
		return part
	end
	if p.shape == "disc" then
		local disc = piece(Vector3.new(0.05, p.w, p.w), FACE_CAMERA, false) :: Part
		disc.Shape = Enum.PartType.Cylinder
	elseif p.shape == "slope" then
		piece(Vector3.new(0.05, p.h, p.w), CFrame.Angles(0, -HALF_PI, 0), true)
	elseif p.shape == "rise" then
		piece(Vector3.new(0.05, p.h, p.w), CFrame.Angles(0, HALF_PI, 0), true)
	elseif p.shape == "peak" then
		-- Two wedges back to back make a triangle in the side view.
		for side = -1, 1, 2 do
			piece(
				Vector3.new(0.05, p.h, p.w / 2),
				CFrame.new(side * p.w / 4, 0, 0) * CFrame.Angles(0, -side * HALF_PI, 0),
				true
			)
		end
	else
		piece(Vector3.new(p.w, p.h, 0.05), CFrame.identity, false)
	end
	if not p.move and not p.role then
		return nil
	end
	local size: { Vector3 } = {}
	for i, part in parts do
		size[i] = part.Size
	end
	return { piece = p, parts = parts, rest = rest, size = size, odd = false }
end

local function buildPieces(pieces: { Scenery.Piece }, parent: Instance): { MovingPiece }
	local moving: { MovingPiece } = {}
	for _, p in pieces do
		local m = buildPiece(p, parent)
		if m then
			table.insert(moving, m)
		end
	end
	return moving
end

-- Which way a part's own size runs along the piece's width and height.
local function scaled(size: Vector3, shape: Scenery.Shape, sx: number, sy: number): Vector3
	if shape == "disc" then
		return Vector3.new(size.X, size.Y * sx, size.Z * sx)
	elseif shape == "block" then
		return Vector3.new(size.X * sx, size.Y * sy, size.Z)
	end
	return Vector3.new(size.X, size.Y * sy, size.Z * sx) -- wedges stand sideways
end

local change: Reactions.Change = { dx = 0, dy = 0, dz = 0, turn = 0, opacity = 1, sx = 1, sy = 1, heat = 0, hot = { 255, 255, 255 } }

-- Put moving pieces where they are at time `t`; `origin` is what they were placed about.
-- With `eye`, the camera's position, the ones out of view are left alone. With `mood`, they
-- answer what you do.
local function poseScenery(moving: { MovingPiece }, t: number, origin: CFrame, eye: Vector3?, mood: Reactions.Mood?)
	for _, m in moving do
		local p = m.piece
		local role = p.role
		local awake = mood ~= nil and role ~= nil and mood.on[role.kind] == true
		if not awake and not m.odd and not p.move then
			continue
		end
		-- Half the view is no wider than it is far away, even on the widest phone.
		if eye and math.abs(p.x - eye.X) > eye.Z - p.z + math.max(p.w, p.h) then
			continue
		end
		local c = change
		c.dx, c.dy, c.turn, c.opacity = Scenery.pose(p, t)
		c.dz, c.sx, c.sy, c.heat = 0, 1, 1, 0
		if awake and mood then
			Reactions.pose(p, mood, c)
		end
		local at = origin * CFrame.new(p.x + c.dx, p.y + c.dy, p.z + c.dz) * CFrame.Angles(0, 0, p.rot + c.turn)
		local see = 1 - c.opacity
		local color = if awake or m.odd then World.rgb(p.color):Lerp(World.rgb(c.hot), c.heat) else nil
		for i, part in m.parts do
			local rest = m.rest[i]
			if awake or m.odd then
				if #m.parts > 1 then
					-- The halves of a peak stay back to back.
					rest = CFrame.new(rest.Position * Vector3.new(c.sx, c.sy, 1)) * rest.Rotation
				end
				part.Size = scaled(m.size[i], p.shape, c.sx, c.sy)
				part.Color = color :: Color3
			end
			part.CFrame = at * rest
			-- Nothing at all is not drawn, so that has to be exact.
			if math.abs(part.Transparency - see) > 0.01 or (see == 1 and part.Transparency ~= 1) then
				part.Transparency = see
			end
		end
		m.odd = awake
	end
end

-- The extra pieces a reaction draws, from spare parts that are only made when needed.
local function spare(pool: { Part }, i: number, disc: boolean, parent: Instance): Part
	local part = pool[i]
	if not part then
		part = basePart({ name = "Show", size = Vector3.one, cframe = CFrame.identity, color = Theme.background, parent = parent }) :: Part
		part.Material = Enum.Material.Neon
		if disc then
			part.Shape = Enum.PartType.Cylinder
		end
		pool[i] = part
	end
	return part
end

local function drawShow(view: LevelView, on: boolean)
	local mood = view.mood
	if on then
		Reactions.draw(mood)
	else
		mood.shown = 0
	end
	local blocks, discs = 0, 0
	for k = 1, mood.shown do
		local q = mood.show[k]
		local part: Part
		local at = CFrame.new(q.x, q.y, q.z) * CFrame.Angles(0, 0, q.rot)
		if q.disc then
			discs += 1
			part = spare(view.discs, discs, true, view.folder)
			part.Size = Vector3.new(0.05, q.w, q.w)
			part.CFrame = at * FACE_CAMERA
		else
			blocks += 1
			part = spare(view.blocks, blocks, false, view.folder)
			part.Size = Vector3.new(q.w, q.h, 0.05)
			part.CFrame = at
		end
		part.Color = World.rgb(q.color)
		part.Transparency = 1 - q.opacity
	end
	for k = blocks + 1, view.blocksUsed do
		view.blocks[k].Transparency = 1
	end
	for k = discs + 1, view.discsUsed do
		view.discs[k].Transparency = 1
	end
	view.blocksUsed, view.discsUsed = blocks, discs
end

-- The mountain to strike: a high one, a little ahead so you see it happen.
local function pickSpot(view: LevelView): Reactions.Spot?
	local mood = view.mood
	local best: Reactions.Spot?, least = nil, math.huge
	for _, moving in view.scenery do
		for _, m in moving do
			local role = m.piece.role
			if role and role.kind == "vent" then
				local z = m.piece.z
				-- How far off the middle it looks, whatever layer it's on.
				local near = (mood.eyeZ + 42) / (mood.eyeZ - z)
				local x, y = (role.cx - mood.eyeX) * near, (role.cy - mood.eyeY) * near
				local far = math.abs(x - 45) + 1.5 * math.abs(y - 12)
				if far < least then
					best, least = { x = role.cx, y = role.cy, z = z }, far
				end
			end
		end
	end
	return best
end

-- You landed this many flips perfectly, or took the lead in a race: the background answers.
function LevelView.celebrate(view: LevelView, flips: number)
	Reactions.land(view.mood, flips, pickSpot(view))
end

function LevelView.crashed(view: LevelView)
	Reactions.crashed(view.mood)
end

local function buildSky(view: LevelView)
	local model = Instance.new("Model")
	model.Name = "Sky"
	view.skyMoving = buildPieces(Scenery.sky(Skin.id()), model)
	model.WorldPivot = CFrame.new()
	model.Parent = view.folder
	view.sky = model
end

-- Moving ground: its track pieces in a model whose pivot sits at the world origin, so
-- PivotTo(offset) moves it by the motion offset.
local function buildMover(mover: Track.CompiledMover, index: number, parent: Instance): Model
	local model = Instance.new("Model")
	model.Name = `Mover{index}`
	buildTrack(mover.segments, model, moverColors())
	model.WorldPivot = CFrame.new()
	model.Parent = parent
	return model
end

local CRUMBLE_SEAM = 0.25 -- gap drawn at each end so the planks read as separate pieces

local CHUNK = 2.6 -- studs of plank per chunk, about
local MAX_CHUNKS = 5

-- A plank is built from its chunks, end to end. Sitting still they read as one piece.
local function buildCrumble(c: Types.CrumbleDef, index: number, parent: Instance): CrumbleView
	local folder = Instance.new("Model")
	folder.Name = `Crumble{index}`
	local dx, dy = c.x1 - c.x0, c.y1 - c.y0
	local seam = math.min(CRUMBLE_SEAM, dx * 0.2) / dx
	local slope = math.atan2(dy, dx)
	local v: CrumbleView = {
		def = c,
		chunks = {},
		parts = {},
		base = {},
		crests = {},
		fade = 0,
		heat = 0,
		still = true,
		broken = false,
		grit = 0,
	}
	local n = math.clamp(math.round(dx / CHUNK), 2, MAX_CHUNKS)
	local function noise(i: number, k: number): number
		local s = math.sin(index * 12.9898 + i * 78.233 + k * 37.719) * 43758.5453
		return s - math.floor(s)
	end
	-- Where it splits, as a share of its length: never quite evenly.
	local function split(i: number): number
		local at = i / n
		if i > 0 and i < n then
			at += (noise(i, 1) - 0.5) * 0.5 / n
		end
		return seam + (1 - 2 * seam) * at
	end
	for i = 1, n do
		local a, b = split(i - 1), split(i)
		local model = Instance.new("Model")
		model.Name = `Chunk{i}`
		buildSegment({
			x0 = c.x0 + dx * a,
			y0 = c.y0 + dy * a,
			x1 = c.x0 + dx * b,
			y1 = c.y0 + dy * b,
			slope = slope,
		}, i, model, crumbleColors())
		local at = (a + b) / 2
		-- Turn about the middle of the chunk, a little below the surface.
		local mid = Vector3.new(c.x0 + dx * at, c.y0 + dy * at - 0.8, 0)
		model.WorldPivot = CFrame.new(mid)
		for _, d in model:GetDescendants() do
			if d:IsA("BasePart") then
				local part = d :: BasePart
				table.insert(v.parts, part)
				table.insert(v.base, part.Transparency)
				if string.sub(part.Name, 1, 5) == "Crest" then
					table.insert(v.crests, part)
				end
			end
		end
		model.Parent = folder
		v.chunks[i] = {
			model = model,
			mid = mid,
			spin = (if noise(i, 2) > 0.5 then 1 else -1) * (0.8 + 2.2 * noise(i, 3)),
			drift = (at - 0.5) * 7 + (noise(i, 4) - 0.5) * 4,
			late = 0.09 * noise(i, 5),
		}
	end
	folder.Parent = parent
	return v
end

local function setFade(v: CrumbleView, fade: number)
	if math.abs(fade - v.fade) < 0.01 then
		return
	end
	v.fade = fade
	for j, p in v.parts do
		local b = v.base[j]
		p.Transparency = b + (1 - b) * fade
	end
end

local function setHeat(v: CrumbleView, heat: number)
	if math.abs(heat - v.heat) < 0.03 then
		return
	end
	v.heat = heat
	local color = World.colors.crumbleCrest:Lerp(Color3.new(1, 1, 1), heat)
	for _, p in v.crests do
		p.Color = color
	end
end

local function rest(v: CrumbleView)
	for _, c in v.chunks do
		c.model:PivotTo(CFrame.new(c.mid))
	end
	setHeat(v, 0)
	setFade(v, 0)
end

local CRUMBLE_FALL = 0.75 -- seconds the falling chunks are drawn
local CRUMBLE_GROW = 0.4 -- seconds before it's back, it starts to show faintly
local GRIT_EVERY = 0.05

-- Crack apart and heat up while it's about to go, break into chunks that tumble away, then
-- draw back together before it returns. Purely visual: the sim decides when it's solid.
local function poseCrumble(v: CrumbleView, touch: number?, simTime: number)
	if not touch then
		if not v.still then
			v.still = true
			v.broken = false
			rest(v)
		end
		return
	end
	v.still = false
	local def = v.def
	local age = simTime * Config.TICK_RATE - touch
	if age < Track.CRUMBLE_DELAY then
		v.broken = false
		local k = math.max(0, age / Track.CRUMBLE_DELAY) -- worse as it gets closer
		local half = (def.x0 + def.x1) / 2
		for i, c in v.chunks do
			local jy = math.sin(age * 2.3 + i * 2.1) * 0.07 * k
			-- The chunks ease apart, so dark cracks open between them.
			local apart = (c.mid.X - half) * 0.035 * k
			c.model:PivotTo(
				CFrame.new(c.mid + Vector3.new(apart, jy - 0.12 * k * k, 0))
					* CFrame.Angles(0, 0, math.sin(age * 1.7 + i * 1.3) * 0.02 * k + c.spin * 0.015 * k * k)
			)
		end
		setHeat(v, 0.75 * k * k)
		setFade(v, 0)
		if simTime - v.grit > GRIT_EVERY or simTime < v.grit then
			v.grit = simTime
			Fx.grit(def.x0, def.y0, def.x1, def.y1)
		end
	elseif age < Track.CRUMBLE_BACK then
		local fall = (age - Track.CRUMBLE_DELAY) / Config.TICK_RATE
		local left = (Track.CRUMBLE_BACK - age) / Config.TICK_RATE
		if not v.broken then
			v.broken = true
			if fall < 0.1 then -- not when a run is joined or rewound part way through
				Fx.crumble(def.x0, def.y0, def.x1, def.y1)
			end
		end
		if fall < CRUMBLE_FALL then
			for _, c in v.chunks do
				local t = math.max(0, fall - c.late)
				c.model:PivotTo(
					CFrame.new(c.mid + Vector3.new(c.drift * t, -0.12 - 0.5 * 70 * t * t, 0))
						* CFrame.Angles(0, 0, c.spin * (0.015 + t))
				)
			end
			setHeat(v, 0.75 * math.max(0, 1 - fall / 0.2))
			-- Solid as they drop, gone at the end.
			setFade(v, (fall / CRUMBLE_FALL) ^ 2)
		elseif left < CRUMBLE_GROW then
			local away = left / CRUMBLE_GROW
			local half = (def.x0 + def.x1) / 2
			for _, c in v.chunks do
				c.model:PivotTo(CFrame.new(c.mid + Vector3.new((c.mid.X - half) * 0.12 * away, -0.8 * away * away, 0)))
			end
			setHeat(v, 0)
			setFade(v, 0.5 + 0.5 * away)
		else
			setFade(v, 1)
		end
	elseif v.broken then
		v.broken = false
		rest(v)
	end
end

-- Spinning hazards, built around their own centre.
local function buildObstacle(o: Types.ObstacleDef, index: number, parent: Instance): Model
	local model = Instance.new("Model")
	model.Name = `Hazard{index}`
	local color = if o.kind == "bar" then World.colors.spinBar elseif o.spin or o.motion then World.colors.hazardMoving else World.colors.spike
	local art = if o.kind == "saw" then LevelArt.saw(o.hx, o.spin or 0) else LevelArt.spikedBox(o.hx, o.hy, o.kind == "bar")
	buildArts(art, CFrame.identity, shades(color), "Hazard", model)
	model.WorldPivot = CFrame.new()
	local cx, cy, angle = Track.obstaclePose(o, 0)
	model:PivotTo(CFrame.new(cx, cy, 0) * CFrame.Angles(0, 0, angle))
	model.Parent = parent
	return model
end

-- The point an orbiting hazard circles, and a faint dotted path so you can read where
-- it will go. Neither moves or hurts, so they sit behind the hazard.
local function buildOrbit(o: Types.ObstacleDef, orbit: Types.Orbit, parent: Instance)
	local hub = basePart({
		name = "OrbitPoint",
		size = Vector3.new(0.6, 1.2, 1.2),
		cframe = CFrame.new(o.x, o.y, 0.8) * CFrame.Angles(0, math.pi / 2, 0),
		color = World.colors.spinBar,
		parent = parent,
	})
	hub.Shape = Enum.PartType.Cylinder
	hub.Transparency = 0.3
	local dots = math.floor(orbit.r * 5)
	for i = 1, dots do
		local a = math.pi * 2 * i / dots
		local dot = basePart({
			name = "OrbitDot",
			size = Vector3.new(0.3, 0.3, 0.3),
			cframe = CFrame.new(o.x + orbit.r * math.cos(a), o.y + orbit.r * math.sin(a), 0.8),
			color = World.colors.spinBar,
			parent = parent,
		})
		dot.Transparency = 0.55
	end
end

-- One teal chevron pointing `angle` radians round from right.
local function buildChevron(name: string, x: number, y: number, angle: number, size: number, parent: Instance)
	local at = CFrame.new(x, y, 0.5) * CFrame.Angles(0, 0, angle)
	for side = -1, 1, 2 do
		local bar = basePart({
			name = name,
			size = Vector3.new(1.3 * size, 0.3 * size, 0.3),
			cframe = at * CFrame.new(0, side * 0.4 * size, 0) * CFrame.Angles(0, 0, -side * math.rad(45)),
			color = World.colors.giver,
			parent = parent,
		})
		bar.Transparency = 0.2
	end
end

-- Phase-jump mark: three teal chevrons on the track pointing the way.
local function buildBoostMark(level: Track.CompiledLevel, x: number, parent: Instance)
	for i = 0, 2 do
		local cx = x + i * 2.2
		local gy = (Track.heightAt(level, cx) or 0) + 1.6
		buildChevron("PhaseJumpMark", cx, gy, 0, 1, parent)
	end
end

-- Rotating square or triangle. Rideable ones use the moving-ground colour; spiked ones the
-- moving-hazard colour with teeth on every side.
local function buildRotor(r: Types.RotorDef, index: number, parent: Instance): Model
	local model = Instance.new("Model")
	model.Name = `Rotor{index}`
	local colors = if r.spiked then shades(World.colors.hazardMoving) else shades(World.colors.mover, World.colors.moverCrest)
	local art = LevelArt.rotor(r.sides, r.radius, r.spiked == true, RIM_THICKNESS, CREST, TRACK_DEPTH)
	buildArts(art, CFrame.identity, colors, "Rotor", model)
	model.WorldPivot = CFrame.new()
	model:PivotTo(CFrame.new(r.x, r.y, 0) * CFrame.Angles(0, 0, r.angle or 0))
	model.Parent = parent
	return model
end

-- Spinning disc, built round its centre so it can be turned as a whole.
local function buildCircle(c: Types.CircleDef, index: number, parent: Instance): Model
	local model = Instance.new("Model")
	model.Name = `Disc{index}`
	buildArts(LevelArt.disc(c.r, RIM_THICKNESS, CREST), CFrame.identity, shades(World.colors.mover, World.colors.moverCrest), "Disc", model)
	model.WorldPivot = CFrame.new()
	model:PivotTo(CFrame.new(c.x, c.y, 0))
	model.Parent = parent
	return model
end

-- Anti-gravity zone: a faint violet box with a thin outline, behind the track. Lifting
-- zones get rows of up chevrons, heavy ones down chevrons, floaty ones short dashes.
local ZONE_LINE = 0.12
local function buildZone(z: Types.ZoneDef, parent: Instance)
	local w, h = z.x1 - z.x0, z.y1 - z.y0
	local cx, cy = (z.x0 + z.x1) / 2, (z.y0 + z.y1) / 2
	local back = -TRACK_DEPTH / 2 - 1
	local fill = basePart({
		name = "ZoneFill",
		size = Vector3.new(w, h, 0.1),
		cframe = CFrame.new(cx, cy, back - 0.2),
		color = World.colors.zoneGlow,
		parent = parent,
	})
	fill.Material = Enum.Material.SmoothPlastic
	fill.Transparency = 0.9
	for _, e in {
		{ cx, z.y0, w, ZONE_LINE },
		{ cx, z.y1, w, ZONE_LINE },
		{ z.x0, cy, ZONE_LINE, h },
		{ z.x1, cy, ZONE_LINE, h },
	} do
		local line = basePart({
			name = "ZoneEdge",
			size = Vector3.new(e[3], e[4], 0.1),
			cframe = CFrame.new(e[1], e[2], back),
			color = World.colors.zone,
			parent = parent,
		})
		line.Transparency = 0.45
	end
	-- Which way the chevrons point: up, down, or 0 for dashes.
	local pull = if z.gravity < 0 then 1 elseif z.gravity > 1 then -1 else 0
	for gy = z.y0 + 8, z.y1 - 6, 14 do
		for gx = z.x0 + 10, z.x1 - 8, 18 do
			local x = gx + (if math.floor((gy - z.y0) / 14) % 2 == 0 then 0 else 9)
			if x < z.x1 - 6 then
				if pull ~= 0 then
					for side = -1, 1, 2 do
						local arm = basePart({
							name = "ZoneMark",
							size = Vector3.new(2.2, ZONE_LINE, 0.1),
							cframe = CFrame.new(x + side * 0.85, gy, back) * CFrame.Angles(0, 0, -side * pull * math.rad(40)),
							color = World.colors.zone,
							parent = parent,
						})
						arm.Transparency = 0.6
					end
				else
					local dash = basePart({
						name = "ZoneMark",
						size = Vector3.new(2.4, ZONE_LINE, 0.1),
						cframe = CFrame.new(x, gy, back),
						color = World.colors.zone,
						parent = parent,
					})
					dash.Transparency = 0.7
				end
			end
		end
	end
end

-- Spike floor along the bottom of a pit.
local function buildPit(pit: { x0: number, x1: number, y: number }, parent: Instance)
	buildArts(LevelArt.pit(pit.x1 - pit.x0, TRACK_DEPTH), CFrame.new(pit.x0, pit.y, 0), shades(World.colors.spike), "Pit", parent)
end

local TILE = 100
local BEHIND = 250 -- studs of level kept built behind the camera
local AHEAD = 320 -- and ahead of it
-- Closer to the camera than this a tile is finished at once; further out it's built a bit
-- every frame, for at most this many seconds of it.
local NEAR = 190
local BUILD_TIME = 0.0015
local SCENERY_BATCH = 8 -- background pieces built in one go

-- Things that roam the whole level (the Chase's saw) don't belong to one strip. They go in
-- this tile, which is always built.
local ROAMING = -1000000

local function tileOf(x: number): number
	return math.floor(x / TILE)
end

-- Remember that `map[index]` was built in `tile`, so it is forgotten when the tile goes.
local function track<T>(tile: Tile, map: { [number]: T }, index: number, inst: T)
	map[index] = inst
	table.insert(tile.forget, function()
		map[index] = nil
	end)
end

local function makeGadget(pieces: { LevelArt.Piece }, where: CFrame, color: Color3, name: string, parent: Instance): { BasePart }
	return buildArts(pieces, where, shades(color, World.colors.crest), name, parent)
end

-- Gadget `index` just did something to the bike.
function LevelView.gadgetHit(view: LevelView, index: number)
	local g = view.gadgets[index]
	if g then
		g.hit()
	end
end

-- Work out what goes in each tile (nothing is built until the camera gets near).
local function addBuilders(view: LevelView)
	local level = view.level
	local def = level.def
	local function at(x: number, b: Builder)
		local t = tileOf(x)
		view.endTile = math.max(view.endTile, t)
		local list = view.builders[t]
		if list then
			table.insert(list, b)
		else
			view.builders[t] = { b }
		end
	end

	for i, seg in level.segments do
		at((seg.x0 + seg.x1) / 2, function(tile)
			buildSegment(seg, i, tile.folder, staticColors(), level.segments[i - 1])
		end)
	end
	for i, m in level.movers do
		at((m.minX + m.maxX) / 2, function(tile)
			track(tile, view.movers, i, buildMover(m, i, tile.folder))
		end)
	end
	for i, c in def.crumbles or {} do
		at((c.x0 + c.x1) / 2, function(tile)
			track(tile, view.crumbles, i, buildCrumble(c, i, tile.folder))
		end)
	end
	for i, g in def.gadgets or {} do
		local x = if g.kind == "chaser" then ROAMING * TILE elseif g.kind == "bouncer" or g.kind == "booster" then (g.x0 + g.x1) / 2 else g.x
		at(x, function(tile)
			track(tile, view.gadgets, i, GadgetView.build(g, i, tile.folder, makeGadget))
		end)
	end
	for i, o in def.obstacles or {} do
		local roams = o.motion ~= nil and math.abs(o.motion.dx) > TILE
		at(if roams then ROAMING * TILE else o.x, function(tile)
			track(tile, view.obstacles, i, buildObstacle(o, i, tile.folder))
			if o.orbit then
				buildOrbit(o, o.orbit, tile.folder)
			end
		end)
	end
	for i, sp in def.spikes do
		at(sp.x, function(tile)
			buildSpike(sp, i, tile.folder)
		end)
	end
	for i, g in def.givers do
		at(g.x, function(tile)
			track(tile, view.givers, i, buildPickup(LevelArt.giver(), LevelArt.giverRing(), g, World.colors.giver, `PhaseBlock{i}`, tile.folder))
		end)
	end
	for _, bx in def.boosts or {} do
		at(bx, function(tile)
			buildBoostMark(level, bx, tile.folder)
		end)
	end
	for _, a in def.arrows or {} do
		at(a.x, function(tile)
			buildChevron("WayMark", a.x, a.y, a.angle, 2, tile.folder)
		end)
	end
	for _, c in def.cues or {} do
		at((c.x0 + c.x1) / 2, function(tile)
			LessonView.cue(level, c, tile.folder)
		end)
	end
	for _, d in def.poses or {} do
		at(d.x, function(tile)
			LessonView.pose(d, tile.folder)
		end)
	end
	for i, r in def.rotors or {} do
		at(r.x, function(tile)
			track(tile, view.rotors, i, buildRotor(r, i, tile.folder))
		end)
	end
	for i, c in def.circles or {} do
		at(c.x, function(tile)
			track(tile, view.circles, i, buildCircle(c, i, tile.folder))
		end)
	end
	for _, pit in def.pits or {} do
		at((pit.x0 + pit.x1) / 2, function(tile)
			buildPit(pit, tile.folder)
		end)
	end
	for _, z in def.zones or {} do
		at((z.x0 + z.x1) / 2, function(tile)
			buildZone(z, tile.folder)
		end)
	end
	for _, l in def.loops or {} do
		at(l.x, function(tile)
			buildLoop(l, tile.folder)
		end)
	end
	for _, c in level.curves do
		at((c.minX + c.maxX) / 2, function(tile)
			buildCurve(c, tile.folder)
		end)
	end
	for i, sh in def.shards or {} do
		at(sh.x, function(tile)
			track(tile, view.shards, i, buildPickup(LevelArt.shard(), {}, sh, World.colors.shard, `Shard{i}`, tile.folder))
		end)
	end
	if def.finishX < math.huge then
		at(def.finishX, function(tile)
			buildFinish(level, tile.folder)
		end)
	end
	-- Scenery along the whole course, a tile at a time.
	local segs = level.segments
	for t = tileOf(segs[1].x0 - 200), tileOf(segs[#segs].x1 + 200) do
		at(t * TILE, function(tile)
			if Graphics.isLow() then
				return
			end
			local pieces = Scenery.tile(Skin.id(), t, t * TILE, (t + 1) * TILE, function(x)
				return groundNear(level, x)
			end)
			-- A handful at a time, so one tile's scenery can be spread over a few frames.
			local moving: { MovingPiece } = {}
			track(tile, view.scenery, t, moving)
			for from = 1, #pieces, SCENERY_BATCH do
				table.insert(tile.todo, function()
					local batch = table.move(pieces, from, math.min(from + SCENERY_BATCH - 1, #pieces), 1, {})
					for _, m in buildPieces(batch, tile.folder) do
						table.insert(moving, m)
					end
				end)
			end
		end)
	end
end

local function buildBoards(view: LevelView)
	for _, b in view.boards do
		b.part:Destroy()
	end
	table.clear(view.boards)
	for _, d in view.level.def.lessons or {} do
		table.insert(view.boards, LessonView.board(d, view.folder))
	end
end

-- Out of the way while something else is explained on screen.
function LevelView.showBoards(view: LevelView, on: boolean)
	for _, b in view.boards do
		local gui = b.part:FindFirstChildOfClass("SurfaceGui") :: SurfaceGui?
		if gui then
			gui.Enabled = on
		end
	end
end

function LevelView.build(level: Track.CompiledLevel): LevelView
	local folder = Instance.new("Folder")
	folder.Name = "Level"
	local view: LevelView = {
		folder = folder,
		backdrop = sheet("Backdrop", folder),
		mists = buildMists(folder),
		sky = Instance.new("Model"),
		skyMoving = {},
		mood = Reactions.new(Skin.id()),
		moodAt = os.clock(),
		blocks = {},
		discs = {},
		blocksUsed = 0,
		discsUsed = 0,
		scenery = {},
		level = level,
		builders = {},
		tiles = {},
		firstTile = nil,
		lastTile = nil,
		endTile = -math.huge,
		givers = {},
		movers = {},
		obstacles = {},
		shards = {},
		rotors = {},
		circles = {},
		crumbles = {},
		gadgets = {},
		boards = {},
		banked = {},
	}
	addBuilders(view)
	buildBoards(view)
	paintBackdrop(view.backdrop, view.mists)
	buildSky(view)
	folder.Parent = workspace
	return view
end

function LevelView.destroy(view: LevelView)
	view.folder:Destroy()
end

local function dropTile(view: LevelView, t: number)
	local tile = view.tiles[t]
	if not tile then
		return
	end
	view.tiles[t] = nil
	for _, forget in tile.forget do
		forget()
	end
	tile.folder:Destroy()
end

local function makeTile(view: LevelView, t: number)
	local builders = view.builders[t]
	if view.tiles[t] or not builders then
		return
	end
	local folder = Instance.new("Folder")
	folder.Name = `Tile{t}`
	folder.Parent = view.folder
	view.tiles[t] = { folder = folder, forget = {}, todo = table.clone(builders), done = 0 }
end

-- Build what is still missing from tile `t`, until os.clock() reaches `untilTime`.
local function work(view: LevelView, t: number, untilTime: number)
	local tile = view.tiles[t]
	while tile and tile.done < #tile.todo and os.clock() < untilTime do
		tile.done += 1
		tile.todo[tile.done](tile) -- may add more to do
	end
end

-- The level grew (infinite mode added a page): work the tiles out again and rebuild
-- the ones at the old end, which may have gained pieces.
function LevelView.refresh(view: LevelView, level: Track.CompiledLevel)
	local oldEnd = view.endTile
	view.level = level
	table.clear(view.builders)
	view.endTile = -math.huge
	addBuilders(view)
	for t in view.tiles do
		if t >= oldEnd - 2 then
			dropTile(view, t)
		end
	end
	view.firstTile, view.lastTile = nil, nil -- the next update builds them again
end

-- The skin changed: paint the sky and build everything again in its colours. The tiles
-- come back on the next update.
function LevelView.repaint(view: LevelView)
	for t in view.tiles do
		dropTile(view, t)
	end
	view.firstTile, view.lastTile = nil, nil
	-- Built again because low graphics may have been switched too.
	for _, p in view.mists do
		p:Destroy()
	end
	view.mists = buildMists(view.folder)
	paintBackdrop(view.backdrop, view.mists)
	view.sky:Destroy()
	buildSky(view)
	view.mood = Reactions.new(Skin.id())
	buildBoards(view)
end

-- Start the tiles around the camera and drop the ones it has left behind.
local function pickTiles(view: LevelView, first: number, last: number)
	if first == view.firstTile and last == view.lastTile then
		return
	end
	for t in view.tiles do
		if t ~= ROAMING and (t < first or t > last) then
			dropTile(view, t)
		end
	end
	for t = first, last do
		makeTile(view, t)
	end
	makeTile(view, ROAMING)
	view.firstTile, view.lastTile = first, last
end

local function stream(view: LevelView, cameraX: number)
	local first, last = tileOf(cameraX - BEHIND), tileOf(cameraX + AHEAD)
	pickTiles(view, first, last)
	work(view, ROAMING, math.huge)
	local nearFirst, nearLast = tileOf(cameraX - NEAR), tileOf(cameraX + NEAR)
	for t = nearFirst, nearLast do
		work(view, t, math.huge)
	end
	local untilTime = os.clock() + BUILD_TIME
	for t = nearLast + 1, last do
		work(view, t, untilTime)
	end
	for t = first, nearFirst - 1 do
		work(view, t, untilTime)
	end
end

-- `simTime` is the run time the bike is drawn at, so moving pieces line up with the
-- simulation exactly.
function LevelView.update(
	view: LevelView,
	state: Types.BikeState?,
	level: Track.CompiledLevel,
	cameraX: number,
	cameraY: number,
	simTime: number
)
	stream(view, cameraX)
	local eye = workspace.CurrentCamera.CFrame.Position
	-- Is something this big at `x` in view? Half the view is no wider than it is far away, even
	-- on the widest phone; half as much again covers hits that widen it for a moment. What
	-- isn't in view gets put in its place when it comes in.
	local function seen(x: number, size: number): boolean
		return math.abs(x - eye.X) < 1.5 * eye.Z + size
	end
	for i, model in view.movers do
		local ox, oy = Track.motionOffset(level.movers[i].def.motion, simTime)
		model:PivotTo(CFrame.new(ox, oy, 0))
	end
	local obstacles = level.def.obstacles
	if obstacles then
		for i, model in view.obstacles do
			local cx, cy, angle = Track.obstaclePose(obstacles[i], simTime)
			if seen(cx, math.max(obstacles[i].hx, obstacles[i].hy) * 1.5 + 2) then
				model:PivotTo(CFrame.new(cx, cy, 0) * CFrame.Angles(0, 0, angle))
			end
		end
	end
	local rotorDefs = level.def.rotors
	if rotorDefs then
		for i, model in view.rotors do
			local r = rotorDefs[i]
			local ox, oy = Track.motionOffset(r.motion, simTime)
			if seen(r.x + ox, r.radius + 2) then
				model:PivotTo(CFrame.new(r.x + ox, r.y + oy, 0) * CFrame.Angles(0, 0, (r.angle or 0) + r.spin * simTime))
			end
		end
	end
	local circleDefs = level.def.circles
	if circleDefs then
		for i, model in view.circles do
			local cx, cy, angle = Track.circlePose(circleDefs[i], simTime)
			if seen(cx, circleDefs[i].r + 2) then
				model:PivotTo(CFrame.new(cx, cy, 0) * CFrame.Angles(0, 0, angle))
			end
		end
	end
	local crumbled = if state then state.crumbled else nil
	for i, v in view.crumbles do
		poseCrumble(v, Track.crumbleTouch(crumbled, i), simTime)
	end
	for _, g in view.gadgets do
		if seen(g.x, g.size) then
			g.update(level, state, simTime)
		end
	end
	local t = os.clock()
	-- Shards sway and glitter; ones picked up this run vanish, ones banked before are faint.
	for i, v in view.shards do
		local taken = state ~= nil and table.find(state.shards, i) ~= nil
		local sh = (level.def.shards :: { Types.Vec2 })[i]
		if seen(sh.x, 4) then
			local at = CFrame.new(sh.x, sh.y + math.sin(t * 2.5 + i) * 0.25, 0) * CFrame.Angles(0, 0, 0.2 + math.sin(t * 1.7 + i) * 0.12)
			posePickup(v, at, 0, t + i, if taken then 1 elseif table.find(view.banked, i) then 0.8 else 0)
		end
	end
	for i, v in view.givers do
		local used = state ~= nil and table.find(state.usedGivers, i) ~= nil
		local g = level.def.givers[i]
		if seen(g.x, 4) then
			posePickup(v, CFrame.new(g.x, g.y + math.sin(t * 3 + i) * 0.3, 0), t * 1.6, t + i, if used then 1 else 0)
		end
	end
	for _, b in view.boards do
		LessonView.update(b, cameraX, cameraY, t)
	end
	-- The sheets are large but finite; keep them in front of the camera.
	view.backdrop.CFrame = CFrame.new(cameraX, cameraY, Scenery.BACKDROP)
	for i, p in view.mists do
		p.CFrame = CFrame.new(cameraX, cameraY, Scenery.MISTS[i].z)
	end
	local middle = CFrame.new(cameraX, cameraY, 0)
	view.sky:PivotTo(middle)
	-- With Reduced Motion or low graphics on the background stands still.
	local still = GuiService.ReducedMotionEnabled or Graphics.isLow()
	-- Nor does it answer what you do.
	local mood = if still then nil else view.mood
	if mood then
		Reactions.step(mood, t - view.moodAt, {
			chain = if state and state.status == "running" then BikeSim.displayChain(state) else 0,
			phasing = state ~= nil and state.status == "running" and state.phaseTime > 0,
			finished = state ~= nil and state.status == "finished",
			eyeX = cameraX,
			eyeY = cameraY,
			eyeZ = eye.Z,
			bikeX = if state then state.x else cameraX,
			bikeY = if state then state.y else cameraY,
			bikeVy = if state then state.vy else 0,
		})
	end
	view.moodAt = t
	poseScenery(view.skyMoving, if still then 0 else t, middle, nil, mood)
	for _, moving in view.scenery do
		poseScenery(moving, if still then 0 else t, CFrame.identity, eye, mood)
	end
	drawShow(view, mood ~= nil)
end

return LevelView
