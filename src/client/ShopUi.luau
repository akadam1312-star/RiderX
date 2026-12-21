--!strict
-- The shop: a SHOP button opens a grid of every ride, grouped by rarity, each with a
-- live 3D preview. The stock rotates every 10 minutes (same for everyone): rides in
-- stock come first and can be bought with shards; owned rides can always be ridden.
-- Win animations (expensive, played when you win a race) sit at the top. Loot boxes
-- from player levels are opened here too. The server decides; this only
-- asks and shows the profile it sends back.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Achievements = require(ReplicatedStorage.Shared.Achievements)
local BikeView = require("./BikeView")
local Hud = require("./Hud")
local Remotes = require("./Remotes")
local ShardsUi = require("./ShardsUi")
local ShopStock = require(ReplicatedStorage.Shared.ShopStock)
local Theme = require("./Theme")
local Vehicles = require(ReplicatedStorage.Shared.Vehicles)
local WinAnims = require(ReplicatedStorage.Shared.WinAnims)

export type View = {
	shards: number,
	owned: { string },
	equipped: string,
	boxes: number,
	ownedFx: { string },
	equippedFx: string,
}

type FxCard = {
	anim: WinAnims.WinAnim,
	button: TextButton,
	status: TextLabel,
	stroke: UIStroke,
}

type Card = {
	vehicle: Vehicles.Vehicle,
	order: number,
	button: TextButton,
	status: TextLabel,
	stroke: UIStroke,
}

local ShopUi = {}

local FONT = Enum.Font.GothamBlack
local CARD_COLOR = Color3.fromRGB(0, 18, 22)
local STOCK_COLOR = Color3.fromRGB(22, 12, 60) -- indigo
local STOCK_STROKE = Color3.fromRGB(115, 80, 255)
local cards: { Card } = {}
local fxCards: { FxCard } = {}
local FX_COLOR = Color3.fromRGB(30, 20, 4)
local FX_STROKE = Color3.fromRGB(255, 190, 40)
local balance: TextLabel? = nil
local restock: TextLabel? = nil
local boxButton: TextButton? = nil
local lastView: View? = nil
local shownWindow = -1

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

	balance = text(panel, "Balance", "", UDim2.fromScale(0.21, 0.06), UDim2.fromScale(0.03, 0.02), Theme.text)
	local b = balance :: TextLabel
	b.TextXAlignment = Enum.TextXAlignment.Left
	restock = text(panel, "Restock", "", UDim2.fromScale(0.22, 0.045), UDim2.fromScale(0.45, 0.03))
	text(
		panel,
		"Help",
		"Shards come from finishing levels and from loot boxes. Secret rides come from achievements.",
		UDim2.fromScale(0.5, 0.025),
		UDim2.fromScale(0.03, 0.08)
	).TextXAlignment =
		Enum.TextXAlignment.Left
	local get = Instance.new("TextButton")
	get.Name = "GetShards"
	get.Size = UDim2.fromScale(0.17, 0.05)
	get.Position = UDim2.fromScale(0.26, 0.025)
	get.BackgroundColor3 = Color3.fromRGB(0, 30, 34)
	get.TextColor3 = Theme.text
	get.Font = FONT
	get.TextScaled = true
	get.Text = "GET SHARDS"
	get.ZIndex = 7
	get.Parent = panel
	local getStroke = Instance.new("UIStroke")
	getStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	getStroke.Color = Theme.track
	getStroke.Parent = get
	get.Activated:Connect(function()
		ShardsUi.open(hud)
	end)
	local open = Instance.new("TextButton")
	open.Name = "OpenBox"
	open.Size = UDim2.fromScale(0.28, 0.06)
	open.Position = UDim2.fromScale(0.69, 0.025)
	open.BackgroundColor3 = Color3.fromRGB(40, 30, 0)
	open.TextColor3 = Theme.text
	open.Font = FONT
	open.TextScaled = true
	open.Text = ""
	open.ZIndex = 7
	open.Parent = panel
	local openStroke = Instance.new("UIStroke")
	openStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	openStroke.Color = rgb(Vehicles.RARITY_COLORS.Legendary)
	openStroke.Parent = open
	open.Activated:Connect(function()
		Remotes.Shop:FireServer("open")
	end)
	boxButton = open

	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = "Rides"
	scroll.Size = UDim2.fromScale(0.96, 0.84)
	scroll.Position = UDim2.fromScale(0.02, 0.13)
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

	-- Win animations first: one card each, gold trimmed.
	for i, a in WinAnims.LIST do
		local card = Instance.new("TextButton")
		card.Name = "Win_" .. a.id
		card.LayoutOrder = -100 + i
		card.Text = ""
		card.AutoButtonColor = true
		card.BackgroundColor3 = FX_COLOR
		card.ZIndex = 6
		card.Parent = scroll
		local stroke = Instance.new("UIStroke")
		stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		stroke.Color = FX_STROKE
		stroke.Thickness = 1.5
		stroke.Parent = card
		text(card, "Kind", "WIN ANIMATION", UDim2.fromScale(0.6, 0.1), UDim2.fromScale(0.2, 0.08), FX_STROKE)
		text(card, "Name", string.upper(a.name), UDim2.fromScale(0.92, 0.2), UDim2.fromScale(0.04, 0.24))
		local blurb = text(card, "Blurb", a.blurb, UDim2.fromScale(0.92, 0.22), UDim2.fromScale(0.04, 0.5))
		blurb.TextColor3 = Color3.fromRGB(200, 200, 210)
		blurb.TextWrapped = true
		blurb.Font = Enum.Font.GothamBold
		local status = text(card, "Status", "", UDim2.fromScale(0.92, 0.12), UDim2.fromScale(0.04, 0.82))
		table.insert(fxCards, { anim = a, button = card, status = status, stroke = stroke })
		card.Activated:Connect(function()
			local owned = card:GetAttribute("Owned") == true
			local equipped = card:GetAttribute("Equipped") == true
			if equipped then
				Remotes.Shop:FireServer("equipFx", "") -- click again to go back to the plain win
			elseif owned then
				Remotes.Shop:FireServer("equipFx", a.id)
			else
				Remotes.Shop:FireServer("buyFx", a.id)
			end
		end)
	end

	local order = 0
	local sections: { Vehicles.Rarity } = table.clone(Vehicles.RARITY_ORDER)
	table.insert(sections, "Secret" :: Vehicles.Rarity) -- achievement rides, last
	for _, rarity in sections do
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
			card.BackgroundColor3 = CARD_COLOR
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
			table.insert(cards, { vehicle = v, order = order, button = card, status = status, stroke = stroke })
			card.Activated:Connect(function()
				local owned = card:GetAttribute("Owned") == true
				if owned then
					Remotes.Shop:FireServer("equip", v.id)
				elseif v.rarity ~= "Secret" then
					Remotes.Shop:FireServer("buy", v.id)
				end
			end)
		end
	end

	button.Activated:Connect(function()
		local show = not panel.Visible
		Hud.closePanels(hud)
		panel.Visible = show
	end)

	-- Countdown to the next restock, and a redraw when it happens.
	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc < 0.25 then
			return
		end
		acc = 0
		local now = workspace:GetServerTimeNow()
		local left = math.ceil(ShopStock.secondsLeft(now))
		local r = restock
		if r then
			r.Text = string.format("NEW STOCK IN %d:%02d", left // 60, left % 60)
		end
		local view = lastView
		if view and ShopStock.window(now) ~= shownWindow then
			ShopUi.refresh(view)
		end
	end)
