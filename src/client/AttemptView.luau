--!strict
-- "ATTEMPT 12", standing in the world where a run starts, like Geometry Dash: it's there
-- as you set off and stays behind as you ride. Once it's behind you, client/FilmUi shows
-- the number small under the score.
-- The number comes from shared/Attempts (through client/FilmUi).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Look = require("./Look")
local Theme = require("./Theme")
local Track = require(ReplicatedStorage.Shared.Track)

local AttemptView = {}

local AHEAD = 16 -- studs from the ride to the middle of the words: the middle of the view
local OVER = 8.6 -- studs above the road: over the ride, under the boards some levels open with
local WIDE, TALL = 40, 4.8 -- studs; the words fit a vertical crop too
local Z = -2.6 -- behind the road and everything on it
local REACH, STEP = 20, 4 -- the road under the words

local GONE = 62 -- studs past the words, they're off the screen

local sign: Part? = nil
local goneAt = 0 -- where the ride is by then

function AttemptView.clear()
	if sign then
		sign:Destroy()
		sign = nil
	end
end

-- Whether the words can still be seen by someone riding at `x`.
function AttemptView.isNear(x: number): boolean
	return sign ~= nil and x < goneAt
end

-- For a run that starts at (x, y).
function AttemptView.show(level: Track.CompiledLevel, x: number, y: number, text: string)
	AttemptView.clear()
	if text == "" then
		return
	end
	local middle = x + AHEAD
	local top = y
	for at = middle - REACH, middle + REACH, STEP do
		top = math.max(top, Track.heightAt(level, at) or top)
	end
	local p = Instance.new("Part")
	p.Name = "Attempt"
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Transparency = 1
	p.Size = Vector3.new(0.1, 0.1, 0.1)
	p.CFrame = CFrame.new(middle, top + OVER, Z)
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromScale(WIDE, TALL) -- in studs, so it stays in its place at any zoom
	gui.LightInfluence = 0
	gui.Parent = p
	local label = Instance.new("TextLabel")
	label.Name = "Words"
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.FontFace = Look.TITLE
	label.TextColor3 = Theme.text
	label.TextScaled = true
	label.Text = text
	label.Parent = gui
	p.Parent = workspace
	sign = p
	goneAt = middle + GONE - AHEAD
end

return AttemptView
