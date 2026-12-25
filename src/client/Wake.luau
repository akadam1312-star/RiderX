--!strict
-- The light a ride leaves behind while phasing: a bright thread off its back wheel, a
-- thinner one off its top, and a faint sheet between them. They follow every turn it makes,
-- so a flip in phase draws a curl. Mythics have a spirit instead (shared/PhaseSpirit).
-- Legendaries and mythics also leave one, in their own colours, after a perfect landing.

local Graphics = require("./Graphics")
local World = require("./World")

export type Wake = {
	holder: Part, -- invisible; the trails hang on it
	trails: { Trail },
	on: boolean,
}

local Wake = {}

local WHITE = Color3.new(1, 1, 1)
local TOP = 1.35 -- studs above the ride's middle, about where a helmet or a roof is
local BEHIND = 0.9 -- behind everything on the ride

-- { from, to (studs up from the back axle; `top` counts from the ride's middle), seconds,
--   how see-through it starts, how white it is, how thin it ends }
type Strand = { low: number, high: number, top: boolean, life: number, clear: number, white: number, ends: number, detail: boolean }
local STRANDS: { Strand } = {
	{ low = -0.16, high = 0.16, top = false, life = 0.3, clear = 0.1, white = 0.65, ends = 0, detail = false },
	{ low = -0.07, high = 0.07, top = true, life = 0.24, clear = 0.3, white = 0.4, ends = 0, detail = false },
	{ low = -0.4, high = TOP, top = false, life = 0.2, clear = 0.78, white = 0, ends = 0.35, detail = true },
}

function Wake.new(parent: Instance, axles: { Vector3 }, radii: { number }): Wake
	local holder = Instance.new("Part")
	holder.Name = "Wake"
	holder.Anchored = true
	holder.CanCollide = false
	holder.CanQuery = false
	holder.CanTouch = false
	holder.CastShadow = false
	holder.Transparency = 1
	holder.Size = Vector3.new(0.05, 0.05, 0.05)
	holder.Parent = parent
	local back = 1
	for i, a in axles do
		if a.X < axles[back].X then
			back = i
		end
	end
	local axle = axles[back]
	local wake: Wake = { holder = holder, trails = {}, on = false }
	for _, s in STRANDS do
		local x = if s.top then axle.X * 0.35 else axle.X - radii[back] * 0.3
		local y = if s.top then TOP else axle.Y
		local function point(up: number): Attachment
			local a = Instance.new("Attachment")
			a.Position = Vector3.new(x, y + up, -BEHIND)
			a.Parent = holder
			return a
		end
		local trail = Instance.new("Trail")
		trail.Attachment0 = point(s.high)
		trail.Attachment1 = point(s.low)
		trail.Lifetime = s.life
		trail.MinLength = 0.05
		trail.LightEmission = 1
		trail.LightInfluence = 0
		trail.FaceCamera = false
		trail.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, s.clear),
			NumberSequenceKeypoint.new(0.5, s.clear + (1 - s.clear) * 0.4),
			NumberSequenceKeypoint.new(1, 1),
		})
		trail.WidthScale = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(1, s.ends),
		})
		trail.Enabled = false
		trail.Parent = holder
		table.insert(wake.trails, trail)
	end
	return wake
end

-- Move it with the ride; `lit` = it is leaving light behind now. `jumped` = the ride was put
-- somewhere else: draw no line there. `main` and `tip` are for rides with colours of their own.
function Wake.update(wake: Wake, pivot: CFrame, scale: number, lit: boolean, jumped: boolean, main: Color3?, tip: Color3?)
	if jumped then
		Wake.clear(wake)
	end
	if not lit and not wake.on then
		return -- what is left of it fades where it is
	end
	wake.holder.CFrame = pivot
	local on = lit and scale == 1
	if on == wake.on then
		return
	end
	wake.on = on
	local low = Graphics.isLow()
	local color = main or World.colors.outline -- the skin may have changed since last time
	for i, trail in wake.trails do
		local s = STRANDS[i]
		trail.Color = ColorSequence.new(color:Lerp(WHITE, s.white), tip or color)
		trail.Enabled = on and not (low and s.detail)
	end
end

function Wake.clear(wake: Wake)
	wake.on = false
	for _, trail in wake.trails do
		trail.Enabled = false
		trail:Clear()
	end
end

return Wake