end

function ShopUi.refresh(view: View)
	lastView = view
	if balance then
		balance.Text = `SHARDS  {view.shards}`
	end
	local open = boxButton
	if open then
		open.Text = if view.boxes > 0 then `OPEN LOOT BOX ({view.boxes})` else "NO LOOT BOXES"
		open.AutoButtonColor = view.boxes > 0
		open.TextTransparency = if view.boxes > 0 then 0 else 0.5
	end
	for _, c in fxCards do
		local owned = table.find(view.ownedFx, c.anim.id) ~= nil
		local equipped = view.equippedFx == c.anim.id
		c.button:SetAttribute("Owned", owned)
		c.button:SetAttribute("Equipped", equipped)
		if equipped then
			c.status.Text = "EQUIPPED - CLICK TO REMOVE"
			c.status.TextColor3 = Theme.giver
			c.stroke.Thickness = 3
		elseif owned then
			c.status.Text = "OWNED - CLICK TO EQUIP"
			c.status.TextColor3 = Theme.text
			c.stroke.Thickness = 1.5
		else
			c.status.Text = `{c.anim.price} SHARDS`
			c.status.TextColor3 = if view.shards >= c.anim.price
				then Theme.text
				else Color3.fromRGB(150, 140, 120)
			c.stroke.Thickness = 1.5
		end
	end
	local window = ShopStock.window(workspace:GetServerTimeNow())
	shownWindow = window
	local stock = ShopStock.stock(window)
	for _, c in cards do
		local owned = table.find(view.owned, c.vehicle.id) ~= nil
		local secret = c.vehicle.rarity == "Secret"
		local inStock = not secret and table.find(stock, c.vehicle.id) ~= nil
		c.button:SetAttribute("Owned", owned)
		-- In-stock and owned rides first; the rest wait for a restock.
		c.button.LayoutOrder = c.order + (if owned or inStock then 0 else 1000)
		c.button.BackgroundTransparency = if owned or inStock then 0 else 0.6
		c.button.BackgroundColor3 = CARD_COLOR
		c.stroke.Color = rgb(Vehicles.RARITY_COLORS[c.vehicle.rarity])
		if c.vehicle.id == view.equipped then
			c.status.Text = "RIDING"
			c.status.TextColor3 = Theme.giver
			c.stroke.Thickness = 3
		elseif owned then
			c.status.Text = "OWNED - CLICK TO RIDE"
			c.status.TextColor3 = Theme.text
			c.stroke.Thickness = 1.5
		elseif secret then
			-- Never sold: says which achievement unlocks it.
			local a = Achievements.forReward(c.vehicle.id)
			c.status.Text = if a then `SECRET · {string.upper(a.desc)}` else "SECRET"
			c.status.TextColor3 = rgb(Vehicles.RARITY_COLORS.Secret)
			c.stroke.Thickness = 1
		elseif not inStock then
			c.status.Text = "NOT IN STOCK"
			c.status.TextColor3 = Color3.fromRGB(110, 110, 120)
			c.stroke.Thickness = 1
		else
			-- In stock: highlighted in indigo so it stands out from the rest.
			c.status.Text = `IN STOCK  ·  {c.vehicle.price} SHARDS`
			c.status.TextColor3 = if view.shards >= c.vehicle.price
				then Theme.text
				else Color3.fromRGB(170, 160, 210)
			c.button.BackgroundColor3 = STOCK_COLOR
			c.stroke.Color = STOCK_STROKE
			c.stroke.Thickness = 3
		end
	end
end

return ShopUi
