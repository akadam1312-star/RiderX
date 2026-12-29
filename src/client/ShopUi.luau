--!strict
-- The shop. How its cards and buttons are finished is in client/Look. Four tabs:
--   RIDES           every ride but the legendaries, with a live 3D preview. All of them are
--                   always on sale, highlighted indigo until you own them. Secret rides you
--                   haven't unlocked show as a "?" (shared/Inventory).
--                   Loot boxes from player levels are opened here too.
--   LEGENDARY       the hourly market, where prices climb with every sale (LegendaryUi).
--   WIN ANIMATIONS  big cards, each with a preview window that plays the animation on
--                   your own ride while the cursor is over the card (tap the window on
--                   touch screens). Buying and equipping is its own button, so watching
--                   a preview never spends shards.
--   GUI SKINS       looks for the phase bar and the rest of the GUI (client/SkinCards).
-- GET SHARDS (Robux packs) sits in the header. The server decides; this only asks and
-- shows the profile it sends back.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Achievements = require(ReplicatedStorage.Shared.Achievements)
local BikeView = require("./BikeView")
local CrateView = require("./CrateView")
local Hud = require("./Hud")
local Inventory = require(ReplicatedStorage.Shared.Inventory)
local LegendaryUi = require("./LegendaryUi")
local Look = require("./Look")
local Market = require(ReplicatedStorage.Shared.Market)
local Motion = require("./Motion")
local Remotes = require("./Remotes")
local RideModels = require("./RideModels")
local Season = require(ReplicatedStorage.Shared.Season)
local ShardsUi = require("./ShardsUi")
local Skin = require("./Skin")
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
	boxes: number,
	ownedFx: { string },
	equippedFx: string,
	ownedSkins: { string },
	equippedSkin: string,
}

type Tab = "rides" | "legendary" | "win" | "skins"

type Mystery = {
	frame: Frame,
	face: TextLabel,
	halos: { UIStroke }, -- soft light round it, tightest first
	color: Color3,
}

type Card = {
	vehicle: Vehicles.Vehicle,
	order: number,
	slot: Frame, -- what the grid places; the card moves inside it
	button: TextButton,
	view: BikeView.BikeView?, -- built the first time the card is looked at
	preview: ViewportFrame,
	mystery: Mystery, -- the big "?" over a locked secret ride
	nameLabel: TextLabel,
	sway: number, -- 0..1, how much the ride is turning in its window
	edge: UIStroke,
	light: Frame,
	halo: UIShadow, -- lit when it's the one you're riding
	pill: Frame,
	pillText: TextLabel,
	hovered: boolean,
	equipped: boolean,
}

type FxCard = {
	anim: WinAnims.WinAnim,
	slot: Frame,
	rarity: TextLabel, -- also says how long a seasonal one is sold
	frame: Frame,
	edge: UIStroke,
	light: Frame, -- the glow on the card, brighter while it plays
	halo: UIShadow,
	rig: WinPreviewView.Rig,
	badge: TextLabel,
	action: TextButton,
	actionEdge: UIStroke,
	t: number,
	playing: "hover" | "tap" | nil,
}

local ShopUi = {}

local STOCK_COLOR = Color3.fromRGB(38, 29, 78) -- for sale: indigo
local STOCK = Color3.fromRGB(140, 112, 255)
local GOLD = Color3.fromRGB(255, 190, 40) -- win animations
local CARD_SWEEP = 0.085 -- the swept corner of a card, of its width
local STRIP = 0.15 -- height of the price strip, of the card
local LIGHT = 0.45 -- transparency of a card's light at rest
local QUICK = TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

local shopPanel: Frame? = nil
local applyWaiting: () -> ()
local cards: { Card } = {}
local fxCards: { FxCard } = {}
local balance: TextLabel? = nil
local boxButton: TextButton? = nil
local boxPicture: ViewportFrame? = nil -- the little box on it
local lastView: View? = nil
local previewRide = Vehicles.STARTER_ID
local tabButtons: { [Tab]: TextButton } = {}
local tabPages: { [Tab]: { GuiObject } } = { rides = {}, legendary = {}, win = {}, skins = {} }
local currentTab: Tab = "rides"
local skinCards: SkinCards.SkinCards? = nil
local tabMarker: Frame? = nil -- the bright line under the open tab
local TABS: { { id: Tab, label: string, x: number, w: number } } = {
	{ id = "rides", label = "RIDES", x = 0.03, w = 0.11 },
	{ id = "legendary", label = "LEGENDARY", x = 0.152, w = 0.165 },
	{ id = "win", label = "WIN ANIMATIONS", x = 0.329, w = 0.225 },
	{ id = "skins", label = "GUI SKINS", x = 0.566, w = 0.145 },
}

