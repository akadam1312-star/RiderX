--!strict
-- The inventory: everything you own, in the same neon glass look as the shop.
--   RIDES           every ride you own with a live 3D preview; tap one to ride it.
--   WIN ANIMATIONS  the plain win plus every win animation you own; hover a card (or
--                   tap its window on touch) to watch it, press EQUIP to use it.
--   GUI SKINS       the classic look plus every skin you own (client/SkinCards).
-- What's listed comes from shared/Inventory. Equipping goes through the same "equip" /
-- "equipFx" / "equipSkin" shop calls the shop uses, so the server still decides.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local BikeView = require("./BikeView")
local Hud = require("./Hud")
local HudSkins = require(ReplicatedStorage.Shared.HudSkins)
local Inventory = require(ReplicatedStorage.Shared.Inventory)
local Motion = require("./Motion")
local Remotes = require("./Remotes")
local SkinCards = require("./SkinCards")
local Theme = require("./Theme")
local UiMotion = require(ReplicatedStorage.Shared.UiMotion)
local Vehicles = require(ReplicatedStorage.Shared.Vehicles)
local WinAnims = require(ReplicatedStorage.Shared.WinAnims)
local WinPreviewView = require("./WinPreviewView")

export type View = {
	shards: number,
	owned: { string },
	equipped: string,
	ownedFx: { string },
	equippedFx: string,
	ownedSkins: { string },
	equippedSkin: string,
}

type Tab = "rides" | "win" | "skins"

type RideCard = {
	vehicle: Vehicles.Vehicle,
	slot: Frame,
	button: TextButton,
	view: BikeView.BikeView,
	edge: UIStroke,
	pill: Frame,
	pillText: TextLabel,
	sway: number,
	hovered: boolean,
	equipped: boolean,
}

type WinCard = {
	id: string, -- "" is the plain win
	slot: Frame,
	frame: Frame,
	edge: UIStroke,
	rig: WinPreviewView.Rig,
	badge: TextLabel?,
	action: TextButton,
	actionEdge: UIStroke,
	t: number,
	playing: boolean,
}

local InventoryUi = {}

local FONT = Enum.Font.GothamBlack
local CARD = Color3.fromRGB(0, 26, 30)
local CARD_HOVER = Color3.fromRGB(0, 52, 60)
local HERO = Color3.fromRGB(0, 70, 80)
local RIDING = Color3.fromRGB(0, 60, 50)
local SUB_TEXT = Color3.fromRGB(150, 215, 222)
local EDGE_IDLE = 0.55
local FX_CARD = Color3.fromRGB(26, 18, 4)
local FX_STROKE = Color3.fromRGB(255, 190, 40)
local QUICK = TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local TABS: { { id: Tab, label: string, x: number, w: number } } = {
	{ id = "rides", label = "RIDES", x = 0.03, w = 0.12 },
	{ id = "win", label = "WIN ANIMATIONS", x = 0.165, w = 0.25 },
	{ id = "skins", label = "GUI SKINS", x = 0.43, w = 0.16 },
}

local rideCards: { RideCard } = {}
local winCards: { WinCard } = {}
local tabButtons: { [Tab]: TextButton } = {}
local tabPages: { [Tab]: { GuiObject } } = { rides = {}, win = {}, skins = {} }
local currentTab: Tab = "rides"
local skinCards: SkinCards.SkinCards? = nil
local tabMarker: Frame? = nil
local countLabel: TextLabel? = nil
local lastView: View? = nil
local previewRide = Vehicles.STARTER_ID

local function rgb(c: { number }): Color3
	return Color3.fromRGB(c[1], c[2], c[3])
end

local function corner(parent: Instance, radius: UDim)
	local c = Instance.new("UICorner")
	c.CornerRadius = radius
	c.Parent = parent
end

local function edge(parent: Instance, color: Color3, thickness: number, transparency: number): UIStroke
	local s = Instance.new("UIStroke")
	s.Name = "Edge"
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Color = color
	s.Thickness = thickness
	s.Transparency = transparency
	s.Parent = parent
	return s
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
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.ZIndex = 8
	l.Parent = parent
	return l
end

-- Small text with its own faint stroke, so the bright global outline leaves it alone.
local function quiet(parent: Instance, name: string, value: string, size: UDim2, pos: UDim2, color: Color3): TextLabel
	local l = text(parent, name, value, size, pos, color)
	l.Font = Enum.Font.GothamBold
	local s = Instance.new("UIStroke")
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	s.Color = Color3.new(0, 0, 0)
	s.Transparency = 0.6
	s.Thickness = 1
	s.Parent = l
	return l
