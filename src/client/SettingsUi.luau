--!strict
-- The SETTINGS panel: one row per setting, each a switch. They are saved with the profile
-- (shared/Settings), so they follow the player to every server.

local Graphics = require("./Graphics")
local Hud = require("./Hud")
local Look = require("./Look")
local Motion = require("./Motion")
local Music = require("./Music")
local Remotes = require("./Remotes")
local Skin = require("./Skin")

local SettingsUi = {}

local ROW_TOP, ROW_HEIGHT, ROW_PITCH = 0.25, 0.3, 0.35

type Switch = { text: string, lit: boolean }

-- A row with a name, a line about it and a button showing the setting. Returns a function
-- that draws the button.
local function row(panel: Frame, index: number, name: string, about: string, onTap: () -> ()): (Switch) -> ()
	local f = Instance.new("Frame")
	f.Name = name
	f.Size = UDim2.fromScale(0.92, ROW_HEIGHT)
	f.Position = UDim2.fromScale(0.04, ROW_TOP + (index - 1) * ROW_PITCH)
	f.BackgroundColor3 = Look.CARD
	f.ZIndex = 6
	f.Parent = panel
	local edge, light = Look.card(f, Skin.colors().outline, 0.2)
	light.BackgroundTransparency = 0.85
	Look.text(f, "Name", name, UDim2.fromScale(0.55, 0.36), UDim2.fromScale(0.05, 0.15))
	Look.quiet(f, "About", about, UDim2.fromScale(0.58, 0.22), UDim2.fromScale(0.05, 0.6), Look.SUB)
	local b, buttonEdge =
		Look.newButton(f, "Switch", "", UDim2.fromScale(0.27, 0.6), UDim2.fromScale(0.68, 0.2), Skin.colors().outline, true)
	b.Activated:Connect(function()
		onTap()
	end)

	local shown: Switch = { text = "", lit = false }
	local function draw(s: Switch)
		shown = s
		b.Text = s.text
		Look.paint(b, if s.lit then Skin.colors().outline else Look.SUB, s.lit)
		buttonEdge.Color = if s.lit then Skin.colors().bright else Look.SUB
	end
	Skin.bind(function(colors)
		edge.Color = colors.outline
		light.BackgroundColor3 = colors.outline
		draw(shown)
	end)
	return draw
end

function SettingsUi.build(hud: Hud.Hud)
	local panel = Hud.panel(hud, "SettingsPanel")
	panel.Size = UDim2.fromScale(0.5, 0.52)
	Look.text(panel, "Title", "SETTINGS", UDim2.fromScale(0.5, 0.11), UDim2.fromScale(0.04, 0.045)).FontFace = Look.TITLE
	Look.header(panel, 0.46, 0.19)

	local music = row(panel, 1, "MUSIC", "Sound effects stay on", function()
		Music.setMuted(not Music.isMuted())
		Remotes.Shop:FireServer("setting", "music", not Music.isMuted())
	end)
	Music.bind(function(muted)
		music({ text = if muted then "OFF" else "ON", lit = not muted })
	end)

	local graphics = row(panel, 2, "GRAPHICS", "LOW runs smoother on slower phones", function()
		Graphics.setLow(not Graphics.isLow())
		Remotes.Shop:FireServer("setting", "lowGraphics", Graphics.isLow())
	end)
	Graphics.bind(function(low)
		graphics({ text = if low then "LOW" else "HIGH", lit = not low })
	end)

	Hud.onPanelOpen(panel, function()
		for i, name in { "MUSIC", "GRAPHICS" } do
			Motion.slideIn(panel:FindFirstChild(name) :: GuiObject, UDim2.fromScale(0, 0.3), 0.06 * i)
		end
	end)
end

return SettingsUi
