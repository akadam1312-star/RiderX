--!strict
-- The LEADERBOARD panel: a tab for infinite mode and one for each of today's daily levels,
-- the top riders, and your own place at the bottom. The server keeps the boards
-- (server/Leaderboards); this asks for the one on show, and again now and then while the
-- panel is open.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DailyLevels = require(ReplicatedStorage.Shared.DailyLevels)
local Hud = require("./Hud")
local Leaderboard = require(ReplicatedStorage.Shared.Leaderboard)
local Look = require("./Look")
local Motion = require("./Motion")
local RankUi = require("./RankUi")
local Remotes = require("./Remotes")
local Skin = require("./Skin")
local Theme = require("./Theme")
local UiMotion = require(ReplicatedStorage.Shared.UiMotion)

type Row = {
	slot: Frame,
	frame: Frame,
	edge: UIStroke,
	light: Frame,
	rank: TextLabel,
	face: ImageLabel,
	name: TextLabel,
	time: TextLabel,
	points: TextLabel,
	id: number,
}

local LeaderboardUi = {}

local ROW_HEIGHT = 38
local FRESH_SECONDS = 20 -- ask again after this long
local ASK_SECONDS = 1.5 -- and this long after no answer, or a board still loading
local MEDALS = { Theme.star, Color3.fromRGB(200, 214, 224), Color3.fromRGB(214, 140, 84) }
local TABS = { { x = 0.03, w = 0.28 }, { x = 0.335, w = 0.3 }, { x = 0.66, w = 0.3 } }

local tabs: { TextButton } = {}
local ids: { string } = {} -- the board behind each tab
local open = 1
local marker: Frame? = nil
local list: ScrollingFrame? = nil
local note: TextLabel? = nil -- when there's nothing to list
local invite: TextLabel? = nil -- when you're not on the board
local plate: RankUi.Plate? = nil
local rows: { Row } = {}
local views: { [string]: Leaderboard.View } = {}
local gotAt: { [string]: number } = {}
local askedAt = -math.huge
local clockRun = 0 -- bumped every time the panel opens or closes, so an old clock stops

local function buildRow(parent: ScrollingFrame, i: number): Row
	local slot = Motion.slot(parent, `Row{i}`, i)
	slot.ZIndex = 6
	local f = Instance.new("Frame")
	f.Name = "Card"
	f.BackgroundColor3 = Look.CARD
	f.ZIndex = 6
	Motion.fill(f, slot)
	local edge, light = Look.card(f, Theme.outline, 0.3)
	local rank = Look.text(f, "Rank", "", UDim2.fromScale(0.09, 0.5), UDim2.fromScale(0.02, 0.25))
	rank.TextXAlignment = Enum.TextXAlignment.Center
	local face = Instance.new("ImageLabel")
	face.Name = "Face"
	face.AnchorPoint = Vector2.new(0, 0.5)
	face.Position = UDim2.fromScale(0.125, 0.5)
	face.Size = UDim2.fromScale(0.78, 0.78)
	face.SizeConstraint = Enum.SizeConstraint.RelativeYY
	face.BackgroundColor3 = Look.STEEL
	face.BorderSizePixel = 0
	face.ZIndex = 8
	face.Parent = f
	Look.corner(face, 0.3)
	local name = Look.quiet(f, "Name", "", UDim2.fromScale(0.44, 0.5), UDim2.fromScale(0.205, 0.25), Theme.text)
	name.TextTruncate = Enum.TextTruncate.AtEnd
	local time = Look.quiet(f, "Time", "", UDim2.fromScale(0.13, 0.42), UDim2.fromScale(0.66, 0.29), Look.SUB)
	time.TextXAlignment = Enum.TextXAlignment.Right
	local points = Look.text(f, "Points", "", UDim2.fromScale(0.15, 0.54), UDim2.fromScale(0.82, 0.23))
	points.TextXAlignment = Enum.TextXAlignment.Right
	return {
		slot = slot,
		frame = f,
		edge = edge,
		light = light,
		rank = rank,
		face = face,
		name = name,
		time = time,
		points = points,
		id = 0,
	}
