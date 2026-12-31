--!strict
-- PLAYERS, the owner's player lookup: search anyone who played by name, or pick one from
-- this server and the last to join any server, and see how long they played, what they
-- pressed, how their rides went and what they bought. Like all the owner's tools nothing on
-- the screen leads here: it's in client/FilmUi's hidden panel, and F in the main menu opens
-- it. The server decides who gets answers (server/LookupService).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Hud = require("./Hud")
local Look = require("./Look")
local Motion = require("./Motion")
local PlayerReport = require(ReplicatedStorage.Shared.PlayerReport)
local Remotes = require("./Remotes")
local Skin = require("./Skin")
local Theme = require("./Theme")

type Listed = { id: number, name: string, display: string, here: boolean, at: number? }

local LookupUi = {}

local TABS = { "OVERVIEW", "VISITS", "CLICKS", "BOUGHT", "LEVELS" }
local LIST_TOP, LIST_BOTTOM = 0.225, 0.965

local allowed = false
local hudRef: Hud.Hud
local panel: Frame
local box: TextBox
local list: ScrollingFrame
local grid: UIGridLayout
local heading: TextLabel
local back: TextButton
local again: TextButton
local marker: Frame
local tabs: { TextButton } = {}

local open = 1 -- tab
local players: { Listed } = {}
local report: PlayerReport.Report? = nil
local visit: number? = nil -- the one that's open on the VISITS tab
local message: string? = nil -- shown in place of the list

local function date(at: number): string
	return DateTime.fromUnixTimestamp(at):FormatLocalTime("D MMM YYYY, HH:mm", "en-us")
end

local function clear()
	for _, child in list:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
	list.CanvasPosition = Vector2.zero
end

