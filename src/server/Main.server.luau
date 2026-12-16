--!strict
-- Server entry point.

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")

local RunManager = require("./RunManager")

-- Players ride a client-drawn bike; no characters needed.
Players.CharacterAutoLoads = false

-- Dark scene so the neon reads: black ambient, no shadows, bloom for glow.
Lighting.Ambient = Color3.new(0, 0, 0)
Lighting.OutdoorAmbient = Color3.new(0, 0, 0)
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
bloom.Intensity = 1.2
bloom.Size = 28
bloom.Threshold = 0.6
bloom.Parent = Lighting

RunManager.start()
