--!strict
-- The colours of the game world for the GUI skin that's on (shared/WorldSkins).
-- World.colors is one table that is refilled when the skin changes, so read it when you
-- make or paint something (World.colors.track) and don't keep the colours. Parts that are
-- already standing need repainting: use Skin.bind for that; this module hears about a new
-- skin before anything that requires it.

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HudSkins = require(ReplicatedStorage.Shared.HudSkins)
local Skin = require("./Skin")
local WorldSkins = require(ReplicatedStorage.Shared.WorldSkins)

export type Colors = {
	track: Color3,
	crest: Color3,
	bed: Color3,
	glow: Color3,
	mover: Color3,
	moverCrest: Color3,
	moverHalo: Color3,
	moverGlow: Color3,
	crumble: Color3,
	crumbleCrest: Color3,
	spike: Color3,
	hazardMoving: Color3,
	spinBar: Color3,
	zone: Color3,
	zoneGlow: Color3,
	giver: Color3,
	shard: Color3,
	outline: Color3,
	phaseBright: Color3,
	skyTop: Color3,
	skyMid: Color3,
	skyLow: Color3,
	haze: Color3,
}

local World = {}

function World.rgb(c: HudSkins.Rgb): Color3
	return Color3.fromRGB(c[1], c[2], c[3])
end

local rgb = World.rgb

local function colorsOf(p: WorldSkins.Palette): Colors
	return {
		track = rgb(p.track),
		crest = rgb(p.crest),
		bed = rgb(p.bed),
		glow = rgb(p.glow),
		mover = rgb(p.mover),
		moverCrest = rgb(p.moverCrest),
		moverHalo = rgb(p.moverHalo),
		moverGlow = rgb(p.moverGlow),
		crumble = rgb(p.crumble),
		crumbleCrest = rgb(p.crumbleCrest),
		spike = rgb(p.spike),
		hazardMoving = rgb(p.hazardMoving),
		spinBar = rgb(p.spinBar),
		zone = rgb(p.zone),
		zoneGlow = rgb(p.zoneGlow),
		giver = rgb(p.giver),
		shard = rgb(p.shard),
		outline = rgb(p.outline),
		phaseBright = rgb(p.phaseBright),
		skyTop = rgb(p.skyTop),
		skyMid = rgb(p.skyMid),
		skyLow = rgb(p.skyLow),
		haze = rgb(p.haze),
	}
end

World.colors = colorsOf(WorldSkins.get(HudSkins.CLASSIC).palette)

function World.motes(): WorldSkins.Motes
	return WorldSkins.get(Skin.id()).motes
end

Skin.bind(function()
	local p = WorldSkins.get(Skin.id()).palette
	local target = World.colors :: any
	for name, color in colorsOf(p) :: any do
		target[name] = color
	end
	-- Only on this player's screen: tints the ride and everything else that doesn't glow.
	local light = rgb(p.ambient)
	Lighting.Ambient = light
	Lighting.OutdoorAmbient = light
end)

return World
