--!strict
-- The inventory: everything you own, in the same look as the shop (client/Look).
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
local Inventory = require(ReplicatedStorage.Shared.Inventory)
local Look = require("./Look")
local Motion = require("./Motion")
local Remotes = require("./Remotes")
local RideModels = require("./RideModels")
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
	view: BikeView.BikeView?, -- built the first time the card is looked at
	world: WorldModel,
	edge: UIStroke,
	halo: UIShadow,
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
	halo: UIShadow,
	rig: WinPreviewView.Rig,
	badge: TextLabel?,
	action: TextButton,
	actionEdge: UIStroke,
	t: number,
	playing: boolean,
}

local InventoryUi = {}

local CARD_SWEEP = 0.085 -- the same as in the shop
local STRIP = 0.15
local LIGHT = 0.45
local QUICK = TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local TABS: { { id: Tab, label: string, x: number, w: number } } = {
	{ id = "rides", label = "RIDES", x = 0.03, w = 0.12 },
	{ id = "win", label = "WIN ANIMATIONS", x = 0.165, w = 0.25 },
	{ id = "skins", label = "GUI SKINS", x = 0.43, w = 0.16 },
}

local inventoryPanel: Frame? = nil
local waiting: View? = nil -- news that came while the panel was closed
local applyWaiting: () -> ()
local rideCards: { RideCard } = {}
local addRecolor: { [string]: () -> () } = {} -- builds a recolor's card, until it has one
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

-- A win card at rest. The plain win's window keeps its YOU WON up, since that's all it does.
local function still(c: WinCard)
	c.playing = false
	c.t = 0
	WinPreviewView.show(c.rig, 0)
	if c.id == Inventory.BASIC_WIN then
		c.rig.won.TextTransparency = 0
	end
end