local function rgb(c: { number }): Color3
	return Color3.fromRGB(c[1], c[2], c[3])
end

-- The window a ride is shown in. The ride itself comes later (see fillPreviews).
local function ridePreview(parent: Instance): ViewportFrame
	local frame = Instance.new("ViewportFrame")
	frame.Name = "Preview"
	frame.Size = UDim2.fromScale(0.94, 0.54)
	frame.Position = UDim2.fromScale(0.03, 0.05)
	frame.BackgroundTransparency = 1
	frame.Ambient = Color3.fromRGB(150, 150, 160)
	frame.LightColor = Color3.new(1, 1, 1)
	frame.ZIndex = 8
	frame.Parent = parent
	local world = Instance.new("WorldModel")
	world.Parent = frame
	BikeView.previewCamera(frame)
	return frame
end

-- Put the next missing ride in its window, one a frame: a ride is over a hundred parts, and
-- building all of them as you join makes phones slow to start.
local function fillPreviews()
	if currentTab == "rides" then
		for _, c in cards do
			if not c.view and c.preview.Visible then
				local view = BikeView.new(false, c.vehicle.id, c.preview:FindFirstChildOfClass("WorldModel"))
				BikeView.placeStatic(view, CFrame.new())
				c.view = view
				return
			end
		end
		-- Swap in the real models as they are made; most cards never move by themselves.
		local ids: { string } = {}
		for _, c in cards do
			if c.view and BikeView.refreshStatic(c.view) then
				return
			elseif c.preview.Visible then
				table.insert(ids, c.vehicle.id)
			end
		end
		RideModels.show(ids)
	elseif currentTab == "win" then
		for _, c in fxCards do
			if WinPreviewView.fill(c.rig, c.t) or WinPreviewView.refresh(c.rig, c.t) then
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
	-- Leaving the tab stops every preview.
	for _, c in fxCards do
		c.playing = nil
		c.t = 0
		c.badge.Visible = true
		WinPreviewView.show(c.rig, 0)
	end
	local skins = skinCards
	if skins then
		SkinCards.stop(skins)
	end
end

-- The "?" of a hidden ride. Its glow is wide see-through strokes stacked behind the letter.
local MYSTERY_POS = UDim2.fromScale(0.5, 0.31)
local HALO_LAYERS = 8 -- enough that they blend into one soft light instead of rings
local HALO_WIDTH = 0.2 -- how far the light reaches, of the "?" box's height

local function lightMystery(m: Mystery, glow: number)
	local height = m.frame.AbsoluteSize.Y
	for i, halo in m.halos do
		local out = i / HALO_LAYERS
		halo.Thickness = math.max(1, height * HALO_WIDTH * out * (0.7 + 0.3 * glow))
		halo.Transparency = 1 - (0.06 + 0.2 * (1 - out)) * (0.4 + 0.6 * glow)
	end
	m.face.TextColor3 = m.color:Lerp(Color3.new(1, 1, 1), 0.15 + 0.5 * glow)
end

local function buildMystery(parent: Instance, color: Color3): Mystery
	local frame = Instance.new("Frame")
	frame.Name = "Mystery"
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Size = UDim2.fromScale(0.5, 0.46)
	frame.Position = MYSTERY_POS
	frame.BackgroundTransparency = 1
	frame.Visible = false
	frame.ZIndex = 8
	frame.Parent = parent
	local function layer(name: string, z: number, strokeColor: Color3): (TextLabel, UIStroke)
		local l = Look.text(frame, name, "?", UDim2.fromScale(1, 1), UDim2.new(), color)
		l.TextXAlignment = Enum.TextXAlignment.Center
		l.ZIndex = z
		local s = Instance.new("UIStroke")
		s.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
		s.LineJoinMode = Enum.LineJoinMode.Round
		s.Color = strokeColor
		s.Parent = l
		return l, s
	end
	local halos: { UIStroke } = {}
	for i = 1, HALO_LAYERS do
		local l, s = layer(`Glow{i}`, 1, color)
		l.TextTransparency = 1
		table.insert(halos, s)
	end
	local face, outline = layer("Face", 2, color)
	outline.Thickness = 1.5
	local m: Mystery = { frame = frame, face = face, halos = halos, color = color }
	-- How it looks at rest, and all there is with Reduced Motion on.
	frame:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		lightMystery(m, 0.6)
	end)
	lightMystery(m, 0.6)
	return m
