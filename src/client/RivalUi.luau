--!strict
-- Racing a run from a friend's link (server/RunLinks): the small card on the main menu that
-- offers it, and their ghost, with their name over it, while you ride.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BikeView = require("./BikeView")
local Device = require("./Device")
local GhostRun = require(ReplicatedStorage.Shared.GhostRun)
local Hud = require("./Hud")
local Infinite = require(ReplicatedStorage.Shared.Infinite)
local LevelRegistry = require(ReplicatedStorage.Shared.LevelRegistry)
local Look = require("./Look")
local Motion = require("./Motion")
local RaceView = require("./RaceView")
local RunLink = require(ReplicatedStorage.Shared.RunLink)
local Theme = require("./Theme")

local RivalUi = {}

type Ghost = { view: BikeView.BikeView, anchor: BasePart, ride: GhostRun.Player }

local card: Frame? = nil
local title: TextLabel? = nil
local goal: TextLabel? = nil
local offer: RunLink.Offer? = nil -- not answered yet
local ghost: Ghost? = nil

-- For a controller, like RaceUi.answer: Y takes the dare, B doesn't. False if there's no card.
local answerCard: (yes: boolean) -> boolean = function()
	return false
end

function RivalUi.answer(yes: boolean): boolean
	return answerCard(yes)
end

-- What the server sent, if it is one.
function RivalUi.parse(value: unknown): RunLink.Offer?
	if typeof(value) ~= "table" then
		return nil
	end
	local v = value :: any
	local good = typeof(v.name) == "string"
		and typeof(v.vehicle) == "string"
		and typeof(v.levelId) == "string"
		and typeof(v.score) == "number"
		and typeof(v.ticks) == "number"
		and GhostRun.isValid(v.run)
		and (v.levelId == Infinite.ID or LevelRegistry.get(v.levelId) ~= nil)
	return if good then v :: RunLink.Offer else nil
end

function RivalUi.build(hud: Hud.Hud, onRace: (RunLink.Offer) -> ())
	-- In the gap between the two columns of the main menu, a bit under where the call to a race shows.
	local f = Instance.new("Frame")
	f.Name = "RivalCard"
	f.Size = UDim2.fromScale(0.32, 0.19)
	f.Position = UDim2.fromScale(0.545, 0.4)
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	f.BackgroundColor3 = Look.CARD
	f.Visible = false
	f.ZIndex = 7 -- under the call to a race, which doesn't wait
	f.Parent = hud.gui
	Look.card(f, Theme.star, 0.14)
	Look.drop(f, 24, 6)
	local function line(name: string, height: number, y: number): TextLabel
		local l = Look.text(f, name, "", UDim2.fromScale(0.9, height), UDim2.fromScale(0.05, y))
		l.TextXAlignment = Enum.TextXAlignment.Center
		l.ZIndex = 7
		return l
	end
	title = line("Title", 0.23, 0.07)
	goal = line("Goal", 0.15, 0.32)
	local race = Look.newButton(f, "Race", "RACE IT", UDim2.fromScale(0.42, 0.38), UDim2.fromScale(0.06, 0.52), Theme.giver, true)
	local skip = Look.newButton(f, "Skip", "NOT NOW", UDim2.fromScale(0.42, 0.38), UDim2.fromScale(0.52, 0.52), Look.STEEL, false)
	race.ZIndex = 7
	skip.ZIndex = 7
	local function accept()
		local o = offer
		RivalUi.drop()
		if o then
			onRace(o)
		end
	end
	race.Activated:Connect(accept)
	skip.Activated:Connect(RivalUi.drop)
	answerCard = function(yes: boolean): boolean
		if not f.Visible then
			return false
		end
		if yes then
			accept()
		else
			RivalUi.drop()
		end
		return true
	end
	Device.bind(function()
		race.Text = Device.label("RACE IT", Device.YES)
		skip.Text = Device.label("NOT NOW", Device.BACK)
	end)
	card = f
end

-- Keep a run to offer; `show` puts the card up when there's room for it.
function RivalUi.set(o: RunLink.Offer)
	offer = o
end

function RivalUi.isWaiting(): boolean
	return offer ~= nil
end

-- Answered, one way or the other.
function RivalUi.drop()
	offer = nil
	RivalUi.show(false)
end

-- The card, if there's a run waiting.
function RivalUi.show(shown: boolean)
	local f, t, g, o = card, title, goal, offer
	if not f or not t or not g then
		return
	end
	local want = shown and o ~= nil
	if want and o and not f.Visible then
		local level = LevelRegistry.get(o.levelId)
		local name = if o.levelId == Infinite.ID then "Infinite" elseif level then level.def.name else ""
		t.Text = `{o.name} dares you!`
		g.Text = `{name}  ·  {RunLink.goal(o.levelId, o.score, o.ticks)} to beat`
		Motion.pop(f, 0.6)
	end
	f.Visible = want
end

function RivalUi.clearGhost()
	local g = ghost
	if g then
		BikeView.destroy(g.view)
		ghost = nil
	end
end

function RivalUi.setGhost(o: RunLink.Offer)
	RivalUi.clearGhost()
	local ride = GhostRun.unpack(o.run)
	if ride then
		local view = BikeView.new(true, o.vehicle)
		BikeView.setVisible(view, false)
		ghost = { view = view, anchor = RaceView.nameTag(view, o.name), ride = ride }
	end
end

-- Their ride at this (fractional) tick of your run. Gone once theirs is over.
function RivalUi.render(tick: number, shown: boolean, dt: number)
	local g = ghost
	if not g then
		return
	end
	local pose = if shown then GhostRun.at(g.ride, tick) else nil
	BikeView.setVisible(g.view, pose ~= nil)
	if pose then
		g.anchor.CFrame = CFrame.new(pose.x, pose.y, 0)
		BikeView.update(g.view, pose.x, pose.y, pose.angle, 0, pose.phasing, dt)
	end
end

return RivalUi
