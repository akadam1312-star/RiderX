--!strict
-- The shop, in the same neon glass look as the main menu. Three tabs:
--   RIDES           every ride with a live 3D preview. The stock rotates every 10 minutes
--                   (same for everyone): rides in stock come first, highlighted indigo,
--                   and can be bought with shards; owned rides can always be ridden.
--                   Secret rides you haven't unlocked show as a "?" (shared/Inventory).
--                   Loot boxes from player levels are opened here too.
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
local Hud = require("./Hud")
local Inventory = require(ReplicatedStorage.Shared.Inventory)
local Motion = require("./Motion")
local Remotes = require("./Remotes")
local ShardsUi = require("./ShardsUi")
local ShopStock = require(ReplicatedStorage.Shared.ShopStock)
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

type Tab = "rides" | "win" | "skins"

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
	view: BikeView.BikeView,
	preview: ViewportFrame,
	mystery: Mystery, -- the big "?" over a locked secret ride
	nameLabel: TextLabel,
	sway: number, -- 0..1, how much the ride is turning in its window
	edge: UIStroke,
	pill: Frame,
	pillText: TextLabel,
	hovered: boolean,
	equipped: boolean,
}

type FxCard = {
	anim: WinAnims.WinAnim,
	frame: Frame,
	edge: UIStroke,
	rig: WinPreviewView.Rig,
	badge: TextLabel,
	action: TextButton,
	actionEdge: UIStroke,
	t: number,
	playing: "hover" | "tap" | nil,
}

local ShopUi = {}

local FONT = Enum.Font.GothamBlack
-- Same glass and neon as the main menu cards.
local CARD = Color3.fromRGB(0, 26, 30)
local CARD_HOVER = Color3.fromRGB(0, 52, 60)
local HERO = Color3.fromRGB(0, 70, 80)
local SUB_TEXT = Color3.fromRGB(150, 215, 222)
local DIM_TEXT = Color3.fromRGB(110, 120, 128)
local EDGE_IDLE = 0.55
local STOCK_COLOR = Color3.fromRGB(28, 16, 78) -- in stock: indigo
local STOCK_STROKE = Color3.fromRGB(115, 80, 255)
local FX_CARD = Color3.fromRGB(26, 18, 4)
local FX_STROKE = Color3.fromRGB(255, 190, 40) -- win animations: gold
local QUICK = TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

local cards: { Card } = {}
local fxCards: { FxCard } = {}
local balance: TextLabel? = nil
local restock: TextLabel? = nil
local boxButton: TextButton? = nil
local lastView: View? = nil
local shownWindow = -1
local previewRide = Vehicles.STARTER_ID
local tabButtons: { [Tab]: TextButton } = {}
local tabPages: { [Tab]: { GuiObject } } = { rides = {}, win = {}, skins = {} }
local currentTab: Tab = "rides"
local skinCards: SkinCards.SkinCards? = nil
local tabMarker: Frame? = nil -- the bright line under the open tab
local TABS: { { id: Tab, label: string, x: number, w: number } } = {
	{ id = "rides", label = "RIDES", x = 0.03, w = 0.12 },
	{ id = "win", label = "WIN ANIMATIONS", x = 0.165, w = 0.25 },
	{ id = "skins", label = "GUI SKINS", x = 0.43, w = 0.16 },
}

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

-- Big white text; the global text outline gives it the bright cyan edge.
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

-- Small secondary text with its own faint stroke, so the bright outline leaves it alone
-- (small grey text with a thick cyan outline turns to mush).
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

