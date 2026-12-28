--!strict
-- The light a ride leaves behind while phasing: threads off its back wheel that follow every
-- turn it makes, so a flip in phase draws a curl. How they weave is up to the ride
-- (shared/RideTrail). Mythics have a spirit instead (shared/PhaseSpirit).
-- Legendaries and mythics also leave one, in their own colours, after a perfect landing.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Graphics = require("./Graphics")
local RideTrail = require(ReplicatedStorage.Shared.RideTrail)
local World = require("./World")

export type Wake = {
	holder: Part, -- invisible; the trails hang on it
	weave: RideTrail.State,
	trails: { Trail },
	lows: { Attachment }, -- the lower and upper edge of each trail...
	highs: { Attachment },
	hangs: { Vector3 }, -- ...and where they hang from
	axle: Vector3,
	on: boolean,
}

local Wake = {}

local WHITE = Color3.new(1, 1, 1)
local BEHIND = 0.9 -- behind everything on the ride
local LAYER = 0.02 -- the first threads are in front of the later ones
local GLOW_UNTIL = 0.3 -- how far along a trail it is white-hot

-- `reach` = how far in front of the ride's middle its near side is; `own` = a weave to use
-- instead of the ride's.
function Wake.new(parent: Instance, axles: { Vector3 }, radii: { number }, rideId: string, reach: number, own: RideTrail.Style?): Wake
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
	local style = own or RideTrail.styleOf(rideId)
	local wake: Wake = {
		holder = holder,
		weave = RideTrail.new(style, -0.35 * reach),
		trails = {},
		lows = {},
		highs = {},
		hangs = {},
		axle = Vector3.new(axle.X - radii[back] * 0.3, axle.Y, 0),
		on = false,
	}
	for i, s in style.strands do
		local hang = Vector3.new(if s.top then axle.X * 0.35 else wake.axle.X, if s.top then 0 else axle.Y, -BEHIND - LAYER * i)
		local function point(up: number): Attachment
			local a = Instance.new("Attachment")
			a.Position = hang + Vector3.new(0, up, 0)
			a.Parent = holder
			return a
		end
		local high, low = point(wake.weave.highs[i]), point(wake.weave.lows[i])
		local trail = Instance.new("Trail")
		trail.Attachment0 = high
		trail.Attachment1 = low
		trail.Lifetime = s.life
		trail.MinLength = 0.05
		trail.LightEmission = 1
		trail.LightInfluence = 0
		trail.FaceCamera = false
		trail.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, s.clear),
			NumberSequenceKeypoint.new(0.5, s.clear + (1 - s.clear) * 0.32),
			NumberSequenceKeypoint.new(1, 1),
		})
		trail.WidthScale = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(1, s.ends),
		})
		trail.Enabled = false
		trail.Parent = holder
		table.insert(wake.trails, trail)
		table.insert(wake.lows, low)
		table.insert(wake.highs, high)
		table.insert(wake.hangs, hang)
	end
	return wake
end

-- Move it with the ride, which is turned by `angle`; `lit` = it is leaving light behind now. `jumped` = the ride was put
-- somewhere else: draw no line there. `main`, `tip` and `second` are for rides with colours
-- of their own.
function Wake.update(wake: Wake, pivot: CFrame, angle: number, scale: number, lit: boolean, jumped: boolean, dt: number, main: Color3?, tip: Color3?, second: Color3?)
	if jumped then
		Wake.clear(wake)
	end
	local on = lit and scale == 1
	if on or wake.weave.shown then
		local at = pivot * wake.axle
		RideTrail.step(wake.weave, at.X, at.Y, angle, on, dt)
	end
	if not lit and not wake.on then
		return -- what is left of it fades where it is
	end
	wake.holder.CFrame = pivot
	if on then
		for i, s in wake.weave.style.strands do
			if s.weave ~= "flat" or s.gaps then
				wake.lows[i].Position = wake.hangs[i] + Vector3.new(0, wake.weave.lows[i], 0)
				wake.highs[i].Position = wake.hangs[i] + Vector3.new(0, wake.weave.highs[i], 0)
			end
		end
	end
	if on == wake.on then
		return
	end
	wake.on = on
	local low = Graphics.isLow()
	local color = main or World.colors.outline -- the skin may have changed since last time
	local last = tip or color
	for i, trail in wake.trails do
		local s = wake.weave.style.strands[i]
		local own = if s.color == "tip" then last elseif s.color == "second" then second or last else color
		trail.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, own:Lerp(WHITE, s.white)),
			ColorSequenceKeypoint.new(GLOW_UNTIL, own:Lerp(WHITE, s.white * 0.35)),
			ColorSequenceKeypoint.new(1, if s.color == "tip" then color else last),
		})
		trail.Enabled = on and not (low and s.detail)
	end
end

function Wake.clear(wake: Wake)
	wake.on = false
	RideTrail.reset(wake.weave)
	for _, trail in wake.trails do
		trail.Enabled = false
		trail:Clear()
	end
end

return Wake
