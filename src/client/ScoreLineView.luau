--!strict
-- Draws the scores to beat as faint upright lines behind the infinite track (what they are
-- and where they go: shared/ScoreLines). They are plain white, stand still and sit behind
-- everything, so they can't be taken for something to dodge.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Infinite = require(ReplicatedStorage.Shared.Infinite)
local Look = require("./Look")
local ScoreLines = require(ReplicatedStorage.Shared.ScoreLines)
local Theme = require("./Theme")
local Track = require(ReplicatedStorage.Shared.Track)

type Line = {
	goal: ScoreLines.Goal,
	bar: Part,
	top: Part, -- the label hangs on this
	label: TextLabel,
	x: number?, -- where it's drawn; nil while its place isn't built yet
	y: number, -- the road under it
	beatenAt: number?, -- the x where you beat it: it stays behind there
	flash: number, -- 1 when just beaten, dying away
}

local Z = -2.4 -- behind the road and everything on it
local WIDTH = 0.28
local HEIGHT = 20 -- studs above the road, more when you're high up
local ABOVE_VIEW = 12 -- then it reaches this far above the middle of the view
local ROW = 3.7 -- studs from one label to the next where lines are close together
local CLOSE = 28 -- closer than this, labels would run into each other
local VIEW = 260 -- studs from the view's middle; further out nothing is drawn
local GLIDE = 7 -- how fast a line moves when a flip brings it closer (per second)
local GROUND_STEP, GROUND_REACH = 6, 60 -- looking for road to stand on, over a gap
local BAR_CLEAR, LABEL_CLEAR = 0.68, 0.3 -- see-through
local BEATEN = 0.1 -- fainter still once it's behind you

local ScoreLineView = {}

local folder: Folder? = nil
local lines: { Line } = {}

local function part(name: string, parent: Instance): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = Enum.Material.Neon
	p.Color = Theme.text
	p.Transparency = 1
	p.Size = Vector3.new(WIDTH, WIDTH, WIDTH)
	p.Parent = parent
	return p
end

local function newLine(goal: ScoreLines.Goal, parent: Instance): Line
	local top = part("ScoreLabel", parent)
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromScale(40, 3.4) -- in studs, so it stays with the line at any zoom
	gui.StudsOffset = Vector3.new(20.8, 0, 0) -- to the right of the line
	gui.LightInfluence = 0
	gui.Enabled = false
	gui.Parent = top
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.FontFace = Look.NAME
	label.TextColor3 = Theme.text
	label.TextTransparency = LABEL_CLEAR
	label.TextScaled = true
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.Parent = gui
	return { goal = goal, bar = part("ScoreLine", parent), top = top, label = label, x = nil, y = 0, beatenAt = nil, flash = 0 }
end

local function remove(line: Line)
	line.bar:Destroy()
	line.top:Destroy()
end

function ScoreLineView.clear()
	for _, line in lines do
		remove(line)
	end
	table.clear(lines)
end

-- The scores to show. A line that was already there keeps its place.
function ScoreLineView.set(goals: { ScoreLines.Goal })
	local parent = folder
	if not parent then
		parent = Instance.new("Folder");
		(parent :: Folder).Name = "ScoreLines";
		(parent :: Folder).Parent = workspace
		folder = parent
	end
	local old = lines
	lines = {}
	for _, goal in goals do
		local kept: Line? = nil
		for i, line in old do
			if line.goal.kind == goal.kind and line.goal.score == goal.score then
				kept = table.remove(old, i)
				break
			end
		end
		local line = kept or newLine(goal, parent :: Folder)
		line.goal = goal
		line.label.Text = `{goal.label}  {goal.score}`
		table.insert(lines, line)
	end
	for _, line in old do
		remove(line)
	end
	-- Where labels are stacked, the highest score is on top.
	table.sort(lines, function(a: Line, b: Line)
		return a.goal.score < b.goal.score
	end)
end

local function groundNear(level: Track.CompiledLevel, x: number): number?
	for d = 0, GROUND_REACH, GROUND_STEP do
		local y = Track.heightAt(level, x - d) or Track.heightAt(level, x + d)
		if y then
			return y
		end
	end
	return nil
end

-- `score` is the run's so far, `flipPoints` the part of it from flips, `maxX` how far it got.
function ScoreLineView.update(
	level: Track.CompiledLevel,
	layout: { Infinite.Placed },
	score: number,
	flipPoints: number,
	maxX: number,
	viewX: number,
	viewY: number,
	dt: number
)
	local rowX, row = -math.huge, 0
	for _, line in lines do
		local wasBeaten = line.beatenAt ~= nil
		local target: number?
		if score > line.goal.score then
			local at = line.beatenAt or maxX
			line.beatenAt = at
			target = at
			if not wasBeaten then
				line.flash = 1
			end
		else
			line.beatenAt = nil -- also when the server took a flip back
			target = ScoreLines.place(layout, flipPoints, line.goal.score)
		end
		line.flash *= math.exp(-2.5 * dt)

		local x = line.x
		if not target then
			x = nil
		elseif not x or math.abs(x - viewX) > VIEW then
			x = target -- out of sight, so no need to glide
		else
			x += (target - x) * (1 - math.exp(-GLIDE * dt))
		end
		local shown = x ~= nil and math.abs(x - viewX) < VIEW
		if x and shown then
			local moved = line.x == nil or math.abs(x - line.x) > 0.01
			if moved then
				line.y = groundNear(level, x) or line.y
			end
			row = if math.abs(x - rowX) < CLOSE then row + 1 else 0
			rowX = x
			local height = math.max(HEIGHT, viewY + ABOVE_VIEW - line.y)
			local faint = if line.beatenAt then BEATEN else 0
			line.bar.Size = Vector3.new(WIDTH, height, WIDTH)
			line.bar.CFrame = CFrame.new(x, line.y + height / 2, Z)
			line.bar.Transparency = BAR_CLEAR + faint - 0.4 * line.flash
			line.top.CFrame = CFrame.new(x, line.y + height - 1.7 - ROW * row, Z)
			line.label.TextTransparency = LABEL_CLEAR + 2 * faint - 0.3 * line.flash
		else
			line.bar.Transparency = 1
		end
		line.x = x;
		(line.label.Parent :: BillboardGui).Enabled = shown
	end
end

return ScoreLineView