-- Put the next missing ride in its window, one a frame (see ShopUi).
local function fillPreviews()
	if currentTab == "rides" then
		for _, c in rideCards do
			if not c.view and c.slot.Visible then
				local view = BikeView.new(false, c.vehicle.id, c.world)
				BikeView.placeStatic(view, CFrame.new())
				c.view = view
				return
			end
		end
		-- Swap in the real models as they are made (see ShopUi).
		local ids: { string } = {}
		for _, c in rideCards do
			if c.view and BikeView.refreshStatic(c.view) then
				return
			elseif c.slot.Visible then
				table.insert(ids, c.vehicle.id)
			end
		end
		RideModels.show(ids)
	elseif currentTab == "win" then
		for _, c in winCards do
			if c.slot.Visible and (WinPreviewView.fill(c.rig, c.t) or WinPreviewView.refresh(c.rig, c.t)) then
				if not c.playing then
					still(c)
				end
				return
			end
		end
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
		Look.setTab(b, on)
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
	local rims = v.rims
	local b = Instance.new("TextButton")
	b.Name = "Card"
	b.Text = ""
	b.AutoButtonColor = false
	b.BackgroundColor3 = Look.CARD
	b.ZIndex = 7
	local slot = Motion.slot(scroll, v.id, order)
	slot.ZIndex = 7
	slot.Visible = false -- shown once the profile says you own it
	Motion.fill(b, slot)
	local stroke, light = Look.card(b, if rims then rgb(rims) else color, CARD_SWEEP)
	local halo = Look.halo(b, Theme.giver, 16)
	Motion.button(b, { hover = 1.03 })
	if rims then
		Look.paintRecolorTag(Look.recolorTag(b, 9), rgb(rims), rgb(v.accent))
	end
	Look.pips(b, Vehicles.RARITY_PIPS[v.rarity], color, 9, 9)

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

	Look.text(b, "Name", string.upper(v.name), UDim2.fromScale(0.88, 0.1), UDim2.fromScale(0.06, 0.61))
	Look.quiet(b, "Rarity", string.upper(v.rarity), UDim2.fromScale(0.86, 0.065), UDim2.fromScale(0.06, 0.735), color)

	-- EQUIP, in a strip along the bottom of the card.
	local pill = Instance.new("Frame")
	pill.Name = "Status"
	pill.Size = UDim2.fromScale(1, STRIP)
	pill.Position = UDim2.fromScale(0, 1 - STRIP)
	pill.BorderSizePixel = 0
	pill.ZIndex = 8
	pill.Parent = b
	Look.button(pill, Theme.text).Transparency = 0.6
	local pillCorner = pill:FindFirstChildOfClass("UICorner") :: UICorner
	pillCorner.BottomRightRadius = UDim.new(CARD_SWEEP * 0.82 / STRIP, 0) -- the card's own corner
	Motion.centre(pill)
	local pillText = Look.text(pill, "Text", "", UDim2.fromScale(0.88, 0.62), UDim2.fromScale(0.06, 0.19), Theme.text)
	pillText.TextXAlignment = Enum.TextXAlignment.Center

	local card: RideCard = {
		vehicle = v,
		slot = slot,
		button = b,
		view = nil,
		world = world,
		edge = stroke,
		halo = halo,
		pill = pill,
		pillText = pillText,
		sway = 0,
		hovered = false,
		equipped = false,
	}
	table.insert(rideCards, card)
	Motion.pointed(b, function()
		card.hovered = true
		TweenService:Create(b, QUICK, { BackgroundColor3 = Look.CARD_HOVER }):Play()
		TweenService:Create(light, QUICK, { BackgroundTransparency = 0 }):Play()
	end, function()
		card.hovered = false
		TweenService:Create(b, QUICK, { BackgroundColor3 = Look.CARD }):Play()
		TweenService:Create(light, QUICK, { BackgroundTransparency = LIGHT }):Play()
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
	f.BackgroundColor3 = Look.CARD
	f.Active = true
	f.ZIndex = 7
	local slot = Motion.slot(grid, "Win_" .. (if id == "" then "basic" else id), order)
	slot.ZIndex = 7
	slot.Visible = id == Inventory.BASIC_WIN
	Motion.fill(f, slot)
	local color = if anim then rgb(Vehicles.RARITY_COLORS[anim.rarity]) else Theme.text
	local stroke, light = Look.card(f, color, 0.1)
	local halo = Look.halo(f, Theme.giver, 16)

	local box = Instance.new("Frame")
	box.Name = "PreviewBox"
	box.Size = UDim2.fromScale(0.94, 0.6)
	box.Position = UDim2.fromScale(0.03, 0.04)
	box.BackgroundColor3 = Color3.new(0, 0, 0)
	box.BackgroundTransparency = 0.25
	box.ClipsDescendants = true
	box.ZIndex = 8
	box.Parent = f
	Look.corner(box, 0.1)
	Look.edge(box, color, 0.5)
	if anim then
		Look.pips(f, Vehicles.RARITY_PIPS[anim.rarity], color, 14, 16)
	end
	-- The plain win has no animation, so its window just shows your ride standing.
	local rig = WinPreviewView.new(box, if anim then anim.id else "basic", previewRide)

	local badge: TextLabel? = nil
	if anim then
		badge = Look.quiet(box, "Badge", "▶  HOVER TO PREVIEW", UDim2.fromScale(0.6, 0.11), UDim2.fromScale(0.04, 0.85), Look.SUB)
		;(badge :: TextLabel).ZIndex = 12
	end
	local tap = Instance.new("TextButton")
	tap.Name = "Tap"
	tap.Selectable = false -- a controller plays it by being on the button below
	tap.Size = UDim2.fromScale(1, 1)
	tap.BackgroundTransparency = 1
	tap.Text = ""
	tap.ZIndex = 13
	tap.Parent = box

	Look.text(f, "Name", if anim then string.upper(anim.name) else "PLAIN WIN", UDim2.fromScale(0.58, 0.11), UDim2.fromScale(0.05, 0.69))
	local blurb = Look.quiet(
		f,
		"Blurb",
		if anim then anim.blurb else "Just a big YOU WON, no animation",
		UDim2.fromScale(0.58, 0.15),
		UDim2.fromScale(0.05, 0.81),
		Look.SUB
	)
	blurb.TextWrapped = true
	blurb.TextYAlignment = Enum.TextYAlignment.Top

	local action, actionEdge =
		Look.newButton(f, "Action", "EQUIP", UDim2.fromScale(0.31, 0.17), UDim2.fromScale(0.66, 0.73), Theme.text, false)

	local card: WinCard = {
		id = id,
		slot = slot,
		frame = f,
		edge = stroke,
		halo = halo,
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
		Motion.tween(light, Motion.QUICK, { BackgroundTransparency = if on then 0 else LIGHT })
		Motion.tween(Motion.scaleOf(f), if on then Motion.BOUNCE else Motion.QUICK, { Scale = if on then 1.02 else 1 })
	end
	Motion.pointed(f, function()
		play(true)
	end, function()
		play(false)
	end, action)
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
	local panel = Hud.panel(hud, "InventoryPanel")
	panel.Size = UDim2.fromScale(0.68, 0.74)
	Look.header(panel, 0.305, 0.205)

	Look.text(panel, "Title", "INVENTORY", UDim2.fromScale(0.3, 0.08), UDim2.fromScale(0.03, 0.022)).FontFace = Look.TITLE
	local count = Look.quiet(panel, "Count", "", UDim2.fromScale(0.42, 0.034), UDim2.fromScale(0.55, 0.045), Look.SUB)
	count.TextXAlignment = Enum.TextXAlignment.Right
	countLabel = count

	for _, t in TABS do
		local b = Instance.new("TextButton")
		b.Name = "Tab_" .. t.id
		b.Size = UDim2.fromScale(t.w, 0.062)
		b.Position = UDim2.fromScale(t.x, 0.125)
		b.AutoButtonColor = false
		b.Text = t.label
		b.ZIndex = 8
		b.Parent = panel
		Look.tab(b)
		tabButtons[t.id] = b
		Motion.centre(b)
		Motion.button(b, { hover = 1.03 })
		b.Activated:Connect(function()
			setTab(t.id)
		end)
	end
	tabMarker = Look.tabLine(panel)
	Hud.setTabs(panel, function(by: number): GuiObject
		local at = 1
		for i, t in TABS do
			if t.id == currentTab then
				at = i
			end
		end
		local id = TABS[(at - 1 + by) % #TABS + 1].id
		setTab(id)
		return tabButtons[id]
	end, tabButtons[TABS[1].id])

	-- RIDES: a card for every ride, shown only once you own it. Recolors get their own.
	local hint = Look.quiet(panel, "Hint", "TAP A RIDE TO RIDE IT", UDim2.fromScale(0.365, 0.03), UDim2.fromScale(0.61, 0.141), Look.SUB)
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
	for _, list in { Vehicles.LIST, Vehicles.RECOLORS } do
		for _, v in list do
			table.insert(all, v.id)
		end
	end
	for i, v in Inventory.rides(all) do
		if v.recolorOf then
			-- Few players own any, so these are built when one turns up.
			addRecolor[v.id] = function()
				buildRideCard(scroll, v, i)
			end
		else
			buildRideCard(scroll, v, i)
		end
	end
	tabPages.rides = { hint, scroll }

	-- WIN ANIMATIONS: the plain win and the ones you own, two to a row.
	local winHint = Look.quiet(
		panel,
		"WinHint",
		"HOVER TO WATCH  ·  TAP ON TOUCH",
		UDim2.fromScale(0.365, 0.03),
		UDim2.fromScale(0.61, 0.141),
		Look.SUB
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
	local skinHint = Look.quiet(panel, "SkinHint", "MORE SKINS IN THE SHOP", UDim2.fromScale(0.365, 0.03), UDim2.fromScale(0.61, 0.141), Look.SUB)
	skinHint.TextXAlignment = Enum.TextXAlignment.Right
	tabPages.skins = { skinHint, skins.scroll }
	setTab("rides")

	inventoryPanel = panel
	Hud.onPanelOpen(panel, function()
		applyWaiting()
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
		fillPreviews()
		if currentTab == "rides" and not Motion.reduced() then
			-- The ride under the cursor and the one you're riding turn in their windows.
			for _, c in rideCards do
				local want = if c.hovered then 1 elseif c.equipped then 0.55 else 0
				local view = c.view
				if view and c.slot.Visible and (c.sway ~= want or want > 0) then
					c.sway = UiMotion.approach(c.sway, want, 8, dt)
					local turn = CFrame.Angles(0, math.sin(clock * 1.8) * 0.55 * c.sway, 0)
					local at = CFrame.new(0, math.sin(clock * 3) * 0.12 * c.sway, 0) * turn
					BikeView.placeStatic(view, at, c.sway, clock)
					if c.sway > 0.02 then
						BikeView.showWorn(view, at, dt)
					else
						BikeView.hideWorn(view)
					end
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

local function apply(view: View)
	local before = lastView
	lastView = view
	local r, rTotal, f, fTotal = Inventory.counts(view.owned, view.ownedFx)
	local count = countLabel
	if count then
		-- The classic skin isn't counted, like the plain win.
		local s, sTotal = Inventory.skinCount(view.ownedSkins)
		local n, nTotal = Inventory.recolors(view.owned)
		local recolors = if n > 0 then `   ·   RECOLORS {n}/{nTotal}` else ""
		count.Text = `RIDES {r}/{rTotal}{recolors}   ·   WIN ANIMATIONS {f}/{fTotal}   ·   SKINS {s}/{sTotal}`
	end
	local skins = skinCards
	if skins then
		SkinCards.refresh(skins, view)
	end

	for _, id in view.owned do
		local add = addRecolor[id]
		if add then
			addRecolor[id] = nil
			add()
		end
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
		c.pillText.Text = if c.equipped then "RIDING ✓" else "EQUIP"
		c.pill.BackgroundColor3 = if c.equipped then Look.ON else Look.STEEL
		c.edge.Color = if c.equipped then Theme.giver else rgb(c.vehicle.rims or Vehicles.RARITY_COLORS[c.vehicle.rarity])
		c.halo.Transparency = if c.equipped then 0.5 else 1
	end

	-- Win previews play on the ride you're riding.
	if view.equipped ~= previewRide and Vehicles.get(view.equipped) then
		previewRide = view.equipped
		for _, c in winCards do
			WinPreviewView.setVehicle(c.rig, previewRide)
		end
	end
	for _, c in winCards do
		c.slot.Visible = c.id == Inventory.BASIC_WIN or table.find(view.ownedFx, c.id) ~= nil
		local equipped = view.equippedFx == c.id
		if before and equipped and before.equippedFx ~= c.id then
			Motion.pop(c.action, 0.8)
		end
		c.action.Text = if equipped then "EQUIPPED ✓" else "EQUIP"
		Look.paint(c.action, if equipped then Theme.giver else Theme.text, false)
		c.actionEdge.Color = if equipped then Theme.giver else Theme.text
		c.halo.Transparency = if equipped then 0.55 else 1
	end
end

-- The profile changed. Drawn when the panel is next opened, if it's closed (see ShopUi).
function InventoryUi.refresh(view: View)
	local panel = inventoryPanel
	if panel and Hud.isPanelOpen(panel) then
		waiting = nil
		apply(view)
	else
		waiting = view
	end
end

applyWaiting = function()
	local view = waiting
	if view then
		waiting = nil
		apply(view)
	end
end

return InventoryUi
