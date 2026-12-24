--!strict
-- The comic-page look of the Thousand Cuts win animation (client/WinCuts): the colour
-- drains out of the world, then a red pane drops in behind the track and everything in
-- front of it turns black and white. In the end the pane shatters and the colours are back.

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Ink = require(ReplicatedStorage.Shared.Ink)
local Shatter = require(ReplicatedStorage.Shared.Shatter)
local Theme = require("./Theme")
local WinKit = require("./WinKit")

export type WinInk = {
	drain: (amount: number) -> (), -- 0 = full colour, 1 = black and white
	on: () -> (), -- the red pane is in and the paint is changed
	off: () -> (), -- colours as they were; safe to call again
	shatter: (age: number) -> (), -- the pane, `age` seconds after it broke
}

local WinInk = {}

local PANE_Z = -8 -- between the track and the scenery, like the veil
local PANE_WIDTH, PANE_HEIGHT = 170, 96 -- studs; a bit more than the screen shows
local THICK = 0.12
local REACH = 170 -- studs either side that get repainted
local SLOW = 0.62 -- the pane is huge, so it falls slower than a glass button

type Painted = { part: BasePart, was: Color3, ink: Color3 }
type Glass = { part: BasePart, offset: CFrame }
type Plate = { shard: Shatter.Shard, glass: { Glass }, at: Vector3 }

-- The two right-angled wedges that make up the triangle a, b, c.
local function addTriangle(glass: { Glass }, a: Vector3, b: Vector3, c: Vector3)
	local ab, ac, bc = b - a, c - a, c - b
	if ab:Cross(ac).Magnitude < 1e-2 then
		return -- a sliver with no direction to face
	end
	local abd, acd, bcd = ab:Dot(ab), ac:Dot(ac), bc:Dot(bc)
	-- Put the longest side at the bottom (b to c).
	if abd > acd and abd > bcd then
		c, a = a, c
	elseif acd > bcd and acd > abd then
		a, b = b, a
	end
	ab, ac, bc = b - a, c - a, c - b
	local right = ac:Cross(ab).Unit
	local up = bc:Cross(right).Unit
	local back = bc.Unit
	local height = math.abs(ab:Dot(up))
	for i = 1, 2 do
		local side = if i == 1 then ab else ac
		local part: BasePart = Instance.new("WedgePart")
		part.Name = "Pane"
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false
		part.Material = Enum.Material.Neon
		part.Color = Theme.blood
		part.Size = Vector3.new(THICK, math.max(0.05, height), math.max(0.05, math.abs(side:Dot(back))))
		local turn = if i == 1 then 1 else -1
		table.insert(glass, { part = part, offset = CFrame.fromMatrix(a + side / 2, right * turn, up, back * turn) })
	end
end

-- `veil` is the sheet between the track and the scenery (WinKit.newVeil), which becomes the
-- pane. It breaks from (x, y). Without `detail` it just fades instead of breaking.
function WinInk.new(fx: WinKit.Show, veil: BasePart, x: number, y: number, detail: boolean): WinInk
	local grade = Instance.new("ColorCorrectionEffect")
	grade.Name = "WinInk"
	grade.Enabled = false
	grade.Parent = Lighting
	local painted: { Painted } = {}
	local plates: { Plate } = {}
	local pane = Instance.new("Folder")
	pane.Name = "Pane"
	if detail then
		for _, s in Shatter.new(3, PANE_WIDTH, PANE_HEIGHT, 0, 0).shards do
			local corners: { Vector3 } = {}
			for _, p in s.points do
				table.insert(corners, Vector3.new(p.x, -p.y, 0)) -- there y points down
			end
			local plate: Plate = { shard = s, glass = {}, at = Vector3.new(x + s.x, y - s.y, PANE_Z) }
			for k = 2, #corners - 1 do
				addTriangle(plate.glass, corners[1], corners[k], corners[k + 1])
			end
			for _, g in plate.glass do
				g.part.Parent = pane
			end
			table.insert(plates, plate)
		end
	end

	local function off()
		grade.Enabled = false
		for _, p in painted do
			-- Something else may have given it a new colour since.
			if p.part.Color == p.ink then
				p.part.Color = p.was
			end
		end
		table.clear(painted)
		veil.Color = Color3.new(0, 0, 0)
		veil.Material = Enum.Material.SmoothPlastic
	end
	fx.undo = function()
		off()
		grade:Destroy()
		pane:Destroy()
	end

	local parts: { BasePart } = {}
	local places: { CFrame } = {}
	return {
		drain = function(amount: number)
			grade.Enabled = amount > 0
			grade.Saturation = -amount
			grade.Contrast = 0.25 * amount
		end,
		on = function()
			grade.Enabled = false
			for _, d in workspace:GetDescendants() do
				if not d:IsA("BasePart") then
					continue
				end
				local part = d :: BasePart
				local at = part.Position
				if part ~= veil and part.Name ~= "Stroke" and at.Z > PANE_Z and math.abs(at.X - x) < REACH then
					local was = part.Color
					part.Color = WinKit.inkOf(was)
					-- Read back, as parts round their colours.
					table.insert(painted, { part = part, was = was, ink = part.Color })
				end
			end
			veil.Color = Theme.blood
			veil.Material = Enum.Material.Neon
			veil.Transparency = 0
		end,
		off = off,
		shatter = function(age: number)
			if not detail then
				return
			end
			if age > Shatter.DURATION / SLOW then
				pane.Parent = nil
				return
			end
			pane.Parent = fx.folder
			table.clear(parts)
			table.clear(places)
			for i, plate in plates do
				local s = plate.shard
				local sx, sy, sz, rx, ry, rz = Shatter.pose(s, age * SLOW)
				local clear = 1 - Shatter.alpha(s, age * SLOW)
				local turn = CFrame.Angles(rx * 0.6, ry * 0.6, -rz * 0.6)
				local face = turn.LookVector
				local shine = Shatter.glint(face.X, face.Y, face.Z)
				-- Plates a shade apart, so the cracks show, each flashing white as it turns.
				local color = Theme.blood:Lerp(Color3.new(0, 0, 0), 0.45 * Ink.hash(i, 81)):Lerp(Color3.new(1, 1, 1), 0.85 * shine)
				local at = CFrame.new(plate.at + Vector3.new(sx, -sy, sz * 0.35) * PANE_HEIGHT * 0.8) * turn
				for _, g in plate.glass do
					g.part.Color = color
					g.part.Transparency = clear
					table.insert(parts, g.part)
					table.insert(places, at * g.offset)
				end
			end
			workspace:BulkMoveTo(parts, places, Enum.BulkMoveMode.FireCFrameChanged)
		end,
	}
end

return WinInk
