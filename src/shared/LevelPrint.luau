--!strict
-- A short fingerprint of a course. A recorded run only fits the road it was ridden on, so
-- it is saved with the fingerprint of that road: change a level (or how infinite builds its
-- road) and the old recordings stop being used, with nothing to remember.

local Types = require("./Types")

local LevelPrint = {}

local MOD = 2147483647
-- What can change without changing the ride.
local SKIP: { [string]: boolean } = {
	id = true,
	name = true,
	hints = true,
	lessons = true,
	cues = true,
	poses = true,
	crashTips = true,
	boosts = true,
	arrows = true,
	shards = true,
	cameraZones = true,
}

local function add(hash: number, v: number): number
	return (hash * 1009 + v) % MOD
end

local function addText(hash: number, text: string): number
	for i = 1, #text do
		hash = add(hash, string.byte(text, i))
	end
	return hash
end

local function addAny(hash: number, value: unknown, top: boolean): number
	if typeof(value) == "number" then
		-- To a tenth of a stud, so the last digits (which can differ between two machines)
		-- don't matter. The odd offset keeps round numbers away from the edge.
		local whole = if math.abs(value) < 1e12 then math.floor(value * 10 + 0.3717) else 1e12
		return add(hash, whole % MOD)
	elseif typeof(value) == "string" then
		return addText(hash, value)
	elseif typeof(value) == "boolean" then
		return add(hash, if value then 7 else 11)
	elseif typeof(value) == "table" then
		local t = value :: { [any]: unknown }
		hash = add(hash, 13)
		for _, v in ipairs(t) do
			hash = addAny(hash, v, false)
		end
		local keys: { string } = {}
		for k in t do
			if typeof(k) == "string" and not (top and SKIP[k]) then
				table.insert(keys, k)
			end
		end
		table.sort(keys)
		for _, k in keys do
			hash = addAny(addText(hash, k), t[k], false)
		end
	end
	return hash
end

function LevelPrint.of(def: Types.LevelDef): string
	return string.format("%08x", addAny(17, def, true))
end

return LevelPrint
