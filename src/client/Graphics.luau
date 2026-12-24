--!strict
-- The low graphics option, for slower phones: no scenery behind the track, no light bloom or
-- glow round the GUI, no specks, speed lines or afterimages, and half the sparks. The track,
-- the hazards and the ride look the same, so nothing you need to see is missing.
-- Saved with the profile (shared/Settings, "lowGraphics").

local Lighting = game:GetService("Lighting")

local Graphics = {}

local low = false
local listeners: { (boolean) -> () } = {}

function Graphics.isLow(): boolean
	return low
end

-- Run `fn` now and whenever the option changes. For things that last as long as the game.
function Graphics.bind(fn: (boolean) -> ())
	table.insert(listeners, fn)
	fn(low)
end

function Graphics.setLow(value: boolean)
	if value == low then
		return
	end
	low = value
	for _, fn in listeners do
		fn(value)
	end
end

function Graphics.applySaved(settings: { [string]: any })
	if typeof(settings.lowGraphics) == "boolean" then
		Graphics.setLow(settings.lowGraphics)
	end
end

-- The server makes the bloom; this only switches it off on this player's screen.
Graphics.bind(function(isLow)
	for _, child in Lighting:GetChildren() do
		if child:IsA("BloomEffect") then
			(child :: BloomEffect).Enabled = not isLow
		end
	end
end)

return Graphics
