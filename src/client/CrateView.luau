--!strict
-- The loot box itself: a steel frame with cut corners round four panes of dark glass, and
-- a crystal glowing inside. Taps crack the glass, and at the end it flies apart along
-- those same cracks (shared/Shatter) while the frame falls open.
-- Draws poses; where things are at each moment comes from shared/BoxShow. Used by the
-- opening (client/BoxOpening) and for the small box on the shop's button (client/ShopUi).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BoxShow = require(ReplicatedStorage.Shared.BoxShow)
local Shatter = require(ReplicatedStorage.Shared.Shatter)
local Triangle = require("./Triangle")

local CrateView = {}

local WHITE = Color3.new(1, 1, 1)
local STEEL = Color3.fromRGB(66, 76, 94)
local BRIGHT = Color3.fromRGB(128, 143, 164) -- bevels and corners, where the light catches
local DARK = Color3.fromRGB(28, 33, 44)
local GLASS = Color3.fromRGB(16, 24, 36)

-- Studs: across, wall height, and how much is cut off each corner.
local W, H, CUT = 4, 2.7, 0.58
CrateView.WIDTH = W
CrateView.HEIGHT = H
local FLAT = W - 2 * CUT -- the straight part of a side
local SLANT = CUT * math.sqrt(2) -- the cut corner's own width
-- The panes, and the middle of one above the bottom edge.
local PANE_W, PANE_H, PANE_Y = 2.3, 1.72, 1.38
local PANE_Z = -0.12
local PIECES = 12 -- per pane
local PIXELS = 100 -- per stud, for shared/Shatter
local CLEAR = 0.84 -- how see-through the glass is before it lights up
local SHARD_THICK = 0.03
local CRYSTAL = 1.4

type Tone = "steel" | "light" | "glass" | "sweep"

type Piece = {
	part: BasePart,
	size: Vector3,
	at: Vector3, -- from its group's pivot (a wall's bottom edge, the lid's underside)
	turn: CFrame,
	even: boolean, -- leans, so it stretches evenly in every direction
	tone: Tone,
}

type CrackLine = { part: Part, from: Vector2, to: Vector2, start: number, stop: number, thick: number }

type Shard = {
	shard: Shatter.Shard,
	parts: { { part: BasePart, offset: CFrame } },
}

export type Crate = {
	walls: { { Piece } },
	lid: { Piece },
	floor: { Piece },
	cracks: { { CrackLine } }, -- per wall
	breaks: { Shatter.Break },
	shards: { { Shard } }?, -- per wall; made just before the burst
	home: Instance,
	crystal: { Part }, -- white heart first, then two shells
	haze: Part, -- lit air inside
	spill: Part, -- light under the lid
	cracked: number, -- what the crack lines show now
	broken: boolean,
}

export type Pose = {
	base: CFrame, -- the middle of the floor
	wide: number,
	tall: number,
	gap: number,
	lidTilt: number,
	time: number,
	light: Color3,
	glow: number, -- 0 dark .. 1 blazing
	cracks: number, -- 0 whole glass .. 1 cracked all over
}

local function newPart(parent: Instance, class: string, size: Vector3, color: Color3, neon: boolean): Part
	local p = Instance.new(class :: any) :: Part
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Size = size
	p.Color = color
	p.Material = if neon then Enum.Material.Neon else Enum.Material.SmoothPlastic
	p.Parent = parent
	return p
end

local NONE = CFrame.new()
local DIAMOND = CFrame.Angles(0, 0, math.pi / 4)

