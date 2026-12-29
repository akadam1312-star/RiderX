--!strict
-- GUI skins you can buy in the shop and equip. A skin redraws the phase bar (how each one
-- looks is in shared/BarArt) and recolours the rest of the GUI: the outline round all
-- text, buttons, panel edges, the XP bar and the menu cards. Cosmetic only.

local Season = require("./Season")

local HudSkins = {}

export type Id = "" | "nature" | "water" | "laser" | "goop" | "molten" | "thunder" | "arcade" | "cosmos" | "clockwork" | "reaper" | "seraph" | "dragon" | "christmas"

export type Rgb = { number } -- 0..255 each

-- Colours for everything that isn't the phase bar.
export type Palette = {
	outline: Rgb, -- round all text; bright, so white letters pop
	edge: Rgb, -- panel, button and card edges at rest
	bright: Rgb, -- the light running round an open panel, accents
	panel: Rgb, -- panel background, nearly black
	button: Rgb, -- button background, dark
}

export type Skin = {
	id: Id,
	name: string,
	price: number, -- shards
	blurb: string,
	season: string?, -- only sold while this is on (shared/Season); yours to keep once bought
	palette: Palette,
}

-- The look everyone starts with. Equipping it sends "" to the server.
HudSkins.CLASSIC = "" :: Id

HudSkins.LIST = {
	{
		id = "",
		name = "Classic",
		price = 0,
		blurb = "The original teal, now with a charge running through it",
		-- Same colours as client/Theme.
		palette = {
			outline = { 0, 230, 255 },
			edge = { 0, 150, 170 },
			bright = { 190, 250, 255 },
			panel = { 0, 10, 13 },
			button = { 0, 30, 34 },
		},
	},
	{
		id = "nature",
		name = "Overgrown",
		price = 20,
		blurb = "Vines grow as you charge, flowers open when it's full",
		palette = {
			outline = { 70, 205, 80 },
			edge = { 70, 140, 50 },
			bright = { 225, 255, 170 },
			panel = { 6, 13, 4 },
			button = { 18, 38, 12 },
		},
	},
	{
		id = "water",
		name = "Tidal",
		price = 25,
		blurb = "A wave rolls along the bar and splashes over the top",
		palette = {
			outline = { 40, 140, 255 },
			edge = { 30, 105, 200 },
			bright = { 200, 235, 255 },
			panel = { 0, 8, 20 },
			button = { 4, 26, 56 },
		},
	},
	{
		id = "laser",
		name = "Laser Sight",
		price = 30,
		blurb = "Laser sights shoot out of both sides and lock on",
		palette = {
			outline = { 255, 45, 60 },
			edge = { 175, 30, 42 },
			bright = { 255, 205, 200 },
			panel = { 14, 3, 5 },
			button = { 44, 10, 14 },
		},
	},
	{
		id = "molten",
		name = "Molten",
		price = 30,
		blurb = "Lava under a rock crust, with flames licking off it",
		palette = {
			outline = { 255, 105, 20 },
			edge = { 180, 72, 18 },
			bright = { 255, 225, 150 },
			panel = { 14, 6, 2 },
			button = { 46, 20, 8 },
		},
	},
	{
		id = "goop",
		name = "Dark Goop",
		price = 35,
		blurb = "Black slime that spills, stretches, drips and thrashes",
		palette = {
			outline = { 150, 60, 255 },
			edge = { 100, 45, 170 },
			bright = { 225, 185, 255 },
			panel = { 8, 3, 14 },
			button = { 26, 12, 42 },
		},
	},
	{
		id = "thunder",
		name = "Thunder",
		price = 35,
		blurb = "Two coils charge up, then arcs jump between them",
		palette = {
			outline = { 90, 115, 255 },
			edge = { 80, 95, 200 },
			bright = { 255, 245, 170 },
			panel = { 5, 6, 18 },
			button = { 18, 22, 52 },
		},
	},
	{
		id = "arcade",
		name = "8-Bit",
		price = 40,
		blurb = "Chunky blocks and a little pixel guy who runs along them",
		palette = {
			outline = { 255, 60, 190 },
			edge = { 60, 175, 80 },
			bright = { 255, 235, 80 },
			panel = { 10, 6, 18 },
			button = { 34, 18, 50 },
		},
	},
	{
		id = "cosmos",
		name = "Cosmos",
		price = 50,
		blurb = "A comet flies through a nebula, past a ringed planet",
		palette = {
			outline = { 205, 80, 255 },
			edge = { 110, 75, 200 },
			bright = { 255, 220, 245 },
			panel = { 6, 4, 18 },
			button = { 26, 16, 54 },
		},
	},
	-- The dear ones, to save up for: a machine, a monster, a pair of wings and a dragon round
	-- the bar, and the busiest worlds.
	{
		id = "clockwork",
		name = "Clockwork",
		price = 250,
		blurb = "Golden wheels turn as you charge, and it strikes midnight when full",
		palette = {
			outline = { 238, 172, 72 },
			edge = { 158, 108, 44 },
			bright = { 255, 238, 190 },
			panel = { 8, 9, 20 },
			button = { 34, 28, 42 },
		},
	},
	{
		id = "reaper",
		name = "Soul Reaper",
		price = 350,
		blurb = "A scythe full of souls. He laughs when it's full, then eats them",
		palette = {
			outline = { 96, 240, 160 },
			edge = { 92, 116, 100 },
			bright = { 240, 230, 200 },
			panel = { 5, 11, 11 },
			button = { 20, 34, 32 },
		},
	},
	{
		id = "seraph",
		name = "Seraph",
		price = 450,
		blurb = "Wings open feather by feather, then a halo lights up",
		palette = {
			outline = { 255, 176, 160 },
			edge = { 178, 128, 150 },
			bright = { 255, 246, 220 },
			panel = { 16, 10, 28 },
			button = { 52, 36, 72 },
		},
	},
	{
		id = "dragon",
		name = "Dragon Pearl",
		price = 600,
		blurb = "A jade dragon hunts the pearl, catches it, and races round the bar",
		palette = {
			outline = { 255, 92, 66 },
			edge = { 176, 112, 48 },
			bright = { 255, 226, 140 },
			panel = { 16, 4, 8 },
			button = { 58, 14, 22 },
		},
	},
	{
		id = "christmas",
		name = "Silent Night",
		price = 60,
		blurb = "Snow piles up, the lights come on, and a sleigh flies over",
		season = "christmas",
		palette = {
			outline = { 255, 184, 62 },
			edge = { 176, 44, 50 },
			bright = { 255, 242, 208 },
			panel = { 3, 14, 12 },
			button = { 10, 46, 32 },
		},
	},
} :: { Skin }

local byId: { [string]: Skin } = {}
for _, s in HudSkins.LIST do
	byId[s.id] = s
end

-- Any skin by id, the classic one ("") included.
function HudSkins.get(id: string): Skin?
	return byId[id]
end

-- A skin that has to be bought: a known id other than the classic one.
function HudSkins.forSale(id: string): Skin?
	return if id == HudSkins.CLASSIC then nil else byId[id]
end

-- Can it be bought at this time (use workspace:GetServerTimeNow())? Always, unless it
-- belongs to a season.
function HudSkins.onSale(skin: Skin, time: number): boolean
	return skin.season == nil or Season.isOn(skin.season, time)
end

return HudSkins