end

-- Sway, bob and pulse, for a "?" inside the scrolling list `window`.
local function moveMystery(m: Mystery, t: number, window: GuiObject)
	local top = m.frame.AbsolutePosition.Y - window.AbsolutePosition.Y
	local height = m.frame.AbsoluteSize.Y
	local room = math.min(top, window.AbsoluteSize.Y - top - height)
	if room < -height * 1.5 then
		return -- scrolled out of sight
	end
	local turn, lift, glow = UiMotion.mystery(t)
	-- Roblox may not clip turned elements, so it straightens up before it reaches the
	-- list's edge instead of poking out over the tabs.
	m.frame.Rotation = turn * math.clamp((room - 4) / 20, 0, 1)
	m.frame.Position = MYSTERY_POS - UDim2.fromScale(0, 0.03 * lift)
	lightMystery(m, glow)
end

local function startPreview(c: FxCard, how: "hover" | "tap")
	if how == "tap" then
		-- One at a time on touch screens.
		for _, other in fxCards do
			if other ~= c and other.playing then
				other.playing = nil
				other.t = 0
				other.badge.Visible = true
				WinPreviewView.show(other.rig, 0)
			end
		end
	end
	if not c.playing then
		c.t = 0
	end
	c.playing = how
	c.badge.Visible = false
	TweenService:Create(c.light, QUICK, { BackgroundTransparency = 0 }):Play()
	Motion.tween(Motion.scaleOf(c.frame), Motion.BOUNCE, { Scale = 1.02 })
	Motion.sheen(c.frame)
end

local function stopPreview(c: FxCard)
	c.playing = nil
	c.t = 0
	c.badge.Visible = true
	WinPreviewView.show(c.rig, 0)
	Motion.tween(Motion.scaleOf(c.frame), Motion.QUICK, { Scale = 1 })
	TweenService:Create(c.light, QUICK, { BackgroundTransparency = LIGHT }):Play()
end

local function buildRideCard(scroll: ScrollingFrame, v: Vehicles.Vehicle, order: number)
	local color = rgb(Vehicles.RARITY_COLORS[v.rarity])
	local b = Instance.new("TextButton")
	b.Name = "Card"
	b.Text = ""
	b.AutoButtonColor = false
	b.BackgroundColor3 = Look.CARD
	b.ZIndex = 7
	local slot = Motion.slot(scroll, v.id, order)
	slot.ZIndex = 7
	Motion.fill(b, slot)
	local stroke, light = Look.card(b, color, CARD_SWEEP)
	local halo = Look.halo(b, Theme.giver, 16)
	Motion.button(b, { hover = 1.03 })
	Look.pips(b, Vehicles.RARITY_PIPS[v.rarity], color, 9, 9)

	local preview = ridePreview(b)
	-- A locked secret ride hides behind a big glowing "?" until it's unlocked.
	local mystery = buildMystery(b, color)
	local nameLabel = Look.text(b, "Name", string.upper(v.name), UDim2.fromScale(0.88, 0.1), UDim2.fromScale(0.06, 0.61))
	Look.quiet(b, "Rarity", string.upper(v.rarity), UDim2.fromScale(0.86, 0.065), UDim2.fromScale(0.06, 0.735), color)

	-- The price or RIDE, in a strip along the bottom of the card.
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

	local card: Card = {
		vehicle = v,
		order = order,
		slot = slot,
		button = b,
		view = nil,
		preview = preview,
		mystery = mystery,
		nameLabel = nameLabel,
		sway = 0,
		edge = stroke,
		light = light,
		halo = halo,
		pill = pill,
		pillText = pillText,
		hovered = false,
		equipped = false,
	}
	table.insert(cards, card)
	Motion.pointed(b, function()
		card.hovered = true
		TweenService:Create(b, QUICK, { BackgroundColor3 = Look.CARD_HOVER }):Play()
		TweenService:Create(light, QUICK, { BackgroundTransparency = 0 }):Play()
	end, function()
		card.hovered = false
		TweenService:Create(b, QUICK, { BackgroundColor3 = b:GetAttribute("Bg") :: Color3? or Look.CARD }):Play()
		TweenService:Create(light, QUICK, { BackgroundTransparency = LIGHT }):Play()
	end)
	b.Activated:Connect(function()
		if b:GetAttribute("Owned") == true then
			Remotes.Shop:FireServer("equip", v.id)
		elseif v.rarity ~= "Secret" then
			Remotes.Shop:FireServer("buy", v.id)
		end
	end)
