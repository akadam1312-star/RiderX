--!strict
-- The other racers, with their names over them, moved to the positions the server sends (10
-- times a second) and smoothed in between. You see their real rides, on fire and phasing
-- like yours, passing just behind you. Phones and low graphics get see-through blocks, and
-- ghosts (recorded runs) are always see-through.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BikeSim = require(ReplicatedStorage.Shared.BikeSim)
local BikeView = require("./BikeView")
local Look = require("./Look")
local RideModels = require("./RideModels")
local Theme = require("./Theme")
local Types = require(ReplicatedStorage.Shared.Types)

type Rider = {
	view: BikeView.BikeView,
	anchor: BasePart, -- where their name hangs
	full: boolean, -- drawn as a real ride
	x: number,
	y: number,
	angle: number,
	target: Types.RiderPos,
	seen: number,
}

local RaceView = {}

local riders: { [number]: Rider } = {}
local SMOOTH = 12
-- How far behind your ride theirs are drawn: in two lanes, so they pass behind each other too.
local LANE = 3.4
local LANES = 2
local SHOWY = 110 -- studs from you; further away, nobody sees their fire
local STALE = 1.5 -- seconds without an update before a rider is hidden

function RaceView.nameTag(view: BikeView.BikeView, name: string): BasePart
	-- Its own point to hang on: the ride's parts are swapped for the smooth ones later on.
	local anchor = Instance.new("Part")
	anchor.Name = "TagAnchor"
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Transparency = 1
	anchor.Size = Vector3.new(0.1, 0.1, 0.1)
	anchor.Parent = view.model
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(160, 26)
	gui.StudsOffset = Vector3.new(0, 4, 0)
	gui.AlwaysOnTop = true
	gui.Adornee = anchor
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.FontFace = Look.NAME
	label.TextScaled = true
	label.TextColor3 = Theme.text
	label.TextTransparency = 0.2
	label.Text = name
	label.Parent = gui
	gui.Parent = view.model
	return anchor
end

local function remove(id: number)
	local r = riders[id]
	if r then
		BikeView.destroy(r.view)
		riders[id] = nil
	end
end

-- New positions from the server.
function RaceView.set(list: { Types.RiderPos })
	local me = Players.LocalPlayer.UserId
	local now = os.clock()
	for _, pos in list do
		if pos.id ~= me then
			local r = riders[pos.id]
			if r and r.view.vehicleId ~= pos.vehicle then
				remove(pos.id)
				r = nil
			end
			if not r then
				local full = not pos.ghost and RideModels.inWindows() -- the same machines that can draw a shop full of them
				local view = BikeView.new(not full, pos.vehicle)
				if full then
					local others = 0
					for _ in riders do
						others += 1
					end
					view.back = LANE * (1 + others % LANES)
				end
				r = {
					view = view,
					anchor = RaceView.nameTag(view, pos.name),
					full = full,
					x = pos.x,
					y = pos.y,
					angle = pos.angle,
					target = pos,
					seen = now,
				}
				riders[pos.id] = r
			end
			local rider = r :: Rider
			-- A big jump means they crashed and restarted: snap instead of sliding.
			if math.abs(pos.x - rider.x) > 60 then
				rider.x, rider.y, rider.angle = pos.x, pos.y, pos.angle
			end
			rider.target = pos
			rider.seen = now
		end
	end
end

-- `meX` is where your own ride is.
function RaceView.render(dt: number, meX: number)
	local now = os.clock()
	local k = 1 - math.exp(-SMOOTH * dt)
	for id, r in riders do
		if now - r.seen > STALE then
			BikeView.setVisible(r.view, false)
		else
			local t = r.target
			r.x += (t.x - r.x) * k
			r.y += (t.y - r.y) * k
			r.angle += BikeSim.wrapAngle(t.angle - r.angle) * k
			BikeView.setVisible(r.view, true)
			r.anchor.CFrame = CFrame.new(r.x, r.y, 0)
			local near = r.full and math.abs(r.x - meX) < SHOWY
			BikeView.update(r.view, r.x, r.y, r.angle, if near then t.chain else 0, near and t.phasing, dt)
		end
	end
end

-- Are there ghosts in this race?
function RaceView.hasGhosts(): boolean
	for id in riders do
		if id < 0 then
			return true
		end
	end
	return false
end

function RaceView.clear()
	for id in riders do
		remove(id)
	end
end

return RaceView
