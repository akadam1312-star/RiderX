--!strict
-- Achievements panel and unlock popups. The server decides what's unlocked and sends
-- the stats; this only draws them. Popups queue up so a burst of unlocks (say a quad
-- flip that also finishes "land 100 flips") shows one after another.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Achievements = require(ReplicatedStorage.Shared.Achievements)
local Hud = require("./Hud")
local Motion = require("./Motion")
local Theme = require("./Theme")
local UiMotion = require(ReplicatedStorage.Shared.UiMotion)
local Vehicles = require(ReplicatedStorage.Shared.Vehicles)

export type View = {
	achieved: { string },
	stats: Achievements.Stats,
	levelCount: number,
}

type Row = {
	ach: Achievements.Achievement,
	slot: Frame, -- what the grid places; the row slides about inside it
	frame: Frame,
	target: number, -- how full the bar should be
	stroke: UIStroke,
	fill: Frame,
	count: TextLabel,
	name: TextLabel,
}

local AchievementsUi = {}

local FONT = Enum.Font.GothamBlack
local GOLD = Color3.fromRGB(255, 190, 40)
local ROW_COLOR = Color3.fromRGB(0, 18, 22)
local DONE_COLOR = Color3.fromRGB(30, 22, 4)
local DIM = Color3.fromRGB(150, 160, 165)

local rows: { Row } = {}
local header: TextLabel? = nil
local popupGui: ScreenGui? = nil
local queue: { Achievements.Achievement } = {}
local showing = false

local function text(parent: Instance, name: string, value: string, size: UDim2, pos: UDim2, color: Color3?): TextLabel
	local l = Instance.new("TextLabel")
	l.Name = name
	l.BackgroundTransparency = 1
	l.Size = size
	l.Position = pos
	l.Font = FONT
	l.TextScaled = true
	l.TextColor3 = color or Theme.text
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.Text = value
	l.ZIndex = 7
	l.Parent = parent
	return l
end

local function rewardText(a: Achievements.Achievement): string?
	local ride = a.reward and Vehicles.get(a.reward)
	return if ride then `SECRET RIDE: {string.upper(ride.name)}` else nil
end

local function shardText(a: Achievements.Achievement): string?
	return if a.shards then `+{a.shards} SHARDS` else nil
end

