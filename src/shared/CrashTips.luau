--!strict
-- What to do better after a crash, worked out from how the ride ended. Only says something
-- when it's sure; anything else keeps the plain reason. Pure.

local BikeSim = require("./BikeSim")
local Config = require("./Config")
local Track = require("./Track")
local Types = require("./Types")

export type Tip = { text: string, touchText: string? }

local CrashTips = {}

local SPINNING = 0.5 * Config.Physics.spinMax -- still turning like this = still holding
local TURNED = 0.3 -- radians: less than this and holding or not made no difference
local SLOW = 75 -- studs/s: jumps are made for more than this
local NEAR = 40 -- studs to the thing that was hit
local RUN_UP = 300 -- studs back to what the jump started from

local SOONER: Tip = { text = "Let go sooner" }
local NO_TIME: Tip = { text = "No time for that flip: let go sooner" }
local LONGER: Tip = { text = "Hold a little longer" }
local FASTER: Tip = { text = "Go faster: hold right up to the edge" }
local ARROWS: Tip = { text = "Press SPACE on the arrows", touchText = "Tap PHASE on the arrows" }
local THROUGH: Tip = { text = "Press SPACE to go through", touchText = "Tap PHASE to go through" }
local DROP: Tip = { text = "Slow down, and go when they drop" }
local SAVE: Tip = { text = "Save your phase for this spot" }

local function landing(level: Track.CompiledLevel, s: Types.BikeState): Tip?
	local t = s.tick * Config.DT
	local y, slope = Track.groundAt(level, s.x, t, s.crumbled)
	if not y or math.abs(s.y - y) > 5 then
		return nil -- on a disc or a curve, where it isn't about the slope
	end
	local off = BikeSim.wrapAngle(s.angle - slope)
	if off > 0 then
		return if s.airRotation > TURNED then SOONER else nil
	end
	return if s.angVel > SPINNING then NO_TIME else LONGER
end

-- Fell short of the other side.
local function short(level: Track.CompiledLevel, s: Types.BikeState): Tip?
	local def = level.def
	for _, x in def.boosts or {} do
		if x < s.x and x > s.x - RUN_UP and s.meter >= 1 then
			return ARROWS
		end
	end
	-- With anything that moves or turns there it can be about timing instead.
	for _, m in def.movers or {} do
		if m.points[1].x < s.x + NEAR and m.points[#m.points].x > s.x - RUN_UP then
			return nil
		end
	end
	for _, list in { def.rotors or {}, def.circles or {}, def.curves or {}, def.loops or {} } :: { { any } } do
		for _, o in list do
			if math.abs(o.x - s.x) < RUN_UP then
				return nil
			end
		end
	end
	return if s.vx < SLOW then FASTER else nil
end

local function inPit(def: Types.LevelDef, s: Types.BikeState): boolean
	for _, pit in def.pits or {} do
		if s.x > pit.x0 and s.x < pit.x1 and s.y < pit.y then
			return true
		end
	end
	return false
end

-- `s` is the ride as it crashed.
function CrashTips.get(level: Track.CompiledLevel, s: Types.BikeState): Tip?
	local reason = s.crashReason
	if reason == "Bad landing" then
		return landing(level, s)
	elseif reason == "Fell" or reason == "Hit the edge" then
		return short(level, s)
	elseif reason == "Spiked" or reason == "Sawed" then
		if inPit(level.def, s) then
			return short(level, s)
		elseif s.meter >= 1 then
			return THROUGH
		end
		for _, o in level.def.obstacles or {} do
			local m = o.motion
			if o.kind == "box" and not o.spin and m and m.dy ~= 0 and math.abs(o.x - s.x) < o.hx + NEAR then
				return DROP
			end
		end
		return SAVE
	end
	return nil
end

return CrashTips