local function button(parent: Instance, name: string, label: string, size: UDim2, pos: UDim2, bg: Color3, stroke: Color3): (TextButton, UIStroke)
	local b = Instance.new("TextButton")
	b.Name = name
	b.Size = size
	b.Position = pos
	b.BackgroundColor3 = bg
	b.AutoButtonColor = false
	b.Font = FONT
	b.TextScaled = true
	b.TextColor3 = Theme.text
	b.Text = label
	b.ZIndex = 8
	b.Parent = parent
	corner(b, UDim.new(0.3, 0))
	local s = edge(b, stroke, 1.5, 0)
	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0.2, 0)
	pad.PaddingBottom = UDim.new(0.2, 0)
	pad.PaddingLeft = UDim.new(0.06, 0)
	pad.PaddingRight = UDim.new(0.06, 0)
	pad.Parent = b
	b.MouseEnter:Connect(function()
		TweenService:Create(b, QUICK, { BackgroundColor3 = bg:Lerp(stroke, 0.25) }):Play()
	end)
	b.MouseLeave:Connect(function()
		TweenService:Create(b, QUICK, { BackgroundColor3 = b:GetAttribute("Bg") :: Color3? or bg }):Play()
	end)
	b:SetAttribute("Bg", bg)
	Motion.centre(b)
	Motion.button(b)
	return b, s
end

local function setButtonColor(b: TextButton, bg: Color3)
	b:SetAttribute("Bg", bg)
	b.BackgroundColor3 = bg
end

local function ridePreview(parent: Instance, vehicleId: string): BikeView.BikeView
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
	local view = BikeView.new(false, vehicleId, world)
	BikeView.placeStatic(view, CFrame.new())
	return view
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
		local l = text(frame, name, "?", UDim2.fromScale(1, 1), UDim2.new(), color)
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
	TweenService:Create(c.edge, QUICK, { Transparency = 0, Thickness = 2.5 }):Play()
	Motion.tween(Motion.scaleOf(c.frame), Motion.BOUNCE, { Scale = 1.02 })
	Motion.sheen(c.frame)
end

local function stopPreview(c: FxCard)
	c.playing = nil
	c.t = 0
	c.badge.Visible = true
	WinPreviewView.show(c.rig, 0)
	Motion.tween(Motion.scaleOf(c.frame), Motion.QUICK, { Scale = 1 })
	local view = lastView
	local equipped = view ~= nil and view.equippedFx == c.anim.id
	TweenService:Create(c.edge, QUICK, { Transparency = if equipped then 0 else 0.3, Thickness = if equipped then 2.5 else 1.5 }):Play()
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
	Motion.fill(b, slot)
	corner(b, UDim.new(0.07, 0))
	Motion.button(b, { hover = 1.03 })
	local stroke = edge(b, color, 1.5, 0.35)

	-- A rarity coloured glow strip along the top.
	local strip = Instance.new("Frame")
	strip.Name = "Strip"
	strip.BorderSizePixel = 0
	strip.BackgroundColor3 = color
	strip.Size = UDim2.new(0.5, 0, 0, 3)
	strip.Position = UDim2.fromScale(0.25, 0)
	strip.ZIndex = 8
	strip.Parent = b
	corner(strip, UDim.new(1, 0))

	local view = ridePreview(b, v.id)
	local preview = b:FindFirstChild("Preview") :: ViewportFrame
	-- A locked secret ride hides behind a big glowing "?" until it's unlocked.
	local mystery = buildMystery(b, color)
	local nameLabel = text(b, "Name", string.upper(v.name), UDim2.fromScale(0.86, 0.1), UDim2.fromScale(0.07, 0.6))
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
	local pillText = quiet(pill, "Text", "", UDim2.fromScale(0.9, 0.62), UDim2.fromScale(0.05, 0.19), Theme.text)
	pillText.TextXAlignment = Enum.TextXAlignment.Center

	local card: Card = {
		vehicle = v,
		order = order,
		slot = slot,
		button = b,
		view = view,
		preview = preview,
		mystery = mystery,
		nameLabel = nameLabel,
		sway = 0,
		edge = stroke,
		pill = pill,
		pillText = pillText,
		hovered = false,
		equipped = false,
	}
	table.insert(cards, card)
	b.MouseEnter:Connect(function()
		card.hovered = true
		TweenService:Create(b, QUICK, { BackgroundColor3 = CARD_HOVER }):Play()
		TweenService:Create(stroke, QUICK, { Transparency = 0 }):Play()
	end)
	b.MouseLeave:Connect(function()
		card.hovered = false
		TweenService:Create(b, QUICK, { BackgroundColor3 = b:GetAttribute("Bg") :: Color3? or CARD }):Play()
		TweenService:Create(stroke, QUICK, { Transparency = b:GetAttribute("EdgeAlpha") :: number? or 0.35 }):Play()
	end)
	b.Activated:Connect(function()
		if b:GetAttribute("Owned") == true then
			Remotes.Shop:FireServer("equip", v.id)
		elseif v.rarity ~= "Secret" then
			Remotes.Shop:FireServer("buy", v.id)
		end
	end)