function AchievementsUi.build(hud: Hud.Hud)
	popupGui = hud.gui
	local button = Hud.topButton(hud, "AchievementsButton", "ACHIEVEMENTS", 5)
	local panel = Hud.panel(hud, "AchievementsPanel")

	header = text(panel, "Header", "ACHIEVEMENTS", UDim2.fromScale(0.9, 0.06), UDim2.fromScale(0.03, 0.02))

	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = "List"
	scroll.Size = UDim2.fromScale(0.96, 0.87)
	scroll.Position = UDim2.fromScale(0.02, 0.1)
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.ScrollBarThickness = 6
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.CanvasSize = UDim2.new()
	scroll.ZIndex = 6
	scroll.Parent = panel
	local scrollPad = Instance.new("UIPadding")
	-- Room for a row to swell without being cut off.
	scrollPad.PaddingTop = UDim.new(0, 4)
	scrollPad.PaddingLeft = UDim.new(0, 6)
	scrollPad.PaddingRight = UDim.new(0, 10)
	scrollPad.PaddingBottom = UDim.new(0, 6)
	scrollPad.Parent = scroll
	local grid = Instance.new("UIGridLayout")
	grid.CellSize = UDim2.new(0.485, 0, 0, 64)
	grid.CellPadding = UDim2.new(0.02, 0, 0, 8)
	grid.SortOrder = Enum.SortOrder.LayoutOrder
	grid.Parent = scroll

	local order = 0
	for _, category in Achievements.CATEGORY_ORDER do
		for _, a in Achievements.LIST do
			if a.category ~= category then
				continue
			end
			order += 1
			local f = Instance.new("Frame")
			f.Name = "Row"
			f.BackgroundColor3 = ROW_COLOR
			f.ZIndex = 6
			local slot = Motion.slot(scroll, a.id, order)
			slot.ZIndex = 6
			Motion.fill(f, slot)
			local corner = Instance.new("UICorner")
			corner.CornerRadius = UDim.new(0.12, 0)
			corner.Parent = f
			f.MouseEnter:Connect(function()
				Motion.sheen(f)
				Motion.tween(Motion.scaleOf(f), Motion.QUICK, { Scale = 1.02 })
			end)
			f.MouseLeave:Connect(function()
				Motion.tween(Motion.scaleOf(f), Motion.QUICK, { Scale = 1 })
			end)
			local stroke = Instance.new("UIStroke")
			stroke.Color = Theme.trackHalo
			stroke.Thickness = 1
			stroke.Parent = f
			local name = text(f, "Name", string.upper(a.name), UDim2.fromScale(0.48, 0.28), UDim2.fromScale(0.04, 0.08))
			text(f, "Category", string.upper(a.category), UDim2.fromScale(0.3, 0.18), UDim2.fromScale(0.66, 0.12), DIM).TextXAlignment =
				Enum.TextXAlignment.Right
			local reward = rewardText(a)
			local desc = text(
				f,
				"Desc",
				if reward then `{a.desc}  ·  {reward}` else a.desc,
				UDim2.fromScale(0.92, 0.22),
				UDim2.fromScale(0.04, 0.4),
				if reward then GOLD else DIM
			)
			desc.Font = Enum.Font.GothamBold
			local shards = shardText(a)
			if shards then
				text(f, "Shards", shards, UDim2.fromScale(0.23, 0.2), UDim2.fromScale(0.52, 0.12), Theme.shard).TextXAlignment =
					Enum.TextXAlignment.Right
			end
			local bar = Instance.new("Frame")
			bar.Name = "Bar"
			bar.Size = UDim2.fromScale(0.72, 0.1)
			bar.Position = UDim2.fromScale(0.04, 0.76)
			bar.BackgroundColor3 = Color3.fromRGB(0, 40, 46)
			bar.BorderSizePixel = 0
			bar.ZIndex = 7
			bar.Parent = f
			local fill = Instance.new("Frame")
			fill.Name = "Fill"
			fill.Size = UDim2.fromScale(0, 1)
			fill.BackgroundColor3 = Theme.track
			fill.BorderSizePixel = 0
			fill.ZIndex = 8
			fill.Parent = bar
			local count = text(f, "Count", "", UDim2.fromScale(0.18, 0.2), UDim2.fromScale(0.78, 0.71))
			count.TextXAlignment = Enum.TextXAlignment.Right
			table.insert(rows, {
				ach = a,
				slot = slot,
				frame = f,
				target = 0,
				stroke = stroke,
				fill = fill,
				count = count,
				name = name,
			})
		end
	end

	button.Activated:Connect(function()
		Hud.togglePanel(hud, panel)
	end)
	-- Rows sweep in and every bar fills up from empty.
	Hud.onPanelOpen(panel, function()
		scroll.CanvasPosition = Vector2.zero
		local sorted = table.clone(rows)
		table.sort(sorted, function(x: Row, y: Row)
			return x.slot.LayoutOrder < y.slot.LayoutOrder
		end)
		for i, r in sorted do
			local delay = UiMotion.stagger(i, 0.03, 0.4)
			Motion.slideIn(r.frame, UDim2.fromScale(0, 0.8), delay)
			r.fill.Size = UDim2.fromScale(0, 1)
			local info = TweenInfo.new(0.7, Enum.EasingStyle.Quint, Enum.EasingDirection.Out, 0, false, delay + 0.15)
			Motion.tween(r.fill, info, { Size = UDim2.fromScale(r.target, 1) })
		end
	end)
end