-- `fine` leaves out the small stuff when false, for the little box on a button.
function CrateView.new(parent: Instance, fine: boolean): Crate
	local function add(list: { Piece }, tone: Tone, color: Color3, size: Vector3, at: Vector3, turn: CFrame?, even: boolean?)
		local p = newPart(parent, "Part", size, color, tone == "light" or tone == "sweep")
		if tone == "glass" then
			p.Transparency = CLEAR
		elseif tone == "sweep" then
			p.Transparency = 1
		end
		table.insert(list, { part = p, size = size, at = at, turn = turn or NONE, even = even == true, tone = tone })
	end

	local walls: { { Piece } } = {}
	local cracks: { { CrackLine } } = {}
	local breaks: { Shatter.Break } = {}
	for i = 1, 4 do
		local wall: { Piece } = {}
		-- Rails and stiles round the pane, with a bevel that catches the light.
		local top = PANE_Y + PANE_H / 2
		local bottom = PANE_Y - PANE_H / 2
		add(wall, "steel", STEEL, Vector3.new(FLAT + 0.1, bottom, 0.42), Vector3.new(0, bottom / 2, -0.1))
		add(wall, "steel", STEEL, Vector3.new(FLAT + 0.1, H - top, 0.4), Vector3.new(0, (H + top) / 2, -0.12))
		for _, s in { -1, 1 } do
			local width = (FLAT - PANE_W) / 2
			add(wall, "steel", DARK, Vector3.new(width, PANE_H, 0.3), Vector3.new(s * (FLAT - width) / 2, PANE_Y, -0.16))
			-- Light along the sides of the pane.
			add(wall, "light", WHITE, Vector3.new(0.06, PANE_H, 0.06), Vector3.new(s * (PANE_W / 2 - 0.03), PANE_Y, -0.02))
		end
		for _, s in { -1, 1 } do
			add(wall, "light", WHITE, Vector3.new(PANE_W, 0.06, 0.06), Vector3.new(0, PANE_Y + s * (PANE_H / 2 - 0.03), -0.02))
		end
		add(wall, "steel", BRIGHT, Vector3.new(FLAT + 0.02, 0.2, 0.1), Vector3.new(0, bottom - 0.06, 0.1), CFrame.Angles(-math.pi / 4, 0, 0), true)
		add(wall, "steel", BRIGHT, Vector3.new(FLAT + 0.12, 0.16, 0.5), Vector3.new(0, 0.08, -0.1))
		add(wall, "glass", GLASS, Vector3.new(PANE_W, PANE_H, 0.05), Vector3.new(0, PANE_Y, PANE_Z))
		if fine then
			add(wall, "sweep", WHITE, Vector3.new(0.3, PANE_H - 0.12, 0.02), Vector3.new(0, PANE_Y, PANE_Z + 0.05))
		end

		-- The cut corner to the left of this side: a panel, a lit groove, thick feet and caps.
		local turn = CFrame.Angles(0, -math.pi / 4, 0)
		local function corner(tone: Tone, color: Color3, w: number, h: number, deep: number, y: number, out: number)
			local back = (out - deep / 2) / math.sqrt(2)
			local middle = Vector3.new(-W / 2 + CUT / 2 - back, y, -CUT / 2 + back)
			add(wall, tone, color, Vector3.new(w, h, deep), middle, turn)
		end
		corner("steel", STEEL, SLANT, H, 0.3, H / 2, 0)
		corner("steel", DARK, SLANT * 0.5, H - 1, 0.1, H / 2, 0.03)
		corner("light", WHITE, 0.11, H - 1.25, 0.1, H / 2, 0.06)
		corner("steel", BRIGHT, SLANT + 0.1, 0.5, 0.3, 0.25, 0.1)
		corner("steel", BRIGHT, SLANT + 0.06, 0.3, 0.3, H - 0.15, 0.07)
		walls[i] = wall

		-- How this pane will break. Each is hit in its own spot.
		local lines: { CrackLine } = {}
		if fine then
			local side = if i % 2 == 0 then 1 else -1
			local broken = Shatter.new(i * 3 + 1, PANE_W * PIXELS, PANE_H * PIXELS, side * 28, 12 - i * 9, PIECES)
			breaks[i] = broken
			for _, c in broken.cracks do
				local thick = 0.022 + 0.04 * c.weight
				local p = newPart(parent, "Part", Vector3.new(0.01, thick, 0.02), WHITE, true)
				p.Transparency = 1
				table.insert(lines, {
					part = p,
					from = Vector2.new(c.from.x / PIXELS, -c.from.y / PIXELS),
					to = Vector2.new(c.to.x / PIXELS, -c.to.y / PIXELS),
					start = c.start,
					stop = c.stop,
					thick = thick,
				})
			end
		end
		cracks[i] = lines
	end

	-- The lid: two steps with the same cut corners, a slope between them, a lit seam, a
	-- clasp over each side and a window on top.
	local lid: { Piece } = {}
	local function step(half: number, height: number, y: number, tone: Tone, color: Color3)
		local straight = 2 * (half - CUT)
		add(lid, tone, color, Vector3.new(2 * half, height, straight), Vector3.new(0, y, 0))
		add(lid, tone, color, Vector3.new(straight, height - 0.004, 2 * half), Vector3.new(0, y, 0))
		for _, sx in { -1, 1 } do
			for _, sz in { -1, 1 } do
				local middle = half - CUT / 2 - 0.4 / math.sqrt(2)
				local turn = CFrame.Angles(0, sx * sz * math.pi / 4, 0)
				add(lid, tone, color, Vector3.new(SLANT, height - 0.008, 0.8), Vector3.new(sx * middle, y, sz * middle), turn)
			end
		end
	end
	local half = W / 2 + 0.14
	step(half, 0.2, 0.1, "steel", STEEL)
	step(half - 0.06, 0.07, 0.23, "light", WHITE)
	step(half, 0.2, 0.36, "steel", STEEL)
	step(half - 0.32, 0.2, 0.56, "steel", DARK)
	for i = 0, 3 do
		local side = CFrame.Angles(0, i * math.pi / 2, 0)
		local lean = side * CFrame.Angles(-math.pi * 0.27, 0, 0)
		add(lid, "steel", BRIGHT, Vector3.new(2 * (half - CUT) - 0.1, 0.36, 0.1), side * Vector3.new(0, 0.5, half - 0.19), lean, true)
		local cut = CFrame.Angles(0, (i + 0.5) * math.pi / 2, 0)
		local reach = (half - CUT / 2) * math.sqrt(2) - 0.19
		add(lid, "steel", BRIGHT, Vector3.new(SLANT - 0.12, 0.36, 0.1), cut * Vector3.new(0, 0.5, reach), cut * CFrame.Angles(-math.pi * 0.27, 0, 0), true)
		-- Clasp.
		add(lid, "steel", BRIGHT, Vector3.new(0.86, 0.62, 0.14), side * Vector3.new(0, 0.12, half + 0.04), side)
		add(lid, "steel", DARK, Vector3.new(0.7, 0.46, 0.14), side * Vector3.new(0, 0.12, half + 0.06), side)
		add(lid, "light", WHITE, Vector3.new(0.24, 0.24, 0.14), side * Vector3.new(0, 0.12, half + 0.08), side * DIAMOND, true)
	end
	local flat = CFrame.Angles(0, math.pi / 4, 0)
	add(lid, "steel", BRIGHT, Vector3.new(1.9, 0.12, 1.9), Vector3.new(0, 0.68, 0), flat)
	add(lid, "light", WHITE, Vector3.new(1.55, 0.12, 1.55), Vector3.new(0, 0.7, 0), flat)
	add(lid, "steel", DARK, Vector3.new(1.35, 0.12, 1.35), Vector3.new(0, 0.72, 0), flat)
	add(lid, "light", WHITE, Vector3.new(0.6, 0.12, 0.6), Vector3.new(0, 0.74, 0), flat)

	local floor: { Piece } = {}
	add(floor, "steel", DARK, Vector3.new(W - 0.5, 0.2, W - 0.5), Vector3.new(0, 0.12, 0))

	local crystal = {}
	for i = 1, 3 do
		crystal[i] = newPart(parent, "Part", Vector3.new(1, 1, 1), WHITE, true)
		crystal[i].Transparency = if i == 1 then 0 else 0.6
	end
	local haze = newPart(parent, "Part", Vector3.new(1, 1, 1), WHITE, true)
	haze.Transparency = 1
	return {
		walls = walls,
		lid = lid,
		floor = floor,
		cracks = cracks,
		breaks = breaks,
		shards = nil,
		home = parent,
		crystal = crystal,
		haze = haze,
		spill = newPart(parent, "Part", Vector3.new(0.01, 0.01, 0.01), WHITE, true),
		cracked = 0,
		broken = false,
	}
