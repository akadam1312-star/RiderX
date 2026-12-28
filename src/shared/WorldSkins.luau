--!strict
-- The colours of the game world in every GUI skin (shared/HudSkins): track, obstacles, sky,
-- background and the specks in the air. The scenery itself is in shared/Scenery.
--
-- Rules every palette keeps (tests/WorldSkins.spec):
--  * track you can ride, moving track, crumbling track, things that kill you, phase blocks
--    and shards never look alike, also for colour-blind players. Hazards take the colour
--    opposite the track, so they jump out.
--  * the track is dim enough to read a landing on, with a bright line along the top that
--    stands out from everything behind it, and the sky is dark enough for white text.
-- Cosmetic only.

local HudSkins = require("./HudSkins")

type Rgb = HudSkins.Rgb

export type Palette = {
	track: Rgb,
	crest: Rgb, -- the bright line along the top of the track, where the wheels go
	bed: Rgb, -- the dark underside that cuts the track out from what's behind it
	glow: Rgb, -- the track's colour, dimmed
	mover: Rgb, -- moving ground
	moverCrest: Rgb,
	moverHalo: Rgb, -- spokes of spinning discs
	moverGlow: Rgb,
	crumble: Rgb, -- track that falls away
	crumbleCrest: Rgb,
	spike: Rgb,
	hazardMoving: Rgb, -- spinning / moving spikes
	spinBar: Rgb, -- spinning spiked bars
	zone: Rgb, -- anti-gravity zones
	zoneGlow: Rgb,
	giver: Rgb, -- phase blocks
	shard: Rgb,
	outline: Rgb, -- flip outlines, rings, sparks
	phaseBright: Rgb, -- sparks while phasing
	skyTop: Rgb,
	skyMid: Rgb,
	skyLow: Rgb,
	haze: Rgb, -- mist in front of the distant scenery
	far: Rgb, -- distant scenery
	near: Rgb, -- closer scenery
	detail: Rgb, -- small glowing touches on the scenery
	light: Rgb, -- the brightest thing in the background (moon, sun, bolt)
	ambient: Rgb, -- light on everything that doesn't glow by itself
}

-- The specks drifting far behind the track.
export type Motes = {
	colors: { Rgb },
	min: number, -- studs
	max: number,
	tall: number, -- height over width: 1 = square, 20 = a streak of rain
	round: boolean,
	tumble: boolean, -- turns as it drifts
	rise: number, -- studs/s, down when negative
	wind: number, -- studs/s sideways
	sway: number, -- studs
	twinkle: number, -- 0..1, how much it fades in and out
	opacity: number,
}

export type World = {
	palette: Palette,
	motes: Motes,
	-- What the level hints call these colours ("Grab the teal block").
	giverName: string,
	crumbleName: string,
}

-- The colours a palette is picked from; the halos and glows follow from them.
type Picks = {
	track: Rgb,
	mover: Rgb,
	crumble: Rgb,
	spike: Rgb,
	hazardMoving: Rgb,
	spinBar: Rgb,
	zone: Rgb,
	giver: Rgb,
	shard: Rgb,
	skyTop: Rgb,
	skyMid: Rgb,
	skyLow: Rgb,
	far: Rgb,
	near: Rgb,
	detail: Rgb,
	light: Rgb,
	ambient: Rgb,
}

local function dim(c: Rgb, k: number): Rgb
	return { math.round(c[1] * k), math.round(c[2] * k), math.round(c[3] * k) }
end

local function blend(a: Rgb, b: Rgb, k: number): Rgb
	return { math.round(a[1] + (b[1] - a[1]) * k), math.round(a[2] + (b[2] - a[2]) * k), math.round(a[3] + (b[3] - a[3]) * k) }
end

-- The colour of the line on top of a piece of track: the same colour, well on its way to
-- white, so the road is the clearest line on screen and still says what kind it is.
local function crest(c: Rgb): Rgb
	return blend(c, { 235, 235, 235 }, 0.66)
end

