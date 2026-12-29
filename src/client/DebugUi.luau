--!strict
-- Debug menu. The button only shows when the server says this player is a debug
-- user (adam's account, or anyone in Studio); the server checks every action again.
-- A few buttons are client-only previews (win animations, GUI skins, loot boxes) that
-- change nothing on the server.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DailyCourses = require(ReplicatedStorage.Shared.DailyCourses)
local DailyLevels = require(ReplicatedStorage.Shared.DailyLevels)
local Hud = require("./Hud")
local HudSkins = require(ReplicatedStorage.Shared.HudSkins)
local Look = require("./Look")
local Progression = require(ReplicatedStorage.Shared.Progression)
local Remotes = require("./Remotes")
local Theme = require("./Theme")
local Unlocks = require(ReplicatedStorage.Shared.Unlocks)
local WinAnims = require(ReplicatedStorage.Shared.WinAnims)
local WinFx = require("./WinFx")

export type Callbacks = {
	playWin: (WinFx.Kind) -> (),
	playDaily: (string) -> (),
	testBox: (Progression.Reward) -> (),
	tryMenu: (number) -> (), -- the menu with this many unlock steps open
	testMapSelect: () -> (),
	testRaceCall: () -> (),
	testInfiniteOffer: () -> (),
	testFirstRide: () -> (),
	testClip: () -> (),
	testLevelNudge: () -> (),
}

local DebugUi = {}

type Action = { id: string, label: string }

local ACTIONS: { Action } = {
	{ id = "shards100", label = "+100 SHARDS" },
	{ id = "xp500", label = "+500 XP" },
	{ id = "friend", label = "PRETEND A FRIEND IS HERE" },
	{ id = "box1", label = "+1 LOOT BOX (REAL)" },
	{ id = "unlockAll", label = "UNLOCK ALL RIDES" },
	{ id = "unlockRecolors", label = "UNLOCK ALL RECOLORS" },
	{ id = "unlockFx", label = "UNLOCK ALL WIN ANIMATIONS" },
	{ id = "unlockSkins", label = "UNLOCK ALL GUI SKINS" },
	{ id = "achieveNext", label = "UNLOCK NEXT ACHIEVEMENT" },
	{ id = "achieveAll", label = "UNLOCK ALL ACHIEVEMENTS" },
	{ id = "resetAchievements", label = "RESET ACHIEVEMENTS" },
	{ id = "challengeNext", label = "COMPLETE NEXT CHALLENGE" },
	{ id = "resetChallenges", label = "RESET CHALLENGES" },
	{ id = "streakDay", label = "STREAK: SKIP TO NEXT DAY" },
	{ id = "resetShards", label = "RESET PICKED-UP SHARDS" },
	{ id = "resetAll", label = "RESET MY PROFILE" },
}

-- Win animations to try, in order, and loot box prizes to preview (one per rarity, then recolors).
local WIN_ORDER: { WinFx.Kind } = { "basic" }
for _, a in WinAnims.LIST do
	table.insert(WIN_ORDER, a.id :: WinFx.Kind)
end
local BOX_PREVIEWS: { { label: string, reward: Progression.Reward } } = {
	{ label = "SHARDS", reward = { kind = "shards", amount = 6 } },
	{ label = "COMMON", reward = { kind = "ride", id = "bicycle" } },
	{ label = "RARE", reward = { kind = "ride", id = "limo" } },
	{ label = "EPIC", reward = { kind = "ride", id = "monster" } },
	{ label = "LEGENDARY", reward = { kind = "ride", id = "vortex" } },
	{ label = "MYTHIC", reward = { kind = "ride", id = "dreadwake" } },
	{ label = "RARE RECOLOR", reward = { kind = "ride", id = "limo-golden" } },
	{ label = "MYTHIC RECOLOR", reward = { kind = "ride", id = "dreadwake-albino" } },
}

local button: TextButton? = nil

local function winLabel(kind: WinFx.Kind): string
	local a = WinAnims.get(kind)
	return `TRY WIN: {if a then string.upper(a.name) else "PLAIN"}`
end

function DebugUi.build(hud: Hud.Hud, cb: Callbacks)
	local b = Hud.topButton(hud, "DebugButton", "DEBUG")
	b.Visible = false
	button = b
	local panel = Hud.panel(hud, "DebugPanel")
	panel.Size = UDim2.fromScale(0.46, 0.62)
	-- Their own frame, so that the grid doesn't lay out the panel's backdrop too.
	local cells = Instance.new("Frame")
	cells.Name = "Cells"
	cells.Size = UDim2.fromScale(1, 1)
	cells.BackgroundTransparency = 1
	cells.ZIndex = 6
	cells.Parent = panel
	local grid = Instance.new("UIGridLayout")
	grid.CellSize = UDim2.fromScale(0.46, 0.061)
	grid.CellPadding = UDim2.fromScale(0.03, 0.0125)
	grid.HorizontalAlignment = Enum.HorizontalAlignment.Center
	grid.VerticalAlignment = Enum.VerticalAlignment.Center
	grid.SortOrder = Enum.SortOrder.LayoutOrder
	grid.Parent = cells

	local order = 0
	local function add(label: string, onClick: (TextButton) -> ()): TextButton
		order += 1
		local a = Instance.new("TextButton")
		a.LayoutOrder = order
		a.AutoButtonColor = false
		a.Text = label
		a.FontFace = Look.NAME
		a.TextScaled = true
		a.ZIndex = 6
		a.Parent = cells
		Look.button(a, Theme.hazardMoving)
		Look.paint(a, Theme.hazardMoving, false)
		local pad = Instance.new("UIPadding")
		pad.PaddingTop = UDim.new(0.12, 0)
		pad.PaddingBottom = UDim.new(0.12, 0)
		pad.PaddingLeft = UDim.new(0.04, 0)
		pad.PaddingRight = UDim.new(0.04, 0)
		pad.Parent = a
		a.Activated:Connect(function()
			onClick(a)
		end)
		return a
	end

	for _, action in ACTIONS do
		add(action.label, function()
			Remotes.Debug:FireServer(action.id)
		end)
	end
	-- Client-only previews. Each click plays one, then the label moves to the next.
	local winIndex = 1
	add(winLabel(WIN_ORDER[1]), function(self)
		Hud.closePanels(hud)
		cb.playWin(WIN_ORDER[winIndex])
		winIndex = winIndex % #WIN_ORDER + 1
		self.Text = winLabel(WIN_ORDER[winIndex])
	end)
	-- Puts each skin on in turn, until the next profile update puts yours back.
	local skinIndex = 2
	add(`TRY SKIN: {string.upper(HudSkins.LIST[2].name)}`, function(self)
		Hud.setSkin(hud, HudSkins.LIST[skinIndex].id)
		skinIndex = skinIndex % #HudSkins.LIST + 1
		self.Text = `TRY SKIN: {string.upper(HudSkins.LIST[skinIndex].name)}`
	end)
	-- The main menu as a new player sees it, one unlock step further each click. Only for
	-- show: your next run puts your own menu back.
	local function menuLabel(steps: number): string
		return `TRY MENU: {if steps == 0 then "NEW PLAYER" else `+ {Unlocks.title(Unlocks.STEPS[steps].features)}`}`
	end
	local menuStep = 0
	add(menuLabel(0), function(self)
		Hud.closePanels(hud)
		cb.tryMenu(menuStep)
		menuStep = (menuStep + 1) % (#Unlocks.STEPS + 1)
		self.Text = menuLabel(menuStep)
	end)
	local boxIndex = 1
	add(`PREVIEW BOX, NO PRIZE: {BOX_PREVIEWS[1].label}`, function(self)
		Hud.closePanels(hud)
		cb.testBox(BOX_PREVIEWS[boxIndex].reward)
		boxIndex = boxIndex % #BOX_PREVIEWS + 1
		self.Text = `PREVIEW BOX, NO PRIZE: {BOX_PREVIEWS[boxIndex].label}`
	end)

	add("TEST MAP SELECT", function()
		Hud.closePanels(hud)
		cb.testMapSelect()
	end)

	add("TEST RACE CALL", function()
		Hud.closePanels(hud)
		cb.testRaceCall()
	end)

	add("SHOW TRY INFINITE CARD", function()
		cb.testInfiniteOffer()
	end)

	-- Picking a ride on it really buys that one.
	add("SHOW FIRST RIDE CARD", function()
		cb.testFirstRide()
	end)

	-- The button that otherwise comes after a great run, for the run that just ended.
	add("SHOW SHARE CLIP BUTTON", function()
		Hud.closePanels(hud)
		cb.testClip()
	end)

	add("SHOW NEXT LEVEL CARD", function()
		cb.testLevelNudge()
	end)

	-- Every version of every daily level in turn. Stars and shards only count on today's two.
	local dailies: { { id: string, label: string } } = {}
	for _, e in DailyLevels.LEVELS do
		local course = DailyCourses.find(e.key)
		for v in e.versions do
			local name = if course then string.upper(course.name) else e.key
			table.insert(dailies, { id = DailyLevels.versionId(e, v), label = `TRY DAILY: {name} {v}` })
		end
	end
	local dailyIndex = 1
	add(dailies[1].label, function(self)
		Hud.closePanels(hud)
		cb.playDaily(dailies[dailyIndex].id)
		dailyIndex = dailyIndex % #dailies + 1
		self.Text = dailies[dailyIndex].label
	end)

	b.Activated:Connect(function()
		Hud.togglePanel(hud, panel)
	end)
end

local isAllowed = false

function DebugUi.isAllowed(): boolean
	return isAllowed
end

function DebugUi.setAllowed(allowed: boolean)
	isAllowed = allowed
	local menuOpen = button and button.Parent and button.Parent:FindFirstChild("MainMenu")
	if button then
		-- Stays hidden under the main menu; closing the menu shows it.
		local gui = button.Parent
		local recording = gui ~= nil and gui:GetAttribute("Recording") == true
		button.Visible = allowed and not recording and not (menuOpen and menuOpen:GetAttribute("Open") == true)
	end
end

return DebugUi
