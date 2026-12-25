--!strict
-- Draws strokes of light (shared/Ink) and filled shapes (shared/Paint) with glowing parts.
-- Every frame: `start`, hand `line` (or the whole `pen`) to whatever draws, then `finish`,
-- which puts away the parts that weren't needed. For something that never moves, once will do.
-- Parts are kept and only touched where they change.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Ink = require(ReplicatedStorage.Shared.Ink)
local Paint = require(ReplicatedStorage.Shared.Paint)
local Theme = require("./Theme")
local World = require("./World")

type Stroke = { part: BasePart, tint: Ink.Tint?, clear: number, size: Vector3 }
-- One kind of part, all of them kept once made.
type Pool = { class: string, shape: Enum.PartType?, strokes: { Stroke }, used: number, shown: number }
-- Colours of a drawing's own, on top of the ones every brush has: red, green, blue, 0..1.
export type Paints = { [Ink.Tint]: { number } }

export type Brush = {
	line: Ink.Line,
	pen: Paint.Pen,
	start: (x: number, y: number) -> (), -- where the drawing's (0, 0) is
	finish: () -> (),
	repaint: () -> (), -- the skin has changed
}

local Brush = {}

local THICK = 0.1 -- studs deep

-- A WedgePart's right angle, turned to its front (+X) or back (-X) bottom corner.
local WEDGE_FRONT, WEDGE_BACK = CFrame.Angles(0, math.pi / 2, 0), CFrame.Angles(0, -math.pi / 2, 0)

local function colors(extra: Paints?): { [Ink.Tint]: Color3 }
	local white = Color3.new(1, 1, 1)
	local all: { [Ink.Tint]: Color3 } = {
		hot = Color3.fromRGB(255, 248, 232),
		warm = Theme.star,
		edge = World.colors.outline,
		violet = World.colors.zone:Lerp(white, 0.1),
		deep = Theme.background:Lerp(World.colors.outline, 0.17),
		belly = Theme.background:Lerp(Theme.star, 0.42),
		ember = Color3.fromRGB(255, 122, 44),
		eye = Color3.fromRGB(255, 46, 40),
		ink = Color3.fromRGB(4, 3, 5),
	}
	if extra then
		for tint, c in extra do
			all[tint] = Color3.new(c[1], c[2], c[3])
		end
	end
	return all
end

function Brush.new(parent: Instance, extra: Paints?): Brush
	local lines: Pool = { class = "Part", shape = nil, strokes = {}, used = 0, shown = 0 }
	local wedges: Pool = { class = "WedgePart", shape = nil, strokes = {}, used = 0, shown = 0 }
	local dots: Pool = { class = "Part", shape = Enum.PartType.Cylinder, strokes = {}, used = 0, shown = 0 }
	local pools = { lines, wedges, dots }
	local paint = colors(extra)
	local ox, oy = 0, 0
	-- Parts in the world move in one go, which is much cheaper; preview windows are their own.
	local bulk = parent:IsDescendantOf(workspace)
	local moved: { BasePart } = {}
	local places: { CFrame } = {}
	local function put(pool: Pool, size: Vector3, place: CFrame, alpha: number, tint: Ink.Tint)
		pool.used += 1
		local s = pool.strokes[pool.used]
		if not s then
			local p = Instance.new(pool.class :: any) :: BasePart
			p.Name = "Stroke"
			p.Anchored = true
			p.CanCollide = false
			p.CanQuery = false
			p.CanTouch = false
			p.CastShadow = false
			p.Material = Enum.Material.Neon
			p.Transparency = 1
			if pool.shape then
				(p :: Part).Shape = pool.shape
			end
			p.Parent = parent
			local new: Stroke = { part = p, tint = nil, clear = 1, size = Vector3.zero }
			pool.strokes[pool.used] = new
			s = new
		end
		local part = s.part
		-- Resizing a part costs far more than moving it, and much of a drawing is stiff.
		local old = s.size
		if math.abs(old.X - size.X) + math.abs(old.Y - size.Y) + math.abs(old.Z - size.Z) > 0.004 then
			s.size = size
			part.Size = size
		end
		if bulk then
			table.insert(moved, part)
			table.insert(places, place)
		else
			part.CFrame = place
		end
		if s.tint ~= tint then
			s.tint = tint
			part.Color = paint[tint]
			-- The inside of a body is dark, not lit, and so is ink.
			part.Material = if tint == "deep" or tint == "belly" or tint == "ink" then Enum.Material.SmoothPlastic else Enum.Material.Neon
		end
		local clear = 1 - math.clamp(alpha, 0, 1)
		if math.abs(clear - s.clear) > 0.004 or clear == 0 and s.clear ~= 0 then
			s.clear = clear
			part.Transparency = clear
		end
	end
	local function line(ax: number, ay: number, bx: number, by: number, z: number, width: number, alpha: number, tint: Ink.Tint)
		local dx, dy = bx - ax, by - ay
		local size = Vector3.new(math.max(0.05, math.sqrt(dx * dx + dy * dy)), math.max(0.05, width), THICK)
		put(lines, size, CFrame.new(ox + (ax + bx) / 2, oy + (ay + by) / 2, z) * CFrame.Angles(0, 0, math.atan2(dy, dx)), alpha, tint)
	end
	local function tri(ax: number, ay: number, bx: number, by: number, cx: number, cy: number, z: number, alpha: number, tint: Ink.Tint)
		local x1, y1, len1, x2, y2, len2, angle, tall = Paint.halves(ax, ay, bx, by, cx, cy)
		if tall < 0.01 then
			return
		end
		-- A hair too big, so no light shows between neighbours.
		local turn = CFrame.Angles(0, 0, angle)
		if len1 > 0.01 then
			put(wedges, Vector3.new(THICK, tall + 0.03, len1 + 0.03), CFrame.new(ox + x1, oy + y1, z) * turn * WEDGE_FRONT, alpha, tint)
		end
		if len2 > 0.01 then
			put(wedges, Vector3.new(THICK, tall + 0.03, len2 + 0.03), CFrame.new(ox + x2, oy + y2, z) * turn * WEDGE_BACK, alpha, tint)
		end
	end
	local function dot(x: number, y: number, z: number, across: number, alpha: number, tint: Ink.Tint)
		put(dots, Vector3.new(THICK, math.max(0.05, across), math.max(0.05, across)), CFrame.new(ox + x, oy + y, z) * WEDGE_FRONT, alpha, tint)
	end
	return {
		line = line,
		pen = { line = line, tri = tri, dot = dot },
		start = function(x: number, y: number)
			for _, pool in pools do
				pool.used = 0
			end
			table.clear(moved)
			table.clear(places)
			ox, oy = x, y
		end,
		finish = function()
			for _, pool in pools do
				for i = pool.used + 1, pool.shown do
					local s = pool.strokes[i]
					s.clear = 1
					s.part.Transparency = 1
				end
				pool.shown = pool.used
			end
			if bulk and #moved > 0 then
				workspace:BulkMoveTo(moved, places, Enum.BulkMoveMode.FireCFrameChanged)
			end
		end,
		repaint = function()
			paint = colors(extra)
			for _, pool in pools do
				for _, s in pool.strokes do
					local tint = s.tint
					if tint then
						s.part.Color = paint[tint]
					end
				end
			end
		end,
	}
end

return Brush
