--!strict
-- Player settings saved with the profile, so they follow the player to every server.
-- Each setting has a default; only known settings of the right type are kept.

export type Value = boolean | number

local Settings = {}

Settings.DEFAULTS = {
	music = true, -- music on
	lowGraphics = false, -- fewer effects and no scenery, for slower phones
} :: { [string]: Value }

-- Returns the value if `name` is a known setting and `value` fits it, else nil.
function Settings.clean(name: unknown, value: unknown): Value?
	if typeof(name) ~= "string" then
		return nil
	end
	local default = Settings.DEFAULTS[name]
	if default == nil or typeof(value) ~= typeof(default) then
		return nil
	end
	if typeof(value) == "number" and (value ~= value or math.abs(value) > 1e6) then
		return nil
	end
	return value :: Value
end

-- Keeps only the settings that differ from their defaults, so the saved table stays small.
function Settings.sanitize(value: unknown): { [string]: Value }
	local out: { [string]: Value } = {}
	if typeof(value) ~= "table" then
		return out
	end
	for name, v in value :: { [unknown]: unknown } do
		local clean = Settings.clean(name, v)
		if clean ~= nil and clean ~= Settings.DEFAULTS[name :: string] then
			out[name :: string] = clean
		end
	end
	return out
end

-- The value of a setting, falling back to its default.
function Settings.get(saved: { [string]: Value }?, name: string): Value?
	local v = saved and saved[name]
	if v ~= nil then
		return v
	end
	return Settings.DEFAULTS[name]
end

return Settings