end

local function buildFxCard(grid: GuiObject, a: WinAnims.WinAnim, i: number)
	local f = Instance.new("Frame")
	f.Name = "Card"
	f.BackgroundColor3 = FX_CARD
	f.BackgroundTransparency = 0.15
	f.Active = true
	f.ZIndex = 7
	local slot = Motion.slot(grid, "Win_" .. a.id, i)
	slot.ZIndex = 7
	Motion.fill(f, slot)
	corner(f, UDim.new(0.06, 0))
	local stroke = edge(f, FX_STROKE, 1.5, 0.3)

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
	corner(box, UDim.new(0.08, 0))
	edge(box, FX_STROKE, 1, 0.7)
	local rig = WinPreviewView.new(box, a.id, previewRide)

	-- "Hover to preview" badge; hidden while it plays.
	local badge = quiet(box, "Badge", "▶  HOVER TO PREVIEW", UDim2.fromScale(0.6, 0.11), UDim2.fromScale(0.04, 0.85), FX_STROKE)
	badge.ZIndex = 12
	-- Touch screens have no hover: tapping the window plays it (and tapping again stops).
	local tap = Instance.new("TextButton")
	tap.Name = "Tap"
	tap.Size = UDim2.fromScale(1, 1)
	tap.BackgroundTransparency = 1
	tap.Text = ""
	tap.ZIndex = 13
	tap.Parent = box

	text(f, "Name", string.upper(a.name), UDim2.fromScale(0.58, 0.11), UDim2.fromScale(0.05, 0.69))
	local blurb = quiet(f, "Blurb", a.blurb, UDim2.fromScale(0.58, 0.15), UDim2.fromScale(0.05, 0.81), SUB_TEXT)
	blurb.TextWrapped = true
	blurb.TextYAlignment = Enum.TextYAlignment.Top

	local action, actionEdge = button(f, "Action", "", UDim2.fromScale(0.31, 0.17), UDim2.fromScale(0.66, 0.73), FX_CARD, FX_STROKE)

	local card: FxCard = {
		anim = a,
		frame = f,
		edge = stroke,
		rig = rig,
		badge = badge,
		action = action,
		actionEdge = actionEdge,
		t = 0,
		playing = nil,
	}
	table.insert(fxCards, card)

	f.MouseEnter:Connect(function()
		startPreview(card, "hover")
	end)
	f.MouseLeave:Connect(function()
		if card.playing == "hover" then
			stopPreview(card)
		end
	end)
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
		else
			Remotes.Shop:FireServer("buyFx", a.id)
		end
	end)
end

