--!strict
-- For finding out why the car sometimes drives on by itself: what the game thinks is held,
-- what the device says, and the last presses. Only for debug users and whoever owns the
-- game. Take it out once the cause is known.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage.Shared.Config)
local InputController = require("./InputController")
local Look = require("./Look")
local Types = require(ReplicatedStorage.Shared.Types)

local HoldReadout = {}

local REFRESH = 0.1 -- seconds between updates

local label: TextLabel? = nil
local heldSince: number? = nil
local nextAt = 0

local function build(): TextLabel?
	local me = Players.LocalPlayer
	local playerGui = me and me:FindFirstChildOfClass("PlayerGui")
	if not playerGui then
		return nil
	end
	local gui = Instance.new("ScreenGui")
	gui.Name = "HoldReadout"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 50
	gui.Parent = playerGui
	local l = Instance.new("TextLabel")
	l.Active = false -- never takes a click meant for the ride
	l.AutomaticSize = Enum.AutomaticSize.XY
	l.Position = UDim2.fromScale(0.02, 0.3)
	l.BackgroundColor3 = Look.INK
	l.BackgroundTransparency = 0.4
	l.FontFace = Look.BODY
	l.TextSize = 14
	l.TextColor3 = Look.SUB
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.Parent = gui
	return l
end

function HoldReadout.update(shown: boolean, s: Types.BikeState?)
	local now = os.clock()
	local held = InputController.heldNames()
	if #held == 0 then
		heldSince = nil
	elseif heldSince == nil then
		heldSince = now
	end
	local me = Players.LocalPlayer
	if not shown or (me and table.find(Config.CREW, string.lower(me.Name))) then -- they film, and this would be in every shot
		if label then
			label.Visible = false
		end
		return
	end
	local l = label or build()
	label = l
	if not l then
		return
	end
	l.Visible = true
	if now < nextAt then
		return
	end
	nextAt = now + REFRESH

	local since = heldSince
	local lines: { string } = {
		if since then string.format("GAME: holding %s for %.1f s", table.concat(held, " + "), now - since) else "GAME: nothing held",
		`ROBLOX: {InputController.deviceSays()}`,
	}
	if s then
		table.insert(
			lines,
			string.format(
				"CAR: %s, %s, speed %.0f, spin %.1f",
				s.status,
				if s.grounded then "on the ground" else "in the air",
				if s.grounded then s.speed else s.vx,
				s.angVel
			)
		)
	end
	local cursor = UserInputService:GetMouseLocation()
	local camera = workspace.CurrentCamera
	local size = if camera then camera.ViewportSize else Vector2.zero
	table.insert(lines, string.format("CURSOR: %.0f, %.0f of %.0f x %.0f", cursor.X, cursor.Y, size.X, size.Y))
	for _, e in InputController.recent() do
		table.insert(lines, string.format("%.1f s ago: %s", now - e.at, e.what))
	end
	l.Text = table.concat(lines, "\n")
end

return HoldReadout
