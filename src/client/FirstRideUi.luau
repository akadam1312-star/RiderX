--!strict
-- The PICK YOUR FIRST RIDE card: shown once, after a level, to players who can pay for a
-- ride and still have only the one they started with (shared/FirstRide says who).
-- RunController opens it in place of going on. Picking a ride buys it and rides on with it;
-- LATER just rides on.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local BikeView = require("./BikeView")
local FirstRide = require(ReplicatedStorage.Shared.FirstRide)
local GlassFx = require("./GlassFx")
local Hud = require("./Hud")
local Look = require("./Look")
local Motion = require("./Motion")
local Skin = require("./Skin")
local Theme = require("./Theme")
local Vehicles = require(ReplicatedStorage.Shared.Vehicles)

local FirstRideUi = {}

export type Callbacks = {
	pick: (string) -> (), -- a ride's id
	later: () -> (),
}

type Card = { button: TextButton, preview: ViewportFrame, id: string, view: BikeView.BikeView? }

local WIDTH, HEIGHT = 0.66, 0.76 -- of the screen
local SETTLE = 0.6 -- seconds before the buttons work, so a tap meant to go on can't buy one
local EDGE, GAP = 0.04, 0.025 -- round and between the rides, of the card's width
local PREVIEW_FOV = 9 -- degrees: closer than in the shop, which has to fit every ride
local PREVIEW_LIGHT = Color3.fromRGB(150, 150, 160)

local hudRef: Hud.Hud? = nil
local panel: Frame? = nil
local kicker: TextLabel? = nil
local shards: TextLabel? = nil
local cards: { Card } = {}
local openedAt = 0

local function centred(parent: Instance, name: string, value: string, size: UDim2, y: number, color: Color3?): TextLabel
	local l = Look.text(parent, name, value, size, UDim2.fromScale((1 - size.X.Scale) / 2, y), color)
	l.TextXAlignment = Enum.TextXAlignment.Center
	return l
end

function FirstRideUi.isOpen(): boolean
	local p = panel
	return p ~= nil and Hud.isPanelOpen(p)
end

function FirstRideUi.close()
	local hud = hudRef
	if hud and FirstRideUi.isOpen() then
		Hud.closePanels(hud)
	end
end

-- `done`: the level just finished, like "LEVEL 2". `balance`: the shards to spend.
function FirstRideUi.open(done: string, balance: number)
	local hud, p, k, s = hudRef, panel, kicker, shards
	if not (hud and p and k and s) then
		return
	end
	k.Text = `{done} COMPLETE!`
	s.Text = `You have {balance} shards`
	openedAt = os.clock()
	Hud.openPanel(hud, p)
	local buttons: { GuiObject } = {}
	for _, c in cards do
		table.insert(buttons, c.button)
	end
	Motion.cascade(buttons, UDim2.fromScale(0, 0.25))
end

local function rideCard(p: Frame, index: number, id: string): Card
	local v = Vehicles.get(id) :: Vehicles.Vehicle
	local outline = Skin.colors().outline
	local width = (1 - 2 * EDGE - (#FirstRide.RIDES - 1) * GAP) / #FirstRide.RIDES
	local b = Instance.new("TextButton")
	b.Name = id
	b.Text = ""
	b.AutoButtonColor = false
	b.BackgroundColor3 = Look.CARD
	b.Size = UDim2.fromScale(width, 0.52)
	b.Position = UDim2.fromScale(EDGE + (index - 1) * (width + GAP), 0.26)
	b.ZIndex = 7
	local edge, light = Look.card(b, outline, 0.085)
	b.Parent = p
	Motion.centre(b)
	Motion.button(b, { hover = 1.04 })
	GlassFx.breakable(b)

	local preview = Instance.new("ViewportFrame")
	preview.Name = "Preview"
	preview.Size = UDim2.fromScale(0.94, 0.6)
	preview.Position = UDim2.fromScale(0.03, 0.04)
	preview.BackgroundTransparency = 1
	preview.Ambient = PREVIEW_LIGHT
	preview.LightColor = Color3.new(1, 1, 1)
	preview.ZIndex = 8
	preview.Parent = b
	local world = Instance.new("WorldModel")
	world.Parent = preview
	BikeView.previewCamera(preview).FieldOfView = PREVIEW_FOV

	centred(b, "Name", string.upper(v.name), UDim2.fromScale(0.9, 0.115), 0.65)
	centred(b, "Price", `{v.price} shards`, UDim2.fromScale(0.8, 0.095), 0.82, Theme.shard)
	Skin.bind(function(colors)
		edge.Color = colors.outline
		light.BackgroundColor3 = colors.outline
	end)
	return { button = b, preview = preview, id = id, view = nil }
end

function FirstRideUi.build(hud: Hud.Hud, cb: Callbacks)
	hudRef = hud
	local p = Hud.panel(hud, "FirstRide")
	p.Size = UDim2.fromScale(WIDTH, HEIGHT)
	panel = p
	local over = centred(p, "Done", "", UDim2.fromScale(0.8, 0.055), 0.045, Theme.star)
	over.FontFace = Look.BODY
	kicker = over
	centred(p, "Title", "PICK YOUR FIRST RIDE", UDim2.fromScale(0.9, 0.105), 0.115).FontFace = Look.TITLE

	-- The buttons can still be hit while the card slides away.
	local function ready(): boolean
		return FirstRideUi.isOpen() and os.clock() - openedAt >= SETTLE
	end
	for i, id in FirstRide.RIDES do
		local c = rideCard(p, i, id)
		table.insert(cards, c)
		c.button.Activated:Connect(function(input: InputObject)
			if ready() then
				GlassFx.shatter(c.button, input)
				FirstRideUi.close()
				cb.pick(id)
			end
		end)
	end

	local balance = Look.quiet(p, "Shards", "", UDim2.fromScale(0.45, 0.055), UDim2.fromScale(EDGE, 0.872), Look.SUB)
	shards = balance
	local later, laterEdge =
		Look.newButton(p, "Later", "LATER", UDim2.fromScale(0.2, 0.08), UDim2.fromScale(1 - EDGE - 0.2, 0.86), Look.SUB, false)
	laterEdge.Color = Look.SUB
	laterEdge.Transparency = 0.5
	local function skip()
		if ready() then
			FirstRideUi.close()
			cb.later()
		end
	end
	later.Activated:Connect(skip)
	Hud.setBack(p, skip)

	-- The rides are built the first time the card is up, one a frame, and turn while it is.
	local clock = 0
	local turning: RBXScriptConnection? = nil
	p:GetPropertyChangedSignal("Visible"):Connect(function()
		if turning then
			turning:Disconnect()
			turning = nil
		end
		if not p.Visible then
			return
		end
		turning = RunService.RenderStepped:Connect(function(dt: number)
			clock += dt
			for i, c in cards do
				local view = c.view
				if not view then
					view = BikeView.new(false, c.id, c.preview:FindFirstChildOfClass("WorldModel"))
					c.view = view
					BikeView.placeStatic(view, CFrame.new())
					return
				end
				if not Motion.reduced() then
					local t = clock + i * 0.7
					local turn = CFrame.Angles(0, math.sin(t * 1.4) * 0.5, 0)
					BikeView.placeStatic(view, CFrame.new(0, math.sin(t * 2.4) * 0.08, 0) * turn, 0.6, t)
				end
			end
		end)
	end)
end

return FirstRideUi