function ShopUi.build(hud: Hud.Hud)
	local topButton = Hud.topButton(hud, "ShopButton", "SHOP", 1)
	local panel = Hud.panel(hud, "ShopPanel")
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

	-- Header: title, shard balance, GET SHARDS.
	text(panel, "Title", "SHOP", UDim2.fromScale(0.2, 0.075), UDim2.fromScale(0.03, 0.025))
	local pill = Instance.new("Frame")
	pill.Name = "BalancePill"
	pill.Size = UDim2.fromScale(0.2, 0.06)
	pill.Position = UDim2.fromScale(0.555, 0.032)
	pill.BackgroundColor3 = CARD
	pill.BackgroundTransparency = 0.1
	pill.ZIndex = 7
	pill.Parent = panel
	corner(pill, UDim.new(1, 0))
	edge(pill, Theme.shard, 1, 0.5)
	balance = text(pill, "Balance", "", UDim2.fromScale(0.84, 0.6), UDim2.fromScale(0.08, 0.2), Theme.shard)
	;(balance :: TextLabel).TextXAlignment = Enum.TextXAlignment.Center
	local get = button(panel, "GetShards", "GET SHARDS", UDim2.fromScale(0.2, 0.06), UDim2.fromScale(0.77, 0.032), HERO, Theme.outline)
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

	-- RIDES: restock timer, loot boxes, the grid.
	restock = quiet(panel, "Restock", "", UDim2.fromScale(0.15, 0.032), UDim2.fromScale(0.605, 0.14), SUB_TEXT)
	;(restock :: TextLabel).TextXAlignment = Enum.TextXAlignment.Right
	local open = button(
		panel,
		"OpenBox",
		"",
		UDim2.fromScale(0.2, 0.062),
		UDim2.fromScale(0.77, 0.125),
		Color3.fromRGB(40, 30, 0),
		rgb(Vehicles.RARITY_COLORS.Legendary)
	)
	open.Activated:Connect(function()
		Remotes.Shop:FireServer("open")
	end)
	boxButton = open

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
			if v.rarity == rarity then
				order += 1
				buildRideCard(scroll, v, order)
			end
		end
	end
	tabPages.rides = { restock :: TextLabel, open, scroll }

	-- WIN ANIMATIONS: a hint and a scrolling grid of big preview cards, two a row with
	-- two rows in view.
	local hint = quiet(
		panel,
		"Hint",
		"HOVER TO WATCH  ·  TAP ON TOUCH",
		UDim2.fromScale(0.365, 0.03),
		UDim2.fromScale(0.61, 0.141),
		SUB_TEXT
	)
	hint.TextXAlignment = Enum.TextXAlignment.Right
	local fxGrid = Instance.new("ScrollingFrame")
	fxGrid.Name = "WinAnimations"
	fxGrid.BackgroundTransparency = 1
	fxGrid.BorderSizePixel = 0
	fxGrid.ScrollBarThickness = 4
	fxGrid.ScrollBarImageColor3 = FX_STROKE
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
	for i, a in WinAnims.LIST do
		buildFxCard(fxGrid, a, i)
	end
	tabPages.win = { hint, fxGrid }

	-- GUI SKINS.
	local skins = SkinCards.new(panel, true)
	skinCards = skins
	local skinHint = quiet(
		panel,
		"SkinHint",
		"RESTYLES THE PHASE BAR AND THE WHOLE GUI",
		UDim2.fromScale(0.365, 0.03),
		UDim2.fromScale(0.61, 0.141),
		SUB_TEXT
	)
	skinHint.TextXAlignment = Enum.TextXAlignment.Right
	tabPages.skins = { skinHint, skins.scroll }
	setTab("rides")

	topButton.Activated:Connect(function()
		Hud.togglePanel(hud, panel)
	end)
	Hud.onPanelOpen(panel, function()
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

	-- Play the previews that are on, and keep the restock countdown going.
	local acc = 0
	local clock = 0
	RunService.Heartbeat:Connect(function(dt)
		clock += dt
		if panel.Visible and currentTab == "rides" and not Motion.reduced() then
			-- The ride under the cursor and the one you're riding turn and hover in their
			-- windows; the rest keep still, which also keeps them cheap to draw.
			for _, c in cards do
				if c.mystery.frame.Visible then
					-- Each at its own moment, so they don't all shake together.
					moveMystery(c.mystery, clock + c.order * 1.3, scroll)
				end
				local want = if c.hovered then 1 elseif c.equipped then 0.55 else 0
				if c.sway ~= want or want > 0 then
					c.sway = UiMotion.approach(c.sway, want, 8, dt)
					local turn = CFrame.Angles(0, math.sin(clock * 1.8) * 0.55 * c.sway, 0)
					BikeView.placeStatic(c.view, CFrame.new(0, math.sin(clock * 3) * 0.12 * c.sway, 0) * turn, c.sway, clock)
				end
			end
			-- An unopened loot box rattles every couple of seconds.
			local since = clock % 2.4
			local boxes = if lastView then lastView.boxes else 0
			open.Rotation = if boxes > 0 and since < 0.5 then math.sin(since * 45) * 3 * (1 - since * 2) else 0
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

local function setPill(c: Card, label: string, bg: Color3, fg: Color3)
	c.pillText.Text = label
	c.pillText.TextColor3 = fg
	c.pill.BackgroundColor3 = bg
end

function ShopUi.refresh(view: View)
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
		open.TextTransparency = if view.boxes > 0 then 0 else 0.5
	end

	local skins = skinCards
	if skins then
		SkinCards.refresh(skins, view)
	end

	-- Win animations preview on the ride you're riding.
	if view.equipped ~= previewRide and Vehicles.get(view.equipped) then
		previewRide = view.equipped
		for _, c in fxCards do
			WinPreviewView.setVehicle(c.rig, previewRide, c.t)
		end
	end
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
			setButtonColor(c.action, Color3.fromRGB(0, 60, 50))
			c.actionEdge.Color = Theme.giver
			c.action.TextTransparency = 0
		elseif owned then
			c.action.Text = "EQUIP"
			setButtonColor(c.action, HERO)
			c.actionEdge.Color = Theme.outline
			c.action.TextTransparency = 0
		else
			c.action.Text = `{c.anim.price} SHARDS`
			setButtonColor(c.action, Color3.fromRGB(60, 42, 4))
			c.actionEdge.Color = FX_STROKE
			c.action.TextTransparency = if view.shards >= c.anim.price then 0 else 0.45
		end
		if not c.playing then
			c.edge.Transparency = if equipped then 0 else 0.3
			c.edge.Thickness = if equipped then 2.5 else 1.5
		end
	end

	local window = ShopStock.window(workspace:GetServerTimeNow())
	shownWindow = window
	local stock = ShopStock.stock(window)
	for _, c in cards do
		local owned = table.find(view.owned, c.vehicle.id) ~= nil
		local secret = c.vehicle.rarity == "Secret"
		local hidden = Inventory.isMystery(c.vehicle, view.owned)
		c.preview.Visible = not hidden
		c.mystery.frame.Visible = hidden
		c.nameLabel.Text = if hidden then "???" else string.upper(c.vehicle.name)
		local inStock = not secret and table.find(stock, c.vehicle.id) ~= nil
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
		-- In-stock and owned rides first; the rest wait for a restock.
		c.slot.LayoutOrder = c.order + (if owned or inStock then 0 else 1000)
		b.BackgroundTransparency = if owned or inStock then 0.15 else 0.55
		local bg, edgeColor, edgeAlpha, thickness = CARD, rarityColor, 0.35, 1.5
		if c.vehicle.id == view.equipped then
			setPill(c, "RIDING ✓", Color3.fromRGB(0, 60, 50), Theme.text)
			edgeColor, edgeAlpha, thickness = Theme.giver, 0, 2.5
		elseif owned then
			setPill(c, "RIDE", HERO, Theme.text)
		elseif secret then
			-- Never sold: says which achievement unlocks it.
			local a = Achievements.forReward(c.vehicle.id)
			setPill(c, if a then string.upper(a.desc) else "SECRET", Color3.fromRGB(30, 10, 34), rarityColor)
			edgeAlpha = 0.6
		elseif not inStock then
			setPill(c, "NOT IN STOCK", Color3.fromRGB(14, 18, 20), DIM_TEXT)
			edgeAlpha = 0.75
		else
			-- In stock: highlighted in indigo so it stands out from the rest.
			setPill(
				c,
				`{c.vehicle.price} SHARDS`,
				STOCK_STROKE:Lerp(Color3.new(0, 0, 0), 0.35),
				if view.shards >= c.vehicle.price then Theme.text else Color3.fromRGB(190, 180, 230)
			)
			bg, edgeColor, edgeAlpha, thickness = STOCK_COLOR, STOCK_STROKE, 0, 2.5
		end
		b:SetAttribute("Bg", bg)
		b:SetAttribute("EdgeAlpha", edgeAlpha)
		if not c.hovered then
			b.BackgroundColor3 = bg
			c.edge.Transparency = edgeAlpha
		end
		c.edge.Color = edgeColor
		c.edge.Thickness = thickness
	end
end

return ShopUi