local function palette(id: HudSkins.Id, p: Picks): Palette
	local gui = (HudSkins.get(id) :: HudSkins.Skin).palette
	return {
		track = p.track,
		crest = crest(p.track),
		bed = dim(p.track, 0.1),
		glow = dim(p.track, 0.55),
		mover = p.mover,
		moverCrest = crest(p.mover),
		moverHalo = dim(p.mover, 0.75),
		moverGlow = dim(p.mover, 0.4),
		crumble = p.crumble,
		crumbleCrest = crest(p.crumble),
		spike = p.spike,
		hazardMoving = p.hazardMoving,
		spinBar = p.spinBar,
		zone = p.zone,
		zoneGlow = dim(p.zone, 0.45),
		giver = p.giver,
		shard = p.shard,
		outline = gui.outline,
		phaseBright = gui.bright,
		skyTop = p.skyTop,
		skyMid = p.skyMid,
		skyLow = p.skyLow,
		haze = blend(p.skyMid, p.skyLow, 0.35),
		far = p.far,
		near = p.near,
		detail = p.detail,
		light = p.light,
		ambient = p.ambient,
	}
end

local WORLDS: { [string]: World } = {
	-- The original look: teal glow over black.
	[""] = {
		palette = {
			track = { 0, 150, 170 },
			crest = crest({ 0, 150, 170 }),
			bed = { 0, 15, 17 },
			glow = { 0, 90, 85 },
			mover = { 185, 40, 150 },
			moverCrest = crest({ 185, 40, 150 }),
			moverHalo = { 140, 30, 115 },
			moverGlow = { 70, 15, 60 },
			crumble = { 200, 125, 40 },
			crumbleCrest = crest({ 200, 125, 40 }),
			spike = { 75, 45, 200 },
			hazardMoving = { 240, 55, 95 },
			spinBar = { 105, 70, 255 },
			zone = { 150, 110, 255 },
			zoneGlow = { 60, 35, 140 },
			giver = { 0, 190, 155 },
			shard = { 190, 240, 255 },
			outline = { 0, 230, 255 },
			phaseBright = { 200, 255, 245 },
			skyTop = { 0, 4, 10 },
			skyMid = { 1, 12, 20 },
			skyLow = { 1, 52, 62 },
			haze = { 0, 21, 28 },
			far = { 3, 36, 48 },
			near = { 1, 17, 26 },
			detail = { 0, 90, 85 },
			light = { 0, 150, 170 },
			ambient = { 140, 140, 150 },
		},
		motes = {
			colors = { { 0, 90, 85 }, { 0, 90, 85 }, { 70, 15, 60 } },
			min = 0.18,
			max = 0.4,
			tall = 1,
			round = false,
			tumble = true,
			rise = 0,
			wind = 0,
			sway = 2,
			twinkle = 0,
			opacity = 0.65,
		},
		giverName = "teal",
		crumbleName = "amber",
	},
	-- A forest at night: moss track, thorns in berry purple, fireflies.
	nature = {
		palette = palette("nature", {
			track = { 36, 122, 36 },
			mover = { 7, 98, 243 },
			crumble = { 231, 144, 49 },
			spike = { 151, 38, 176 },
			hazardMoving = { 255, 60, 110 },
			spinBar = { 231, 113, 255 },
			zone = { 175, 150, 255 },
			giver = { 60, 225, 215 },
			shard = { 250, 255, 215 },
			skyTop = { 3, 14, 26 },
			skyMid = { 6, 34, 40 },
			skyLow = { 18, 70, 56 },
			far = { 20, 72, 52 },
			near = { 9, 40, 26 },
			detail = { 235, 120, 165 },
			light = { 126, 140, 100 },
			ambient = { 140, 150, 135 },
		}),
		motes = {
			colors = { { 215, 235, 90 }, { 160, 220, 80 }, { 255, 215, 120 } },
			min = 0.35,
			max = 0.75,
			tall = 1,
			round = true,
			tumble = false,
			rise = 0.5,
			wind = 0,
			sway = 4,
			twinkle = 0.9,
			opacity = 0.75,
		},
		giverName = "aqua",
		crumbleName = "orange",
	},
	-- Under the sea: lit from above, coral spikes, bubbles going up.
	water = {
		palette = palette("water", {
			track = { 20, 115, 220 },
			mover = { 150, 60, 215 },
			crumble = { 221, 195, 135 },
			spike = { 225, 75, 60 },
			hazardMoving = { 245, 42, 134 },
			spinBar = { 248, 112, 71 },
			zone = { 130, 220, 255 },
			giver = { 30, 215, 130 },
			shard = { 240, 248, 255 },
			skyTop = { 8, 62, 104 },
			skyMid = { 3, 28, 62 },
			skyLow = { 0, 9, 28 },
			far = { 12, 74, 112 },
			near = { 10, 84, 92 },
			detail = { 215, 95, 110 },
			light = { 110, 180, 205 },
			ambient = { 130, 145, 160 },
		}),
		motes = {
			colors = { { 120, 195, 235 }, { 80, 150, 215 }, { 170, 225, 245 } },
			min = 0.45,
			max = 1.5,
			tall = 1,
			round = true,
			tumble = false,
			rise = 5,
			wind = 0,
			sway = 1.5,
			twinkle = 0,
			opacity = 0.4,
		},
		giverName = "green",
		crumbleName = "sand",
	},
	-- A blacked-out city with sights sweeping the sky. Red is the safe colour here, so
	-- everything that kills you is cold blue.
	laser = {
		palette = palette("laser", {
			track = { 205, 32, 46 },
			mover = { 240, 145, 25 },
			crumble = { 138, 127, 116 },
			spike = { 55, 125, 255 },
			hazardMoving = { 70, 205, 255 },
			spinBar = { 115, 120, 255 },
			zone = { 255, 150, 190 },
			giver = { 60, 230, 105 },
			shard = { 255, 240, 225 },
			skyTop = { 10, 2, 14 },
			skyMid = { 36, 5, 24 },
			skyLow = { 98, 16, 34 },
			far = { 58, 18, 36 },
			near = { 24, 7, 13 },
			detail = { 185, 30, 42 },
			light = { 175, 30, 42 },
			ambient = { 150, 135, 140 },
		}),
		motes = {
			colors = { { 200, 40, 50 }, { 120, 25, 35 } },
			min = 0.12,
			max = 0.3,
			tall = 1,
			round = false,
			tumble = true,
			rise = 0,
			wind = -4,
			sway = 1,
			twinkle = 0.4,
			opacity = 0.7,
		},
		giverName = "green",
		crumbleName = "grey",
	},
	-- Inside a volcano: lava track, blue-flame spikes, embers.
	molten = {
		palette = palette("molten", {
			track = { 215, 85, 10 },
			mover = { 200, 30, 120 },
			crumble = { 146, 135, 131 },
			spike = { 60, 95, 245 },
			hazardMoving = { 70, 185, 255 },
			spinBar = { 130, 105, 255 },
			zone = { 200, 170, 255 },
			giver = { 0, 215, 165 },
			shard = { 255, 245, 215 },
			skyTop = { 16, 4, 10 },
			skyMid = { 54, 12, 10 },
			skyLow = { 128, 36, 6 },
			far = { 64, 24, 16 },
			near = { 28, 11, 9 },
			detail = { 255, 110, 25 },
			light = { 170, 48, 12 },
			ambient = { 155, 140, 130 },
		}),
		motes = {
			colors = { { 255, 130, 30 }, { 255, 80, 20 }, { 255, 190, 80 } },
			min = 0.22,
			max = 0.65,
			tall = 1,
			round = false,
			tumble = true,
			rise = 7,
			wind = 1.5,
			sway = 2.5,
			twinkle = 0.5,
			opacity = 0.85,
		},
		giverName = "teal",
		crumbleName = "grey",
	},
	-- A cave of black goop with things living in it, and toxic spikes.
	goop = {
		palette = palette("goop", {
			track = { 125, 55, 225 },
			mover = { 225, 50, 130 },
			crumble = { 175, 118, 62 },
			spike = { 110, 200, 35 },
			hazardMoving = { 205, 240, 50 },
			spinBar = { 70, 220, 90 },
			zone = { 150, 175, 255 },
			giver = { 40, 205, 225 },
			shard = { 250, 235, 255 },
			skyTop = { 9, 2, 20 },
			skyMid = { 30, 10, 56 },
			skyLow = { 66, 26, 108 },
			far = { 62, 30, 96 },
			near = { 14, 5, 24 },
			detail = { 190, 150, 255 },
			light = { 105, 62, 160 },
			ambient = { 142, 135, 155 },
		}),
		motes = {
			colors = { { 110, 55, 180 }, { 70, 30, 120 } },
			min = 0.35,
			max = 1.0,
			tall = 1.6,
			round = false,
			tumble = false,
			rise = -3.5,
			wind = 0,
			sway = 0.6,
			twinkle = 0,
			opacity = 0.6,
		},
		giverName = "aqua",
		crumbleName = "brown",
	},
	-- A storm: blue track, spikes the colour of lightning, rain.
	thunder = {
		palette = palette("thunder", {
			track = { 65, 90, 235 },
			mover = { 195, 50, 185 },
			crumble = { 134, 138, 149 },
			spike = { 235, 180, 25 },
			hazardMoving = { 255, 105, 40 },
			spinBar = { 255, 215, 80 },
			zone = { 170, 210, 255 },
			giver = { 30, 215, 170 },
			shard = { 251, 253, 255 },
			skyTop = { 5, 6, 22 },
			skyMid = { 17, 20, 56 },
			skyLow = { 48, 54, 116 },
			far = { 50, 57, 108 },
			near = { 20, 24, 52 },
			detail = { 90, 115, 255 },
			light = { 255, 245, 170 },
			ambient = { 138, 142, 160 },
		}),
		motes = {
			colors = { { 110, 130, 210 }, { 80, 95, 170 } },
			min = 0.12,
			max = 0.2,
			tall = 24,
			round = false,
			tumble = false,
			rise = -75,
			wind = 0,
			sway = 0,
			twinkle = 0,
			opacity = 0.65,
		},
		giverName = "mint",
		crumbleName = "grey",
	},
	-- An old game at sunset: stepped hills, a sliced sun, a snail creeping about.
	arcade = {
		palette = palette("arcade", {
			track = { 32, 165, 87 },
			mover = { 52, 92, 250 },
			crumble = { 244, 143, 48 },
			spike = { 235, 45, 170 },
			hazardMoving = { 235, 34, 54 },
			spinBar = { 225, 104, 255 },
			zone = { 175, 160, 255 },
			giver = { 60, 215, 250 },
			shard = { 255, 240, 140 },
			skyTop = { 12, 5, 34 },
			skyMid = { 36, 12, 62 },
			skyLow = { 112, 28, 88 },
			far = { 84, 34, 112 },
			near = { 40, 16, 66 },
			detail = { 200, 60, 150 },
			light = { 215, 95, 80 },
			ambient = { 148, 140, 155 },
		}),
		motes = {
			colors = { { 255, 235, 80 }, { 255, 90, 190 }, { 90, 210, 230 } },
			min = 0.45,
			max = 0.7,
			tall = 1,
			round = false,
			tumble = false,
			rise = 0,
			wind = -3,
			sway = 0,
			twinkle = 0.8,
			opacity = 0.6,
		},
		giverName = "blue",
		crumbleName = "orange",
	},
	-- Deep space: nebula track, icy spikes, a ringed planet.
	cosmos = {
		palette = palette("cosmos", {
			track = { 181, 40, 193 },
			mover = { 20, 165, 120 },
			crumble = { 154, 138, 115 },
			spike = { 45, 145, 250 },
			hazardMoving = { 255, 135, 40 },
			spinBar = { 90, 200, 255 },
			zone = { 150, 145, 255 },
			giver = { 150, 240, 110 },
			shard = { 255, 240, 250 },
			skyTop = { 3, 2, 12 },
			skyMid = { 14, 8, 38 },
			skyLow = { 58, 24, 96 },
			far = { 58, 40, 104 },
			near = { 26, 17, 54 },
			detail = { 200, 175, 255 },
			light = { 150, 88, 118 },
			ambient = { 142, 138, 158 },
		}),
		motes = {
			colors = { { 255, 255, 255 }, { 200, 180, 255 }, { 255, 200, 230 } },
			min = 0.18,
			max = 0.5,
			tall = 1,
			round = true,
			tumble = false,
			rise = 0,
			wind = -0.6,
			sway = 0,
			twinkle = 0.85,
			opacity = 0.85,
		},
		giverName = "lime",
		crumbleName = "grey",
	},
	-- Inside a giant clock at night: a brass road, spikes of blued steel, dust in the light.
	clockwork = {
		palette = palette("clockwork", {
			track = { 180, 119, 28 },
			mover = { 181, 78, 153 },
			crumble = { 107, 142, 142 },
			spike = { 57, 87, 252 },
			hazardMoving = { 80, 171, 254 },
			spinBar = { 121, 112, 255 },
			zone = { 200, 180, 255 },
			giver = { 38, 218, 130 },
			shard = { 255, 249, 228 },
			skyTop = { 4, 6, 20 },
			skyMid = { 15, 17, 42 },
			skyLow = { 62, 40, 42 },
			far = { 62, 48, 58 },
			near = { 24, 20, 32 },
			detail = { 255, 192, 92 },
			light = { 126, 100, 64 },
			ambient = { 152, 146, 142 },
		}),
		motes = {
			colors = { { 255, 210, 120 }, { 220, 160, 80 }, { 255, 236, 190 } },
			min = 0.18,
			max = 0.45,
			tall = 1,
			round = true,
			tumble = false,
			rise = 0.8,
			wind = 0.6,
			sway = 3,
			twinkle = 0.8,
			opacity = 0.75,
		},
		giverName = "green",
		crumbleName = "grey",
	},
	-- A graveyard under a sick moon: a road of old bone, slate that crumbles, thorns red as
	-- blood, souls about.
	reaper = {
		palette = palette("reaper", {
			track = { 160, 142, 112 },
			mover = { 143, 90, 237 },
			crumble = { 74, 124, 162 },
			spike = { 215, 21, 46 },
			hazardMoving = { 255, 51, 51 },
			spinBar = { 255, 83, 59 },
			zone = { 170, 190, 255 },
			giver = { 48, 234, 130 },
			shard = { 237, 255, 248 },
			skyTop = { 2, 7, 9 },
			skyMid = { 6, 20, 22 },
			skyLow = { 20, 56, 48 },
			far = { 24, 46, 46 },
			near = { 8, 17, 19 },
			detail = { 110, 240, 170 },
			light = { 70, 106, 92 },
			ambient = { 138, 150, 146 },
		}),
		motes = {
			colors = { { 120, 240, 180 }, { 190, 255, 220 }, { 80, 170, 130 } },
			min = 0.3,
			max = 0.8,
			tall = 2.4,
			round = false,
			tumble = false,
			rise = 3,
			wind = 0.5,
			sway = 2.5,
			twinkle = 0.9,
			opacity = 0.6,
		},
		giverName = "green",
		crumbleName = "slate",
	},
	-- Above the clouds as the sun comes up: a road of rose gold, spikes of deep blue glass.
	seraph = {
		palette = palette("seraph", {
			track = { 225, 108, 104 },
			mover = { 21, 160, 171 },
			crumble = { 172, 164, 64 },
			spike = { 41, 61, 235 },
			hazardMoving = { 71, 140, 255 },
			spinBar = { 95, 110, 255 },
			zone = { 230, 200, 255 },
			giver = { 89, 242, 170 },
			shard = { 253, 253, 235 },
			skyTop = { 18, 14, 48 },
			skyMid = { 50, 32, 78 },
			skyLow = { 118, 62, 88 },
			far = { 96, 70, 118 },
			near = { 50, 36, 78 },
			detail = { 255, 216, 160 },
			light = { 148, 110, 98 },
			ambient = { 160, 148, 158 },
		}),
		motes = {
			colors = { { 255, 240, 210 }, { 255, 214, 190 }, { 230, 210, 255 } },
			min = 0.25,
			max = 0.6,
			tall = 2.6,
			round = false,
			tumble = true,
			rise = -1.6,
			wind = -1,
			sway = 3.5,
			twinkle = 0.5,
			opacity = 0.75,
		},
		giverName = "mint",
		crumbleName = "mustard",
	},
	-- A night of lanterns: a jade road, spikes of red lacquer, petals on the wind.
	dragon = {
		palette = palette("dragon", {
			track = { 17, 136, 93 },
			mover = { 69, 90, 235 },
			crumble = { 202, 163, 103 },
			spike = { 247, 44, 36 },
			hazardMoving = { 245, 71, 164 },
			spinBar = { 255, 92, 37 },
			zone = { 200, 170, 255 },
			giver = { 110, 229, 255 },
			shard = { 252, 255, 233 },
			skyTop = { 9, 5, 26 },
			skyMid = { 30, 12, 44 },
			skyLow = { 96, 34, 52 },
			far = { 66, 34, 58 },
			near = { 28, 13, 28 },
			detail = { 255, 184, 92 },
			light = { 134, 97, 76 },
			ambient = { 152, 140, 146 },
		}),
		motes = {
			colors = { { 255, 150, 180 }, { 255, 190, 200 }, { 230, 110, 150 } },
			min = 0.3,
			max = 0.7,
			tall = 1.5,
			round = false,
			tumble = true,
			rise = -3,
			wind = -5,
			sway = 3,
			twinkle = 0,
			opacity = 0.8,
		},
		giverName = "sky blue",
		crumbleName = "tan",
	},
	-- A village on Christmas Eve: a frozen road under fresh snow, everything that kills you
	-- in candy cane red, golden gingerbread that crumbles.
	christmas = {
		palette = palette("christmas", {
			track = { 84, 136, 186 },
			mover = { 150, 62, 205 },
			crumble = { 214, 158, 36 },
			spike = { 222, 32, 48 },
			hazardMoving = { 255, 62, 84 },
			spinBar = { 255, 91, 86 },
			zone = { 190, 170, 255 },
			giver = { 40, 214, 136 },
			shard = { 255, 244, 196 },
			skyTop = { 3, 6, 20 },
			skyMid = { 9, 21, 46 },
			skyLow = { 28, 58, 84 },
			far = { 44, 72, 104 },
			near = { 10, 34, 36 },
			detail = { 255, 184, 88 },
			light = { 132, 138, 126 },
			ambient = { 146, 146, 156 },
		}),
		motes = {
			colors = { { 235, 242, 255 }, { 200, 218, 245 }, { 170, 195, 230 } },
			min = 0.35,
			max = 1.0,
			tall = 1,
			round = true,
			tumble = false,
			rise = -6,
			wind = -2,
			sway = 2.5,
			twinkle = 0,
			opacity = 0.75,
		},
		giverName = "green",
		crumbleName = "gold",
	},
}

local WorldSkins = {}

function WorldSkins.has(id: string): boolean
	return WORLDS[id] ~= nil
end

-- The world of a GUI skin; the classic one for a skin without its own.
function WorldSkins.get(id: string): World
	return WORLDS[id] or WORLDS[HudSkins.CLASSIC]
end

-- Hints say "[giver]" and "[crumble]" where they mean a colour ("[Crumble]" to start a
-- sentence), so they stay true whatever skin is on.
function WorldSkins.hint(id: string, text: string): string
	local w = WorldSkins.get(id)
	local function capital(s: string): string
		return string.upper(string.sub(s, 1, 1)) .. string.sub(s, 2)
	end
	local names: { [string]: string } = {
		giver = w.giverName,
		crumble = w.crumbleName,
		Giver = capital(w.giverName),
		Crumble = capital(w.crumbleName),
	}
	return (string.gsub(text, "%[(%a+)%]", names))
end

return WorldSkins
