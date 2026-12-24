--!strict
-- Palette: cyan track, indigo spikes, teal glow over black.
-- Kept deliberately dim so the landing surface and the flip effects stay readable;
-- only the flip outlines and phase are allowed to be bright. HUD text is white with a bright outline.

local Theme = {
	track = Color3.fromRGB(0, 150, 170), -- neon, dim
	trackHalo = Color3.fromRGB(0, 120, 140),
	bike = Color3.fromRGB(0, 130, 155), -- neon, really dim glow
	outline = Color3.fromRGB(0, 230, 255), -- flip outline pops (bright on purpose)
	wheel = Color3.fromRGB(255, 255, 255), -- the white of the wheel fire (shared/FlameShape), so they are one when lit
	ghostWheel = Color3.fromRGB(170, 182, 182),
	spike = Color3.fromRGB(75, 45, 200),
	-- Anything that moves gets its own colour so you can tell it apart at a glance.
	mover = Color3.fromRGB(185, 40, 150), -- moving ground, dim magenta
	moverHalo = Color3.fromRGB(140, 30, 115),
	moverGlow = Color3.fromRGB(70, 15, 60),
	-- Crumbling track: dim amber, so it reads as "not solid ground" next to the cyan.
	crumble = Color3.fromRGB(200, 125, 40),
	crumbleHalo = Color3.fromRGB(150, 90, 25),
	crumbleGlow = Color3.fromRGB(70, 40, 10),
	hazardMoving = Color3.fromRGB(240, 55, 95), -- spinning / moving spikes
	spinBar = Color3.fromRGB(105, 70, 255), -- spinning spiked bars you time going under (indigo)
	zone = Color3.fromRGB(150, 110, 255), -- anti-gravity zones: soft violet outline
	zoneGlow = Color3.fromRGB(60, 35, 140),
	giver = Color3.fromRGB(0, 190, 155),
	shard = Color3.fromRGB(190, 240, 255), -- collectible shards: pale ice white
	star = Color3.fromRGB(255, 214, 110), -- level star ratings: warm gold, the one gold on screen
	glow = Color3.fromRGB(0, 90, 85),
	ghost = Color3.fromRGB(180, 255, 250),
	finish = Color3.fromRGB(220, 230, 230),
	text = Color3.fromRGB(255, 255, 255),
	textStroke = Color3.fromRGB(0, 230, 255), -- bright outline round all text
	phaseBright = Color3.fromRGB(200, 255, 245), -- meter while phasing
	blood = Color3.fromRGB(122, 4, 14), -- behind the black and white of the Thousand Cuts win animation
	background = Color3.fromRGB(0, 0, 0),
	silhouette = Color3.fromRGB(0, 22, 26),
}

return Theme
