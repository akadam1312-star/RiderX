--!strict
-- DARE A FRIEND: one small button at the edge of the screen after a level or an infinite
-- run. It makes a link to race your best run there (server/RunLinks). It's out of the way of
-- the numbers, and a press anywhere else goes on as always. How it went shows on the button.

local Hud = require("./Hud")
local Look = require("./Look")
local Motion = require("./Motion")
local Remotes = require("./Remotes")
local Skin = require("./Skin")

local ShareUi = {}

local LABEL = "DARE A FRIEND"
local WAIT = 3 -- seconds before it can be pressed again

local button: TextButton? = nil
local course = ""
local pressedAt = -math.huge

function ShareUi.build(hud: Hud.Hud)
	-- In the column under LEVELS; client/Clips has the place below it.
	local b, edge = Look.newButton(
		hud.gui,
		"DareFriend",
		LABEL,
		UDim2.new(0.09, 40, 0.03, 26),
		UDim2.new(0.89, -40, 0.27, 0),
		Skin.colors().outline,
		false
	)
	b.Visible = false
	Skin.bind(function(colors)
		Look.paint(b, colors.outline, false)
		edge.Color = colors.outline
	end)
	b.Activated:Connect(function()
		if os.clock() - pressedAt >= WAIT then
			pressedAt = os.clock()
			b.Text = "ONE MOMENT"
			Remotes.RunLink:FireServer("share", course)
		end
	end)
	button = b
end

function ShareUi.show(levelId: string)
	local b = button
	if b then
		course = levelId
		b.Text = LABEL
		b.Visible = true
		Motion.slideIn(b, UDim2.fromScale(0.3, 0))
	end
end

-- What came of it.
function ShareUi.answer(text: string)
	local b = button
	if b then
		b.Text = text
	end
end

function ShareUi.clear()
	local b = button
	if b then
		b.Visible = false
	end
end

return ShareUi