end

local function drawRow(row: Row, board: string, r: Leaderboard.Row)
	local me = Players.LocalPlayer
	local mine = me ~= nil and me.UserId == r.id
	local medal = MEDALS[r.rank]
	local color = medal or Skin.colors().outline
	row.rank.Text = tostring(r.rank)
	row.rank.TextColor3 = medal or (if mine then Theme.text else Look.SUB)
	row.name.Text = r.name
	local points, seconds = Leaderboard.read(board, r.value)
	row.points.Text = Leaderboard.number(points)
	row.points.TextColor3 = medal or Theme.text
	row.time.Text = if seconds then string.format("%.1fs", seconds) else ""
	row.frame.BackgroundColor3 = if mine then Look.CARD:Lerp(Skin.colors().outline, 0.22) else Look.CARD
	row.edge.Color = color
	row.edge.Transparency = if mine or medal then 0.1 else 0.55
	row.light.BackgroundColor3 = color
	row.light.BackgroundTransparency = if medal then 0.5 elseif mine then 0.6 else 0.92
	if row.id ~= r.id then
		row.id = r.id
		row.face.Image = `rbxthumb://type=AvatarHeadShot&id={r.id}&w=48&h=48`
	end
end

-- `arrive`: the rows slide in one after another.
local function draw(arrive: boolean)
	local id = ids[open]
	local view = views[id]
	local ready = view ~= nil and view.ready
	local shown = if ready then view.rows else {}
	local parent = list
	if parent then
		for i, r in shown do
			local row = rows[i]
			if not row then
				row = buildRow(parent, i)
				rows[i] = row
			end
			drawRow(row, id, r)
			row.slot.Visible = true
			if arrive and i <= 12 then
				Motion.slideIn(row.frame, UDim2.fromScale(0.08, 0), UiMotion.stagger(i, 0.03, 0.3))
			end
		end
		for i = #shown + 1, #rows do
			rows[i].slot.Visible = false
		end
	end
	local n = note
	if n then
		n.Visible = #shown == 0
		n.Text = if ready then "Nobody yet. First place is free." else "Loading the board..."
	end
	local you = if ready then view.you else nil
	if plate then
		if you then
			RankUi.set(plate, you)
		else
			plate.frame.Visible = false
		end
	end
	local inv = invite
	if inv then
		inv.Visible = ready and you == nil
		inv.Text = if id == Leaderboard.INFINITE
			then "Ride infinite mode to get on the board"
			else "Finish this level today to get on its board"
	end
end

-- The tabs follow the day: the daily levels change at midnight UTC.
local function refreshTabs()
	local today = DailyLevels.on(DailyLevels.dayOf(workspace:GetServerTimeNow()))
	ids = { Leaderboard.INFINITE, today[1].id, today[2].id }
	tabs[1].Text = "INFINITE"
	tabs[2].Text = string.upper(today[1].name)
	tabs[3].Text = string.upper(today[2].name)
	for id in views do
		if not table.find(ids, id) then
			views[id] = nil
			gotAt[id] = nil
		end
	end
end

local function ask()
	askedAt = os.clock()
	Remotes.Leaderboard:FireServer(ids[open])
end

local function setTab(i: number)
	open = i
	for n, b in tabs do
		Look.setTab(b, n == i)
	end
	if marker then
		Motion.tween(marker, Motion.SLIDE, {
			Position = UDim2.new(TABS[i].x, 0, 0.205, -1),
			Size = UDim2.new(TABS[i].w, 0, 0, 3),
		})
	end
	if list then
		list.CanvasPosition = Vector2.zero
	end
	draw(true)
	ask()
end