local function fill(parent: GuiObject, left: string, right: string, leftColor: Color3, rightColor: Color3)
	local wide = if right == "" then 0.96 else math.clamp(#left / math.max(1, #left + #right), 0.4, 0.75) * 0.95
	Look.quiet(parent, "Left", left, UDim2.fromScale(wide, 0.6), UDim2.fromScale(0.02, 0.2), leftColor)
	if right ~= "" then
		local r = Look.quiet(parent, "Right", right, UDim2.fromScale(0.95 - wide, 0.6), UDim2.fromScale(0.03 + wide, 0.2), rightColor)
		r.TextXAlignment = Enum.TextXAlignment.Right
	end
end

local function line(order: number, row: PlayerReport.Row)
	local f = Instance.new("Frame")
	f.Name = "Row"
	f.LayoutOrder = order
	f.BorderSizePixel = 0
	f.BackgroundColor3 = Look.CARD_HOVER
	f.BackgroundTransparency = if row.head then 1 elseif order % 2 == 0 then 0.45 else 0.7
	f.ZIndex = 6
	f.Parent = list
	local right = row.b or ""
	if row.at then
		right = if right == "" then date(row.at) else `{right},  {date(row.at)}`
	end
	fill(f, row.a, right, if row.head then Skin.colors().bright else Theme.text, Look.SUB)
end

local function button(order: number, left: string, right: string, lit: boolean, onTap: () -> ())
	local slot = Motion.slot(list, "Pick", order)
	slot.ZIndex = 6
	local b = Look.newButton(slot, "Pick", "", UDim2.fromScale(1, 1), UDim2.new(), if lit then Skin.colors().outline else Look.SUB, false)
	local pad = b:FindFirstChildOfClass("UIPadding")
	if pad then
		pad:Destroy() -- it's for words on the button itself
	end
	fill(b, left, right, Theme.text, if lit then Skin.colors().bright else Look.SUB)
	b.Activated:Connect(function()
		onTap()
	end)
end

local draw: () -> ()

local function ask(action: string, value: any)
	message = "Looking..."
	report = nil
	visit = nil
	draw()
	Remotes.Lookup:FireServer(action, value)
end

local function matches(p: Listed, text: string): boolean
	return text == "" or string.find(string.lower(p.name), text, 1, true) ~= nil or string.find(string.lower(p.display), text, 1, true) ~= nil
end

local function typed(): string
	return string.lower((string.gsub(box.Text, "[@%s]", "")))
end

local function drawPlayers()
	local text = typed()
	local order = 0
	for _, p in players do
		if matches(p, text) then
			order += 1
			local name = if p.display == p.name then p.name else `{p.display}  @{p.name}`
			button(order, name, if p.here then "HERE NOW" elseif p.at then `Joined {date(p.at)}` else "", p.here, function()
				ask("user", p.id)
			end)
		end
	end
	if order == 0 then
		line(1, { a = if text == "" then "Nobody yet" else "Not one of the last players. Press FIND to look further back" })
	end
end

local function drawReport(r: PlayerReport.Report)
	local name = TABS[open]
	local rows = r.overview
	if name == "VISITS" then
		local v = if visit then r.visits[visit] else nil
		if not v then
			for i, one in r.visits do
				button(i, if one.now then "Playing now" else date(one.at), one.line, one.now, function()
					visit = i
					draw()
				end)
			end
			if #r.visits == 0 then
				line(1, { a = "No visits recorded yet. The next one will be here" })
			end
			return
		end
		button(0, "<  ALL VISITS", date(v.at), true, function()
			visit = nil
			draw()
		end)
		rows = v.rows
	elseif name == "CLICKS" then
		rows = r.clicks
	elseif name == "BOUGHT" then
		rows = r.bought
	elseif name == "LEVELS" then
		rows = r.levels
	end
	for i, row in rows do
		line(i, row)
	end
end

draw = function()
	clear()
	local r = report
	back.Visible = r ~= nil or message ~= nil
	again.Visible = r ~= nil
	heading.Visible = r ~= nil or message == nil
	heading.Text = if r then (if r.display == r.name then r.name else `{r.display}  @{r.name}`) else "HERE AND LAST TO JOIN"
	heading.Position = UDim2.fromScale(if r then 0.13 else 0.03, heading.Position.Y.Scale)
	marker.Visible = r ~= nil
	for i, b in tabs do
		b.Visible = r ~= nil
		Look.setTab(b, i == open)
		if i == open then
			marker.Size = UDim2.new(b.Size.X.Scale, 0, 0, 3)
			marker.Position = UDim2.fromScale(b.Position.X.Scale - b.AnchorPoint.X * b.Size.X.Scale, 0.2)
		end
	end
	if message then
		line(1, { a = message })
	elseif r then
		drawReport(r)
	else
		drawPlayers()
	end
end

local function toList()
	report = nil
	visit = nil
	message = nil
	draw()
	Remotes.Lookup:FireServer("list")
end

local function setTab(i: number)
	open = i
	visit = nil
	draw()
end

local function find()
	local text = typed()
	if text == "" then
		return
	end
	-- A name from the list, also the one they show in the game, saves asking Roblox.
	local hit: Listed? = nil
	local hits = 0
	for _, p in players do
		if string.lower(p.name) == text then
			hit, hits = p, 1
			break
		elseif string.lower((string.gsub(p.display, "%s", ""))) == text then
			hit = p
			hits += 1
		end
	end
	if hit and hits == 1 then
		ask("user", hit.id)
	else
		ask("find", text)
	end
end

local function onAnswer(kind: unknown, data: unknown)
	if kind == "allowed" then
		allowed = true
	elseif kind == "list" and typeof(data) == "table" then
		players = data :: any
		if not report and not message then
			draw()
		end
	elseif kind == "player" and typeof(data) == "table" and message then
		report = data :: any
		message = nil
		draw()
	elseif kind == "none" and typeof(data) == "string" and message then
		message = data
		draw()
	end
end

function LookupUi.isAllowed(): boolean
	return allowed
end

function LookupUi.open()
	if allowed then
		Hud.openPanel(hudRef, panel)
	end
end

local function buildSearch()
	box = Instance.new("TextBox")
	box.Name = "Search"
	box.Size = UDim2.fromScale(0.42, 0.072)
	box.Position = UDim2.fromScale(0.4, 0.03)
	box.BackgroundColor3 = Look.STEEL
	box.BorderSizePixel = 0
	box.FontFace = Look.BODY
	box.TextScaled = true
	box.TextColor3 = Theme.text
	box.Text = ""
	box.PlaceholderText = "Username"
	box.ClearTextOnFocus = false
	box.ZIndex = 8
	box.Parent = panel
	Look.corner(box, 0.3)
	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0.14, 0)
	pad.PaddingBottom = UDim.new(0.14, 0)
	pad.PaddingLeft = UDim.new(0.03, 0)
	pad.PaddingRight = UDim.new(0.03, 0)
	pad.Parent = box
	box:GetPropertyChangedSignal("Text"):Connect(function()
		if not report and not message then
			draw()
		end
	end)
	box.FocusLost:Connect(function(enter: boolean)
		if enter then
			find()
		end
	end)
	local go = Look.newButton(panel, "Find", "FIND", UDim2.fromScale(0.13, 0.072), UDim2.fromScale(0.84, 0.03), Skin.colors().outline, true)
	go.Activated:Connect(find)
	Skin.bind(function(colors)
		Look.paint(go, colors.outline, true)
	end)
