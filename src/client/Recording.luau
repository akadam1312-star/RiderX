--!strict
-- Recording mode, for filming trailers. Only for debug users and whoever owns the game,
-- and only on their own screen: the server knows nothing about it and nothing is saved.
--   R  on or off (not while the main menu is up); on a phone CLEAN SCREEN in client/FilmUi
--   T  next GUI skin (and with it the world's colours), without owning it
--   Y  next ride, the rarest first, without owning it
-- While it is on, the buttons, corner texts, ghost, mouse pointer and Roblox's own
-- buttons are gone, and the camera frames the ride for a vertical crop from the middle
-- of the screen. The score, phase bar and flip counts stay: they are part of the game.
-- So does the PHASE button on a phone, which you can't ride without.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")
local UserInputService = game:GetService("UserInputService")

local CameraController = require("./CameraController")
local DebugUi = require("./DebugUi")
local Hud = require("./Hud")
local HudSkins = require(ReplicatedStorage.Shared.HudSkins)
local MenuUi = require("./MenuUi")
local Vehicles = require(ReplicatedStorage.Shared.Vehicles)

export type Callbacks = {
	setVehicle: (string) -> (),
	restore: () -> (), -- put your own ride and skin back on
}

local Recording = {}

-- Turn it on or off, as R does. Set by Recording.start.
Recording.toggle = function() end

local on = false
local skinId: string? = nil
local rideId: string? = nil

-- Every ride with its recolor right after it. Secret rides are left out, so that none ends
-- up in a trailer by accident; to film one, equip it in the inventory.
local RIDES: { string } = {}
for i = #Vehicles.RARITY_ORDER, 1, -1 do
	for _, v in Vehicles.LIST do
		if v.rarity == Vehicles.RARITY_ORDER[i] then
			table.insert(RIDES, v.id)
			local recolor = Vehicles.recolorOf(v.id)
			if recolor then
				table.insert(RIDES, recolor.id)
			end
		end
	end
end

-- Debug users and whoever owns the game.
function Recording.isAllowed(): boolean
	local me = Players.LocalPlayer
	local owner = game.CreatorType == Enum.CreatorType.User and me ~= nil and me.UserId == game.CreatorId
	return DebugUi.isAllowed() or owner
end

local function setRobloxUi(shown: boolean)
	UserInputService.MouseIconEnabled = shown
	-- Roblox may not be ready for these yet; then its buttons just stay.
	pcall(function()
		StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.All, shown)
	end)
	pcall(function()
		StarterGui:SetCore("TopbarEnabled", shown)
	end)
end

function Recording.isOn(): boolean
	return on
end

-- The skin and ride being filmed, or nil for your own.
function Recording.skin(): string?
	return skinId
end

function Recording.ride(): string?
	return rideId
end

function Recording.start(hud: Hud.Hud, cb: Callbacks)
	local function toggle()
		on = not on
		if on then
			Hud.closePanels(hud)
		end
		Hud.setRecording(hud, on)
		MenuUi.refreshRideHud()
		CameraController.setVertical(on)
		setRobloxUi(not on)
		if not on then
			skinId = nil
			rideId = nil
			cb.restore()
		end
	end

	Recording.toggle = toggle

	UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
		if processed or MenuUi.isOpen() or not Recording.isAllowed() then
			return
		end
		if input.KeyCode == Enum.KeyCode.R then
			toggle()
		elseif on and input.KeyCode == Enum.KeyCode.T then
			local at = 0
			for i, s in HudSkins.LIST do
				if s.id == hud.phaseBar.skinId then
					at = i
				end
			end
			local nextSkin = HudSkins.LIST[at % #HudSkins.LIST + 1].id
			skinId = nextSkin
			Hud.setSkin(hud, nextSkin)
		elseif on and input.KeyCode == Enum.KeyCode.Y then
			local at = if rideId then table.find(RIDES, rideId) or 0 else 0
			local nextRide = RIDES[at % #RIDES + 1]
			rideId = nextRide
			cb.setVehicle(nextRide)
		end
	end)
end

return Recording
