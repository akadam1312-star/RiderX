--!strict
-- Main menu: the title and big buttons down the left, over the start of a level with the
-- bike parked. While it is open the in-game HUD is hidden and no run is going; the MENU
-- button (top left, during play) brings it back.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local DebugUi = require("./DebugUi")
local Hud = require("./Hud")
local Theme = require("./Theme")

export type Callbacks = {
	play: () -> (),
	infinite: () -> (),
	menu: () -> (), -- the in-game MENU button
}

local MenuUi = {}

local FONT = Enum.Font.GothamBlack

-- Everything on the HUD that belongs to riding, hidden while the menu is up. Panels,
-- the duel invite and notices stay, and so do shards and player level.
local RIDE_HUD = {
	"Title",
	"LevelName",
	"Score",
	"Timer",
	"Best",
	"Flips",
	"Popup",
	"PhaseMeter",
	"PhaseLabel",
	"Message",
	"SubMessage",
	"Hint",
	"PhaseButton",
	"LevelsButton",
	"ShopButton",
	"RaceButton",
	"DebugButton",
	"MusicButton",
	"AchievementsButton",
	"MenuButton",
}
local ABOVE_SHADE = { "Shards", "PlayerLevel", "XpBar" }
-- Menu entries that just open an existing panel, by the panel's name.
local PANEL_BUTTONS = {
	{ text = "LEVELS", panel = "LevelPanel" },
	{ text = "RACE", panel = "RacePanel" },
	{ text = "SHOP", panel = "ShopPanel" },
	{ text = "ACHIEVEMENTS", panel = "AchievementsPanel" },
}

local hudRef: Hud.Hud
local root: Frame? = nil -- shade and buttons
local column: Frame? = nil -- title and buttons, hidden while a panel is open
local back: TextButton? = nil
local playButton: TextButton? = nil
local opened = false

local function button(parent: Instance, name: string, text: string, size: UDim2, pos: UDim2): TextButton
	local b = Instance.new("TextButton")
	b.Name = name
	b.Size = size
	b.Position = pos
	b.BackgroundColor3 = Color3.fromRGB(0, 30, 34)
	b.BackgroundTransparency = 0.15
	b.Text = text
	b.TextColor3 = Theme.text
	b.Font = FONT
	b.TextScaled = true
	b.ZIndex = 3
	b.Parent = parent
	local stroke = Instance.new("UIStroke")
	stroke.Color = Theme.track
	stroke.Thickness = 2
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = b
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.2, 0)
	corner.Parent = b
	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0.2, 0)
	pad.PaddingBottom = UDim.new(0.2, 0)
	pad.PaddingLeft = UDim.new(0.05, 0)
	pad.PaddingRight = UDim.new(0.05, 0)
	pad.Parent = b
	return b
end

local function setRideHud(visible: boolean)
	for _, name in RIDE_HUD do
		local child = hudRef.gui:FindFirstChild(name)
		if child then
			local show = visible
			if name == "PhaseButton" then
				show = visible and hudRef.isTouch
			elseif name == "DebugButton" then
				show = visible and DebugUi.isAllowed()
			end
			(child :: GuiObject).Visible = show
		end
	end
end

local function panels(): { Frame }
	local list: { Frame } = { hudRef.levelPanel }
	for _, child in hudRef.gui:GetChildren() do
		if child:IsA("Frame") and child:GetAttribute("Panel") then
			table.insert(list, child :: Frame)
		end
	end
	return list
end

-- While a panel is open it takes the screen, with a BACK button under it.
local function refreshPanels()
	local anyOpen = false
	for _, p in panels() do
		anyOpen = anyOpen or p.Visible
	end
	if column then
		column.Visible = not anyOpen
	end
	if back then
		back.Visible = anyOpen
	end
end

