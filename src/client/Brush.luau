--!strict
-- Draws strokes of light (shared/Ink) with glowing parts. Every frame: `start`, hand
-- `line` to whatever draws, then `finish`, which puts away the parts that weren't needed.
-- Parts are kept and only touched where they change.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Ink = require(ReplicatedStorage.Shared.Ink)
local Theme = require("./Theme")
local World = require("./World")

type Stroke = { part: BasePart, tint: Ink.Tint?, clear: number }

export type Brush = {
	line: Ink.Line,
	start: (x: number, y: number) -> (), -- where the drawing's (0, 0) is
	finish: () -> (),
	repaint: () -> (), -- the skin has changed
}

local Brush = {}

local THICK = 0.1 -- studs deep

local function colors(): { [Ink.Tint]: Color3 }
	local white = Color3.new(1, 1, 1)
	return {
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
end

function Brush.new(parent: Instance): Brush
	local strokes: { Stroke } = {}
	local paint = colors()
	local used, shown = 0, 0
	local ox, oy = 0, 0
	-- Parts in the world move in one go, which is much cheaper; preview windows are their own.
	local bulk = parent:IsDescendantOf(workspace)
	local moved: { BasePart } = {}
	local places: { CFrame } = {}
	local function line(ax: number, ay: number, bx: number, by: number, z: number, width: number, alpha: number, tint: Ink.Tint)
		used += 1
		local s = strokes[used]
		if not s then
			local p = Instance.new("Part")
			p.Name = "Stroke"
			p.Anchored = true
			p.CanCollide = false
			p.CanQuery = false
			p.CanTouch = false
			p.CastShadow = false
			p.Material = Enum.Material.Neon
			p.Transparency = 1
			p.Parent = parent
			local new: Stroke = { part = p, tint = nil, clear = 1 }
			strokes[used] = new
			s = new
		end
		local part = s.part
		local dx, dy = bx - ax, by - ay
		part.Size = Vector3.new(math.max(0.05, math.sqrt(dx * dx + dy * dy)), math.max(0.05, width), THICK)
		local place = CFrame.new(ox + (ax + bx) / 2, oy + (ay + by) / 2, z) * CFrame.Angles(0, 0, math.atan2(dy, dx))
		if bulk then
			moved[used] = part
			places[used] = place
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
	return {
		line = line,
		start = function(x: number, y: number)
			used = 0
			ox, oy = x, y
		end,
		finish = function()
			for i = used + 1, shown do
				local s = strokes[i]
				moved[i] = nil :: any
				places[i] = nil :: any
				s.clear = 1
				s.part.Transparency = 1
			end
			shown = used
			if bulk and used > 0 then
				workspace:BulkMoveTo(moved, places, Enum.BulkMoveMode.FireCFrameChanged)
			end
		end,
		repaint = function()
			paint = colors()
			for _, s in strokes do
				local tint = s.tint
				if tint then
					s.part.Color = paint[tint]
				end
			end
		end,
	}
end

return Brush