end

-- A win card at rest. The plain win's window keeps its YOU WON up, since that's all it does.
local function still(c: WinCard)
	c.playing = false
	c.t = 0
	WinPreviewView.show(c.rig, 0)
	if c.id == Inventory.BASIC_WIN then
		c.rig.won.TextTransparency = 0
	end
end

local function setTab(tab: Tab)
	local switched = tab ~= currentTab
	currentTab = tab
	local marker = tabMarker
	for _, t in TABS do
		if t.id == tab and marker then
			Motion.tween(marker, Motion.SLIDE, {
				Position = UDim2.new(t.x, 0, 0.205, -1),
				Size = UDim2.new(t.w, 0, 0, 3),
			})
		end
	end
	for t, b in tabButtons do
		local on = t == tab
		b.BackgroundColor3 = if on then HERO else CARD
		b.BackgroundTransparency = if on then 0.05 else 0.35
		b.TextColor3 = if on then Theme.text else SUB_TEXT
		local s = b:FindFirstChild("Edge") :: UIStroke?
		if s then
			s.Color = if on then Theme.outline else Theme.track
			s.Transparency = if on then 0 else EDGE_IDLE
			s.Thickness = if on then 2 else 1.5
		end
		for _, g in tabPages[t] do
			g.Visible = on
			if on and switched then
				Motion.slideIn(g, UDim2.fromScale(if tab == "rides" then -0.06 else 0.06, 0))
			end
		end
	end
	for _, c in winCards do
		still(c)
	end
	local skins = skinCards
	if skins then
		SkinCards.stop(skins)
	end
end

local function buildRideCard(scroll: ScrollingFrame, v: Vehicles.Vehicle, order: number)
	local color = rgb(Vehicles.RARITY_COLORS[v.rarity])
	local b = Instance.new("TextButton")
	b.Name = "Card"
	b.Text = ""
	b.AutoButtonColor = false
	b.BackgroundColor3 = CARD
	b.BackgroundTransparency = 0.15
	b.ZIndex = 7
	local slot = Motion.slot(scroll, v.id, order)
	slot.ZIndex = 7
	slot.Visible = false -- shown once the profile says you own it
	Motion.fill(b, slot)
	corner(b, UDim.new(0.07, 0))
	Motion.button(b, { hover = 1.03 })
	local stroke = edge(b, color, 1.5, 0.35)

	local strip = Instance.new("Frame")
	strip.Name = "Strip"
	strip.BorderSizePixel = 0
	strip.BackgroundColor3 = color
	strip.Size = UDim2.new(0.5, 0, 0, 3)
	strip.Position = UDim2.fromScale(0.25, 0)
	strip.ZIndex = 8
	strip.Parent = b
	corner(strip, UDim.new(1, 0))

	local frame = Instance.new("ViewportFrame")
	frame.Name = "Preview"
	frame.Size = UDim2.fromScale(0.94, 0.54)
	frame.Position = UDim2.fromScale(0.03, 0.05)
	frame.BackgroundTransparency = 1
	frame.Ambient = Color3.fromRGB(150, 150, 160)
	frame.LightColor = Color3.new(1, 1, 1)
	frame.ZIndex = 8
	frame.Parent = b
	local world = Instance.new("WorldModel")
	world.Parent = frame
	BikeView.previewCamera(frame)
	local view = BikeView.new(false, v.id, world)
	BikeView.placeStatic(view, CFrame.new())

	text(b, "Name", string.upper(v.name), UDim2.fromScale(0.86, 0.1), UDim2.fromScale(0.07, 0.6))
	quiet(b, "Rarity", string.upper(v.rarity), UDim2.fromScale(0.86, 0.07), UDim2.fromScale(0.07, 0.715), color)

	local pill = Instance.new("Frame")
	pill.Name = "Status"
	pill.Size = UDim2.fromScale(0.86, 0.12)
	pill.Position = UDim2.fromScale(0.07, 0.83)
	pill.BackgroundColor3 = HERO
	pill.ZIndex = 8
	pill.Parent = b
	corner(pill, UDim.new(1, 0))
	Motion.centre(pill)
	local pillText = quiet(pill, "Text", "EQUIP", UDim2.fromScale(0.9, 0.62), UDim2.fromScale(0.05, 0.19), Theme.text)
	pillText.TextXAlignment = Enum.TextXAlignment.Center

	local card: RideCard = {
		vehicle = v,
		slot = slot,
		button = b,
		view = view,
		edge = stroke,
		pill = pill,
		pillText = pillText,
		sway = 0,
		hovered = false,
		equipped = false,
	}
	table.insert(rideCards, card)
	b.MouseEnter:Connect(function()
		card.hovered = true
		TweenService:Create(b, QUICK, { BackgroundColor3 = CARD_HOVER }):Play()
		TweenService:Create(stroke, QUICK, { Transparency = 0 }):Play()
	end)
	b.MouseLeave:Connect(function()
		card.hovered = false
		TweenService:Create(b, QUICK, { BackgroundColor3 = CARD }):Play()
		TweenService:Create(stroke, QUICK, { Transparency = if card.equipped then 0 else 0.35 }):Play()
	end)
	b.Activated:Connect(function()
		if not card.equipped then
			Remotes.Shop:FireServer("equip", v.id)
		end
	end)
