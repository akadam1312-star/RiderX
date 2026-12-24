--!strict
-- Achievements panel and unlock popups. The server decides what's unlocked and sends
-- the stats; this only draws them. Popups queue up so a burst of unlocks (say a quad
-- flip that also finishes "land 100 flips") shows one after another.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Achievements = require(ReplicatedStorage.Shared.Achievements)
local Hud = require("./Hud")
local Look = require("./Look")
local Motion = require("./Motion")
local Skin = require("./Skin")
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
	light: Frame,
	fill: Frame,
	count: TextLabel,
	name: TextLabel,
}

local AchievementsUi = {}

local GOLD = Color3.fromRGB(255, 190, 40)
local DONE_COLOR = Color3.fromRGB(58, 43, 14)
local LIGHT = 0.7 -- transparency of a finished row's light

local rows: { Row } = {}
local header: TextLabel? = nil
local popupGui: ScreenGui? = nil

-- What a popup says. `reward` is a last line for what came with it.
export type Banner = {
	kind: string,
	name: string,
	desc: string,
	reward: { text: string, color: Color3 }?,
	color: Color3, -- its edge and glow
	back: Color3,
}
local queue: { Banner } = {}
local showing = false

local function rewardText(a: Achievements.Achievement): string?
	local ride = a.reward and Vehicles.get(a.reward)
	return if ride then `SECRET RIDE: {string.upper(ride.name)}` else nil
end

local function shardText(a: Achievements.Achievement): string?
	return if a.shards then `+{a.shards} SHARDS` else nil
end