-- Twice a second while the panel is open.
local function tick(run: number)
	if run ~= clockRun then
		return
	end
	local before = ids[open]
	refreshTabs()
	if ids[open] ~= before then
		draw(true)
	end
	local view = views[ids[open]]
	local now = os.clock()
	local due = view == nil or not view.ready or now - gotAt[ids[open]] > FRESH_SECONDS
	if due and now - askedAt > ASK_SECONDS then
		ask()
	end
	task.delay(0.5, tick, run)
end

local function onView(data: unknown)
	if typeof(data) ~= "table" then
		return
	end
	local view = data :: Leaderboard.View
	if typeof(view.board) ~= "string" or typeof(view.rows) ~= "table" then
		return
	end
	local old = views[view.board]
	views[view.board] = view
	gotAt[view.board] = os.clock()
	if view.board == ids[open] then
		draw(old == nil or not old.ready)
	end
end

function LeaderboardUi.build(hud: Hud.Hud)
	local button = Hud.topButton(hud, "LeaderboardButton", "RANKS", 9)
	local panel = Hud.panel(hud, "LeaderboardPanel")
	panel.Size = UDim2.fromScale(0.56, 0.8)
	local title = Look.text(panel, "Title", "LEADERBOARD", UDim2.fromScale(0.5, 0.07), UDim2.fromScale(0.03, 0.03))
	title.FontFace = Look.TITLE
	Look.header(panel, 0.52, 0.12)

	for i, t in TABS do
		local b = Instance.new("TextButton")
		b.Name = `Tab{i}`
		b.Size = UDim2.fromScale(t.w, 0.062)
		b.Position = UDim2.fromScale(t.x, 0.125)
		b.AutoButtonColor = false
		b.ZIndex = 8
		b.Parent = panel
		Look.tab(b)
		Motion.centre(b)
		Motion.button(b, { hover = 1.03 })
		b.Activated:Connect(function()
			if open ~= i then
				setTab(i)
			end
		end)
		tabs[i] = b
	end
	marker = Look.tabLine(panel)

	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = "List"
	scroll.Size = UDim2.fromScale(0.95, 0.565)
	scroll.Position = UDim2.fromScale(0.025, 0.225)
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.ScrollBarThickness = 6
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.CanvasSize = UDim2.new()
	scroll.ZIndex = 6
	scroll.Parent = panel
	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0, 2)
	pad.PaddingLeft = UDim.new(0, 4)
	pad.PaddingRight = UDim.new(0, 12)
	pad.PaddingBottom = UDim.new(0, 4)
	pad.Parent = scroll
	local grid = Instance.new("UIGridLayout")
	grid.CellSize = UDim2.new(1, 0, 0, ROW_HEIGHT)
	grid.CellPadding = UDim2.fromOffset(0, 5)
	grid.SortOrder = Enum.SortOrder.LayoutOrder
	grid.Parent = scroll
	list = scroll

	local function line(name: string, y: number): TextLabel
		local l = Look.quiet(panel, name, "", UDim2.fromScale(0.8, 0.045), UDim2.fromScale(0.1, y), Look.SUB)
		l.TextXAlignment = Enum.TextXAlignment.Center
		l.Visible = false
		return l
	end
	note = line("Note", 0.45)
	invite = line("Invite", 0.865)
	plate = RankUi.build(panel, UDim2.fromScale(0.94, 0.15), UDim2.fromScale(0.5, 0.893), 6)

	refreshTabs()
	for n, b in tabs do
		Look.setTab(b, n == open)
	end
	button.Activated:Connect(function()
		Hud.togglePanel(hud, panel)
	end)
	panel:GetAttributeChangedSignal("Open"):Connect(function()
		clockRun += 1
		if not Hud.isPanelOpen(panel) then
			return
		end
		refreshTabs()
		setTab(open)
		task.delay(0.5, tick, clockRun)
	end)
	Remotes.Leaderboard.OnClientEvent:Connect(onView)
end

-- The tab that opens next: the board of what you're riding, if it has one.
function LeaderboardUi.focus(levelId: string)
	refreshTabs()
	open = table.find(ids, levelId) or 1
end

return LeaderboardUi
