--!strict
-- Server entry point.

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")

local FriendScores = require("./FriendScores")
local FilmService = require("./FilmService")
local FriendService = require("./FriendService")
local GhostPool = require("./GhostPool")
local Leaderboards = require("./Leaderboards")
local LookupService = require("./LookupService")
local PlayerLogs = require("./PlayerLogs")
local RaceService = require("./RaceService")
local RunLinks = require("./RunLinks")
local RunManager = require("./RunManager")
local ShopService = require("./ShopService")
local SpectateService = require("./SpectateService")
local Telemetry = require("./Telemetry")
local WeeklyService = require("./WeeklyService")

-- Players ride a client-drawn bike; no characters needed.
Players.CharacterAutoLoads = false

-- Dark scene. A little ambient light so non-neon parts (white wheels) show their
-- colour; a soft bloom so neon glows without washing out the track.
Lighting.Ambient = Color3.fromRGB(140, 140, 150)
Lighting.OutdoorAmbient = Color3.fromRGB(140, 140, 150)
Lighting.Brightness = 0
Lighting.ClockTime = 0
Lighting.GlobalShadows = false
Lighting.EnvironmentDiffuseScale = 0
Lighting.EnvironmentSpecularScale = 0
for _, child in Lighting:GetChildren() do
	if child:IsA("Sky") or child:IsA("Atmosphere") or child:IsA("PostEffect") then
		child:Destroy()
	end
end
local sky = Instance.new("Sky")
sky.StarCount = 0
sky.CelestialBodiesShown = false
sky.Parent = Lighting
local bloom = Instance.new("BloomEffect")
bloom.Intensity = 0.45
bloom.Size = 16
bloom.Threshold = 0.9
bloom.Parent = Lighting
-- A touch more contrast and colour so the neon reads crisper against the black; kept
-- small so dim surfaces stay dim.
local grade = Instance.new("ColorCorrectionEffect")
grade.Contrast = 0.06
grade.Saturation = 0.08
grade.Parent = Lighting

PlayerLogs.start()
Telemetry.start()
ShopService.start()
FriendService.start()
RunManager.start()
GhostPool.start()
RunLinks.start()
RaceService.start()
SpectateService.start()
FilmService.start()
LookupService.start()
Leaderboards.start()
WeeklyService.start()
FriendScores.start()