end

-- Pose one group. `wide` and `tall` squash it; `size` shrinks it away.
local function pose(list: { Piece }, pivot: CFrame, wide: number, tall: number, size: number)
	local even = (wide + tall) / 2
	for _, p in list do
		local s, at = p.size, p.at
		if p.even then
			p.part.Size = s * (even * size)
		else
			p.part.Size = Vector3.new(s.X * wide, s.Y * tall, s.Z * wide) * size
		end
		p.part.CFrame = pivot * CFrame.new(Vector3.new(at.X * wide, at.Y * tall, at.Z * wide) * size) * p.turn
	end
end

local function wallPivot(base: CFrame, i: number, wide: number, out: number): CFrame
	return base * CFrame.Angles(0, (i - 1) * math.pi / 2, 0) * CFrame.new(0, 0, W / 2 * wide + out)
end

local function light(list: { Piece }, color: Color3)
	for _, p in list do
		if p.tone == "light" then
			p.part.Color = color
		end
	end
end

local function drawCracks(crate: Crate, p: Pose)
	local show = p.cracks
	if show <= 0 and crate.cracked <= 0 then
		return
	end
	crate.cracked = show
	local color = p.light:Lerp(WHITE, 0.55)
	for i, lines in crate.cracks do
		local pivot = wallPivot(p.base, i, p.wide, 0)
		for _, c in lines do
			local grown = math.clamp((show - c.start) / (c.stop - c.start), 0, 1)
			if grown <= 0 then
				c.part.Transparency = 1
				continue
			end
			local d = (c.to - c.from) * grown
			local middle = c.from + d / 2
			c.part.Transparency = 0
			c.part.Color = color
			c.part.Size = Vector3.new(d.Magnitude * p.wide + c.thick / 2, c.thick, 0.02)
			c.part.CFrame = pivot
				* CFrame.new(middle.X * p.wide, (PANE_Y + middle.Y) * p.tall, PANE_Z + 0.04)
				* CFrame.Angles(0, 0, math.atan2(d.Y * p.tall, d.X * p.wide))
		end
	end