end

local function buildList()
	list = Instance.new("ScrollingFrame")
	list.Name = "List"
	list.Size = UDim2.fromScale(0.95, LIST_BOTTOM - LIST_TOP)
	list.Position = UDim2.fromScale(0.025, LIST_TOP)
	list.BackgroundTransparency = 1
	list.BorderSizePixel = 0
	list.ScrollBarThickness = 6
	list.ScrollBarImageColor3 = Theme.track
	list.AutomaticCanvasSize = Enum.AutomaticSize.Y
	list.CanvasSize = UDim2.new()
	list.ZIndex = 6
	list.Parent = panel
	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0, 3)
	pad.PaddingLeft = UDim.new(0, 4)
	pad.PaddingRight = UDim.new(0, 12)
	pad.PaddingBottom = UDim.new(0, 6)
	pad.Parent = list
	grid = Instance.new("UIGridLayout")
	grid.CellPadding = UDim2.fromOffset(0, 4)
	grid.SortOrder = Enum.SortOrder.LayoutOrder
	grid.Parent = list
	local function sizeCells()
		grid.CellSize = UDim2.new(1, 0, 0, math.max(24, math.floor(list.AbsoluteSize.Y * 0.075)))
	end
	list:GetPropertyChangedSignal("AbsoluteSize"):Connect(sizeCells)
	sizeCells()
end

function LookupUi.build(hud: Hud.Hud)
	hudRef = hud
	panel = Hud.panel(hud, "LookupPanel")
	panel.Size = UDim2.fromScale(0.7, 0.84)
	Look.text(panel, "Title", "PLAYERS", UDim2.fromScale(0.3, 0.07), UDim2.fromScale(0.03, 0.03)).FontFace = Look.TITLE
	Look.header(panel, 0.24, 0.12)
	buildSearch()
	back = Look.newButton(panel, "Back", "<", UDim2.fromScale(0.08, 0.062), UDim2.fromScale(0.03, 0.128), Look.SUB, false)
	back.Activated:Connect(toList)
	heading = Look.text(panel, "Heading", "", UDim2.fromScale(0.26, 0.045), UDim2.fromScale(0.03, 0.138))
	again = Look.newButton(panel, "Again", "REFRESH", UDim2.fromScale(0.09, 0.05), UDim2.fromScale(0.88, 0.134), Look.SUB, false)
	again.Activated:Connect(function()
		local r = report
		if r then
			local was = open
			ask("user", r.id)
			open = was
		end
	end)
	marker = Look.tabLine(panel)
	for i, name in TABS do
		local b = Instance.new("TextButton")
		b.Name = `Tab{i}`
		b.Text = name
		b.Size = UDim2.fromScale(0.088, 0.058)
		b.Position = UDim2.fromScale(0.41 + (i - 1) * 0.092, 0.13)
		b.AutoButtonColor = false
		b.ZIndex = 8
		b.Parent = panel
		Look.tab(b)
		Motion.centre(b)
		Motion.button(b, { hover = 1.03 })
		b.Activated:Connect(function()
			setTab(i)
		end)
		tabs[i] = b
	end
	buildList()
	Hud.setTabs(panel, function(by: number): GuiObject
		setTab((open - 1 + by) % #TABS + 1)
		return tabs[open]
	end, tabs[1])
	Hud.setBack(panel, function()
		if report or message then
			toList()
		else
			Hud.closePanels(hud)
		end
	end)
	Hud.onPanelOpen(panel, toList)
	Remotes.Lookup.OnClientEvent:Connect(onAnswer)
end

return LookupUi
