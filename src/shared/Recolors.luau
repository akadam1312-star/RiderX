--!strict
-- Recolors: a rare second paint job for the rides you can win or buy, with coloured wheels
-- that no ordinary ride has. shared/Vehicles turns each into a ride of its own (same
-- shape, same price, its own id), so it is owned, saved and equipped like any other.
--
-- They can't be picked in the shop. A ride out of a loot box is sometimes its recolor
-- (shared/Progression), and so is a ride that comes into the legendary market
-- (shared/Market), where everyone sees it, and its price, before buying.
--
-- The starter and secret rides have none.

type RGB = { number }

-- A rider's clothes; `pads` are also the helmet, gloves and boots.
export type Leathers = { rider: RGB, suit: RGB, visor: RGB, pads: RGB }

export type Recolor = {
	key: string, -- the saved id is "<ride>-<key>": never change one
	name: string,
	body: RGB,
	accent: RGB,
	rims: RGB,
	fade: RGB?, -- what its paint runs into towards the tail
	leathers: Leathers?, -- if its rider changes clothes too
}

local Recolors = {}

-- How often a ride is its recolor instead, 0..1.
Recolors.BOX_CHANCE = 0.1 -- a ride from a loot box
Recolors.MARKET_CHANCE = 0.05 -- each legendary or mythic that comes into the market