end

-- Seasonal win animations leave the shop with their season, except for whoever owns them.
local function refreshSeasonal()
	local now = workspace:GetServerTimeNow()
	local view = lastView
	for _, c in fxCards do
		local a = c.anim
		if a.season then
			local sold = WinAnims.isSold(a, now)
			c.slot.Visible = sold or (view ~= nil and table.find(view.ownedFx, a.id) ~= nil)
			c.rarity.Text = string.upper(a.rarity) .. (if sold then ` · UNTIL {Season.DATES[a.season].untilText}` else "")
		end
	end
end

local function buildFxCard(hud: Hud.Hud, grid: GuiObject, a: WinAnims.WinAnim, i: number)
	local f = Instance.new("Frame")
	f.Name = "Card"
	f.BackgroundColor3 = Look.CARD
	f.Active = true
	f.ZIndex = 7
	local slot = Motion.slot(grid, "Win_" .. a.id, i)
	slot.ZIndex = 7
	Motion.fill(f, slot)
	local color = rgb(Vehicles.RARITY_COLORS[a.rarity])
	local stroke, light = Look.card(f, color, 0.1)
	local halo = Look.halo(f, Theme.giver, 16)

	-- The preview window: your ride doing the animation, posed every frame while it plays.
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
	Look.pips(f, Vehicles.RARITY_PIPS[a.rarity], color, 14, 16)
	local rig = WinPreviewView.new(box, a.id, previewRide)

	-- "Hover to preview" badge; hidden while it plays.
	local badge = Look.quiet(box, "Badge", "▶  HOVER TO PREVIEW", UDim2.fromScale(0.6, 0.11), UDim2.fromScale(0.04, 0.85), Look.SUB)
	badge.ZIndex = 12
	-- Touch screens have no hover: tapping the window plays it (and tapping again stops).
	local tap = Instance.new("TextButton")
	tap.Name = "Tap"
	tap.Selectable = false -- a controller plays it by being on the button below
	tap.Size = UDim2.fromScale(1, 1)
	tap.BackgroundTransparency = 1
	tap.Text = ""
	tap.ZIndex = 13
	tap.Parent = box

	Look.text(f, "Name", string.upper(a.name), UDim2.fromScale(0.58, 0.1), UDim2.fromScale(0.05, 0.665))
	local rarity = Look.quiet(f, "Rarity", string.upper(a.rarity), UDim2.fromScale(0.58, 0.06), UDim2.fromScale(0.05, 0.775), color)
	local blurb = Look.quiet(f, "Blurb", a.blurb, UDim2.fromScale(0.58, 0.12), UDim2.fromScale(0.05, 0.85), Look.SUB)
	blurb.TextWrapped = true
	blurb.TextYAlignment = Enum.TextYAlignment.Top

	local action, actionEdge = Look.newButton(f, "Action", "", UDim2.fromScale(0.31, 0.17), UDim2.fromScale(0.66, 0.73), GOLD, false)

	local card: FxCard = {
		anim = a,
		slot = slot,
		rarity = rarity,
		frame = f,
		edge = stroke,
		light = light,
		halo = halo,
		rig = rig,
		badge = badge,
		action = action,
		actionEdge = actionEdge,
		t = 0,
		playing = nil,
	}
	table.insert(fxCards, card)

	Motion.pointed(f, function()
		startPreview(card, "hover")
	end, function()
		if card.playing == "hover" then
			stopPreview(card)
		end
	end, action)
	tap.Activated:Connect(function()
		if card.playing == "tap" then
			stopPreview(card)
		else
			startPreview(card, "tap")
		end
	end)
	action.Activated:Connect(function()
		local owned = action:GetAttribute("Owned") == true
		local equipped = action:GetAttribute("Equipped") == true
		if equipped then
			Remotes.Shop:FireServer("equipFx", "") -- press again to go back to the plain win
		elseif owned then
			Remotes.Shop:FireServer("equipFx", a.id)
		elseif lastView and lastView.shards < a.price then
			ShardsUi.open(hud, a.price - lastView.shards)
		else
			Remotes.Shop:FireServer("buyFx", a.id)
		end
	end)
