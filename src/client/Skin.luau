--!strict
-- The GUI skin that's on, for everything except the phase bar itself (client/PhaseBar).
-- Anything that wears the skin's colours calls Skin.bind once; it runs straight away and
-- again whenever the skin changes. Colours come from shared/HudSkins.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HudSkins = require(ReplicatedStorage.Shared.HudSkins)

export type Colors = {
	outline: Color3,
	edge: Color3,
	bright: Color3,
	panel: Color3,
	button: Color3,
}

local Skin = {}

local function rgb(c: HudSkins.Rgb): Color3
	return Color3.fromRGB(c[1], c[2], c[3])
end

function Skin.colorsOf(skin: HudSkins.Skin): Colors
	local p = skin.palette
	return {
		outline = rgb(p.outline),
		edge = rgb(p.edge),
		bright = rgb(p.bright),
		panel = rgb(p.panel),
		button = rgb(p.button),
	}
end

local currentId: string = HudSkins.CLASSIC
local current = Skin.colorsOf(HudSkins.get(currentId) :: HudSkins.Skin)
local listeners: { (Colors) -> () } = {}

function Skin.id(): string
	return currentId
end

function Skin.colors(): Colors
	return current
end

-- Run `fn` with the skin's colours now and on every change. For things that last as long
-- as the game; there's no way to stop listening.
function Skin.bind(fn: (Colors) -> ())
	table.insert(listeners, fn)
	fn(current)
end

function Skin.set(id: string)
	local skin = HudSkins.get(id)
	if not skin or id == currentId then
		return
	end
	currentId = id
	current = Skin.colorsOf(skin)
	for _, fn in listeners do
		fn(current)
	end
end

return Skin