end

-- The whole box, before it bursts.
function CrateView.place(crate: Crate, p: Pose)
	local lit = p.light:Lerp(WHITE, 0.1 + 0.5 * p.glow * p.glow)
	local edge = lit:Lerp(DARK, 0.4 * (1 - math.min(1, p.glow * 1.4)))
	for i, wall in crate.walls do
		pose(wall, wallPivot(p.base, i, p.wide, 0), p.wide, p.tall, 1)
		light(wall, edge)
		for _, q in wall do
			if q.tone == "glass" then
				q.part.Color = GLASS:Lerp(p.light, 0.3 * p.glow)
				q.part.Transparency = CLEAR + 0.06 * p.glow
			elseif q.tone == "sweep" then
				-- Every few seconds a reflection runs across the glass.
				local u = ((p.time + i * 0.35) % 3.2) / 0.7
				local inside = PANE_W / 2 - q.size.X / 2
				q.part.Transparency = if u < 1 then 1 - 0.3 * math.sin(u * math.pi) else 1
				q.part.CFrame *= CFrame.new((2 * math.min(u, 1) - 1) * inside * p.wide, 0, 0)
			end
		end
	end
	pose(crate.floor, p.base, p.wide, p.tall, 1)
	pose(crate.lid, p.base * CFrame.new(0, H * p.tall + p.gap, 0) * CFrame.Angles(0, 0, p.lidTilt), p.wide, p.tall, 1)
	light(crate.lid, edge)
	drawCracks(crate, p)

	-- The crystal turns faster and swells as the light grows.
	local size = CRYSTAL * (0.8 + 0.45 * p.glow) * (1 + 0.05 * math.sin(p.time * 5))
	local at = p.base * CFrame.new(0, (PANE_Y - 0.1) * p.tall + 0.06 * math.sin(p.time * 1.7), 0)
	for i, c in crate.crystal do
		local turn = p.time * (if i == 2 then 1.1 else -0.8)
		local scale = if i == 1 then 0.78 else 1
		c.Size = Vector3.new(scale, scale, scale) * size
		c.CFrame = at * CFrame.Angles(0.6155, turn, math.pi / 4) * CFrame.Angles(turn * 0.7, i, 0)
		c.Color = if i == 1 then WHITE else p.light:Lerp(WHITE, 0.25)
	end
	local tall = H * p.tall - 0.3
	crate.haze.Size = Vector3.new((W - 0.9) * p.wide, tall, (W - 0.9) * p.wide)
	crate.haze.CFrame = p.base * CFrame.new(0, tall / 2 + 0.2, 0)
	crate.haze.Color = p.light
	crate.haze.Transparency = 1 - 0.2 * p.glow
	-- Fills the gap when the lid pops up.
	local spill = math.max(0.02, p.gap * 0.85)
	crate.spill.Size = Vector3.new((W - 0.9) * p.wide, spill, (W - 0.9) * p.wide)
	crate.spill.CFrame = p.base * CFrame.new(0, H * p.tall + spill / 2 - 0.02, 0)
	crate.spill.Color = lit:Lerp(WHITE, 0.35)
end