-- By ride id.
Recolors.BY_RIDE = {
	-- Common
	bicycle = { key = "bubblegum", name = "Bubblegum Pusher", body = { 225, 70, 145 }, accent = { 110, 235, 200 }, rims = { 235, 120, 185 } },
	motorbike = { key = "midnight", name = "Midnight Torque", body = { 38, 44, 92 }, accent = { 90, 215, 255 }, rims = { 50, 140, 230 } },
	ebike = { key = "sunset", name = "Sunset Cruiser", body = { 235, 85, 35 }, accent = { 255, 60, 170 }, rims = { 235, 120, 45 } },
	trike = { key = "glacier", name = "Glacier Rider", body = { 45, 150, 215 }, accent = { 215, 235, 245 }, rims = { 105, 195, 240 } },
	tractor = { key = "harvest", name = "Harvest Moon", body = { 88, 48, 160 }, accent = { 255, 155, 40 }, rims = { 235, 135, 40 } },
	hatchback = { key = "peppermint", name = "Peppermint Driver", body = { 45, 185, 145 }, accent = { 255, 85, 110 }, rims = { 235, 95, 120 }, fade = { 20, 95, 120 } },
	-- Rare
	emblem = { key = "lagoon", name = "Lagoon Coupe", body = { 10, 115, 120 }, accent = { 255, 135, 105 }, rims = { 240, 125, 100 }, fade = { 6, 50, 80 } },
	stretchbike = { key = "ember", name = "Ember Hauler", body = { 36, 32, 40 }, accent = { 255, 95, 20 }, rims = { 235, 85, 20 } },
	limo = { key = "golden", name = "Golden Stretch", body = { 215, 150, 30 }, accent = { 250, 235, 200 }, rims = { 230, 175, 65 } },
	pickup = { key = "frost", name = "Frost Workhorse", body = { 165, 210, 230 }, accent = { 35, 105, 230 }, rims = { 70, 150, 240 } },
	-- Epic
	monster = { key = "toxic", name = "Toxic Crusher", body = { 95, 195, 25 }, accent = { 155, 50, 235 }, rims = { 145, 55, 230 }, fade = { 30, 110, 30 } },
	cargo = { key = "neon", name = "Neon Haul", body = { 50, 36, 110 }, accent = { 255, 50, 175 }, rims = { 35, 195, 235 }, fade = { 130, 30, 120 } },
	train = { key = "phantom", name = "Phantom Loco", body = { 58, 68, 96 }, accent = { 120, 245, 210 }, rims = { 95, 220, 190 }, fade = { 30, 90, 100 } },
	-- Legendary
	vortex = { key = "venom", name = "Venom Vortex", body = { 34, 36, 44 }, accent = { 150, 245, 40 }, rims = { 120, 210, 35 }, fade = { 70, 120, 20 } },
	aurora = { key = "borealis", name = "Borealis Plume", body = { 40, 32, 84 }, accent = { 70, 250, 165 }, rims = { 160, 90, 240 }, fade = { 20, 120, 110 } },
	shadow = { key = "daybreak", name = "Daybreak Ronin", body = { 232, 222, 212 }, accent = { 255, 110, 45 }, rims = { 240, 125, 60 }, fade = { 220, 120, 60 } },
	sunlance = { key = "eclipse", name = "Eclipse Lance", body = { 38, 30, 42 }, accent = { 255, 165, 30 }, rims = { 235, 140, 25 }, fade = { 150, 60, 20 } },
	riptide = { key = "redtide", name = "Redline", body = { 160, 14, 38 }, accent = { 255, 165, 90 }, rims = { 235, 70, 65 }, fade = { 70, 4, 40 } },
	cinder = { key = "frostfire", name = "Frostfire Rally", body = { 50, 170, 240 }, accent = { 235, 240, 250 }, rims = { 130, 205, 240 }, fade = { 20, 70, 190 } },
	dunebaron = { key = "moonlit", name = "Moonlit Baron", body = { 38, 50, 112 }, accent = { 255, 185, 90 }, rims = { 115, 145, 240 }, fade = { 90, 40, 120 } },
	regent = { key = "rose", name = "Rose Regent", body = { 225, 95, 130 }, accent = { 255, 220, 165 }, rims = { 235, 175, 125 }, fade = { 130, 30, 90 } },
	moonliner = { key = "sunliner", name = "Sunliner", body = { 235, 110, 25 }, accent = { 255, 220, 110 }, rims = { 235, 180, 70 }, fade = { 150, 25, 35 } },
	apogee = { key = "perigee", name = "Perigee", body = { 226, 220, 206 }, accent = { 255, 96, 40 }, rims = { 255, 140, 70 }, fade = { 236, 84, 48 } },
	sakura = { key = "maple", name = "Maple Drift", body = { 178, 34, 18 }, accent = { 255, 196, 84 }, rims = { 235, 150, 45 }, fade = { 245, 122, 16 } },
	medusa = { key = "pearl", name = "Pearl Medusa", body = { 226, 204, 214 }, accent = { 40, 190, 205 }, rims = { 60, 190, 205 }, fade = { 240, 120, 150 } },
	colossus = { key = "marble", name = "Marble Colossus", body = { 206, 204, 200 }, accent = { 45, 105, 245 }, rims = { 235, 180, 70 }, fade = { 92, 116, 60 } },
	grimsleigh = { key = "midnight", name = "Midnight Sleigh", body = { 34, 32, 62 }, accent = { 255, 70, 60 }, rims = { 235, 70, 60 }, fade = { 110, 20, 40 } },
	gingerdread = { key = "burnt", name = "Burnt Gingerdread", body = { 44, 30, 30 }, accent = { 255, 95, 130 }, rims = { 235, 85, 120 }, fade = { 120, 24, 50 } },
	thunderhead = { key = "heat", name = "Heat Lightning", body = { 116, 22, 84 }, accent = { 255, 140, 190 }, rims = { 255, 120, 80 }, fade = { 225, 84, 26 }, leathers = { rider = { 74, 38, 66 }, suit = { 48, 24, 48 }, visor = { 255, 200, 150 }, pads = { 205, 82, 42 } } },
	absolutezero = { key = "blackice", name = "Black Ice", body = { 46, 52, 78 }, accent = { 185, 120, 255 }, rims = { 150, 105, 240 }, fade = { 14, 12, 34 } },
	-- Mythic
	dreadwake = { key = "albino", name = "Albino Dreadwake", body = { 212, 216, 226 }, accent = { 255, 25, 60 }, rims = { 235, 45, 70 }, fade = { 150, 160, 190 } },
	jadewyrm = { key = "obsidian", name = "Obsidian Wyrm", body = { 34, 29, 46 }, accent = { 190, 80, 255 }, rims = { 165, 75, 240 }, fade = { 105, 25, 150 } },
	ashborn = { key = "frost", name = "Frostborn", body = { 26, 84, 190 }, accent = { 170, 240, 255 }, rims = { 95, 200, 245 }, fade = { 90, 215, 255 } },
	kraken = { key = "magma", name = "Magma Kraken", body = { 40, 24, 26 }, accent = { 255, 112, 20 }, rims = { 235, 90, 20 }, fade = { 150, 16, 12 } },
	rothoof = { key = "frozen", name = "Frozen Rothoof", body = { 118, 150, 178 }, accent = { 90, 225, 255 }, rims = { 85, 200, 235 }, fade = { 30, 70, 130 } },
	krampus = { key = "frostbite", name = "Frostbite Krampus", body = { 186, 206, 226 }, accent = { 40, 170, 255 }, rims = { 50, 160, 240 }, fade = { 40, 95, 170 } },
} :: { [string]: Recolor }

return Recolors