end

local function buildWinCard(grid: Instance, id: string, order: number)
	local anim = WinAnims.get(id)
	local f = Instance.new("Frame")
	f.Name = "Card"
	f.BackgroundColor3 = FX_CARD
	f.BackgroundTransparency = 0.15
	f.Active = true
	f.ZIndex = 7
	local slot = Motion.slot(grid, "Win_" .. (if id == "" then "basic" else id), order)
	slot.ZIndex = 7
	slot.Visible = id == Inventory.BASIC_WIN
	Motion.fill(f, slot)
	corner(f, UDim.new(0.06, 0))
	local color = if anim then rgb(Vehicles.RARITY_COLORS[anim.rarity]) else FX_STROKE
	local stroke = edge(f, color, 1.5, 0.3)

	local box = Instance.new("Frame")
	box.Name = "PreviewBox"
	box.Size = UDim2.fromScale(0.94, 0.6)
	box.Position = UDim2.fromScale(0.03, 0.04)
	box.BackgroundColor3 = Color3.new(0, 0, 0)
	box.BackgroundTransparency = 0.25
	box.ClipsDescendants = true
	box.ZIndex = 8
	box.Parent = f
	corner(box, UDim.new(0.08, 0))
	edge(box, color, 1, 0.7)
	-- The plain win has no animation, so its window just shows your ride standing.
	local rig = WinPreviewView.new(box, if anim then anim.id else "basic", previewRide)

	local badge: TextLabel? = nil
	if anim then
		badge = quiet(box, "Badge", "▶  HOVER TO PREVIEW", UDim2.fromScale(0.6, 0.11), UDim2.fromScale(0.04, 0.85), FX_STROKE)
		;(badge :: TextLabel).ZIndex = 12
	end
	local tap = Instance.new("TextButton")
	tap.Name = "Tap"
	tap.Size = UDim2.fromScale(1, 1)
	tap.BackgroundTransparency = 1
	tap.Text = ""
	tap.ZIndex = 13
	tap.Parent = box

	text(f, "Name", if anim then string.upper(anim.name) else "PLAIN WIN", UDim2.fromScale(0.58, 0.11), UDim2.fromScale(0.05, 0.69))
	local blurb = quiet(
		f,
		"Blurb",
		if anim then anim.blurb else "Just a big YOU WON, no animation",
		UDim2.fromScale(0.58, 0.15),
		UDim2.fromScale(0.05, 0.81),
		SUB_TEXT
	)
	blurb.TextWrapped = true
	blurb.TextYAlignment = Enum.TextYAlignment.Top

	local action = Instance.new("TextButton")
	action.Name = "Action"
	action.Size = UDim2.fromScale(0.31, 0.17)
	action.Position = UDim2.fromScale(0.66, 0.73)
	action.BackgroundColor3 = HERO
	action.AutoButtonColor = false
	action.Font = FONT
	action.TextScaled = true
	action.TextColor3 = Theme.text
	action.Text = "EQUIP"
	action.ZIndex = 8
	action.Parent = f
	corner(action, UDim.new(0.3, 0))
	local actionEdge = edge(action, Theme.outline, 1.5, 0)
	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0.2, 0)
	pad.PaddingBottom = UDim.new(0.2, 0)
	pad.PaddingLeft = UDim.new(0.06, 0)
	pad.PaddingRight = UDim.new(0.06, 0)
	pad.Parent = action
	Motion.centre(action)
	Motion.button(action)

	local card: WinCard = {
		id = id,
		slot = slot,
		frame = f,
		edge = stroke,
		rig = rig,
		badge = badge,
		action = action,
		actionEdge = actionEdge,
		t = 0,
		playing = false,
	}
	table.insert(winCards, card)
	still(card)

	local function play(on: boolean)
		if not anim then
			return
		end
		card.playing = on
		card.t = 0
		if badge then
			badge.Visible = not on
		end
		if not on then
			WinPreviewView.show(rig, 0)
		end
		Motion.tween(Motion.scaleOf(f), if on then Motion.BOUNCE else Motion.QUICK, { Scale = if on then 1.02 else 1 })
	end
	f.MouseEnter:Connect(function()
		play(true)
	end)
	f.MouseLeave:Connect(function()
		play(false)
	end)
	tap.Activated:Connect(function()
		play(not card.playing)
	end)
	action.Activated:Connect(function()
		local view = lastView
		if view and view.equippedFx ~= id then
			Remotes.Shop:FireServer("equipFx", id)
		end
	end)
