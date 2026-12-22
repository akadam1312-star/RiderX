--!strict
-- How far back the side camera sits and how far below the bike it looks, so big
-- heights read on screen. Pure (no Roblox APIs), shared so it can be tested.
--   * Level camera zones (LevelDef.cameraZones) set a wider view along a stretch.
--   * High in the air over the ground below, the view pulls back and looks down, so
--     you can see how far you have to fall.
-- The wider of the two wins. The client eases toward the result.

local Track = require("./Track")
local Types = require("./Types")

local CameraFrame = {}

CameraFrame.DISTANCE = 80 -- normal view distance
CameraFrame.MAX_DISTANCE = 240
local ZONE_EASE = 80 -- studs over which a zone fades in and out at its edges
local AIR_START = 30 -- height above the ground below before the air view kicks in
local SCAN = 300 -- how far ahead to look for ground when over a gap
local HALF_VIEW = math.tan(math.rad(45) / 2) -- half screen height per stud of distance

-- Ground below x, or the first ground ahead when over a gap (where you'll come down).
local function groundBelow(level: Track.CompiledLevel, x: number, t: number): number?
	for dx = 0, SCAN, 10 do
		local y = Track.groundAt(level, x + dx, t)
		if y then
			return y
		end
	end
	return nil
end

-- (distance, lower) wanted for a bike at (x, y).
function CameraFrame.target(level: Track.CompiledLevel, x: number, y: number, grounded: boolean, t: number?): (number, number)
	local distance, lower = CameraFrame.DISTANCE, 0
	for _, z: Types.CameraZone in level.def.cameraZones or {} do
		local w = math.clamp(math.min(x - (z.x0 - ZONE_EASE), (z.x1 + ZONE_EASE) - x) / ZONE_EASE, 0, 1)
		if w > 0 then
			distance = math.max(distance, CameraFrame.DISTANCE + (z.distance - CameraFrame.DISTANCE) * w)
			lower = math.max(lower, (z.lower or 0) * w)
		end
	end
	if not grounded then
		local g = groundBelow(level, x, t or 0)
		local h = if g then y - g else 0
		if h > AIR_START then
			local d = math.min(CameraFrame.DISTANCE + (h - AIR_START), CameraFrame.MAX_DISTANCE)
			local half = d * HALF_VIEW
			distance = math.max(distance, d)
			-- Look down toward the ground, but keep the bike well inside the top of the view.
			lower = math.max(lower, math.clamp(h - 0.75 * half, 0, 0.55 * half))
		end
	end
	return math.min(distance, CameraFrame.MAX_DISTANCE), lower
end

return CameraFrame
