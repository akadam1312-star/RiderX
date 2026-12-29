--!strict
-- The colours of a ride's wheel fire. Every legendary and mythic, and every recolor of one,
-- burns in its own; all other rides burn white (shared/FlameShape's own colours).
--
-- A legendary's fire has one colour that turns into another towards the tips. A mythic's has a
-- second fire burning in it: tongues of another colour in between, comets of it racing round
-- the tyres and two long tails that wind round each other behind every wheel. It is bigger too.

local Vehicles = require("./Vehicles")

type RGB = { number }

export type Fire = {
	main: RGB,
	tip: RGB, -- what it turns into at the edges and the ends
	second: RGB?, -- mythics: the other fire
}

local FireColors = {}

-- By ride id, recolors too ("<ride>-<key>").
FireColors.BY_RIDE = {
	-- Legendary
	vortex = { main = { 255, 45, 25 }, tip = { 255, 165, 35 } },
	["vortex-venom"] = { main = { 150, 245, 30 }, tip = { 30, 165, 40 } },
	aurora = { main = { 0, 160, 255 }, tip = { 45, 60, 240 } },
	["aurora-borealis"] = { main = { 50, 245, 150 }, tip = { 145, 60, 245 } },
	shadow = { main = { 255, 95, 20 }, tip = { 125, 35, 205 } },
	["shadow-daybreak"] = { main = { 255, 125, 70 }, tip = { 255, 50, 130 } },
	sunlance = { main = { 255, 185, 20 }, tip = { 255, 85, 25 } },
	["sunlance-eclipse"] = { main = { 255, 150, 25 }, tip = { 165, 15, 45 } },
	riptide = { main = { 45, 240, 215 }, tip = { 15, 90, 255 } },
	["riptide-redtide"] = { main = { 240, 20, 55 }, tip = { 255, 120, 60 } },
	cinder = { main = { 255, 105, 10 }, tip = { 230, 30, 10 } },
	["cinder-frostfire"] = { main = { 110, 210, 255 }, tip = { 30, 105, 255 } },
	dunebaron = { main = { 245, 175, 75 }, tip = { 20, 185, 155 } },
	["dunebaron-moonlit"] = { main = { 115, 145, 255 }, tip = { 55, 50, 215 } },
	regent = { main = { 165, 60, 255 }, tip = { 250, 55, 195 } },
	["regent-rose"] = { main = { 255, 95, 155 }, tip = { 225, 40, 95 } },
	moonliner = { main = { 145, 130, 255 }, tip = { 70, 150, 255 } },
	["moonliner-sunliner"] = { main = { 255, 205, 75 }, tip = { 255, 105, 20 } },
	sakura = { main = { 255, 110, 175 }, tip = { 150, 45, 215 } },
	["sakura-maple"] = { main = { 255, 130, 25 }, tip = { 200, 20, 20 } },
	apogee = { main = { 70, 110, 255 }, tip = { 235, 45, 170 } },
	["apogee-perigee"] = { main = { 255, 100, 45 }, tip = { 255, 215, 165 } },
	medusa = { main = { 255, 92, 104 }, tip = { 20, 205, 215 } },
	["medusa-pearl"] = { main = { 45, 225, 225 }, tip = { 255, 110, 150 } },
	absolutezero = { main = { 150, 235, 255 }, tip = { 60, 105, 255 } },
	["absolutezero-blackice"] = { main = { 205, 165, 255 }, tip = { 90, 45, 235 } },
	colossus = { main = { 255, 200, 80 }, tip = { 150, 125, 30 } },
	["colossus-marble"] = { main = { 50, 115, 255 }, tip = { 255, 200, 95 } },
	grimsleigh = { main = { 115, 255, 85 }, tip = { 225, 20, 40 } },
	["grimsleigh-midnight"] = { main = { 255, 60, 55 }, tip = { 70, 55, 225 } },
	gingerdread = { main = { 255, 160, 75 }, tip = { 255, 80, 140 } },
	["gingerdread-burnt"] = { main = { 255, 70, 130 }, tip = { 165, 25, 60 } },
	thunderhead = { main = { 255, 215, 40 }, tip = { 105, 45, 255 } },
	["thunderhead-heat"] = { main = { 255, 120, 60 }, tip = { 175, 25, 175 } },
	-- Mythic
	dreadwake = { main = { 255, 15, 45 }, tip = { 150, 0, 50 }, second = { 135, 45, 255 } },
	["dreadwake-albino"] = { main = { 220, 230, 250 }, tip = { 125, 140, 175 }, second = { 255, 15, 50 } },
	jadewyrm = { main = { 15, 235, 130 }, tip = { 0, 135, 100 }, second = { 255, 190, 45 } },
	["jadewyrm-obsidian"] = { main = { 160, 55, 255 }, tip = { 75, 25, 200 }, second = { 255, 65, 200 } },
	ashborn = { main = { 255, 120, 10 }, tip = { 225, 20, 15 }, second = { 255, 205, 50 } },
	["ashborn-frost"] = { main = { 70, 185, 255 }, tip = { 25, 70, 235 }, second = { 150, 235, 255 } },
	kraken = { main = { 30, 235, 215 }, tip = { 20, 95, 215 }, second = { 205, 40, 225 } },
	["kraken-magma"] = { main = { 255, 85, 15 }, tip = { 150, 10, 10 }, second = { 255, 180, 40 } },
	rothoof = { main = { 155, 255, 35 }, tip = { 45, 145, 25 }, second = { 165, 60, 255 } },
	["rothoof-frozen"] = { main = { 80, 215, 255 }, tip = { 30, 90, 235 }, second = { 150, 100, 255 } },
	krampus = { main = { 255, 90, 10 }, tip = { 205, 15, 10 }, second = { 92, 96, 104 } },
	["krampus-frostbite"] = { main = { 35, 145, 255 }, tip = { 25, 50, 215 }, second = { 92, 96, 104 } },
} :: { [string]: Fire }

-- A ride's own fire, or nil if it burns white.
function FireColors.get(rideId: string): Fire?
	local fire = FireColors.BY_RIDE[rideId]
	if fire then
		return fire
	end
	-- One without colours of its own yet burns like the ride it is a recolor of.
	return FireColors.BY_RIDE[Vehicles.baseId(rideId)]
end

return FireColors