end

function InventoryUi.build(hud: Hud.Hud)
	local topButton = Hud.topButton(hud, "InventoryButton", "INVENTORY", 6)
	local panel = Hud.panel(hud, "InventoryPanel")
	panel.Size = UDim2.fromScale(0.68, 0.74)
	panel.BackgroundColor3 = Color3.fromRGB(0, 14, 17)
	panel.BackgroundTransparency = 0.04
	local panelStroke = panel:FindFirstChildOfClass("UIStroke") :: UIStroke?
	if panelStroke then
		panelStroke.Thickness = 1.5
		panelStroke.Transparency = 0.15
	end
	local shade = Instance.new("UIGradient")
	shade.Rotation = 90
	shade.Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(90, 90, 90))
	shade.Parent = panel

	text(panel, "Title", "INVENTORY", UDim2.fromScale(0.3, 0.075), UDim2.fromScale(0.03, 0.025))
	local count = quiet(panel, "Count", "", UDim2.fromScale(0.42, 0.034), UDim2.fromScale(0.55, 0.045), SUB_TEXT)
	count.TextXAlignment = Enum.TextXAlignment.Right
	countLabel = count

	for _, t in TABS do
		local b = Instance.new("TextButton")
		b.Name = "Tab_" .. t.id
		b.Size = UDim2.fromScale(t.w, 0.062)
		b.Position = UDim2.fromScale(t.x, 0.125)
		b.AutoButtonColor = false
		b.Font = FONT
		b.TextScaled = true
		b.Text = t.label
		b.ZIndex = 8
		b.Parent = panel
		corner(b, UDim.new(0.3, 0))
		edge(b, Theme.track, 1.5, EDGE_IDLE)
		local pad = Instance.new("UIPadding")
		pad.PaddingTop = UDim.new(0.22, 0)
		pad.PaddingBottom = UDim.new(0.22, 0)
		pad.Parent = b
		tabButtons[t.id] = b
		Motion.centre(b)
		Motion.button(b, { hover = 1.03 })
		b.Activated:Connect(function()
			setTab(t.id)
		end)
	end
	local rule = Instance.new("Frame")
	rule.Name = "Rule"
	rule.BorderSizePixel = 0
	rule.BackgroundColor3 = Theme.track
	rule.BackgroundTransparency = 0.6
	rule.Size = UDim2.new(0.94, 0, 0, 1)
	rule.Position = UDim2.fromScale(0.03, 0.205)
	rule.ZIndex = 7
	rule.Parent = panel
	local marker = Instance.new("Frame")
	marker.Name = "TabMarker"
	marker.BorderSizePixel = 0
	marker.BackgroundColor3 = Theme.outline
	marker.ZIndex = 8
	marker.Parent = panel
	tabMarker = marker

	-- RIDES: a card for every ride, shown only once you own it.
	local hint = quiet(panel, "Hint", "TAP A RIDE TO RIDE IT", UDim2.fromScale(0.365, 0.03), UDim2.fromScale(0.61, 0.141), SUB_TEXT)
	hint.TextXAlignment = Enum.TextXAlignment.Right
	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = "Rides"
	scroll.Size = UDim2.fromScale(0.96, 0.76)
	scroll.Position = UDim2.fromScale(0.03, 0.225)
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.ScrollBarThickness = 4
	scroll.ScrollBarImageColor3 = Theme.track
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.CanvasSize = UDim2.new()
	scroll.ZIndex = 6
	scroll.Parent = panel
	local scrollPad = Instance.new("UIPadding")
	scrollPad.PaddingTop = UDim.new(0, 6)
	scrollPad.PaddingLeft = UDim.new(0, 6)
	scrollPad.PaddingRight = UDim.new(0.02, 0)
	scrollPad.PaddingBottom = UDim.new(0, 8)
	scrollPad.Parent = scroll
	local grid = Instance.new("UIGridLayout")
	grid.CellSize = UDim2.new(0.235, 0, 0, 180)
	grid.CellPadding = UDim2.new(0.0185, 0, 0, 10)
	grid.SortOrder = Enum.SortOrder.LayoutOrder
	grid.Parent = scroll
	-- Never a 0 cell height: work it out from the width (see the note in ShopUi).
	local function sizeCells()
		local width = scroll.AbsoluteSize.X - scroll.ScrollBarThickness
		if width > 0 then
			grid.CellSize = UDim2.new(0.235, 0, 0, math.floor(width * 0.235 / 0.82))
		end
	end
	scroll:GetPropertyChangedSignal("AbsoluteSize"):Connect(sizeCells)
	sizeCells()
	local all: { string } = {}
	for _, v in Vehicles.LIST do
		table.insert(all, v.id)
	end
	for i, v in Inventory.rides(all) do
		buildRideCard(scroll, v, i)
	end
	tabPages.rides = { hint, scroll }

	-- WIN ANIMATIONS: the plain win and the ones you own, two to a row.
	local winHint = quiet(
		panel,
		"WinHint",
		"HOVER TO WATCH  ·  TAP ON TOUCH",
		UDim2.fromScale(0.365, 0.03),
		UDim2.fromScale(0.61, 0.141),
		SUB_TEXT
	)
	winHint.TextXAlignment = Enum.TextXAlignment.Right
	local winScroll = Instance.new("ScrollingFrame")
	winScroll.Name = "WinAnimations"
	winScroll.Size = UDim2.fromScale(0.96, 0.76)
	winScroll.Position = UDim2.fromScale(0.03, 0.225)
	winScroll.BackgroundTransparency = 1
	winScroll.BorderSizePixel = 0
	winScroll.ScrollBarThickness = 4
	winScroll.ScrollBarImageColor3 = Theme.track
	winScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	winScroll.CanvasSize = UDim2.new()
	winScroll.ZIndex = 6
	winScroll.Parent = panel
	local winPad = Instance.new("UIPadding")
	winPad.PaddingTop = UDim.new(0, 6)
	winPad.PaddingLeft = UDim.new(0, 6)
	winPad.PaddingRight = UDim.new(0.02, 0)
	winPad.PaddingBottom = UDim.new(0, 8)
	winPad.Parent = winScroll
	local winGrid = Instance.new("UIGridLayout")
	winGrid.CellSize = UDim2.new(0.48, 0, 0, 200)
	winGrid.CellPadding = UDim2.new(0.02, 0, 0, 12)
	winGrid.SortOrder = Enum.SortOrder.LayoutOrder
	winGrid.Parent = winScroll
	local function sizeWinCells()
		local height = winScroll.AbsoluteSize.Y
		if height > 0 then
			winGrid.CellSize = UDim2.new(0.48, 0, 0, math.floor(height * 0.47))
		end
	end
	winScroll:GetPropertyChangedSignal("AbsoluteSize"):Connect(sizeWinCells)
	sizeWinCells()
	local everyWin: { string } = {}
	for _, a in WinAnims.LIST do
		table.insert(everyWin, a.id)
	end
	for i, id in Inventory.wins(everyWin) do
		buildWinCard(winScroll, id, i)
	end
	tabPages.win = { winHint, winScroll }

	-- GUI SKINS: the classic look and the ones you own.
	local skins = SkinCards.new(panel, false)
	skinCards = skins
	local skinHint = quiet(panel, "SkinHint", "MORE SKINS IN THE SHOP", UDim2.fromScale(0.365, 0.03), UDim2.fromScale(0.61, 0.141), SUB_TEXT)
	skinHint.TextXAlignment = Enum.TextXAlignment.Right
	tabPages.skins = { skinHint, skins.scroll }
	setTab("rides")

	topButton.Activated:Connect(function()
		Hud.togglePanel(hud, panel)
	end)
	Hud.onPanelOpen(panel, function()
		scroll.CanvasPosition = Vector2.zero
		winScroll.CanvasPosition = Vector2.zero
		local shown: { GuiObject } = {}
		for _, c in rideCards do
			if c.slot.Visible and #shown < 12 then
				table.insert(shown, c.button)
			end
		end
		Motion.cascade(shown, UDim2.fromScale(0, 0.5))
		local wins: { GuiObject } = {}
		for _, c in winCards do
			if c.slot.Visible then
				table.insert(wins, c.frame)
			end
		end
		Motion.cascade(wins, UDim2.fromScale(0, 0.3))
		SkinCards.cascade(skins)
	end)
	panel:GetAttributeChangedSignal("Open"):Connect(function()
		if not Hud.isPanelOpen(panel) then
			for _, c in winCards do
				still(c)
			end
			SkinCards.stop(skins)
		end
	end)

	local clock = 0
	RunService.Heartbeat:Connect(function(dt)
		if not panel.Visible then
			return
		end
		clock += dt
		if currentTab == "rides" and not Motion.reduced() then
			-- The ride under the cursor and the one you're riding turn in their windows.
			for _, c in rideCards do
				local want = if c.hovered then 1 elseif c.equipped then 0.55 else 0
				if c.slot.Visible and (c.sway ~= want or want > 0) then
					c.sway = UiMotion.approach(c.sway, want, 8, dt)
					local turn = CFrame.Angles(0, math.sin(clock * 1.8) * 0.55 * c.sway, 0)
					BikeView.placeStatic(c.view, CFrame.new(0, math.sin(clock * 3) * 0.12 * c.sway, 0) * turn, c.sway, clock)
				end
			end
		elseif currentTab == "win" then
			for _, c in winCards do
				if c.playing then
					c.t += dt
					WinPreviewView.show(c.rig, c.t)
				end
			end
		elseif currentTab == "skins" then
			SkinCards.step(skins, dt)
		end
	end)
