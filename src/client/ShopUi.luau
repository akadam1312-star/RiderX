--!strict
-- The shop: a SHOP button opens a grid of every ride, grouped by rarity, each with a
-- live 3D preview. Click a ride to buy it (with shards) or to ride it if you own it.
-- The server decides; this only asks and shows the profile it sends back.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BikeView = require("./BikeView")
local Hud = require("./Hud")
local Remotes = require("./Remotes")
local Theme = require("./Theme")
local Vehicles = require(ReplicatedStorage.Shared.Vehicles)

export type View = {
	shards: number,
	owned: { string },
	equipped: string,
}

type Card = {
	vehicle: Vehicles.Vehicle,
	button: TextButton,
	status: TextLabel,
	stroke: UIStroke,
}

local ShopUi = {}

local FONT = Enum.Font.GothamBlack
local cards: { Card } = {}
local balance: TextLabel? = nil

local function rgb(c: { number }): Color3
	return Color3.fromRGB(c[1], c[2], c[3])
end

local function text(parent: Instance, name: string, value: string, size: UDim2, pos: UDim2, color: Color3?): TextLabel
	local l = Instance.new("TextLabel")
	l.Name = name
	l.BackgroundTransparency = 1
	l.Size = size
	l.Position = pos
	l.Font = FONT
	l.TextScaled = true
	l.TextColor3 = color or Theme.text
	l.Text = value
	l.ZIndex = 7
	l.Parent = parent
	return l
end

local function preview(parent: Instance, vehicleId: string)
	local frame = Instance.new("ViewportFrame")
	frame.Name = "Preview"
	frame.Size = UDim2.fromScale(1, 0.62)
	frame.BackgroundTransparency = 1
	frame.Ambient = Color3.fromRGB(150, 150, 160)
	frame.LightColor = Color3.new(1, 1, 1)
	frame.ZIndex = 7
	frame.Parent = parent
	local world = Instance.new("WorldModel")
	world.Parent = frame
	local camera = Instance.new("Camera")
	camera.FieldOfView = 30
	camera.CFrame = CFrame.lookAt(Vector3.new(0, 0.6, 15), Vector3.new(0, 0.6, 0))
	camera.Parent = frame
	frame.CurrentCamera = camera
	local view = BikeView.new(false, vehicleId, world)
	BikeView.placeStatic(view, CFrame.new())
end

function ShopUi.build(hud: Hud.Hud)
	local button = Hud.topButton(hud, "ShopButton", "SHOP", 1)
	local panel = Hud.panel(hud, "ShopPanel")

	balance = text(panel, "Balance", "", UDim2.fromScale(0.5, 0.06), UDim2.fromScale(0.03, 0.02), Theme.text)
	local b = balance :: TextLabel
	b.TextXAlignment = Enum.TextXAlignment.Left
	text(
		panel,
		"Help",
		"Shards come from finishing levels. Each one only counts once.",
		UDim2.fromScale(0.6, 0.035),
		UDim2.fromScale(0.37, 0.035)
	).TextXAlignment =
		Enum.TextXAlignment.Right

	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = "Rides"
	scroll.Size = UDim2.fromScale(0.96, 0.86)
	scroll.Position = UDim2.fromScale(0.02, 0.11)
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.ScrollBarThickness = 6
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.CanvasSize = UDim2.new()
	scroll.ZIndex = 6
	scroll.Parent = panel
	local grid = Instance.new("UIGridLayout")
	grid.CellSize = UDim2.new(0.31, 0, 0, 150)
	grid.CellPadding = UDim2.new(0.02, 0, 0, 10)
	grid.SortOrder = Enum.SortOrder.LayoutOrder
	grid.Parent = scroll

	local order = 0
	for _, rarity in Vehicles.RARITY_ORDER do
		for _, v in Vehicles.LIST do
			if v.rarity ~= rarity then
				continue
			end
			order += 1
			local card = Instance.new("TextButton")
			card.Name = v.id
			card.LayoutOrder = order
			card.Text = ""
			card.AutoButtonColor = true
			card.BackgroundColor3 = Color3.fromRGB(0, 18, 22)
			card.ZIndex = 6
			card.Parent = scroll
			local stroke = Instance.new("UIStroke")
			stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
			stroke.Color = rgb(Vehicles.RARITY_COLORS[v.rarity])
			stroke.Thickness = 1.5
			stroke.Parent = card
			preview(card, v.id)
			text(card, "Name", v.name, UDim2.fromScale(0.92, 0.13), UDim2.fromScale(0.04, 0.6))
			text(
				card,
				"Rarity",
				string.upper(v.rarity),
				UDim2.fromScale(0.5, 0.1),
				UDim2.fromScale(0.04, 0.75),
				rgb(Vehicles.RARITY_COLORS[v.rarity])
			).TextXAlignment =
				Enum.TextXAlignment.Left
			local status = text(card, "Status", "", UDim2.fromScale(0.92, 0.12), UDim2.fromScale(0.04, 0.86))
			table.insert(cards, { vehicle = v, button = card, status = status, stroke = stroke })
			card.Activated:Connect(function()
				local owned = card:GetAttribute("Owned") == true
				Remotes.Shop:FireServer(if owned then "equip" else "buy", v.id)
			end)
		end
	end

	button.Activated:Connect(function()
		local open = not panel.Visible
		Hud.closePanels(hud)
		panel.Visible = open
	end)
end

function ShopUi.refresh(view: View)
	if balance then
		balance.Text = `SHARDS  {view.shards}`
	end
	for _, c in cards do
		local owned = table.find(view.owned, c.vehicle.id) ~= nil
		c.button:SetAttribute("Owned", owned)
		if c.vehicle.id == view.equipped then
			c.status.Text = "RIDING"
			c.status.TextColor3 = Theme.giver
			c.stroke.Thickness = 3
		elseif owned then
			c.status.Text = "OWNED - CLICK TO RIDE"
			c.status.TextColor3 = Theme.text
			c.stroke.Thickness = 1.5
		else
			c.status.Text = `{c.vehicle.price} SHARDS`
			c.status.TextColor3 = if view.shards >= c.vehicle.price
				then Theme.text
				else Color3.fromRGB(140, 140, 150)
			c.stroke.Thickness = 1.5
		end
	end
end

return ShopUi