-- Make the flying glass ahead of time, so the burst itself doesn't stutter.
function CrateView.prepare(crate: Crate)
	if crate.shards then
		return
	end
	local all: { { Shard } } = {}
	for i, broken in crate.breaks do
		local list: { Shard } = {}
		for _, s in broken.shards do
			local parts = {}
			local corners: { Vector3 } = {}
			for k, c in s.points do
				corners[k] = Vector3.new(c.x / PIXELS, -c.y / PIXELS, 0)
			end
			for k = 2, #corners - 1 do
				local one = newPart(crate.home, "WedgePart", Vector3.new(1, 1, 1), WHITE, true)
				local two = newPart(crate.home, "WedgePart", Vector3.new(1, 1, 1), WHITE, true)
				one.Transparency, two.Transparency = 1, 1
				local atOne, atTwo = Triangle.fit(one, two, corners[1], corners[k], corners[k + 1], SHARD_THICK)
				if atOne and atTwo then
					table.insert(parts, { part = one :: BasePart, offset = atOne })
					table.insert(parts, { part = two :: BasePart, offset = atTwo })
				else
					one:Destroy()
					two:Destroy()
				end
			end
			table.insert(list, { shard = s, parts = parts })
		end
		all[i] = list
	end
	crate.shards = all
end

-- Everything that isn't glass in flight goes away: light, cracks and whole panes.
local function breakGlass(crate: Crate)
	crate.broken = true
	for _, lines in crate.cracks do
		for _, c in lines do
			c.part.Transparency = 1
		end
	end
	for _, wall in crate.walls do
		for _, q in wall do
			if q.tone == "glass" or q.tone == "sweep" then
				q.part.Transparency = 1
			end
		end
	end
	for _, c in crate.crystal do
		c.Transparency = 1
	end
	for _, q in crate.floor do
		q.part.Transparency = 1 -- or it would hide the prize coming out
	end
	crate.haze.Transparency = 1
	crate.spill.Transparency = 1
end

-- `t` seconds after the burst. `p` is the pose it burst from. False once it has all gone.
function CrateView.burst(crate: Crate, p: Pose, tier: number, t: number): boolean
	if t >= BoxShow.GLASS_GONE then
		return false
	end
	if not crate.broken then
		breakGlass(crate)
	end
	local w = BoxShow.wall(tier, t)
	for i, wall in crate.walls do
		-- Each wall tumbles a little differently, so it doesn't look stamped.
		local own = 1 + 0.12 * ((i * 2) % 3 - 1)
		local pivot = wallPivot(p.base, i, p.wide, w.x * own) * CFrame.new(0, w.y * own, 0)
		pose(wall, pivot * CFrame.Angles(w.turn * own, 0, 0), p.wide, p.tall, math.max(0.001, 1 - w.fade))
		light(wall, p.light)
	end
	local l = BoxShow.lid(tier, t)
	pose(
		crate.lid,
		p.base * CFrame.new(l.x, H * p.tall + l.y, 0) * CFrame.Angles(l.turn * 0.6, l.turn * 0.2, -l.turn),
		p.wide,
		p.tall,
		math.max(0.001, 1 - l.fade)
	)

	local all = crate.shards
	if not all then
		return true
	end
	for i, list in all do
		local pane = wallPivot(p.base, i, p.wide, 0) * CFrame.new(0, PANE_Y * p.tall, PANE_Z)
		for _, s in list do
			local g = BoxShow.glass(tier, s.shard, t)
			-- Flat on, a piece is clear; as it turns it flashes white.
			local at = pane
				* CFrame.new(s.shard.x / PIXELS * p.wide + g.x, -s.shard.y / PIXELS * p.tall + g.y, g.z)
				* CFrame.Angles(g.rx, g.ry, g.rz)
			local n = at.LookVector
			local glint = Shatter.glint(n.X, n.Y, n.Z)
			local color = p.light:Lerp(WHITE, 0.25 + 0.75 * glint)
			local clear = 1 - (0.5 + 0.5 * glint) * (1 - g.fade)
			for _, q in s.parts do
				q.part.CFrame = at * q.offset
				q.part.Color = color
				q.part.Transparency = clear
			end
		end
	end
	return true
end

function CrateView.destroy(crate: Crate)
	for _, list in { crate.walls[1], crate.walls[2], crate.walls[3], crate.walls[4], crate.lid, crate.floor } do
		for _, p in list do
			p.part:Destroy()
		end
	end
	for _, lines in crate.cracks do
		for _, c in lines do
			c.part:Destroy()
		end
	end
	for _, list in crate.shards or {} do
		for _, s in list do
			for _, q in s.parts do
				q.part:Destroy()
			end
		end
	end
	for _, c in crate.crystal do
		c:Destroy()
	end
	crate.haze:Destroy()
	crate.spill:Destroy()
end

return CrateView