end

function InventoryUi.refresh(view: View)
	local before = lastView
	lastView = view
	local r, rTotal, f, fTotal = Inventory.counts(view.owned, view.ownedFx)
	local count = countLabel
	if count then
		-- The classic skin isn't counted, like the plain win.
		local s = #Inventory.skins(view.ownedSkins) - 1
		count.Text = `RIDES {r}/{rTotal}   ·   WIN ANIMATIONS {f}/{fTotal}   ·   SKINS {s}/{#HudSkins.LIST - 1}`
	end
	local skins = skinCards
	if skins then
		SkinCards.refresh(skins, view)
	end

	for _, c in rideCards do
		local owned = c.vehicle.id == Vehicles.STARTER_ID or table.find(view.owned, c.vehicle.id) ~= nil
		c.slot.Visible = owned
		local wasEquipped = c.equipped
		c.equipped = c.vehicle.id == view.equipped
		if before and c.equipped and not wasEquipped then
			Motion.pop(c.pill, 0.7)
		end
		if before and owned and not table.find(before.owned, c.vehicle.id) then
			Motion.sheen(c.button)
		end
		if c.equipped then
			c.pillText.Text = "RIDING ✓"
			c.pill.BackgroundColor3 = RIDING
			c.edge.Color = Theme.giver
			c.edge.Thickness = 2.5
			c.edge.Transparency = 0
		else
			c.pillText.Text = "EQUIP"
			c.pill.BackgroundColor3 = HERO
			c.edge.Color = rgb(Vehicles.RARITY_COLORS[c.vehicle.rarity])
			c.edge.Thickness = 1.5
			if not c.hovered then
				c.edge.Transparency = 0.35
			end
		end
	end

	-- Win previews play on the ride you're riding.
	if view.equipped ~= previewRide and Vehicles.get(view.equipped) then
		previewRide = view.equipped
		for _, c in winCards do
			WinPreviewView.setVehicle(c.rig, previewRide, c.t)
			if not c.playing then
				still(c)
			end
		end
	end
	for _, c in winCards do
		c.slot.Visible = c.id == Inventory.BASIC_WIN or table.find(view.ownedFx, c.id) ~= nil
		local equipped = view.equippedFx == c.id
		if before and equipped and before.equippedFx ~= c.id then
			Motion.pop(c.action, 0.8)
		end
		c.action.Text = if equipped then "EQUIPPED ✓" else "EQUIP"
		c.action.BackgroundColor3 = if equipped then RIDING else HERO
		c.actionEdge.Color = if equipped then Theme.giver else Theme.outline
		c.edge.Transparency = if equipped then 0 else 0.3
		c.edge.Thickness = if equipped then 2.5 else 1.5
	end
end

return InventoryUi
