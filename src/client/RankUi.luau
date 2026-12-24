--!strict
-- The rank plate: your place on a leaderboard on the left, and on the right how many
-- riders you beat, with a bar of everyone from last place to first and you on it. It drops
-- in at the top of the end screens (InfiniteEndUi, FinishUi) and sits at the bottom of the
-- leaderboard panel. The numbers and the words come from shared/Leaderboard.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local GlassFx = require("./GlassFx")
local Leaderboard = require(ReplicatedStorage.Shared.Leaderboard)
local Look = require("./Look")
local Motion = require("./Motion")
local Sfx = require("./Sfx")
local Skin = require("./Skin")
local Theme = require("./Theme")
local UiMotion = require(ReplicatedStorage.Shared.UiMotion)

export type Plate = {
	frame: Frame,
	edge: UIStroke,
	light: Frame,
	rank: TextLabel,
	place: TextLabel,
	headline: TextLabel,
	compare: TextLabel,
	fill: Frame,
	you: Frame,
	run: number, -- goes up with every show and hide, so an old count or slide stops
}

local RankUi = {}

local BAR = Color3.fromRGB(8, 11, 14)
local COUNT_SECONDS = 0.9
local FROM_ABOVE = UDim2.fromScale(0, -0.25)
local GOLD_PLACES = 3

-- `size` and `position` (its middle) are shares of `parent`. Hidden until RankUi.show.
function RankUi.build(parent: Instance, size: UDim2, position: UDim2, z: number): Plate
	local f = Instance.new("Frame")
	f.Name = "RankPlate"
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	f.Size = size
	f.Position = position
	f.BackgroundColor3 = Look.CARD
	f.BorderSizePixel = 0
	f.Visible = false
	f.ZIndex = z
	local edge, light = Look.card(f, Theme.outline, 0.25)
	Look.drop(f, 24, 6)

	local rank = Look.text(f, "Rank", "", UDim2.fromScale(0.28, 0.45), UDim2.fromScale(0.03, 0.11))
	rank.FontFace = Look.TITLE
	rank.TextXAlignment = Enum.TextXAlignment.Center
	local place = Look.quiet(f, "Place", "", UDim2.fromScale(0.28, 0.23), UDim2.fromScale(0.03, 0.65), Look.SUB)
	place.TextXAlignment = Enum.TextXAlignment.Center

	local split = Instance.new("Frame")
	split.Name = "Split"
	split.Size = UDim2.new(0, 1, 0.7, 0)
	split.Position = UDim2.fromScale(0.335, 0.15)
	split.BackgroundTransparency = 0.6
	split.BorderSizePixel = 0
	split.ZIndex = 8
	split.Parent = f

	local headline = Look.text(f, "Headline", "", UDim2.fromScale(0.6, 0.28), UDim2.fromScale(0.365, 0.11))
	local bar = Instance.new("Frame")
	bar.Name = "Bar"
	bar.Size = UDim2.fromScale(0.6, 0.09)
	bar.Position = UDim2.fromScale(0.365, 0.49)
	bar.BackgroundColor3 = BAR
	bar.BorderSizePixel = 0
	bar.ZIndex = 8
	bar.Parent = f
	Look.corner(bar, 0.5)
	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(0, 1)
	fill.BorderSizePixel = 0
	fill.ZIndex = 9
	fill.Parent = bar
	Look.corner(fill, 0.5)
	local shine = Instance.new("UIGradient") -- brightest where you are
	shine.Color = ColorSequence.new(Color3.new(0.35, 0.35, 0.35), Color3.new(1, 1, 1))
	shine.Parent = fill
	local you = Instance.new("Frame")
	you.Name = "You"
	you.AnchorPoint = Vector2.new(0.5, 0.5)
	you.Position = UDim2.fromScale(0, 0.5)
	you.Size = UDim2.new(0, 3, 2.4, 0)
	you.BackgroundColor3 = Theme.text
	you.BorderSizePixel = 0
	you.ZIndex = 10
	you.Parent = bar
	local compare = Look.quiet(f, "Compare", "", UDim2.fromScale(0.6, 0.22), UDim2.fromScale(0.365, 0.655), Look.SUB)

	Skin.bind(function(colors)
		split.BackgroundColor3 = colors.outline
	end)
	f.Parent = parent
	return {
		frame = f,
		edge = edge,
		light = light,
		rank = rank,
		place = place,
		headline = headline,
		compare = compare,
		fill = fill,
		you = you,
		run = 0,
	}
end

local function drawRank(p: Plate, rank: number)
	p.rank.Text = `#{Leaderboard.number(rank)}`
end

local function drawShare(p: Plate, share: number)
	p.fill.Size = UDim2.fromScale(share, 1)
	p.you.Position = UDim2.fromScale(share, 0.5)
end

-- Put the numbers on it. `animate` counts up to your place and runs the bar out to you.
local function fillIn(p: Plate, s: Leaderboard.Standing, animate: boolean)
	local color = if s.rank <= GOLD_PLACES then Theme.star else Skin.colors().outline
	p.edge.Color = color
	p.light.BackgroundColor3 = color
	p.fill.BackgroundColor3 = color
	p.rank.TextColor3 = if s.rank <= GOLD_PLACES then Theme.star else Theme.text
	local from = s.rankBefore
	local riders = `OF {Leaderboard.number(s.total)} {if s.total == 1 then "RIDER" else "RIDERS"}`
	p.place.Text = if from and from > s.rank then `UP {Leaderboard.number(from - s.rank)}   ·   {riders}` else riders
	p.headline.Text = Leaderboard.headline(s)
	p.compare.Text = Leaderboard.compare(s)

	local share = Leaderboard.share(s)
	if not animate then
		drawRank(p, s.rank)
		drawShare(p, share)
		return
	end
	local start = from or s.rank
	local run = p.run
	drawRank(p, start)
	drawShare(p, 0)
	local t = 0
	local counting: RBXScriptConnection
	counting = RunService.Heartbeat:Connect(function(dt: number)
		if run ~= p.run then
			counting:Disconnect()
			return
		end
		t += dt
		if t < COUNT_SECONDS then
			drawRank(p, UiMotion.countAt(start, s.rank, t, COUNT_SECONDS))
			drawShare(p, share * (1 - (1 - t / COUNT_SECONDS) ^ 3))
			return
		end
		counting:Disconnect()
		drawRank(p, s.rank)
		drawShare(p, share)
		if from and from > s.rank then
			Motion.pop(p.rank, 1.35)
			GlassFx.tap(p.rank)
			Sfx.note(6, 0.5)
		end
	end)
end

-- Drop it in with a run's result.
function RankUi.show(p: Plate, s: Leaderboard.Standing)
	p.run += 1
	p.frame.Visible = true
	Motion.slideIn(p.frame, FROM_ABOVE)
	Motion.sheen(p.frame)
	fillIn(p, s, not Motion.reduced())
end

-- Just show it, without moving anything.
function RankUi.set(p: Plate, s: Leaderboard.Standing)
	p.run += 1
	p.frame.Visible = true
	fillIn(p, s, false)
end

function RankUi.hide(p: Plate)
	p.run += 1
	if not p.frame.Visible then
		return
	end
	local run = p.run
	if Motion.reduced() then
		p.frame.Visible = false
		return
	end
	Motion.slideOut(p.frame, FROM_ABOVE)
	task.delay(0.2, function()
		if run == p.run then
			p.frame.Visible = false
		end
	end)
end

return RankUi
