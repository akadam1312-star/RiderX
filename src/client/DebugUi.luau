--!strict
-- Debug menu. The button only shows when the server says this player is a debug
-- user (adam's account, or anyone in Studio); the server checks every action again.

local Hud = require("./Hud")
local Remotes = require("./Remotes")
local Theme = require("./Theme")

local DebugUi = {}

local ACTIONS = {
	{ id = "shards100", label = "+100 SHARDS" },
	{ id = "xp500", label = "+500 XP" },
	{ id = "unlockAll", label = "UNLOCK ALL RIDES" },
	{ id = "resetShards", label = "RESET PICKED-UP SHARDS" },
	{ id = "resetAll", label = "RESET MY PROFILE" },
}

local button: TextButton? = nil

function DebugUi.build(hud: Hud.Hud)
	local b = Hud.topButton(hud, "DebugButton", "DEBUG", 3)
	b.Visible = false
	button = b
	local panel = Hud.panel(hud, "DebugPanel")
	panel.Size = UDim2.fromScale(0.3, 0.55)
	local list = Instance.new("UIListLayout")
	list.Padding = UDim.new(0.03, 0)
	list.HorizontalAlignment = Enum.HorizontalAlignment.Center
	list.VerticalAlignment = Enum.VerticalAlignment.Center
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Parent = panel
	for i, action in ACTIONS do
		local a = Instance.new("TextButton")
		a.Name = action.id
		a.LayoutOrder = i
		a.Size = UDim2.fromScale(0.85, 0.14)
		a.BackgroundColor3 = Color3.fromRGB(40, 10, 30)
		a.Text = action.label
		a.TextColor3 = Theme.text
		a.Font = Enum.Font.GothamBlack
		a.TextScaled = true
		a.ZIndex = 6
		a.Parent = panel
		local stroke = Instance.new("UIStroke")
		stroke.Color = Theme.hazardMoving
		stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		stroke.Parent = a
		local pad = Instance.new("UIPadding")
		pad.PaddingTop = UDim.new(0.2, 0)
		pad.PaddingBottom = UDim.new(0.2, 0)
		pad.Parent = a
		a.Activated:Connect(function()
			Remotes.Debug:FireServer(action.id)
		end)
	end
	b.Activated:Connect(function()
		local open = not panel.Visible
		Hud.closePanels(hud)
		panel.Visible = open
	end)
end

function DebugUi.setAllowed(allowed: boolean)
	if button then
		button.Visible = allowed
	end
end

return DebugUi