end

function ShopUi.build(hud: Hud.Hud)
	local panel = Hud.panel(hud, "ShopPanel")
	panel.Size = UDim2.fromScale(0.68, 0.74)
	Look.header(panel, 0.165, 0.205)

	-- Header: title, shard balance, GET SHARDS.
	Look.text(panel, "Title", "SHOP", UDim2.fromScale(0.2, 0.08), UDim2.fromScale(0.03, 0.022)).FontFace = Look.TITLE
	local pill = Instance.new("Frame")
	pill.Name = "BalancePill"
	pill.Size = UDim2.fromScale(0.2, 0.06)
	pill.Position = UDim2.fromScale(0.555, 0.032)
	pill.BackgroundColor3 = Look.CARD
	pill.ZIndex = 7
	pill.Parent = panel
	Look.corner(pill, 0.42)
	Look.edge(pill, Theme.shard, 0.1)
	balance = Look.text(pill, "Balance", "", UDim2.fromScale(0.84, 0.6), UDim2.fromScale(0.08, 0.2), Theme.shard)
	;(balance :: TextLabel).TextXAlignment = Enum.TextXAlignment.Center
	local get, getEdge = Look.newButton(panel, "GetShards", "GET SHARDS", UDim2.fromScale(0.2, 0.06), UDim2.fromScale(0.77, 0.032), Skin.colors().outline, true)
	Skin.bind(function(colors)
		Look.paint(get, colors.outline, true)
		getEdge.Color = colors.bright
	end)
	local getSheen = Motion.sheenLoop(pill, 3)
	get.Activated:Connect(function()
		ShardsUi.open(hud)
	end)

	-- Tabs.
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

	-- RIDES: loot boxes and the grid.
	local open = Look.newButton(
		panel,
		"OpenBox",
		"",
		UDim2.fromScale(0.2, 0.062),
		UDim2.fromScale(0.77, 0.125),
		rgb(Vehicles.RARITY_COLORS.Legendary),
		false
	)
	open.Activated:Connect(function()
		Remotes.Shop:FireServer("open")
	end)
	boxButton = open
	-- The box itself, sitting on the button's left end and bigger than it.
	local boxView = Instance.new("ViewportFrame")
	boxView.Name = "Box"
	boxView.AnchorPoint = Vector2.new(0.5, 0.5)
	boxView.SizeConstraint = Enum.SizeConstraint.RelativeYY
	boxView.Size = UDim2.fromScale(2.5, 2.5)
	boxView.Position = UDim2.fromScale(-0.21, 0.42)
	boxView.BackgroundTransparency = 1
	boxView.Ambient = Color3.fromRGB(125, 125, 145)
	boxView.LightColor = Color3.new(1, 1, 1)
	boxView.LightDirection = Vector3.new(-0.5, -1, -0.6)
	boxView.ZIndex = 9
	boxView.Visible = false
	boxView.Parent = open
	local boxCamera = Instance.new("Camera")
	boxCamera.FieldOfView = 20
	boxCamera.CFrame = CFrame.lookAt(Vector3.new(0, 6.5, 17), Vector3.new(0, 1.6, 0))
	boxCamera.Parent = boxView
	boxView.CurrentCamera = boxCamera
	boxPicture = boxView
	local box = CrateView.new(boxView, false)
	local function poseBox(t: number, gap: number)
		CrateView.place(box, {
			base = CFrame.Angles(0, 0.36, 0),
			wide = 1,
			tall = 1,
			gap = gap,
			lidTilt = -0.12 * gap,
			time = t,
			light = rgb(Vehicles.RARITY_COLORS.Legendary),
			glow = 0.55,
			cracks = 0,
		})
	end
	poseBox(0, 0)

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
	scrollPad.PaddingLeft = UDim.new(0, 6) -- room for a card to swell without being cut off
	scrollPad.PaddingRight = UDim.new(0.02, 0)
	scrollPad.PaddingBottom = UDim.new(0, 8)
	scrollPad.Parent = scroll
	local grid = Instance.new("UIGridLayout")
	-- Four cards a row; each card's height comes from its width (set in pixels below).
	grid.CellSize = UDim2.new(0.235, 0, 0, 180)
	grid.CellPadding = UDim2.new(0.0185, 0, 0, 10)
	grid.SortOrder = Enum.SortOrder.LayoutOrder
	grid.Parent = scroll
	-- A UIAspectRatioConstraint on the grid fits each card inside CellSize, so a cell
	-- height of 0 shrank every card to nothing. Work the height out from the width instead.
	local function sizeCells()
		local width = scroll.AbsoluteSize.X - scroll.ScrollBarThickness
		if width > 0 then
			grid.CellSize = UDim2.new(0.235, 0, 0, math.floor(width * 0.235 / 0.82))
		end
	end
	scroll:GetPropertyChangedSignal("AbsoluteSize"):Connect(sizeCells)
	sizeCells()

	local order = 0
	local sections: { Vehicles.Rarity } = table.clone(Vehicles.RARITY_ORDER)
	table.insert(sections, "Secret" :: Vehicles.Rarity) -- achievement rides, last
	for _, rarity in sections do
		for _, v in Vehicles.LIST do
			if v.rarity == rarity and not Market.isTraded(v) then
				order += 1
				buildRideCard(scroll, v, order)
			end
		end
	end
	tabPages.rides = { open, scroll }
	tabPages.legendary = { LegendaryUi.build(hud, panel) }

	-- WIN ANIMATIONS: a hint and a scrolling grid of big preview cards, two a row with
	-- two rows in view.
	local hint = Look.quiet(
		panel,
		"Hint",
		"HOVER TO WATCH  ·  TAP ON TOUCH",
		UDim2.fromScale(0.245, 0.028),
		UDim2.fromScale(0.73, 0.142),
		Look.SUB
	)
	hint.TextXAlignment = Enum.TextXAlignment.Right
	local fxGrid = Instance.new("ScrollingFrame")
	fxGrid.Name = "WinAnimations"
	fxGrid.BackgroundTransparency = 1
	fxGrid.BorderSizePixel = 0
	fxGrid.ScrollBarThickness = 4
	fxGrid.ScrollBarImageColor3 = Theme.track
	fxGrid.ScrollingDirection = Enum.ScrollingDirection.Y
	fxGrid.AutomaticCanvasSize = Enum.AutomaticSize.Y
	fxGrid.CanvasSize = UDim2.new()
	fxGrid.Size = UDim2.fromScale(0.96, 0.76)
	fxGrid.Position = UDim2.fromScale(0.02, 0.225)
	fxGrid.ZIndex = 6
	fxGrid.Parent = panel
	local fxPad = Instance.new("UIPadding")
	fxPad.PaddingTop = UDim.new(0, 6)
	fxPad.PaddingLeft = UDim.new(0, 6) -- room for a card to swell without being cut off
	fxPad.PaddingRight = UDim.new(0.02, 0)
	fxPad.PaddingBottom = UDim.new(0, 8)
	fxPad.Parent = fxGrid
	local fxLayout = Instance.new("UIGridLayout")
	fxLayout.CellSize = UDim2.new(0.485, 0, 0, 160)
	fxLayout.CellPadding = UDim2.new(0.02, 0, 0, 10)
	fxLayout.SortOrder = Enum.SortOrder.LayoutOrder
	fxLayout.Parent = fxGrid
	-- Cell height in pixels (a 0 height would collapse the cards): two rows fill the view.
	local function sizeFxCells()
		local h = fxGrid.AbsoluteSize.Y
		if h > 0 then
			fxLayout.CellSize = UDim2.new(0.485, 0, 0, math.floor((h - 6 - 8 - 10) / 2))
		end
	end
	fxGrid:GetPropertyChangedSignal("AbsoluteSize"):Connect(sizeFxCells)
	sizeFxCells()
	-- Cheapest first, so the rare ones are further down. The seasonal ones too.
	local byPrice = table.clone(WinAnims.LIST)
	table.sort(byPrice, function(x: WinAnims.WinAnim, y: WinAnims.WinAnim)
		return x.price < y.price
	end)
	for i, a in byPrice do
		buildFxCard(hud, fxGrid, a, i)
	end
	refreshSeasonal()
	tabPages.win = { hint, fxGrid }

	-- GUI SKINS.
	local skins = SkinCards.new(panel, true)
	skinCards = skins
	local skinHint = Look.quiet(
		panel,
		"SkinHint",
		"RESTYLES THE BAR AND THE GUI",
		UDim2.fromScale(0.245, 0.028),
		UDim2.fromScale(0.73, 0.142),
		Look.SUB
	)
	skinHint.TextXAlignment = Enum.TextXAlignment.Right
	tabPages.skins = { skinHint, skins.scroll }
	setTab("rides")

	shopPanel = panel
	Hud.onPanelOpen(panel, function()
		applyWaiting()
		refreshSeasonal() -- a season may have begun or ended
		-- Cards in sight rise into place one after another.
		scroll.CanvasPosition = Vector2.zero
		local sorted = table.clone(cards)
		table.sort(sorted, function(x: Card, y: Card)
			return x.slot.LayoutOrder < y.slot.LayoutOrder
		end)
		local first: { GuiObject } = {}
		for i = 1, math.min(12, #sorted) do
			table.insert(first, sorted[i].button)
		end
		Motion.cascade(first, UDim2.fromScale(0, 0.5))
		local wins: { GuiObject } = {}
		for _, c in fxCards do
			table.insert(wins, c.frame)
		end
		Motion.cascade(wins, UDim2.fromScale(0, 0.3))
		SkinCards.cascade(skins)
		LegendaryUi.cascade()
	end)
	panel:GetAttributeChangedSignal("Open"):Connect(function()
		if Hud.isPanelOpen(panel) then
			if not Motion.reduced() then
				getSheen:Play()
			end
			return
		end
		getSheen:Pause()
		for _, c in fxCards do
			if c.playing then
				stopPreview(c)
			end
		end
		SkinCards.stop(skins)
	end)

	-- Play the previews that are on.
	local clock = 0
	RunService.Heartbeat:Connect(function(dt)
		clock += dt
		if panel.Visible then
			fillPreviews()
		end
		if panel.Visible and currentTab == "rides" and not Motion.reduced() then
			-- The ride under the cursor and the one you're riding turn and hover in their
			-- windows; the rest keep still, which also keeps them cheap to draw.
			for _, c in cards do
				if c.mystery.frame.Visible then
					-- Each at its own moment, so they don't all shake together.
					moveMystery(c.mystery, clock + c.order * 1.3, scroll)
				end
				local want = if c.hovered then 1 elseif c.equipped then 0.55 else 0
				local view = c.view
				if view and (c.sway ~= want or want > 0) then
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
			-- An unopened loot box rattles every couple of seconds.
			local since = clock % 2.4
			local boxes = if lastView then lastView.boxes else 0
			-- Its lid jumps with it; in between, the picture keeps still, which is cheap to draw.
			local rattle = if boxes > 0 and since < 0.5 then 1 - since * 2 else 0
			open.Rotation = math.sin(since * 45) * 3 * rattle
			if boxes > 0 and since < 0.6 then
				poseBox(clock, 0.7 * rattle * math.abs(math.sin(since * 22)))
			end
		end
		if panel.Visible and currentTab == "win" then
			for _, c in fxCards do
				if c.playing then
					c.t += dt
					WinPreviewView.show(c.rig, c.t)
				end
			end
		end
		if panel.Visible and currentTab == "skins" then
			SkinCards.step(skins, dt)
		end
		if panel.Visible and currentTab == "legendary" then
			LegendaryUi.step(dt)
		end
	end)
end

local waiting: View? = nil -- news that came while the shop was closed

local function setPill(c: Card, label: string, bg: Color3, fg: Color3)
	c.pillText.Text = label
	c.pillText.TextColor3 = fg
	c.pill.BackgroundColor3 = bg
end

local function apply(view: View)
	local before = lastView
	lastView = view
	local money = balance
	if money then
		Motion.count(money, view.shards, function(n)
			money.Text = `{n} SHARDS`
		end)
	end
	local open = boxButton
	if open then
		open.Text = if view.boxes > 0 then `OPEN LOOT BOX ({view.boxes})` else "NO LOOT BOXES"
		Look.paint(open, rgb(Vehicles.RARITY_COLORS.Legendary), view.boxes > 0)
		open.TextTransparency = if view.boxes > 0 then 0 else 0.4
	end
	if boxPicture then
		boxPicture.Visible = view.boxes > 0
		local pad = if open then open:FindFirstChildOfClass("UIPadding") :: UIPadding? else nil
		if pad then
			pad.PaddingLeft = UDim.new(if view.boxes > 0 then 0.19 else 0.08, 0) -- room for it
		end
	end

	local skins = skinCards
	if skins then
		SkinCards.refresh(skins, view)
	end
	LegendaryUi.refresh(view)

	-- Win animations preview on the ride you're riding.
	if view.equipped ~= previewRide and Vehicles.get(view.equipped) then
		previewRide = view.equipped
		for _, c in fxCards do
			WinPreviewView.setVehicle(c.rig, previewRide)
		end
	end
	refreshSeasonal()
	for _, c in fxCards do
		local owned = table.find(view.ownedFx, c.anim.id) ~= nil
		local equipped = view.equippedFx == c.anim.id
		if before and equipped and before.equippedFx ~= c.anim.id then
			Motion.pop(c.action, 0.8)
		end
		if before and owned and not table.find(before.ownedFx, c.anim.id) then
			Motion.sheen(c.frame)
		end
		c.action:SetAttribute("Owned", owned)
		c.action:SetAttribute("Equipped", equipped)
		if equipped then
			c.action.Text = "EQUIPPED ✓"
			Look.paint(c.action, Theme.giver, false)
			c.actionEdge.Color = Theme.giver
			c.action.TextTransparency = 0
		elseif owned then
			c.action.Text = "EQUIP"
			Look.paint(c.action, Theme.text, false)
			c.actionEdge.Color = Theme.text
			c.action.TextTransparency = 0
		else
			-- Bright once you can afford it.
			local enough = view.shards >= c.anim.price
			c.action.Text = `{c.anim.price} SHARDS`
			Look.paint(c.action, GOLD, enough)
			c.actionEdge.Color = GOLD
			c.action.TextTransparency = if enough then 0 else 0.1
		end
		c.halo.Transparency = if equipped then 0.55 else 1
		c.edge.Color = if equipped then Theme.giver else rgb(Vehicles.RARITY_COLORS[c.anim.rarity])
	end

	for _, c in cards do
		local owned = table.find(view.owned, c.vehicle.id) ~= nil
		local secret = c.vehicle.rarity == "Secret"
		local hidden = Inventory.isMystery(c.vehicle, view.owned)
		c.preview.Visible = not hidden
		c.mystery.frame.Visible = hidden
		c.nameLabel.Text = if hidden then "???" else string.upper(c.vehicle.name)
		local rarityColor = rgb(Vehicles.RARITY_COLORS[c.vehicle.rarity])
		local b = c.button
		b:SetAttribute("Owned", owned)
		c.equipped = c.vehicle.id == view.equipped
		if before and c.equipped and before.equipped ~= c.vehicle.id then
			Motion.pop(c.pill, 0.7)
		end
		if before and owned and not table.find(before.owned, c.vehicle.id) then
			-- Just got it.
			Motion.pop(b, 0.85)
			Motion.sheen(b)
		end
		b.BackgroundTransparency = if owned or not secret then 0 else 0.4
		local bg, edgeColor = Look.CARD, rarityColor
		if c.vehicle.id == view.equipped then
			setPill(c, "RIDING ✓", Look.ON, Theme.text)
			edgeColor = Theme.giver
		elseif owned then
			setPill(c, "RIDE", Look.STEEL, Theme.text)
		elseif secret then
			-- Never sold: says which achievement unlocks it.
			local a = Achievements.forReward(c.vehicle.id)
			setPill(c, if a then string.upper(a.desc) else "SECRET", Color3.fromRGB(44, 16, 48), rarityColor)
		else
			-- For sale: indigo, so it stands out from what you own. Bright once you can afford it.
			local enough = view.shards >= c.vehicle.price
			setPill(
				c,
				`{c.vehicle.price} SHARDS`,
				if enough then STOCK else STOCK:Lerp(Color3.new(0, 0, 0), 0.6),
				if enough then Look.INK else Color3.fromRGB(190, 180, 230)
			)
			bg, edgeColor = STOCK_COLOR, STOCK
		end
		b:SetAttribute("Bg", bg)
		if not c.hovered then
			b.BackgroundColor3 = bg
		end
		c.edge.Color = edgeColor
		c.halo.Transparency = if c.equipped then 0.5 else 1
	end
end

-- The profile changed. While the shop is closed nothing is redrawn: a profile comes in
-- after every run, and all these cards take a while on a phone.
function ShopUi.refresh(view: View)
	local panel = shopPanel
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

return ShopUi