function AchievementsUi.build(hud: Hud.Hud)
	popupGui = hud.gui
	local panel = Hud.panel(hud, "AchievementsPanel")
	panel.Size = UDim2.fromScale(0.68, 0.74)

	local title = Look.text(panel, "Header", "ACHIEVEMENTS", UDim2.fromScale(0.6, 0.075), UDim2.fromScale(0.03, 0.03))
	title.FontFace = Look.TITLE
	header = title
	Look.header(panel, 0.57, 0.13)
	Hud.panelLink(hud, panel, "CHALLENGES", "ChallengesPanel", UDim2.fromScale(0.23, 0.09), UDim2.fromScale(0.74, 0.022))

	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = "List"
	scroll.Size = UDim2.fromScale(0.96, 0.835)
	scroll.Position = UDim2.fromScale(0.02, 0.135)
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
			f.BackgroundColor3 = Look.CARD
			f.ZIndex = 6
			local slot = Motion.slot(scroll, a.id, order)
			slot.ZIndex = 6
			Motion.fill(f, slot)
			local stroke, light = Look.card(f, GOLD, 0.2)
			f.MouseEnter:Connect(function()
				Motion.sheen(f)
				Motion.tween(Motion.scaleOf(f), Motion.QUICK, { Scale = 1.02 })
			end)
			f.MouseLeave:Connect(function()
				Motion.tween(Motion.scaleOf(f), Motion.QUICK, { Scale = 1 })
			end)
			local name = Look.text(f, "Name", string.upper(a.name), UDim2.fromScale(0.48, 0.28), UDim2.fromScale(0.04, 0.08))
			Look.quiet(f, "Category", string.upper(a.category), UDim2.fromScale(0.3, 0.18), UDim2.fromScale(0.66, 0.12), Look.SUB).TextXAlignment =
				Enum.TextXAlignment.Right
			local reward = rewardText(a)
			Look.quiet(
				f,
				"Desc",
				if reward then `{a.desc}  ·  {reward}` else a.desc,
				UDim2.fromScale(0.92, 0.22),
				UDim2.fromScale(0.04, 0.4),
				if reward then GOLD else Look.SUB
			)
			local shards = shardText(a)
			if shards then
				Look.quiet(f, "Shards", shards, UDim2.fromScale(0.23, 0.2), UDim2.fromScale(0.52, 0.12), Theme.shard).TextXAlignment =
					Enum.TextXAlignment.Right
			end
			local bar = Instance.new("Frame")
			bar.Name = "Bar"
			bar.Size = UDim2.fromScale(0.72, 0.1)
			bar.Position = UDim2.fromScale(0.04, 0.76)
			bar.BackgroundColor3 = Color3.fromRGB(8, 11, 14)
			Look.corner(bar, 0.5)
			bar.BorderSizePixel = 0
			bar.ZIndex = 7
			bar.Parent = f
			local fill = Instance.new("Frame")
			fill.Name = "Fill"
			fill.Size = UDim2.fromScale(0, 1)
			fill.BackgroundColor3 = Theme.track
			fill.BorderSizePixel = 0
			fill.ZIndex = 8
			Look.corner(fill, 0.5)
			local shine = Instance.new("UIGradient") -- brightest at the end it grows from
			shine.Color = ColorSequence.new(Color3.new(0.45, 0.45, 0.45), Color3.new(1, 1, 1))
			shine.Parent = fill
			fill.Parent = bar
			local count = Look.text(f, "Count", "", UDim2.fromScale(0.18, 0.2), UDim2.fromScale(0.78, 0.71))
			count.TextXAlignment = Enum.TextXAlignment.Right
			table.insert(rows, {
				ach = a,
				slot = slot,
				frame = f,
				target = 0,
				stroke = stroke,
				light = light,
				fill = fill,
				count = count,
				name = name,
			})
		end
	end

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
		r.fill.BackgroundColor3 = if unlocked then GOLD else Skin.colors().outline
		r.count.Text = if unlocked then "DONE" else `{have}/{goal}`
		r.count.TextColor3 = if unlocked then GOLD else Theme.text
		r.frame.BackgroundColor3 = if unlocked then DONE_COLOR else Look.CARD
		r.stroke.Color = if unlocked then GOLD else Look.SUB
		r.light.BackgroundTransparency = if unlocked then LIGHT else 1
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
	local b = table.remove(queue, 1)
	if not gui or not b then
		showing = false
		return
	end
	showing = true
	local reward, color = b.reward, b.color
	local f = Instance.new("Frame")
	f.Name = "UnlockPopup"
	f.AnchorPoint = Vector2.new(0.5, 1)
	f.Size = UDim2.fromScale(0.34, if reward then 0.13 else 0.1)
	f.Position = UDim2.fromScale(0.5, 0)
	f.BackgroundColor3 = b.back
	f.ZIndex = 20
	f.Parent = gui
	local ratio = Instance.new("UISizeConstraint")
	ratio.MaxSize = Vector2.new(520, 140)
	ratio.Parent = f
	local stroke = Instance.new("UIStroke")
	stroke.Color = color
	stroke.Thickness = 1.5
	stroke.Parent = f
	Look.corner(f, 0.25)
	Look.weave(f, 20, 0.96)
	Look.drop(f, 24, 6)
	Look.halo(f, color, 22).Transparency = 0.6
	local fall = Instance.new("UIGradient")
	fall.Rotation = 90
	fall.Color = ColorSequence.new(Color3.new(0.4, 0.4, 0.4), Color3.new(1, 1, 1))
	fall.Parent = f
	local edge = Motion.runningEdge(stroke, color:Lerp(Color3.new(0, 0, 0), 0.35), color:Lerp(Color3.new(1, 1, 1), 0.75), 1.6)
	edge:Play()
	local function line(name: string, value: string, y: number, h: number, textColor: Color3, font: Font)
		local l = Instance.new("TextLabel")
		l.Name = name
		l.BackgroundTransparency = 1
		l.AnchorPoint = Vector2.new(0.5, 0)
		l.Size = UDim2.fromScale(0.92, h)
		l.Position = UDim2.fromScale(0.5, y)
		l.FontFace = font
		l.TextScaled = true
		l.TextColor3 = textColor
		l.Text = value
		l.ZIndex = 21
		l.Parent = f
	end
	local step = if reward then 0.77 else 1
	line("Kind", b.kind, 0.08 * step, 0.22 * step, color, Look.BODY)
	line("Name", string.upper(b.name), 0.29 * step, 0.4 * step, Theme.text, Look.TITLE)
	line("Desc", b.desc, 0.7 * step, 0.22 * step, Look.SUB, Look.BODY)
	if reward then
		line("Reward", reward.text, 0.78, 0.18, reward.color, Look.NAME)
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

-- Show a popup, after any already waiting.
function AchievementsUi.banner(b: Banner)
	table.insert(queue, b)
	if not showing then
		showNext()
	end
end

function AchievementsUi.popup(id: string)
	local a = Achievements.get(id)
	if not a then
		return
	end
	local ride, shards = rewardText(a), shardText(a)
	local reward: string? = if ride and shards then `{ride}  ·  {shards}` elseif ride then ride else shards
	AchievementsUi.banner({
		kind = "ACHIEVEMENT UNLOCKED",
		name = a.name,
		desc = a.desc,
		reward = if reward then { text = reward, color = if ride then GOLD else Theme.shard } else nil,
		color = GOLD,
		back = DONE_COLOR,
	})
end

return AchievementsUi