function AchievementsUi.refresh(view: View)
	local done = 0
	for _, r in rows do
		local a = r.ach
		local unlocked = table.find(view.achieved, a.id) ~= nil
		local goal = Achievements.goalOf(a, view.levelCount)
		local have = math.min(view.stats[a.stat] or 0, goal)
		if unlocked then
			done += 1
			have = goal
		end
		r.target = if unlocked then 1 else Achievements.progress(a, view.stats, view.levelCount)
		Motion.tween(r.fill, Motion.SLIDE, { Size = UDim2.fromScale(r.target, 1) })
		r.fill.BackgroundColor3 = if unlocked then GOLD else Theme.track
		r.count.Text = if unlocked then "DONE" else `{have}/{goal}`
		r.count.TextColor3 = if unlocked then GOLD else Theme.text
		r.frame.BackgroundColor3 = if unlocked then DONE_COLOR else ROW_COLOR
		r.stroke.Color = if unlocked then GOLD else Theme.trackHalo
		r.stroke.Thickness = if unlocked then 2 else 1
		-- Unlocked ones first within their category.
		r.slot.LayoutOrder = (r.slot.LayoutOrder % 1000) + (if unlocked then 0 else 1000)
	end
	local h = header
	if h then
		h.Text = `ACHIEVEMENTS   {done}/{#Achievements.LIST}`
	end
end

-- Popups ------------------------------------------------------------------------

local function showNext()
	local gui = popupGui
	local a = table.remove(queue, 1)
	if not gui or not a then
		showing = false
		return
	end
	showing = true
	local ride, shards = rewardText(a), shardText(a)
	local reward: string? = if ride and shards then `{ride}  ·  {shards}` elseif ride then ride else shards
	local f = Instance.new("Frame")
	f.Name = "AchievementPopup"
	f.AnchorPoint = Vector2.new(0.5, 1)
	f.Size = UDim2.fromScale(0.34, if reward then 0.13 else 0.1)
	f.Position = UDim2.fromScale(0.5, 0)
	f.BackgroundColor3 = Color3.fromRGB(14, 10, 2)
	f.BackgroundTransparency = 0.08
	f.ZIndex = 20
	f.Parent = gui
	local ratio = Instance.new("UISizeConstraint")
	ratio.MaxSize = Vector2.new(520, 140)
	ratio.Parent = f
	local stroke = Instance.new("UIStroke")
	stroke.Color = GOLD
	stroke.Thickness = 2
	stroke.Parent = f
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.12, 0)
	corner.Parent = f
	local edge = Motion.runningEdge(stroke, GOLD:Lerp(Color3.new(0, 0, 0), 0.35), Color3.fromRGB(255, 245, 210), 1.6)
	edge:Play()
	local function line(name: string, value: string, y: number, h: number, color: Color3)
		local l = Instance.new("TextLabel")
		l.Name = name
		l.BackgroundTransparency = 1
		l.AnchorPoint = Vector2.new(0.5, 0)
		l.Size = UDim2.fromScale(0.92, h)
		l.Position = UDim2.fromScale(0.5, y)
		l.Font = FONT
		l.TextScaled = true
		l.TextColor3 = color
		l.Text = value
		l.ZIndex = 21
		l.Parent = f
	end
	local step = if reward then 0.77 else 1
	line("Kind", "ACHIEVEMENT UNLOCKED", 0.08 * step, 0.2 * step, GOLD)
	line("Name", string.upper(a.name), 0.32 * step, 0.34 * step, Theme.text)
	line("Desc", a.desc, 0.7 * step, 0.2 * step, DIM)
	if reward then
		line("Reward", reward, 0.8, 0.15, if ride then GOLD else Theme.shard)
	end
	local inInfo = TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
	local outInfo = TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	TweenService:Create(f, inInfo, { Position = UDim2.fromScale(0.5, 0.16) }):Play()
	task.delay(0.35, function()
		Motion.sheen(f)
	end)
	task.delay(if reward then 4 else 2.8, function()
		local out = TweenService:Create(f, outInfo, { Position = UDim2.fromScale(0.5, 0) })
		out:Play()
		out.Completed:Wait()
		edge:Cancel()
		f:Destroy()
		showNext()
	end)
end

function AchievementsUi.popup(id: string)
	local a = Achievements.get(id)
	if not a then
		return
	end
	table.insert(queue, a)
	if not showing then
		showNext()
	end
end

return AchievementsUi