-- Call after every other UI module has built, so their buttons and panels exist.
function MenuUi.build(hud: Hud.Hud, cb: Callbacks)
	hudRef = hud

	local frame = Instance.new("Frame")
	frame.Name = "MainMenu"
	frame.Size = UDim2.fromScale(1, 1)
	frame.BackgroundTransparency = 1
	frame.Visible = false
	frame.ZIndex = 2
	frame.Parent = hud.gui
	root = frame

	-- Darkest behind the buttons, fading out so the level shows on the right.
	local shade = Instance.new("Frame")
	shade.Name = "Shade"
	shade.Size = UDim2.fromScale(1, 1)
	shade.BackgroundColor3 = Theme.background
	shade.BorderSizePixel = 0
	shade.Parent = frame
	local gradient = Instance.new("UIGradient")
	gradient.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.15),
		NumberSequenceKeypoint.new(0.35, 0.5),
		NumberSequenceKeypoint.new(1, 0.9),
	})
	gradient.Parent = shade

	local col = Instance.new("Frame")
	col.Name = "Column"
	col.Size = UDim2.fromScale(1, 1)
	col.BackgroundTransparency = 1
	col.ZIndex = 2
	col.Parent = frame
	column = col

	local title = Instance.new("TextLabel")
	title.Name = "GameName"
	title.Size = UDim2.fromScale(0.4, 0.11)
	title.Position = UDim2.fromScale(0.05, 0.07)
	title.BackgroundTransparency = 1
	title.Font = FONT
	title.Text = string.upper(Config.GAME_NAME)
	title.TextScaled = true
	title.TextColor3 = Theme.text
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.ZIndex = 3
	title.Parent = col
	local titleStroke = Instance.new("UIStroke")
	titleStroke.Color = Theme.outline
	titleStroke.Thickness = 2
	titleStroke.Parent = title
	local build = title:Clone() :: TextLabel
	build.Name = "Build"
	build.Size = UDim2.fromScale(0.3, 0.03)
	build.Position = UDim2.fromScale(0.05, 0.185)
	build.Text = Config.BUILD
	build.Parent = col

	local size = UDim2.fromScale(0.26, 0.08)
	local function row(i: number): UDim2
		return UDim2.fromScale(0.05, 0.24 + i * 0.095)
	end
	local play = button(col, "Play", "PLAY", size, row(0))
	play.BackgroundColor3 = Color3.fromRGB(0, 80, 90)
	play.Activated:Connect(function()
		cb.play()
	end)
	playButton = play
	button(col, "Infinite", "INFINITE", size, row(1)).Activated:Connect(function()
		cb.infinite()
	end)
	for i, entry in PANEL_BUTTONS do
		button(col, entry.panel, entry.text, size, row(i + 1)).Activated:Connect(function()
			local panel = hud.gui:FindFirstChild(entry.panel)
			if panel then
				local f = panel :: Frame
				Hud.closePanels(hud, f)
				f.Visible = true
			end
		end)
	end

	local b = button(frame, "Back", "BACK", UDim2.fromScale(0.2, 0.065), UDim2.fromScale(0.4, 0.895))
	b.Visible = false
	b.Activated:Connect(function()
		Hud.closePanels(hud)
	end)
	back = b

	for _, p in panels() do
		p:GetPropertyChangedSignal("Visible"):Connect(refreshPanels)
	end

	for _, name in ABOVE_SHADE do
		local child = hud.gui:FindFirstChild(name)
		if child then
			(child :: GuiObject).ZIndex = 3
		end
	end
	local notice = hud.notice
	notice.ZIndex = 9 -- "not enough shards" and the like must show over the menu and panels

	local menuButton = hud.levelsButton:Clone() :: TextButton
	menuButton.Name = "MenuButton"
	menuButton.Text = "MENU"
	menuButton.AnchorPoint = Vector2.zero
	menuButton.Position = UDim2.fromScale(0.02, 0.065)
	menuButton.Parent = hud.gui
	menuButton.Activated:Connect(function()
		cb.menu()
	end)
end

-- `levelName` is what PLAY will ride.
function MenuUi.open(levelName: string)
	opened = true
	Hud.closePanels(hudRef)
	setRideHud(false)
	if playButton then
		playButton.Text = `PLAY  ·  {string.upper(levelName)}`
	end
	refreshPanels()
	if root then
		root.Visible = true
	end
end

function MenuUi.close()
	if not opened then
		return
	end
	opened = false
	Hud.closePanels(hudRef)
	if root then
		root.Visible = false
	end
	setRideHud(true)
end

function MenuUi.isOpen(): boolean
	return opened
end

return MenuUi
